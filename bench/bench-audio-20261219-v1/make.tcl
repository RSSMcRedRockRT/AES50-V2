set here [file normalize build/rx_history/elastic]
open_project build/rx_history/project/diag.xpr
save_project_as -force elastic $here/proj
set old [get_files -quiet */lan8720_mdio.sv]
if {[llength $old]!=1} {error "cannot select MDIO $old"}
remove_files $old
remove_files [get_files */aes50_endpoint.sv]
remove_files [get_files */aes50_bench_core.sv]
add_files -norecurse [list $here/../stable/stable.sv $here/endpoint.sv $here/core.sv]
update_compile_order -fileset sources_1
add_files -fileset constrs_1 -norecurse $here/metrics.xdc
set_property PROCESSING_ORDER LATE [get_files *metrics.xdc]
set_property USED_IN_SYNTHESIS false [get_files *metrics.xdc]
reset_run synth_1
launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1
set run [get_property DIRECTORY [get_runs impl_1]]
foreach ext {bit ltx} { file copy -force [lindex [glob $run/*.$ext] 0] $here/rx.$ext }
close_project
