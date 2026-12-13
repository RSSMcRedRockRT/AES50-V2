if {$argc != 2} {
    error {Usage: vivado -mode batch -source vivado/create_board_project.tcl -tclargs tx|rx FPGA_PART}
}
lassign $argv role part
switch -- $role {
    tx { set name 发送板; set master 1 }
    rx { set name 接收板; set master 0 }
    default { error {Expected tx or rx} }
}
if {[llength [get_parts -quiet $part]] != 1} {
    error "Unknown or ambiguous FPGA part: $part"
}

set root [file normalize [file join [file dirname [info script]] ..]]
set destination [file join $root build vivado $name]
if {[file exists $destination]} {
    error "Project directory already exists: $destination"
}
create_project $name $destination -part $part
set_property target_language Verilog [current_project]
set_property simulator_language Mixed [current_project]
foreach module {aes50_sync aes50_i2s aes50_frame rmii_tx rmii_rx aes50_cdc aes50_endpoint} {
    import_files -fileset sources_1 -norecurse [file join $root rtl $module.sv]
}
set_property top aes50_endpoint [get_filesets sources_1]
set_property generic "MASTER=$master" [get_filesets sources_1]

import_files -fileset sim_1 -norecurse [file join $root sim testbench tb_top.sv]
foreach vector {top_normal.hex top_fault.hex} {
    set imported [import_files -fileset sim_1 -norecurse [file join $root sim vectors $vector]]
    set_property file_type {Memory Initialization Files} $imported
}
set_property verilog_define {AES50_VIVADO_PROJECT} [get_filesets sim_1]
set_property top tb_top [get_filesets sim_1]
set_property xsim.simulate.runtime all [get_filesets sim_1]

import_files -fileset constrs_1 -norecurse [file join $root vivado endpoint_clocks.xdc]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
puts "Created [get_property NAME [current_project]]: $part MASTER=$master"
close_project
