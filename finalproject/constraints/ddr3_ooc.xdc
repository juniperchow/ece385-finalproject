# Native-UI subsystem only. Physical DDR3 pins/timing belong to generated MIG.
create_clock -name sys_clk -period 10.000 [get_ports sys_clk]
create_clock -name ui_clk -period 6.000 [get_ports ui_clk]
set_false_path -from [get_ports arst]
set_false_path -from [get_ports probe_async] -to [get_pins -hier -filter {NAME =~ *probe_meta_reg/D}]
# Cut only first-stage toggle synchronizers. DO NOT blanket-cut the clock domains:
# bundled data must arrive within one destination period, before the synced toggle.
set toggle_first [get_cells -hier -regexp {.*(request_sync|ack_sync)_reg\[0\]}]
set_false_path -to [get_pins -of_objects $toggle_first -filter {REF_PIN_NAME == D}]
set to_ui [get_cells -hier -regexp {.*bridge/(data_hold|addr_hold|write_hold)_reg.*}]
set to_sys [get_cells -hier -regexp {.*bridge/(result_hold|error_hold)_reg.*}]
set_max_delay -datapath_only 6.000 -from $to_ui -to [all_registers -clock ui_clk]
set_max_delay -datapath_only 10.000 -from $to_sys -to [all_registers -clock sys_clk]
