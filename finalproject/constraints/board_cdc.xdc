# Run after generated IP clocks. Never blanket-cut system/UI clock groups.
set_false_path -from [get_ports reset_rtl_0]
set_false_path -from [get_ports probe_async] -to [get_pins -hier -filter {NAME =~ *probe_meta_reg/D}]
set first [get_cells -hier -regexp {.*(request_sync|ack_sync|req_sync|cal_sync)_reg\[0\]}]
set_false_path -to [get_pins -of_objects $first -filter {REF_PIN_NAME == D}]
# Async reset assertion into local release synchronizers; no data path is cut here.
set resets [get_cells -hier -regexp {.*(reset_pipe|sys_reset_pipe|ui_reset_pipe|sr|pr)_reg\[[01]\]}]
set_false_path -to [get_pins -of_objects $resets -filter {REF_PIN_NAME == PRE || REF_PIN_NAME == CLR}]
set to_ui [get_cells -hier -regexp {.*bridge/(data_hold|addr_hold|write_hold)_reg.*}]
set to_sys [get_cells -hier -regexp {.*bridge/(result_hold|error_hold)_reg.*}]
# Bound only the actual opposite-domain destinations, not same-domain feedback.
set ui_dest [get_cells -hier -regexp {.*bridge/(address|payload|state)_reg.*}]
set sys_dest [get_cells -hier -regexp {.*bridge/(rsp_data|protocol_error)_reg.*}]
if {[llength $to_ui]==0 || [llength $to_sys]==0 || [llength $ui_dest]==0 || [llength $sys_dest]==0} {
 error "Board DDR3 bundled-data CDC registers did not match; inspect synthesized hierarchy"
}
set_max_delay -datapath_only 6.000 -from $to_ui -to $ui_dest
set_max_delay -datapath_only 10.000 -from $to_sys -to $sys_dest
# Snapshot payload crosses via dual-clock BRAM; front bank changes only in blanking.
