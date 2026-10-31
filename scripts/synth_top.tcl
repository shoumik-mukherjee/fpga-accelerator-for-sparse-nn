# scripts/synth_top.tcl
# Usage (project root):
#   vivado -mode batch -source scripts/synth_top.tcl                   ;# power sweep only
#   vivado -mode batch -source scripts/synth_top.tcl -tclargs sdf      ;# + single-duty SDF sign-off
#   vivado -mode batch -source scripts/synth_top.tcl -tclargs force    ;# re-run synth/place/route
#   vivado -mode batch -source scripts/synth_top.tcl -tclargs nohold   ;# disable baseline_hold sweep
#   (args combine: -tclargs sdf force nohold)
#
# Per variant:
#   synth -> opt -> place -> route -> OOC timing sign-off checks -> routed funcsim netlist
#   -> one isolated zero-delay xsim run per duty -> SAIF (feeds power_top.tcl)
#   -> optional SDF sign-off (single duty, bounded wait, NEVER writes a SAIF)
# Outputs: vivado_out/{synth,impl}_<v>.dcp, <v>_d<duty>.saif, <v>_signoff.txt, flow.cfg

# ------------------------------ parameters ---------------------------------
set part       xc7a35tcpg236-1
set top        mac_array_top
set out_dir    vivado_out
set rtl_files  {rtl/mac_array_top.v}
set variants   {baseline 0 gated 1}

set period_ns  4.0           ;# analysis clock (must close timing post-route)
set ref_ns     10.0          ;# reporting target: 100 MHz
set scale      [expr {$period_ns / $ref_ns}]   ;# dynamic power: P(ref) = P(run) * scale
set tb_warm    640           ;# cycles before SAIF window opens
set tb_ncyc    2560          ;# SAIF window length (cycles)
set tb_burst   32
set duties     {100 50 20 5}

set ce_fanout_limit 16       ;# max loads allowed on any net driving a DSP CE pin (gated)
set min_ce_regs     4        ;# gated: minimum replicated CE driver FFs expected

set sdf_duties    {20}
set sdf_warm      320        ;# multiples of FRAME(D=20)=160
set sdf_ncyc      640
set sdf_timeout_s 900

set run_sdf    0
set force_impl 0
set run_hold   1             ;# also simulate the BASELINE netlist with held operands -> baseline_hold_d<duty>.saif
if {[info exists argv]} {
    foreach a $argv {
        switch -- $a { sdf {set run_sdf 1} force {set force_impl 1} nohold {set run_hold 0} }
    }
}

# ------------------------------ project root -------------------------------
set root [file normalize [pwd]]
for {set i 0} {$i < 5 && ![file exists $root/[lindex $rtl_files 0]]} {incr i} { set root [file dirname $root] }
if {![file exists $root/[lindex $rtl_files 0]]} { error "cannot locate project root (no [lindex $rtl_files 0] above [pwd])" }
cd $root
set is_win [expr {$::tcl_platform(platform) eq "windows"}]
set OUT    [file normalize $root/$out_dir]
file mkdir $OUT

# ------------------------------ helpers ------------------------------------
proc nat {p} { return [file nativename [file normalize $p]] }
proc read_file {p} {
    if {![file exists $p]} { return "" }
    set fh [open $p r]; set t [read $fh]; close $fh
    return $t
}
proc log_tail {txt n} { return [join [lrange [split $txt "\n"] end-$n end] "\n"] }

proc tool_path {name} {
    global is_win
    set ext [expr {$is_win ? ".bat" : ""}]
    if {[info exists ::env(XILINX_VIVADO)]} {
        set p [file join $::env(XILINX_VIVADO) bin ${name}${ext}]
        if {[file exists $p]} { return [nat $p] }
    }
    return ${name}${ext}
}

