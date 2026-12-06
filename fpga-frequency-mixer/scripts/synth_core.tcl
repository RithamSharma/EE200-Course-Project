set root [file normalize [file join [file dirname [info script]] ..]]
read_verilog -sv [file join $root rtl ram_sdp.sv]
read_verilog -sv [file join $root rtl fft64_iterative.sv]
read_verilog -sv [file join $root rtl ee200_fpga_mixer_top.sv]
synth_design -top ee200_fpga_mixer_top -part xc7s50csga324-1
create_clock -period 10.000 -name clk [get_ports clk]
report_utilization -file [file join $root results utilization_core.txt]
report_timing_summary -file [file join $root results timing_synth_core.txt]
write_checkpoint -force [file join $root results core_synth.dcp]
