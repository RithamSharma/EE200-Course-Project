# vivado -mode batch -source scripts/report_existing_checkpoint.tcl -tclargs /path/routed.dcp
if {$argc != 1} {error "Provide a routed checkpoint path"}
set dcp [file normalize [lindex $argv 0]]
if {![file exists $dcp]} {error "Checkpoint does not exist: $dcp"}
open_checkpoint $dcp
set out [file dirname $dcp]
report_utilization -hierarchical -hierarchical_depth 5 -file [file join $out fft_hierarchy.rpt]
report_timing_summary -file [file join $out fft_timing.rpt]
