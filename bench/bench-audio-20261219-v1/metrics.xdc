set_max_delay -datapath_only 6.6 -from [get_clocks audio_raw] -to [get_pins -hierarchical -filter {NAME =~ *meta_history_reg*/D}]
