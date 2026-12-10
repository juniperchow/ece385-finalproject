# Demo runbook and TA briefing — December 9, 2026

Target: 3–4 minutes Demonstrates feature parity with the project proposal. Abo narrates capture/DSP; Juniper operates switches and explains DDR/display. Swap roles in rehearsal so both can explain the full path. The strongest evidence is **different old/new signals recovered after the transmitter stops**, followed by **one byte captured without manually timing freeze**.

## Before recording — do this once

- Use the current trigger-enabled bitstream. Build/program before the video, not during it. use built in NOR flash in RealDigital devboard to self program. Generate mcs memory configuration file in Vivado. Program with hardware manager or openFGPAloader. `make bitstream-board` rebuilds the Vivado 2022.2 project; the generated bitstream is under `build/board/project/urbana_analyzer.runs/impl_1/mb_hdmi_top.bit`.
- Existing connection: external adapter's 3.3 V TTL TX to F14 (Pmod A pin 1), common ground, HDMI monitor. The helper selects the external adapter; the Urbana programming port is not necessarily that adapter. Close other serial terminal programs before opening it.
- Put SW0–SW12 low, press/release BTN0, confirm LED0 on, LED1 off, LIVE, DROPPED 0. Leave unrelated switches alone.
- Rehearse ARMF -> TRIG, exactly +1024 SAMPLES, held waveform and rearm on the new hardware image. These trigger behaviors passed simulation; the user has confirmed live/history/manual playback on hardware, but has not yet reported the trigger hardware result.
- Frame the monitor and switches. Keep terminal commands visible in a small inset if practical; don't film minutes of compilation. Keep an implementation timing report and the test PASS output available for questions.

From `finalproject/` on Linux/macOS (Python 3 standard library; no pip installation):

```sh
make test-demo
python3 scripts/demo_uart.py --list
python3 scripts/demo_uart.py --port /dev/ttyUSB0
```

Replace `/dev/ttyUSB0` with the external adapter shown by `--list` (on macOS often `/dev/cu.usbserial-...`). The helper sends input stimulus, not FPGA commands. Each menu command is followed by Enter. `--dry-run` rehearses the menu without opening hardware; `--check` checks ideal tone predictions with the project's Python FFT model.

| Command | Source behavior | What to show |
|---|---|---|
| `l` | Repeated U, 2400 baud, 8N1 | Nominal 1200 Hz square wave; ideal peak bin 12, displayed 1172 Hz |
| `h` | Repeated U, 9600 baud, 8N1 | Nominal 4800 Hz square wave; ideal peak bin 49, displayed 4785 Hz |
| `s` | Stop sending | Idle high; old history remains available |
| `u` | Exactly one U at 9600 baud, no newline | A single trigger event after ARMF/ARMR |
| `d` | 12 seconds low pattern, then 3 seconds high; continues high while awaiting your freeze confirmation | Guided DDR history proof |
| `q` | Exit | Close the adapter |

Repeated U is alternating serial bits, so its fundamental is baud/2, not baud. USB/host gaps between blocks can perturb individual frames; these peak values are ideal predictions, not exact hardware acceptance limits. Rehearse both patterns. A single isolated U has a broad spectrum and is not a frequency-calibration source.

## Camera script — approximately 3:40

### 0:00–0:25 — introduce the instrument

**Action:** All controls low, LIVE. Type `l` and Enter; allow a second for display update.

**Abo:** “This is our FPGA logic analyzer with spectrum analysis on the Urbana board. It samples one digital input 100,000 times per second, records the history in external DDR3, and shows both the waveform and its frequency content over HDMI. The input is real UART activity from this USB adapter.”

### 0:25–0:55 — show a measurable change

**Action:** Point at the low-pattern peak, then type `h` and Enter. Point at the faster waveform and higher peak.

**Abo:** “The green trace is the sampled logic level. The blue plot is a 1024-point fixed-point FFT after removing the mean and applying a Hann window. Changing the input shifts the dominant frequency from about 1.2 kilohertz to about 4.8 kilohertz. Our bins are about 98 hertz apart, so the numerical readout is quantized.”

Do not call the trace an analog voltage measurement or promise calibrated spectrum amplitudes.

### 0:55–1:35 — prove long recording and wraparound

**Action:** Type `d` and Enter. While its 15-second sequence runs, explain memory. At **FREEZE NOW**, raise SW0 within five seconds. Wait for PLAY, then press Enter in the terminal to stop the source. Do not reset. SW11 stays low.

