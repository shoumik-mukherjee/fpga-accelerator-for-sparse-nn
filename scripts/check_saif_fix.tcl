# scripts/check_saif_fix.tcl  -- compare SAIF annotation before/after scripts/fix_saif.py
# Run in Vivado: Tools -> Run Tcl Script... (any open design is closed; nothing is saved)
# Needs: vivado_nn/impl_<v>.dcp, vivado_nn/<v>_s50.saif and vivado_nn/<v>_s50_fixed.saif
set ROOT D:/Shoumik/wt-phase3
set SP   50
set rows {}

proc matched {txt} {
    if {[regexp {Design Nets Matched\s*\|\s*([0-9]+%\s*\([0-9]+/[0-9]+\))} $txt -> m]} { return $m }
    return "?"
}
proc field {txt name} {
    if {[regexp "$name\\s*\\|\\s*(<?\[0-9.\]+)" $txt -> v]} { return $v }
    return "?"
}

foreach v {gated base} {
    catch {close_design}
    open_checkpoint $ROOT/vivado_nn/impl_${v}.dcp
    create_clock -period 6.0 -name clk [get_ports clk]
    set_operating_conditions -junction_temp 40
    foreach kind {original fixed} {
        set f [expr {$kind eq "original" ? "$ROOT/vivado_nn/${v}_s${SP}.saif" : "$ROOT/vivado_nn/${v}_s${SP}_fixed.saif"}]
        if {![file exists $f]} { lappend rows [format "%-6s %-9s  MISSING %s" $v $kind $f]; continue }
        reset_switching_activity -all
        read_saif -strip_path tb_nn/dut $f
        set t [report_power -return_string]
        lappend rows [format "%-6s %-9s  nets matched %-20s  dynamic %-6s W  (signals %s, logic %s, clocks %s, BRAM %s, DSP %s)" \
            $v $kind [matched $t] [field $t {Dynamic \(W\)}] [field $t Signals] [field $t {Slice Logic}] [field $t Clocks] [field $t {Block RAM}] [field $t DSPs]]
    }
    close_design
}
puts ""
puts "=================== SAIF annotation: original vs fixed (50 % sparsity) ==================="
foreach r $rows { puts $r }
puts "=========================================================================================="
