# scripts/signoff_nn24_sdf.tcl -- FC layer (fbase, s24base): power from a post-route simulation with cell delays, gated
#
# Setup and hold come from static timing, not from this flow. The older scripts signoff_nn24.tcl and signoff_nn24_mc.tcl have
# NO CELL DELAYS in their "SDF" simulations. The previous version of this script (commit 0dab721, results in
# build/sdf_fix/fc/signoff) had the cell delays, but still lost wire delays and used the wrong CARRY4 behaviour. Causes:
#   1. xelab -sdfmax "/tb/dut=file" together with -generic_top: overriding a parameter renames the elaborated top, so every SDF
#      cell is skipped. Here PERIOD_PS / LEN / RST_CYC are the DEFAULTS of a testbench copy, and there is no -generic_top.
#      Also needed: --maxdelay -pulse_e 0 -pulse_int_e 0.
#   2. xsim drops, without a message, every wire delay that ends at a cell with an escaped slash in its name: 1718 wires in
#      fbase, 1999 in s24base, all clock pins included. scripts/sdf_flat_names.py renames these instances.
#   3. the library CARRY4 does not follow its SDF delays; it is simulated with scripts/carry4_td.v.
# Input timing: the testbenches change the inputs 0.25 periods (1.5 ns) after the clock edge at the port. With the clock wire
# delay the edge reaches the cells about 1.7 ns after the port, so the inputs would change inside the setup window of that edge.
# The testbench copies change them 0.5 periods after the edge. This holds for the zero-delay runs too. The cycle in which every
# input is captured and the cycle counts stay the same. The SAIF window also moves by 0.25 periods, because "done" now rises
# 3.276 ns after the edge at the port and the old sampling point (3.0 ns) missed it by one cycle. 409 / 210 cycles are checked.
# Gate: scripts/check_sdf_fc.py after every simulation with cell delays. It reads the logs, the SAIF, and a VCD from a second
# run of the same snapshot. Gate FAIL, errs != 0 or done != 1 stops the script. All simulations run before the first power
# analysis. Zero-delay simulations for all five images (glitch power = with cell delays - zero delay).
# The power method is the same: 6 ns simulations, SAIF compressed 10x, 0.6 ns analysis clock, x0.06 -> mW @ 100 MHz.
#
# Usage (project root; the folder build/sdf_fix/fc2 must exist, because Vivado opens the log there):
#   vivado -mode batch -nojournal -log build/sdf_fix/fc2/selftest.log -source scripts/signoff_nn24_sdf.tcl -tclargs selftest
#     two negative tests with s24base img0, no power. They pass only if both simulations complete and the gate says FAIL for
#     the known reasons: prevsdf = setup of commit 0dab721 (lost wire delays, static and dynamic),
#     oldsdf = -sdfmax with -generic_top (all cells skipped, delays do not match the SDF)
#   vivado -mode batch -nojournal -log build/sdf_fix/fc2/signoff.log -source scripts/signoff_nn24_sdf.tcl
#   vivado -mode batch -nojournal -log build/sdf_fix/fc2/only.log -source scripts/signoff_nn24_sdf.tcl -tclargs only s24base 0
#     only <design> <img> = quick trial: one gated 6 ns simulation with cell delays and its run time. No power.
#   Resume after the simulations of a full run, one Vivado process per piece (same arguments as above, other -log):
#     -tclargs power fbase | -tclargs power s24base = checks the finished simulations of both designs from their files,
#       then runs the power windows of one design and writes power_<design>.txt. No simulation.
#     -tclargs summary = the same checks, then the tables from both power_<design>.txt. No simulation, no power.
# Python: env PYTHON_EXE, else the project venv (see PY below).
# Input (read only): build/sdf_fix/fc/{impl_pbase,impl_s24base}.dcp, cnn/img0..4, old/*_sc0.saif, and signoff/ = the previous
#   gated run ("old" in the tables). Output: build/sdf_fix/fc2/ and the tables S1..S7 at the end of the log.
set in_dir   build/sdf_fix/fc
set out_dir  build/sdf_fix/fc2
set len      400
set imgs     {0 1 2 3 4}
set ref_ns   10.0
set sim_ns   6.0                   ;# real clock for the timing simulations
set mar_ns   5.0                   ;# margin run, s24base img0
set ana_ns   0.6                   ;# analysis clock after 10x time compression
set comp     10                    ;# time-compression factor = sim_ns / ana_ns
set scale    [expr {$ana_ns / $ref_ns}]
set rst_cyc  30                    ;# 30 x 6 ns = 180 ns > 100 ns GSR
set tj_c     40.0
set comps    {Dyn Clocks Logic Signals BRAM DSP}
array set WCEXP {fbase 409 s24base 210}   ;# SAIF window cycles, as in the previous run; any other value stops the script
set n_lost   1999                 ;# selftest: wires of s24base that end at a cell with an escaped slash in its name
#               name     impl     tb       mem files (src[:dst])
set designs {
    {fbase    pbase    tb_nn    {wfull.mem:w.mem dfull.mem:d.mem expfull.mem:exp.mem}}
    {s24base  s24base  tb_nn24  {w24.mem idx24.mem d.mem exp24.mem}}
}

