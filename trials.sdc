create_clock -name clk50 -period 20.000 [get_ports CLOCK_50]
derive_pll_clocks
derive_clock_uncertainty
set_false_path -from [get_ports {PS2_CLK PS2_DAT}]
set_false_path -from [get_ports {SW[*]}]
