final project for ece385 at uofi for abo yussuf and juniper chow 
FPGA Logic Analyzer with FFT-Based Spectrum Analysis
see project proposal pdf for overview of function and components used

high level project overview: [README.md](finalproject/README.md)
Current implementation and Vivado 2022.2 build instructions: [Board integration](finalproject/docs/BOARD.md).
From `finalproject/`, run `make project-board` or `make synth-board`.
#development
abo yussuf: sample capture, trigger, DSP features
juniper chow: toplevel, DDR3 MIG interface, text rendering similar to ece385 lab 7, BRAM buffer initialisation
AI chatgpt codex version xxxx: testbench verification, debugging assistance

December 6: continuous 100 kS/s recording, 2 MiB DDR3 history, freeze/playback switches,
and numeric HDMI status. See the board guide above for the 3–4 minute demo plan.
