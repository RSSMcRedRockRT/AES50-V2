set b bench/bench-audio-20261219-v1
set d build/rx_guard_rebuild
if {[info exists ::env(AES50_BUILD_DIR)]} {
 set d [file join [file normalize $::env(AES50_BUILD_DIR)] rx_guard_rebuild]
}
set src [file dirname [info script]]
create_project -force local_rx $d/proj -part xczu7ev-fbvb900-1-e
add_files -norecurse [list $src/diag.sv $src/sync.sv $src/endpoint.sv $b/pcm_test_tone.sv $b/core.sv $b/stable.sv rtl/aes50_frame.sv rtl/aes50_cdc.sv rtl/aes50_i2s.sv rtl/rmii_rx.sv rtl/rmii_tx.sv]
add_files -fileset constrs_1 -norecurse [list $b/clock.xdc vivado/ultrazed_aes50.xdc]
foreach f [list vivado/ultrazed_aes50_timing.xdc vivado/aes50_bench_timing.xdc $src/debug_cdc.xdc $src/drive.xdc] {
 add_files -fileset constrs_1 -norecurse $f
 set_property PROCESSING_ORDER LATE [get_files $f]
 set_property USED_IN_SYNTHESIS false [get_files $f]
}
create_ip -name ila -vendor xilinx.com -library ip -module_name rx_ila
set_property -dict {CONFIG.C_NUM_OF_PROBES 5 CONFIG.C_PROBE0_WIDTH 176 CONFIG.C_PROBE1_WIDTH 16 CONFIG.C_PROBE2_WIDTH 4 CONFIG.C_PROBE3_WIDTH 16 CONFIG.C_PROBE4_WIDTH 1 CONFIG.C_DATA_DEPTH 2048 CONFIG.C_INPUT_PIPE_STAGES 1} [get_ips rx_ila]
generate_target all [get_ips rx_ila]
set_property top ultrazed_aes50_top [get_filesets sources_1]
if {[info exists ::env(AES50_ENABLE_FEC)]} {
 set_property generic "ENABLE_FEC=[expr {$::env(AES50_ENABLE_FEC) ne {0}}]" [get_filesets sources_1]
}
update_compile_order -fileset sources_1
launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1
set run [get_property DIRECTORY [get_runs impl_1]]
if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} {error {Implementation failed}}
file copy -force [lindex [glob $run/*.bit] 0] $d/rx.bit
open_run impl_1
write_debug_probes -force $d/rx.ltx
