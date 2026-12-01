# DDR3 capture pipeline — December 1, 2026

**Integration update:** the physical MIG is now checked in and connected in the board top.
See [current board notes](BOARD.md) for the authoritative build, wiring, display, and validation status.
The standalone subsystem instructions below remain useful for isolated verification.

## What changed and why

The new `capture_ddr3` top connects the existing acquisition core to the Urbana
DDR3 native MIG interface. It stages a triggered frame in BRAM, writes all 1024
samples to external memory, reads them back, and presents a ready/valid stream.
The stream is sourced from MIG read responses, not a bypass of the staging BRAM.
This establishes a memory-backed input for the future FFT and display consumers.
The legacy HDMI top remains available; it is not yet wired to this new pipeline.

DDR3 is burst-oriented and has variable latency, so it must not directly control
the uniform 100 kS/s sampling interval. The existing frozen BRAM capture isolates
sampling from DDR stalls. Eight 16-bit samples become one 128-bit BL8 burst;
128 write commands store one frame, followed by 128 read commands. Consecutive
word addresses are 0, 8, 16, ... 1016 relative to BASE_WORD_ADDR. This is a
single-frame prototype, not yet a continuous recorder or frame-history ring.

One outstanding burst intentionally trades bandwidth for simple, verifiable
ownership and ordering. Both write-data beats are accepted before issuing their
write command. Thus command FIFO stalls cannot violate the MIG limit on data
arriving *after* an accepted write command. No request is dropped on backpressure.
Write completion means MIG accepted the data and command, not a separate DRAM
write acknowledgment. Subsequent same-address reads rely on MIG hazard ordering.

## Interfaces and design decisions

| Interface | Contract |
|---|---|
| sys_clk | 100 MHz, sampling divider 1000 by default |
| ui_clk | MIG-generated UI clock; guide uses nominal 166.7 MHz, not a fabric-generated substitute |
| arst | Shared reset request for both bridge endpoints AND MIG. Asynchronous assertion, locally synchronized release. Assert on MIG reset/calibration loss before restarting transactions. |
| init_calib_complete | MIG UI-domain status; no UI commands/data issued until asserted |
| start | One sys_clk pulse accepted when busy=0; trigger mode latched then |
| trigger_mode | Same immediate/rising/falling/either contract as capture_core |
| sample_valid/data/last | sys_clk stream, one 16-bit 0/1 sample per accepted beat, last on sample 1023; stable during backpressure |
| sample_ready | Downstream consumer acceptance; may stall indefinitely |
| done | One sys_clk pulse after the final stream handshake |
| error | Sticky FAILED state on malformed read framing; shared reset required |
| BASE_WORD_ADDR | 26-bit 16-bit-word address, aligned to 8, full 1024-word frame must fit in 64M words |
| MIG interface | Native UI, 26-bit app_addr, 64-bit data, 8-bit byte mask, BL8, two UI beats/burst, commands 000 write / 001 read |
| bridge request | One outstanding request, address/data latched on req_valid && req_ready |
| bridge response | One sys_clk pulse; caller must accept it. Top buffers result before streaming. Unaligned request returns protocol_error without MIG traffic. |

The bridge crosses request/acknowledgment toggles through two-flop ASYNC_REG
synchronizers. Address, payload, and result registers remain stable until the
handshake completes. The XDC bounds these bundled-data paths and cuts only the
first toggle synchronizer stages. Do not replace this with blanket asynchronous
clock groups: that would remove the data-path bounds. Reset must encompass both
endpoints and the MIG because resetting only the application can leave old MIG
commands queued. An unresponsive MIG leaves busy asserted; no unsafe timeout
recovery or automatic reuse of potentially stale read data is attempted.

## Vivado 2022.2 and portable commands

From `finalproject/`:

```sh
make test-ddr3       # Icarus if available, otherwise Verilator 5+
make project-ddr3    # create an independent GUI project
make synth-ddr3      # create project and synthesize native-UI top out of context
vivado build/ddr3/vivado/project/capture_ddr3.xpr
```

