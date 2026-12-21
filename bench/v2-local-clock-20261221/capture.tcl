if {[lindex $argv 0] eq "load"} {
    exec sha256sum -c [file join [file dirname [info script]] RX_SHA256SUMS]
}
set base [pwd]/build/local_rx/rx
open_hw_manager
connect_hw_server -url localhost:3121
open_hw_target [get_hw_targets */210251AAC120]
set dev [get_hw_devices xczu7_0]
if {[get_property IDCODE $dev] ne "00010100011100110000000010010011"} {error {Wrong device}}
current_hw_device $dev
try {
    set_property PROGRAM.FILE $base.bit $dev
    set_property PROBES.FILE $base.ltx $dev
    set_property FULL_PROBES.FILE $base.ltx $dev
    if {[lindex $argv 0] eq "load"} {program_hw_devices $dev}
    refresh_hw_device $dev
    puts "DONE=[get_property REGISTER.IR.BIT05_DONE $dev]"
    set ila [get_hw_ilas -of_objects $dev]
    for {set i 0} {$i<[lindex $argv 1]} {incr i} {
        after 850
        run_hw_ila -trigger_now $ila
        wait_on_hw_ila -timeout 5 $ila
        write_hw_ila_data -force -csv_file [pwd]/build/local_rx/[lindex $argv 2]$i.csv [upload_hw_ila_data $ila]
    }
} finally {
    close_hw_target
    close_hw_manager
}
