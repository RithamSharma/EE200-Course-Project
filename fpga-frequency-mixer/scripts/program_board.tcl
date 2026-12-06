open_hw_manager
connect_hw_server
open_hw_target

set devices [get_hw_devices]

if {[llength $devices] == 0} {
    puts "ERROR: No FPGA detected."
    exit 1
}

puts "Detected FPGA devices:"
puts $devices

set dev [lindex $devices 0]

current_hw_device $dev
refresh_hw_device $dev

set bitfile [file normalize "results/ee200_mixer.bit"]

if {![file exists $bitfile]} {
    puts "ERROR: Bitstream not found at:"
    puts $bitfile
    exit 1
}

puts "Using bitstream:"
puts $bitfile

set_property PROGRAM.FILE $bitfile $dev

puts "Programming FPGA..."
program_hw_devices $dev

puts "===================================="
puts " FPGA PROGRAMMING COMPLETE"
puts "===================================="

close_hw_target
disconnect_hw_server
close_hw_manager

exit