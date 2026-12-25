if {$argc < 2 || $argc > 5} {
    error {Usage: vivado -mode batch -source vivado/create_board_project.tcl -tclargs tx|rx FPGA_PART ?build? ?12.288|24.576? ?song_directory|--ddr?}
}
lassign $argv role part action mck_mhz song_directory
if {$mck_mhz eq ""} {set mck_mhz 12.288}
if {$mck_mhz ni {12.288 24.576}} {error {Supported MCK frequencies are 12.288 and 24.576 MHz}}
switch -- $role {
    tx { set name 发送板; set board vcu108; set expected_part xcvu095-ffva2104-2-e }
    rx { set name 接收板; set board ultrazed; set expected_part xczu7ev-fbvb900-1-e }
    default { error {Expected tx or rx} }
}
if {[llength [get_parts -quiet $part]] != 1} {
    error "Unknown or ambiguous FPGA part: $part"
}

set root [file normalize [file join [file dirname [info script]] ..]]
set ddr [expr {$role eq "tx" && $song_directory eq "--ddr"}]
if {$ddr} {
    set name vcu108_ddr
    set song_directory ""
}
set song_samples 0
if {$song_directory ne ""} {
    if {$role ne "tx"} {error {Stored music is supported on the VCU108 transmitter}}
    set song_directory [file normalize $song_directory]
    set song_file [file join $song_directory song.hex]
    set handle [open $song_file r]
    while {[gets $handle line] >= 0} {
        foreach word [regexp -all -inline {\S+} $line] {
            if {![regexp {^[0-9a-fA-F]{12}$} $word]} {error {Invalid 48-bit stereo song word}}
            incr song_samples
        }
    }
    close $handle
    if {$song_samples < 1 || $song_samples > 480000} {error {Song must contain 1..480000 samples}}
}
set build_root [file join $root build]
if {[info exists ::env(AES50_BUILD_DIR)]} {
    set build_root [file normalize $::env(AES50_BUILD_DIR)]
}
set destination [file join $build_root vivado $name]
if {$part ne $expected_part} {error "Board $board requires $expected_part"}
set project_file [file join $destination $name.xpr]
if {$ddr} {
    # A generated block design cannot be recreated over a previous .bd file.
    create_project -force $name $destination -part $part
} elseif {[file isfile $project_file]} {
    open_project $project_file
    if {[get_property PART [current_project]] ne $part} {error {Existing project part differs}}
    foreach fileset {sources_1 constrs_1 sim_1} {
        set old_files [get_files -of_objects [get_filesets $fileset]]
        if {[llength $old_files]} {remove_files -fileset $fileset $old_files}
    }
} else {
    create_project $name $destination -part $part
}
set_property target_language Verilog [current_project]
set_property simulator_language Mixed [current_project]
foreach module {aes50_sync aes50_i2s aes50_frame rmii_tx rmii_rx aes50_cdc aes50_endpoint pcm_song_player lan8720_mdio aes50_bench_core} {
    add_files -fileset sources_1 -norecurse [file join $root rtl $module.sv]
}
if {$board eq "vcu108"} {
    foreach module {rmii_gmii_bridge vcu108_sgmii_clocking vcu108_sgmii_aes50_top} {
        add_files -fileset sources_1 -norecurse [file join $root rtl ${module}.sv]
    }
    if {[llength [get_ips -quiet vcu108_sgmii_pcs]] == 0} {
        create_ip -name gig_ethernet_pcs_pma -vendor xilinx.com -library ip -version 17.0 -module_name vcu108_sgmii_pcs
    }
    set_property -dict [list CONFIG.Standard {SGMII} CONFIG.Physical_Interface {LVDS} CONFIG.SGMII_Mode {10_100_1000} CONFIG.MaxDataRate {1G} CONFIG.Management_Interface {false} CONFIG.Auto_Negotiation {true} CONFIG.RefClkRate {125}] [get_ips vcu108_sgmii_pcs]
    generate_target all [get_ips vcu108_sgmii_pcs]
    set top vcu108_sgmii_aes50_top
} else {
    add_files -fileset sources_1 -norecurse [file join $root rtl ${board}_aes50_top.sv]
    set top ${board}_aes50_top
}
if {$ddr} {
    set_property verilog_define AES50_DDR_SONG [get_filesets sources_1]
    add_files -norecurse [file join $root rtl ddr_song_player.sv]
    add_files -fileset constrs_1 -norecurse [file join $root vivado song_memory.xdc]
    source [file join $root vivado song_memory.tcl]
    generate_target all $bd
}
set_property top $top [get_filesets sources_1]
set generics "MCK_24M576=[expr {$mck_mhz eq {24.576}}]"
set fec_enable 1
if {[info exists ::env(AES50_ENABLE_FEC)]} {
    set fec_enable [expr {$::env(AES50_ENABLE_FEC) ne {0}}]
}
append generics " ENABLE_FEC=$fec_enable"
if {$role eq "tx"} {append generics " SONG_SAMPLES=$song_samples"}
if {$song_samples > 0} {
    add_files -fileset sources_1 -norecurse $song_file
    set_property file_type {Memory Initialization Files} [get_files $song_file]
}
set_property generic $generics [get_filesets sources_1]
set_property STEPS.SYNTH_DESIGN.ARGS.FLATTEN_HIERARCHY none [get_runs synth_1]

