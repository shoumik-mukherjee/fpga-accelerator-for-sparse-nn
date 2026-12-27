# scripts/impl_phase5_edge.tcl -- copy of scripts/impl_phase5.tcl for the EDGE board's chip, xc7a50tftg256-1 (the Basys 3 has the
# xc7a35tcpg236-1). Same commands, constraints and weights; only the part and the output folder differ.
#   vivado -mode batch -nojournal -log build/power_phase5_edge/impl.log -source scripts/impl_phase5_edge.tcl      (folder must exist)
set part     xc7a50tftg256-1
set ref_ns   10.0
set MODES    {1 2}
set root [file normalize [pwd]]
if {![file exists $root/rtl_nn/stagec_top_ov.v]} { error "start this in the project root" }
set OUT $root/build/power_phase5_edge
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

puts "IMPL_PHASE5_EDGE: DONE"
