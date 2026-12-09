# Xilinx Spartan7 logic analyzer on RealDigital Urbana devboard

Current board: **continuous 100 kS/s acquisition, 2 MiB circular DDR3 history,
freeze/indexed playback, single-shot edge triggering, live FFT, and 720p waveform/spectrum with numeric status.**
See [Board architecture, controls, verification, and demo](docs/BOARD.md) for IO pinouts and usage

```sh
make test-history
make test-trigger
make test-board-system
make synth-board
make bitstream-board
```

`make project-board` creates the Vivado 2022.2 GUI project. SW0 freezes/resumes;
SW10:1 selects a retained frame in manual PLAY. SW11 arms a single capture and
SW12 selects falling/rising edge. Wait for ARMF/ARMR, apply the event, then inspect
the automatically held TRIG frame. Trigger hardware validation requires a rebuilt
bitstream; the prior live/freeze/playback checks passed on the user's board.

# Sample capture subsystem 

The following documents the original standalone capture block and its tests.
The current board uses `recorder_ddr3` / `history_recorder` instead.



**DSP update:** Hann windowing, fixed-point FFT, spectrum power, and peak frequency
are implemented, with a capture/DDR3/DSP integration top. See [DSP notes](docs/DSP.md)
for arithmetic choices, verification, and Vivado GUI/batch instructions. Run
`make test-dsp`, `make synth-dsp`, or `make synth-analyzer`.


**December 1 update:** DDR3-backed capture and readback are now implemented as a
separate native-MIG subsystem. See [DDR3 design and build notes](docs/DDR3.md) for
what changed, why, interface contracts, Vivado 2022.2 GUI/batch commands, and the
remaining physical MIG integration. Run `make test-ddr3` or `make synth-ddr3`.


Single-channel 100 kS/s acquisition with configurable sampled-edge triggering and
1024 x 16-bit frozen-frame BRAM. This standalone block remains useful for its trigger tests; it is not the current
board acquisition path. FFT and HDMI are connected in the board top.

## Run

From `finalproject/`, on Linux with Python 3 and Icarus Verilog or Verilator 5+:

```
export PATH=$PATH:./tools/Xilinx/Vivado/2022.2/bin/ 
make test                 # Prefer Icarus if installed; otherwise Verilator
make test-iverilog
make test-verilator
make synth-capture        # vivado 22.2 in path or /bin required, no HDMI IP required
```

`python3 /path/to/finalproject/scripts/test_capture.py` also works from any directory.
Tool overrides: `IVERILOG`, `VVP`, `VERILATOR`, and Make's `PYTHON`. Generated
vectors, executables, and reports stay under ignored `build/capture/`.

## Interface contract

