set boards [lsort -dictionary [get_board_parts -quiet xilinx.com:vcu108:part0:*]]
set_property board_part [lindex $boards end] [current_project]
create_bd_design song_memory
proc ip {name type args} {
    set cell [create_bd_cell -type ip -vlnv xilinx.com:ip:$type:* $name]
    if {[llength $args]} {set_property -dict $args $cell}
}
ip ram ddr4
set_property -dict {CONFIG.C0_DDR4_BOARD_INTERFACE ddr4_sdram_c1_062 CONFIG.C0.DDR4_InputClockPeriod 3332 CONFIG.C0.DDR4_DataWidth 64 CONFIG.C0.DDR4_AxiDataWidth 512 CONFIG.C0.DDR4_MemoryPart MT40A256M16LY-062E CONFIG.C0.DDR4_AxiAddressWidth 31} [get_bd_cells ram]
set dram [create_bd_intf_port -mode Master -vlnv xilinx.com:interface:ddr4_rtl:1.0 dram]
connect_bd_intf_net $dram [get_bd_intf_pins ram/C0_DDR4]
set sysclk [create_bd_port -dir I -type clk -freq_hz 300000000 sysclk]
connect_bd_net $sysclk [get_bd_pins ram/c0_sys_clk_i]
ip zero xlconstant CONFIG.CONST_VAL 0
connect_bd_net [get_bd_pins zero/dout] [get_bd_pins ram/sys_rst]
ip resetter proc_sys_reset
ip audio_reset proc_sys_reset
connect_bd_net [get_bd_pins ram/c0_ddr4_ui_clk_sync_rst] [get_bd_pins resetter/ext_reset_in] [get_bd_pins audio_reset/ext_reset_in]
ip loader jtag_axi CONFIG.PROTOCOL AXI4
ip control axi_gpio CONFIG.C_ALL_OUTPUTS 1 CONFIG.C_GPIO_WIDTH 32 CONFIG.C_IS_DUAL 1 CONFIG.C_ALL_INPUTS_2 1 CONFIG.C_GPIO2_WIDTH 32
ip fabric smartconnect CONFIG.NUM_SI 2 CONFIG.NUM_MI 2 CONFIG.NUM_CLKS 2
set audio [create_bd_port -dir I -type clk audio]
set_property -dict {CONFIG.FREQ_HZ 49152000 CONFIG.ASSOCIATED_BUSIF pcm} $audio
set pcm [create_bd_intf_port -mode Slave -vlnv xilinx.com:interface:aximm_rtl:1.0 pcm]
set_property -dict {CONFIG.PROTOCOL AXI4LITE CONFIG.DATA_WIDTH 32 CONFIG.ADDR_WIDTH 32 CONFIG.READ_WRITE_MODE READ_ONLY} $pcm
connect_bd_intf_net $pcm [get_bd_intf_pins fabric/S01_AXI]
connect_bd_intf_net [get_bd_intf_pins loader/M_AXI] [get_bd_intf_pins fabric/S00_AXI]
connect_bd_intf_net [get_bd_intf_pins fabric/M00_AXI] [get_bd_intf_pins ram/C0_DDR4_S_AXI]
connect_bd_intf_net [get_bd_intf_pins fabric/M01_AXI] [get_bd_intf_pins control/S_AXI]
# Keep both GPIO channels in the playback domain. SmartConnect performs
# the AXI clock crossing for JTAG, including status readback.
connect_bd_net $audio [get_bd_pins fabric/aclk1] [get_bd_pins control/s_axi_aclk] [get_bd_pins audio_reset/slowest_sync_clk]
connect_bd_net [get_bd_pins audio_reset/peripheral_aresetn] [get_bd_pins control/s_axi_aresetn]
connect_bd_net [get_bd_pins ram/c0_ddr4_ui_clk] [get_bd_pins resetter/slowest_sync_clk] [get_bd_pins loader/aclk] [get_bd_pins fabric/aclk]
connect_bd_net [get_bd_pins resetter/peripheral_aresetn] [get_bd_pins ram/c0_ddr4_aresetn] [get_bd_pins loader/aresetn] [get_bd_pins fabric/aresetn]
foreach {name pin dir width} {length control/gpio_io_o O 32 position control/gpio2_io_i I 32 calibrated ram/c0_init_calib_complete O 1 ready_n audio_reset/peripheral_aresetn O 1} {
    set port [create_bd_port -dir $dir -from [expr {$width-1}] -to 0 $name]
    connect_bd_net $port [get_bd_pins $pin]
}
assign_bd_address -offset 0 -range 1G [get_bd_addr_segs ram/*/*]
assign_bd_address -offset 0x80000000 -range 64K [get_bd_addr_segs control/*/*]
validate_bd_design
save_bd_design
set bd [get_files */song_memory.bd]
set wrapper [make_wrapper -files $bd -top]
add_files -norecurse $wrapper
