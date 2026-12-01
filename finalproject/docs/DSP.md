# Spectrum processing — December 1, 2026

**Integration update:** the physical MIG is now checked in and connected in the board top.
See [current board notes](BOARD.md) for the authoritative build, wiring, display, and validation status.
The standalone subsystem instructions below remain useful for isolated verification.

## Delivered subsystem

`analyzer_dsp` connects the existing capture and DDR3 client to a complete
mean-removal -> Hann window -> 1024-point radix-2 FFT -> power -> peak pipeline.
The native MIG interface remains external; this work does not generate the DDR3
PHY or HDMI renderer. All DSP logic runs on the 100 MHz system clock. Only the
existing DDR3 bridge crosses into the MIG clock domain.

- `spectrum_core.sv`: signed real-sample DSP, independently testable.
- `logic_spectrum.sv`: maps captured 0/1 words to -16384/+16384 (Q1.15 +/-0.5).
- `analyzer_dsp.sv`: connects `capture_ddr3` readback directly to that adapter.
- `scripts/dsp_model.py`: coefficient generator, bit-exact integer model, separate
  floating-point recursive FFT, deterministic numerical fixtures. Standard library only.
- `scripts/test_dsp.py`: portable simulation and full-chain numerical comparison.
- `scripts/create_dsp_project.tcl`, `synth_dsp.tcl`: Vivado 2022.2 project/build entry points.

## Why this architecture

A sequential butterfly engine shares four real multipliers across all 5120
butterflies. Input, FFT workspace, and coefficient arrays use synchronous
BRAM/ROM templates. Products are registered and marked `use_dsp`. This aims for a
small Spartan-7 implementation instead of a large streaming FFT. Actual DSP48,
BRAM mapping, and timing must be checked in Vivado; attributes are not proof.

The core buffers one full input frame so it can subtract the mean *before*
windowing. Simply excluding bin zero is insufficient for a constant digital
signal: multiplying its DC level by a Hann window also produces nearby spectral
energy. Mean removal makes both constant-low and constant-high captures zero.

Windowed samples are stored at bit-reversed addresses, then an iterative
radix-2 decimation-in-time FFT produces natural-order output. A single memory
port handles A read, B read, A write, and B write in separate cycles, avoiding
ambiguous multiport inference. The engine pauses input while processing; DDR3
readback already supports ready/valid backpressure.

## Interface and numeric contract

| Item | Definition |
|---|---|
| Clock/reset | `clk` 100 MHz; `rst` active-high synchronous. `analyzer_dsp` locally synchronizes release of its shared asynchronous reset. |
| Input | 1024 signed 16-bit Q1.15 real samples; accepted only on sample_valid && sample_ready |
| Digital adapter | Bit 0 selects +/-0.5; capture words must be 0 or 1. Upper bits are ignored. |
| Input last | Required only on accepted sample 1023; premature or missing last enters sticky error state until reset |
| Mean | Signed sum in 27 bits; arithmetic shift by 10 (floor toward negative infinity) |
| Hann | Symmetric w[n]=0.5-0.5*cos(2*pi*n/1023), Q1.15, nearest-even quantization, clipped to signed 16-bit |
| Window product | 17-bit centered sample times 16-bit coefficient; shift right 15, then saturate to signed 16-bit |
| Twiddles | exp(-j*2*pi*k/1024), real/imag Q1.15; +1 clips to 32767, -1 is -32768 |
| Butterfly | Four signed 16x16 products; 33-bit complex sum/difference; arithmetic shift 15, then (A +/- rotated B) arithmetic shift 1 and saturate |
| FFT scaling | Divide by two at every stage: final result approximates DFT(windowed, centered input)/1024 |
| Output | 513 natural-order bins 0..512, including DC and Nyquist; signed complex parts and unsigned 33-bit re^2+im^2 |
| Output handshake | spectrum_valid && spectrum_ready; payload/bin/last stable while stalled; last on bin 512 |
| Power units | Raw squared integer FFT counts, equivalent to fractional scaling 2^-30; no amplitude calibration, Hann-gain correction, one-sided doubling, or logarithm |
| Peak | Largest power among bins 1..512; strict greater-than chooses lowest bin on a tie; all zero returns bin/power/frequency zero |
| Frequency | Rounded integer Hz: (peak_bin*100000+512)>>10; assumes actual capture rate 100 kS/s |
| Peak completion | peak_valid (standalone) / done (integrated) pulses for one clock after final output acceptance; fields remain until next frame begins |
| Frame ownership | One frame at a time; no overlap or simultaneous readout of old FFT results during the next transform |
| Reset/error | Reset discards partial frame/result; RAM contents are not cleared. All locations are overwritten before use. |

