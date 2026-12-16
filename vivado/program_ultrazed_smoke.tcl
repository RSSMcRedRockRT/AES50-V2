set root [file normalize [file join [file dirname [info script]] ..]]
set bitstream [file join $root build vivado ultrazed-smoke ultrazed-smoke.runs impl_1 ultrazed_pmod_smoke.bit]
if {![file isfile $bitstream]} {
    set bitstream [file join $root build artifacts ultrazed-smoke ultrazed_pmod_smoke.bit]
}
if {![file isfile $bitstream]} {
    error "Smoke-test bitstream is missing: $bitstream"
}

open_hw_manager
connect_hw_server -url localhost:3121
set targets [get_hw_targets]
if {[llength $targets] != 1} {
    error "Expected one connected JTAG target, found [llength $targets]"
}
open_hw_target [lindex $targets 0]

set devices [get_hw_devices xczu7_0]
if {[llength $devices] != 1} {
    error "Expected one xczu7 FPGA, found [llength $devices]"
}
set device [lindex $devices 0]
set idcode [get_property IDCODE $device]
if {$idcode ne "00010100011100110000000010010011"} {
    error "Unexpected FPGA IDCODE: $idcode"
}

set_property PROGRAM.FILE $bitstream $device
program_hw_devices $device
puts "PROGRAMMED_VOLATILE_PL=$bitstream"
close_hw_manager
