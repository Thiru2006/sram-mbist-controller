"""Generate reproducible SRAM MBIST experimental figures."""

import csv

from pathlib import Path
from tempfile import mkdtemp

import matplotlib as mpl

mpl.use("Agg")

import matplotlib.pyplot as plt

from matplotlib.colors import LinearSegmentedColormap


root = Path(__file__).resolve().parents[1]

build = root / "build"
build.mkdir(exist_ok=True)

out = Path(mkdtemp(prefix="figures-", dir=build))

ink = "#132F49"
blue = "#3359A5"
teal = "#00786A"

mpl.rcParams.update({
    "svg.hashsalt": "mbist",
    "font.size": 12,
    "text.color": ink,
    "xtick.color": ink,
    "ytick.color": ink,
    "axes.labelcolor": ink,
    "axes.spines.top": False,
    "axes.spines.right": False,
    "axes.spines.left": False,
    "axes.edgecolor": "#CFDAE4",
    "xtick.major.size": 0,
    "ytick.major.size": 0
})


def read(name):

    with (root / "results" / name).open(
        newline=""
    ) as f:

        return list(csv.DictReader(f))


def chart(title, note, panels=1):

    fig, axes = plt.subplots(
        1,
        panels,
        figsize=(12, 6)
    )

    fig.subplots_adjust(
        left=.11,
        right=.95,
        bottom=.16,
        top=.73,
        wspace=.32
    )

    fig.text(
        .06, .88,
        title,
        size=21,
        weight="bold"
    )

    fig.text(
        .06, .81,
        note,
        size=13,
        color="#496279"
    )

    return fig, axes


def save(fig, name):

    for ext in ("png", "svg"):

        path = out / f"{name}.{ext}"

        fig.savefig(
            path,
            dpi=160,
            metadata={"Date": None}
        )

        # Normalize generated SVG whitespace.
        if ext == "svg":

            lines = path.read_bytes().splitlines()

            path.write_bytes(
                b"\n".join(
                    line.rstrip() for line in lines
                ) + b"\n"
            )

        print("Saved", path.name)

    plt.close(fig)


summary = read("coverage/summary.csv")

phases = read("coverage/first_detection.csv")

rows = read("synthesis/scaling.csv")

data = {
    (int(r["depth"]), int(r["width"])): r
    for r in rows
}

if (
    len(summary),
    len(phases),
    len(rows),
    len(data)
) != (12, 12, 25, 25):
    raise ValueError("Unexpected report sizes")


series = [
    ("00/FF", blue),
    ("55/AA", teal)
]

faults = [
    "SA0",
    "SA1",
    "No rise",
    "No fall",
    "Wired AND",
    "All"
]

pct = {
    (r["background"], r["fault"]):
    float(r["coverage_pct"])
    for r in summary
}


def coverage_axis(ax):

    ax.set_ylim(0, 117)

    ax.tick_params(pad=7)

    ax.set_yticks(
        range(0, 101, 25),
        [f"{i}%" for i in range(0, 101, 25)]
    )

    ax.set_axisbelow(True)

    ax.grid(
        axis="y",
        color="#DFE8EF"
    )

    ax.legend(
        loc="lower right",
        bbox_to_anchor=(1, 1),
        ncol=2,
        frameon=False
    )


# Figure 1: Fault coverage by model.

fig, ax = chart(
    "Checkerboard data exposed all 448 wired-AND bridges",
    "64 × 8 SRAM   /   Percentage detected within each "
    "fault model and across all 2,496 cases"
)

for (bg, color), offset in zip(
    series,
    (-.19, .19)
):

    bars = ax.bar(
        [i + offset for i in range(6)],
        [pct[bg, f] for f in faults],
        width=.35,
        color=color,
        label=bg
    )

    ax.bar_label(
        bars,
        fmt="%g%%",
        padding=4,
        size=10,
        color=color
    )

ax.set_xticks(range(6), faults)

coverage_axis(ax)

save(fig, "coverage")


# Figure 2: Cumulative March phase coverage.

