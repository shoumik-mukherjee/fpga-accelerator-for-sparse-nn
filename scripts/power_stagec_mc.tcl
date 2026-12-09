# scripts/power_stagec_mc.tcl -- step 6p again with MATCHED CLOCK MODELLING (copy of scripts/power_stagec.tcl; that
# script and its results in build/power_stagec/ are not touched). Only differences:
#   * stagec_top is built inside scripts/stagec_bufg_wrap.v: one BUFG on clk inside the out-of-context design, for both
#     MODE=1 and MODE=2, same constraints / strategy / 10 ns clock. No HD.CLK_SRC (the step-6p builds had no clock
#     buffer at all: clk was a LOCAL_CLOCK routed from the port, see results/evidence/clock_power_investigation.md).
#   * netlists / SDF written with -rename_top stagec_top, so the unchanged tb/tb_stagec_power.v simulates them.
#   * output in build/power_stagec_mc/; summary adds C5 (mean Clocks row per layer) and the clock structure per build.
# Usage (project root), one Vivado at a time:
#   vivado -mode batch -nojournal -log build/power_stagec_mc/flow_m1.log -source scripts/power_stagec_mc.tcl -tclargs reuse mode 1
#   vivado -mode batch -nojournal -log build/power_stagec_mc/flow_m2.log -source scripts/power_stagec_mc.tcl -tclargs reuse mode 2
#   vivado -mode batch -nojournal -log build/power_stagec_mc/summary.log -source scripts/power_stagec_mc.tcl -tclargs summary
# Original header follows.
# Usage (project root):
#   vivado -mode batch -nojournal -log build/power_stagec/flow_m1.log -source scripts/power_stagec.tcl -tclargs reuse mode 1
#   vivado -mode batch -nojournal -log build/power_stagec/flow_m2.log -source scripts/power_stagec.tcl -tclargs reuse mode 2
#   (mode N: run only that model, all the way to report_power, results kept in build/power_stagec/energy_mN.tcl;
#    the end-to-end comparison C3 is printed once both energy files exist. No mode = both, one after the other.
#    summary: no implementation / simulation / power, only the summary from the saved energy_m*.tcl files.
#    reuse: keep the routed checkpoints / netlists of an earlier run. slot N: override the image slot length.)
#   vivado -mode batch -nojournal -log build/power_stagec/power_m2.log -source scripts/power_stagec.tcl -tclargs power mode 2
#   (power: report_power only on the finished simulations, see "power" below; add "limit N" for a short probe.)
# Same method as the Step-6 sign-off (scripts/signoff_nn24.tcl), applied to the whole CNN:
#   1. stagec_top with MODE=1 (dense model only) and MODE=2 (2:4 model only), each synthesized + placed + routed
#      out of context (flatten_hierarchy full, as synth_nn24.tcl), timing netlist + SDF written.
#      Clock 10 ns: the whole-CNN top meets 100 MHz, not the 6 ns of the FC-only sign-off.
#   2. RTL simulation of each MODE on the 20 board images: layer boundaries (conv1 / conv2 / FC end, cycles from run).
#   3. Timing simulation (SDF, transport delays, no pulse rejection = glitches kept) of the routed netlist at 10 ns on
#      the same 20 images, bit-exact check of scores + prediction, one SAIF per image and layer window.
#   4. SAIF time-compressed 20x (all T*/DURATION divided, toggle counts kept), analysed with a 0.5 ns clock, then x0.05
#      -> mW at 100 MHz (0.05 mW resolution, the sign-off used 0.06 mW). Self-check of the compression on img0: a
#      ZERO-DELAY run at 10 ns compressed 20x must reproduce a zero-delay run simulated directly at 0.5 ns.
#   5. Energy per layer = dynamic power x window time; per inference = sum of the 3 layers; mean over 20 images.
#      Static power is excluded (as in the sign-off: dynamic energy only).
# Output: build/power_stagec/ (reports, SAIFs, sims) and a summary at the end of the log.
set part     xc7a35tcpg236-1
set ref_ns   10.0
set comp     20
set ana_ns   [expr {$ref_ns / $comp}]
set scale    [expr {$ana_ns / $ref_ns}]
set T0       3000                 ;# first run edge (cycles): after the ~1385-cycle weight init
array set SLOTS {1 50000 2 42000}  ;# image slot (cycles) per mode: > done (47325 / 39728) + readout + 800-cycle load
set SLOT     0
set NIMG     20
set tj_c     40.0
set reuse    [expr {[info exists argv] && [lsearch $argv reuse] >= 0}]
set MODES    {1 2}
if {[info exists argv] && [set i [lsearch $argv mode]] >= 0} { set MODES [list [lindex $argv [expr {$i + 1}]]] }
if {[info exists argv] && [lsearch $argv summary] >= 0} { set MODES {} }   ;# only print the summary from energy_m*.tcl
if {[info exists argv] && [set i [lsearch $argv slot]] >= 0} { foreach m {1 2} { set SLOTS($m) [lindex $argv [expr {$i + 1}]] } }
# power: report_power only. No implementation, no simulation: the finished RTL/SDF/zero-delay runs of that mode are
#   re-checked from their logs (bit-exact, done cycle == RTL, same SAIF windows), then all 66 windows are analysed.
# limit N: analyse only the first N windows (sdf img0 conv1, conv2, fc, ...) into build/power_stagec/power_probe/,
#   for checks; nothing is saved to energy_m*.tcl. oldprep: use the old Tcl saif_fix/saif_div instead of saif_prep.py.
set power_only [expr {[info exists argv] && [lsearch $argv power] >= 0}]
set limit      0
if {[info exists argv] && [set i [lsearch $argv limit]] >= 0} { set limit [lindex $argv [expr {$i + 1}]] }
set oldprep    [expr {[info exists argv] && [lsearch $argv oldprep] >= 0}]
if {$power_only} { set reuse 1 }

