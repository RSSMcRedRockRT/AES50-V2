lassign $argv mode captures prefix base
if {$base eq "" && $mode eq "load"} {
    exec sha256sum -c [file join [file dirname [info script]] RX_SHA256SUMS]
}
if {$base eq ""} {set base build/rx_guard/rx}
set base [file normalize $base]
foreach suffix {bit ltx} {
    if {![file isfile $base.$suffix] || [file size $base.$suffix] == 0} {
        error "Missing receiver artifact: $base.$suffix"
    }
}
open_hw_manager
connect_hw_server -url localhost:3121
set target [get_hw_targets -quiet */210251AAC120]
if {[llength $target] != 1} {error {UltraZed cable not found}}
open_hw_target $target
try {
    set dev [get_hw_devices -quiet xczu7_0]
    if {[llength $dev] != 1 || [get_property IDCODE $dev] ne "00010100011100110000000010010011"} {
        error {Wrong receiver device}
    }
    current_hw_device $dev
    set_property PROGRAM.FILE $base.bit $dev
    set_property PROBES.FILE $base.ltx $dev
    set_property FULL_PROBES.FILE $base.ltx $dev
    if {$mode eq "load"} {program_hw_devices $dev}
    refresh_hw_device $dev
    set done [get_property REGISTER.IR.BIT05_DONE $dev]
    if {$done ne "1"} {error "Receiver FPGA did not configure: DONE=$done"}
    puts "DONE=$done"
    set ila [get_hw_ilas -quiet -of_objects $dev]
    if {$captures > 0 && [llength $ila] != 1} {error {Expected one receiver ILA}}
    for {set i 0} {$i < $captures} {incr i} {
        after 850
        run_hw_ila -trigger_now $ila
        wait_on_hw_ila -timeout 5 $ila
        write_hw_ila_data -force -csv_file [file join [file dirname $base] $prefix$i.csv] [upload_hw_ila_data $ila]
    }
} finally {
    close_hw_target
    close_hw_manager
}
