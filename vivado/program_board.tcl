# Load the role-specific bitstream into one matching FPGA over JTAG.
# This script uses no configuration-memory programming commands.
if {$argc != 1 || [lindex $argv 0] ni {tx rx tx-music}} {
    error {Usage: vivado -mode batch -source vivado/program_board.tcl -tclargs tx|rx|tx-music}
}
set role [lindex $argv 0]
set root [file normalize [file join [file dirname [info script]] ..]]
if {$role in {tx tx-music}} {
    set expected_part xcvu095
    set artifact_name vcu108-aes50
    if {$role eq "tx-music"} {set artifact_name vcu108-music}
    set bitstream [file join $root build artifacts $artifact_name vcu108_sgmii_aes50_top.bit]
} else {
    set expected_part xczu7ev
    set bitstream [file join $root build artifacts ultrazed-aes50 ultrazed_aes50_top.bit]
}
if {![file isfile $bitstream]} {
    error "Missing bitstream $bitstream"
}

open_hw_manager
set opened_target 0
try {
    connect_hw_server -url localhost:3121
    set targets [get_hw_targets -quiet]
    if {[llength $targets] == 0} {
        error {No JTAG cable found. Connect the powered board USB JTAG interface and retry.}
    }
    set matches {}
    foreach target $targets {
        open_hw_target $target
        set opened_target 1
        foreach device [get_hw_devices -quiet] {
            set part [string tolower [get_property PART $device]]
            set compatible_part [expr {$part eq $expected_part || [string match "${expected_part}-*" $part]}]
            # Vivado names this Zynq UltraScale+ JTAG device xczu7.
            # Validate its silicon ID before accepting that abbreviated name.
            if {$role eq "rx" && $part eq "xczu7"} {
                set idcode [get_property IDCODE $device]
                set compatible_part [expr {$idcode eq "00010100011100110000000010010011"}]
            }
            if {$compatible_part} {
                lappend matches [list $target [get_property NAME $device]]
            }
        }
        close_hw_target
        set opened_target 0
    }
    if {[llength $matches] != 1} {
        error "Expected one $expected_part, found [llength $matches]. Matching targets: $matches"
    }
    lassign [lindex $matches 0] target device_name
    open_hw_target $target
    set opened_target 1
    set_property PARAM.FREQUENCY 3000000 [current_hw_target]
    set device [get_hw_devices -quiet $device_name]
    if {[llength $device] != 1} {
        error "Target device disappeared: $device_name"
    }
    current_hw_device $device
    set_property PROGRAM.FILE $bitstream $device
    set_property PROBES.FILE {} $device
    set_property FULL_PROBES.FILE {} $device
    program_hw_devices $device
    refresh_hw_device $device

    set done_property {}
    set properties [list_property $device]
    foreach property {REGISTER.IR.BIT5_DONE REGISTER.IR.BIT05_DONE PROGRAM.IS_DONE} {
        if {[lsearch -exact $properties $property] >= 0} {
            set done_property $property
            break
        }
    }
    if {$done_property eq {}} {
        error {Programming returned, but no supported DONE property is available to verify completion.}
    }
    set done_value [string toupper [get_property $done_property $device]]
    if {$done_value ni {1 TRUE HIGH YES 0X1 0X01 0X00000001}} {
        error "FPGA DONE check failed: $done_property=$done_value"
    }
    puts "PROGRAMMED_ROLE=$role DEVICE=$device_name BITSTREAM=$bitstream"
    puts "PROGRAM_DONE=$done_property VALUE=$done_value"
} finally {
    if {$opened_target} {close_hw_target}
    close_hw_manager
}