| Item | Contract |
|---|---|
| Module | `rtl/capture_core.sv`, SystemVerilog 1800-2012 |
| `clk`, `rst` | 100 MHz system clock; active-high **synchronous** reset, at least one rising edge. Board reset release must be synchronized upstream. |
| `SAMPLE_DIV` | Integer clocks/sample, default 1000; supported >=4. Sampling rate is `clk_hz / SAMPLE_DIV`. No generated sampling clock. |
| `probe_async` | One digital input through two `ASYNC_REG` flops. Acquisition observes the value presented two system edges earlier; analog metastability is not modeled in simulation. |
| `arm` | One-cycle system-domain strobe accepted only when `busy=0`; immediately invalidates an old frame and latches mode. Busy arm requests are ignored, not queued. |
| `trigger_mode[1:0]` | 0 immediate, 1 rising, 2 falling, 3 either edge. Latched on accepted arm. Edges are between consecutive 100 kS/s samples, including the last idle sample. |
| `abort_capture` | Synchronous level; priority over arm, trigger, final write, and read. Returns to idle and invalidates the frame. Divider/input history continue. |
| `armed`, `busy` | Armed means waiting for trigger. Busy covers waiting and collecting. |
| `done`, `done_pulse` | `done` remains high while a complete frame is owned by readers. `done_pulse` is one cycle on the final write. Cleared by reset/abort/re-arm. |
| `sample_count[10:0]` | Number of stored samples, 0 through 1024; zeroed by reset/abort/accepted arm. |
| Frame format | 1024 chronological 16-bit unsigned words, each exactly 0 or 1. Triggering sample is word 0. No pre-trigger data. FFT stage must explicitly convert to its Q-format. |
| `rd_en`, `rd_addr[9:0]` | Synchronous BRAM request, accepted only when `done` is already high and no reset/abort/re-arm occurs. One request per clock supported. |
| `rd_valid`, `rd_data[15:0]` | Request/address present before edge N produces registered data and valid immediately after edge N (one synchronous read stage). Data holds without an accepted read and is unspecified before the first accepted read. Only use data when valid. |
| Clock ownership | All control, status, and BRAM reads use `clk`. No ports may connect directly to the future 74.25 MHz pixel domain. |
| Memory and DSP | Reset never clears RAM. Block-RAM attribute plus synchronous read/write template; no DSP resources needed here. |
| Constraints | `constraints/capture_ooc.xdc`: 10 ns core clock and false path only to synchronizer stage one. Physical input pin mapping belongs to future board integration. |

Sampling phase is free-running from reset; the first sampling edge is the
`SAMPLE_DIV`th clock after reset is released. Arming on a sample edge does not
capture on that same edge. Immediate mode starts on the next sample edge. Edge
mode requires a valid previous sample, preventing reset startup from creating a
false edge. An input pulse entirely between sampling instants can be missed.
The frame covers 10.24 ms of sampling slots (10.23 ms between first and last samples).

Read ownership is deliberately serialized: acquisition freezes after one frame.
Complete processing/reading before re-arming. The later pixel-domain integration
must add a frame-ownership handshake with stable data and acknowledgment, or a
proper dual-clock buffer; synchronizing individual multi-bit data wires is not sufficient.

## Verification and synthesis boundary

AI (Codex version xxxxx) was used to assist in creating comprehensive testbench to validate correct behaviour before testing in hardware. This help speed up development significantly. 

`scripts/capture_vectors.py` generates deterministic, run-length encoded vectors
from a Python model with a list-backed frame and elapsed-time sampling schedule.
`tb/tb_capture_core.sv` checks status/count/data on every simulated cycle and
exits nonzero on mismatch. No hand-maintained hex tables are needed. This block
has no ROM LUTs, so no RTL `$readmemh` paths are needed yet.

Five regressions cover divisors 4 and 8 with two seeds each, plus one full
1024-sample capture at the production divisor 1000. Coverage includes all trigger
modes, startup-high/low suppression of false triggers, latched mode, ignored busy
arm, read rejection before completion, every address forward/backward, random read
gaps, frozen-frame retention, re-arm/read collision, reset during capture,
abort while waiting/collecting/on the final sample, and recovery to a new frame.

Validated locally on 2026-11-18 with Verilator 5.38: all five regressions passed,
1,221,372 cycles checked and 21 completed frames. Separate RTL-only `-Wall` lint
passed without warning suppression. The Icarus runner is provided but has not
been executed in this environment. Vivado is unavailable locally.

Portable simulation checks digital behavior, not physical metastability, placement,
BRAM inference, or timing closure. The Vivado out-of-context script checks that
BRAM is inferred and produces utilization, timing, and CDC reports. It does not
produce a board bitstream or claim full-chip I/O timing closure. The original
`finalproject.xpr` still has its pre-existing top-name mismatch and missing HDMI
IP; this subsystem's batch flow does not depend on that project.

Demo: [timed script, exact controls, UART stimulus, and TA questions](docs/DEMO.md).
Run `python3 scripts/demo_uart.py --list` to find the external adapter.
