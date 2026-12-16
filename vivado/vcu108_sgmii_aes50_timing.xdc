set_false_path -to [get_ports {status[*]}]

# Balance the related 625 MHz/312.5 MHz SERDES clocks after their BUFGs.
set_property CLOCK_DELAY_GROUP SGMII_SERDES [get_nets -of_objects [get_pins sgmii_clocks/clk625_buffer/O]]
set_property CLOCK_DELAY_GROUP SGMII_SERDES [get_nets -of_objects [get_pins sgmii_clocks/clk312_buffer/O]]

# PCM1808 slave DOUT timing relative to the generated codec BCK.
create_generated_clock -name codec_bit -source [get_pins audio_mmcm/CLKOUT0] \
    -divide_by 16 [get_pins {core/endpoint/master_clock.sync_tx/phase_reg[3]/Q}]
set_input_delay -clock codec_bit -reference_pin [get_ports dac_bclk] -clock_fall -max 60.0 [get_ports adc_sd]
set_input_delay -clock codec_bit -reference_pin [get_ports dac_bclk] -clock_fall -min -10.0 [get_ports adc_sd]
