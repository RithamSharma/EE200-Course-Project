# vivado -mode batch -source scripts/benchmark_impl.tcl -tclargs 0 1
# arguments: OPT_BITREV ENABLE_PERF. Each run gets a separate directory.
set root [file normalize [file join [file dirname [info script]] ..]]
set opt 0
set perf 1
if {$argc > 0} {set opt [lindex $argv 0]}
if {$argc > 1} {set perf [lindex $argv 1]}
if {$opt ni {0 1} || $perf ni {0 1}} {error "Expected OPT_BITREV ENABLE_PERF (0 or 1)"}
set out [file join $root results impl_opt${opt}_perf${perf}]
file mkdir $out
foreach f {ram_sdp fft64_iterative ee200_fpga_mixer_top uart_rx uart_tx ee200_uart_top} {
  read_verilog -sv [file join $root rtl ${f}.sv]
}
read_xdc [file join $root constraints board.xdc]
synth_design -top ee200_uart_top -part xc7s50csga324-1 -flatten_hierarchy rebuilt -generic [list OPT_BITREV=$opt ENABLE_PERF=$perf]
report_utilization -hierarchical -hierarchical_depth 5 -file [file join $out synth_hierarchy.rpt]
opt_design
place_design
phys_opt_design
route_design
report_utilization -file [file join $out utilization.rpt]
report_utilization -hierarchical -hierarchical_depth 5 -file [file join $out fft_hierarchy.rpt]
report_timing_summary -file [file join $out fft_timing.rpt]
report_timing -max_paths 20 -file [file join $out critical_paths.rpt]
report_route_status -file [file join $out route_status.rpt]
# Count synthesized primitives by reconstructed hierarchy and FFT leaf-name category.
# Categories are best-effort attribution, not exclusive functional module hierarchy.
set fp [open [file join $out primitive_by_name.csv] w]
puts $fp "cell,ref_name"
foreach c [get_cells -hierarchical -filter {IS_PRIMITIVE == 1}] {
  puts $fp "[get_property NAME $c],[get_property REF_NAME $c]"
}
close $fp
write_checkpoint -force [file join $out routed.dcp]
write_bitstream -force [file join $out ee200_mixer.bit]
