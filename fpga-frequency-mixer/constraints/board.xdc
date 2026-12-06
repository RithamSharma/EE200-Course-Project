# EE200 FPGA Frequency Mixer
# Urbana board / XC7S50CSGA324-1

# 100 MHz onboard oscillator
set_property -dict {PACKAGE_PIN N15 IOSTANDARD LVCMOS33} [get_ports clk]
create_clock -period 10.000 -name sys_clk [get_ports clk]

# Reset: BTN0
set_property -dict {PACKAGE_PIN J2 IOSTANDARD LVCMOS25} [get_ports rst]
# PC/FTDI TX -> FPGA RX
set_property -dict {PACKAGE_PIN B16 IOSTANDARD LVCMOS33} [get_ports uart_rx_i]

# FPGA TX -> PC/FTDI RX
set_property -dict {PACKAGE_PIN A16 IOSTANDARD LVCMOS33} [get_ports uart_tx_o]

# Processing-status LED
set_property -dict {PACKAGE_PIN C13 IOSTANDARD LVCMOS33} [get_ports busy_led]

# Board configuration voltage
set_property CFGBVS VCCO [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]