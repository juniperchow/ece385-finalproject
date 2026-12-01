source [file join [file dirname [info script]] create_board_project.tcl]
launch_runs synth_1 -jobs 4
wait_on_run synth_1
if {[get_property PROGRESS [get_runs synth_1]] ne "100%" || ![string match "*Complete*" [get_property STATUS [get_runs synth_1]]]} {error "Board synthesis failed"}
open_run synth_1
source [file join $root scripts check_board_constraints.tcl]
report_io -file [file join $out board_io.rpt]
report_drc -checks [get_drc_checks REQP-1712] -file [file join $out reference_clock_drc.rpt]
report_utilization -hierarchical -file [file join $out utilization.rpt]
report_timing_summary -file [file join $out synthesis_timing.rpt]
report_cdc -file [file join $out cdc.rpt]
if {[lsearch -exact $argv bitstream]>=0} {
 launch_runs impl_1 -to_step write_bitstream -jobs 4
 wait_on_run impl_1
 if {[get_property PROGRESS [get_runs impl_1]] ne "100%" || ![string match "*Complete*" [get_property STATUS [get_runs impl_1]]]} {error "Board implementation/bitstream failed"}
 open_run impl_1
 report_timing_summary -file [file join $out routed_timing.rpt]
 report_drc -file [file join $out drc.rpt]
 if {[get_property STATS.WNS [get_runs impl_1]] < 0 || [get_property STATS.WHS [get_runs impl_1]] < 0} {
   error "Timing failed: do not program this bitstream"
 }
}
