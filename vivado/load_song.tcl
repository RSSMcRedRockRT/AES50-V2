# Load 48 kHz stereo s32le into the VCU108 via JTAG AXI.
lassign $argv path image
set bytes [file size $path]
if {$bytes == 0 || $bytes % 8 || $bytes > 0x40000000} {error {Invalid stereo PCM length}}
if {$image eq ""} {set image build/artifacts/vcu108-ddr-v2}
set image [file normalize $image]
foreach artifact {vcu108_sgmii_aes50_top.bit song.ltx} {
    if {![file isfile [file join $image $artifact]]} {error "Missing $image/$artifact"}
}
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
    set_property PROGRAM.FILE [file join $image vcu108_sgmii_aes50_top.bit] $dev
    set_property PROBES.FILE [file join $image song.ltx] $dev
    set_property FULL_PROBES.FILE [file join $image song.ltx] $dev
    program_hw_devices $dev
    refresh_hw_device $dev
    set master [get_hw_axis -of_objects $dev]
    if {[llength $master] != 1} {error {Expected one JTAG AXI core}}
    reset_hw_axi $master
    transfer 0x80000000 1 00000000
    for {set n 0} {$n < 100 && !([status] & 0x80000000)} {incr n} {after 100}
    if {$n == 100} {error {DDR calibration timeout}}
    set stream [open $path rb]
    try {
        for {set offset 0} {$offset < $bytes} {incr offset 1024} {
            set count [expr {min(1024, $bytes-$offset)}]
            set chunk [read $stream $count]
            if {[string length $chunk] != $count} {error {PCM file truncated}}
            binary scan $chunk i* samples
            set data {}
            foreach word [lreverse $samples] {append data [format %08x [expr {$word & 0xffffffff}]]}
            set words [expr {$count / 4}]
            transfer $offset $words $data
            if {[transfer $offset $words] ne $data} {error "DDR readback failed at $offset"}
            if {$offset % 4194304 == 0} {puts "Verified $offset / $bytes bytes"}
        }
    } finally {close $stream}
    set frames [expr {$bytes / 8}]
    transfer 0x80000000 1 [format %08x $frames]
    after 500
    set first [status]
    after 1000
    set last [status]
    puts [format {frames=%d status=%08x -> %08x} $frames $first $last]
    if {($last & 0xf0000000) != 0x90000000 || ($frames > 96000 && $last == $first)} {error {Check playback and link}}
} finally {
    close_hw_target
    close_hw_manager
}
