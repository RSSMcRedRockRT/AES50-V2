# Logical interface clocks for implementation checks. Add the verified board
# pin assignments, I/O standards, and external interface timing before programming.
create_clock -name audio_clk -period 20.345052 [get_ports audio_clk]
create_clock -name rmii_clk -period 20.000 [get_ports rmii_clk]
