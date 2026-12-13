# March C− controller architecture

The [controller](../rtl/mbist_controller.sv) tests a synchronous, single-port
SRAM one word at a time. The test overwrites memory. Give the controller
exclusive access for the entire run.

## Command and response paths

~~~mermaid
flowchart TB
    Host["Host"] -->|start, background| Seq
    subgraph CTRL["mbist_controller"]
        Seq["March sequencer<br/>phase, addr, write_half"]
        Seq --> Cmd["Command and data generation<br/>A = captured background, B = complement"]
        Seq -->|read address and phase| Pipe
        Cmd -->|read valid and expected word| Pipe["Read pipeline<br/>pending, read_addr, read_phase, expected"]
        Pipe --> Cmp["Compare valid response"]
        Cmp -->|first mismatch| Log["Failure registers<br/>fail and first_*"]
    end
    Cmd -->|en, we, addr, wdata| RAM["Synchronous SRAM"]
    RAM -->|registered rdata| Cmp
    Seq -->|busy, done| Status["Host status"]
    Log --> Status
~~~

The SRAM samples one command per rising edge. On a read, the controller
saves the address, phase and expected word. On the next rising edge it
compares the registered response while the SRAM can accept another command.

The first mismatch sets `fail` and captures `first_addr`, `first_phase`,
`first_expected` and `first_actual`. Testing continues. Later mismatches
cannot overwrite this record. Reset or the next accepted start clears it.

## Phase transitions

~~~mermaid
stateDiagram-v2
    [*] --> Idle
    Idle --> INIT : accept start
    INIT --> UP_A : write A at LAST
    UP_A --> UP_B : write B at LAST
    UP_B --> DOWN_A : write A at LAST
    DOWN_A --> DOWN_B : write B at 0
    DOWN_B --> VERIFY : write A at 0
    VERIFY --> DRAIN : read A at LAST
    DRAIN --> Idle : compare final response and pulse done
~~~

`Idle` means `busy = 0`. The three-bit `phase` register encodes the seven
active phases. Each arrow between sweeps names the **last command** of
the current sweep. `LAST = DEPTH - 1`.

| Phase | RTL name | Address order | Per word | Cycles at depth 64 |
|---|---|---|---|---:|
| M0 | INIT | 0 → LAST | Write A | 1–64 |
| M1 | UP_A | 0 → LAST | Read A, write B | 65–192 |
| M2 | UP_B | 0 → LAST | Read B, write A | 193–320 |
| M3 | DOWN_A | LAST → 0 | Read A, write B | 321–448 |
| M4 | DOWN_B | LAST → 0 | Read B, write A | 449–576 |
| M5 | VERIFY | 0 → LAST | Read A | 577–640 |
| 6 | DRAIN | No access | Compare last response | 641 |

In M1–M4, `write_half` holds the address for the write following each read.
M5 issues consecutive reads. For depth D, the controller performs 5D reads
and 5D writes. Counting the accepted start edge as cycle 0, `done` rises
**10D + 1 cycles later**.

## Start and reset

- Pulse `start` for one clock while idle. The controller samples `background`
  on that edge and ignores changes during the run.
- A start pulse entirely within `busy` is ignored. Holding `start` high
  through completion launches a new run on the next idle edge.
- Driving `rst_n` low immediately suppresses SRAM commands. The next rising
  edge clears status and aborts the run. Reset takes priority over start.

## Why the last cycle matters

In the [final demonstration](../tb/tb_mbist.sv), the testbench corrupts
word 63 just before the last read. The table shows values after each edge.

| Time | Event | busy | done | fail |
|---:|---|---:|---:|---:|
| 32,155 ns | SRAM returns `0x01` instead of `0x00`. DRAIN begins. | 1 | 0 | 0 |
| 32,165 ns | The controller captures address 63 and phase M5. | 0 | 1 | 1 |
| 32,175 ns | The completion pulse ends. Diagnostics remain valid. | 0 | 0 | 1 |

Run `make waves` and open `build/mbist.vcd` in GTKWave to inspect these edges.
The [waveform guide](waveforms/README.md) covers all five demonstrations.
