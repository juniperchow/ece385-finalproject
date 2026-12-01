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
	mkdir -p build/capture
	iverilog -g2012 -s tb_vga_controller_720p -I rtl -o build/capture/tb_vga_controller_720p rtl/vga_controller_720p.sv tb/tb_vga_controller_720p.sv
	vvp build/capture/tb_vga_controller_720p
	iverilog -g2012 -s tb_frame_buffer_cdc -I rtl -o build/capture/tb_frame_buffer_cdc rtl/frame_buffer_cdc.sv tb/tb_frame_buffer_cdc.sv
	vvp build/capture/tb_frame_buffer_cdc

.PHONY: test-ddr3 synth-ddr3 project-ddr3
test-ddr3:
	$(PYTHON) scripts/test_ddr3.py
project-ddr3:
	vivado -mode batch -source scripts/create_ddr3_project.tcl
synth-ddr3:
	vivado -mode batch -source scripts/synth_ddr3.tcl

.PHONY: test-dsp project-dsp synth-dsp synth-analyzer
test-dsp:
	$(PYTHON) scripts/test_dsp.py
project-dsp:
	vivado -mode batch -source scripts/create_dsp_project.tcl
synth-dsp:
	vivado -mode batch -source scripts/synth_dsp.tcl
synth-analyzer:
	vivado -mode batch -source scripts/synth_dsp.tcl -tclargs analyzer