# SAIF window must be whole frames so every run sees the same activity mix
proc check_frames {label warm ncyc dlist burst} {
    foreach d $dlist {
        if {($burst * 100) % $d != 0} { error "$label: BURST*100 not divisible by duty $d" }
        set fr [expr {($burst * 100) / $d}]
        if {$warm % $fr != 0 || $ncyc % $fr != 0} {
            error "$label: warm=$warm / ncyc=$ncyc not multiples of FRAME=$fr (duty $d)"
        }
    }
}
check_frames "power sweep" $tb_warm $tb_ncyc $duties $tb_burst
if {$run_sdf} { check_frames "SDF run" $sdf_warm $sdf_ncyc $sdf_duties $tb_burst }

# flow.cfg: single source of truth for power_top.tcl
set fh [open $OUT/flow.cfg w]
puts $fh "set period_ns   $period_ns"
puts $fh "set ref_ns      $ref_ns"
puts $fh "set scale       [format %.6f $scale]"
puts $fh "set tb_warm     $tb_warm"
puts $fh "set tb_ncyc     $tb_ncyc"
puts $fh "set tb_burst    $tb_burst"
puts $fh "set duties      {$duties}"
puts $fh "set run_sdf     $run_sdf"
puts $fh "set sdf_duties  {$sdf_duties}"
puts $fh "set run_hold    $run_hold"
close $fh

puts "=============================== METHODOLOGY ================================"
puts [format " Part %s | analysis clock %.2f ns (%.0f MHz) -> reported at %.2f ns (%.0f MHz)" $part $period_ns [expr {1000.0/$period_ns}] $ref_ns [expr {1000.0/$ref_ns}]]
puts [format " Dynamic scale x%.3f (static NOT scaled) | print quantum %.2f mW/LSB after scaling" $scale [expr {1.0*$scale}]]
puts [format " SAIF window: WARM=%d cycles (%.0f ns), window=%d cycles (%.0f ns), BURST=%d, duties {%s}" $tb_warm [expr {$tb_warm*$period_ns}] $tb_ncyc [expr {$tb_ncyc*$period_ns}] $tb_burst $duties]
puts " Power vectors: zero-delay simulation of the ROUTED funcsim netlist"
puts " Timing sign-off: OOC, reg-to-reg only, no I/O delays"
puts [format " SDF sign-off: %s" [expr {$run_sdf ? "ON (duties {$sdf_duties}, window $sdf_ncyc cycles, timeout ${sdf_timeout_s}s, no SAIF)" : "OFF (use -tclargs sdf)"}]]
puts "============================================================================"

# ------------------------------ OOC timing sign-off ------------------------
proc num {s} { return [expr {[string is double -strict $s] ? 1 : 0}] }

# returns dict: wns tns whs ths wpws tpws (strings; may be NA)
proc timing_numbers {} {
    set d [dict create wns NA tns NA whs NA ths NA wpws NA tpws NA]
    if {![catch {report_timing_summary -return_string} txt]} {
        set lines [split $txt "\n"]
        for {set i 0} {$i < [llength $lines]} {incr i} {
            if {[string match "*WNS(ns)*TNS(ns)*" [lindex $lines $i]]} {
                set v [regexp -all -inline {\S+} [lindex $lines [expr {$i+2}]]]
                if {[llength $v] >= 10} {
                    dict set d wns  [lindex $v 0]; dict set d tns  [lindex $v 1]
                    dict set d whs  [lindex $v 4]; dict set d ths  [lindex $v 5]
                    dict set d wpws [lindex $v 8]; dict set d tpws [lindex $v 9]
                }
                break
            }
        }
    }
    if {![num [dict get $d wns]]} {
        set p [get_timing_paths -delay_type max -max_paths 1]
        if {[llength $p]} { dict set d wns [get_property SLACK $p] }
    }
    if {![num [dict get $d whs]]} {
        set p [get_timing_paths -delay_type min -max_paths 1]
        if {[llength $p]} { dict set d whs [get_property SLACK $p] }
    }
    return $d
}

