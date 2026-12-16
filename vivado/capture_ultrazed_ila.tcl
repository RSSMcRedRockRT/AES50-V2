set root [file normalize [file join [file dirname [info script]] ..]]
set output [file join $root build vivado ultrazed-ila ila_capture]
set probes [file join $root build vivado ultrazed-ila ultrazed-ila.runs impl_1 ultrazed_pmod_ila.ltx]
if {![file isfile $probes]} {
    set probes [file join $root build artifacts ultrazed-ila ultrazed_pmod_ila.ltx]
}
file mkdir [file dirname $output]
open_hw_manager
connect_hw_server -url localhost:3121
open_hw_target [lindex [get_hw_targets] 0]
set device [lindex [get_hw_devices xczu7_0] 0]
set_property PROBES.FILE $probes $device
refresh_hw_device $device
set ila [lindex [get_hw_ilas] 0]
set_property CONTROL.TRIGGER_POSITION 512 $ila
run_hw_ila $ila
wait_on_hw_ila $ila
set data [upload_hw_ila_data $ila]
write_hw_ila_data -csv_file "${output}.csv" $data
puts "ILA_CAPTURE=$output.csv"
close_hw_manager
