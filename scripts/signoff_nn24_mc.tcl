# MATCHED-CLOCK COPY of scripts/signoff_nn24.tcl (made 2026-12-09; the original is unchanged). Differences:
#   * every FC core is built inside scripts/fc_bufg_wrap.v (one BUFG on clk inside the out-of-context design), same
#     generics, part, 6 ns constraint, strategy and flatten_hierarchy as the original; no HD.CLK_SRC (as before)
#   * netlists / SDF written with -rename_top accel_top / accel24_top, so the unchanged tb_nn.v / tb_nn24.v simulate them
#   * outputs in build/fc_mc/ (vivado_nn24/ is only read: the test data cnn/img0..4 and mem24/)
#   Usage: vivado -mode batch -nojournal -log build/fc_mc/<name>.log -source scripts/signoff_nn24_mc.tcl [-tclargs ...]
# scripts/signoff_nn24.tcl -- Phase 3, Step 6: timing-annotated (SDF) sign-off of the final design
#
# Runs after synth_nn24.tcl (both the normal and the "cnn" run). Uses the routed checkpoints in vivado_nn24/.
# Usage (project root):
#   vivado -mode batch -nojournal -log vivado_nn24/signoff.log -source scripts/signoff_nn24.tcl
#
# What it does
#  A. FUNCTION WITH REAL DELAYS: for fbase (unpruned dense, on impl_pbase) and s24base (final 2:4 design)
#     write the routed timing netlist + SDF, simulate the real MNIST FC layer (img0..img4) at the real
#     6.0 ns clock with every gate and wire delay, glitches kept (transport delays, no pulse filtering).
#     Pass = errs=0 for every image (results bit-exact with real timing).
#  B. MARGIN: s24base img0 also at 5.0 ns (200 MHz) -- STA says WNS 1.377 ns at 6 ns (Fmax ~216 MHz).
#  C. GLITCH-AWARE POWER: the SAIF of each 6.0 ns SDF run is time-compressed 10x (all T0/T1/TX/TZ/TB and
#     DURATION divided by 10, toggle counts kept) and analysed with a 0.6 ns clock, then x0.06 -> mW @ 100 MHz.
#     This keeps the 0.06 mW resolution of Step 2 while the activity now includes glitches.
#     Self-check of the compression: the same is done for a ZERO-DELAY 6.0 ns run of img0, which must
#     reproduce the zero-delay 0.6 ns result from synth_nn24.tcl -tclargs cnn within ~1 quantum.
# Output: vivado_nn24/signoff/  and a summary at the end of the log.
set part     xc7a35tcpg236-1
set out_dir  build/fc_mc
set len      400
set imgs     {0 1 2 3 4}
set ref_ns   10.0
set sim_ns   6.0                   ;# real clock for the timing simulations
set ana_ns   0.6                   ;# analysis clock after 10x time compression
set comp     10                    ;# time-compression factor = sim_ns / ana_ns
set scale    [expr {$ana_ns / $ref_ns}]
set rst_cyc  30                    ;# 30 x 6 ns = 180 ns > 100 ns GSR
set tj_c     40.0
#               name     impl     tb       mem files (src[:dst])
set designs {
    {fbase    pbase    tb_nn    {wfull.mem:w.mem dfull.mem:d.mem expfull.mem:exp.mem}}
    {s24base  s24base  tb_nn24  {w24.mem idx24.mem d.mem exp24.mem}}
}

set root [file normalize [pwd]]
for {set i 0} {$i < 5 && ![file exists $root/rtl_nn/accel24_top.v]} {incr i} { set root [file dirname $root] }
if {![file exists $root/rtl_nn/accel24_top.v]} { error "project root not found from [pwd]" }
cd $root
set is_win [expr {$::tcl_platform(platform) eq "windows"}]
set OUT [file normalize $root/$out_dir]
set SO  $OUT/signoff
file mkdir $SO

