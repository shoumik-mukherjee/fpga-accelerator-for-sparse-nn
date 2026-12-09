# MATCHED-CLOCK COPY of scripts/synth_nn24.tcl (made 2026-12-09; the original is unchanged). Differences:
#   * every FC core is built inside scripts/fc_bufg_wrap.v (one BUFG on clk inside the out-of-context design), same
#     generics, part, 6 ns constraint, strategy and flatten_hierarchy as the original; no HD.CLK_SRC (as before)
#   * netlists / SDF written with -rename_top accel_top / accel24_top, so the unchanged tb_nn.v / tb_nn24.v simulate them
#   * outputs in build/fc_mc/ (vivado_nn24/ is only read: the test data cnn/img0..4 and mem24/)
#   Usage: vivado -mode batch -nojournal -log build/fc_mc/<name>.log -source scripts/synth_nn24_mc.tcl [-tclargs ...]
# scripts/synth_nn24.tcl -- Phase 3 Step 3b: build + simulate the 4 designs on the SAME 2:4-pruned network
#   pbase    accel_top   GATE_EN=0 ADDR_W=10  dense, zeros stored        (the "always-on" reference)
#   pgated   accel_top   GATE_EN=1 ADDR_W=10  dense + Phase-2 zero gating
#   s24base  accel24_top GATE_EN=0 ADDR_W=9   2:4 compressed weights, per-lane activation BRAMs
#   s24gated accel24_top GATE_EN=1 ADDR_W=9   2:4 + zero gating (activation zeros)
# ADDR_W 10 (dense) and 9 (2:4 beats) hold the same network size (1024 dense positions).
# Data: python/gen_24.py -> vivado_nn24/mem24/a<sp>/  (generated automatically if missing).
# Usage (project root):  vivado -mode batch -source scripts/synth_nn24.tcl [-tclargs force] [-tclargs cnn]
# Then:                  vivado -mode batch -source scripts/power_nn24.tcl [-tclargs cnn]
# cnn: real MNIST CNN FC layer from python/cnn_24.py (vivado_nn24/cnn/img0..4, LEN 400), reusing the
#      routed designs; adds "fbase" = the UNPRUNED network on the dense always-on design.
# Same method as synth_nn.tcl: OOC impl @ 6 ns, zero-delay routed-netlist sim @ 0.6 ns, SAIF over the
# compute window only, escaped SAIF names repaired (100 % annotation).
set part        xc7a35tcpg236-1
set out_dir     build/fc_mc
set len         512                       ;# dense length per lane (2:4 runs len/2 beats)
set period_ns   6.0
set sim_period_ns 0.6
set ref_ns      10.0
set scale       [expr {$sim_period_ns / $ref_ns}]
set rst_cyc     [expr {max(30, int(ceil(120.0 / $sim_period_ns)))}]
set sparsities  {0 25 50 75 90}           ;# activation sparsity, %
#               name     top         gate addr_w tb       mem files                         ports that must exist
set variants {
    {pbase    accel_top   0 10 tb_nn   {w.mem d.mem exp.mem}                {skip_flat ld_data_d done length}}
    {pgated   accel_top   1 10 tb_nn   {w.mem d.mem exp.mem}                {skip_flat ld_data_d done length}}
    {s24base  accel24_top 0  9 tb_nn24 {w24.mem idx24.mem d.mem exp24.mem}  {skip_flat ld_data_idx done length}}
    {s24gated accel24_top 1  9 tb_nn24 {w24.mem idx24.mem d.mem exp24.mem}  {skip_flat ld_data_idx done length}}
}

set force_impl 0
set cnn_mode 0
if {[info exists argv]} { foreach a $argv { if {$a eq "force"} { set force_impl 1 }; if {$a eq "cnn"} { set cnn_mode 1 } } }
set cfg_name flow_nn24.cfg
if {$cnn_mode} {
    set len        400
    set sparsities {c0 c1 c2 c3 c4}           ;# test images img0..img4
    set cfg_name   flow_nn24_cnn.cfg
    set variants [linsert $variants 1 \
        {fbase    accel_top   0 10 tb_nn   {wfull.mem:w.mem dfull.mem:d.mem expfull.mem:exp.mem} {skip_flat ld_data_d done length} pbase}]
}
# data directory of one sweep point
proc ptdir {sp} {
    global OUT cnn_mode
    global DATA
    if {$cnn_mode} { return $DATA/cnn/img[string range $sp 1 end] }
    return $DATA/mem24/a$sp
}

