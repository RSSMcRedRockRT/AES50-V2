# Run in batch mode from the project root, without hardware access.
source bench/v2-stage1-stable-20261221/build.tcl
set rpt $d
report_timing_summary -delay_type min_max -report_unconstrained -file $rpt/timing_summary.rpt
report_utilization -file $rpt/utilization.rpt
report_utilization -hierarchical -file $rpt/hierarchy.rpt
report_clocks -file $rpt/clocks.rpt
report_cdc -details -file $rpt/cdc.rpt
report_drc -file $rpt/drc.rpt
report_clock_interaction -file $rpt/clock_interaction.rpt
report_exceptions -coverage -file $rpt/exceptions.rpt
report_bus_skew -file $rpt/bus_skew.rpt
report_methodology -file $rpt/methodology.rpt
report_route_status -file $rpt/route.rpt
report_timing -max_paths 10 -through [get_pins -hier -filter {NAME =~ */frame_rx/*/Q}] -file $rpt/frame_paths.rpt
