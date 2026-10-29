# scripts/power_top.tcl
# Usage (project root): vivado -mode batch -source scripts/power_top.tcl
# All methodology parameters come from vivado_out/flow.cfg (written by synth_top.tcl).
# Auto-selects the read_saif -strip_path with the best "Design Nets Matched".
# Dynamic rows scaled by (run period / ref period); static is NOT scaled.

set out_dir  vivado_out
if {![file exists ${out_dir}/flow.cfg]} { error "missing ${out_dir}/flow.cfg (run synth_top.tcl first)" }
source ${out_dir}/flow.cfg
foreach k {period_ns ref_ns scale tb_warm tb_ncyc tb_burst duties run_sdf} {
    if {![info exists $k]} { error "flow.cfg lacks '$k': rerun synth_top.tcl (current version) to regenerate it" }
}
if {![info exists run_hold]} { set run_hold 0 }
set variants {baseline gated}
if {$run_hold} { set variants {baseline baseline_hold gated} }

set strips    {tb_top/dut tb_top dut ""}
set min_match 90.0
set tj_c      40.0
set focus     20
set quant     [expr {1000.0 * 0.001 * $scale}]     ;# mW per printed 0.001 W LSB after scaling
set eps       1e-6

array set ROW {
    Dyn {Dynamic (W)}  Static {Device Static (W)}  Clocks Clocks
    Logic {Slice Logic}  Signals Signals  BRAM {Block RAM}  DSP DSPs
}

puts "=============================== METHODOLOGY ================================"
puts [format " Analysis clock %.2f ns (%.0f MHz), reported at %.2f ns (%.0f MHz): dynamic x%.3f, static NOT scaled" \
      $period_ns [expr {1000.0/$period_ns}] $ref_ns [expr {1000.0/$ref_ns}] $scale]
puts [format " Quantum per printed cell: %.2f mW (Vivado prints 0.001 W) -> each cell is +/-%.2f mW; a gated-baseline delta is resolvable only if > %.2f mW" $quant [expr {$quant/2.0}] $quant]
puts [format " SAIF window: WARM=%d cycles (%.0f ns), window=%d cycles (%.0f ns), BURST=%d" $tb_warm [expr {$tb_warm*$period_ns}] $tb_ncyc [expr {$tb_ncyc*$period_ns}] $tb_burst]
puts " Vectors: zero-delay simulation of the routed netlist (no glitch power), random full-width inputs every cycle"
puts [format " SDF sign-off in last synth run: %s | Result type: Vivado model estimate, not silicon measurement" [expr {$run_sdf ? "ON" : "OFF"}]]
puts "============================================================================"

proc parse_power {txt} {
    set d [dict create]
    foreach line [split $txt "\n"] {
        if {[regexp {^\|\s*([^|]+?)\s*\|\s*(<?)\s*([0-9]*\.?[0-9]+)\s*\|} $line -> n lt v]} {
            if {![dict exists $d $n]} { dict set d $n [list $v [expr {$lt eq "<"}]] }
        }
    }
    return $d
}

