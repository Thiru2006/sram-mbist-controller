# GTKWave Simulation Waveforms

The following simulations demonstrate synchronous SRAM operation,
fault injection and the March C− memory built-in self-test controller.

## Simulation configuration

| Parameter | Value |
|---|---|
| HDL | SystemVerilog |
| Simulator | Icarus Verilog 12.0 |
| Waveform viewer | GTKWave 3.3.126 |
| Memory organization | 64 × 8 |
| Address width | 6 bits |
| Simulation clock period | 10 ns |
| Timescale | 1 ns / 1 ps |
| Read interface | Synchronous, registered output |

## 1. Synchronous SRAM

![Synchronous SRAM functional verification](tb_sram.png)

The testbench writes a distinct data pattern to all 64 addresses
and reads every word back for comparison.

It additionally checks disabled accesses, output retention during
writes and overwriting previously stored data.

| Signal | Description |
|---|---|
| `clk` | Rising-edge memory clock |
| `en` | Memory access enable |
| `we` | Write enable |
| `addr` | Six-bit word address |
| `wdata` | Eight-bit write data |
| `rdata` | Registered read data |

### Key observations

- At 1,285 ns, the final sequential read returns `0x9A`.
- The output retains its value during disabled accesses.
- At 1,315 ns, address zero returns `0xA5`, confirming that the disabled write preserved the stored word.
- At 1,335 ns, address 32 returns the overwritten value `0x3C`.

[SRAM implementation](../../rtl/sram.sv) |
[Self-checking testbench](../../tb/tb_sram.sv)

## 2. Stuck-at fault injection

![Stuck-at fault injection demonstration](tb_faults.png)

The demonstration selects address 32 and bit 1. Both stuck-at
polarities are applied independently.

| Fault | Written | Read | XOR mask |
|---|---|---|---|
| Stuck-at-0 | `0xFF` | `0xFD` | `0x02` |
| Stuck-at-1 | `0x00` | `0x02` | `0x02` |

### Key observations

- The stuck-at-0 mismatch appears at 1,015 ns.
- The stuck-at-1 mismatch appears at 2,335 ns.
- The XOR mask identifies bit 1 as the affected bit.

The complete regression checks 1,024 stuck-at configurations
across 64 addresses, eight bit positions and two fault polarities.

[Fault model](../../models/faulty_sram.sv) |
[Self-checking testbench](../../tb/tb_faults.sv)

## 3. Transition and bridging faults

![Transition and wired-AND bridging fault simulation](tb_modes.png)

The extended simulation model supports five selectable fault modes
in addition to healthy operation.

| Mode | Fault model |
|---:|---|
| 0 | Healthy SRAM |
| 1 | Stuck-at-0 |
| 2 | Stuck-at-1 |
| 3 | Blocked rising transition |
| 4 | Blocked falling transition |
| 5 | Adjacent-bit wired-AND bridge |

### Transition faults

A blocked rising transition prevents the selected bit from
changing from zero to one.

A blocked falling transition prevents the selected bit from
changing from one to zero.

| Time | Fault | Requested | Read |
|---:|---|---|---|
| 105 ns | Blocked rising transition | `0xFF` | `0xFD` |
| 205 ns | Blocked falling transition | `0x00` | `0x02` |

### Wired-AND bridging

The bridge model replaces two adjacent bits within a selected
word with their logical AND during a write.

| Time | Requested | Read |
|---:|---|---|
| 265 ns | `0x55` | `0x54` |
| 285 ns | `0xAA` | `0xA8` |

Uniform data backgrounds leave the two selected bits equal.
Alternating backgrounds drive them to opposite values and expose
the modeled bridge.

This behaviour explains the difference in fault coverage between
the conventional and checkerboard March experiments.

[Extended fault model](../../models/mbist_sram.sv) |
[Fault-mode testbench](../../tb/tb_modes.sv)

## 4. March C− MBIST controller

![March C− controller operation and first-failure diagnostics](tb_mbist.png)

The controller performs six March elements followed by an additional
response-handling cycle for the final synchronous read.

| Phase | Direction | Operations |
|---|---|---|
| M0 | Ascending | Write A |
| M1 | Ascending | Read A, write B |
| M2 | Ascending | Read B, write A |
| M3 | Descending | Read A, write B |
| M4 | Descending | Read B, write A |
| M5 | Ascending | Read A |
| Drain | No memory access | Compare final read response |

B is the bitwise complement of A.

For 64 words, each complete campaign performs 320 reads and
320 writes. The controller completes 641 clock cycles after
accepting the start request.

### Controller signals

| Signal | Function |
|---|---|
| `start` | Initiates a campaign while idle |
| `busy` | Indicates an active campaign |
| `done` | One-cycle completion pulse |
| `fail` | Retains a detected mismatch |
| `phase` | Current March element or drain state |
| `pending` | Indicates a pending read comparison |
| `first_addr` | Address of the first mismatch |
| `first_phase` | March phase of the first mismatch |
| `first_expected` | Expected data at the first mismatch |
| `first_actual` | Observed data at the first mismatch |

### Demonstration campaigns

| Campaign | Background | Fault | Outcome |
|---|---|---|---|
| 1 | `00/FF` | Healthy | Pass |
| 2 | `00/FF` | Stuck-at-0 | Detected |
| 3 | `00/FF` | Wired-AND bridge | Undetected |
| 4 | `55/AA` | Wired-AND bridge | Detected |
| 5 | `00/FF` | Directed final-read corruption | Detected |

### First-failure diagnostics

The controller records the first mismatch and continues executing
the remaining March operations.

| Time | Address | Phase | Expected | Actual |
|---:|---:|---|---|---|
| 9,045 ns | 32 | M2 | `0xFF` | `0xFD` |
| 20,625 ns | 32 | M1 | `0x55` | `0x54` |
| 32,165 ns | 63 | M5 | `0x00` | `0x01` |

At 9,035 ns, the SRAM returns `0xFD`. The controller registers
the mismatch on the next rising edge at 9,045 ns.

The same one-cycle comparison latency appears during the
checkerboard bridge campaign.

### Final-read verification

The final campaign deliberately corrupts the last memory location
immediately before its final read.

The controller detects this mismatch during the drain cycle
and asserts `fail` and `done` together.

This verifies that the final pending read response is compared
before the campaign completes.

The directed corruption test is excluded from the modeled
fault coverage statistics.

[MBIST controller](../../rtl/mbist_controller.sv) |
[Controller testbench](../../tb/tb_mbist.sv)

## 5. Reproduce the waveforms

Run the following commands from the repository root with
Icarus Verilog and GTKWave installed.

~~~bash
mkdir -p build

for test in sram faults modes mbist; do
    iverilog -g2012 -Wall \
        -s "tb_$test" \
        -o "build/$test.vvp" \
        rtl/*.sv models/*.sv "tb/tb_$test.sv" || break

    vvp "build/$test.vvp" +demo || break
done
~~~

Open the desired waveform.

~~~bash
gtkwave build/sram.vcd
gtkwave build/faults.vcd
gtkwave build/modes.vcd
gtkwave build/mbist.vcd
~~~

The timestamps correspond to the supplied demonstration sequences.

The simulation clock period does not establish the maximum
hardware operating frequency.