proc nat {p} { return [file nativename [file normalize $p]] }
proc read_file {p} { if {![file exists $p]} { return "" }; set fh [open $p r]; set t [read $fh]; close $fh; return $t }
proc tool_path {name} {
    global is_win
    set ext [expr {$is_win ? ".bat" : ""}]
    if {[info exists ::env(XILINX_VIVADO)]} {
        set p [file join $::env(XILINX_VIVADO) bin ${name}${ext}]
        if {[file exists $p]} { return [nat $p] }
    }
    return ${name}${ext}
}

# divide every SAIF time value (T0 T1 TX TZ TB DURATION) by f; toggle counts (TC, IG) unchanged
proc saif_div {s f} {
    set out ""; set pos 0
    while {[regexp -start $pos -indices {\((?:T0|T1|TX|TZ|TB|DURATION) +(\d+)\)} $s -> n]} {
        lassign $n a b
        append out [string range $s $pos [expr {$a - 1}]] [expr {[string range $s $a $b] / $f}]
        set pos [expr {$b + 1}]
    }
    append out [string range $s $pos end]
    return $out
}
# same escaped-name repair as synth_nn24.tcl / fix_saif.py
proc saif_fix {s} {
    regsub -all {(INSTANCE\s+[^\s\\]+)\\\([^)]*\)} $s {\1} s
    regsub -all {\(\\\\(\S+?)\\ (\\\[[0-9]+\\\])?(\s+\(T0 )} $s {(\1\2\3} s
    return $s
}

set RUNTPL {
puts "RUNTCL: start"
run @OPEN@ ns
set __all {}
foreach p {/* * /*/* */*} { if {![catch {get_scopes $p} s]} { foreach x $s { lappend __all $x } } }
catch {foreach x [get_scopes -r *] { lappend __all $x }}
set __all [lsort -unique $__all]
set __dut ""
foreach x $__all { if {[string match -nocase {*dut} $x]} { set __dut $x; break } }
if {$__dut eq ""} { puts "RUNTCL: ERROR no dut scope"; quit }
current_scope $__dut
set __objs {}
catch {set __objs [get_objects -r *]}
set __done_obj ""
foreach o $__objs { if {[string equal -nocase "$__dut/done" $o]} { set __done_obj $o; break } }
if {$__done_obj eq ""} { foreach o $__objs { if {[string match -nocase {*/done} $o]} { set __done_obj $o; break } } }
if {$__done_obj eq ""} { puts "RUNTCL: ERROR no done object"; quit }
open_saif "@SAIF@"
log_saif $__objs
set __n 0
while {$__n < @MAXN@} {
    run @STEP@ ns
    incr __n
    if {[string trim [get_value $__done_obj]] eq "1"} break
}
puts "RUNTCL: window_cycles=$__n"
close_saif
run 300 ns
puts "RUNTCL: done"
quit
}

