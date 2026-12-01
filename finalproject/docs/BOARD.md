# Cohesive Urbana board integration — December 1, 2026

## One board-level design

`finalproject.srcs/sources_1/new/toplevel.sv` (`mb_hdmi_top`) now connects:

```
probe -> capture BRAM -> real MIG native UI -> DDR3 -> readback stream
                                                      |          |
                                                waveform cache   mean/Hann/FFT
                                                                 |
                                                           spectrum cache
                                                      |          |
                                                frame-boundary publication
                                                         |
                                                  720p HDMI renderer
```

The top instantiates `capture_ddr3` and `logic_spectrum` separately to tap the
DDR3 readback stream into the waveform cache. This is the same processing chain
as `analyzer_dsp`, with a display consumer and physical IP connections added.
There is no second standalone capture engine and no MIG example traffic generator.
The waveform on screen is sourced from DDR3 readback, not from the input directly.

## Build / GUI

Use Vivado **2022.2**, Python 3, and this source checkout:

```sh
cd finalproject
make test-board       # snapshot CDC simulation, 720p timing, top port elaboration
make test-dsp         # full numerical DSP and native-MIG-model chain tests
make project-board    # fresh full-board GUI project, generates Xilinx IP
vivado build/board/project/urbana_analyzer.xpr
make synth-board      # fresh board project + synthesis + reports
make bitstream-board  # additionally place/route and generate bitstream
```

Each board build recreates its generated project; close that GUI project before
rebuilding. Edit source files and scripts, not generated copies. This flow does
not modify the shared root XPR or depend on the teammate's Nextcloud IP repository.
The root `finalproject.xpr` was also updated with the new source/ROM/constraint
list and retained MIG and video-clock configurations; open it and regenerate
missing IP outputs if using that existing project. The scripted project is the
recommended reproducible build entry point.

Real Digital HDMI HDL already present in the checkout was copied with its license
headers into `ip/hdmi/`. This eliminates the external custom-IP-catalog path and
allows both project flows to compile the same encoder. The Xilinx MIG and Clocking
Wizard are regenerated from configuration; no functional MIG stub is synthesized.

The board script stops on failed synthesis/implementation and checks routed WNS
and WHS before reporting success. Inspect the timing, DRC, and CDC reports even
when the script exits successfully. There is no local Vivado installation, so
Vivado build execution, physical timing closure, and hardware operation remain
unverified. Portable top elaboration uses explicitly labeled port stubs only.

## Clocks, MIG, and reset decisions

- N15 `Clk` is the 100 MHz acquisition/DSP clock.
- The existing video settings produce nominal 74.25 MHz pixels and 371.25 MHz
  serialization (MMCM multiplier 37.125, input divider 5, output dividers 10/2).
- A dedicated `PLLE2_BASE` generates 200 MHz for the MIG's unbuffered IDELAY
  reference-clock input, with BUFG feedback/output. Vendor primitive frequency
  parameters are static elaboration constants, not behavioral real-valued logic.
- MIG uses its own differential system-clock inputs C1/B1, as in the checked-in
  `mig_a.prj`. Its expected 102.564 MHz input setting follows the course guide;
  the actual input is 100 MHz. Generated MIG constraints retain the conservative
  9.75 ns input period.
- The generated native MIG wrapper exposes a **27-bit** app address. The client
  still uses 26-bit 16-bit-word addresses; the top explicitly zero-extends it.
- MIG configuration is x16, 64-bit UI data, native interface, BL8, 2:1 ratio,
  Internal Vref enabled, strict ordering, and no chip-select port. It is not AXI.
- Button reset or loss of either reference/video clock lock resets MIG as well as
  the application. MIG `ui_clk_sync_rst` also resets the application. Each custom
  domain synchronizes reset release. Do not independently reset the client while
  leaving old MIG transactions alive.