set root [file normalize [pwd]]
for {set i 0} {$i < 5 && ![file exists $root/rtl_nn/accel24_top.v]} {incr i} { set root [file dirname $root] }
if {![file exists $root/rtl_nn/accel24_top.v]} { error "project root not found from [pwd] (needs rtl_nn/accel24_top.v)" }
cd $root

set is_win [expr {$::tcl_platform(platform) eq "windows"}]
set OUT [file normalize $root/$out_dir]
set DATA [file normalize $root/vivado_nn24]   ;# test data, read only
file mkdir $OUT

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

proc slack {type} {
    set p [get_timing_paths -delay_type $type -max_paths 1]
    if {[llength $p] == 0} { return 999.0 }
    return [get_property SLACK $p]
}

set fh [open $OUT/$cfg_name w]
puts $fh "set period_ns $sim_period_ns"
puts $fh "set impl_period_ns $period_ns"
puts $fh "set ref_ns $ref_ns"
puts $fh "set scale [format %.6f $scale]"
puts $fh "set sparsities {$sparsities}"
puts $fh "set len $len"
puts $fh "set variants {[join [lmap v $variants {lindex $v 0}] { }]}"
puts $fh "set impl_of {[join [lmap v $variants {list [lindex $v 0] [expr {[lindex $v 7] eq {} ? [lindex $v 0] : [lindex $v 7]}]}] { }]}"
close $fh

# test data (same pruned network for all 4 designs)
if {$cnn_mode} {
    if {![file exists $DATA/cnn/img4/expfull.mem]} { error "missing $DATA/cnn/img4 -- run python/cnn_24.py first" }
} elseif {![file exists $DATA/mem24/a90/exp24.mem]} {
    puts "== generating test data: python python/gen_24.py $OUT/mem24"
    exec python [file join $root python gen_24.py] [file join $OUT mem24]
}

set RUNTPL {
puts "RUNTCL: start"
run @OPEN@ ns
set __all {}
foreach p {/* * /*/* */*} { if {![catch {get_scopes $p} s]} { foreach x $s { lappend __all $x } } }
catch {foreach x [get_scopes -r *] { lappend __all $x }}
set __all [lsort -unique $__all]
foreach x $__all { puts "RUNTCL: scope $x" }
set __dut ""
foreach x $__all { if {[string match -nocase {*dut} $x]} { set __dut $x; break } }
if {$__dut eq ""} { puts "RUNTCL: ERROR no dut scope"; quit }
current_scope $__dut
set __objs {}
catch {set __objs [get_objects -r *]}
puts "RUNTCL: objects=[llength $__objs]"
if {[llength $__objs] == 0} { puts "RUNTCL: ERROR no objects"; quit }
set __done_obj ""
foreach o $__objs { if {[string equal -nocase "$__dut/done" $o]} { set __done_obj $o; break } }
if {$__done_obj eq ""} { foreach o $__objs { if {[string match -nocase {*/done} $o]} { set __done_obj $o; break } } }
puts "RUNTCL: done_obj=$__done_obj"
if {$__done_obj eq ""} { puts "RUNTCL: ERROR no done object; sample objs: [lrange $__objs 0 12]"; quit }
open_saif "@SAIF@"
log_saif $__objs
set __n 0
while {$__n < @MAXN@} {
    run @STEP@ ns
    incr __n
    if {[catch {get_value $__done_obj} __v]} { puts "RUNTCL: ERROR get_value $__done_obj: $__v"; quit }
    if {[string trim $__v] eq "1"} break
}
puts "RUNTCL: window_cycles=$__n"
close_saif
run 300 ns
puts "RUNTCL: done"
quit
}

