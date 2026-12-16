if {$argc != 1} {
    error {Usage: vivado -mode batch -source vivado/program_vcu108_smoke.tcl -tclargs DIGILENT_SERIAL}
}
set root [file normalize [file join [file dirname [info script]] ..]]
set bitstream [file join $root build vivado vcu108-smoke vcu108-smoke.runs impl_1 vcu108_led_smoke.bit]
if {![file isfile $bitstream]} {
    set bitstream [file join $root build artifacts vcu108 vcu108_led_smoke.bit]
}
if {![file isfile $bitstream]} {
    error "VCU108 smoke bitstream is missing: $bitstream"
}

open_hw_manager
connect_hw_server -url localhost:3121
set targets [get_hw_targets -quiet */Digilent/[lindex $argv 0]]
if {[llength $targets] != 1} {
    error {Expected exactly one JTAG target matching the requested cable}
}
open_hw_target [lindex $targets 0]
set devices [get_hw_devices -quiet -filter {PART == xcvu095}]
if {[llength $devices] != 1} {
    error {Expected exactly one XCVU095 on the selected chain}
}
set device [lindex $devices 0]
if {[get_property IDCODE $device] ne "00100011100001000010000010010011"} {
    error {Unexpected XCVU095 JTAG IDCODE}
}

set_property PROGRAM.FILE $bitstream $device
program_hw_devices $device
puts "PROGRAMMED_VCU108_VOLATILE_PL=$bitstream"
close_hw_manager
