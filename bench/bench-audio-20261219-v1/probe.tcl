set dir [file dirname [info script]]
lassign $argv restore_bit
set diag_bit [file join $dir tx_probe diag.runs impl_1 phy_diag.bit]
if {![file isfile $restore_bit] || ![file isfile $diag_bit]} {error {Missing bitstream}}
open_hw_manager
connect_hw_server -url localhost:3121
set matching {}
foreach target [get_hw_targets -quiet] {
    open_hw_target $target
    foreach device [get_hw_devices -quiet] {
        if {[get_property PART $device] eq "xcvu095"} {lappend matching $target}
    }
    close_hw_target
}
if {[llength $matching] != 1} {error "Expected one VCU108, found [llength $matching]"}
open_hw_target [lindex $matching 0]
set device [lindex [get_hw_devices -quiet xcvu095*] 0]
current_hw_device $device
puts "JTAG frequency [get_property PARAM.FREQUENCY [current_hw_target]]"
try {
    set_property PROGRAM.FILE $diag_bit $device
    set_property PROBES.FILE [file join $dir phy_diag.ltx] $device
    set_property FULL_PROBES.FILE [file join $dir phy_diag.ltx] $device
    program_hw_devices $device
    refresh_hw_device $device
    set ila [get_hw_ilas -quiet -of_objects $device]
    if {[llength $ila] != 1} {error {Expected one diagnostic ILA}}
    foreach index {1 2 3} {
        after 3000
        run_hw_ila -trigger_now $ila
        wait_on_hw_ila -timeout 5 $ila
        set data [upload_hw_ila_data $ila]
        write_hw_ila_data -force -csv_file [file join $dir phy$index.csv] $data
    }
    puts DIAGNOSTIC_CAPTURED
} finally {
    set_property PROBES.FILE {} $device
    set_property FULL_PROBES.FILE {} $device
    set_property PROGRAM.FILE $restore_bit $device
    program_hw_devices $device
    refresh_hw_device $device
    puts "RESTORED_DONE=[get_property REGISTER.IR.BIT5_DONE $device]"
    close_hw_target
    close_hw_manager
}