set selftest 0
set only {}                        ;# {design img} in the quick trial mode
set mode full                      ;# full | power (one design, from the files) | summary (tables, from the files)
set pdesign ""
if {$argv eq "selftest"} {
    set selftest 1
} elseif {[llength $argv] == 3 && [lindex $argv 0] eq "only"} {
    set only [lrange $argv 1 2]
    if {[lsearch -exact -index 0 $designs [lindex $only 0]] < 0 || [lindex $only 1] ni $imgs} {
        error "only <design> <img>: design is fbase or s24base, img is one of $imgs"
    }
} elseif {[llength $argv] == 2 && [lindex $argv 0] eq "power"} {
    set mode power
    set pdesign [lindex $argv 1]
    if {[lsearch -exact -index 0 $designs $pdesign] < 0} { error "power <design>: design is fbase or s24base" }
} elseif {$argv eq "summary"} {
    set mode summary
} elseif {[llength $argv]} {
    error "unknown arguments '$argv' (use: selftest | only <design> <img> | power <design> | summary)"
}
if {$::tcl_platform(platform) ne "windows"} { error "this script writes .bat files and runs on Windows only" }
set root [file normalize [pwd]]
for {set i 0} {$i < 5 && ![file exists $root/rtl_nn/accel24_top.v]} {incr i} { set root [file dirname $root] }
if {![file exists $root/rtl_nn/accel24_top.v]} { error "project root not found from [pwd]" }
cd $root
set IN   [file normalize $root/$in_dir]
set OLD  $IN/signoff               ;# previous gated run, read only
set SO   [file normalize $root/$out_dir]
set GATE [file normalize $root/scripts/check_sdf_fc.py]
set PY   "D:/Shoumik/fpga-accelerator-for-sparse-nn/.venv/Scripts/python.exe"
if {[info exists ::env(PYTHON_EXE)] && $::env(PYTHON_EXE) ne ""} { set PY $::env(PYTHON_EXE) }
foreach f [list $PY $GATE $root/scripts/check_sdf_delays.py $root/scripts/check_sdf_cnn.py $root/scripts/check_sdf_pins.py \
               $root/scripts/sdf_flat_names.py $root/scripts/carry4_td.v] {
    if {![file exists $f]} { error "missing $f" }
}
file mkdir $SO

