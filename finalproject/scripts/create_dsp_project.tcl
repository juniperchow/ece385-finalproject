# Default: GUI-openable DSP project. Pass -tclargs analyzer for capture+DDR3+DSP.
set root [file normalize [file join [file dirname [info script]] ..]]
set integrated [expr {[llength $argv] > 0 && [lindex $argv 0] eq "analyzer"}]
set top [expr {$integrated ? "analyzer_dsp" : "spectrum_core"}]
set out [file join $root build dsp vivado $top]
# Generates both ROMs and portable smoke-test vectors (Python standard library only).
exec python3 [file join $root scripts dsp_model.py]
create_project -force $top [file join $out project] -part xc7s50csga324-1
set_property target_language Verilog [current_project]
foreach f {spectrum_core.sv logic_spectrum.sv} { add_files -norecurse [file join $root rtl $f] }
if {$integrated} {
 foreach f {capture_core.sv ddr3_burst_bridge.sv capture_ddr3.sv analyzer_dsp.sv} {
   add_files -norecurse [file join $root rtl $f]
 }
 set xdc ddr3_ooc.xdc
} else { set xdc dsp_ooc.xdc }
add_files -fileset constrs_1 -norecurse [file join $root constraints $xdc]
foreach f {hann1024.mem twiddle1024.mem} { add_files -norecurse [file join $root rtl mem $f] }
add_files -fileset sim_1 -norecurse [file join $root tb tb_spectrum_core.sv]
foreach f {tone37_input.mem tone37_expected.mem} { add_files -fileset sim_1 -norecurse [file join $root build dsp $f] }
set_property top $top [get_filesets sources_1]
# Smoke simulation is the numerical DSP testbench, even in the integrated project.
set_property top tb_spectrum_core [get_filesets sim_1]
set_property xsim.simulate.runtime all [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
puts "GUI project: [file join $out project ${top}.xpr]"
