# Rev. 1.0 master XDC: SYSCLK1_300_P/N and GPIO_LED_0_LS.
set_property PACKAGE_PIN G31 [get_ports sysclk_p]
set_property PACKAGE_PIN F31 [get_ports sysclk_n]
set_property IOSTANDARD DIFF_SSTL12 [get_ports {sysclk_p sysclk_n}]
create_clock -name sysclk -period 3.333 [get_ports sysclk_p]

set_property PACKAGE_PIN AT32 [get_ports user_led]
set_property IOSTANDARD LVCMOS12 [get_ports user_led]
# This visual indicator has no external synchronous receiver.
set_false_path -to [get_ports user_led]
