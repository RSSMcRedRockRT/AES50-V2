if {$argc != 2} {
    error {Usage: vivado -mode batch -source vivado/retarget_project.tcl -tclargs PROJECT_FILE FPGA_PART}
}
lassign $argv project_file part
if {![file isfile $project_file]} {
    error "Project file does not exist: $project_file"
}
if {[llength [get_parts -quiet $part]] != 1} {
    error "Unknown or ambiguous FPGA part: $part"
}

open_project $project_file
set_property PART $part [current_project]
update_compile_order -fileset sources_1
close_project
puts "Updated project part to $part"
