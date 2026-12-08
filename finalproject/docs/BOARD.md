# Urbana DDR3 analyzer — December 8, 2026

## Current behavior

The physical top `mb_hdmi_top` continuously samples one digital probe at 100 kS/s
with SW0 and SW11 low while DDR3 writes, readback, FFT processing, and 720p
display updates proceed. SW11 adds a single-shot, edge-triggered capture mode.
The trigger frame is automatically selected and held for inspection.
The old stop/capture/transfer controller is retained for its standalone tests but
is no longer the board acquisition path.

```
probe -> synchronizer -> 2048-word BRAM FIFO -> priority DDR writer
                                                    |
                                      2 MiB circular DDR3 history
                                                    |
                              latest complete / selected frozen frame
                                      |                         |
                                waveform cache            mean/Hann/FFT
                                      |                         |
                                  double-buffered display + status text
                                                    |
                                               720p HDMI
```

The capacity is 1,048,576 **16-bit sample words**, or 1024 frames of 1024 samples:
about 10.486 seconds at 100 kS/s. Each word still contains one digital sample in
bit 0 and zero padding; this is not a 16-channel or analog acquisition system.
BRAM staging occupies 4 KiB; the full 2 MiB word history resides in external DDR3.
Live writes wrap and replace the oldest data. Freeze preserves the full history.

## Build and verification

From `finalproject/`, with Python 3 and Icarus Verilog or Verilator 5+:

```sh
make test-history       # million-sample ring, stalls/wrap/playback/errors, Python FFT comparison
make test-trigger       # both edge polarities, UART golden samples, rearm/cancel/wrap/drain
make test-board         # snapshot ownership, timing, controls/text, top port checks
make test-board-system  # full custom toplevel with functional clock/native-UI substitutes
make test-dsp           # existing independent numerical FFT regression
make synth-board       # Vivado 2022.2 synthesis, I/O checks, timing/CDC reports
make bitstream-board   # regenerate project/IP, synthesize, place/route, bitstream
```

`python3 scripts/test_history.py --quick` omits the million-sample and production
sampling-divider cases; it retains a small wrapping ring and new recorder/DSP
integration. The full test uses a faster sampling divider for the million-sample
case, plus the production divider 1000 on a smaller ring. Both use independent
UI/system clocks and randomized command/data/read/consumer stalls.

For GUI work, run `make project-board`, then open
`build/board/project/urbana_analyzer.xpr`. Close that generated project before
rebuilding: each board build recreates it. Source RTL, ROMs, constraints, HDMI HDL,
and MIG configuration are all in this checkout. The root `finalproject.xpr` also
contains the new files. After pulling, rebuild rather than reuse old synthesized
checkpoints or Clocking Wizard output products.

Passed portable checks cover all DDR write words, contiguous sample cadence,
ring wrap, oldest/middle/newest playback, freeze/resume, calibration gating,
transaction reset, overflow, malformed read responses, and all 513 FFT bins
against the Python model. The status formatter checks the full 32-bit decimal
range and the switch controller checks settling. The full custom-top test covers
live capture, FFT, frame-boundary publication, playback selection, resume, and
error display together.

**These tests do not verify the Xilinx DDR PHY/calibration, clock locking, physical
routing, or HDMI serialization. Vivado synthesis/resource fit, timing closure,
DRC, and physical-board operation still require Juniper's environment.**
The build reports are under `build/board/`; do not program a timing-failing image.

## Controls and screen

| Connection | Behavior |
|---|---|
| Probe: PMOD A JA1_P, FPGA F14 | 0–3.3 V digital input; connect common ground. Do not apply 5 V. |
| BTN0, J2 | Active-high reset: clears counters/history validity and restarts MIG/application. |
| SW0 = 0, SW11 = 0 | Live continuous recording; FFT/display use a recent complete DDR frame. |
| SW0 = 1 | Cancel trigger mode; finish the current 1024-sample capture frame, drain writes, then freeze. |
| SW10:1 | In manual PLAY mode: binary chronological playback index, SW1 is bit 0. 0 = oldest, 1023 = newest when full. Out-of-range indices clamp to newest available. |
| SW11 = 1, SW0 = 0 | Arm one edge-triggered capture. Wait for ARMF/ARMR, then apply the event. TRIG automatically holds the new frame; SW10:1 is ignored in TRIG. Lower SW11 to return to live/rearm. |
| SW12 | Edge polarity: 0 = falling (UART start bit), 1 = rising. Latched when arming; select before raising SW11. |
| LED0 | DDR3 calibrated. |
| LED1 | Sticky acquisition/DDR/DSP fault; reset to recover. |
| LED2 | Acquisition enabled; off while armed or frozen, on while capturing/finishing a frame. |
| LED3 | Toggles after each completed FFT; rapid flicker is normal. |

