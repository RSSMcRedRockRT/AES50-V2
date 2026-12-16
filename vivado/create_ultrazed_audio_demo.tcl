set root [file normalize [file join [file dirname [info script]] ..]]
set project_dir [file join $root build vivado ultrazed-audio-demo]
if {[file exists $project_dir]} {
    error "Project directory already exists: $project_dir"
}

create_project ultrazed-audio-demo $project_dir -part xczu7ev-fbvb900-1-e
set_property target_language Verilog [current_project]
foreach module {pcm_test_tone aes50_i2s ultrazed_audio_demo} {
    add_files -norecurse [file join $root rtl $module.sv]
}
add_files -fileset constrs_1 -norecurse [file join $root vivado ultrazed_audio_demo.xdc]
create_ip -name ila -vendor xilinx.com -library ip -version 6.2 -module_name audio_ila
set_property -dict {CONFIG.C_NUM_OF_PROBES 3 CONFIG.C_DATA_DEPTH 16384} [get_ips audio_ila]
generate_target all [get_ips audio_ila]
set_property top ultrazed_audio_demo [get_filesets sources_1]
update_compile_order -fileset sources_1
add_files -fileset sim_1 -norecurse [file join $root sim testbench tb_ultrazed_audio_demo.sv]
set_property top tb_ultrazed_audio_demo [get_filesets sim_1]
set_property xsim.simulate.runtime all [get_filesets sim_1]

launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1
set run_dir [get_property DIRECTORY [get_runs impl_1]]
foreach extension {bit ltx} {
    set artifact [file join $run_dir ultrazed_audio_demo.$extension]
    if {![file isfile $artifact]} {
        error "Missing $artifact: [get_property STATUS [get_runs impl_1]]"
    }
    puts "ARTIFACT=$artifact"
}
close_project
