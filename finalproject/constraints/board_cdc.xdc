# Run after generated IP clocks. Never blanket-cut system/UI clock groups.
set_false_path -from [get_ports reset_rtl_0]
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
# Collection validation runs in scripts/check_board_constraints.tcl, not managed XDC.
set_max_delay -datapath_only 6.000 -from $to_ui -to $ui_dest
set_max_delay -datapath_only 10.000 -from $to_sys -to $sys_dest
# Snapshot payload crosses via dual-clock BRAM; front bank changes only in blanking.

# Probe and mechanical switches enter two-stage synchronizers.
set_false_path -from [get_ports probe_async] -to [get_pins -of_objects [get_cells -hier -regexp {.*history/probe_sync_reg\[0\]}] -filter {REF_PIN_NAME == D}]
set_false_path -from [get_ports {SW[*]}] -to [get_pins -of_objects [get_cells -hier -regexp {.*controls/switch_meta_reg\[[0-9]+\]}] -filter {REF_PIN_NAME == D}]