Switches pass through two-flop synchronizers, then the entire vector must remain
unchanged for 20 ms before it is applied. Selection is latched per read frame;
changing switches never mixes two frames within one FFT. Freezing can take an
additional capture-frame interval and outstanding memory-transfer time. The next
published result identifies its mode: LIVE, WAIT (freeze/trigger preparation or
post-trigger completion), ARMF/ARMR (waiting for falling/rising edge), TRIG (held
trigger frame), PLAY (manual history), or FAIL.
After resume, the ring resumes writing; frozen wall-clock time is not represented
in the sample index (no timestamp storage). Reset first if a new independent recording
is desired. Frozen frame selection is manual playback, not automatic scrolling.

The monitor displays a 1280x720 image at nominal 60 Hz: green high/low waveform,
blue logarithmic power bars, frequency-axis endpoints, numeric peak Hz, accepted
sample count, dropped-sample count, committed history-frame count, and view index.
The waveform spans 1024 samples (~10.24 ms). Spectrum bins 0..511 span approximately
0..50 kHz; Nyquist bin 512 participates in peak detection but is not drawn.
Frequency spacing is 97.65625 Hz; the displayed integer peak is bin-derived, not
an interpolated frequency measurement. DC mean removal suppresses constant inputs.
Bar heights are coarse logarithmic power, not calibrated dB.

The display selects recent frames at its own cadence. **Not every recorded frame
is FFT-processed**, and this selection is not acquisition loss. The recorder keeps
sampling independently in LIVE mode. Status values and graph contents are published together
in vertical blanking, so counters update at the display rate rather than every
sample. SAMPLES counts accepted samples, including those still staged; HISTORY
counts fully committed DDR frames. While replacing a full ring slot, HISTORY may
briefly be 1023; after a clean freeze it is 1024.

## Interface and ownership decisions

| Item | Contract / reason |
|---|---|
| `history_recorder` | System-clock-only sampler, FIFO, write/read arbitration and ring ownership. |
| `recorder_ddr3` | Wraps recorder and existing one-outstanding-BL8 CDC bridge; resets both domains. |
| Ring address | 20-bit word index, zero-extended to bridge 26-bit and MIG 27-bit address. Low three bits zero per BL8. |
| BRAM FIFO | 2048 x 16, synchronous read, no RAM reset; reader assembles eight words per request. Provides about 20 ms staging, not an unlimited stall guarantee. |
| Writer priority | At each burst boundary, queued writes precede reads unless the write would overwrite the pinned read frame. |
| Committed frames | A slot becomes valid only after all 128 BL8 write responses; invalidate oldest before overwriting its first burst. |
| Read protection | The active read frame is pinned until all 1024 samples are accepted. Slow consumers can eventually exhaust staging, but cannot silently tear a frame. |
| Freeze | Sampling stops only on a 1024-sample boundary; frozen asserts after staging and outstanding writes drain. |
| Trigger interface | `trigger_mode` and `trigger_rising` are synchronized system-clock controls; tie both low in continuous-only clients. Outputs `trigger_armed`, `trigger_captured`, and `trigger_edge_rising` report waiting, fully committed shot, and latched polarity. |
| Single-shot trigger | System-domain edge detection uses the existing two-flop probe synchronizer. Finish/drain the live frame before arming; wait without sampling; edge becomes sample 0, followed by 1023 samples at the regular divider interval. No pre-trigger samples in this frame. |
| Trigger ownership | Assert capture complete only after FIFO and DDR writes drain. Read the newest committed frame regardless of the playback selector; hold until cancel/reset. SW0 overrides trigger mode. |
| Arm/cancel | SW11 is a debounced level; leave high to hold one capture, lower then raise to rearm. Polarity is latched at arm. Cancel during a shot returns to live, or finishes the partial frame before manual freeze if SW0 is high. |
| Acquisition gaps | LIVE is continuous. Manual freeze and armed waiting pause acquisition; the sample counter contains no wall-clock gap timestamps. |
| Frame request | The board holds frame_start until frame_ready accepts it, so concurrent DDR writer scheduling cannot lose a one-cycle read request. |
| Overflow | The first unaccepted sample increments DROPPED to 1 and latches fault, stopping acquisition. It is an explicit stop-on-loss detector, not a counter of all samples after failure. |
| Protocol fault | Malformed read responses stop the recorder. Reset is required; a failed transfer is not reported as a valid recording. |
| Metadata CDC | ASCII status occupies hidden-bank cache addresses 1792..2047 and shares the waveform/spectrum publication handshake. No asynchronous counter bus goes directly to pixels. |
| Decimal conversion | Parallel iterative double-dabble conversion takes 32 clocks, avoiding a long combinational decimal conversion path. |
| Font | Checked-in 8x16 ASCII `.mem`, optionally regenerated by `scripts/gen_font.py` using Pillow's built-in bitmap font. Normal builds do not need Pillow. |

