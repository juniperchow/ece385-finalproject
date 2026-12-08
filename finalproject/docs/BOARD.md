# Urbana continuous DDR3 analyzer — December 6, 2026

## Current behavior

The physical top `mb_hdmi_top` continuously samples one digital probe at 100 kS/s
while DDR3 writes, readback, FFT processing, and 720p display updates proceed.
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
| SW0 = 0 | Live continuous recording; FFT/display use a recent complete DDR frame. |
| SW0 = 1 | Finish the current 1024-sample capture frame, drain writes, then freeze. |
| SW10:1 | Binary chronological playback index, SW1 is bit 0. 0 = oldest, 1023 = newest when full. Out-of-range indices clamp to newest available. |
| LED0 | DDR3 calibrated. |
| LED1 | Sticky acquisition/DDR/DSP fault; reset to recover. |
| LED2 | Acquisition enabled in live mode (may stay on while finishing a freeze request). |
| LED3 | Toggles after each completed FFT; rapid flicker is normal. |

Switches pass through two-flop synchronizers, then the entire vector must remain
unchanged for 20 ms before it is applied. Selection is latched per read frame;
changing switches never mixes two frames within one FFT. Freezing can take an
additional capture-frame interval and outstanding memory-transfer time. The next
published result identifies its mode: LIVE, WAIT (freeze requested), PLAY, or FAIL.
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
sampling independently. Status values and graph contents are published together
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

Board XDC uses explicit pin statements, including all eleven switches and four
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