set root [file normalize [pwd]]
for {set i 0} {$i < 5 && ![file exists $root/rtl_nn/stagec_top.v]} {incr i} { set root [file dirname $root] }
if {![file exists $root/rtl_nn/stagec_top.v]} { error "project root not found from [pwd]" }
cd $root
set is_win [expr {$::tcl_platform(platform) eq "windows"}]
set OUT [file normalize $root/build/power_stagec_mc]
file mkdir $OUT
proc nat {p} { return [file nativename [file normalize $p]] }
proc read_file {p} { if {![file exists $p]} { return "" }; set fh [open $p r]; set t [read $fh]; close $fh; return $t }
proc tool_path {name} {
    global is_win
    set ext [expr {$is_win ? ".bat" : ""}]
    if {[info exists ::env(XILINX_VIVADO)]} { set p [file join $::env(XILINX_VIVADO) bin ${name}${ext}]; if {[file exists $p]} { return [nat $p] } }
    return ${name}${ext}
}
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
proc saif_fix {s} {
    regsub -all {(INSTANCE\s+[^\s\\]+)\\\([^)]*\)} $s {\1} s
    regsub -all {\(\\\\(\S+?)\\ (\\\[[0-9]+\\\])?(\s+\(T0 )} $s {(\1\2\3} s
    return $s
}
# saif_fix + saif_div are kept unchanged as the reference (scripts/check_saif_prep.tcl reads them from here).
# The flow uses scripts/saif_prep.py instead: byte-identical output (proved on all 66 MODE=1 SAIFs), but the Tcl
# path took ~41 min on one 1.06 MB MODE=2 SAIF inside Vivado (standalone tclsh 8.6.18: ~6 s).
proc py_path {} {
    if {[info exists ::env(XILINX_VIVADO)]} {
        set p [file join $::env(XILINX_VIVADO) tps win64 python-3.13.0 python.exe]
        if {[file exists $p]} { return $p }
    }
    return python
}
proc saif_prep {raw ps f} {
    global root oldprep
    if {$oldprep} {
        set fh [open $raw r]; fconfigure $fh -translation binary; set s [read $fh]; close $fh
        set s [saif_fix $s]
        if {$f != 1} { set s [saif_div $s $f] }
        set fh [open $ps w]; fconfigure $fh -translation binary; puts -nonewline $fh $s; close $fh
    } else {
        exec [py_path] -I [file join $root scripts saif_prep.py] $raw $ps $f
    }
}

# ------------------------------------------------------------------------------------------- 1. implementation
foreach f [glob rtl_nn/*.v] { read_verilog $f }
read_verilog scripts/stagec_bufg_wrap.v
read_mem [glob board/mem/*.mem]
foreach m $MODES {
    set dcp $OUT/impl_m$m.dcp
    if {$reuse && [file exists $dcp] && [file exists $OUT/m${m}_timesim.v]} { puts "== MODE=$m: reusing $dcp"; continue }
    puts "== MODE=$m: synth / place / route (OOC, 10 ns, BUFG wrapper)"
    synth_design -top stagec_bufg_wrap -part $part -mode out_of_context -flatten_hierarchy full -generic MODE=$m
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
    close_design
}

# ------------------------------------------------------------------------------------------- simulations
# windows: list of {name start_ns length_ns}; one SAIF per window (names repaired; compressed unless comp_f == 1)
set RUNTPL {
puts "RUNTCL: start"
set __dut ""
foreach x [get_scopes -r *] { if {[string match -nocase {*/dut} $x]} { set __dut $x; break } }
if {$__dut eq ""} { puts "RUNTCL: ERROR no dut scope"; quit }
current_scope $__dut
set __objs [get_objects -r *]
current_scope /
set __t 0.0
foreach w {@WINDOWS@} {
    lassign $w __name __start __len
    set __gap [expr {$__start - $__t}]
    if {$__gap > 0} { run $__gap ns }
    open_saif "@DIR@/$__name.saif"
    log_saif $__objs
    run $__len ns
    close_saif
    set __t [expr {$__start + $__len}]
}
run all
puts "RUNTCL: done"
quit
}
proc run_sim {tag kind srcs sdf mode nimg period_ns exp_done windows {keep 0}} {
    global is_win OUT root RUNTPL T0 SLOT
    set sdir [file normalize $OUT/sim_$tag]
    set t0 [clock seconds]
    if {$keep} { puts "   $tag: reusing the finished simulation in $sdir (log re-checked below)"; return [parse_result $tag $sdir $t0] }
    file delete -force $sdir
    file mkdir $sdir
    foreach f [glob $root/board/mem/*.mem] { file copy -force $f $sdir/ }
    set fh [open $sdir/run.tcl w]
    puts $fh [string map [list @WINDOWS@ $windows @DIR@ [string map {\\ /} $sdir]] $RUNTPL]
    close $fh
    set tb   [file normalize $root/tb/tb_stagec_power.v]
    set glbl [file normalize [file join $::env(XILINX_VIVADO) data verilog src glbl.v]]
    set pps  [expr {int(round($period_ns * 1000))}]
    set gens "-generic_top \"MODE=$mode\" -generic_top \"NIMG=$nimg\" -generic_top \"PERIOD_PS=$pps\" -generic_top \"T0=$T0\" -generic_top \"SLOT=$SLOT\" -generic_top \"EXP_DONE=$exp_done\""
    set vl "\"[tool_path xvlog]\""
    if {$kind eq "rtl"} {
        set comp "$vl -d RTL [join [lmap s $srcs {format \"%s\" [nat $s]}] { }] \"[nat $tb]\""
        set elab "\"[tool_path xelab]\" -debug typical $gens tb_stagec_power -s snap"
    } else {
        set comp "$vl \"[nat [lindex $srcs 0]]\" \"[nat $tb]\" \"[nat $glbl]\""
        if {$kind eq "timesim"} {
            set elab "\"[tool_path xelab]\" -debug typical -L simprims_ver -L secureip -transport_int_delays -pulse_r 0 -pulse_int_r 0 -sdfmax \"/tb_stagec_power/dut=[nat $sdf]\" $gens tb_stagec_power glbl -s snap"
        } else {
            set elab "\"[tool_path xelab]\" -debug typical -L unisims_ver -L secureip $gens tb_stagec_power glbl -s snap"
        }
    }
    set nullin [expr {$is_win ? "nul" : "/dev/null"}]
    set steps [list [list 11 "$comp < $nullin"] [list 12 "$elab < $nullin"] \
                    [list 13 "\"[tool_path xsim]\" snap -tclbatch run.tcl -onerror quit -onfinish quit -log xsim_run.log < $nullin"]]
    set log [file join $sdir flow.log]
    set wrap [file join $sdir run.bat]
    set fh [open $wrap w]; fconfigure $fh -translation crlf
    puts $fh "@echo off"; puts $fh "cd /d \"[nat $sdir]\""
    foreach s $steps { lassign $s c cmd; puts $fh "call $cmd >> \"[nat $log]\" 2>&1"; puts $fh "if errorlevel 1 exit /b $c" }
    puts $fh "exit /b 0"
    close $fh
    if {[catch {exec cmd /c [nat $wrap]} out]} {
        puts "---- $tag FAILED; log tail ----"
        puts [join [lrange [split [read_file $log] "\n"] end-30 end] "\n"]
        return [list 0 "sim failed" ""]
    }
    return [parse_result $tag $sdir $t0]
}
proc parse_result {tag sdir t0} {
    set t [read_file $sdir/xsim_run.log]
    if {![regexp {PWR_RESULT: mode=(\d+) images=(\d+) errs=(\d+) done_cycle=(\d+) (PASS|FAIL)} $t -> md ni e dc ok]} {
        puts [join [lrange [split $t "\n"] end-25 end] "\n"]
        return [list 0 "no PWR_RESULT" ""]
    }
    if {[regexp {PRED MISMATCH|SLOT ERROR|SCORE MISMATCH} $t]} { set ok FAIL }
    set b ""; regexp {STAGEC_BOUND: mode=\d+ c1=(\d+) c2=(\d+) fc=(\d+) done=(\d+)} $t -> c1 c2 fc dn
    if {[info exists c1]} { set b [list $c1 $c2 $fc $dn] }
    puts "   $tag: [lindex [regexp -inline {PWR_RESULT: .*} $t] 0] ([expr {[clock seconds] - $t0}] s)"
    return [list [expr {$ok eq "PASS" && $e == 0}] "errs=$e done_cycle=$dc" $b $dc]
}
proc windows_for {nimg period_ns bnd} {
    global T0 SLOT
    lassign $bnd c1 c2 fc dn
    set w {}
    for {set k 0} {$k < $nimg} {incr k} {
        set e [expr {$T0 + $k * $SLOT}]                     ;# run is sampled at rising edge e = time (e - 0.5) * P
        set s [expr {($e - 0.5) * $period_ns}]
        lappend w [list img${k}_conv1 [format %.3f $s] [format %.3f [expr {$c1 * $period_ns}]]]
        lappend w [list img${k}_conv2 [format %.3f [expr {$s + $c1 * $period_ns}]] [format %.3f [expr {($c2 - $c1) * $period_ns}]]]
        lappend w [list img${k}_fc    [format %.3f [expr {$s + $c2 * $period_ns}]] [format %.3f [expr {($dn - $c2) * $period_ns}]]]
    }
    return $w
}

proc dyn_of {txt} {
    array set r {}
    foreach {k row} {Dyn {Dynamic \(W\)} Clocks Clocks Logic {Slice Logic} Signals Signals BRAM {Block RAM} DSP DSPs} {
        set r($k) 0.0
        if {[regexp "\\|\\s*$row\\s*\\|\\s*(<?)\\s*(\[0-9.\]+)" $txt -> lt v]} { set r($k) [expr {$lt eq "<" ? 0.0005 : $v}] }
    }
    return [array get r]
}
proc check_or_stop {tag ok msg dc exp} {
    if {!$ok || ($exp ne "" && $dc != $exp)} {
        puts "PWRC_STOP: $tag not bit-exact / not cycle-equal to RTL ($msg, done $dc vs RTL $exp): report_power NOT run"
        error "$tag failed the done-check"
    }
    puts "PWRC_CHECK: $tag PASS ($msg, done $dc == RTL $exp)"
}
file mkdir $OUT/power
foreach m $MODES {
    set SLOT $SLOTS($m)
    if {$power_only} {
        # no simulation: re-check the finished runs from their logs and take the boundaries from the RTL log
        puts "== MODE=$m: power only -- re-checking the finished simulations from their logs (nothing is re-simulated)"
        if {![file exists $OUT/impl_m$m.dcp]} { error "power: $OUT/impl_m$m.dcp missing" }
        lassign [parse_result m${m}_rtl $OUT/sim_m${m}_rtl [clock seconds]] ok msg b
        if {!$ok || $b eq ""} { error "power: MODE=$m RTL log not PASS or has no STAGEC_BOUND ($msg)" }
        set B($m) $b
        set dn [lindex $b 3]
        puts "PWRC_BOUND: mode=$m c1=[lindex $b 0] c2=[lindex $b 1] fc=[lindex $b 2] done=$dn"
        set W [windows_for $NIMG $ref_ns $b]
        set wtxt "# MODE=$m SAIF windows (ns, 10 ns clock): name start length; start = run edge T0+k*SLOT (T0=$T0 SLOT=$SLOT), lengths from RTL c1/c2/done
[join $W
]
"
        if {[read_file $OUT/m${m}_saif_windows.txt] ne $wtxt} { error "power: m${m}_saif_windows.txt does not match the RTL boundaries / SLOT=$SLOT" }
        foreach {run n} [list sdf $NIMG zd10 1 zd05 1] {
            set nf [llength [lsearch -all -inline -not [lmap f [glob -nocomplain $OUT/sim_m${m}_$run/*.saif] {file size $f}] 0]]
            if {$nf != 3 * $n} { error "power: sim_m${m}_$run has $nf non-empty SAIFs, expected [expr {3 * $n}]" }
            lassign [parse_result m${m}_$run $OUT/sim_m${m}_$run [clock seconds]] ok msg bb dc
            check_or_stop "MODE=$m [string toupper $run]" $ok $msg $dc $dn
        }
    } else {
    puts "== MODE=$m: RTL simulation (layer boundaries), SLOT=$SLOT"
    lassign [run_sim m${m}_rtl rtl [glob $root/rtl_nn/*.v] "" $m $NIMG $ref_ns 0 {}] ok msg b
    if {!$ok || $b eq ""} { error "MODE=$m RTL run failed: $msg" }
    set B($m) $b
    set dn [lindex $b 3]
    puts "PWRC_BOUND: mode=$m c1=[lindex $b 0] c2=[lindex $b 1] fc=[lindex $b 2] done=$dn"
    set W [windows_for $NIMG $ref_ns $b]
    set wtxt "# MODE=$m SAIF windows (ns, 10 ns clock): name start length; start = run edge T0+k*SLOT (T0=$T0 SLOT=$SLOT), lengths from RTL c1/c2/done
[join $W 
]
"
    # reuse a finished SDF run only if it was made with exactly these windows and has all its SAIFs (its log is re-checked)
    set keep [expr {$reuse && [read_file $OUT/m${m}_saif_windows.txt] eq $wtxt && [file exists $OUT/sim_m${m}_sdf/xsim_run.log]
                    && [llength [glob -nocomplain $OUT/sim_m${m}_sdf/*.saif]] == 3 * $NIMG}]
    set fh [open $OUT/m${m}_saif_windows.txt w]; puts -nonewline $fh $wtxt; close $fh
    puts "== MODE=$m: timing simulation (SDF) @ 10 ns, $NIMG images"
    lassign [run_sim m${m}_sdf timesim [list $OUT/m${m}_timesim.v] $OUT/m${m}_timesim.sdf $m $NIMG $ref_ns $dn $W $keep] ok msg bsdf dc
    check_or_stop "MODE=$m SDF" $ok $msg $dc $dn
    puts "== MODE=$m: zero-delay @ 10 ns and @ $ana_ns ns, img0 (compression check)"
    lassign [run_sim m${m}_zd10 funcsim [list $OUT/m${m}_funcsim.v] "" $m 1 $ref_ns $dn [windows_for 1 $ref_ns $b]] ok msg b2 dc
    check_or_stop "MODE=$m ZD10" $ok $msg $dc $dn
    lassign [run_sim m${m}_zd05 funcsim [list $OUT/m${m}_funcsim.v] "" $m 1 $ana_ns $dn [windows_for 1 $ana_ns $b]] ok msg b2 dc
    check_or_stop "MODE=$m ZD05" $ok $msg $dc $dn
    set fh [open $OUT/m${m}_saif_list.txt w]
    foreach run {sdf zd10 zd05} { foreach f [lsort -dictionary [glob $OUT/sim_m${m}_$run/*.saif]] { puts $fh "[file size $f] sim_m${m}_$run/[file tail $f]" } }
    close $fh
    }

    set PD [expr {$limit > 0 ? "$OUT/power_probe" : "$OUT/power"}]
    file mkdir $PD
    puts "== MODE=$m: report_power ([expr {$limit > 0 ? "first $limit windows only, into $PD" : "66 windows"}]; pre-pass: [expr {$oldprep ? "old Tcl saif_fix/saif_div" : "saif_prep.py ([py_path])"}])"
    array unset PW
    open_checkpoint $OUT/impl_m$m.dcp
    create_clock -period $ana_ns -name clk [get_ports clk]
    catch {set_operating_conditions -junction_temp $tj_c}
    set nwin 0
    foreach {run f nimg} [list sdf $comp $NIMG zd10 $comp 1 zd05 1 1] {
        for {set k 0} {$k < $nimg} {incr k} {
            foreach L {conv1 conv2 fc} {
                if {$limit > 0 && $nwin >= $limit} { continue }
                incr nwin
                set raw $OUT/sim_m${m}_$run/img${k}_$L.saif
                if {![file exists $raw]} { error "missing $raw" }
                set ps $PD/m${m}_${run}_img${k}_$L.saif
                set t1 [clock milliseconds]
                saif_prep $raw $ps $f
                set t2 [clock milliseconds]
                reset_switching_activity -all
                read_saif -strip_path tb_stagec_power/dut $ps
                set txt [report_power -return_string]
                set t3 [clock milliseconds]
                set mt "?"; regexp {Design Nets Matched\s*\|\s*([0-9.]+)%} $txt -> mt
                set fh [open $PD/m${m}_${run}_img${k}_${L}_power.rpt w]; puts $fh $txt; close $fh
                set rr {}
                foreach {kk v} [dyn_of $txt] { lappend rr $kk [expr {$v * 1000.0 * $scale}] }
                set PW($m,$run,$k,$L) $rr
                set PW($m,$run,$k,$L,match) $mt
                puts [format "PWRC_WIN: %2d m%d %-4s img%-2d %-5s Dyn %8.3f mW  matched %s%%  prep %.1f s  power %.1f s" $nwin $m $run $k $L \
                    [dict get $rr Dyn] $mt [expr {($t2 - $t1) / 1000.0}] [expr {($t3 - $t2) / 1000.0}]]
                file delete $ps
            }
        }
    }
    close_design
    if {$limit > 0} { puts "PWRC_PROBE: MODE=$m, $nwin windows analysed into $PD; energy_m$m.tcl NOT written"; continue }
    set fh [open $OUT/energy_m$m.tcl w]
    puts $fh [list array set B [list $m $B($m)]]
    puts $fh [list array set PW [array get PW]]
    puts $fh [list set SLOT_USED($m) $SLOT]
    close $fh
    puts "PWRC_SAVED: $OUT/energy_m$m.tcl"
}

# ------------------------------------------------------------------------------------------- summary
proc g {m run k L key} { global PW; return [dict get $PW($m,$run,$k,$L) $key] }
proc len_of {m L} {
    global B
    lassign $B($m) c1 c2 fc dn
    return [expr {$L eq "conv1" ? $c1 : $L eq "conv2" ? $c2 - $c1 : $dn - $c2}]
}
array unset PW; array unset B
set have {}
foreach m {1 2} { if {[file exists $OUT/energy_m$m.tcl]} { source $OUT/energy_m$m.tcl; lappend have $m } }
set minmatch 100.0
foreach key [array names PW *,match] { if {$PW($key) ne "?" && $PW($key) < $minmatch} { set minmatch $PW($key) } }
puts ""
puts "================ Step 6p: whole-CNN energy (routed OOC stagec_top, SDF @ 10 ns, SAIF /$comp, mW @ 100 MHz) ================"
set wl {}; foreach m $have { lappend wl "MODE=$m: $B($m)" }
puts "Modes with results: $have; layer windows (cycles, c1 c2 fc done): [join $wl { | }]"
puts "SAIF annotation: lowest Design Nets Matched over all windows = $minmatch %"
puts ""
puts "C1. Compression self-check, img0, zero delay: dynamic power (mW) simulated @0.5 ns vs @10 ns compressed /$comp"
foreach m $have { foreach L {conv1 conv2 fc} {
    set a [g $m zd05 0 $L Dyn]; set b [g $m zd10 0 $L Dyn]
    puts [format "   MODE=%d %-5s  %8.3f  %8.3f  diff %+.3f" $m $L $a $b [expr {$b - $a}]]
} }
puts ""
puts "C2. Glitch-aware dynamic power per layer (mW, SDF), mean over $NIMG images, and window length (cycles)"
array set E {}
foreach m $have {
    set E($m) 0.0
    foreach L {conv1 conv2 fc} {
        set sp 0.0; set se 0.0
        for {set k 0} {$k < $NIMG} {incr k} {
            set p [g $m sdf $k $L Dyn]
            set sp [expr {$sp + $p}]
            set se [expr {$se + $p * [len_of $m $L] * $ref_ns / 1000.0}]
        }
        set E($m,$L) [expr {$se / $NIMG}]
        set E($m) [expr {$E($m) + $E($m,$L)}]
        set PM($m,$L) [expr {$sp / $NIMG}]
        puts [format "   MODE=%d %-5s  P %8.3f mW  x %6d cycles  ->  E %8.2f nJ   (glitch img0: %+.3f mW vs zero-delay)" $m $L \
            $PM($m,$L) [len_of $m $L] $E($m,$L) [expr {[g $m sdf 0 $L Dyn] - [g $m zd10 0 $L Dyn]}]]
    }
}
puts ""
if {[llength $have] == 2} {
puts "C3. Energy per inference (nJ, dynamic, mean over $NIMG images):"
foreach L {conv1 conv2 fc} {
    puts [format "   %-5s  dense %8.2f   2:4 %8.2f   %+6.1f%%" $L $E(1,$L) $E(2,$L) [expr {100.0 * ($E(2,$L) - $E(1,$L)) / $E(1,$L)}]]
}
puts [format "   TOTAL  dense %8.2f   2:4 %8.2f   %+6.1f%%   (end to end, 2:4 vs dense)" $E(1) $E(2) [expr {100.0 * ($E(2) - $E(1)) / $E(1)}]]
} else { puts "C3. (end-to-end comparison printed once both energy_m1.tcl and energy_m2.tcl exist)" }
foreach m $have { puts [format "   MODE=%d energy per inference %8.2f nJ (sum of layers)" $m $E($m)] }
puts ""
puts "C4. img0 component breakdown (mW, SDF): MODE layer  Dyn Clocks Logic Signals BRAM DSP"
foreach m $have { foreach L {conv1 conv2 fc} {
    puts [format "   MODE=%d %-5s %7.3f %7.3f %7.3f %7.3f %7.3f %7.3f" $m $L [g $m sdf 0 $L Dyn] [g $m sdf 0 $L Clocks] \
        [g $m sdf 0 $L Logic] [g $m sdf 0 $L Signals] [g $m sdf 0 $L BRAM] [g $m sdf 0 $L DSP]]
} }
puts ""
puts "C5. Clocks row (mW, SDF), mean over $NIMG images: MODE layer  Clocks  (Dyn)"
foreach m $have { foreach L {conv1 conv2 fc} {
    set sc 0.0; set sd 0.0
    for {set k 0} {$k < $NIMG} {incr k} { set sc [expr {$sc + [g $m sdf $k $L Clocks]}]; set sd [expr {$sd + [g $m sdf $k $L Dyn]}] }
    puts [format "   MODE=%d %-5s %7.3f  (%7.3f)" $m $L [expr {$sc / $NIMG}] [expr {$sd / $NIMG}]]
} }
puts "Reports: $OUT/power/*_power.rpt"
