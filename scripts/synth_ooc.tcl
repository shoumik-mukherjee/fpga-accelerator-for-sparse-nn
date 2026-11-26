# scripts/synth_ooc.tcl -- out-of-context synthesis of one Stage C module alone (10 ns clock, as on the board)
# Usage (project root):
#   vivado -mode batch -nojournal -log build/synth_<top>/synth.log -source scripts/synth_ooc.tcl -tclargs <top> [<dep> ...] [-mem <dir>]
#   -mem <dir>: read_mem every <dir>/*.mem (ROM init files of the top, e.g. board/mem)
# Reads rtl_nn/<top>.v (+ rtl_nn/<dep>.v for each submodule) and constrs/stagec_ooc.xdc;
# writes build/synth_<top>/util.rpt and timing.rpt.
set top  [lindex $argv 0]
set part xc7a35tcpg236-1
set out  build/synth_$top
file mkdir $out
read_verilog rtl_nn/$top.v
set rest [lrange $argv 1 end]
set mi [lsearch $rest -mem]
if {$mi >= 0} { read_mem [glob [lindex $rest [expr {$mi + 1}]]/*.mem]; set rest [lreplace $rest $mi [expr {$mi + 1}]] }
foreach dep $rest { read_verilog rtl_nn/$dep.v }
read_xdc -mode out_of_context constrs/stagec_ooc.xdc
synth_design -top $top -part $part -mode out_of_context
report_utilization    -file $out/util.rpt
report_timing_summary -file $out/timing.rpt
set lat [llength [get_cells -quiet -hier -filter {PRIMITIVE_TYPE =~ REGISTER.LATCH.*}]]
puts "OOC_SYNTH: top=$top latches=$lat WNS=[get_property SLACK [get_timing_paths -delay_type max -max_paths 1]] (10 ns)"
