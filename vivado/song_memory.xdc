set_property PACKAGE_PIN G31 [get_ports sys_clk_p]
set_property PACKAGE_PIN F31 [get_ports sys_clk_n]
set_property IOSTANDARD LVDS [get_ports {sys_clk_p sys_clk_n}]
create_clock -name ddr_ref -period 3.333 [get_ports sys_clk_p]
# Only the first stage sees the asynchronous calibration flag.
set_false_path -to [get_pins {player/cal_reg[0]/D}]
