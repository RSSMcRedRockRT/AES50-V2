# Define the derived clock at its physical source so internal I2S registers are timed.
create_generated_clock -name codec_bit -source [get_pins audio_mmcm/CLKOUT0] \
    -divide_by 16 [get_pins {core/endpoint/master_clock.sync_tx/phase_reg[3]/Q}]
# REF_CLK Out (LAN8720A table 5-9). REF_CLK and all three RX
# channels share a TXV0108 with 0.3 ns skew plus 1 ns wiring skew.
# TX gets separate A-to-B translation. REF_CLK path max 3.9 ns,
# TX path max 3.1 ns, plus 1 ns total wiring delay and 7 ns PHY setup.
set_input_delay -clock rmii_ref -max 6.3 [get_ports {rmii_crs_dv rmii_rxd[*]}]
set_input_delay -clock rmii_ref -min 0.1 [get_ports {rmii_crs_dv rmii_rxd[*]}]
set_output_delay -clock rmii_ref -max 15.0 [get_ports {rmii_tx_en rmii_txd[*]}]
set_output_delay -clock rmii_ref -min 0.5 [get_ports {rmii_tx_en rmii_txd[*]}]
# PCM1808 slave DOUT changes -10..40 ns from the BCK falling edge.
# Reserve 20 ns for the round trip through the Pmod shifter and wiring.
set_input_delay -clock codec_bit -reference_pin [get_ports dac_bclk] -clock_fall -max 60.0 [get_ports adc_sd]
set_input_delay -clock codec_bit -reference_pin [get_ports dac_bclk] -clock_fall -min -10.0 [get_ports adc_sd]
set_false_path -to [get_ports {status[*]}]
