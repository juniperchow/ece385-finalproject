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

- N15 `Clk` enters one explicit IBUF. Its output feeds the video MMCM directly
  and a BUFG that supplies the 100 MHz acquisition/DSP clock and reference PLL.
  The video Clocking Wizard uses `No_buffer` because the top owns the IBUF; its
  MMCM retains ZHOLD on the direct clock-capable I/O path.
- The existing video settings produce nominal 74.25 MHz pixels and 371.25 MHz
  serialization (MMCM multiplier 37.125, input divider 5, output dividers 10/2).
- A dedicated `PLLE2_ADV` with `COMPENSATION="BUF_IN"` generates 200 MHz for the MIG's unbuffered IDELAY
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

## REQP-1712 reference-clock correction

The initial board wrapper used PLLE2_BASE (which maps to PLLE2_ADV with default
ZHOLD compensation) on a clock shared with fabric. Vivado reported REQP-1712:
that compensation mode requires a clock-capable I/O input path, whereas the shared
fabric clock can acquire a global buffer. The corrected topology is explicit:

```
N15 Clk -> IBUF -> video MMCM (No_buffer input, ZHOLD) -> HDMI clocks
               -> BUFG -> capture/DSP + reference PLL (BUF_IN) -> BUFG -> MIG clk_ref_i
```

PLLE2_ADV exposes the compensation attribute that PLLE2_BASE does not. The PLL
still generates 200 MHz (100 MHz x 10 / 5); unused clock-select and DRP inputs are
tied off. DDR3 pins, MIG configuration, and sampling rate are unchanged. Neither
CLOCK_DEDICATED_ROUTE nor the DRC severity is overridden.

After pulling this correction, close the old generated board project and run
`make bitstream-board` to regenerate IP and rebuild. For the root GUI project,
reset/regenerate **clk_wiz_0** output products and reset synthesis/implementation;
do not reuse output products built with its previous input-buffer setting.
`make synth-board` now writes `build/board/reference_clock_drc.rpt` as well.
Local board tests check ports and custom logic, not legal clock placement. A clean
Vivado DRC and implementation run is required to confirm the hardware correction.

References: [AMD 7-series clocking guide, PLL compensation](https://www.amd.com/content/dam/xilinx/support/documents/user_guides/ug472_7Series_Clocking.pdf),
[Clocking Wizard input buffers](https://docs.amd.com/r/en-US/pg065-clk-wiz/Configuring-Input-Clocks).

## LED NSTD-1 / UCIO-1 correction

If the four LED ports are reported as DEFAULT/unlocated, their I/O constraints
were not applied. The original board XDC used a Tcl foreach loop for those four
assignments; managed XDC supports a restricted command set, not general Tcl
control flow. The file now uses four explicit `set_property` commands, matching
the Urbana master XDC: LED0..3 = C13, C14, D14, D15, all LVCMOS33.
The CDC collection-validation conditional was also moved out of managed XDC into
`scripts/check_board_constraints.tcl`.

The scripted build now checks the actual synthesized LED PACKAGE_PIN/IOSTANDARD
properties and the CDC register collections, and writes `build/board/board_io.rpt`.
After pulling, rebuild with `make bitstream-board`. In an existing GUI project,
ensure `constraints/board_720p.xdc` is enabled in the active constraint set, reset
synthesis/implementation, and rerun. Do not downgrade NSTD-1 or UCIO-1 severity.
For a manual check after opening the synthesized design, source
`scripts/check_board_constraints.tcl` from the finalproject working directory.

Reference: [AMD on managed XDC versus Tcl control flow](https://docs.amd.com/r/2024.2-English/ug903-vivado-using-constraints/About-XDC-Constraints).
