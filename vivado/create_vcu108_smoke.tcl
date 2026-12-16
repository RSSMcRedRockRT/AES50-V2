set root [file normalize [file join [file dirname [info script]] ..]]
set project_dir [file join $root build vivado vcu108-smoke]
if {[file exists $project_dir]} {
    error "Project directory already exists: $project_dir"
}

create_project vcu108-smoke $project_dir -part xcvu095-ffva2104-2-e
set_property target_language Verilog [current_project]
add_files -norecurse [file join $root rtl vcu108_led_smoke.sv]
add_files -fileset constrs_1 -norecurse [file join $root vivado vcu108_smoke.xdc]
set_property top vcu108_led_smoke [get_filesets sources_1]
update_compile_order -fileset sources_1

launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1
set bitstream [file join [get_property DIRECTORY [get_runs impl_1]] vcu108_led_smoke.bit]
if {![file isfile $bitstream]} {
    error "VCU108 smoke build failed: [get_property STATUS [get_runs impl_1]]"
}
puts "BITSTREAM=$bitstream"
close_project
