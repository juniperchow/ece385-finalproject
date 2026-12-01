set_property IOSTANDARD LVCMOS33 [get_ports Clk]
set_property PACKAGE_PIN N15 [get_ports Clk]
create_clock -period 10.000 -name sys_clk [get_ports Clk]

# Physical package locations for reset_rtl_0, probe_async, and the four HDMI
# differential output pairs require the Urbana board pin reference. Those pins
# are intentionally not guessed in this repository.
