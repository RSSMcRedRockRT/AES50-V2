set root [file normalize [file join [file dirname [info script]] ..]]
open_project [file join $root build vivado 发送板 发送板.xpr]
set simset [get_filesets sim_1]
set old_top [get_property TOP $simset]
set old_generic [get_property GENERIC $simset]
set work [file join $root build sim sgmii-serial]
file mkdir $work
set block_file [get_files -all -of_objects [get_ips vcu108_sgmii_pcs] -filter {NAME =~ */synth/vcu108_sgmii_pcs_block.v}]
if {[llength $block_file] != 1} {error {Generated SGMII block wrapper is missing}}
set handle [open $block_file r]
set block [read $handle]
close $handle
set block [string map {vcu108_sgmii_pcs_block aes50_sim_sgmii_phy} $block]
if {[regsub {\.C_SGMII_PHY_MODE\s+\(1'b0\)} $block {.C_SGMII_PHY_MODE (1'b1)} block] != 1} {
    error {Could not select PHY mode in the simulation partner}
}
set partner [file join $work aes50_sim_sgmii_phy.v]
set handle [open $partner w]
puts $handle $block
close $handle
set testbench [file join $root sim testbench tb_sgmii_serial.sv]
try {
    add_files -fileset sim_1 -norecurse [list $partner $testbench]
    set_property USED_IN_SYNTHESIS false [get_files [list $partner $testbench]]
    set_property TOP tb_sgmii_serial $simset
    set_property GENERIC {} $simset
    set_property xsim.simulate.runtime all $simset
    launch_simulation -simset sim_1 -mode behavioral
    set handle [open [file join $root build vivado 发送板 发送板.sim sim_1 behav xsim simulate.log] r]
    set simulation_result [read $handle]
    close $handle
    if {[string first {PASS real AMD SGMII serial MAC/PHY} $simulation_result] < 0 ||
        [regexp -nocase {fatal:|error:} $simulation_result]} {
        error {SGMII serial simulation did not pass}
    }
    close_sim
} finally {
    set_property TOP $old_top $simset
    set_property GENERIC $old_generic $simset
    remove_files -fileset sim_1 [list $partner $testbench]
    close_project
}
