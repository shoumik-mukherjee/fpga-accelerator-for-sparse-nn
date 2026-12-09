# scripts/clock_route_probe.tcl -- how is the clk net routed in the step-6p OOC builds (build/power_stagec/impl_m{1,2}.dcp)?
# Counts the routing nodes / PIPs of clk by wire type (global clock spines vs general interconnect). Read-only.
# Usage: vivado -mode batch -nojournal -log build/clock_probe/route.log -source scripts/clock_route_probe.tcl [-tclargs <dir>]
set root [file normalize [pwd]]
set IN $root/build/power_stagec
if {[info exists argv] && [llength $argv]} { set IN [file normalize [lindex $argv 0]] }
foreach m {1 2} {
    if {![file exists $IN/impl_m$m.dcp]} { puts "CROUTE: mode=$m no checkpoint in $IN"; continue }
    open_checkpoint $IN/impl_m$m.dcp
    set n [get_nets -of_objects [get_ports clk]]
    if {[llength $n] > 1} { set n [lindex $n 0] }
    foreach c [get_cells -quiet -hier -filter {PRIMITIVE_GROUP == CLOCK}] {
        set n2 [get_nets -quiet -of_objects [get_pins -quiet -filter {DIRECTION == OUT} -of_objects $c]]
        if {$n2 ne ""} { set n $n2 }
    }
    set nodes [get_nodes -quiet -of_objects $n]
    set pips  [get_pips  -quiet -of_objects $n]
    set by {}
    foreach x $nodes {
        set w [lindex [split $x /] end]
        regsub {_?[0-9]+$} $w {} w
        regsub {[0-9]+} $w {N} w
        dict incr by $w
    }
    set top [lrange [lsort -stride 2 -index 1 -integer -decreasing $by] 0 39]
    puts "CROUTE: mode=$m net=$n type=[get_property TYPE $n] nodes=[llength $nodes] pips=[llength $pips]"
    puts "CROUTE_TYPES: mode=$m $top"
    close_design
}
puts "CROUTE_DONE"
