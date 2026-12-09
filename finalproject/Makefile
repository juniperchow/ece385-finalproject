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
	$(PYTHON) scripts/test_board.py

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

.PHONY: project-board synth-board bitstream-board
project-board:
	vivado -mode batch -source scripts/create_board_project.tcl
synth-board:
	vivado -mode batch -source scripts/build_board.tcl
bitstream-board:
	vivado -mode batch -source scripts/build_board.tcl -tclargs bitstream

.PHONY: test-history
test-history:
	$(PYTHON) scripts/test_history.py

.PHONY: test-trigger
test-trigger:
	$(PYTHON) scripts/test_trigger.py

.PHONY: test-demo
test-demo:
	$(PYTHON) scripts/test_demo_uart.py

.PHONY: test-board-system
test-board-system: test-board
	$(PYTHON) scripts/test_board_system.py