## Clock/IP and constraints

N15's 100 MHz oscillator enters one IBUF. The video MMCM takes that direct I/O
path with `No_buffer` Clocking Wizard input and ZHOLD compensation; a BUFG supplies
the acquisition/DSP clock and the reference PLL. PLLE2_ADV uses BUF_IN compensation
and generates 200 MHz for MIG IDELAY reference (100 x 10 / 5). Video settings remain
74.25/371.25 MHz. This preserves the REQP-1712 correction; no dedicated-route or
DRC-severity overrides are used.

MIG retains Juniper's checked-in native x16/64-bit-UI, BL8, 2:1 configuration,
Internal Vref, strict ordering, differential C1/B1 clock, no chip-select port.
Its course-guide 102.564 MHz setting retains the conservative 9.75 ns constraint
for the actual 100 MHz input. MIG-generated constraints own DDR3 pins/PHY timing.
Reset or loss of clock lock resets MIG and the application together; custom-domain
reset release is synchronized. Never independently reset a client with an old MIG
transaction outstanding.

Board XDC uses explicit pin statements, including all thirteen switches and four
LEDs. General Tcl validation is in `check_board_constraints.tcl`, not inside XDC.
The script checks actual port properties and CDC register collections after
synthesis. CDC constraints bound bundled DDR payload paths and cut first-stage
synchronizers/reset assertion paths; there are no blanket asynchronous-clock cuts.
HDMI RTL is checked in under `ip/hdmi/` with its license; no external IP repository
is required.

