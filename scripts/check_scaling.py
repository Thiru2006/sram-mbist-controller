"""Compare simulated latency with the published controller sweep."""

import csv
import subprocess

from pathlib import Path
from tempfile import TemporaryDirectory


root = Path(__file__).resolve().parents[1]

with (root / "results/synthesis/scaling.csv").open(
    newline=""
) as f:

    rows = list(csv.DictReader(f))


if len(rows) != 25 or len({
    (r["depth"], r["width"])
    for r in rows
}) != 25:

    raise ValueError("Expected 25 distinct configurations")


with TemporaryDirectory() as tmp:

    exe = Path(tmp) / "params.vvp"

    for r in rows:

        d, w, cycles = map(
            int,
            (
                r["depth"],
                r["width"],
                r["expected_cycles"]
            )
        )

        # Compile the parameterized testbench.
        subprocess.run(
            [
                "iverilog",
                "-g2012",
                "-Wall",
                "-s", "tb_params",
                f"-Ptb_params.D={d}",
                f"-Ptb_params.W={w}",
                "-o", exe,
                "rtl/sram.sv",
                "rtl/mbist_controller.sv",
                "models/faulty_sram.sv",
                "tb/tb_params.sv"
            ],
            cwd=root,
            check=True
        )

        # Execute and capture measured latency.
        result = subprocess.run(
            ["vvp", exe],
            cwd=root,
            stdout=subprocess.PIPE,
            text=True,
            timeout=60
        )

        want = (
            f"PASS {d}x{w}: "
            f"3 runs, {cycles} cycles/run"
        )

        if (
            result.returncode
            or want not in result.stdout.splitlines()
        ):
            raise RuntimeError(
                f"Expected {want}\n{result.stdout}"
            )

        print(want, flush=True)


print("PASS: 25 configurations, 75 directed runs")
