final project for ece385 at uofi for abo yussuf and juniper chow 
FPGA Logic Analyzer with FFT-Based Spectrum Analysis
see project proposal pdf for overview of function and components used

high level project overview: [README.md](finalproject/README.md)
Current implementation and Vivado 2022.2 build instructions: [Board integration](finalproject/docs/BOARD.md).
From `finalproject/`, run `make project-board` or `make synth-board`.
# development
* abo yussuf: sample capture, trigger, DSP features
* juniper chow: toplevel, DDR3 MIG interface, text rendering similar to ece385 lab 7, BRAM buffer initialisation
* AI chatgpt codex with gpt-6 astra: testbench verification, debugging assistance

December 6: continuous 100 kS/s recording, 2 MiB DDR3 history, freeze/playback switches,
and numeric HDMI status. See the board guide above for the 3–4 minute demo plan.

December 8: SW11 arms a single edge-triggered capture; SW12 selects falling/rising.
The board automatically holds the new 1024-sample DDR frame as TRIG.
See [trigger controls and hardware test](finalproject/docs/BOARD.md#single-shot-uart-hardware-test).
Run `make test-trigger` and rebuild the bitstream before testing.