proc match_stats {txt} {
    if {[regexp {Design Nets Matched\s*\|\s*([0-9.]+)%\s*\(\s*(\d+)\s*/\s*(\d+)} $txt -> p m t]} { return [list $p $m $t] }
    return [list -1 0 0]
}

proc apply_saif {saif strip} {
    reset_switching_activity -all
    if {$strip eq ""} { set rc [catch {read_saif $saif} e] } \
    else              { set rc [catch {read_saif -strip_path $strip $saif} e] }
    return $rc
}

proc best_saif {saif strips} {
    set best -1.0; set bs "<none>"
    foreach s $strips {
        if {[apply_saif $saif $s]} { continue }
        lassign [match_stats [report_power -return_string]] p m t
        puts [format "     strip '%s' -> %s%% (%d/%d)" $s $p $m $t]
        if {$p > $best} { set best $p; set bs $s }
    }
    apply_saif $saif $bs
    return [list $best $bs]
}

array set R  {}
array set LB {}

foreach v $variants {
    foreach d $duties {
        set dcp  ${out_dir}/impl_[string map {_hold {}} $v].dcp
        set saif ${out_dir}/${v}_d${d}.saif
        foreach f [list $dcp $saif] { if {![file exists $f]} { error "missing $f (run synth_top.tcl first)" } }

        puts "== power: $v  D=${d}%"
        open_checkpoint $dcp
        create_clock -period $period_ns -name clk [get_ports clk]
        catch {set_operating_conditions -junction_temp $tj_c}

        lassign [best_saif $saif $strips] pct bs
        puts "   using strip '$bs', matched ${pct}%"
        if {$pct < $min_match} {
            puts "   SAIF head:"
            set fh [open $saif r]; puts [string range [read $fh 1500] 0 1500]; close $fh
            error "$v D=$d: only ${pct}% of nets annotated. Compare the SAIF INSTANCE path above with the design net names and adjust the log_saif scope or strips."
        }

        set txt [report_power -return_string]
        set fh [open ${out_dir}/${v}_d${d}_power.rpt w]; puts $fh $txt; close $fh

        set p [parse_power $txt]
        foreach k {Dyn Static Clocks Logic Signals BRAM DSP} {
            set w 0.0; set lb 0
            if {[dict exists $p $ROW($k)]} {
                lassign [dict get $p $ROW($k)] w lb
                if {$lb} { set w 0.0005 }
            } elseif {$k eq "Dyn" || $k eq "Static"} {
                error "report_power: row '$ROW($k)' not found for $v D=$d"
            }
            if {$k eq "Static"} { set R($v,$d,$k) [expr {$w * 1000.0}] } \
            else                { set R($v,$d,$k) [expr {$w * 1000.0 * $scale}] }
            set LB($v,$d,$k) $lb
        }
        set R($v,$d,Total) [expr {$R($v,$d,Static) + $R($v,$d,Dyn)}]
        set LB($v,$d,Total) 0
        set R($v,$d,match) $pct
        close_design
    }
}

proc fmt {v d k} {
    global R LB quant
    if {$LB($v,$d,$k)} { return "<[format %.2f $quant]" }
    return [format %.2f $R($v,$d,$k)]
}
# savings string; a delta of one quantum or less is not resolvable
proc sav {b g} {
    global quant eps
    if {abs($b - $g) <= $quant + $eps} { return "~0 (<=q)" }
    return [format "%.1f%%" [expr {$b > 0 ? 100.0 * ($b - $g) / $b : 0.0}]]
}

proc linfit {xs ys} {
    set n [llength $xs]; set sx 0.0; set sy 0.0; set sxx 0.0; set sxy 0.0; set syy 0.0
    foreach x $xs y $ys {
        set sx [expr {$sx+$x}]; set sy [expr {$sy+$y}]
        set sxx [expr {$sxx+$x*$x}]; set sxy [expr {$sxy+$x*$y}]; set syy [expr {$syy+$y*$y}]
    }
    set dx [expr {$n*$sxx - $sx*$sx}]; set dy [expr {$n*$syy - $sy*$sy}]
    if {$dx == 0} { return [list 0.0 [expr {$sy/$n}] 0.0] }
    set slope [expr {($n*$sxy - $sx*$sy)/$dx}]
    set icpt  [expr {($sy - $slope*$sx)/$n}]
    set r2    [expr {$dy == 0 ? 1.0 : ($n*$sxy - $sx*$sy)**2 / ($dx*$dy)}]
    return [list $slope $icpt $r2]
}

# ---------------- Table 1: duty sweep ----------------
puts ""
puts [format "=== Duty sweep @ %.0f MHz-normalized (mW); every Dyn/Total cell is +/-%.2f mW (q=%.2f) ===" [expr {1000.0/$ref_ns}] [expr {$quant/2.0}] $quant]
puts [format "%5s | %9s %9s %9s | %10s %10s %9s | %8s | %s" "D%" BaseDyn GateDyn "Dyn Sav" BaseTotal GateTotal "Tot Sav" Static "SAIF match b/g"]
puts [string repeat - 104]
foreach d $duties {
    puts [format "%5d | %9s %9s %9s | %10s %10s %9s | %8s | %s/%s%%" $d \
          [fmt baseline $d Dyn] [fmt gated $d Dyn] [sav $R(baseline,$d,Dyn) $R(gated,$d,Dyn)] \
          [fmt baseline $d Total] [fmt gated $d Total] [sav $R(baseline,$d,Total) $R(gated,$d,Total)] \
          [fmt gated $d Static] $R(baseline,$d,match) $R(gated,$d,match)]
}
puts [string repeat - 104]
puts "'~0 (<=q)' = gated-vs-baseline delta within one print quantum: no measurable difference (neither a saving nor a penalty)."

# ---------------- Table 1.5: Gated vs BOTH baselines ----------------
if {$run_hold} {
    puts ""
    puts [format "=== Gated vs BOTH baselines @ %.0f MHz-normalized (mW), q=%.2f ===" [expr {1000.0/$ref_ns}] $quant]
    puts [format "%5s | %9s %9s %9s | %12s %12s | %12s" "D%" BaseRand BaseHold GateDyn "Sav vs Rand" "Sav vs Hold" "TotSav vs Hold"]
    puts [string repeat - 90]
    foreach d $duties {
        puts [format "%5d | %9s %9s %9s | %12s %12s | %12s" $d \
              [fmt baseline $d Dyn] [fmt baseline_hold $d Dyn] [fmt gated $d Dyn] \
              [sav $R(baseline,$d,Dyn) $R(gated,$d,Dyn)] \
              [sav $R(baseline_hold,$d,Dyn) $R(gated,$d,Dyn)] \
              [sav $R(baseline_hold,$d,Total) $R(gated,$d,Total)]]
    }
    puts [string repeat - 90]
    puts "BaseRand = CE tied high, fresh random operands every cycle. BaseHold = CE tied high, operands frozen when idle."
}

# ---------------- Table 2: component breakdown ----------------
set fd [expr {[lsearch -exact $duties $focus] >= 0 ? $focus : [lindex $duties 0]}]
puts ""
puts [format "=== Dynamic breakdown at D=%d%% (mW, cells +/-%.2f) ===" $fd [expr {$quant/2.0}]]
puts [format "%-8s | %9s %9s %9s | %9s" Comp Baseline Gated Delta "Sav"]
puts [string repeat - 54]
foreach k {Dyn DSP Signals Logic Clocks BRAM} {
    set b $R(baseline,$fd,$k); set g $R(gated,$fd,$k)
    puts [format "%-8s | %9s %9s %9.2f | %9s" [expr {$k eq "Dyn" ? "Total" : $k}] \
          [fmt baseline $fd $k] [fmt gated $fd $k] [expr {$g-$b}] [sav $b $g]]
}
puts [string repeat - 54]

# ---------------- Linearity fit ----------------
set xs {}; set ys {}; set bsum 0.0
foreach d $duties {
    lappend xs [expr {$d/100.0}]; lappend ys $R(gated,$d,Dyn)
    set bsum [expr {$bsum + $R(baseline,$d,Dyn)}]
}
set bmean [expr {$bsum / [llength $duties]}]
lassign [linfit $xs $ys] slope icpt r2
puts ""
puts [format "Gated Dyn(D) = %.2f + %.2f*D mW  (R^2 = %.4f)" $icpt $slope $r2]
puts [format "Baseline Dyn  = %.2f mW (mean over sweep)" $bmean]
puts [format "Fixed floor at D=0 (clock pins, CE/valid FFs, input nets) = %.2f mW" $icpt]
if {$slope > 0} { puts [format "Break-even duty = %.0f%% (resolution-limited: +/-%.2f mW on the intercept terms)" [expr {100.0*($bmean - $icpt)/$slope}] $quant] }

puts ""
puts "Notes:"
puts " * '<x' cells are below Vivado's 0.001 W print floor; the bound is shown, the midpoint is used in math."
puts " * Static power is not frequency-normalized; total saving = dynamic saving diluted by static."
puts " * Savings are pre-silicon, SAIF-annotated estimates; zero-delay vectors exclude glitch power."
puts " * Raw reports: ${out_dir}/<variant>_d<duty>_power.rpt | sign-off: ${out_dir}/<variant>_signoff.txt"