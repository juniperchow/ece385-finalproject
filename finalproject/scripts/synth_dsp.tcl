source [file join [file dirname [info script]] create_dsp_project.tcl]
# Basename ROM lookup also works outside generated GUI run directories.
set saved_cwd [pwd]
cd [file join $root rtl mem]
synth_design -top $top -part xc7s50csga324-1 -mode out_of_context
cd $saved_cwd
if {[llength [get_cells -hier -filter {REF_NAME =~ DSP48*}]] == 0} { error "No DSP48 arithmetic inferred" }
if {[llength [get_cells -hier -filter {REF_NAME =~ RAMB*}]] == 0} { error "No block RAM inferred" }
report_utilization -hierarchical -file [file join $out utilization.rpt]
report_timing_summary -file [file join $out timing.rpt]
report_cdc -file [file join $out cdc.rpt]
write_checkpoint -force [file join $out ${top}.dcp]
puts "Synthesis finished: inspect DSP/BRAM usage and timing in $out"
