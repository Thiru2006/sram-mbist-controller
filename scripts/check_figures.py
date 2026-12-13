"""Verify reproducible MBIST figures and optionally save copies."""

import sys
import subprocess
import xml.etree.ElementTree as ET

from pathlib import Path

from PIL import Image


root = Path(__file__).resolve().parents[1]

names = {
    f"{n}.{ext}"
    for n in (
        "coverage",
        "phases",
        "logic",
        "registers",
        "tradeoff"
    )
    for ext in ("png", "svg")
}


def render():

    result = subprocess.run(
        [
            sys.executable,
            "scripts/plot_results.py"
        ],
        cwd=root,
        check=True,
        stdout=subprocess.PIPE,
        text=True
    )

    folder, = [
        Path(s.removeprefix("Figures: "))
        for s in result.stdout.splitlines()
        if s.startswith("Figures: ")
    ]

    if {p.name for p in folder.iterdir()} != names:
        raise ValueError(
            f"Unexpected files in {folder}"
        )

    print("Generated:", folder)

    return folder


a, b = render(), render()

if a == b:
    raise ValueError("Run folders must differ")


print()
print("VISUALIZATION REPRODUCIBILITY")
print("=" * 55)


for name in sorted(names):

    p = a / name

    if p.read_bytes() != (b / name).read_bytes():
        raise ValueError(
            f"Different outputs for {name}"
        )

    if p.suffix == ".png":

        with Image.open(p) as im:

            if (
                im.format != "PNG"
                or im.size != (1920, 960)
            ):
                raise ValueError(
                    f"Unexpected PNG format: {name}"
                )

            im.verify()

    else:

        svg = ET.parse(p).getroot()

        if (
            svg.tag != "{http://www.w3.org/2000/svg}svg"
            or svg.findall(".//{*}image")
        ):
            raise ValueError(
                f"Invalid or raster-embedded SVG: {name}"
            )

    print(f"{name:<24} PASS")


print("=" * 55)
print("PASS: 10/10 identical files")
print("PASS: 5 valid 1920x960 PNG files")
print("PASS: 5 SVG files without embedded raster images")


# Preserve verified figures only when explicitly requested.

if sys.argv[1:] == ["--save"]:

    dest = root / "results/figures"

    dest.mkdir(
        parents=True,
        exist_ok=True
    )

    # Protect previously published figures.
    for n in names:

        if (
            (dest / n).exists()
            and (dest / n).read_bytes()
            != (a / n).read_bytes()
        ):
            raise FileExistsError(dest / n)

    for n in names:

        if not (dest / n).exists():

            with (dest / n).open("xb") as f:

                f.write((a / n).read_bytes())

    print("Verified copies in", dest)
