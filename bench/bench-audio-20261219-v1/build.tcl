set dir [file dirname [info script]]
set_param general.maxThreads 4
create_project diag [file join $dir tx_probe] -part xcvu095-ffva2104-2-e
set_property target_language Verilog [current_project]
add_files [file join $dir phy_diag.sv]
add_files -fileset constrs_1 [file join $dir phy_diag.xdc]
create_ip -name ila -vendor xilinx.com -library ip -version 6.2 -module_name phy_ila
set_property -dict {CONFIG.C_NUM_OF_PROBES 3 CONFIG.C_PROBE0_WIDTH 32 CONFIG.C_PROBE1_WIDTH 32 CONFIG.C_PROBE2_WIDTH 160 CONFIG.C_DATA_DEPTH 1024 CONFIG.C_INPUT_PIPE_STAGES 1} [get_ips phy_ila]
generate_target all [get_ips phy_ila]
set_property top phy_diag [get_filesets sources_1]
update_compile_order -fileset sources_1
launch_runs impl_1 -to_step write_bitstream -jobs 1
wait_on_run impl_1
open_run impl_1
set path [get_timing_paths -delay_type max -max_paths 1]
if {![llength $path] || [get_property SLACK $path] < 0} {error {Diagnostic setup timing failed}}
set path [get_timing_paths -delay_type min -max_paths 1]
if {![llength $path] || [get_property SLACK $path] < 0} {error {Diagnostic hold timing failed}}
write_debug_probes -force [file join $dir phy_diag.ltx]
puts DIAGNOSTIC_BUILD_READY