proc sim_nn {name sp net tbmod mems} {
    global is_win OUT period_ns sim_period_ns rst_cyc len root RUNTPL
    set sdir [file normalize $OUT/sim_${name}/s$sp]
    file delete -force $sdir
    file mkdir $sdir

    set src [ptdir $sp]
    foreach f $mems {
        lassign [split $f :] fs fd
        if {$fd eq ""} { set fd $fs }
        if {![file exists $src/$fs]} { return [list 0 "missing $src/$fs"] }
        file copy -force $src/$fs $sdir/$fd
    }

    set tb   [file normalize $root/tb/${tbmod}.v]
    set glbl [file normalize [file join $::env(XILINX_VIVADO) data verilog src glbl.v]]
    set saif [file normalize $OUT/${name}_s${sp}.saif]
    file delete -force $saif

    set pps [expr {int(round($sim_period_ns * 1000))}]

    set fh [open $sdir/run.tcl w]
    # SAIF window opens just before go (reset + BRAM load excluded), as in Phase 2: (RST_CYC + LEN + 2) cycles
    puts $fh [string map [list @OPEN@ [format %.3f [expr {($rst_cyc + $len + 2) * $sim_period_ns}]] \
                               @STEP@ [format %.3f $sim_period_ns] @SAIF@ $saif \
                               @MAXN@ [expr {$len + 400}]] $RUNTPL]
    close $fh

    set nullin [expr {$is_win ? "nul" : "/dev/null"}]
    set steps [list \
      [list 11 "\"[tool_path xvlog]\" \"[nat $net]\" \"[nat $tb]\" \"[nat $glbl]\" < $nullin"] \
      [list 12 "\"[tool_path xelab]\" -debug typical -L unisims_ver -L secureip -generic_top \"PERIOD_PS=$pps\" -generic_top \"LEN=$len\" -generic_top \"RST_CYC=$rst_cyc\" $tbmod glbl -s snap < $nullin"] \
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
        set t [read_file $log]
        puts "---- $name s$sp FAILED; log tail ----"
        puts [join [lrange [split $t "\n"] end-30 end] "\n"]
        return [list 0 "sim failed (see $log)"]
    }

    set t [read_file $sdir/xsim_run.log]
    if {![regexp {NN_RESULT: len=(\d+) errs=(\d+) skip_total=(\d+) run_cycles=(\d+) period_ps=(\d+) done=(\d)} $t -> l e st rc pp dn]} {
        if {$sp == 0} {
            puts "---- $name s$sp: no NN_RESULT; xsim_run.log tail ----"
            puts [join [lrange [split $t "\n"] end-25 end] "\n"]
        }
        return [list 0 "no NN_RESULT in $sdir/xsim_run.log"]
    }

    set wc "?"
    regexp {window_cycles=(\d+)} $t -> wc
    set msg "errs=$e skip_total=$st run_cycles=$rc window_cycles=$wc done=$dn"
    set fh [open $OUT/${name}_a${sp}_cycles.txt w]; puts $fh "run_cycles=$rc window_cycles=$wc beats=$l"; close $fh

    if {$e != 0 || $dn != 1 || $pp != $pps} { return [list 0 "scoreboard FAILED: $msg"] }
    if {![file exists $saif]} { return [list 0 "SAIF not written"] }

    set fh [open $saif r]; fconfigure $fh -translation binary; set s [read $fh]; close $fh
    set n_fix [regsub -all {(INSTANCE\s+[^\s\\]+)\\\([^)]*\)} $s {\1} s]
    # xsim double-escapes nets with [ ] / . in their names (\\name\  and \\name\ \[i\]); read_saif
    # cannot match those (Phase 2: only 71-73 % annotated). Same repair as scripts/fix_saif.py.
    set n_esc [regsub -all {\(\\\\(\S+?)\\ (\\\[[0-9]+\\\])?(\s+\(T0 )} $s {(\1\2\3} s]
    if {$n_fix > 0 || $n_esc > 0} { set fh [open $saif w]; fconfigure $fh -translation binary; puts -nonewline $fh $s; close $fh }

    append msg " | SAIF nets=[regexp -all {\(T0 } $s] sanitized=$n_fix escaped-names-fixed=$n_esc"
    return [list 1 $msg]
}

proc do_variant {name top g addr_w tbmod mems ports isrc} {
    global part OUT root period_ns force_impl sparsities

    set impl $OUT/impl_${isrc}.dcp
    set rebuild [expr {$isrc eq $name && ($force_impl || ![file exists $impl])}]
    if {$isrc ne $name && ![file exists $impl]} { error "$name reuses $impl, which does not exist (build $isrc first)" }
    set fnet [file normalize $OUT/${name}_funcsim.v]

    if {$rebuild} {
        puts "== \[$name\] synth $top GATE_EN=$g ADDR_W=$addr_w"
        synth_design -top [expr {$top eq "accel_top" ? "fc_bufg_wrap_d" : "fc_bufg_wrap_24"}] -part $part -mode out_of_context -flatten_hierarchy full \
                     -generic GATE_EN=$g -generic ADDR_W=$addr_w
        create_clock -period $period_ns -name clk [get_ports clk]
        write_checkpoint -force $OUT/synth_${name}.dcp

        puts "== \[$name\] opt/place/route @ ${period_ns} ns"
        opt_design; place_design; route_design
        write_checkpoint -force $impl
    } else {
        puts "== \[$name\] reusing $impl"
        open_checkpoint $impl
    }

    set cp [get_property PERIOD [get_clocks clk]]
    if {abs($cp - $period_ns) > 1e-6} { error "$name: checkpoint clock $cp ns != configured $period_ns ns (rerun with force)" }

    foreach pn $ports {
        if {[llength [get_ports -quiet $pn]] == 0} { error "$name: port '$pn' missing: wrong top loaded (expected $top from rtl_nn/)" }
    }

    report_utilization    -file $OUT/${name}_util.rpt
    report_timing_summary -file $OUT/${name}_timing.rpt

    set wns [slack max]; set whs [slack min]
    set cnt {}
    foreach {lbl flt} {LUT {REF_NAME =~ LUT*} FF {REF_NAME =~ FD*} DSP {REF_NAME == DSP48E1} BRAM {REF_NAME =~ RAMB*}} {
        lappend cnt "$lbl=[llength [get_cells -quiet -hier -filter $flt]]"
    }
    puts "   $cnt  WNS=$wns WHS=$whs"

    set fh [open $OUT/${name}_summary.txt w]; puts $fh "$name $top GATE_EN=$g ADDR_W=$addr_w $cnt WNS=$wns WHS=$whs period=$period_ns"; close $fh

    if {$wns < 0} { error "$name: WNS $wns < 0 at ${period_ns} ns; raise period_ns and rerun with force" }

    file delete -force $fnet
    write_verilog -mode funcsim -rename_top $top -force $fnet
    close_design

    if {![file exists $fnet]} { error "netlist not written: $fnet" }

    set fails {}
    foreach sp $sparsities {
        puts "== \[$name\] sim sparsity ${sp}%"
        lassign [sim_nn $name $sp $fnet $tbmod $mems] ok msg
        puts "   [format %4s $sp]  [expr {$ok ? {OK  } : {FAIL}}]  $msg"
        if {!$ok} { lappend fails "$name s$sp: $msg" }
    }
    return $fails
}

foreach f [glob $root/rtl_nn/*.v] { puts "rtl: $f"; read_verilog $f }
read_verilog $root/scripts/fc_bufg_wrap.v

set all_fails {}
foreach v $variants {
    lassign $v name top g addr_w tbmod mems ports isrc
    if {$isrc eq ""} { set isrc $name }
    set rc [catch { set all_fails [concat $all_fails [do_variant $name $top $g $addr_w $tbmod $mems $ports $isrc]] } msg]
    cd $root
    if {$rc} { puts "ERROR: $msg"; error $msg }
}

if {[llength $all_fails]} {
    foreach f $all_fails { puts "   - $f" }
    error "[llength $all_fails] run(s) failed"
}

puts "== done. Next: vivado -mode batch -source scripts/power_nn24.tcl"