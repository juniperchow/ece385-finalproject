source [file join [file dirname [info script]] create_ddr3_project.tcl]
synth_design -top capture_ddr3 -part xc7s50csga324-1 -mode out_of_context
if {[llength [get_cells -hier -filter {REF_NAME =~ RAMB*}]] == 0} {
  error "Capture staging BRAM was not inferred"
}
# Fail if hierarchy changes silently invalidate the CDC constraints.
set toggle_first [get_cells -hier -regexp {.*(request_sync|ack_sync)_reg\[0\]}]
set to_ui [get_cells -hier -regexp {.*bridge/(data_hold|addr_hold|write_hold)_reg.*}]
set to_sys [get_cells -hier -regexp {.*bridge/(result_hold|error_hold)_reg.*}]
if {[llength $toggle_first] != 2 || [llength $to_ui] == 0 || [llength $to_sys] == 0} {
  error "DDR3 CDC constraints did not match expected registers"
}
report_utilization -file [file join $out utilization.rpt]
report_timing_summary -file [file join $out timing.rpt]
report_cdc -file [file join $out cdc.rpt]
report_exceptions -file [file join $out exceptions.rpt]
write_checkpoint -force [file join $out capture_ddr3.dcp]
puts "DDR3 native UI synthesis completed; review reports in $out"