# structural CE checks. returns {nregs maxfo nloads_nets}
proc ce_structure {} {
    set nregs [llength [get_cells -quiet -hier -filter {NAME =~ *ce_?_reg*}]]
    set pins  [get_pins -quiet -hier -filter {REF_PIN_NAME == CEA2 || REF_PIN_NAME == CEB2 || REF_PIN_NAME == CEM || REF_PIN_NAME == CEP}]
    set maxfo 0; set nnets 0
    foreach p $pins {
        set n [get_nets -quiet -of_objects $p]
        if {$n eq ""} continue
        set t [get_property TYPE $n]
        if {$t eq "GROUND" || $t eq "POWER"} continue
        incr nnets
        set fo [expr {[get_property FLAT_PIN_COUNT $n] - 1}]
        if {$fo > $maxfo} { set maxfo $fo }
    }
    return [list $nregs $maxfo $nnets]
}

# ------------------------------ simulation ---------------------------------
proc run_plain {cmd} {
    if {[catch {exec {*}$cmd} out]} {
        if {[string match "CHILDSTATUS*" $::errorCode]} { return [lindex $::errorCode 2] }
        return 1
    }
    return 0
}

# bounded wait (SDF only): returns 0 ok, child exit code, or 99 on timeout (child tree killed)
proc run_bounded {cmd timeout_s} {
    global is_win
    set ::wd_state wait
    set pipe [open "|[list {*}$cmd]" r]
    set ::wd_pipe $pipe
    fconfigure $pipe -blocking 0
    fileevent $pipe readable {
        if {[eof $::wd_pipe]} { set ::wd_state done } else { catch {read $::wd_pipe} }
    }
    set tid [after [expr {int($timeout_s * 1000)}] {set ::wd_state timeout}]
    vwait ::wd_state
    after cancel $tid
    if {$::wd_state eq "timeout"} {
        catch {fileevent $pipe readable {}}
        set pid [lindex [pid $pipe] 0]
        if {$is_win} { catch {exec taskkill /F /T /PID $pid} } \
        else         { catch {exec pkill -9 -P $pid}; catch {exec kill -9 $pid} }
        catch {fconfigure $pipe -blocking 1; close $pipe}
        return 99
    }
    fconfigure $pipe -blocking 1
    if {[catch {close $pipe} e opts]} {
        set ec [dict get $opts -errorcode]
        if {[lindex $ec 0] eq "CHILDSTATUS"} { return [lindex $ec 2] }
        if {[lindex $ec 0] eq "NONE"} { return 0 }
        return 1
    }
    return 0
}

