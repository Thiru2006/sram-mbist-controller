"""Compare March C- reference and RTL results for a 64 x 8 SRAM."""

import csv
import subprocess
from pathlib import Path
from tempfile import mkdtemp

root = Path(__file__).resolve().parents[1]

build = root / "build"
build.mkdir(exist_ok=True)

out = Path(mkdtemp(prefix="campaign-", dir=build))

labels = [
    "All",
    "SA0",
    "SA1",
    "No rise",
    "No fall",
    "Wired AND"
]

patterns = ["00/FF", "55/AA"]

keys = {
    (bg, m, a, b)
    for bg in range(2)
    for m in range(1, 6)
    for a in range(64)
    for b in range(7 if m == 5 else 8)
}


def simulate(top):

    print("Running", top, flush=True)

    exe = out / (top + ".vvp")

    files = [
        "rtl/sram.sv",
        "models/faulty_sram.sv",
        "models/mbist_sram.sv"
    ]

    if top == "tb_mbist":
        files.append("rtl/mbist_controller.sv")

    subprocess.run(
        [
            "iverilog",
            "-g2012",
            "-Wall",
            "-s", top,
            "-o", exe,
            *files,
            f"tb/{top}.sv"
        ],
        cwd=root,
        check=True
    )

    log = out / (top + ".log")

    with log.open("w") as f:
        proc = subprocess.run(
            ["vvp", exe, "+report"],
            cwd=root,
            stdout=f
        )

    lines = log.read_text().splitlines()

    if proc.returncode or not any(
        line.startswith("PASS:") for line in lines
    ):
        raise RuntimeError(f"{top} failed, see {log}")

    rows = {}

    for line in lines:

        if not line.startswith("CASE "):
            continue

        values = list(map(int, line.split()[1:]))

        key = tuple(values[:4])

        if key in rows or len(values) != (
            5 if top == "tb_march_ref" else 8
        ):
            raise ValueError(
                f"Duplicate or malformed row: {line}"
            )

        rows[key] = values[4:]

    if rows.keys() != keys:
        raise ValueError(
            f"{top} has missing or unexpected cases"
        )

    return rows


def save(name, header, rows):

    with (out / name).open("w", newline="") as f:

        writer = csv.writer(f)

        writer.writerow(header.split())

        writer.writerows(rows)


print("Output:", out)

ref = simulate("tb_march_ref")
rtl = simulate("tb_mbist")

details = []
summary = []

for key in sorted(keys):

    bg, m, addr, bit = key

    hit, phase, exp, got = rtl[key]

    if hit not in (0, 1) or ref[key] != [hit]:
        raise ValueError(
            f"Detection mismatch at {key}"
        )

    diag = [
        phase,
        f"0x{exp:02X}",
        f"0x{got:02X}",
        f"0x{exp ^ got:02X}"
    ]

    details.append([
        patterns[bg],
        labels[m],
        addr,
        bit,
        ref[key][0],
        hit,
        *(diag if hit else [""] * 4)
    ])


for bg, pattern in enumerate(patterns):

    for m in [1, 2, 3, 4, 5, 0]:

        hits = [
            v[0]
            for k, v in rtl.items()
            if k[0] == bg and m in (0, k[1])
        ]

        n = len(hits)
        found = sum(hits)

        pct = f"{100 * found / n:.2f}"

        summary.append([
            pattern,
            labels[m],
            n,
            found,
            n - found,
            pct
        ])

        if m == 0:
            print(
                f"{pattern}: {found}/{n} ({pct}%)"
            )


save(
    "cases.csv",
    "background fault address bit reference rtl phase expected actual xor",
    details
)

save(
    "summary.csv",
    "background fault total detected missed coverage_pct",
    summary
)

print(f"PASS: {len(keys)} matching detection decisions")