# one simulation. kind = timesim (SDF) | funcsim (zero delay). Returns {ok msg window_cycles saif}
proc run_sim {tag kind net sdf tbmod mems img period_ns} {
    global is_win OUT SO root len rst_cyc RUNTPL
    set sdir [file normalize $SO/sim_$tag]
    file delete -force $sdir
    file mkdir $sdir
    set src [file normalize $root/vivado_nn24]/cnn/img$img
    foreach f $mems {
        lassign [split $f :] fs fd
        if {$fd eq ""} { set fd $fs }
        if {![file exists $src/$fs]} { return [list 0 "missing $src/$fs (run python/cnn_24.py)" 0 ""] }
        file copy -force $src/$fs $sdir/$fd
    }
    set tb   [file normalize $root/tb/${tbmod}.v]
    set glbl [file normalize [file join $::env(XILINX_VIVADO) data verilog src glbl.v]]
    set saif [file normalize $sdir/raw.saif]
    set pps  [expr {int(round($period_ns * 1000))}]
    set fh [open $sdir/run.tcl w]
    puts $fh [string map [list @OPEN@ [format %.3f [expr {($rst_cyc + $len + 2) * $period_ns}]] \
                               @STEP@ [format %.3f $period_ns] @SAIF@ $saif @MAXN@ [expr {$len + 400}]] $RUNTPL]
    close $fh
    set gens "-generic_top \"PERIOD_PS=$pps\" -generic_top \"LEN=$len\" -generic_top \"RST_CYC=$rst_cyc\""
    if {$kind eq "timesim"} {
        # every delay from the SDF; transport delays and no pulse rejection keep glitches visible
        set elab "\"[tool_path xelab]\" -debug typical -L simprims_ver -L secureip -transport_int_delays -pulse_r 0 -pulse_int_r 0 -sdfmax \"/$tbmod/dut=[nat $sdf]\" $gens $tbmod glbl -s snap"
    } else {
        set elab "\"[tool_path xelab]\" -debug typical -L unisims_ver -L secureip $gens $tbmod glbl -s snap"
    }
    set nullin [expr {$is_win ? "nul" : "/dev/null"}]
    set steps [list \
        [list 11 "\"[tool_path xvlog]\" \"[nat $net]\" \"[nat $tb]\" \"[nat $glbl]\" < $nullin"] \
        [list 12 "$elab < $nullin"] \
        [list 13 "\"[tool_path xsim]\" snap -tclbatch run.tcl -onerror quit -onfinish quit -log xsim_run.log < $nullin"]]
    set log [file join $sdir flow.log]
    if {$is_win} {
        set wrap [file join $sdir run.bat]
        set fh [open $wrap w]; fconfigure $fh -translation crlf
        puts $fh "@echo off"
        puts $fh "cd /d \"[nat $sdir]\""
        foreach s $steps { lassign $s c cmd; puts $fh "call $cmd >> \"[nat $log]\" 2>&1"; puts $fh "if errorlevel 1 exit /b $c" }
        puts $fh "exit /b 0"
        close $fh
        set cmd [list cmd /c [nat $wrap]]
    } else {
        set wrap [file join $sdir run.sh]
        set fh [open $wrap w]
        puts $fh "#!/bin/bash"
        puts $fh "cd \"$sdir\" || exit 10"
        foreach s $steps { lassign $s c cmd; puts $fh "$cmd >> \"$log\" 2>&1 || exit $c" }
        puts $fh "exit 0"
        close $fh
        file attributes $wrap -permissions 0755
        set cmd [list bash $wrap]
    }
    if {[catch {exec {*}$cmd} out]} {
        puts "---- $tag FAILED; log tail ----"
        puts [join [lrange [split [read_file $log] "\n"] end-30 end] "\n"]
        return [list 0 "sim failed (see $log)" 0 ""]
    }
    set t [read_file $sdir/xsim_run.log]
    if {![regexp {NN_RESULT: len=(\d+) errs=(\d+) skip_total=(\d+) run_cycles=(\d+) period_ps=(\d+) done=(\d)} $t -> l e st rc pp dn]} {
        puts [join [lrange [split $t "\n"] end-25 end] "\n"]
        return [list 0 "no NN_RESULT in $sdir/xsim_run.log" 0 ""]
    }
    set wc 0; regexp {window_cycles=(\d+)} $t -> wc
    set msg "errs=$e run_cycles=$rc window=$wc done=$dn"
    if {$e != 0 || $dn != 1} { return [list 0 "MISMATCH with real delays: $msg" $wc ""] }
    if {![file exists $saif]} { return [list 1 "$msg (no SAIF)" $wc ""] }
    # repair names, compress time 10x for the 0.6 ns analysis
    set fh [open $saif r]; fconfigure $fh -translation binary; set s [read $fh]; close $fh
    set s [saif_div [saif_fix $s] [expr {int(round($period_ns / 0.6))}]]
    set ps [file normalize $SO/${tag}.saif]
    set fh [open $ps w]; fconfigure $fh -translation binary; puts -nonewline $fh $s; close $fh
    return [list 1 $msg $wc $ps]
}

