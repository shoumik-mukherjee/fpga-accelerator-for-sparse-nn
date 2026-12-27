# board/build_board_edge.tcl -- bitstream for the EDGE Artix 7 board (Invent Logics, xc7a50tftg256-1): board/rtl/edge_phase5.v
# (stagec_top_ov, 100 MHz from the 50 MHz board clock) with the weights in board/mem_phase5. Same steps as build_board_phase5.tcl.
# Usage (project root):
#   vivado -mode batch -nojournal -log board/out/phase5_edge/build.log -source board/build_board_edge.tcl [-tclargs <strategy>]
# Strategies: default (as build_board_phase5.tcl) | explore | netdelay | postplace -- the last three only if timing fails.
# Writes board/out/phase5_edge/ (git-ignored): edge_phase5.bit + .dcp + util, timing, drc, io, clocks, methodology .rpt.
# No bitstream (error, and an older one is deleted) unless: timing met, all pins from the XDC, the design clock is 10.000 ns,
# no unclocked / unconstrained internal pins, no latches. Building only: programming the board is a separate step.
set part xc7a50tftg256-1
array set strategies {
    default   {Default Default            {}                Default}
    explore   {Explore Explore            Explore           Explore}
    netdelay  {Explore ExtraNetDelay_high AggressiveExplore AggressiveExplore}
    postplace {Explore ExtraPostPlacementOpt AggressiveExplore NoTimingRelaxation}
}
set strat default
if {[info exists argv] && [llength $argv] > 0} { set strat [lindex $argv 0] }
if {![info exists strategies($strat)]} { error "unknown strategy '$strat': use one of [lsort [array names strategies]]" }
lassign $strategies($strat) d_opt d_place d_phys d_route

set root [file normalize [pwd]]
for {set i 0} {$i < 5 && ![file exists $root/board/rtl/edge_phase5.v]} {incr i} { set root [file dirname $root] }
if {![file exists $root/board/rtl/edge_phase5.v]} { error "project root not found from [pwd]" }
cd $root
set out $root/board/out/phase5_edge
file mkdir $out
file delete -force $out/edge_phase5.bit
if {[llength [get_parts -quiet $part]] == 0} { error "part $part is not installed in this Vivado" }
foreach f {wd w24 idx24 sc_wd sc_w24 sc_idx24 sc_bias_d sc_bias_s sc_rq_d sc_rq_s biasd biass labels sc_pix} {
    if {![file exists board/mem_phase5/$f.mem]} { error "missing board/mem_phase5/$f.mem -- run: python python/export_phase5.py" }
}
foreach f [concat [glob rtl_nn/*.v] [glob board/rtl/*.v]] {
    if {[string match basys3_* [file tail $f]]} { continue }
    puts "rtl: $f"; read_verilog $f
}
read_mem [glob board/mem_phase5/*.mem]
read_xdc board/edge_artix7.xdc

synth_design -top edge_phase5 -part $part

# every port must have its pin and I/O standard from the XDC now, before placement could choose one
foreach p [get_ports] {
    set pin_of($p) [get_property PACKAGE_PIN $p]
    if {$pin_of($p) eq "" || [get_property IOSTANDARD $p] ne "LVCMOS33"} { error "port $p has no pin or not LVCMOS33 in the XDC" }
}
if {[llength [get_pins -quiet {u_rs0/CLR u_rs1/CLR u_rs2/CLR u_rs3/CLR}]] != 4} { error "reset synchroniser CLR pins not found" }

opt_design -directive $d_opt
place_design -directive $d_place
if {$d_phys ne ""} { phys_opt_design -directive $d_phys }
route_design -directive $d_route
write_checkpoint -force $out/edge_phase5.dcp

report_utilization    -file $out/util.rpt
report_timing_summary -file $out/timing.rpt
report_drc            -file $out/drc.rpt
report_io             -file $out/io.rpt
report_clocks         -file $out/clocks.rpt
report_methodology    -file $out/methodology.rpt

set wns [get_property SLACK [get_timing_paths -delay_type max -max_paths 1]]
set whs [get_property SLACK [get_timing_paths -delay_type min -max_paths 1]]
set lat [llength [get_cells -quiet -hier -filter {PRIMITIVE_TYPE =~ REGISTER.LATCH.*}]]
set cnt {}
foreach {lbl flt} {LUT {REF_NAME =~ LUT*} FF {REF_NAME =~ FD*} DSP {REF_NAME == DSP48E1} BRAM {REF_NAME =~ RAMB*} MMCM {REF_NAME =~ MMCM*}} {
    lappend cnt "$lbl=[llength [get_cells -quiet -hier -filter $flt]]"
}
set dclk [get_clocks -quiet -of_objects [get_pins u_rs3/C]]
set per  [expr {[llength $dclk] == 1 ? [get_property PERIOD $dclk] : "none"}]
puts "EDGE_BUILD: $cnt latches=$lat WNS=$wns WHS=$whs clock=$dclk period=$per strategy=$strat part=$part"

# ---------------------------------------------------------------- checks: any problem = no bitstream
set bad {}
if {![string is double -strict $wns] || ![string is double -strict $whs] || $wns < 0 || $whs < 0} {
    lappend bad "timing not met (WNS=$wns WHS=$whs)"
}
if {![string is double -strict $per] || abs($per - 10.0) > 0.0005} { lappend bad "design clock '$dclk' period is $per, not 10.000 ns" }
if {$lat > 0} { lappend bad "$lat latches" }
set ts [report_timing_summary -return_string]
if {![regexp {All user specified timing constraints are met} $ts]} { lappend bad "report_timing_summary: constraints not met (also covers pulse widths)" }
foreach chk {no_clock unconstrained_internal_endpoints} {
    if {![regexp "checking $chk \\((\\d+)\\)" $ts -> n]} { lappend bad "check_timing $chk not found in the timing report"
    } elseif {$n != 0} { lappend bad "check_timing $chk: $n" }
}
foreach p [get_ports] {
    if {[get_property PACKAGE_PIN $p] ne $pin_of($p)} { lappend bad "port $p moved from $pin_of($p) to [get_property PACKAGE_PIN $p]" }
}
if {[llength $bad]} { error "EDGE_BUILD: no bitstream: [join $bad {; }]" }

write_bitstream -force $out/edge_phase5.bit
puts "EDGE_BUILD: bitstream written to $out/edge_phase5.bit"