**Juniper:** “A small BRAM FIFO absorbs memory delays, but the long recording lives in DDR3. We retain 1,048,576 samples, about 10.5 seconds, using two mebibytes of external memory. The count keeps increasing when the circular buffer fills because new data replaces the oldest history. We’re now recording two different signals, then freezing the memory.”

**Show:** SAMPLES above 1,048,576 after at least 10.5 seconds since reset; DROPPED 0; HISTORY 1024 once frozen. HISTORY may show 1023 during live replacement; that is expected.

### 1:35–2:10 — the strongest memory demonstration

**Action:** Source is now stopped. Keep SW0 high. Set SW1–SW10 all low: VIEW 0000 should show the earlier low pattern. Set SW1–SW10 all high: VIEW 1023 should show the later high pattern. Wait about a second after each selection.

**Juniper:** “The source has stopped, but we can recover both the earlier and later signals from memory, including their spectra. This is historical DDR readback, not just a frozen screen. The retained sample storage exceeds the FPGA’s total block RAM capacity.”

**Important:** If you missed the freeze cue by many seconds, the low pattern may have been overwritten. Resume and repeat `d`; do not pretend that two identical frames prove retention of different inputs. A frame intersecting a host transmission gap may have a less clean peak; adjacent history indices can show a cleaner frame.

### 2:10–3:00 — one-shot capture without hand timing

**Action:** Type `s` and Enter. Lower SW1–SW10, SW0 and SW12; keep SW11 low. Wait for LIVE. Raise SW11 and wait for **ARMF**. Note SAMPLES. Type `u` and Enter once.

**Abo:** “Now we arm on a falling edge, which catches the UART start bit. It can wait indefinitely for the event. I send just one character, and the FPGA automatically records 1024 samples, commits them to DDR, and holds that new frame. We no longer need to flip a switch at precisely the right moment.”

**Show:** ARMF -> TRIG, +1024 SAMPLES, DROPPED 0, pulses near the left followed by idle high. Type `u` again and show that the held frame and count do not change.

**Abo:** “Additional input does not overwrite this single shot. This is a post-trigger capture; there are no pre-trigger samples in this frame.”

### 3:00–3:25 — rearm or show the other polarity

**Action:** Lower SW11, wait for LIVE. Set SW12 high, then raise SW11. Wait for **ARMR**. Type `u` once. Show TRIG again. If short on time, repeat falling-edge capture instead.

**Abo:** “We can rearm and select either rising or falling edge. The selected edge is latched when arming, and each shot is held until we release it.”

### 3:25–3:45 — finish with evidence

**Action:** Lower SW11, SW12 and SW0; type `l` to restore an active LIVE display. Show a prepared PASS-output screenshot if time permits.

**Juniper:** “We tested sample timing, memory stalls and wraparound, triggering, and readback with self-checking simulations. FFT results are checked against Python, and the display receives complete frames through a clock-domain handshake. Our hardware demonstration shows live recording, retained history, and event capture working together.”

Only say the last sentence after those features pass your rehearsal. Both people should be able to explain their actual contributions without claiming work they cannot explain.

## TA questions — concise answers to rehearse

