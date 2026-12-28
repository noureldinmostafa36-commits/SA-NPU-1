# ==============================================================================
# SA-NPU-1 — Synopsys Design Constraints (.sdc) for Quartus TimeQuest Analyzer
# Board Oscillator: 50.000 MHz (20.000 ns period) on PIN_23 (clk_50m_i)
# ==============================================================================

create_clock -name clk_50m -period 20.000 [get_ports {clk_50m_i}]
derive_clock_uncertainty

# Asynchronous human/external board I/O paths (internally synchronized by 2-FF stages)
set_false_path -from [get_ports {rst_btn_n_i}]
set_false_path -from [get_ports {key_n_i[*]}]
set_false_path -from [get_ports {uart_rx_i}]

set_false_path -to [get_ports {uart_tx_o}]
set_false_path -to [get_ports {led_n_o[*]}]
set_false_path -to [get_ports {seg_dig_n_o[*]}]
set_false_path -to [get_ports {seg_n_o[*]}]
