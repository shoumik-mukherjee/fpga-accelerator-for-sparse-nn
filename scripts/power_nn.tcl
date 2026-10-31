# Usage: source scripts/power_nn.tcl                 (strict: aborts if <90% nets annotated)
#        set argv {lowmatch}; source scripts/power_nn.tcl   (continue, results marked PRELIMINARY)
set out_dir vivado_nn
source $out_dir/flow_nn.cfg            ;# period_ns ref_ns scale sparsities len
set variants {base gated}
set strips   {tb_nn/dut tb_nn dut ""}
set min_match 90.0
set tj_c 40.0
set focus 50
set quant $scale                       ;# mW per printed 0.001 W LSB after scaling
set eps 1e-6
set lowmatch 0
if {[info exists argv]} { foreach a $argv { if {$a eq "lowmatch"} { set lowmatch 1 } } }

array set ROW {Dyn {Dynamic (W)} Static {Device Static (W)} Clocks Clocks Logic {Slice Logic}
               Signals Signals BRAM {Block RAM} DSP DSPs}

proc parse_power {txt} {
    set d [dict create]
    foreach line [split $txt "\n"] {
        if {[regexp {^\|\s*([^|]+?)\s*\|\s*(<?)\s*([0-9]*\.?[0-9]+)\s*\|} $line -> n lt v]} {
            if {![dict exists $d $n]} { dict set d $n [list $v [expr {$lt eq "<"}]] }
        }
    }
    return $d
}
proc match_pct {txt} {
    if {[regexp {Design Nets Matched\s*\|\s*([0-9.]+)%} $txt -> p]} { return $p }
    return -1
}
proc apply_saif {saif strip} {
    reset_switching_activity -all
    if {$strip eq ""} { return [catch {read_saif $saif}] }
    return [catch {read_saif -strip_path $strip $saif}]
}
proc best_saif {saif strips} {
    set best -1.0; set bs ""
    foreach s $strips {
        if {[apply_saif $saif $s]} continue
        set p [match_pct [report_power -return_string]]
        puts "     strip '$s' -> $p%"
        if {$p > $best} { set best $p; set bs $s }
    }
    apply_saif $saif $bs
    return [list $best $bs]
}
proc dump_unannotated {tag} {
    global out_dir
    set f $out_dir/unannotated_${tag}.rpt
    if {[catch {report_switching_activity -list_not_annotated -file $f} e]} {
        puts "   note: report_switching_activity -list_not_annotated failed: $e  (see: report_switching_activity -help)"
        return
    }
    set fh [open $f r]; set t [read $fh]; close $fh
    puts "   unannotated nets listed in $f; first lines:"
    puts [join [lrange [split $t "\n"] 0 40] "\n"]
}

puts "METHODOLOGY: ${period_ns} ns run, dynamic x$scale to [expr {1000.0/$ref_ns}] MHz, static not scaled; quantum $quant mW (cells +/-[expr {$quant/2.0}]); zero-delay routed-netlist SAIF over the compute window only"
if {$lowmatch} { puts "MODE: lowmatch (results below $min_match% annotation are PRELIMINARY)" }

