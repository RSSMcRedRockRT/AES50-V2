proc transfer {address words {data {}}} {
    global master
    set options [list -address [format %08x $address] -len $words]
    if {$data eq {}} {
        lappend options -type read
    } else {
        lappend options -type write -data $data
    }
    set txn [create_hw_axi_txn song_io $master {*}$options]
    try {
        run_hw_axi $txn
        return [string tolower [string map {_ {}} [get_property DATA $txn]]]
    } finally {
        delete_hw_axi_txn $txn
    }
}
proc status {} {
    scan [transfer 0x80000008 1] %x value
    return $value
}
open_hw_manager
connect_hw_server -url localhost:3121
set targets [get_hw_targets -quiet */210308A62363]
if {[llength $targets] != 1} {error {VCU108 cable not found}}
open_hw_target $targets
try {
    set dev [get_hw_devices -quiet xcvu095*]
    if {[llength $dev] != 1} {error {Expected one VCU108}}
    current_hw_device $dev
    refresh_hw_device -update_hw_probes false $dev
    set master [get_hw_axis -of_objects $dev]
    for {set n 0} {$n < 5} {incr n} {
        set value [status]
        puts [format {t=%d status=%08x position=%d} [clock milliseconds] $value [expr {$value & 0x7ffffff}]]
        after 1000
    }
} finally {
    close_hw_target
    close_hw_manager
}
