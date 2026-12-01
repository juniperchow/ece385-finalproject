# Run with Vivado 2022.2: vivado -mode batch -source scripts/create_ddr3_project.tcl
# Produces a GUI-openable project for the native-UI subsystem, not the physical MIG.
set root [file normalize [file join [file dirname [info script]] ..]]
set out [file join $root build ddr3 vivado]
create_project -force capture_ddr3 [file join $out project] -part xc7s50csga324-1
set_property target_language Verilog [current_project]
foreach f {capture_core.sv ddr3_burst_bridge.sv capture_ddr3.sv} {
  add_files -norecurse [file join $root rtl $f]
}
add_files -fileset constrs_1 -norecurse [file join $root constraints ddr3_ooc.xdc]
add_files -fileset sim_1 -norecurse [file join $root tb tb_capture_ddr3.sv]
set_property top capture_ddr3 [get_filesets sources_1]
set_property top tb_capture_ddr3 [get_filesets sim_1]
set_property xsim.simulate.runtime all [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
puts "GUI project: [file join $out project capture_ddr3.xpr]"