Pin reference: [Real Digital Urbana master XDC](https://www.realdigital.org/downloads/1f07b1146ec59e165634a5b6c782a17d.txt).
Clock reference: [AMD UG472](https://www.amd.com/content/dam/xilinx/support/documents/user_guides/ug472_7Series_Clocking.pdf).

## Suggested 3–4 minute demo of main features. Demonstrates feature parity with the project proposal

1. Start with SW0 down, selector zero, a safe 1 kHz square-wave input, and calibrated
   LED0. Explain the waveform, spectrum/harmonics, bin resolution, and zero drops.
2. Record for at least 12 seconds; change the source from 1 kHz to 4 kHz around
   second 6. Point out SAMPLES exceeding 1,048,576 while the display stays live.
3. Raise SW0 and wait for PLAY with HISTORY 1024 and DROPPED 0. Set SW10:1 all down
   for oldest history, then all up for newest. Their peaks should show the earlier
   and later frequencies. This demonstrates retained DDR history beyond staging.
4. Lower SW0 and show recording resumes. Explain the FIFO, native MIG transfers,
   FFT, and pixel-domain bank handshake. Both teammates should rehearse this flow.

A zero drop count does not itself prove error-free physical DDR data. Confirm
hardware calibration, timing, stable known-input readback and changing-history
playback before recording the final video. Signal-generation hardware is external;
no test pattern generator is connected to the board probe by this change.

## December 7 simulator portability correction

Declare `frame_ready` before the continuous assignment that uses it in the history
testbench. Icarus 13 rejected the previous forward reference under
`default_nettype none`; Verilator had accepted it. This changes no hardware RTL.
Icarus `.vvp` outputs and Verilator executables now have separate names, avoiding
file/directory collisions and stale executables when switching simulators.
Icarus 13 passed `test_history.py --quick` (including Python FFT comparison) and
`test_board.py`; the million-sample and full-board testbench configurations also
elaborated. The full-capacity execution results above were obtained with Verilator.

## December 8 peak-label correction

Move the five peak-frequency digits one column right to match the text template.
The previous overlay replaced the separating space and left a trailing zero
(e.g. 195 Hz appeared as `PEAK001950 HZ`). This fixes display formatting only;
FFT computation and frequency conversion are unchanged. The text test now checks
complete labels, including spaces and units, at 0, 195, 2500 and 50000 Hz.

For manual capture testing, `VIEW 0000` is the oldest retained frame. With a full
1024-frame history, set SW1 through SW10 high for newest (`VIEW 1023`), keeping
SW0 high to stay frozen. Browse the frozen history to locate sparse UART bursts;
SW0 is a freeze control, not an edge-trigger arm control.

## Single-shot UART hardware test

1. Pull the latest source and rebuild with `make bitstream-board` in Vivado 2022.2.
   Program the newly generated bitstream; an older bitstream has no SW11/SW12 trigger.
2. Keep the existing probe connection on F14. Set the transmitter to **9600 baud,
   8 data bits, no parity, 1 stop bit** and leave it idle high. Sampling remains
   100 kS/s: 10 microseconds/sample, roughly 10.4 samples/bit at 9600 baud. At
   115200 baud the 8.68-microsecond bits are shorter than one sample; triggering
   does not fix that undersampling. This feature is a waveform capture, not a UART decoder.
3. Set SW0 low, SW11 low and SW12 low. Set SW1–SW10 anywhere (zero is convenient).
   Raise SW11 and wait for **ARMF**. SAMPLES stops while waiting; LED0 stays on,
   LED1 stays off, and LED2 turns off. The old graph may remain visible until the
   new capture arrives. No timeout or automatic trigger is used.
4. Send **one uppercase U**, without timing SW0. Expect **TRIG**, exactly 1024 new
   accepted samples, DROPPED 0, and the newest frame automatically selected.
   Its start-bit low begins at the left edge; alternating high/low bits occupy
   roughly the first 104 samples, followed by idle high. The spectrum is for this
   short burst and is not a baud-rate measurement. Graph and count remain stable
   even if more characters arrive. DDR commit and the next display refresh add latency.
5. Lower SW11, wait for LIVE, then raise it and wait for ARMF to capture another
   character. Allow the switches to settle (20 ms) on each change. For rising-edge
   testing, lower SW11, set SW12 high, then raise SW11 and wait for **ARMR**.
   An idle-high UART must remain armed until a new low-to-high transition occurs.
6. To browse the saved history without resuming acquisition, first raise SW0.
   This changes TRIG to PLAY and enables SW1–SW10 selection. Lower SW11 while
   SW0 remains high. Lower SW0 when ready to resume LIVE. Reset returns to the
   mode selected by the physical switches; put SW11 low for normal startup.

Report ARMF/ARMR -> TRIG, SAMPLES before/after the shot, DROPPED, the visible
waveform, whether further input changes the held frame, and rearm/resume results.

SW11 is A6 and SW12 is C7, both LVCMOS25, verified against the official
[Urbana master constraints](https://www.realdigital.org/downloads/1f07b1146ec59e165634a5b6c782a17d.txt).
No new clock domain, vendor IP, or MIG wiring is introduced. Post-trigger-only
capture keeps each shot aligned to a DDR history frame, allowing the existing
BL8 transfer, FFT framing, and display-bank CDC to remain in use.

### Verification of the trigger change

`test-trigger` uses the existing native-MIG model with independent system/UI
clocks and randomized stalls. Python generates all 1024 expected samples for one
9600-baud U; the bench checks the sample phase/cadence, every DDR write word and
readback sample. Cases cover both polarities, static/opposite edges, latched
polarity, no automatic retrigger, rearm, cancel, manual playback, arming mid-frame,
ring wrap, delayed DDR commit, and reset while armed or capturing.

The full custom-board simulation checks the ARMF/ARMR/TRIG display transitions,
every displayed UART sample, FFT peak against Python, held-frame stability and
return to LIVE. It also retains the existing manual playback and error-display
checks. These use functional native-MIG and clock substitutes; Vivado 2022.2
synthesis, timing and the new trigger behavior on physical hardware remain to be
verified by rebuilding and running the test above.

Local results for this change: `test-trigger` passed with Icarus 13 and Verilator
5.38 at divisors 32 and 1000; `test-board` passed with Icarus; `test-board-system`
passed with Verilator; full `test-history` passed with Verilator, including the
1,048,576-sample ring and Python comparison of all 513 FFT bins. The quick history
suite also passed with Icarus. No Vivado run was performed locally.
