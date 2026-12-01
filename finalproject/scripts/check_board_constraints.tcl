# Source in Vivado after opening the synthesized board design.
# General Tcl validation belongs here, outside managed XDC files.
foreach led_port {LED[0] LED[1] LED[2] LED[3]} led_pin {C13 C14 D14 D15} {
 set led_object [get_ports -quiet $led_port]
 if {[llength $led_object] != 1} {error "Missing board port $led_port"}
 if {[get_property PACKAGE_PIN $led_object] ne $led_pin || [get_property IOSTANDARD $led_object] ne "LVCMOS33"} {
  error "Board constraints missing or incorrect: $led_port must use $led_pin / LVCMOS33. Check board_720p.xdc and rebuild."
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
puts "PASS board LED pin/IOSTANDARD and DDR3 CDC collection checks"
