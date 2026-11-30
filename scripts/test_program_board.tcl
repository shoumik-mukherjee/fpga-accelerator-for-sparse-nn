# scripts/test_program_board.tcl -- offline test of program_board.tcl's JTAG-target choice, in a plain tclsh
# (no Vivado, no hw_server, no JTAG). The Vivado hw commands are stubbed; open_hw_target stops the script, so
# nothing past the target choice runs.
#   tclsh scripts/test_program_board.tcl <case>      case = none | one | two | other_only
# Prints the PROGRAM_ lines of program_board.tcl and exits with its exit code.
set case [lindex $argv 0]
set T(none)       {}
set T(one)        {localhost:3121/xilinx_tcf/Digilent/ABC123}
set T(two)        {localhost:3121/xilinx_tcf/Digilent/ABC123 localhost:3121/xilinx_tcf/Digilent/XYZ789}
set T(other_only) {localhost:3121/xilinx_tcf/Xilinx/000013ca2b4501}
if {![info exists T($case)]} { puts "unknown case $case"; exit 3 }
proc open_hw_manager {args} {}
proc close_hw_manager {args} {}
proc connect_hw_server {args} {}
proc get_hw_targets {args} { global T case; return $T($case) }
proc current_hw_target {t} { puts "STUB current_hw_target $t" }
proc open_hw_target {args} { puts "STUB_STOP: open_hw_target reached (target chosen); stopping before any JTAG access"; exit 0 }
set root [file normalize [file join [file dirname [info script]] ..]]
set argv [list [file join $root board/out/stagec/basys3_stagec.bit]]; set argc 1
source [file join $root scripts/program_board.tcl]
