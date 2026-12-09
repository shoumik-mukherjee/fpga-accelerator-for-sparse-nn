# MATCHED-CLOCK COPY of scripts/power_nn24.tcl (made 2026-12-09; the original is unchanged). Differences:
#   * every FC core is built inside scripts/fc_bufg_wrap.v (one BUFG on clk inside the out-of-context design), same
#     generics, part, 6 ns constraint, strategy and flatten_hierarchy as the original; no HD.CLK_SRC (as before)
#   * netlists / SDF written with -rename_top accel_top / accel24_top, so the unchanged tb_nn.v / tb_nn24.v simulate them
#   * outputs in build/fc_mc/ (vivado_nn24/ is only read: the test data cnn/img0..4 and mem24/)
#   Usage: vivado -mode batch -nojournal -log build/fc_mc/<name>.log -source scripts/power_nn24_mc.tcl [-tclargs ...]
# scripts/power_nn24.tcl -- Phase 3 Step 3b: power, energy and area of the 4 designs (run after synth_nn24.tcl)
# Usage (project root):  vivado -mode batch -source scripts/power_nn24.tcl -log vivado_nn24/power_nn24.log
#        real CNN data:  ... -source scripts/power_nn24.tcl -tclargs cnn   (after synth_nn24.tcl -tclargs cnn)
#                        reference = fbase (UNPRUNED network on the dense always-on design)
#        strict: aborts if < 90 % of nets are annotated  (Vivado Tcl console: set argv {lowmatch}; source ... to continue)
# Same method as power_nn.tcl. Adds: energy per job (dynamic power x compute-window time) and area overhead.
#   pbase = dense always-on reference; every saving / overhead below is relative to pbase.
set out_dir build/fc_mc
set cnn_mode 0
if {[info exists argv]} { foreach a $argv { if {$a eq "cnn"} { set cnn_mode 1 } } }
source $out_dir/[expr {$cnn_mode ? "flow_nn24_cnn.cfg" : "flow_nn24.cfg"}]   ;# period_ns ref_ns scale sparsities len variants
set strips   {tb_nn/dut tb_nn24/dut tb_nn tb_nn24 dut ""}
set min_match 90.0
set tj_c 40.0
set focus 50
set quant $scale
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


proc read_txt {f} { if {![file exists $f]} { return "" }; set fh [open $f r]; set t [read $fh]; close $fh; return $t }

puts "METHODOLOGY: ${period_ns} ns zero-delay sim of each routed netlist, dynamic x$scale -> [expr {1000.0/$ref_ns}] MHz, static not scaled; quantum $quant mW; SAIF over the compute window only"
puts "             energy/job = dynamic power x window_cycles x $ref_ns ns. pbase/pgated/s24* run the SAME 2:4-pruned network[expr {$cnn_mode ? {; fbase runs the unpruned one} : {}}]."