# One isolated xvlog->xelab->xsim run for one duty. Returns {ok msg}
proc sim_one {name mode d net sdf want_saif {hold 0}} {
    global is_win OUT period_ns tb_burst root tb_warm tb_ncyc sdf_warm sdf_ncyc sdf_timeout_s
    if {$mode eq "sdf"} { set warm $sdf_warm; set ncyc $sdf_ncyc } else { set warm $tb_warm; set ncyc $tb_ncyc }
    set sn   [expr {$hold ? "${name}_hold" : $name}]
    set tag  ${mode}[expr {$hold ? "_hold" : ""}]_d$d
    set sdir [file normalize $OUT/sim_${sn}/$tag]
    file delete -force $sdir
    file mkdir $sdir

    set tb   [file normalize $root/tb/tb_top.v]
    set glbl [file normalize [file join $::env(XILINX_VIVADO) data verilog src glbl.v]]
    foreach f [list $net $tb $glbl] {
        if {![file exists $f]} { return [list 0 "missing file: $f"] }
    }
    if {$mode eq "sdf" && ![file exists $sdf]} { return [list 0 "missing SDF: $sdf"] }

    set pps     [expr {int(round($period_ns * 1000))}]
    set warm_ns [format %.3f [expr {$warm * $period_ns}]]
    set win_ns  [format %.3f [expr {$ncyc * $period_ns}]]
    set saif    [file normalize $OUT/${sn}_d${d}.saif]

    # ---- xsim batch script
    set fh [open $sdir/run.tcl w]
    puts $fh "puts \"RUNTCL: start\""
    puts $fh "run ${warm_ns} ns"
    puts $fh "puts \"RUNTCL: warm done at \[current_time\]\""
    if {$want_saif} {
        file delete -force $saif
        puts $fh {puts "RUNTCL: current_scope=[current_scope]"}
        puts $fh {set __all {}}
        puts $fh {foreach p {/* * /*/* */*} {
            if {![catch {get_scopes $p} s]} { foreach x $s { lappend __all $x } }
        }}
        puts $fh {catch {foreach x [get_scopes -r *] { lappend __all $x }}}
        puts $fh {set __all [lsort -unique $__all]}
        puts $fh {puts "RUNTCL: scopes found: [llength $__all]"}
        puts $fh {foreach x $__all { puts "RUNTCL:   scope $x" }}
        puts $fh {set __dut ""}
        puts $fh {foreach x $__all { if {[string match -nocase {*dut} $x]} { set __dut $x; break } }}
        puts $fh {if {$__dut eq ""} { foreach x $__all { if {![string match -nocase *glbl* $x]} { set __dut $x; break } } }}
        puts $fh {puts "RUNTCL: chosen scope='$__dut'"}
        puts $fh {if {$__dut eq ""} { puts "RUNTCL: ERROR no scope to log"; quit }}
        puts $fh {current_scope $__dut}
        puts $fh {set __objs {}}
        puts $fh {foreach p {* *} {
            if {![catch {get_objects -r $p} o] && [llength $o] > 0} { set __objs $o; break }
        }}
        puts $fh {puts "RUNTCL: objects in [current_scope] = [llength $__objs]"}
        puts $fh {if {[llength $__objs] == 0} { puts "RUNTCL: ERROR no loggable objects"; quit }}
        puts $fh "open_saif \"$saif\""
        puts $fh {log_saif $__objs}
        puts $fh {puts "RUNTCL: saif logging on"}
    }
    puts $fh "run ${win_ns} ns"
    if {$want_saif} { puts $fh "close_saif" }
    puts $fh "puts \"RUNTCL: done\""
    puts $fh "quit"
    close $fh

    if {$mode eq "sdf"} {
        set libs "-L simprims_ver -L secureip -sdfmax \"/tb_top/dut=[file normalize $sdf]\""
    } else {
        set libs "-L unisims_ver -L secureip"
    }
    set gens "-generic_top \"PERIOD_PS=$pps\" -generic_top \"DUTY_PCT=$d\" -generic_top \"BURST=$tb_burst\" -generic_top \"WARM=$warm\" -generic_top \"NCYC=$ncyc\" -generic_top \"HOLD_IDLE=$hold\""
    set xvlog [tool_path xvlog]; set xelab [tool_path xelab]; set xsim [tool_path xsim]
    set nullin [expr {$is_win ? "nul" : "/dev/null"}]
    set steps [list \
        [list 11 "\"$xvlog\" \"[nat $net]\" \"[nat $tb]\" \"[nat $glbl]\" < $nullin"] \
        [list 12 "\"$xelab\" -debug typical $libs $gens tb_top glbl -s snap < $nullin"] \
        [list 13 "\"$xsim\" snap -tclbatch run.tcl -onerror quit -onfinish quit -log xsim_run.log < $nullin"]]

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

    if {$mode eq "sdf"} { set rc [run_bounded $cmd $sdf_timeout_s] } else { set rc [run_plain $cmd] }
    if {$rc != 0} {
        set stage [switch -- $rc {11 {set s xvlog} 12 {set s xelab} 13 {set s xsim} 99 {set s "TIMEOUT (>${sdf_timeout_s}s, killed)"} default {set s "exit $rc"}}; set s]
        puts "---- $name $tag FAILED at $stage; log tail ----"
        puts [log_tail [read_file $log] 30]
        return [list 0 "$stage (see $log)"]
    }

    set t [read_file $sdir/xsim_run.log]
    if {![regexp {TB_RESULT: duty=(\d+) burst=(\d+) checked=(\d+) data_err=(\d+) vld_err=(\d+) idle_cycles=(\d+) idle_toggles=(\d+) period_ps=(\d+) warm=(\d+) ncyc=(\d+) chk_start=(\d+) hold=(\d+)} $t -> dd bb c de ve ic it pp ww nn cs hh]} {
        return [list 0 "no TB_RESULT in $sdir/xsim_run.log (stale TB? window too short?)"]
    }
    set msg [format "checked=%d data_err=%d vld_err=%d idle_cycles=%d idle_toggles=%d | tb: period=%dps warm=%d ncyc=%d chk_start=%d hold=%d" $c $de $ve $ic $it $pp $ww $nn $cs $hh]
    if {$dd != $d || $pp != $pps || $ww != $warm || $nn != $ncyc || $bb != $tb_burst || $hh != $hold} {
        return [list 0 "TB ran with different methodology than configured: $msg"]
    }
    if {$c == 0 || $de > 0 || $ve > 0} { return [list 0 "scoreboard FAILED: $msg"] }
    if {[string match "gated*" $name] && $it > 0} { return [list 0 "gated output toggled with no valid data: $msg"] }

    if {$want_saif} {
        if {![file exists $saif]} { return [list 0 "SAIF not written: $saif"] }
        # sanitize: strip xsim's escaped generic suffix from INSTANCE names
        #   tb_top\(DUTY_PCT\=100\,NCYC\=2560\)  ->  tb_top
        set fh [open $saif r]; fconfigure $fh -translation binary
        set s [read $fh]; close $fh
        set n_fix [regsub -all {(INSTANCE\s+[^\s\\]+)\\\([^)]*\)} $s {\1} s]
        if {$n_fix > 0} {
            set fh [open $saif w]; fconfigure $fh -translation binary
            puts -nonewline $fh $s; close $fh
        }
        set bad [regexp -all -line {^\s*\(INSTANCE\s+\S*\\.*$} $s]
        if {$bad > 0} { return [list 0 "SAIF still has $bad escaped INSTANCE name(s): $saif"] }
        set n_nets [regexp -all {\(T0 } $s]
        set inst ""
        regexp {\(INSTANCE\s+([^\s)]+)} $s -> inst
        append msg [format " | SAIF: top=%s net-records=%d size=%dKB sanitized=%d" $inst $n_nets [expr {[file size $saif]/1024}] $n_fix]
        if {$n_nets < 500} { append msg " WARN: very few nets logged" }
    }
    return [list 1 $msg]
}

# ------------------------------ per-variant flow ---------------------------
proc do_variant {name gated} {
    global part top out_dir OUT root period_ns ref_ns scale duties force_impl run_sdf sdf_duties
    global tb_warm tb_ncyc sdf_warm sdf_ncyc sdf_timeout_s ce_fanout_limit min_ce_regs run_hold
    set impl $OUT/impl_${name}.dcp
    set fnet [file normalize $OUT/${name}_routed_funcsim.v]
    set tnet [file normalize $OUT/${name}_timesim.v]
    set sdf  [file normalize $OUT/${name}_timesim.sdf]
    set so   {}

    if {$force_impl || ![file exists $impl]} {
        puts "== \[$name\] synth (GATED=$gated)"
        synth_design -top $top -part $part -mode out_of_context -flatten_hierarchy full -generic GATED=$gated
        create_clock -period $period_ns -name clk [get_ports clk]
        catch {set_property HD.CLK_SRC BUFGCTRL_X0Y0 [get_ports clk]}
        write_checkpoint -force $OUT/synth_${name}.dcp
        puts "== \[$name\] opt / place / route @ ${period_ns} ns"
        opt_design; place_design; route_design
        write_checkpoint -force $impl
    } else {
        puts "== \[$name\] reusing $impl"
        open_checkpoint $impl
    }

    # ---------- OOC timing / structure sign-off ----------
    puts "== \[$name\] OOC timing sign-off checks"
    report_utilization    -file $OUT/${name}_util.rpt
    report_timing_summary -file $OUT/${name}_timing.rpt
    catch {report_high_fanout_nets -max_nets 10 -file $OUT/${name}_fanout.rpt}
    if {[catch {report_timing -delay_type max -max_paths 3 \
            -to [get_pins -hier -filter {REF_PIN_NAME == CEP || REF_PIN_NAME == CEM || REF_PIN_NAME == CEA2 || REF_PIN_NAME == CEB2}] \
            -file $OUT/${name}_ce_paths.rpt} e]} {
        puts "   note: no CE timing paths reported ($e)"
    }

    # clock constraint must exist and match the analysis period
    if {[llength [get_clocks -quiet clk]] == 0} { error "$name: clock 'clk' is not constrained in the checkpoint" }
    set cp [get_property PERIOD [get_clocks clk]]
    if {abs($cp - $period_ns) > 1e-6} { error "$name: checkpoint clock period $cp ns != configured $period_ns ns (rerun with -tclargs force)" }

    # check_timing: fail on unclocked pins, multiple clocks, comb loops (unconstrained I/O is expected in OOC)
    set ct [check_timing -return_string -verbose]
    set fh [open $OUT/${name}_check_timing.rpt w]; puts $fh $ct; close $fh
    foreach l [split $ct "\n"] {
        if {[regexp {There are ([1-9][0-9]*) .*(no clock|multiple clocks|combinational loop)} $l -> n what]} {
            error "$name: check_timing: $n item(s) with $what (see $OUT/${name}_check_timing.rpt)"
        }
    }

    set tn [timing_numbers]
    set wns [dict get $tn wns]; set whs [dict get $tn whs]
    puts [format "   WNS=%s TNS=%s | WHS=%s THS=%s | WPWS=%s TPWS=%s" $wns [dict get $tn tns] $whs [dict get $tn ths] [dict get $tn wpws] [dict get $tn tpws]]
    if {![num $wns]} { error "$name: could not read WNS" }
    if {$wns < 0} {
        error [format "$name: setup not met at %.2f ns (WNS %.3f). Raise period_ns and rerun with -tclargs force." $period_ns $wns]
    }
    if {[num $whs] && $whs < 0} { puts "   WARN: hold slack negative ($whs)" }
    set wp [dict get $tn wpws]
    if {[num $wp] && $wp < 0} { puts "   WARN: pulse-width slack negative ($wp)" }

    set ndsp [llength [get_cells -quiet -hier -filter {REF_NAME == DSP48E1}]]
    set nlut [llength [get_cells -quiet -hier -filter {REF_NAME =~ LUT*}]]
    lassign [ce_structure] nregs maxfo nnets
    puts "   DSP48E1=$ndsp  LUT=$nlut  CE-driver FFs=$nregs  max CE-net loads=$maxfo (limit $ce_fanout_limit, $nnets nets)"
    if {$gated} {
        if {$nregs < $min_ce_regs} { error "$name: only $nregs CE driver FFs (expected >= $min_ce_regs): replication did not happen" }
        if {$nnets == 0}           { error "$name: no CE net reaches a DSP CE pin: gating not mapped to CE" }
        if {$maxfo > $ce_fanout_limit} { error "$name: CE net fanout $maxfo > $ce_fanout_limit" }
    }

    lappend so "signoff: $name (GATED=$gated)"
    lappend so "analysis: OOC, reg-to-reg only, NO I/O delays, single clock 'clk' @ ${period_ns} ns; reported at ${ref_ns} ns (x[format %.3f $scale])"
    lappend so "timing: WNS=$wns TNS=[dict get $tn tns] WHS=$whs THS=[dict get $tn ths] WPWS=$wp TPWS=[dict get $tn tpws]"
    lappend so "structure: DSP48E1=$ndsp LUT=$nlut CE-driver-FFs=$nregs max-CE-net-loads=$maxfo (limit $ce_fanout_limit)"
    lappend so "saif window: warm=$tb_warm cycles, window=$tb_ncyc cycles; zero-delay routed funcsim vectors"

    # ---------- netlists (from the routed design) ----------
    file delete -force $fnet
    write_verilog -mode funcsim -force $fnet
    if {$run_sdf} {
        write_verilog -mode timesim -sdf_anno false -force $tnet
        write_sdf -mode timesim -process_corner slow -force $sdf
    }
    close_design
    if {![file exists $fnet]} { error "funcsim netlist not written: $fnet" }
    puts "   netlist: $fnet ([expr {[file size $fnet]/1024}] KB)"

    set fails {}
    foreach d $duties {
        puts "== \[$name\] func sim D=${d}%"
        lassign [sim_one $name func $d $fnet "" 1] ok msg
        puts "   D=[format %3d $d]%  [expr {$ok ? {OK  } : {FAIL}}]  $msg"
        lappend so "func D=$d: [expr {$ok ? {PASS} : {FAIL}}] $msg"
        if {!$ok} { lappend fails "$name D=$d: $msg" }
    }

    if {!$gated && $run_hold} {
        foreach d $duties {
            puts "== \[$name\] func sim D=${d}% (HOLD_IDLE=1: data-quiet baseline)"
            lassign [sim_one $name func $d $fnet "" 1 1] ok msg
            puts "   D=[format %3d $d]%  [expr {$ok ? {OK  } : {FAIL}}]  $msg"
            lappend so "func-hold D=$d: [expr {$ok ? {PASS} : {FAIL}}] $msg"
            if {!$ok} { lappend fails "$name hold D=$d: $msg" }
        }
    }

    if {$run_sdf} {
        foreach d $sdf_duties {
            puts "== \[$name\] SDF sim D=${d}% (slow corner, window ${sdf_ncyc} cycles, no SAIF)"
            lassign [sim_one $name sdf $d $tnet $sdf 0] ok msg
            puts "   SDF D=[format %3d $d]%  [expr {$ok ? {OK  } : {FAIL}}]  $msg"
            lappend so "sdf D=$d: [expr {$ok ? {PASS} : {FAIL}}] corner=slow warm=$sdf_warm ncyc=$sdf_ncyc $msg"
            if {!$ok} { lappend fails "$name SDF D=$d: $msg" }
        }
    } else {
        lappend so "sdf: NOT RUN (zero-delay functional sign-off only)"
    }

    set fh [open $OUT/${name}_signoff.txt w]
    puts $fh [join $so "\n"]
    close $fh
    puts "   signoff: $OUT/${name}_signoff.txt"
    return $fails
}

# ------------------------------ main ---------------------------------------
foreach f $rtl_files { read_verilog [file normalize $root/$f] }

set all_fails {}
set rc [catch {
    foreach {name gated} $variants { set all_fails [concat $all_fails [do_variant $name $gated]] }
} msg]
cd $root
puts "== cwd: [pwd]"
if {$rc} { puts "ERROR: $msg"; error $msg }
if {[llength $all_fails]} {
    puts "== FAILURES:"
    foreach f $all_fails { puts "   - $f" }
    error "[llength $all_fails] simulation(s) failed"
}
puts "== All SAIFs generated. Next: vivado -mode batch -source scripts/power_top.tcl"