fig, ax = chart(
    "Checkerboard coverage reached 100% by the end of M3",
    "Cumulative detection at each March C− phase boundary"
    "   /   64 × 8 SRAM"
)

for (bg, color), marker in zip(
    series,
    ("s", "o")
):

    group = sorted(
        (
            r for r in phases
            if r["background"] == bg
        ),
        key=lambda r: r["phase"]
    )

    x = [int(r["operations"]) for r in group]
    y = [float(r["coverage_pct"]) for r in group]

    ax.plot(
        x, y,
        marker=marker,
        lw=2.6,
        ms=8,
        color=color,
        label=bg
    )

    ax.text(
        655,
        y[-1],
        f"{y[-1]:g}%",
        va="center",
        weight="bold",
        color=color
    )

ax.set_xlim(40, 725)

ax.set_xticks(
    x,
    [f"M{i}\n{v}" for i, v in enumerate(x)]
)

ax.set_xlabel(
    "Phase and cumulative SRAM operations",
    labelpad=8
)

coverage_axis(ax)

save(fig, "phases")


# Figures 3 and 4: Hardware scaling heatmaps.

depths = [16, 64, 256, 1024, 4096]

widths = [8, 16, 32, 64]

heatmaps = [
    (
        "flip_flops",
        "registers",
        "Controller flip-flops by memory organization",
        "Each additional data bit adds four flip-flops. "
        "Each additional address bit adds three."
    ),
    (
        "logic_cells",
        "logic",
        "Combinational cells by memory organization",
        "Yosys 0.52   /   Generic logic cells in the "
        "controller only   /   SRAM array excluded"
    )
]

for key, name, title, note in heatmaps:

    fig, ax = chart(title, note)

    grid = [
        [int(data[d, w][key]) for w in widths]
        for d in depths
    ]

    cmap = LinearSegmentedColormap.from_list(
        "scale",
        ["#E6F5F3", "#87C7BC", teal, ink]
    )

    im = ax.pcolormesh(
        grid,
        shading="nearest",
        cmap=cmap,
        edgecolors="face",
        linewidth=0.3
    )

    ax.invert_yaxis()

    ax.set_xticks(
        range(4),
        [f"{w} bits" for w in widths]
    )

    ax.set_yticks(
        range(5),
        [f"{d:,}" for d in depths]
    )

    ax.set(
        xlabel="Word width",
        ylabel="Depth in words"
    )

    ax.tick_params(pad=8)

    for i, row in enumerate(grid):

        for j, v in enumerate(row):

            ax.text(
                j, i,
                str(v),
                ha="center",
                va="center",
                weight="bold",
                size=16,
                color="white" if im.norm(v) >= .51 else ink
            )

    save(fig, name)


# Figure 5: Equal-capacity hardware and latency tradeoff.

fig, axes = chart(
    "Wider words reduced test cycles and increased cell count",
    "Three SRAM organizations with the same capacity "
    "of 2,048 bits   /   Controller only",
    2
)

sizes = [
    (256, 8),
    (128, 16),
    (64, 32)
]

for ax, key, label, color in zip(
    axes,
    ("total_cells", "expected_cycles"),
    ("Generic cells", "Clock cycles"),
    (blue, teal)
):

    values = [
        int(data[s][key])
        for s in sizes
    ]

    bars = ax.barh(
        range(3),
        values,
        height=.52,
        color=color
    )

    ax.set_yticks(
        range(3),
        [f"{d} × {w}" for d, w in sizes]
    )

    ax.tick_params(pad=7)

    ax.invert_yaxis()

    ax.set_xlim(0, max(values) * 1.24)

    ax.bar_label(
        bars,
        labels=[f"{v:,}" for v in values],
        padding=6,
        weight="bold"
    )

    ax.set_title(
        label,
        loc="left",
        color=color,
        weight="bold"
    )

    ax.set_axisbelow(True)

    ax.grid(
        axis="x",
        color="#DFE8EF"
    )

save(fig, "tradeoff")

print()
print("Figures:", out)
print("PASS: 5 PNG and 5 SVG figures generated")
