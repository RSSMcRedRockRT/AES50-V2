create_generated_clock -name mck_out -source [get_pins audio_mmcm/CLKOUT1] -divide_by 1 [get_ports mclk_out]
set_clock_uncertainty 0.200 [get_clocks {audio_ref phy_clk625}]
set_output_delay -clock codec_bit -reference_pin [get_ports dac_bclk] -max 20.0 [get_ports {dac_lrck dac_sd}]
set_output_delay -clock codec_bit -reference_pin [get_ports dac_bclk] -min -20.0 [get_ports {dac_lrck dac_sd}]
set_false_path -from [get_ports sync_in] -to [get_pins core/endpoint/sync_rx/meta_reg/D]
set_false_path -to [get_ports sync_out]
set_false_path -to [get_pins -hier -filter {REF_PIN_NAME == CLR || REF_PIN_NAME == PRE}]

set audio_clock [get_clocks -of_objects [get_pins audio_mmcm/CLKOUT0]]
set rmii_clock [get_clocks -of_objects [get_pins rmii_mmcm/CLKOUT0]]
set_max_delay -datapath_only 20.0 -from $audio_clock -to $rmii_clock
set_max_delay -datapath_only 20.0 -from $rmii_clock -to $audio_clock

set source_cells [get_cells -hier -filter {NAME =~ mac_bridge/tx_fifo/read_gray_reg*}]
set destination_cells [get_cells -hier -filter {NAME =~ mac_bridge/tx_fifo/read_gray_meta_reg*}]
set_max_delay -datapath_only 8.0 -from $source_cells -to $destination_cells
set_bus_skew 8.0 -from $source_cells -to $destination_cells
set source_cells [get_cells -hier -filter {NAME =~ mac_bridge/tx_fifo/write_gray_reg*}]
set destination_cells [get_cells -hier -filter {NAME =~ mac_bridge/tx_fifo/write_gray_meta_reg*}]
set_max_delay -datapath_only 8.0 -from $source_cells -to $destination_cells
set_bus_skew 8.0 -from $source_cells -to $destination_cells
set source_cells [get_cells -hier -filter {NAME =~ mac_bridge/rx_fifo/read_gray_reg*}]
set destination_cells [get_cells -hier -filter {NAME =~ mac_bridge/rx_fifo/read_gray_meta_reg*}]
set_max_delay -datapath_only 8.0 -from $source_cells -to $destination_cells
set_bus_skew 8.0 -from $source_cells -to $destination_cells
set source_cells [get_cells -hier -filter {NAME =~ mac_bridge/rx_fifo/write_gray_reg*}]
set destination_cells [get_cells -hier -filter {NAME =~ mac_bridge/rx_fifo/write_gray_meta_reg*}]
set_max_delay -datapath_only 8.0 -from $source_cells -to $destination_cells
set_bus_skew 8.0 -from $source_cells -to $destination_cells

set source_cells [get_cells -hier -filter {NAME =~ core/endpoint/tx_fifo/write_gray_reg*}]
set destination_cells [get_cells -hier -filter {NAME =~ core/endpoint/tx_fifo/write_meta_reg*}]
set_max_delay -datapath_only 20.0 -from $source_cells -to $destination_cells
set_bus_skew 20.0 -from $source_cells -to $destination_cells
set source_cells [get_cells -hier -filter {NAME =~ core/endpoint/tx_fifo/read_gray_reg*}]
set destination_cells [get_cells -hier -filter {NAME =~ core/endpoint/tx_fifo/read_meta_reg*}]
set_max_delay -datapath_only 20.0 -from $source_cells -to $destination_cells
set_bus_skew 20.0 -from $source_cells -to $destination_cells
set source_cells [get_cells -hier -filter {NAME =~ core/endpoint/rx_fifo/write_gray_reg*}]
set destination_cells [get_cells -hier -filter {NAME =~ core/endpoint/rx_fifo/write_meta_reg*}]
set_max_delay -datapath_only 20.0 -from $source_cells -to $destination_cells
set_bus_skew 20.0 -from $source_cells -to $destination_cells
set source_cells [get_cells -hier -filter {NAME =~ core/endpoint/rx_fifo/read_gray_reg*}]
set destination_cells [get_cells -hier -filter {NAME =~ core/endpoint/rx_fifo/read_meta_reg*}]
set_max_delay -datapath_only 20.0 -from $source_cells -to $destination_cells
set_bus_skew 20.0 -from $source_cells -to $destination_cells
set_max_delay -datapath_only 20.0 -from [get_cells -hier -filter {NAME =~ core/endpoint/window_gray_reg*}] -to [get_cells -hier -filter {NAME =~ core/endpoint/window_meta_reg*}]
set_bus_skew 20.0 -from [get_cells -hier -filter {NAME =~ core/endpoint/window_gray_reg*}] -to [get_cells -hier -filter {NAME =~ core/endpoint/window_meta_reg*}]
