## UltraZed-EV Rev.1 carrier / UltraZed-EV SOM Rev.1
## 300 MHz SOM clock output #4 on Bank 66
set_property PACKAGE_PIN AC8 [get_ports user_sys_clk_p]
set_property PACKAGE_PIN AC7 [get_ports user_sys_clk_n]
set_property IOSTANDARD LVDS [get_ports user_sys_clk_p]
set_property IOSTANDARD LVDS [get_ports user_sys_clk_n]
create_clock -name user_sys_clk -period 3.333 [get_ports user_sys_clk_p]

## Carrier PL Pmod JA, pins 1-4
set_property PACKAGE_PIN B15 [get_ports {pmod_ja_out[0]}]
set_property PACKAGE_PIN A15 [get_ports {pmod_ja_out[1]}]
set_property PACKAGE_PIN A17 [get_ports {pmod_ja_out[2]}]
set_property PACKAGE_PIN A16 [get_ports {pmod_ja_out[3]}]
set_property IOSTANDARD LVCMOS33 [get_ports {pmod_ja_out[*]}]