add_files -fileset sim_1 -norecurse [file join $root sim testbench tb_top.sv]
add_files -fileset sim_1 -norecurse [file join $root sim testbench tb_lan8720_mdio.sv]
add_files -fileset sim_1 -norecurse [file join $root sim testbench tb_bench_clocks.sv]
add_files -fileset sim_1 -norecurse [file join $root sim testbench tb_rmii_gmii_bridge.sv]
if {$board eq "vcu108"} {
    add_files -fileset sim_1 -norecurse [file join $root rtl ultrazed_aes50_top.sv]
    add_files -fileset sim_1 -norecurse [file join $root sim testbench tb_sgmii_clocking.sv]
} else {
    add_files -fileset sim_1 -norecurse [file join $root rtl rmii_gmii_bridge.sv]
    set_property USED_IN_SIMULATION false [get_files [file join $root sim testbench tb_bench_clocks.sv]]
}
foreach vector {top_normal.hex top_fault.hex} {
    set vector_file [file join $root sim vectors $vector]
    add_files -fileset sim_1 -norecurse $vector_file
    set_property file_type {Memory Initialization Files} [get_files $vector_file]
}
set_property verilog_define {AES50_VIVADO_PROJECT} [get_filesets sim_1]
set_property top tb_top [get_filesets sim_1]
set_property xsim.simulate.runtime all [get_filesets sim_1]