# --------------------------------------------------------------------------- A/B: simulations
set fails {}
array set SAIF {}; array set WC {}
foreach d $designs {
    lassign $d name impl tbmod mems
    set dcp $OUT/impl_${impl}.dcp
    if {![file exists $dcp]} { error "missing $dcp (run scripts/synth_nn24.tcl first)" }
    puts "== \[$name\] timing netlist + SDF from impl_${impl}.dcp"
    open_checkpoint $dcp
    set tnet $SO/${name}_timesim.v
    set sdf  $SO/${name}_timesim.sdf
    set fnet $SO/${name}_funcsim.v
    set rt [expr {$tbmod eq "tb_nn" ? "accel_top" : "accel24_top"}]
    write_verilog -mode timesim -sdf_anno false -rename_top $rt -force $tnet
    write_sdf -mode timesim -rename_top $rt -force $sdf
    write_verilog -mode funcsim -rename_top $rt -force $fnet
    close_design

    foreach img $imgs {
        set tag ${name}_sdf_6ns_img$img
        lassign [run_sim $tag timesim $tnet $sdf $tbmod $mems $img 6.0] ok msg wc ps
        puts "   SDF  6.0 ns img$img  [expr {$ok ? {PASS} : {FAIL}}]  $msg"
        if {!$ok} { lappend fails "$tag: $msg" } else { set SAIF($name,sdf,$img) $ps; set WC($name,$img) $wc }
    }
    # zero-delay at 6 ns: validates the 10x time compression against synth_nn24's 0.6 ns run
    set tag ${name}_zd_6ns_img0
    lassign [run_sim $tag funcsim $fnet "" $tbmod $mems 0 6.0] ok msg wc ps
    puts "   ZERO 6.0 ns img0  [expr {$ok ? {PASS} : {FAIL}}]  $msg"
    if {!$ok} { lappend fails "$tag: $msg" } else { set SAIF($name,zd6,0) $ps }
    if {$name eq "s24base"} {
        set tag ${name}_sdf_5ns_img0
        lassign [run_sim $tag timesim $tnet $sdf $tbmod $mems 0 5.0] ok msg wc ps
        puts "   SDF  5.0 ns img0  [expr {$ok ? {PASS} : {FAIL}}]  $msg   (200 MHz margin check)"
        if {!$ok} { lappend fails "$tag: $msg" }
    }
}

# --------------------------------------------------------------------------- C: power
proc dyn_of {txt} {
    array set r {}
    foreach {k row} {Dyn {Dynamic \(W\)} Clocks Clocks Logic {Slice Logic} Signals Signals BRAM {Block RAM} DSP DSPs} {
        set r($k) 0.0
        if {[regexp "\\|\\s*$row\\s*\\|\\s*(<?)\\s*(\[0-9.\]+)" $txt -> lt v]} { set r($k) [expr {$lt eq "<" ? 0.0005 : $v}] }
    }
    return [array get r]
}
proc power_of {dcp saif strip} {
    global ana_ns tj_c scale
    open_checkpoint $dcp
    create_clock -period $ana_ns -name clk [get_ports clk]
    catch {set_operating_conditions -junction_temp $tj_c}
    reset_switching_activity -all
    read_saif -strip_path $strip $saif
    set txt [report_power -return_string]
    close_design
    set m "?"; regexp {Design Nets Matched\s*\|\s*([0-9.]+%)} $txt -> m
    set r {}
    foreach {k v} [dyn_of $txt] { lappend r $k [expr {$v * 1000.0 * $scale}] }
    return [list $m $r $txt]
}

array set P {}
foreach d $designs {
    lassign $d name impl tbmod mems
    set dcp $OUT/impl_${impl}.dcp
    foreach key [lsort [array names SAIF $name,*]] {
        lassign [split $key ,] -> kind img
        lassign [power_of $dcp $SAIF($key) $tbmod/dut] m r txt
        set fh [open $SO/${name}_${kind}_img${img}_power.rpt w]; puts $fh $txt; close $fh
        set P($name,$kind,$img) $r
        set P($name,$kind,$img,m) $m
        puts "== power $name $kind img$img: matched $m  dyn [format %.2f [dict get $r Dyn]] mW"
    }
    # zero-delay 0.6 ns result from synth_nn24.tcl -tclargs cnn (reference for the compression check)
    set z $OUT/${name}_sc0.saif
    if {[file exists $z]} {
        lassign [power_of $dcp $z $tbmod/dut] m r txt
        set P($name,zd06,0) $r
        set P($name,zd06,0,m) $m
    }
}

