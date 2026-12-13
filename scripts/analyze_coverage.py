"""Analyze first-failure diagnostics for the seeded 64 x 8 SRAM."""

import csv
import sys

from collections import Counter
from pathlib import Path


run = Path(sys.argv[1])

patterns = {
    "00/FF": 0x00,
    "55/AA": 0x55
}

faults = (
    "SA0",
    "SA1",
    "No rise",
    "No fall",
    "Wired AND"
)

remaining = {
    (bg, fault, addr, bit)
    for bg in patterns
    for fault in faults
    for addr in range(64)
    for bit in range(7 if fault == "Wired AND" else 8)
}

counts = Counter()

fields = (
    "reference",
    "rtl",
    "phase",
    "expected",
    "actual",
    "xor"
)


with (run / "cases.csv").open(newline="") as f:

    for row in csv.DictReader(f):

        bg = row["background"]
        fault = row["fault"]

        bit = int(row["bit"])
        addr = int(row["address"])

        key = (bg, fault, addr, bit)

        if key not in remaining:
            raise ValueError(
                f"Duplicate or unexpected case {key}"
            )

        remaining.remove(key)

        a = patterns[bg]

        # Initial background value at the selected bit.
        x = (a >> bit) & 1

        # Predict the first detecting March phase.
        phase = {
            "SA0": 2 - x,
            "SA1": 1 + x,
            "No rise": 2 + x,
            "No fall": 3 - x,
            "Wired AND": 1 if a else None
        }[fault]

        want = ["0", "0", "", "", "", ""]

        if phase is not None:

            exp = a ^ 0xFF if phase == 2 else a

            if fault == "Wired AND":
                mask = (3 << bit) & a
            else:
                mask = 1 << bit

            want = [
                "1",
                "1",
                str(phase),
                f"0x{exp:02X}",
                f"0x{exp ^ mask:02X}",
                f"0x{mask:02X}"
            ]

        got = [row[k] for k in fields]

        if got != want:
            raise ValueError(
                f"{key}: expected {want}, got {got}"
            )

        counts[bg, row["phase"]] += 1


if remaining:
    raise ValueError(
        f"Missing {len(remaining)} cases"
    )


print("PASS: 4992 fault campaign records verified")


with (run / "first_detection.csv").open(
    "w", newline=""
) as f:

    writer = csv.writer(f, lineterminator="\n")

    writer.writerow([
        "background",
        "phase",
        "operations",
        "new_hits",
        "cumulative_hits",
        "coverage_pct"
    ])

    for bg in patterns:

        total = 0

        print()
        print("Background:", bg)
        print("-" * 58)
        print("Phase    Operations    New    Total    Coverage")

        for p, ops in enumerate(
            (64, 192, 320, 448, 576, 640)
        ):

            new = counts[bg, str(p)]

            total += new

            pct = 100 * total / 2496

            writer.writerow([
                bg,
                f"M{p}",
                ops,
                new,
                total,
                f"{pct:.2f}"
            ])

            print(
                f"M{p:<7}"
                f"{ops:10}"
                f"{new:8}"
                f"{total:9}"
                f"{pct:11.2f}%"
            )

        print("Missed:", counts[bg, ""])


print()
print("Saved:", run / "first_detection.csv")
