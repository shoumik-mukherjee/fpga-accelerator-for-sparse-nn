# scripts/fc_clock_check.tcl -- read-only: do the FC-layer builds (vivado_nn24/impl_{pbase,pgated,s24base,s24gated}.dcp,
# used by power_nn24.tcl and signoff_nn24.tcl; fbase = impl_pbase with the unpruned weights) have a clock buffer and a
# routed clock net? Prints one FCCLK line per build. Nothing is written except the log.
# Usage: vivado -mode batch -nojournal -log build/fc_clock_check/fc_clock_check.log -source scripts/fc_clock_check.tcl [-tclargs <dir>]
set IN [file normalize [pwd]]/vivado_nn24
if {[info exists argv] && [llength $argv]} { set IN [file normalize [lindex $argv 0]] }   ;# optional: another checkpoint folder
foreach d {pbase pgated s24base s24gated} {
    set dcp $IN/impl_$d.dcp
    if {![file exists $dcp]} { puts "FCCLK: $d no checkpoint"; continue }
    set t0 [clock seconds]
    open_checkpoint $dcp
    set bufs [get_cells -quiet -hier -filter {REF_NAME =~ BUFG*}]   ;# (PRIMITIVE_GROUP == CLOCK matched nothing, see fc_power_matched_clock.md)
    set port [get_ports -quiet clk]
    set n [get_nets -quiet -of_objects $port]
    foreach c $bufs {
        set n2 [get_nets -quiet -of_objects [get_pins -quiet -filter {DIRECTION == OUT} -of_objects $c]]
        if {$n2 ne ""} { set n $n2 }
    }
    set loads [llength [get_pins -quiet -leaf -filter {DIRECTION == IN && IS_CLOCK} -of_objects $n]]
    set nodes [llength [get_nodes -quiet -of_objects $n]]
    set pips  [llength [get_pips  -quiet -of_objects $n]]
    set rs [get_property -quiet ROUTE_STATUS $n]
    set src [get_property -quiet HD.CLK_SRC $port]
    set refs {}
    foreach c $bufs { lappend refs "[get_property REF_NAME $c]@[get_property LOC $c]" }
    puts "FCCLK: $d buffers=[llength $bufs] ([join $refs ,]) clock_net=$n type=[get_property -quiet TYPE $n] route_status=$rs nodes=$nodes pips=$pips clock_loads=$loads HD.CLK_SRC='$src' open_s=[expr {[clock seconds]-$t0}]"
    close_design
}
puts "FCCLK_DONE"