proc nat {p} { return [file nativename [file normalize $p]] }
proc read_file {p} { if {![file exists $p]} { return "" }; set fh [open $p r]; set t [read $fh]; close $fh; return $t }
proc write_file {p text} { set fh [open $p w]; puts -nonewline $fh $text; close $fh }
proc tail_of {p n} { return [join [lrange [split [read_file $p] "\n"] end-$n end] "\n"] }
proc tool_path {name} {
    if {[info exists ::env(XILINX_VIVADO)]} {
        set p [file join $::env(XILINX_VIVADO) bin ${name}.bat]
        if {[file exists $p]} { return [nat $p] }
    }
    return ${name}.bat
}
# runs the project Python isolated; Vivado sets PYTHONHOME / PYTHONPATH for its own Python, which breaks any other one
proc py {args} {
    foreach v {PYTHONHOME PYTHONPATH} { if {[info exists ::env($v)]} { set sv($v) $::env($v); unset ::env($v) } }
    set rc [catch {exec $::PY -I {*}$args 2>@1} out]
    foreach v [array names sv] { set ::env($v) $sv($v) }
    if {$rc} { error "python [lrange $args 0 1] failed: $out" }
    return $out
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

# parameter values as the simulation sees them
set PARTCL {foreach p {PERIOD_PS LEN RST_CYC} { if {[catch {get_value -radix unsigned $p} v]} { set v "?" }; puts "PARAM $p $v" }}

# SAIF run: window opens after loading, closes when done is seen. The inner signals of the carry model are not nets of the design.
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
catch {current_scope [string range $__dut 0 end-4]}
@PARAMS@
current_scope $__dut
set __every {}
catch {set __every [get_objects -r *]}
set __objs {}
foreach x $__every { if {![string match {*CY4TD_*} $x]} { lappend __objs $x } }
if {[llength $__objs] == [llength $__every]} { set __objs $__every }
catch { set __f [get_objects -r -filter {NAME !~ "*CY4TD_*"} *]; if {[llength $__f] == [llength $__objs]} { set __objs $__f } }
puts "RUNTCL: objects [llength $__every] saif [llength $__objs]"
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

# VCD run for the gate, whole job. The top scope can be named like "/\tb_nn24(PERIOD_PS=6000,LEN=400) " (negative tests).
set VCDTPL {
set __t ""
foreach x [get_scopes /*] { if {[string match *@TB@* $x]} { set __t $x } }
if {$__t eq ""} { puts "VCDTCL: ERROR no testbench scope"; quit }
catch {current_scope $__t}
@PARAMS@
open_vcd w.vcd
log_vcd [get_objects -r $__t/*]
run @NS@ ns
close_vcd
puts "VCDTCL: done"
quit
}

# routed timing netlist + SDF. anno = 1: $sdf_annotate in the netlist (only prevsdf); 0: the SDF is given to xelab
proc write_timesim {v sdf rt anno} {
    write_sdf -mode timesim -rename_top $rt -force $sdf
    if {$anno} {
        write_verilog -mode timesim -sdf_anno true -sdf_file $sdf -rename_top $rt -force $v
    } else {
        write_verilog -mode timesim -sdf_anno false -rename_top $rt -force $v
    }
    set found [regexp {\$sdf_annotate\s*\(} [read_file $v]]
    if {$found != $anno} { error "$v: \$sdf_annotate [expr {$found ? {found} : {missing}}], expected the opposite" }
}
proc top_of {tbmod} { return [expr {$tbmod eq "tb_nn" ? "accel_top" : "accel24_top"}] }
# all files of the simulations with cell delays: <base>_timesim, _ren (for the gate), _simnet (for xsim), _pinmon.vh
proc make_simnet {base rt} {
    global SO GATE
    write_timesim $SO/${base}_timesim.v $SO/${base}_timesim.sdf $rt 0
    puts [py [nat $GATE] prep --top $rt --netlist [nat $SO/${base}_timesim.v] --sdf [nat $SO/${base}_timesim.sdf] --base [nat $SO/$base]]
}

# Testbench for one kind of simulation. timesim and funcsim: values as defaults, inputs change 0.5 periods after the edge.
# The negative tests keep the original testbench. mon = text with one wire per input pin of a clocked cell, or empty.
proc tb_text {tbmod kind pps mon} {
    global root len rst_cyc
    set t [read_file $root/tb/${tbmod}.v]
    set subst {}
    if {$kind in {timesim funcsim}} {
        lappend subst 1 "parameter PERIOD_PS = 5000," "parameter PERIOD_PS = $pps,"
        lappend subst 1 "parameter LEN       = 512," "parameter LEN       = $len,"
        lappend subst 1 "parameter RST_CYC   = 30 " "parameter RST_CYC   = $rst_cyc "
        lappend subst 6 "#(P*0.25)" "#(P*0.5)"
    }
    if {$mon ne ""} { lappend subst 1 "endmodule" "${mon}endmodule" }
    foreach {n old new} $subst {
        set k [regexp -all "***=$old" $t]
        if {$k != $n} { error "$tbmod.v: '$old' found $k times, expected $n" }
        set t [string map [list $old $new] $t]
    }
    return $t
}

# {errs run_cycles done} from a simulation log, or {} if there is no result line
proc nn_result {log} {
    if {![regexp {NN_RESULT: len=\d+ errs=(\d+) skip_total=\d+ run_cycles=(\d+) period_ps=\d+ done=(\d)} \
            [read_file $log] -> e rc dn]} { return {} }
    return [list $e $rc $dn]
}
# problems with the parameter values printed by the simulation
proc param_problems {log pps} {
    global len rst_cyc
    set bad {}
    set t [read_file $log]
    foreach {p v} [list PERIOD_PS $pps LEN $len RST_CYC $rst_cyc] {
        if {![regexp -line "^PARAM $p $v\\s*\$" $t]} { lappend bad "parameter $p is not $v in $log" }
    }
    return $bad
}

# One simulation. kind = timesim (cell delays, gated) | funcsim (zero delay) | prevsdf | oldsdf (negative tests, gated).
# base = first part of the netlist file names. Returns {ok msg window_cycles saif gate_line}
proc run_sim {tag kind base name tbmod mems img period_ns} {
    global IN OLD SO GATE PY root len rst_cyc sim_ns comp RUNTPL VCDTPL PARTCL ELS WCEXP
    set t_start [clock seconds]
    set ELS($tag) 0                ;# early returns below must leave a value for must_pass
    set sdir [file normalize $SO/sim_$tag]
    file delete -force $sdir
    file mkdir $sdir
    set src $IN/cnn/img$img
    foreach f $mems {
        lassign [split $f :] fs fd
        if {$fd eq ""} { set fd $fs }
        if {![file exists $src/$fs]} { return [list 0 "missing $src/$fs" 0 "" ""] }
        file copy -force $src/$fs $sdir/$fd
    }
    set pps  [expr {int(round($period_ns * 1000))}]
    # net, sdf = files for xsim; gnet, gsdf = the same design with Vivado's delays, for the gate
    set gens ""; set sdf ""
    set dly "--maxdelay -L simprims_ver -L secureip -transport_int_delays -pulse_r 0 -pulse_int_r 0 -pulse_e 0 -pulse_int_e 0"
    # xelab.bat splits unquoted arguments at '=', so every NAME=value stays in quotes
    if {$kind in {prevsdf oldsdf}} {
        set gens "-generic_top \"PERIOD_PS=$pps\" -generic_top \"LEN=$len\" -generic_top \"RST_CYC=$rst_cyc\""
    }
    switch -- $kind {
        timesim { set net $SO/${base}_simnet.v; set sdf $SO/${base}_simnet.sdf; set gnet $SO/${base}_ren.v; set gsdf $SO/${base}_ren.sdf
                  set opts "$dly -sdfmax \"/$tbmod/dut=[nat $sdf]\"" }
        prevsdf { set net $SO/${base}.v; set sdf $SO/${base}.sdf; set gnet $net; set gsdf $sdf
                  set opts $dly }
        oldsdf  { set net $SO/${base}.v; set sdf $SO/${base}.sdf; set gnet $net; set gsdf $sdf
                  set opts "-L simprims_ver -L secureip -transport_int_delays -pulse_r 0 -pulse_int_r 0 -sdfmax \"/$tbmod/dut=[nat $sdf]\"" }
        funcsim { set net $SO/${base}_funcsim.v
                  set opts "-L unisims_ver -L secureip" }
        default { error "unknown simulation kind $kind" }
    }
    set mon ""
    if {$kind ne "funcsim"} {
        set mon [read_file $SO/${base}_pinmon.vh]
        if {$mon eq ""} { return [list 0 "missing or empty $SO/${base}_pinmon.vh" 0 "" ""] }
    }
    set tb $sdir/tb.v
    write_file $tb [tb_text $tbmod $kind $pps $mon]
    set glbl [file normalize [file join $::env(XILINX_VIVADO) data verilog src glbl.v]]
    set saif $sdir/raw.saif
    # the negative tests keep the original window
    set shift [expr {$kind in {timesim funcsim} ? 0.25 : 0.0}]
    set fh [open $sdir/run.tcl w]
    puts $fh [string map [list @OPEN@ [format %.3f [expr {($rst_cyc + $len + 2 + $shift) * $period_ns}]] @PARAMS@ $PARTCL \
                               @STEP@ [format %.3f $period_ns] @SAIF@ $saif @MAXN@ [expr {$len + 400}]] $RUNTPL]
    close $fh
    set fh [open $sdir/vcd.tcl w]
    puts $fh [string map [list @TB@ $tbmod @PARAMS@ $PARTCL \
                               @NS@ [format %.3f [expr {($rst_cyc + $len + 2 + 420) * $period_ns}]]] $VCDTPL]
    close $fh
    set xsim "\"[tool_path xsim]\" snap -onerror quit -onfinish quit"
    set steps [list \
        [list 11 compile.log "\"[tool_path xvlog]\" \"[nat $net]\" \"[nat $tb]\" \"[nat $glbl]\""] \
        [list 12 elab.log    "\"[tool_path xelab]\" -debug typical $opts $gens $tbmod glbl -s snap"] \
        [list 13 sim.log     "$xsim -tclbatch run.tcl -log xsim_saif.log"]]
    if {$kind ne "funcsim"} {
        lappend steps [list 14 vcd.log "$xsim -tclbatch vcd.tcl -log xsim_vcd.log"]
        set c "\"[nat $PY]\" -I \"[nat $GATE]\" gate --top [top_of $tbmod] --netlist \"[nat $gnet]\" --sdf \"[nat $gsdf]\""
        append c " --sim_sdf \"[nat $sdf]\" --tb $tbmod --tb_file tb.v --vcd w.vcd --saif raw.saif"
        append c " --ref_saif \"[nat $OLD/sim_${name}_sdf_6ns_img$img/raw.saif]\" --elab elab.log --sim sim.log vcd.log"
        append c " --period_ps $pps --len $len --result_len [expr {$tbmod eq "tb_nn24" ? $len / 2 : $len}] --rst_cyc $rst_cyc"
        append c " --t0 [expr {($rst_cyc + 2) * $pps}] --label $tag --report gate_report.txt"
        lappend steps [list 15 gate.log $c]
    }
    set wrap $sdir/run.bat
    set fh [open $wrap w]; fconfigure $fh -translation crlf
    puts $fh "@echo off"
    puts $fh "cd /d \"[nat $sdir]\""
    foreach s $steps {
        lassign $s c log cmd
        if {$c == 15} {
            # Vivado sets these for its own Python; they break any other Python
            puts $fh "set PYTHONHOME="
            puts $fh "set PYTHONPATH="
        }
        puts $fh "call $cmd < nul > $log 2>&1"
        puts $fh "if %errorlevel% neq 0 exit /b $c"      ;# "if errorlevel 1" misses negative codes
        if {$c == 14} {
            # the gate only sees a VCD that was closed; /b skips the command echo, which starts with "## "
            puts $fh "\"%SystemRoot%\\System32\\findstr.exe\" /b /c:\"VCDTCL: done\" $log > nul"
            puts $fh "if %errorlevel% neq 0 exit /b $c"
        }
    }
    puts $fh "exit /b 0"
    close $fh
    set rc 0
    if {[catch {exec cmd /c [nat $wrap]} out opt]} {
        set ec [dict get $opt -errorcode]
        set rc [expr {[lindex $ec 0] eq "CHILDSTATUS" ? [lindex $ec 2] : -1}]
    }
    set ELS($tag) [expr {[clock seconds] - $t_start}]

    # a gate FAIL (15) is judged below; every other non-zero code is a failed tool
    if {$rc != 0 && $rc != 15} {
        set log run.bat
        foreach s $steps { if {[lindex $s 0] == $rc} { set log [lindex $s 1] } }
        puts "---- $tag FAILED (code $rc): $out"
        puts "---- tail of $sdir/$log ----\n[tail_of $sdir/$log 30]"
        return [list 0 "simulation flow failed (see $sdir/$log)" 0 "" ""]
    }
    set gate ""
    if {$kind ne "funcsim"} {
        regexp -line {^SDF_FC_GATE: .*$} [read_file $sdir/gate.log] gate
        if {$rc == 15 || ![string match "SDF_FC_GATE: PASS*" $gate]} {
            puts "---- $tag: gate report ----\n[read_file $sdir/gate.log]"
            if {$gate eq ""} { set gate "SDF_FC_GATE: no result (see $sdir/gate.log)" }
            return [list 0 $gate 0 "" $gate]
        }
    }
    foreach log [expr {$kind eq "funcsim" ? {sim.log} : {sim.log vcd.log}}] {
        set r [nn_result $sdir/$log]
        if {$r eq {}} {
            puts "---- tail of $sdir/$log ----\n[tail_of $sdir/$log 25]"
            return [list 0 "no NN_RESULT in $sdir/$log" 0 "" $gate]
        }
        lassign $r e cyc dn
        if {$e != 0 || $dn != 1} { return [list 0 "MISMATCH in $log: errs=$e run_cycles=$cyc done=$dn" 0 "" $gate] }
        set b [param_problems $sdir/$log $pps]
        if {[llength $b]} { return [list 0 [join $b {; }] 0 "" $gate] }
    }
    set wc 0; regexp {window_cycles=(\d+)} [read_file $sdir/sim.log] -> wc
    set msg "errs=$e run_cycles=$cyc window=$wc done=$dn"
    if {$wc == 0 || ![file exists $saif]} { return [list 0 "$msg, but no SAIF window" $wc "" $gate] }
    if {$kind in {timesim funcsim} && $wc != $WCEXP($name)} {
        return [list 0 "$msg, but the window must have $WCEXP($name) cycles" $wc "" $gate]
    }
    if {$period_ns != $sim_ns} { return [list 1 $msg $wc "" $gate] }
    # original instance names, repaired net names, time compressed 10x for the 0.6 ns analysis
    py [nat $root/scripts/sdf_flat_names.py] restore [nat $saif] [nat $sdir/names.saif]
    set fh [open $sdir/names.saif r]; fconfigure $fh -translation binary; set s [read $fh]; close $fh
    set s [saif_div [saif_fix $s] $comp]
    set ps $SO/${tag}.saif
    set fh [open $ps w]; fconfigure $fh -translation binary; puts -nonewline $fh $s; close $fh
    return [list 1 $msg $wc $ps $gate]
}

array set ELS {}; array set ELP {}
foreach d $designs {
    set f $IN/impl_[lindex $d 1].dcp
    if {![file exists $f]} { error "missing $f" }
}

# --------------------------------------------------------------------------- negative tests
if {$selftest} {
    lassign [lindex $designs 1] name impl tbmod mems
    set rt [top_of $tbmod]
    puts "== SELFTEST: $name img0 with the two older setups; the gate must FAIL for the known reasons"
    open_checkpoint $IN/impl_${impl}.dcp
    write_timesim $SO/${name}_prevsetup.v $SO/${name}_prevsetup.sdf $rt 1
    write_timesim $SO/${name}_oldsetup.v  $SO/${name}_oldsetup.sdf  $rt 0
    close_design
    # {name of the reason, pattern that the gate line must hold}
    array set WANT [list \
        prevsdf [list "$n_lost lost wire delays, static" "lost wire delays, static: $n_lost INTERCONNECT entries" \
                      "lost clock pins, dynamic"  {lost wire delays, dynamic: [1-9]\d* clock pins} \
                      "lost scalar pins, dynamic" {lost wire delays, dynamic: \d+ clock pins and [1-9]\d* scalar pins}] \
        oldsdf  [list "43-3477 (skipped annotation)" {43-3477} \
                      "transitions do not match" {transitions do not match the SDF delays}]]
    set miss {}
    foreach {kind base} [list prevsdf ${name}_prevsetup oldsdf ${name}_oldsetup] {
        puts [py [nat $GATE] mon --top $rt --netlist [nat $SO/$base.v] --sdf [nat $SO/$base.sdf] --out [nat $SO/${base}_pinmon.vh]]
        set tag selftest_$kind
        lassign [run_sim $tag $kind $base $name $tbmod $mems 0 $sim_ns] ok msg wc ps gate
        puts "   $kind ($ELS($tag) s): $gate"
        # the reasons and complete data are needed, so that a missing file or a broken tool is not a rejection
        set sdir $SO/sim_$tag
        if {![string match "SDF_FC_GATE: FAIL*" $gate]} { lappend miss "$kind: no gate FAIL ($msg)" }
        if {[string match "*internal error*" $gate]} { lappend miss "$kind: a gate without an internal error" }
        foreach {what pattern} $WANT($kind) { if {![regexp $pattern $gate]} { lappend miss "$kind: reason '$what'" } }
        foreach log {sim.log vcd.log} {
            lassign [nn_result $sdir/$log] e cyc dn
            if {$e ne "0" || $dn ne "1"} { lappend miss "$kind: NN_RESULT errs=0 done=1 in $log" }
        }
        if {![regexp {\(VCD ends at [1-9]\d* ps} [read_file $sdir/gate.log]]} { lappend miss "$kind: a parsed VCD" }
    }
    if {[llength $miss]} { error "SELFTEST: FAIL, missing: [join $miss {; }]" }
    puts "SELFTEST: PASS (the gate rejected both older setups for the known reasons)"
    return
}

# --------------------------------------------------------------------------- all simulations
# stops the whole script at the first failure, before any power analysis
proc must_pass {label tag result} {
    lassign $result ok msg wc ps gate
    puts [format "   %-20s %s  %s  (%d s)" $label [expr {$ok ? {PASS} : {FAIL}}] $msg $::ELS($tag)]
    if {$gate ne ""} { puts "      $gate" }
    if {!$ok} { error "$tag failed: $msg" }
}

if {[llength $only]} {
    lassign $only name img
    lassign [lindex $designs [lsearch -exact -index 0 $designs $name]] name impl tbmod mems
    set tag only_${name}_img$img
    puts "== TRIAL: $name img$img, one gated 6.0 ns simulation with cell delays, no power"
    open_checkpoint $IN/impl_${impl}.dcp
    make_simnet ${name}_only [top_of $tbmod]
    close_design
    must_pass "SDF  6.0 ns img$img" $tag [run_sim $tag timesim ${name}_only $name $tbmod $mems $img $sim_ns]
    puts "TRIAL: PASS in $ELS($tag) s (compile, elaborate, 2 simulations, gate); no power"
    return
}

# Checks one finished simulation from its files. Returns the list of problems.
# mtimes: netlist/SDF <= logs and raw.saif, raw.saif <= compressed SAIF. (The .dcp is a copy, so its time says nothing.)
proc verify_run {name tag kind period_ns} {
    global SO WCEXP
    set sdir $SO/sim_$tag
    set saif $SO/${tag}.saif
    if {$kind eq "zd6"} {
        set src [list $SO/${name}_funcsim.v]
    } else {
        set src {}
        foreach x {timesim ren simnet} { lappend src $SO/${name}_$x.v $SO/${name}_$x.sdf }
    }
    set nn   [expr {$kind eq "zd6" ? [list $sdir/sim.log] : [list $sdir/sim.log $sdir/vcd.log]}]
    set made [concat $nn [list $sdir/raw.saif]]
    if {$kind ne "zd6"} { lappend made $sdir/gate.log }
    if {$kind ne "margin"} { lappend made $saif }        ;# the margin run is not used for power
    set bad {}
    foreach f [concat $src $made] {
        if {![file exists $f] || [file size $f] == 0} { lappend bad "missing or empty $f" }
    }
    if {[llength $bad]} { return $bad }
    foreach f $made {
        foreach s $src { if {[file mtime $s] > [file mtime $f]} { lappend bad "$f is older than $s" } }
    }
    if {$kind ne "margin" && [file mtime $sdir/raw.saif] > [file mtime $saif]} { lappend bad "$saif is older than its raw.saif" }
    set pps [expr {int(round($period_ns * 1000))}]
    foreach log $nn {
        lassign [nn_result $log] e cyc dn
        if {$e ne "0" || $dn ne "1"} { lappend bad "no NN_RESULT errs=0 done=1 in $log" }
        if {![regexp "NN_RESULT: .* period_ps=$pps " [read_file $log]]} { lappend bad "$log is not a $pps ps run" }
        set bad [concat $bad [param_problems $log $pps]]
    }
    if {$kind ne "zd6"} {
        set t [string trimright [read_file $sdir/gate.log]]
        if {[regexp -all -line {^SDF_FC_GATE:} $t] != 1 || ![string match "SDF_FC_GATE: PASS *" [lindex [split $t "\n"] end]]} {
            lappend bad "$sdir/gate.log does not end in exactly one SDF_FC_GATE: PASS line"
        }
    }
    set wc "no"
    regexp {window_cycles=(\d+)} [read_file $sdir/sim.log] -> wc
    if {$wc ne $WCEXP($name)} { lappend bad "$wc window cycles in $sdir/sim.log, expected $WCEXP($name)" }
    return $bad
}

# Checks every simulation the full run needs, for both designs, and fills SAIF, WC and ELS from the files
proc verify_all {} {
    global designs imgs SO sim_ns mar_ns SAIF WC ELS
    set bad {}; set n 0
    foreach d $designs {
        set name [lindex $d 0]
        set runs {}
        foreach img $imgs {
            lappend runs [list ${name}_sdf_6ns_img$img sdf $img $sim_ns] [list ${name}_zd_6ns_img$img zd6 $img $sim_ns]
        }
        if {$name eq "s24base"} { lappend runs [list ${name}_sdf_5ns_img0 margin 0 $mar_ns] }
        foreach r $runs {
            lassign $r tag kind img period
            incr n
            set ELS($tag) "-"
            set b [verify_run $name $tag $kind $period]
            foreach x $b { lappend bad "$tag: $x" }
            if {[llength $b] || $kind eq "margin"} { continue }
            set SAIF($name,$kind,$img) $SO/${tag}.saif
            if {$kind eq "sdf"} {
                regexp {window_cycles=(\d+)} [read_file $SO/sim_$tag/sim.log] -> WC($name,$img)
            }
        }
    }
    if {[llength $bad]} {
        foreach x $bad { puts "   FAIL $x" }
        error "[llength $bad] problems in the simulation files; run the full script again"
    }
    puts "== verified from the files: $n simulations, all errs=0 done=1, every run with cell delays accepted by the gate"
}

array set SAIF {}; array set WC {}
if {$mode ne "full"} { verify_all }
# the simulations run only in the full mode
foreach d [expr {$mode eq "full" ? $designs : {}}] {
    lassign $d name impl tbmod mems
    puts "== \[$name\] timing netlist + SDF from impl_${impl}.dcp"
    # results of an older run must not survive a run that fails
    file delete -force $SO/power_${name}.txt
    open_checkpoint $IN/impl_${impl}.dcp
    make_simnet $name [top_of $tbmod]
    write_verilog -mode funcsim -rename_top [top_of $tbmod] -force $SO/${name}_funcsim.v
    close_design

    foreach img $imgs {
        set tag ${name}_sdf_6ns_img$img
        set r [run_sim $tag timesim $name $name $tbmod $mems $img $sim_ns]
        must_pass "SDF  6.0 ns img$img" $tag $r
        set WC($name,$img) [lindex $r 2]; set SAIF($name,sdf,$img) [lindex $r 3]
    }
    foreach img $imgs {
        set tag ${name}_zd_6ns_img$img
        set r [run_sim $tag funcsim $name $name $tbmod $mems $img $sim_ns]
        must_pass "ZERO 6.0 ns img$img" $tag $r
        set SAIF($name,zd6,$img) [lindex $r 3]
    }
    if {$name eq "s24base"} {
        set tag ${name}_sdf_5ns_img0
        must_pass "SDF  5.0 ns img0" $tag [run_sim $tag timesim $name $name $tbmod $mems 0 $mar_ns]
    }
}
if {$mode eq "full"} {
    puts "== all simulations PASS (bit-exact, runs with cell delays accepted by the gate); power analysis starts"
}

# --------------------------------------------------------------------------- power
proc dyn_of {txt} {
    array set r {}
    foreach {k row} {Dyn {Dynamic \(W\)} Clocks Clocks Logic {Slice Logic} Signals Signals BRAM {Block RAM} DSP DSPs} {
        set r($k) 0.0
        if {[regexp "\\|\\s*$row\\s*\\|\\s*(<?)\\s*(\[0-9.\]+)" $txt -> lt v]} { set r($k) [expr {$lt eq "<" ? 0.0005 : $v}] }
    }
    return [array get r]
}
# report text -> dict of mW at 100 MHz
proc scaled {txt what} {
    global scale
    set r {}
    foreach {k v} [dyn_of $txt] { lappend r $k [expr {$v * 1000.0 * $scale}] }
    if {[dict get $r Dyn] <= 0} { error "no dynamic power in $what" }
    return $r
}
# returns {matched_nets all_nets power_dict report_text}
proc power_of {dcp saif strip} {
    global ana_ns tj_c
    open_checkpoint $dcp
    create_clock -period $ana_ns -name clk [get_ports clk]
    catch {set_operating_conditions -junction_temp $tj_c}
    reset_switching_activity -all
    read_saif -strip_path $strip $saif
    set txt [report_power -return_string]
    close_design
    if {![regexp {Design Nets Matched\s*\|\s*[0-9.<]+%\s*\((\d+)/(\d+)\)} $txt -> a b] || $b == 0} {
        error "no 'Design Nets Matched' counts in the power report for $saif"
    }
    return [list $a $b [scaled $txt $saif] $txt]
}

# name, size and mtime of a file, to tie power results to the SAIF they came from
proc stamp {f} { return [list [file tail $f] [file size $f] [file mtime $f]] }

# all power windows of one design: cell delays and zero delay for every image, and the compression reference
proc power_design {d} {
    global IN SO imgs SAIF P ELP MATCHED STAMP
    lassign $d name impl tbmod mems
    set dcp $IN/impl_${impl}.dcp
    foreach kind {sdf zd6} {
        foreach img $imgs {
            set t_start [clock seconds]
            set STAMP($name,$kind,$img) [stamp $SAIF($name,$kind,$img)]
            lassign [power_of $dcp $SAIF($name,$kind,$img) $tbmod/dut] a b r txt
            set MATCHED($name,$kind,$img) [list $a $b]
            set ELP($name,$kind,$img) [expr {[clock seconds] - $t_start}]
            set fh [open $SO/${name}_${kind}_img${img}_power.rpt w]; puts $fh $txt; close $fh
            set P($name,$kind,$img) $r
            puts [format "== power %s %s img%s: matched nets %d/%d (%.2f%%)  dyn %.2f mW  (%d s)" $name $kind $img \
                $a $b [expr {100.0 * $a / $b}] [dict get $r Dyn] $ELP($name,$kind,$img)]
            if {$a != $b} { error "$name $kind img$img: only $a of $b nets matched, power not usable" }
        }
    }
    # zero-delay 0.6 ns SAIF of the older run (reference for the compression check)
    set z $IN/old/${name}_sc0.saif
    if {![file exists $z]} { error "missing $z" }
    set t_start [clock seconds]
    set STAMP($name,sc0,0) [stamp $z]
    lassign [power_of $dcp $z $tbmod/dut] a b r txt
    set MATCHED($name,sc0,0) [list $a $b]
    set ELP($name,sc0,0) [expr {[clock seconds] - $t_start}]
    set P($name,zd06,0) $r
    puts [format "== power %s sc0 (0.6 ns zero delay): matched nets %d/%d  dyn %.2f mW" $name $a $b [dict get $r Dyn]]
    if {$a != $b} { error "$name sc0: only $a of $b nets matched, compression check not usable" }
}

# the previous gated run: power_<design>.txt, compared with its report files. Fills P(..,old_sdf|old_zd6,..) and WCO
proc load_old {name} {
    global OLD imgs P WCO comps
    set f $OLD/power_${name}.txt
    if {![file exists $f]} { error "missing $f" }
    foreach line [split [string trim [read_file $f]] "\n"] {
        if {[string match "#*" $line] || [string trim $line] eq ""} { continue }     ;# comment lines are no Tcl lists
        if {[lindex $line 0] ne "window" || [lindex $line 1] eq "sc0"} { continue }
        lassign $line -> kind img
        set r [lrange $line 3 end]
        set rpt $OLD/${name}_${kind}_img${img}_power.rpt
        if {![file exists $rpt]} { error "missing $rpt" }
        set chk [scaled [read_file $rpt] $rpt]
        foreach k $comps {
            if {abs([dict get $chk $k] - [dict get $r mW $k]) > 1e-6} { error "$f and $rpt do not agree ($k)" }
        }
        set P($name,old_$kind,$img) [dict get $r mW]
        if {$kind eq "sdf"} { set WCO($name,$img) [dict get $r cycles] }
    }
    foreach img $imgs { foreach kind {sdf zd6} {
        if {![info exists P($name,old_$kind,$img)]} { error "$f: no window $kind img$img" }
    } }
}

# ---- power results between processes: power_<design>.txt, one Tcl list per line
# {kind img file} of every power window of a design
proc windows_of {name} {
    global IN SAIF imgs
    set w {}
    foreach kind {sdf zd6} { foreach img $imgs { lappend w [list $kind $img $SAIF($name,$kind,$img)] } }
    lappend w [list sc0 0 $IN/old/${name}_sc0.saif]
    return $w
}
# the compression reference is stored in P as zd06
proc pkey {name kind img} { return $name,[expr {$kind eq "sc0" ? "zd06" : $kind}],$img }

proc write_power {name} {
    global SO P WC ELP MATCHED STAMP
    set out {}
    foreach w [windows_of $name] {
        lassign $w kind img f
        if {[stamp $f] ne $STAMP($name,$kind,$img)} { error "$f changed during the power analysis" }
        lappend out [list window $kind $img cycles [expr {$kind eq "sc0" ? "-" : $WC($name,$img)}] \
            matched $MATCHED($name,$kind,$img) seconds $ELP($name,$kind,$img) \
            saif $STAMP($name,$kind,$img) mW $P([pkey $name $kind $img])]
    }
    set f $SO/power_${name}.txt
    set fh [open $f.tmp w]
    puts $fh "# written by scripts/signoff_nn24_sdf.tcl for $name; VIVADO REPORT power in mW, scaled to 100 MHz"
    puts $fh "# matched = {matched nets, all nets}; saif = {name, size in bytes, mtime}"
    puts $fh [list design $name]
    foreach line $out { puts $fh $line }
    puts $fh [list end [llength $out]]
    close $fh
    file rename -force $f.tmp $f
    return $f
}

proc read_power {name} {
    global SO P WC ELP comps
    set f $SO/power_${name}.txt
    if {![file exists $f]} { error "missing $f (run -tclargs power $name first)" }
    array set got {}
    set design ""; set end ""
    foreach line [split [string trim [read_file $f]] "\n"] {
        if {[string match "#*" $line]} { continue }
        switch -- [lindex $line 0] {
            design  { set design [lindex $line 1] }
            end     { set end [lindex $line 1] }
            window  { set got([lindex $line 1],[lindex $line 2]) [lrange $line 3 end] }
            default { error "$f: line not understood: $line" }
        }
    }
    set need [windows_of $name]
    if {$design ne $name || $end ne [llength $need] || [array size got] != [llength $need]} {
        error "$f is incomplete or belongs to another design"
    }
    foreach w $need {
        lassign $w kind img saif
        set what "$f, window $kind img$img"
        if {![info exists got($kind,$img)]} { error "$what: missing" }
        set r $got($kind,$img)
        if {![file exists $saif]} { error "$what: $saif does not exist" }
        if {[dict get $r saif] ne [stamp $saif]} { error "$what: made from another SAIF than the current $saif" }
        if {$kind ne "sc0" && [dict get $r cycles] != $WC($name,$img)} { error "$what: other window cycles than sim.log" }
        lassign [dict get $r matched] a b
        if {![string is integer -strict $a] || $a <= 0 || $a != $b} { error "$what: nets matched $a of $b" }
        foreach k $comps {
            if {![string is double -strict [dict get $r mW $k]]} { error "$what: no value for $k" }
        }
        set P([pkey $name $kind $img]) [dict get $r mW]
        set ELP($name,$kind,$img) [dict get $r seconds]
    }
    puts "== power results read: $f ([llength $need] windows, all SAIF files unchanged)"
}

array set P {}; array set MATCHED {}; array set STAMP {}; array set WCO {}
if {$mode eq "power"} {
    file delete -force $SO/power_${pdesign}.txt
    power_design [lindex $designs [lsearch -exact -index 0 $designs $pdesign]]
    puts "POWER: DONE $pdesign -> [write_power $pdesign] (tables: -tclargs summary)"
    return
}
foreach d $designs {
    if {$mode eq "summary"} {
        read_power [lindex $d 0]
    } else {
        power_design $d
        puts "== power results written: [write_power [lindex $d 0]]"
    }
    load_old [lindex $d 0]
}

# --------------------------------------------------------------------------- summary
proc g {name kind img k} { return [dict get $::P($name,$kind,$img) $k] }
proc mean {name kind k} {
    set s 0.0
    foreach img $::imgs { set s [expr {$s + [g $name $kind $img $k]}] }
    return [expr {$s / [llength $::imgs]}]
}
proc pct {new old} { if {$old == 0} { return "      -" }; return [format "%+6.1f%%" [expr {100.0 * ($new - $old) / $old}]] }
# is a difference smaller than one step of the power report?
proc step_note {diff step} { return [expr {abs($diff) < $step - 1e-6 ? "below one step" : "one step or more"}] }
# energy in nJ; cyc = name of the cycle array (WC new, WCO old)
proc energy {name kind img cyc} {
    upvar #0 $cyc c
    return [expr {[g $name $kind $img Dyn] * $c($name,$img) * $::ref_ns / 1000.0}]
}
proc emean {name kind cyc} {
    set s 0.0
    foreach img $::imgs { set s [expr {$s + [energy $name $kind $img $cyc]}] }
    return [expr {$s / [llength $::imgs]}]
}

# dynamic power and energy per image, fbase against s24base
proc table_pe {kind cyc} {
    global imgs
    upvar #0 $cyc c
    set fmt "   %-5s | %8s %8s %8s | %6s %6s | %8s %8s %8s"
    puts [format $fmt img fbase_P s24_P dP fb_cyc s24cyc fbase_E s24_E dE]
    foreach img $imgs {
        set pf [g fbase $kind $img Dyn]; set ps [g s24base $kind $img Dyn]
        set ef [energy fbase $kind $img $cyc]; set es [energy s24base $kind $img $cyc]
        puts [format $fmt img$img [format %.2f $pf] [format %.2f $ps] [pct $ps $pf] $c(fbase,$img) $c(s24base,$img) \
            [format %.2f $ef] [format %.2f $es] [pct $es $ef]]
    }
    set pf [mean fbase $kind Dyn]; set ps [mean s24base $kind Dyn]
    set ef [emean fbase $kind $cyc]; set es [emean s24base $kind $cyc]
    puts [format $fmt mean [format %.2f $pf] [format %.2f $ps] [pct $ps $pf] "" "" [format %.2f $ef] [format %.2f $es] [pct $es $ef]]
}

# no table with energies from different window lengths
foreach d $designs { foreach img $imgs {
    set n [lindex $d 0]
    if {$WC($n,$img) != $WCEXP($n) || $WCO($n,$img) != $WCEXP($n)} {
        error "$n img$img: window cycles old $WCO($n,$img), new $WC($n,$img), expected $WCEXP($n)"
    }
} }

puts ""
puts "================ FC layer, post-route simulation with cell delays, gated ================"
puts "Power is a VIVADO REPORT value (report_power) scaled to 100 MHz, in mW; energy is COMPUTED (P x cycles x 10 ns), in nJ."
puts "NEW = [file tail $SO]. OLD = previous gated run ($OLD): cell delays, but lost wire delays and wrong CARRY4 behaviour."
puts "One step of the power report is 1 mW at the 0.6 ns analysis clock = [format %.2f $scale] mW here."
puts "Simulations: all bit-exact at 6.0 ns (img0..4) and s24base img0 also at 5.0 ns; every run with cell delays passed the gate."
puts "Setup and hold come from static timing. Limits of the simulation: section G of every gate_report.txt."
puts ""
puts "S1. NEW: dynamic power and energy per inference, 2:4 against dense"
table_pe sdf WC
puts ""
puts "S2. OLD: the same"
table_pe old_sdf WCO
puts "   2:4 against dense, mean energy: old [string trim [pct [emean s24base old_sdf WCO] [emean fbase old_sdf WCO]]], new [string trim [pct [emean s24base sdf WC] [emean fbase sdf WC]]]"
puts ""
puts "S3. Mean dynamic power over img0..4 by component (mW), old against new. A step belongs to one report; means can be finer"
puts [format "   %-8s %-8s %8s %8s %8s %8s  %s" design part old new diff "diff%" "against one step ([format %.2f $scale] mW)"]
foreach d $designs {
    set name [lindex $d 0]
    foreach k $comps {
        set o [mean $name old_sdf $k]; set w [mean $name sdf $k]; set x [expr {$w - $o}]
        puts [format "   %-8s %-8s %8.2f %8.2f %+8.2f %8s  %s" $name $k $o $w $x [pct $w $o] [step_note $x $scale]]
    }
}
puts ""
puts "S4. Glitch power = with cell delays - zero delay, mean of img0..4 (mW)"
puts [format "   %-8s %-8s %8s %8s %8s %8s | %8s %8s %8s %8s | %8s  %s" design part "old SDF" "old zero" "glitch" "of zero" \
    "new SDF" "new zero" "glitch" "of zero" "change" "against one step"]
foreach d $designs {
    set name [lindex $d 0]
    foreach k $comps {
        set os [mean $name old_sdf $k]; set oz [mean $name old_zd6 $k]
        set s  [mean $name sdf $k];     set z  [mean $name zd6 $k]
        set x  [expr {($s - $z) - ($os - $oz)}]
        puts [format "   %-8s %-8s %8.2f %8.2f %+8.2f %8s | %8.2f %8.2f %+8.2f %8s | %+8.2f  %s" $name $k \
            $os $oz [expr {$os - $oz}] [pct $os $oz] $s $z [expr {$s - $z}] [pct $s $z] $x [step_note $x $scale]]
    }
}
puts ""
puts "S5. Compression self-check, zero delay, img0 dynamic power (within about 0.1 mW = the 10x compression is valid)"
puts [format "   %-8s  %12s  %14s  %8s" design "0.6ns sim" "6ns sim /10" diff]
foreach d $designs {
    set name [lindex $d 0]
    set a [g $name zd06 0 Dyn]; set b [g $name zd6 0 Dyn]
    puts [format "   %-8s  %12.2f  %14.2f  %+8.2f" $name $a $b [expr {$b - $a}]]
}
puts ""
puts "S6. Toggles in the SAIF window (SIMULATION; sum of TC over the nets of dut without unconnected outputs), old against new"
puts "    changed = nets with another toggle count; glitch o / n = toggles above the zero-delay run of the same image"
puts [py [nat $GATE] toggles --old [nat $OLD] --new [nat $SO]]
puts ""
puts "S7. Energy per inference (nJ), old against new, and one report step as energy ([format %.2f $scale] mW x cycles x 10 ns)"
puts [format "   %-8s %-5s %9s %9s %9s %8s %9s  %s" design img old new diff "diff%" "one step" "difference"]
foreach d $designs {
    set name [lindex $d 0]
    set sum 0.0
    foreach img $imgs {
        set o [energy $name old_sdf $img WCO]; set w [energy $name sdf $img WC]
        set st [expr {$scale * $WC($name,$img) * $ref_ns / 1000.0}]
        set sum [expr {$sum + $st}]
        puts [format "   %-8s %-5s %9.2f %9.2f %+9.2f %8s %9.2f  %s" $name img$img $o $w [expr {$w - $o}] [pct $w $o] $st [step_note [expr {$w - $o}] $st]]
    }
    set o [emean $name old_sdf WCO]; set w [emean $name sdf WC]; set st [expr {$sum / [llength $imgs]}]
    puts [format "   %-8s %-5s %9.2f %9.2f %+9.2f %8s %9.2f  %s" $name mean $o $w [expr {$w - $o}] [pct $w $o] $st [step_note [expr {$w - $o}] $st]]
}
puts ""
# "-" = not available (simulations of an earlier process)
proc table_sec {arr} {
    upvar #0 $arr el
    set sum 0
    foreach t [lsort [array names el]] {
        puts [format "   %-28s %5s" $t $el($t)]
        set sum [expr {$sum eq "-" || $el($t) eq "-" ? "-" : $sum + $el($t)}]
    }
    puts [format "   %-28s %5s" total $sum]
}
puts "Elapsed seconds per simulation (compile, elaborate, simulate, gate):"
table_sec ELS
puts "Elapsed seconds per power analysis:"
table_sec ELP
puts "Reports: $SO/*_power.rpt, gate reports: $SO/sim_*_sdf_*/gate_report.txt"
puts "SIGNOFF_SDF: DONE"