# --------------------------------------------------------------------------- summary
proc g {name kind img k} { global P; if {![info exists P($name,$kind,$img)]} { return "" }; return [dict get $P($name,$kind,$img) $k] }
proc g_m {name} { global P; if {[info exists P($name,sdf,0,m)]} { return $P($name,sdf,0,m) }; return "?" }
proc f2 {x} { if {$x eq ""} { return "   -" }; return [format %.2f $x] }
puts ""
puts "================ Step 6 sign-off (routed netlist, SDF delays) ================"
puts "A/B. Function with real delays:"
if {[llength $fails]} { foreach f $fails { puts "   FAIL $f" } } else { puts "   all timing simulations PASS (bit-exact at 6.0 ns; s24base also at 5.0 ns)" }
puts ""
puts "C1. Compression self-check, img0 dynamic power (mW @ 100 MHz):"
puts [format "   %-8s  %12s  %14s  %8s" design "0.6ns sim" "6ns sim /10" diff]
foreach d $designs {
    set name [lindex $d 0]
    set a [g $name zd06 0 Dyn]; set b [g $name zd6 0 Dyn]
    set df [expr {$a ne "" && $b ne "" ? [format %+.2f [expr {$b - $a}]] : "-"}]
    puts [format "   %-8s  %12s  %14s  %8s" $name [f2 $a] [f2 $b] $df]
}
puts "   (agreement within ~0.1 mW means the 10x compression is valid)"
puts ""
puts "C2. Glitch-aware dynamic power and energy per inference, SDF @ 6 ns (mW, nJ @ 100 MHz):"
puts [format "   %-5s | %8s %8s %8s | %8s %8s %8s | %8s" img fbase_P s24_P dP fbase_E s24_E dE "s24 glitch"]
set sumf 0.0; set sums 0.0; set n 0
foreach img $imgs {
    set pf [g fbase sdf $img Dyn]; set ps [g s24base sdf $img Dyn]
    if {$pf eq "" || $ps eq ""} { continue }
    set ef [expr {$pf * $WC(fbase,$img) * $ref_ns / 1000.0}]
    set es [expr {$ps * $WC(s24base,$img) * $ref_ns / 1000.0}]
    set gl ""
    if {$img == 0 && [g s24base zd6 0 Dyn] ne ""} { set gl [format "%+.2f mW" [expr {$ps - [g s24base zd6 0 Dyn]}]] }
    puts [format "   img%-2s | %8.2f %8.2f %+7.1f%% | %8.2f %8.2f %+7.1f%% | %8s" $img $pf $ps [expr {100.0*($ps-$pf)/$pf}] \
        $ef $es [expr {100.0*($es-$ef)/$ef}] $gl]
    set sumf [expr {$sumf + $ef}]; set sums [expr {$sums + $es}]; incr n
}
if {$n} { puts [format "   mean energy saving s24base vs fbase (with glitches): %+.1f%%" [expr {100.0*($sums-$sumf)/$sumf}]] }
puts ""
puts "C3. img0 breakdown with glitches (mW): component  fbase  s24base"
foreach k {Dyn DSP BRAM Logic Signals Clocks} {
    puts [format "   %-8s %8s %8s" $k [f2 [g fbase sdf 0 $k]] [f2 [g s24base sdf 0 $k]]]
}
puts "Annotation (SDF runs): fbase [g_m fbase] / s24base [g_m s24base]"
puts "Reports: $SO/*_power.rpt"
if {[llength $fails]} { error "[llength $fails] sign-off simulation(s) failed" }
