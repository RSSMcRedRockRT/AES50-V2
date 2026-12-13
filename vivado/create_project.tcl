if {$argc != 1} {
    error {Usage: vivado -mode batch -source vivado/create_project.tcl -tclargs FPGA_PART}
}
set part [lindex $argv 0]
if {[llength [get_parts -quiet $part]] != 1} {
    error "Unknown or ambiguous FPGA part: $part"
}
set root [file normalize [file join [file dirname [info script]] ..]]
create_project aes50 [file join $root build vivado] -part $part
add_files -fileset sources_1 [file join $root rtl pcm_loopback.sv]
add_files -fileset sim_1 [file join $root sim testbench tb_pcm_loopback.sv]
set_property top pcm_loopback [get_filesets sources_1]
set_property top tb_pcm_loopback [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
