PYTHON ?= python3
.PHONY: test test-iverilog test-verilator test-board synth-capture
test:
	$(PYTHON) scripts/test_capture.py
test-iverilog:
	$(PYTHON) scripts/test_capture.py --sim iverilog
test-verilator:
	$(PYTHON) scripts/test_capture.py --sim verilator
synth-capture:
	vivado -mode batch -source scripts/synth_capture.tcl
test-board:
	iverilog -g2012 -s tb_vga_controller_720p -I rtl -o build/capture/tb_vga_controller_720p rtl/vga_controller_720p.sv tb/tb_vga_controller_720p.sv
	vvp build/capture/tb_vga_controller_720p
	iverilog -g2012 -s tb_frame_buffer_cdc -I rtl -o build/capture/tb_frame_buffer_cdc rtl/frame_buffer_cdc.sv tb/tb_frame_buffer_cdc.sv
	vvp build/capture/tb_frame_buffer_cdc
