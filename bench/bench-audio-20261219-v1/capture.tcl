if {[lindex $argv 0] eq "load"} {
    set rpt [lindex [glob build/rx_history/elastic/proj/*runs/impl_1/*timing_summary_routed.rpt] 0]
    set fd [open $rpt r]
    set report [read $fd]
    close $fd
    if {[string first "All user specified timing constraints are met" $report] < 0} {error "timing check failed"}
}
set base [pwd]/build/rx_history/elastic/rx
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
        write_hw_ila_data -force -csv_file [pwd]/build/rx_history/[lindex $argv 2]$i.csv [upload_hw_ila_data $ila]
    }
} finally {
    close_hw_target
    close_hw_manager
}
