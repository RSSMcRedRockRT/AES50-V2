if {$argc > 1} {
    error {Usage: vivado -mode batch -source vivado/simulate_board_clocks.tcl -tclargs ?12.288|24.576?}
}
set mck_mhz [lindex $argv 0]
if {$mck_mhz eq {}} {set mck_mhz 12.288}
if {$mck_mhz ni {12.288 24.576}} {error {Unsupported MCK frequency}}
set root [file normalize [file join [file dirname [info script]] ..]]
open_project [file join $root build vivado 发送板 发送板.xpr]
set simset [get_filesets sim_1]
set old_top [get_property TOP $simset]
set old_generic [get_property GENERIC $simset]
try {
    set_property TOP tb_bench_clocks $simset
    set_property GENERIC "MCK_24M576=[expr {$mck_mhz eq {24.576}}]" $simset
    set_property xsim.simulate.runtime all $simset
    launch_simulation -simset sim_1 -mode behavioral
    close_sim
    set log_file [file join [get_property DIRECTORY [current_project]] 发送板.sim sim_1 behav xsim simulate.log]
    set handle [open $log_file r]
    set output [read $handle]
    close $handle
    if {[string first {PASS board reset link loss/recovery} $output] < 0 ||
        [regexp -nocase {fatal:|error:} $output]} {
        error "Board clock/reset simulation failed. Inspect $log_file"
    }
} finally {
    set_property TOP $old_top $simset
    set_property GENERIC $old_generic $simset
    close_project
}
