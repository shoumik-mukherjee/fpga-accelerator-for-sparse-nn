# scripts/clock_trial_phase4.tcl -- Phase 4 stage E: TRIAL only. Place and route the Phase 4 board design with a shorter clock
# period and report whether timing is met. Same sources and steps as board/build_board_phase4.tcl; the constraints are a copy
# of board/basys3.xdc with only the clock period changed. No bitstream. The board clock stays 100 MHz: using a faster clock
# would also need a clock generator (MMCM) and new UART dividers, which are not part of this trial.
# Usage (project root), one Vivado at a time:
#   vivado -mode batch -nojournal -log build/clock_trial/p<period>/run.log -source scripts/clock_trial_phase4.tcl -tclargs <period_ns>
set per [format %.2f [lindex $argv 0]]
set out build/clock_trial/p[lindex $argv 0]
file mkdir $out
foreach f [concat [glob rtl_nn/*.v] [glob board/rtl/*.v]] { read_verilog $f }
read_mem [glob board/mem/*.mem]
set fh [open board/basys3.xdc r]; set x [read $fh]; close $fh
set n [regsub {\-period 10\.00 \-waveform \{0 5\}} $x "-period $per" x]
if {$n != 1} { error "clock line not found once in board/basys3.xdc" }
set fh [open $out/trial.xdc w]; puts $fh $x; close $fh
read_xdc $out/trial.xdc
synth_design -top basys3_stagec -part xc7a35tcpg236-1
opt_design
place_design
route_design
report_timing_summary -file $out/timing.rpt
report_utilization    -file $out/util.rpt
report_timing -max_paths 3 -file $out/worst_paths.rpt
set wns [get_property SLACK [get_timing_paths -delay_type max -max_paths 1]]
set whs [get_property SLACK [get_timing_paths -delay_type min -max_paths 1]]
puts "CLOCK_TRIAL: period=[get_property PERIOD [get_clocks sys_clk_pin]] ns WNS=$wns WHS=$whs timing_met=[expr {$wns >= 0 && $whs >= 0 ? {YES} : {NO}}]"
