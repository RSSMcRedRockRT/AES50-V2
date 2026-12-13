if {$argc != 2} {
    error {Usage: vivado -mode batch -source vivado/check_endpoint.tcl -tclargs FPGA_PART master|slave}
}
lassign $argv part role
if {[llength [get_parts -quiet $part]] != 1} {
    error "Unknown or ambiguous FPGA part: $part"
}
if {$role ni {master slave}} {
    error "Expected master or slave, got: $role"
}

set root [file normalize [file join [file dirname [info script]] ..]]
set_param general.maxThreads 4
foreach source {aes50_sync aes50_i2s aes50_frame rmii_tx rmii_rx aes50_cdc aes50_endpoint} {
    read_verilog -sv [file join $root rtl $source.sv]
}

set master [expr {$role eq {master} ? 1 : 0}]
synth_design -mode out_of_context -top aes50_endpoint -part $part -generic MASTER=$master
report_utilization
puts "PASS AES50 endpoint synthesis: $part $role"
