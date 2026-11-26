# scripts/synth_requant_pool.tcl -- Stage C step 3: out-of-context synthesis of rtl_nn/requant_pool.v alone
# Usage (project root):  vivado -mode batch -nojournal -log build/synth_requant_pool/synth.log -source scripts/synth_requant_pool.tcl
# Writes build/synth_requant_pool/: util.rpt, timing.rpt (10 ns clock, as on the board)
set part xc7a35tcpg236-1
set out  build/synth_requant_pool
file mkdir $out
read_verilog rtl_nn/requant_pool.v
read_xdc -mode out_of_context constrs/requant_pool_ooc.xdc
synth_design -top requant_pool -part $part -mode out_of_context
report_utilization    -file $out/util.rpt
report_timing_summary -file $out/timing.rpt
set lat [llength [get_cells -quiet -hier -filter {PRIMITIVE_TYPE =~ REGISTER.LATCH.*}]]
puts "RQP_SYNTH: latches=$lat WNS=[get_property SLACK [get_timing_paths -delay_type max -max_paths 1]] (10 ns)"
