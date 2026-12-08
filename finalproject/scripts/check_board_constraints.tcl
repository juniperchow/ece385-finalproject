# Source in Vivado after opening the synthesized board design.
# General Tcl validation belongs here, outside managed XDC files.
foreach led_port {LED[0] LED[1] LED[2] LED[3]} led_pin {C13 C14 D14 D15} {
 set led_object [get_ports -quiet $led_port]
 if {[llength $led_object] != 1} {error "Missing board port $led_port"}
 if {[get_property PACKAGE_PIN $led_object] ne $led_pin || [get_property IOSTANDARD $led_object] ne "LVCMOS33"} {
  error "Board constraints missing or incorrect: $led_port must use $led_pin / LVCMOS33. Check board_720p.xdc and rebuild."
 }
}
foreach switch_port {SW[0] SW[1] SW[2] SW[3] SW[4] SW[5] SW[6] SW[7] SW[8] SW[9] SW[10] SW[11] SW[12]} switch_pin {G1 F2 F1 E2 E1 D2 D1 C2 B2 A4 A5 A6 C7} {
 set switch_object [get_ports -quiet $switch_port]
 if {[llength $switch_object] != 1} {error "Missing board port $switch_port"}
 if {[get_property PACKAGE_PIN $switch_object] ne $switch_pin || [get_property IOSTANDARD $switch_object] ne "LVCMOS25"} {
  error "Board constraints missing or incorrect: $switch_port must use $switch_pin / LVCMOS25"
 }
}
foreach cdc_pattern {
 {.*bridge/(data_hold|addr_hold|write_hold)_reg.*}
 {.*bridge/(result_hold|error_hold)_reg.*}
 {.*bridge/(address|payload|state)_reg.*}
 {.*bridge/(rsp_data|protocol_error)_reg.*}
} {
 if {[llength [get_cells -quiet -hier -regexp $cdc_pattern]] == 0} {
  error "Board DDR3 bundled-data CDC registers did not match $cdc_pattern; inspect synthesized hierarchy"
 }
}
puts "PASS board LED/switch pin/IOSTANDARD and DDR3 CDC collection checks"
