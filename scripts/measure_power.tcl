# scripts/measure_power.tcl -- higher-resolution power read-out experiment (Step 2.2)
# Run in Vivado: Tools -> Run Tcl Script...   (closes any open design; nothing is saved)
# Uses the FIXED SAIFs (scripts/fix_saif.py) -> 100 % annotation.
# Writes everything to vivado_nn/prec/ :
#   <v>_6ns.rpt / .xml / .xpe      report at the real 6.0 ns clock (text, XML, XPE export)
#   <v>_6ns_hier.rpt               per-module breakdown (lanes, BRAMs, controller)
#   <v>_0p6ns.rpt / .xml           same activity analysed at a 10x faster clock (0.6 ns)
# Every command is wrapped in catch: an unsupported option is logged, not fatal.
set ROOT D:/Shoumik/wt-phase3
set SP   50
set OUT  $ROOT/vivado_nn/prec
file mkdir $OUT
set log {}

proc try {label script} {
    global log
    if {[catch {uplevel 1 $script} e]} { lappend log "  FAILED $label: $e" } else { lappend log "  ok     $label" }
}

foreach v {gated base} {
    set saif $ROOT/vivado_nn/${v}_s${SP}_fixed.saif
    if {![file exists $saif]} { lappend log "MISSING $saif (run scripts/fix_saif.py first)"; continue }
    catch {close_design}
    open_checkpoint $ROOT/vivado_nn/impl_${v}.dcp
    set_operating_conditions -junction_temp 40
    lappend log "== $v"
    foreach {tag period} {6ns 6.0 0p6ns 0.6} {
        create_clock -period $period -name clk [get_ports clk]
        reset_switching_activity -all
        read_saif -strip_path tb_nn/dut $saif
        try "$v $tag text"  { report_power -file $OUT/${v}_${tag}.rpt }
        try "$v $tag xml"   { report_power -format xml -file $OUT/${v}_${tag}.xml }
        if {$tag eq "6ns"} {
            try "$v $tag xpe"  { report_power -xpe $OUT/${v}_${tag}.xpe }
            try "$v $tag hier" { report_power -hierarchical_depth 4 -file $OUT/${v}_${tag}_hier.rpt }
        }
    }
    close_design
}
puts ""
puts "================ measure_power.tcl results ($OUT) ================"
foreach l $log { puts $l }
puts "Files written:"
foreach f [lsort [glob -nocomplain $OUT/*]] { puts [format "  %-28s %8d bytes" [file tail $f] [file size $f]] }
puts "=================================================================="
