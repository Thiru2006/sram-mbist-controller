# March C− SRAM MBIST Controller

[![MBIST regression](https://github.com/Thiru2006/sram-mbist-controller/actions/workflows/mbist.yml/badge.svg?branch=main)](https://github.com/Thiru2006/sram-mbist-controller/actions/workflows/mbist.yml)

A synthesizable SystemVerilog memory built-in self-test (MBIST) controller for
single-port synchronous SRAM. It runs March C− with a programmable data
background and records the first failing address, phase, expected word and
actual word.

On a 64 × 8 SRAM, changing the background from `00/FF` to `55/AA` exposed
**448 additional wired-AND bridges**. Both runs took **641 clock cycles**.

[Controller RTL](rtl/mbist_controller.sv) · [Architecture and FSM](docs/architecture.md) · [GTKWave examples](docs/waveforms/README.md)

## Quick start

The core regression uses GNU Make, Python 3 and Icarus Verilog (`iverilog`
and `vvp`). Run these commands on Linux or Ubuntu WSL.

~~~bash
git clone https://github.com/Thiru2006/sram-mbist-controller.git
cd sram-mbist-controller
make test
~~~

A successful run ends with `PASS: core MBIST regression`. For a shorter
demonstration, run `make waves` and open `build/mbist.vcd` in GTKWave.

## What the background changes

The [fault model](models/mbist_sram.sv) replaces two adjacent bits in one
word with their logical AND on a write. Uniform words drive both bits to
the same value, so the bridge has no effect. Checkerboard words drive
them to opposite values. For a bridge on bits 1 and 0, writing `0x55`
stores `0x54`. The first read in M1 exposes the error at that address.

![Both backgrounds detect all modeled stuck-at and transition faults. Only the checkerboard detects the 448 adjacent-bit bridges.](results/figures/coverage.svg)

Each background tests the same **2,496 single-fault configurations**.
The [reference algorithm](tb/tb_march_ref.sv) and [RTL testbench](tb/tb_mbist.sv)
agree on all **4,992 detection decisions**.

| Modeled fault | Sites per background | Detected with 00/FF | Detected with 55/AA |
|---|---:|---:|---:|
| Stuck-at-0 and stuck-at-1 | 1,024 | 1,024 | 1,024 |
| Blocked rising and falling transitions | 1,024 | 1,024 | 1,024 |
| Adjacent-bit wired-AND bridge | 448 | 0 | 448 |
| **Total** | **2,496** | **2,048 (82.05%)** | **2,496 (100%)** |

The testbench seeds the selected word before each run. Coverage applies
only to these simulated faults and initialization conditions. With `55/AA`,
all modeled faults were detected by the end of M3. The controller still
executes M4 and M5.

[Coverage CSV](results/coverage/summary.csv) · [First detections by phase](results/coverage/first_detection.csv) · [Cumulative coverage plot](results/figures/phases.svg)

## Controller timing

**The test overwrites memory.** Give the controller exclusive access to
the SRAM. Pulse `start` while idle to capture the background A. The
controller uses its bitwise complement B for the alternating writes.

For a depth of D words, the six March elements issue 5D reads and 5D writes.
The controller compares each registered read response on the next clock
edge while issuing the next command. One drain cycle completes the last
comparison, so `done` pulses **10D + 1 cycles after start acceptance**.

A mismatch sets `fail` without stopping the test. The first failure record
remains valid until reset or the next accepted start. The final waveform
example shows `fail` and `done` rising together when only the last read fails.

## Hardware cost and latency

For the default 64 × 8 configuration, Yosys reports **64 flip-flops and
145 combinational cells**. The sweep covers 25 configurations, including
non-power-of-two depths. The [parameterized testbench](tb/tb_params.sv)
checks the latency formula in 75 directed runs.

At a fixed capacity of 2,048 bits, moving from 256 × 8 to 64 × 32 reduces
latency from 2,561 to 641 cycles and increases the controller from 236 to
425 generic cells.

![Controller cell counts and test cycles for three equal-capacity SRAM organizations](results/figures/tradeoff.svg)

The counts come from Yosys 0.52 with `synth -noabc` and exclude the SRAM
array. Physical area, power and maximum clock frequency remain unmeasured.

[All 25 configurations](results/synthesis/scaling.csv) · [Flip-flops](results/figures/registers.svg) · [Combinational logic](results/figures/logic.svg)

## Reproduce the results

| Command | Checks |
|---|---|
| `make quick` | SRAM behavior, fault injection, reset and restart |
| `make coverage` | Reference versus RTL decisions, first-failure diagnostics and coverage CSVs |
| `make scaling` | Measured latency for all 25 configurations |
| `make test` | All three checks above |
| `make synth` | Controller synthesis against the published Yosys 0.52 counts |
| `make waves` | Four VCD demonstrations under `build/` |
| `make figures` | Two independent renders of five PNG and five SVG files |
| `make all` | Core regression, synthesis and figure checks |

For optional plots, run `python3 -m pip install -r requirements-plots.txt`
in an active virtual environment before `make figures`.

[GitHub Actions](.github/workflows/mbist.yml) runs `make test`, `make synth`
and `make waves` on Debian 13. Each run uploads available CSV reports, logs
and waveforms as the `mbist-results` artifact for seven days.
