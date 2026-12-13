"""Measure controller-only generic cell counts with Yosys."""

import csv
import json
import subprocess

from itertools import product
from pathlib import Path
from tempfile import mkdtemp


root = Path(__file__).resolve().parents[1]

(root / "build").mkdir(exist_ok=True)

out = Path(
    mkdtemp(
        prefix="synth-",
        dir=root / "build"
    )
).relative_to(root)

print("Output:", out, flush=True)


# Controlled depth and width sweep.
sizes = set(product(
    [16, 64, 256, 1024, 4096],
    [8, 16, 32, 64]
))

# Additional parameter verification configurations.
sizes.update([
    (2, 1),
    (3, 5),
    (17, 9),
    (128, 16),
    (257, 32)
])


logic = {
    "$_AND_",
    "$_OR_",
    "$_XOR_",
    "$_NOT_",
    "$_MUX_"
}

rows = []


for d, w in sorted(sizes):

    base = out / f"{d}x{w}"

    commands = f"""
        read_verilog -sv rtl/mbist_controller.sv

        chparam -set DEPTH {d} -set WIDTH {w} mbist_controller

        synth -top mbist_controller -noabc

        check -assert

        tee -o {base}.json stat -json
    """

    subprocess.run(
        [
            "yosys",
            "-q",
            "-l", f"{base}.log",
            "-p", commands
        ],
        cwd=root,
        check=True
    )

    report = json.loads(
        (root / f"{base}.json").read_text()
    )

    stats = report["design"]

    cells = stats["num_cells_by_type"]

    ff = 0
    comb = 0

    # Classify synthesized generic cells.
    for name, count in cells.items():

        if name.startswith((
            "$_DFF_",
            "$_DFFE_",
            "$_SDFF_",
            "$_SDFFE_"
        )):
            ff += count

        elif name in logic:
            comb += count

        else:
            raise ValueError(
                f"{base}: unclassified cell {name}"
            )

    # Verify the controller synthesis structure.
    if (
        stats["num_memories"]
        or stats["num_processes"]
        or not ff
    ):
        raise ValueError(
            f"Unexpected synthesis result for {base}"
        )

    if ff + comb != stats["num_cells"]:
        raise ValueError(
            f"Cell count mismatch for {base}"
        )

    aw = (d - 1).bit_length()

    # Check the analytical register count.
    if ff != 3*aw + 4*w + 14:
        raise ValueError(
            f"Review register count for {base}: {ff}"
        )

    rows.append([
        d,
        w,
        aw,
        ff,
        comb,
        ff + comb,
        10*d + 1
    ])

    print(
        f"{d:4}x{w:<2}   "
        f"FF={ff:4}   "
        f"logic={comb:4}   "
        f"total={ff+comb:4}"
    )


with (root / out / "scaling.csv").open(
    "w", newline=""
) as f:

    writer = csv.writer(f, lineterminator="\n")

    writer.writerow([
        "depth",
        "width",
        "addr_bits",
        "flip_flops",
        "logic_cells",
        "total_cells",
        "expected_cycles"
    ])

    writer.writerows(rows)


print(report["creator"])

print(f"PASS: {len(rows)} controller configurations")

print("Saved:", out / "scaling.csv")
