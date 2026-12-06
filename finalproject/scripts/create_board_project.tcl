# Reproducible full-board project, independent of developer-specific IP catalog paths.
set root [file normalize [file join [file dirname [info script]] ..]]
set out [file join $root build board]
exec python3 [file join $root scripts dsp_model.py]
create_project -force urbana_analyzer [file join $out project] -part xc7s50csga324-1
set_property target_language Verilog [current_project]
foreach f {ddr3_burst_bridge history_recorder recorder_ddr3 panel_controls panel_text panel_font spectrum_core logic_spectrum display_snapshot ddr_ref_clock vga_controller_720p} {
 add_files -norecurse [file join $root rtl ${f}.sv]
}
add_files -norecurse [file join $root finalproject.srcs sources_1 new toplevel.sv]
add_files -norecurse [glob [file join $root ip hdmi *.v]]
add_files -norecurse [glob [file join $root rtl mem *.mem]]
# Video input is already IBUF-driven at top level (before the system BUFG).
# No_buffer avoids a second IBUF; ZHOLD matches this direct clock-capable I/O path.
# Recreate only standard Xilinx IP; the exact video clock settings are source-controlled.
create_ip -name clk_wiz -vendor xilinx.com -library ip -version 6.0 -module_name clk_wiz_0
set_property -dict [list CONFIG.PRIM_SOURCE {No_buffer} CONFIG.MMCM_COMPENSATION {ZHOLD} CONFIG.PRIM_IN_FREQ {100.000} CONFIG.NUM_OUT_CLKS {2} \
 CONFIG.CLKOUT2_USED {true} CONFIG.CLKOUT1_REQUESTED_OUT_FREQ {74.25} \
 CONFIG.CLKOUT2_REQUESTED_OUT_FREQ {371.25} CONFIG.MMCM_DIVCLK_DIVIDE {5} \
 CONFIG.MMCM_CLKFBOUT_MULT_F {37.125} CONFIG.MMCM_CLKOUT0_DIVIDE_F {10.000} CONFIG.MMCM_CLKOUT1_DIVIDE {2} CONFIG.USE_LOCKED {true} CONFIG.USE_RESET {true}] [get_ips clk_wiz_0]
create_ip -name mig_7series -vendor xilinx.com -library ip -version 4.2 -module_name mig_7series_0
set_property CONFIG.XML_INPUT_FILE [file join $root finalproject.srcs sources_1 ip mig_7series_0 mig_a.prj] [get_ips mig_7series_0]
generate_target all [get_ips]
foreach f {board_720p.xdc board_cdc.xdc} {add_files -fileset constrs_1 -norecurse [file join $root constraints $f]}
set_property PROCESSING_ORDER LATE [get_files board_cdc.xdc]
set_property top mb_hdmi_top [get_filesets sources_1]
update_compile_order -fileset sources_1
puts "Open [file join $out project urbana_analyzer.xpr]"
