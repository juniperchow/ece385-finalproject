# DSP is wholly synchronous to the acquisition system clock.
create_clock -name dsp_clk -period 10.000 [get_ports clk]
