set root [file normalize [file join [file dirname [info script]] ..]]
set bitstream [file join $root build vivado ultrazed-ila ultrazed-ila.runs impl_1 ultrazed_pmod_ila.bit]
set probes [file join $root build vivado ultrazed-ila ultrazed-ila.runs impl_1 ultrazed_pmod_ila.ltx]
if {![file isfile $bitstream]} {
    set bitstream [file join $root build artifacts ultrazed-ila ultrazed_pmod_ila.bit]
    set probes [file join $root build artifacts ultrazed-ila ultrazed_pmod_ila.ltx]
}
if {![file isfile $bitstream]} {
    error "ILA bitstream is missing: $bitstream"
}
open_hw_manager
connect_hw_server -url localhost:3121
set targets [get_hw_targets]
if {[llength $targets] != 1} {
    error "Expected one connected JTAG target, found [llength $targets]"
}
open_hw_target [lindex $targets 0]
set device [lindex [get_hw_devices xczu7_0] 0]
if {$device eq ""} {
    error "xczu7 FPGA was not found"
}
set_property PROGRAM.FILE $bitstream $device
set_property PROBES.FILE $probes $device
program_hw_devices $device
refresh_hw_device $device
puts "PROGRAMMED_ILA_VOLATILE_PL=$bitstream"
puts "ILA_CORES=[get_hw_ilas -quiet]"
close_hw_manager