In the new GUI project, `capture_ddr3` is the design top and `tb_capture_ddr3`
is the simulation top. Run Behavioral Simulation (runtime all) to see the native
interface model; run Open Elaborated Design to inspect RTL. No extra source-file
selection is required. The existing HDMI XPR is not modified by these commands.
The scripts are written for Vivado 2022.2 but cannot be executed on Abo's machine.
Reports and checkpoint go in `build/ddr3/vivado/`. This is an OOC subsystem build,
not a bitstream-ready DDR3 PHY design. It has no fabricated MIG stub.

## Physical MIG integration still required

Follow the repository's `Urbana Board DDR3 in RTL designs.pdf`, especially pages
4–9, to generate the physical MIG and verify its example design first. The repo
currently contains no MIG XCI/PRJ or validated DDR3 pin constraints. Therefore a
reproducible full-board build cannot yet be supplied from these existing files.
Commit the generated MIG configuration and required pin constraints once created;
do not substitute an arbitrary board's MIG or guess package pins.

Required settings from the guide: native UI (AXI unchecked), x16 DDR3, BL8,
3000 ps nominal memory clock, 2:1 PHY/controller ratio, two bank machines,
differential system clock, reference-clock option No Buffer, fixed pinout validated
against the board XDC. The guide identifies C1/B1 for the differential input clock
and sets the MIG expected input to 102.564 MHz despite the actual 100 MHz source.
Consequently actual UI frequency differs from the nominal 166.7 MHz. Use the MIG
clock-generation/reference-clock wiring from its generated example design and
its generated constraints. Do not feed the existing N15 single-ended board clock
into the differential MIG input, or assume a 100 MHz reference is sufficient.

Connect the new top's UI ports to the generated MIG. Tie unused app_sr_req,
app_ref_req, and app_zq_req low; if app_hi_pri is exposed, tie it low. Route
ui_clk from MIG, keep sys_clk at 100 MHz, and coordinate arst with MIG reset/
ui_clk_sync_rst. Wire all physical DDR3 pins using MIG's validated pinout.
For the final board constraints replace the OOC clocks with the actual input and
MIG-generated clocks while retaining the CDC bounds relative to their periods.
Run the MIG example simulation and board calibration check before attaching this
client. Then check placement/routing timing and the CDC report in the full design.

Two guide details require clarification against AMD UG586:
- app_wdf_mask masks **bytes**, not 16-bit words. A one masks the byte off.
  This design writes all bytes with mask 0; it does not copy the guide's partial
  write example.
- The two-cycle late-data limit applies when write data follows the command.
  Queuing data before the command is supported and is the strategy used here.

References: the repo PDF pages 1–3 and 5–10;
[AMD UG586 command path](https://docs.amd.com/r/en-US/ug586_7Series_MIS/Command-Path),
[AMD UG586 write path](https://docs.amd.com/r/en-US/ug586_7Series_MIS/Write-Path),
[Urbana hardware](https://www.realdigital.org/hardware/urbana).

## Verification and remaining work

The deterministic FIFO model independently stalls command/write channels and
inserts read latency/gaps. The scoreboard derives samples from input history and
sample timing, checks every returned word, burst addresses, beat counts/end flags,
no traffic before calibration, and stable payloads while stalled. It tests repeated
frames, coordinated reset during a transaction, and malformed read-end handling.
This model verifies the client protocol, not analog DDR signaling, training,
refresh behavior, MIG internals, or physical timing. Verilator regression passed
six full 1024-sample roundtrips (three each at SAMPLE_DIV=8 and the production
SAMPLE_DIV=1000), plus reset/error scenarios on December 1. The production run
covered about 52 ms of simulated time. RTL lint also passed.

Update: `analyzer_dsp` now wires this stream into FFT/windowing and peak detection;
see [DSP notes](DSP.md). Still needed: generate/validate physical MIG and connect
a frame-safe pixel cache; fix/verify existing display CDC independently; full
board constraints, synthesis/implementation, timing, and hardware demonstration.
The existing `frame_buffer_cdc` was found to acknowledge publication immediately
and overwrite a single pixel buffer during later frames; it is not used by this
new DDR3 path and should not be treated as a proven tear-free display cache.