| Likely question | Answer |
|---|---|
| Why use DDR when a frame is only 1024 samples? | A frame is just the processing/display unit. DDR retains 1024 such frames: 2 MiB, around 10.49 seconds. The BRAM FIFO is only 2048 words/4 KiB. |
| Does that really exceed all available BRAM? | The checked-in implementation report lists 75 available 36-Kibit tiles, totaling 337.5 KiB. Our 2 MiB history exceeds that. Recovering distinguishable old/new signals supports actual memory use; a counter alone would not. |
| Is acquisition real time? | LIVE sampling continues independently of FFT and display. We process selected recent complete frames, not every recorded frame. Armed waiting and frozen playback intentionally pause acquisition. |
| Why does HISTORY show 1023? | An old slot is invalidated before replacement; the new frame becomes valid only after all its writes complete. Frozen full history has 1024 frames, indexed 0–1023. |
| What happens when DDR stalls? | The BRAM FIFO absorbs temporary delays and writes have priority. If it fills, the first lost sample increments DROPPED and latches a fault; we stop rather than present discontinuous data as valid. |
| What exactly triggers? | A new selected transition on the synchronized input. We finish/drain the current live frame, arm, detect the edge, and record it as sample zero. Then 1023 more samples follow at 10-microsecond spacing. |
| Is there pre-trigger capture or UART decoding? | No. This version has one digital channel and a post-trigger window. It displays sampled UART logic levels; it does not decode characters or measure analog amplitude. |
| Why 9600 rather than 115200 baud? | Samples are 10 microseconds apart. A 9600-baud bit lasts about 104 microseconds; a 115200-baud bit lasts only 8.68 microseconds, so transitions can be missed. Triggering does not increase sampling bandwidth. |
| Why is the repeated-U tone half the baud rate? | U is 0x55. With start/stop bits in 8N1, repeating it alternates low/high every bit. One full period spans two bits. |
| Why isn't the displayed peak exactly 1200 or 4800? | FFT spacing is 100000/1024 = 97.65625 Hz. We report the strongest bin, without interpolation. Nearest bins are 1172 and 4785 Hz after rounding. |
| Why the Hann window? | It reduces leakage caused by finite records, at the expense of a broader main lobe. Mean removal before windowing suppresses the digital input's DC component. |
| How is the FFT implemented? | A sequential 1024-point radix-2 engine, ten stages and 5120 butterflies. Signed fixed-point coefficients and multipliers avoid floating-point hardware. Each stage divides by two to control growth. |
| What does the blue height mean? | A coarse logarithmic mapping of real-squared plus imaginary-squared FFT power. It is not calibrated dB or voltage. Square waves also contain harmonics. |
| Why use 16-bit words for one bit? | It simplifies the existing memory/DSP interface; only bit zero holds the probe value. It costs memory efficiency. Packing bits is a possible extension, not something implemented here. |
| How do you handle CDC? | Two-flop synchronization for the probe/switches; debouncing for switches. Request/response handshakes protect transfers to MIG. Double-buffered display memory and a publish/acknowledge handshake switch visible banks at vertical blanking. |
| How do you stop memory or display tearing? | A frame being read is protected from overwrite. Display updates go to the hidden bank, and the pixel side changes banks only at a frame boundary. |
| How do you know it's correct? | Numerical FFT comparison, independently generated UART sample expectations, randomized memory/readback stalls, wrap/reset/error tests, plus the actual hardware demonstrations. Model tests do not prove physical DDR signal integrity or routed timing. |
| What resources does it use? | The latest checked-in placed report at commit 8935035 lists 5176 LUTs, 4278 registers, 3.5 BRAM tiles and 8 DSPs. Quote your latest build if it differs. Do not confuse synthesis attributes with measured mapping. |
| Did timing close? | Show the current routed timing report's setup/hold slack and DRC results. The checked-in utilization report does not answer this; do not invent WNS/WHS or infer closure just because video works. |
| What would you add next? | Pre-trigger history, zoom/cursors, more channels or packed storage, and a faster sample mode with matching FFT frequency scaling. |
| What did each of you do? Did you use AI? | Describe your actual work and assistance accurately. AI assisted implementation, test development and debugging in this workflow. Explain the decisions you reviewed and the tests you ran; don't claim all code was written unaided. |

## If something goes wrong during rehearsal

- **No ARMF/ARMR:** confirm the trigger-enabled bitstream, SW0 low and SW11 high; wait for debounce/display update. Switches still high after reset select the same mode again.
- **ARMF stays forever:** make sure the helper owns the adapter wired to F14 and `u` really sends. Static idle high is supposed to stay armed.
- **TRIG graph barely visible:** at 9600 baud the byte occupies only about 104 of 1024 samples. Look at the leftmost tenth. The remaining interval is idle high.
- **Old and new history look identical:** redo `d` and freeze promptly at its cue. Confirm VIEW changes between 0000 and 1023 while SW0 stays high.
- **Tone peak fluctuates:** host/USB block gaps can affect frames. Rehearse and inspect another frame. Use a lab square-wave source only if already available and verified at the input's safe logic levels; don't improvise new wiring during the recording.
- **FAIL, LED1 or nonzero DROPPED:** stop the demo and diagnose/reset during rehearsal. Don't describe that run as lossless.
- **Trigger hardware has not passed yet:** use live/history/playback as the demonstrated result and label trigger results as simulation-only. Do not present an intended feature as a hardware pass.

The helper's offline checks verify byte framing, ideal FFT peaks, menu sequencing and POSIX terminal configuration/transport. The PTY test mocks tcdrain because macOS PTYs can block on it; actual USB timing and electrical output still require the rehearsal.