array set R {}; array set LB {}; array set CYC {}
set prelim 0; set dumped 0
foreach v $variants {
    foreach sp $sparsities {
        set iv $v
        if {[info exists impl_of] && [dict exists $impl_of $v]} { set iv [dict get $impl_of $v] }
        set dcp  $out_dir/impl_${iv}.dcp
        set saif $out_dir/${v}_s${sp}.saif
        foreach f [list $dcp $saif] { if {![file exists $f]} { error "missing $f (run scripts/synth_nn24.tcl)" } }
        set ct [read_txt $out_dir/${v}_a${sp}_cycles.txt]
        if {![regexp {window_cycles=(\d+)} $ct -> wc]} { error "missing window_cycles for $v a$sp ($out_dir/${v}_a${sp}_cycles.txt)" }
        set CYC($v,$sp) $wc
        puts "== power: $v  activation sparsity ${sp}%  (window $wc cycles)"
        open_checkpoint $dcp
        create_clock -period $period_ns -name clk [get_ports clk]
        catch {set_operating_conditions -junction_temp $tj_c}
        lassign [best_saif $saif $strips] pct bs
        puts "   strip '$bs' matched ${pct}%"
        if {$pct < $min_match} {
            if {!$dumped} { dump_unannotated ${v}_s${sp}; set dumped 1 }
            if {!$lowmatch} { error "$v a$sp: only ${pct}% nets annotated" }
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
        # energy per job in nJ: mW x cycles x ref_ns ns = pJ
        set R($v,$sp,E) [expr {$R($v,$sp,Dyn) * $wc * $ref_ns / 1000.0}]
        set LB($v,$sp,E) 0
        set R($v,$sp,match) $pct
        close_design
    }
}

proc f2 {v sp k} { global R LB quant; if {$LB($v,$sp,$k)} { return "<[format %.2f $quant]" }; return [format %.2f $R($v,$sp,$k)] }
proc pct {ref x} { if {$ref <= 0} { return "?" }; return [format "%+.1f%%" [expr {100.0*($x-$ref)/$ref}]] }

set ref [expr {[lsearch -exact $variants fbase] >= 0 ? "fbase" : "pbase"}]
set others [lsearch -all -inline -not -exact $variants $ref]
puts ""
puts "=== 1. Dynamic power at the same clock (mW @ [expr {1000.0/$ref_ns}] MHz); change vs $ref (negative = saving)[expr {$prelim ? {  ** PRELIMINARY **} : {}}] ==="
set hdr [format "%5s |" [expr {$cnn_mode ? "image" : "act%"}]]; foreach v $variants { append hdr [format " %9s" $v] }; foreach v $others { append hdr [format " %9s" "d_$v"] }
puts $hdr; puts [string repeat - [string length $hdr]]
foreach sp $sparsities {
    set l [format "%5s |" [expr {$cnn_mode ? "img[string range $sp 1 end]" : "$sp%"}]]
    foreach v $variants { append l [format " %9s" [f2 $v $sp Dyn]] }
    foreach v $others { append l [format " %9s" [pct $R($ref,$sp,Dyn) $R($v,$sp,Dyn)]] }
    puts $l
}

puts ""
puts "=== 2. Energy per job (nJ) = dynamic power x compute time; change vs $ref ==="
puts "    (equals the dynamic-power change at EQUAL THROUGHPUT, i.e. each design clocked just fast enough for the same jobs/s)"
set hdr [format "%5s |" [expr {$cnn_mode ? "image" : "act%"}]]; foreach v $variants { append hdr [format " %9s" $v] }; foreach v $others { append hdr [format " %9s" "d_$v"] }
puts $hdr; puts [string repeat - [string length $hdr]]
foreach sp $sparsities {
    set l [format "%5s |" [expr {$cnn_mode ? "img[string range $sp 1 end]" : "$sp%"}]]
    foreach v $variants { append l [format " %9.2f" $R($v,$sp,E)] }
    foreach v $others { append l [format " %9s" [pct $R($ref,$sp,E) $R($v,$sp,E)]] }
    puts $l
}
set l [format "%5s |" "cyc"]; foreach v $variants { append l [format " %9s" $CYC($v,[lindex $sparsities 0])] }; puts $l

set fd [expr {[lsearch -exact $sparsities $focus] >= 0 ? $focus : [lindex $sparsities 0]}]
puts ""
puts "=== 3. Dynamic breakdown at point $fd (mW, same clock) ==="
set hdr [format "%-8s |" Comp]; foreach v $variants { append hdr [format " %9s" $v] }; puts $hdr
foreach k {Dyn DSP BRAM Logic Signals Clocks} {
    set l [format "%-8s |" [expr {$k eq "Dyn" ? "Total" : $k}]]
    foreach v $variants { append l [format " %9s" [f2 $v $fd $k]] }
    puts $l
}
set l [format "%-8s |" Static]; foreach v $variants { append l [format " %9s" [f2 $v $fd Static]] }; puts $l

puts ""
puts "=== 4. Area (routed, from <variant>_util.rpt); overhead vs $ref ==="
proc util {v name} {
    global out_dir
    set t [read_txt $out_dir/${v}_util.rpt]
    if {$t eq ""} { global impl_of; if {[info exists impl_of] && [dict exists $impl_of $v]} { set t [read_txt $out_dir/[dict get $impl_of $v]_util.rpt] } }
    if {[regexp "\\|\\s*$name\\s*\\|\\s*(\[0-9.\]+)\\s*\\|" $t -> n]} { return $n }
    return "?"
}
proc wns {v} {
    global out_dir impl_of
    set t [read_txt $out_dir/${v}_summary.txt]
    if {$t eq "" && [info exists impl_of] && [dict exists $impl_of $v]} { set t [read_txt $out_dir/[dict get $impl_of $v]_summary.txt] }
    if {[regexp {WNS=(-?[0-9.]+)} $t -> w]} { return $w }; return "?"
}
puts [format "%-9s | %6s %8s | %6s %8s | %4s | %8s | %7s" design LUT "d_LUT" FF "d_FF" DSP "BRAMtile" WNS]
set rl [util $ref {Slice LUTs}]; set rf [util $ref {Slice Registers}]
foreach v $variants {
    set lu [util $v {Slice LUTs}]; set ff [util $v {Slice Registers}]
    set dl [expr {[string is double -strict $lu] && [string is double -strict $rl] ? [pct $rl $lu] : "?"}]
    set df [expr {[string is double -strict $ff] && [string is double -strict $rf] ? [pct $rf $ff] : "?"}]
    puts [format "%-9s | %6s %8s | %6s %8s | %4s | %8s | %7s" $v $lu $dl $ff $df [util $v DSPs] [util $v {Block RAM Tile}] [wns $v]]
}
puts ""
if {$cnn_mode} { puts "Reference fbase = unpruned INT8 network on the dense always-on design; pbase = same hardware, 2:4-pruned weights stored dense." }
puts "Targets (Phase-1 slide 12): dynamic power -25..-35% at 25-50% sparsity; LUT overhead < +15%."
puts "Per-run reports: $out_dir/<variant>_s<sp>_power.rpt"
