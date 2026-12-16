set root [file normalize [file join [file dirname [info script]] ..]]
set project_dir [file join $root build vivado ultrazed-smoke]
set project_file [file join $project_dir ultrazed-smoke.xpr]
if {[file exists $project_file]} {
    open_project $project_file
} else {
    if {[file exists $project_dir]} {
        error "Project directory exists without a project file: $project_dir"
    }
    create_project ultrazed-smoke $project_dir -part xczu7ev-fbvb900-1-e
    set_property target_language Verilog [current_project]
    add_files -norecurse [file join $root rtl ultrazed_pmod_smoke.sv]
    add_files -fileset constrs_1 -norecurse [file join $root vivado ultrazed_smoke.xdc]
    set_property top ultrazed_pmod_smoke [get_filesets sources_1]
    update_compile_order -fileset sources_1
}
if {[get_property PROGRESS [get_runs synth_1]] ne "100%"} {
    launch_runs synth_1 -jobs 4
    wait_on_run synth_1
}
if {[get_property PROGRESS [get_runs synth_1]] ne "100%"} {
    error "UltraZed smoke synthesis failed"
}
if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} {
    launch_runs impl_1 -to_step write_bitstream -jobs 4
    wait_on_run impl_1
}
if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} {
    error "UltraZed smoke implementation failed"
}
set bitstream [file join $project_dir ultrazed-smoke.runs impl_1 ultrazed_pmod_smoke.bit]
puts "BITSTREAM=$bitstream"
close_project
