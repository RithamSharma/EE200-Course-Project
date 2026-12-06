# Usage: vivado -mode batch -source scripts/impl_uart.tcl
# Fill in constraints/board.xdc with the actual board clock/UART/reset pins first.
set root [file normalize [file join [file dirname [info script]] ..]]
read_verilog -sv [file join $root rtl ram_sdp.sv]
read_verilog -sv [file join $root rtl fft64_iterative.sv]
read_verilog -sv [file join $root rtl ee200_fpga_mixer_top.sv]
read_verilog -sv [file join $root rtl uart_rx.sv]
read_verilog -sv [file join $root rtl uart_tx.sv]
read_verilog -sv [file join $root rtl ee200_uart_top.sv]
read_xdc [file join $root constraints board.xdc]
synth_design -top ee200_uart_top -part xc7s50csga324-1
opt_design
place_design
phys_opt_design
route_design
report_utilization -file [file join $root results utilization_impl.txt]
report_timing_summary -file [file join $root results timing_impl.txt]
report_route_status -file [file join $root results route_status.txt]
write_checkpoint -force [file join $root results routed.dcp]
write_bitstream -force [file join $root results ee200_mixer.bit]