array set R {}
array set LB {}
set dumped 0
set prelim 0
foreach v $variants {
    foreach sp $sparsities {
        set dcp  $out_dir/impl_${v}.dcp
        set saif $out_dir/${v}_s${sp}.saif
        foreach f [list $dcp $saif] { if {![file exists $f]} { error "missing $f (run synth_nn.tcl)" } }
        puts "== power: $v  sparsity ${sp}%"
        open_checkpoint $dcp
        create_clock -period $period_ns -name clk [get_ports clk]
        catch {set_operating_conditions -junction_temp $tj_c}
        lassign [best_saif $saif $strips] pct bs
        puts "   strip '$bs' matched ${pct}%"
        if {$pct < $min_match} {
            if {!$dumped} { dump_unannotated ${v}_s${sp}; set dumped 1 }
            if {!$lowmatch} { error "$v s$sp: only ${pct}% nets annotated; rerun with: set argv {lowmatch}  (preliminary) after checking vivado_nn/unannotated_*.rpt" }
            set prelim 1
        }
        set txt [report_power -return_string]
        set fh [open $out_dir/${v}_s${sp}_power.rpt w]; puts $fh $txt; close $fh
        set p [parse_power $txt]
        foreach k {Dyn Static Clocks Logic Signals BRAM DSP} {
            set w 0.0; set lb 0
            if {[dict exists $p $ROW($k)]} { lassign [dict get $p $ROW($k)] w lb; if {$lb} { set w 0.0005 } }
            if {$k eq "Static"} { set R($v,$sp,$k) [expr {$w*1000.0}] } else { set R($v,$sp,$k) [expr {$w*1000.0*$scale}] }
            set LB($v,$sp,$k) $lb
        }
        set R($v,$sp,Total) [expr {$R($v,$sp,Static) + $R($v,$sp,Dyn)}]
        set LB($v,$sp,Total) 0
        set R($v,$sp,match) $pct
        close_design
    }
}

proc fmt {v sp k} { global R LB quant; if {$LB($v,$sp,$k)} { return "<[format %.2f $quant]" }; return [format %.2f $R($v,$sp,$k)] }
proc sav {b g} {
    global quant eps
    if {abs($b-$g) <= $quant + $eps} { return "~0 (<=q)" }
    return [format "%.1f%%" [expr {$b > 0 ? 100.0*($b-$g)/$b : 0.0}]]
}
proc skip_rate {sp} {
    global out_dir
    set f $out_dir/mem/s$sp/stats.txt
    if {![file exists $f]} { return "?" }
    set fh [open $f r]; set t [read $fh]; close $fh
    regexp {skip_rate=([0-9.]+)} $t -> r
    return [format %.1f [expr {$r*100.0}]]
}

puts ""
puts "=== Sparsity sweep (mW @ [expr {1000.0/$ref_ns}] MHz): GATE_EN=0 (base) vs GATE_EN=1 (gated)[expr {$prelim ? {  ** PRELIMINARY: annotation below 90% **} : {}}] ==="
puts [format "%6s %7s | %9s %9s %9s | %9s %9s %9s | %7s | %s" "target" "actual" BaseDyn GateDyn "Dyn Sav" BaseTot GateTot "Tot Sav" Static "annot b/g"]
puts [string repeat - 108]
foreach sp $sparsities {
    puts [format "%5d%% %6s%% | %9s %9s %9s | %9s %9s %9s | %7s | %s/%s%%" $sp [skip_rate $sp] \
        [fmt base $sp Dyn] [fmt gated $sp Dyn] [sav $R(base,$sp,Dyn) $R(gated,$sp,Dyn)] \
        [fmt base $sp Total] [fmt gated $sp Total] [sav $R(base,$sp,Total) $R(gated,$sp,Total)] [fmt gated $sp Static] \
        $R(base,$sp,match) $R(gated,$sp,match)]
}
puts [string repeat - 108]

set fd [expr {[lsearch -exact $sparsities $focus] >= 0 ? $focus : [lindex $sparsities 0]}]
puts ""
puts "=== Dynamic breakdown at ${fd}% target sparsity (mW) ==="
puts [format "%-8s | %9s %9s %9s | %9s" Comp Base Gated Delta Sav]
foreach k {Dyn DSP BRAM Logic Signals Clocks} {
    puts [format "%-8s | %9s %9s %9.2f | %9s" [expr {$k eq "Dyn" ? "Total" : $k}] [fmt base $fd $k] [fmt gated $fd $k] \
        [expr {$R(gated,$fd,$k)-$R(base,$fd,$k)}] [sav $R(base,$fd,$k) $R(gated,$fd,$k)]]
}
puts ""
puts "Target check: dynamic saving 25-35%. Area: compare LUT/FF in $out_dir/base_summary.txt vs gated_summary.txt (target < 15% LUT overhead)."
puts "Per-run reports: $out_dir/<variant>_s<sp>_power.rpt"