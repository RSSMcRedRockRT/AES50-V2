# Run from the project root. Compare identical out-of-context synthesis runs.
set out_dir build/timing-opt/fec-synth
file mkdir $out_dir
foreach enabled {1 0} {
    read_verilog -sv rtl/aes50_frame.sv
    synth_design -mode out_of_context -top aes50_frame_rx -part xczu7ev-fbvb900-1-e -generic ENABLE_FEC=$enabled
    report_utilization -file $out_dir/fec-$enabled.rpt
    close_project
}