`board_cdc.xdc` retains bounded bundled-data crossings for the DDR bridge and cuts
only first-stage synchronizers/async-reset assertion paths. It does not create
fake UI clocks or blanket-cut the clock domains. MIG-generated constraints own
DDR3 pins, clock input pins, and PHY timing. Inspect CDC paths in the full netlist.

## Display and frame ownership

A double-buffered 4096x9 dual-clock BRAM holds two snapshots. Each bank reserves
1024 addresses for waveform samples and 1024 for spectrum heights. The writer
uses only the hidden bank. After all samples and FFT bins are written, a toggle
requests publication. The pixel side switches banks only at x=0, y=720 (start of
vertical blanking), then acknowledges ownership. The writer cannot reuse the old
front bank until that acknowledgment returns. Both domains share reset, which
invalidates the visible frame without clearing the RAM array.

The old `frame_buffer_cdc` is no longer instantiated or included in the board
source list. This avoids its early acknowledgment and overlapping writes/reads.
The new portable test checks every address in both banks, simultaneous reading of
the visible bank while filling the hidden bank, blocked writes during publication,
frame-boundary switching, and reset invalidation.

720p timing uses positive H/V sync (40-pixel H pulse, 5-line V pulse). The pixel
coordinates, blanking, and sync signals are delayed one clock to align with the
BRAM read latency. The timing test checks all 1,237,500 pixel clocks of a frame.

On screen: green waveform levels at y=150/250; blue spectrum bars above y=650.
The waveform occupies x=128..1151. Spectrum bins 0..511 occupy two pixels each;
Nyquist bin 512 participates in peak detection but is not drawn. Bar height is a
coarse logarithmic mapping: six pixels per highest-set-bit position of power,
not calibrated dB. Before the first completed snapshot, graphs stay blank.

Acquisition runs automatically in immediate-trigger mode after calibration and
waits for frame publication before the next capture. No extra arm button is
required. Numeric peak-frequency text and selectable trigger UI are not yet drawn;
`peak_bin` and `peak_hz` are retained as marked debug nets for ILA inspection.

## Wiring / status

| Signal | Board connection |
|---|---|
| probe_async | F14, master-XDC name JA1_P on PMOD A; 3.3 V logic and common ground |
| reset_rtl_0 | BTN0, J2, LVCMOS25, active high |
| LED0 | C13: synchronized DDR3 calibration complete |
| LED1 | C14: capture/DSP protocol error; reset to recover |
| LED2 | D14: capture or DSP busy |
| LED3 | D15: toggles on each completed FFT frame |
| HDMI | Clock U16/V17; data U17/U18, R16/R17, R14/T14 |
| DDR3 | Generated MIG constraints from Juniper's `mig_a.prj`; no repinning |

Do not connect a 5 V Arduino output directly to the 3.3 V probe pin; level-shift
if necessary. Confirm the connector label before connecting the signal.

Pin source: [Real Digital Urbana master XDC V2I1](https://www.realdigital.org/downloads/1f07b1146ec59e165634a5b6c782a17d.txt).
Its HDMI I/O-standard typo `TDMS_33` is corrected to Vivado's `TMDS_33` here.
The old lab XDC contains unrelated ILA/port constraints and is not used in this build.

## Validation status and next checks

Passed locally: snapshot ownership simulation; complete 720p timing checks;
board top elaboration against generated MIG HDL ports and Clocking Wizard/HDMI
XCI ports; DSP numerical/adapter tests and complete native-MIG-model DSP chain.
The MIG XCI's generic boundary metadata includes ports not present in its native
HDL, so the port check deliberately uses the generated MIG wrapper as authority.
No vendor PHY, clock primitive behavior, or TMDS serialization is simulated by
that port check. No hardware-success claim is implied.

Juniper should run `make synth-board`, inspect resource and timing reports, then
`make bitstream-board`, verify calibration LED0, connect a safe known waveform,
and verify the display and ILA peak. If calibration fails, diagnose the MIG
example/clock/reset/board wiring before changing the capture or FFT arithmetic.
