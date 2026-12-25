# Keep each Gray word within one source clock period, including relative skew.
set history_source [get_cells -hier -filter {NAME =~ core/endpoint/metrics_reg*}]
set history_capture [get_cells -hier -filter {NAME =~ meta_history_reg*}]
set_max_delay -datapath_only 6.6 -from $history_source -to $history_capture
set_bus_skew 6.6 -from $history_source -to $history_capture