if {$board eq "vcu108"} {
    add_files -fileset constrs_1 -norecurse [file join $root vivado vcu108_sgmii_aes50.xdc]
    set frequency_file [file join $destination mck_frequency.xdc]
    set handle [open $frequency_file w]
    puts $handle {create_clock -name audio_ref -period 3.333333 [get_ports audio_ref_p]}
    puts $handle {create_clock -name phy_clk625 -period 1.600 [get_ports clk625_phy_p]}
    close $handle
    add_files -fileset constrs_1 -norecurse $frequency_file
    set_property PROCESSING_ORDER EARLY [get_files $frequency_file]
    add_files -fileset constrs_1 -norecurse [file join $root vivado vcu108_sgmii_aes50_timing.xdc]
    set board_timing [get_files [file join $root vivado vcu108_sgmii_aes50_timing.xdc]]
} else {
    add_files -fileset constrs_1 -norecurse [file join $root vivado ${board}_aes50.xdc]
    set frequency_file [file join $destination mck_frequency.xdc]
    set handle [open $frequency_file w]
    puts $handle "create_clock -name mck -period [expr {1000.0 / $mck_mhz}] \[get_ports mclk_in\]"
    puts $handle {create_clock -name rmii_ref -period 20.000 [get_ports rmii_refclk]}
    close $handle
    add_files -fileset constrs_1 -norecurse $frequency_file
    set_property PROCESSING_ORDER EARLY [get_files $frequency_file]
    add_files -fileset constrs_1 -norecurse [file join $root vivado ${board}_aes50_timing.xdc]
    set board_timing [get_files [file join $root vivado ${board}_aes50_timing.xdc]]
}
set_property USED_IN_SYNTHESIS false $board_timing
set_property PROCESSING_ORDER LATE $board_timing
if {$board eq "vcu108"} {
    add_files -fileset constrs_1 -norecurse [file join $root vivado aes50_sgmii_timing.xdc]
    set timing_file [get_files [file join $root vivado aes50_sgmii_timing.xdc]]
    set_property USED_IN_SYNTHESIS false $timing_file
    set_property PROCESSING_ORDER LATE $timing_file
} else {
    add_files -fileset constrs_1 -norecurse [file join $root vivado aes50_bench_timing.xdc]
    set timing_file [get_files [file join $root vivado aes50_bench_timing.xdc]]
    set_property USED_IN_SYNTHESIS false $timing_file
    set_property PROCESSING_ORDER LATE $timing_file
}
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
puts "Configured [get_property NAME [current_project]]: $part top=$top MCK=$mck_mhz MHz"
if {$action eq "build"} {
    set artifact_name ${board}-aes50
    if {$ddr} {set artifact_name vcu108-ddr-v2}
    if {$song_samples > 0} {set artifact_name ${board}-music}
    set reports [file join $build_root artifacts $artifact_name]
    file mkdir $reports
    # A failed rebuild must not leave a previous release available for download.
    file delete -force [file join $reports ${top}.bit]
    reset_run synth_1
    if {$ddr && [info exists ::env(AES50_IMPL_STRATEGY)]} {
        set_property strategy $::env(AES50_IMPL_STRATEGY) [get_runs impl_1]
    }
    launch_runs impl_1 -to_step write_bitstream -jobs 1
    wait_on_run impl_1
    if {[get_property PROGRESS [get_runs impl_1]] ne {100%}} {
        error "Implementation failed: [get_property STATUS [get_runs impl_1]]"
    }
    if {$ddr} {
        set impl_log [open [file join [get_property DIRECTORY [get_runs impl_1]] runme.log] r]
        set initialization_failed [regexp {Memdata 28-122|data2mem failed} [read $impl_log]]
        close $impl_log
        if {$initialization_failed} {error {DDR calibration BRAM initialization failed}}
    }
    open_run impl_1
    report_timing_summary -delay_type min_max -report_unconstrained -file [file join $reports timing_summary.rpt]
    report_utilization -file [file join $reports utilization.rpt]
    report_clocks -file [file join $reports clocks.rpt]
    report_cdc -details -file [file join $reports cdc.rpt]
    report_drc -file [file join $reports drc.rpt]
    report_clock_interaction -file [file join $reports clock_interaction.rpt]
    report_exceptions -coverage -file [file join $reports exceptions.rpt]
    report_io -file [file join $reports io.rpt]
    report_bus_skew -file [file join $reports bus_skew.rpt]
    report_methodology -file [file join $reports methodology.rpt]
    check_timing -verbose -file [file join $reports check_verbose.rpt]
    set skew_handle [open [file join $reports bus_skew.rpt] r]
    set skew_text [read $skew_handle]
    close $skew_handle
    if {[string first {VIOLATED} $skew_text] >= 0} {
        error {CDC bus skew constraints failed. Inspect bus_skew.rpt}
    }
    set setup_path [get_timing_paths -delay_type max -max_paths 1]
    set hold_path [get_timing_paths -delay_type min -max_paths 1]
    if {![llength $setup_path] || ![llength $hold_path]} {
        error {Implementation produced no setup or hold timing path for signoff}
    }
    if {[get_property SLACK $setup_path] < 0.0 || [get_property SLACK $hold_path] < 0.0} {
        error "Timing failed: setup=[get_property SLACK $setup_path] ns hold=[get_property SLACK $hold_path] ns"
    }
    set timing_handle [open [file join $reports timing_summary.rpt] r]
    set timing_text [read $timing_handle]
    close $timing_handle
    if {[string first {All user specified timing constraints are met.} $timing_text] < 0} {
        error {Timing summary failed, including pulse width or clock-skew checks}
    }
    set run_dir [get_property DIRECTORY [get_runs impl_1]]
    file copy -force [file join $run_dir ${top}.bit] $reports
    if {$song_samples > 0} {
        foreach filename {song.hex song.json reference.wav sample_count.txt} {
            set source [file join $song_directory $filename]
            if {[file isfile $source]} {file copy -force $source $reports}
        }
    }
    if {$ddr} {write_debug_probes -force [file join $reports song.ltx]}
    puts "ARTIFACTS=$reports"
}
close_project
