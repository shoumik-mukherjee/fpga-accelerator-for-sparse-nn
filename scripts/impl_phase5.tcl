# scripts/impl_phase5.tcl -- phase5 energy, step 1: out-of-context synthesis, place and route of stagec_top_ov (new weights,
# board/mem_phase5) for MODE 1 (dense) and MODE 2 (2:4), behind one BUFG, with the netlists for scripts/power_phase5_gated.tcl.
# The commands are section 1 of scripts/power_phase4.tcl (same constraints, strategy, 10 ns). A finished mode is kept.
#   vivado -mode batch -nojournal -log build/power_phase5/impl.log -source scripts/impl_phase5.tcl      (folder must exist)
# -rename_top stagec_top: so that the unchanged testbench and the gate scripts can use the netlists.
set part     xc7a35tcpg236-1
set ref_ns   10.0
set MODES    {1 2}
set root [file normalize [pwd]]
if {![file exists $root/rtl_nn/stagec_top_ov.v]} { error "start this in the project root" }
set OUT $root/build/power_phase5
file mkdir $OUT
foreach f [glob rtl_nn/*.v] { read_verilog $f }
read_verilog scripts/stagec_bufg_wrap_ov.v
read_mem [glob board/mem_phase5/*.mem]
foreach m $MODES {
    set dcp $OUT/impl_m$m.dcp
    if {[file exists $OUT/m${m}_impl_done.txt]} { puts "== MODE=$m: reusing $dcp"; continue }
    puts "== MODE=$m: synth / place / route (OOC, 10 ns, BUFG wrapper)"
    synth_design -top stagec_bufg_wrap_ov -part $part -mode out_of_context -flatten_hierarchy full -generic MODE=$m
    create_clock -period $ref_ns -name clk [get_ports clk]
    opt_design; place_design; route_design
    write_checkpoint -force $dcp
    report_utilization    -file $OUT/m${m}_util.rpt
    report_clock_utilization -file $OUT/m${m}_clock_util.rpt
    set cb [get_cells -quiet -hier -filter {PRIMITIVE_GROUP == CLOCK}]
    set gn [get_nets -quiet -of_objects [get_pins -quiet -filter {DIRECTION == OUT} -of_objects $cb]]
    puts "PWRC_CLOCK: mode=$m buffers=[expr {[llength $cb] ? [get_property REF_NAME $cb] : {none}}] site=[expr {[llength $cb] ? [get_property LOC $cb] : {-}}] net=$gn type=[expr {$gn ne {} ? [get_property TYPE $gn] : {-}}] loads=[expr {$gn ne {} ? [get_property FLAT_PIN_COUNT $gn] - 1 : 0}]"
    report_timing_summary -file $OUT/m${m}_timing.rpt
    set wns [get_property SLACK [get_timing_paths -delay_type max -max_paths 1]]
    set whs [get_property SLACK [get_timing_paths -delay_type min -max_paths 1]]
    puts "PWRC_IMPL: mode=$m WNS=$wns WHS=$whs (10 ns)"
    write_verilog -mode timesim -sdf_anno false -rename_top stagec_top -force $OUT/m${m}_timesim.v
    write_sdf     -mode timesim -rename_top stagec_top -force $OUT/m${m}_timesim.sdf
    write_verilog -mode funcsim -rename_top stagec_top -force $OUT/m${m}_funcsim.v
    if {$wns < 0 || $whs < 0} { error "MODE=$m: timing not met (WNS=$wns WHS=$whs)" }
    set fh [open $OUT/m${m}_impl_done.txt w]; puts $fh "WNS=$wns WHS=$whs"; close $fh
    close_design
}

puts "IMPL_PHASE5: DONE"
