# UltraZed-EV Rev. 1 SOM SYS_CLK and carrier JX2 JA PL Pmod.
set_property PACKAGE_PIN AC8 [get_ports user_sys_clk_p]
set_property PACKAGE_PIN AC7 [get_ports user_sys_clk_n]
set_property IOSTANDARD LVDS [get_ports {user_sys_clk_p user_sys_clk_n}]
create_clock -name sys_clk -period 3.333333 [get_ports user_sys_clk_p]

set_property -dict {PACKAGE_PIN B15 IOSTANDARD LVCMOS33} [get_ports dac_bck]
set_property -dict {PACKAGE_PIN A15 IOSTANDARD LVCMOS33} [get_ports dac_lrck]
set_property -dict {PACKAGE_PIN A17 IOSTANDARD LVCMOS33} [get_ports dac_din]
set_property SLEW SLOW [get_ports {dac_bck dac_lrck dac_din}]

# Reserve 20 ns of setup and hold for the DAC and short bench wiring.
create_generated_clock -name dac_bck_out -source [get_pins forward_bclk/C] -divide_by 1 [get_ports dac_bck]
set_output_delay -clock dac_bck_out -max 20 [get_ports {dac_lrck dac_din}]
set_output_delay -clock dac_bck_out -min -20 [get_ports {dac_lrck dac_din}]
