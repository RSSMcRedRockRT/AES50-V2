set root [file normalize [file join [file dirname [info script]] ..]]
set project_dir [file join $root build vivado ultrazed-ila]
if {[file exists $project_dir]} {
    error "Project directory already exists: $project_dir"
}

create_project ultrazed-ila $project_dir -part xczu7ev-fbvb900-1-e
set_property target_language Verilog [current_project]
add_files -norecurse [file join $root rtl ultrazed_pmod_ila.sv]
add_files -fileset constrs_1 -norecurse [file join $root vivado ultrazed_smoke.xdc]
create_ip -name ila -vendor xilinx.com -library ip -version 6.2 -module_name ila_0
set_property -dict [list CONFIG.C_NUM_OF_PROBES {2} CONFIG.C_PROBE0_WIDTH {28} CONFIG.C_PROBE1_WIDTH {4} CONFIG.C_DATA_DEPTH {1024}] [get_ips ila_0]
generate_target all [get_ips ila_0]
set_property top ultrazed_pmod_ila [get_filesets sources_1]
update_compile_order -fileset sources_1
launch_runs synth_1 -jobs 4
wait_on_run synth_1
if {[get_property PROGRESS [get_runs synth_1]] ne "100%"} {
    error "UltraZed ILA synthesis failed"
}
launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1
if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} {
    error "UltraZed ILA implementation failed"
}
set bitstream [file join $project_dir ultrazed-ila.runs impl_1 ultrazed_pmod_ila.bit]
puts "BITSTREAM=$bitstream"
close_project