Use +/-0.5 input headroom (as the digital adapter does) to avoid clipping after
mean removal. Larger generic input excursions are accepted but may saturate;
they are not promised distortion-free. Every signed shift truncates toward
negative infinity; no hidden floating-point arithmetic exists in RTL.
Frequency resolution is 100000/1024 = 97.65625 Hz/bin. Off-bin signals select the
strongest bin; no frequency interpolation is implemented. A peak is not a
confidence or tone detector, and noise/impulses may still produce a maximum bin.

After the last sample handshake, no-stall processing uses 3072 window clocks,
46080 butterfly clocks, 2052 output clocks, and one completion clock: 51205 clocks
(about 0.512 ms at 100 MHz). Downstream stalls extend this. Acquisition and DDR3
transfer time are additional. SAMPLE_DIV=8 is used in the chain test to accelerate
capture; hardware uses 1000 and frequency conversion remains defined for 100 kS/s.

## Run and inspect in Vivado 2022.2

From `finalproject/`:

```sh
make test-dsp
make project-dsp
make synth-dsp
make synth-analyzer
vivado build/dsp/vivado/spectrum_core/project/spectrum_core.xpr
# Integrated native-MIG acquisition plus DSP:
vivado build/dsp/vivado/analyzer_dsp/project/analyzer_dsp.xpr
```

`project-dsp` creates the standalone GUI project; `synth-analyzer` creates the
integrated one and synthesizes it out of context. Each project's simulation top
is the standalone DSP numerical smoke test using a bin-37 cosine by default.
Select Run Behavioral Simulation (runtime all) or Open Elaborated Design. The
full-chain regression runs separately via `make test-dsp`.

Scripts generate fixtures automatically, register ROM .mem files as project
sources, and register the smoke-test memories as simulation sources. RTL uses
relative ROM basenames; portable tests copy the ROMs into their build working
directory. Batch synthesis sets its working directory to the source ROM directory.
No hard-coded host paths or manual GUI source additions are required. Do not
launch a bare simulation from an arbitrary directory without staging its .mem files.

The synthesis script checks for DSP48 and block-RAM cells and writes utilization,
timing, CDC, and checkpoint artifacts beneath `build/dsp/vivado/<top>/`. It does
not assert timing closure solely because synthesis succeeded. Vivado is not
installed locally: these scripts still require execution/validation on Juniper's
Vivado 2022.2 system. Integrated OOC constraints reuse the DDR3 bundled-data CDC
bounds; full board constraints still belong to the MIG/HDMI integration.

## Verification completed

Verilator 5.38 executed ten signed numerical cases: zero, positive/negative DC,
impulse, bin-centered cosine, off-bin sine, two tones, Nyquist, square wave, and
seeded noise. Every complex output and power bin is compared against Python's
integer model. The integer model is independently compared to a floating FFT;
maximum measured difference across these cases is under 8 output integer LSBs
(test limit 16). Peak bins/frequencies/powers are checked as well.

Three additional cases exercise the actual digital adapter: low, high, and square
wave. Each case runs two successive frames without reset, resets during a third
transform, completes a fresh frame, and tests premature/missing last markers.
Input bubbles and output stalls are exercised, with stable-payload assertions.

The full `analyzer_dsp` test drives a square wave through capture, a stalled
native-MIG memory model, DDR3 readback, the digital adapter, and FFT. It checks
stream framing and compares every output bin and peak against Python using the
accepted DDR3 samples. This complements the independent capture/DDR3 regressions;
it is not a simulation of the physical DDR3 chip or MIG training.

Still required: execute Vivado synthesis and inspect DSP/BRAM usage and 100 MHz
timing; connect Juniper's physical MIG; buffer spectrum/waveform frames safely
for the pixel domain; draw spectrum bars/frequency text; full-board implementation
and hardware validation. No display output is claimed by this DSP push.
