"""Rebuild one report set and compare it with the committed CSVs."""

import argparse
import runpy
import subprocess
import sys

from pathlib import Path


def check(out, report):

    actual = out / report.name

    # Accept both Windows and Linux line endings.
    if actual.read_text(encoding="utf-8") != report.read_text(
        encoding="utf-8"
    ):
        raise SystemExit(
            f"Mismatch: {actual} vs {report}"
        )

    print("PASS", report)


def main():

    parser = argparse.ArgumentParser()

    parser.add_argument(
        "target",
        choices=["coverage", "synth"]
    )

    target = parser.parse_args().target

    root = Path(__file__).resolve().parents[1]

    scripts = root / "scripts"
    results = root / "results"

    # Use the output directory from this exact invocation.
    filename = (
        "run_campaign.py"
        if target == "coverage"
        else "synth_sweep.py"
    )

    run = runpy.run_path(
        str(scripts / filename),
        run_name="__main__"
    )

    out = root / run["out"]

    if target == "coverage":

        subprocess.run(
            [
                sys.executable,
                scripts / "analyze_coverage.py",
                out
            ],
            cwd=root,
            check=True
        )

        for name in (
            "summary.csv",
            "first_detection.csv"
        ):
            check(
                out,
                results / "coverage" / name
            )

    else:

        check(
            out,
            results / "synthesis/scaling.csv"
        )


if __name__ == "__main__":
    main()
