# Arguments: existing report directory and routed checkpoint.
set dir [lindex $argv 0]
open_checkpoint [lindex $argv 1]
check_timing -verbose -file $dir/check_verbose.rpt
report_route_status -file $dir/route.rpt
report_utilization -hierarchical -file $dir/hierarchy.rpt
set frame_pins [get_pins -quiet -hier -filter {NAME =~ */frame_rx/*/Q}]
if {[llength $frame_pins]} {
    report_timing -through $frame_pins -delay_type min_max -max_paths 5 -file $dir/frame_minmax.rpt
}
