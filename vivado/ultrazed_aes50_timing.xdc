# Define the derived clock at its physical source so internal I2S registers are timed.
create_generated_clock -name codec_bit -source [get_pins audio_mmcm/CLKOUT0] \
    -divide_by 16 [get_pins {core/endpoint/phase_reg[3]/Q}]
# LAN8720 REF_CLK Out mode, DS00002165B table 5-9.
# Short bench wires budgeted at 1 ns.
set_input_delay -clock rmii_ref -max 6.0 [get_ports {rmii_crs_dv rmii_rxd[*]}]
set_input_delay -clock rmii_ref -min 0.4 [get_ports {rmii_crs_dv rmii_rxd[*]}]
set_output_delay -clock rmii_ref -max 8.0 [get_ports {rmii_tx_en rmii_txd[*]}]
set_output_delay -clock rmii_ref -min -2.0 [get_ports {rmii_tx_en rmii_txd[*]}]
