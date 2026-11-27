# scripts/demo_gui.tcl -- Vivado-simulator GUI demo: dense core vs 2:4 core, side by side, on the real mix20 CNN.
#
# Launch (project root, PowerShell):
#   vivado -mode batch -nojournal -nolog -source scripts/demo_gui.tcl
#
# What it runs: tb/tb_stagec_cores.v (unchanged; the regression test "stagec_cores") with NIMG=1, i.e. board image 0:
#   conv1 of both models on the dense core (676 + 676 jobs of 9 beats), then conv2 for 100 positions:
#   dense model on the dense core (2 jobs of 72 beats per position) and 2:4 model on the 2:4 core (2 jobs of
#   36 beats). Every accumulator of every job is compared with the Python dumps (vivado_nn24/stagec/board).
#   Ends with "STAGEC_CORES_RESULT: images=1 ... errs=0 PASS" in the Tcl console.
# Note: each core gets ITS model's conv2 input (the conv1 output of that model), same image, same position.
#
# How it works: this file runs twice.
#   1. In Vivado batch: stages the .mem files (image 0 only) into build/demo_gui/, compiles with xvlog/xelab
#      (-debug typical), then opens the simulator GUI on the snapshot with this same file as -tclbatch.
#   2. Inside the simulator GUI (env DEMO_GUI_WAVE=1): builds the waveform groups, steps the simulation to the
#      first conv2 dense job and the 2:4 job after it, runs to the end, places 4 markers, zooms in on the two jobs.
# Needs: board/mem/{wd,w24,idx24,sc_wd,sc_w24,sc_idx24}.mem and vivado_nn24/stagec/board/ (python/cnn_24.py
#   --task mix20 --stagec, same files as the regression test).

set T /tb_stagec_cores

if {![info exists ::env(DEMO_GUI_WAVE)]} {
    # ------------------------------------------------------------------ stage 1: prepare, compile, open the GUI
    set root [file normalize [file join [file dirname [info script]] ..]]
    set dir  [file join $root build demo_gui]
    set self [file normalize [info script]]
    if {![info exists ::env(XILINX_VIVADO)]} { error "XILINX_VIVADO not set: run this from vivado -mode batch" }
    set bin  [file join $::env(XILINX_VIVADO) bin]
    set gold [file join $root vivado_nn24 stagec board]
    set mem  [file join $root board mem]
    file delete -force $dir
    file mkdir $dir
    foreach n {wd.mem w24.mem idx24.mem sc_wd.mem sc_w24.mem sc_idx24.mem} {
        if {![file exists $mem/$n]} { error "missing board/mem/$n (python/cnn_24.py --task mix20 --board)" }
        file copy -force $mem/$n $dir/$n
    }
    # golden dumps hold 20 images; NIMG=1 sizes the testbench arrays for image 0, so copy image 0 only
    foreach {src dst lines} {q0.mem q0.mem 784  dense/q1.mem q1_d.mem 1352  s24/q1.mem q1_s.mem 1352
                             dense/c1acc.mem c1_d.mem 5408  s24/c1acc.mem c1_s.mem 5408
                             dense/c2acc.mem c2_d.mem 1936  s24/c2acc.mem c2_s.mem 1936} {
        if {![file exists $gold/$src]} { error "missing vivado_nn24/stagec/board/$src (python/cnn_24.py --task mix20 --stagec)" }
        set fh [open $gold/$src r]; set l [lrange [split [read $fh] "\n"] 0 [expr {$lines - 1}]]; close $fh
        set fh [open $dir/$dst w]; puts $fh [join $l "\n"]; close $fh
    }
    set srcs [lsort [glob $root/rtl_nn/*.v]]
    lappend srcs $root/tb/tb_stagec_cores.v
    set fh [open $dir/compile.bat w]; fconfigure $fh -translation crlf
    puts $fh "@echo off"
    puts $fh "cd /d \"[file nativename $dir]\""
    puts $fh "call \"[file nativename $bin/xvlog.bat]\" [join [lmap s $srcs {format {"%s"} [file nativename $s]}] { }] > compile.log 2>&1"
    puts $fh "if errorlevel 1 exit /b 1"
    puts $fh "call \"[file nativename $bin/xelab.bat]\" -debug typical --timescale 1ns/1ps -generic_top \"NIMG=1\" tb_stagec_cores -s demo_snap >> compile.log 2>&1"
    puts $fh "if errorlevel 1 exit /b 2"
    puts $fh "exit /b 0"
    close $fh
    puts "DEMO: compiling rtl_nn/*.v + tb/tb_stagec_cores.v (NIMG=1) in $dir ..."
    if {[catch {exec cmd /c [file nativename $dir/compile.bat]} msg]} {
        set fh [open $dir/compile.log r]; set t [read $fh]; close $fh
        puts [join [lrange [split $t "\n"] end-25 end] "\n"]
        error "DEMO: compile failed, see $dir/compile.log"
    }
    puts "DEMO: compiled. Opening the simulator GUI (close it to end this command) ..."
    set ::env(DEMO_GUI_WAVE) 1
    set fh [open $dir/launch.bat w]; fconfigure $fh -translation crlf
    puts $fh "@echo off"
    puts $fh "cd /d \"[file nativename $dir]\""
    # paths given to xsim are read by its Tcl, which eats backslashes: hand it forward slashes only
    set self_fw [string map {\\ /} [file normalize $self]]
    puts $fh "call \"[file nativename $bin/xsim.bat]\" demo_snap -gui -tclbatch \"$self_fw\" -log xsim_demo.log"
    close $fh
    catch {exec cmd /c [file nativename $dir/launch.bat]} msg
    puts "DEMO: simulator closed. Log: $dir/xsim_demo.log"
    if {[file exists $dir/xsim_demo.log]} {
        set fh [open $dir/xsim_demo.log r]; set t [read $fh]; close $fh
        foreach l [split $t "\n"] { if {[regexp {STAGEC_CORES_(RESULT|CYCLES|JOBS)|DEMO_(MARK|ZOOM|WARN|INFO)} $l]} { puts $l } }
    }
    return
}

# ---------------------------------------------------------------------- stage 2: inside the simulator GUI
proc grp {name {parent ""}} {
    if {$parent ne "" && ![catch {add_wave_group -into $parent $name} g]} { return $g }
    if {![catch {add_wave_group $name} g]} { return $g }
    puts "DEMO_WARN: add_wave_group failed for '$name'; using a divider"; catch {add_wave_divider $name}; return ""
}
# ---- signal names. Every path is checked with get_objects before add_wave / get_value; a missing one prints
# DEMO_WARN and is skipped (a failed add_wave counts as a Tcl error in the GUI: the first real run had 100 of them).
# The top scope and its objects are looked up at run time (get_scopes / current_scope / get_objects -r *, as the
# sign-off flow does), so the script does not depend on how this xsim spells the top or the generate scopes.
# Paths below are relative to the testbench top; generate scopes g_pe[0..7] are written in braces or with \[ \].
proc esc {p} { return [string map {[ \\[ ] \\]} $p] }
proc norm {p} { return [string tolower [string map [list "\\" "" "." "/"] [string trim $p "/ "]]] }
# get_objects / get_scopes without warnings or errors (falls back if -quiet is not accepted)
proc q_objects {args} {
    if {![catch {get_objects -quiet {*}$args} r]} { return $r }
    if {![catch {get_objects {*}$args} r]} { return $r }
    return {}
}
proc q_scopes {args} {
    if {![catch {get_scopes -quiet {*}$args} r]} { return $r }
    if {![catch {get_scopes {*}$args} r]} { return $r }
    return {}
}
set ::scopes {}
foreach pat {/* * /*/*} { lappend ::scopes {*}[q_scopes $pat] }
lappend ::scopes {*}[q_scopes -r *]
set ::scopes [lsort -unique $::scopes]
set ::top ""
foreach s [lsort -command {apply {{a b} {expr {[string length $a] - [string length $b]}}}} $::scopes] {
    if {[string match -nocase "tb_stagec_cores*" [lindex [split [string trim $s /] /] end]]} { set ::top $s; break }
}
if {$::top eq ""} { set ::top $T; puts "DEMO_WARN: top scope not found among [llength $::scopes] scopes ([lrange $::scopes 0 9]); using $T" }
set ::idx [dict create]
set ::cs0 [current_scope]
if {[catch {current_scope $::top} e]} { puts "DEMO_WARN: current_scope $::top failed: $e" } else {
    set ntop [norm $::top]
    foreach o [concat [q_objects *] [q_objects -r *]] {
        set k [norm $o]
        if {[string first "$ntop/" $k] == 0} { set k [string range $k [string length "$ntop/"] end] }
        if {![dict exists $::idx $k]} { dict set ::idx $k $o }
    }
}
catch {current_scope $::cs0}
puts "DEMO_INFO: current_scope at start '$::cs0', top '$::top', [llength $::scopes] scopes, [dict size $::idx] objects under the top"
set ::res [dict create]
# returns a name that get_objects accepts for <top>/<rel>, or "" if it does not exist
proc resolve {rel} {
    if {[dict exists $::res $rel]} { return [dict get $::res $rel] }
    set c {}
    foreach base [list $::top $::T] { lappend c "$base/$rel" [esc "$base/$rel"] }
    set k [norm $rel]
    if {[dict exists $::idx $k]} { set o [dict get $::idx $k]; lappend c $o [esc $o] }
    set hit ""
    foreach n $c { if {[llength [q_objects $n]] > 0} { set hit $n; break } }
    dict set ::res $rel $hit
    return $hit
}
set ::T $T
set ::nmiss 0; set ::nadd 0
proc w {g radix args} {
    foreach rel $args {
        set p [resolve $rel]
        if {$p eq ""} { incr ::nmiss; puts "DEMO_WARN: missing $::top/$rel (get_objects finds nothing): not added"; continue }
        set cmd [list add_wave]
        if {$g ne ""}     { lappend cmd -into $g }
        if {$radix ne ""} { lappend cmd -radix $radix }
        lappend cmd $p
        if {[catch $cmd e]} { incr ::nmiss; puts "DEMO_WARN: add_wave $p failed: $e" } else { incr ::nadd }
    }
}
proc val {rel} {
    set p [resolve $rel]
    if {$p eq ""} { error "missing $::top/$rel (get_objects finds nothing)" }
    return [get_value -radix unsigned $p]
}
if {[resolve clk] eq ""} {
    puts "DEMO_WARN: even clk is not found. Scopes: [lrange $::scopes 0 14]"
    puts "DEMO_WARN: objects under the top (first 15): [lrange [dict values $::idx] 0 14]"
}

set D0 {u_dense/u_pe/g_pe[0]/u_mac}
set S0 {u_s24/u_pe/g_pe[0]/u_mac}

set g [grp "1 Clock / reset"]
w $g "" clk rst

set g [grp "2 Control (job position, go / busy / done)"]
w $g unsigned y x p
w $g "" d_go d_busy d_done s_go s_busy s_done

set g [grp "3 Dense core (accel_top)"]
set gi [grp "inputs" $g]
w $gi unsigned d_bw d_len u_dense/u_stream/rd_addr_w
w $gi "" u_dense/pe_valid
w $gi dec $D0/data
set gw [grp "weights" $g]
w $gw dec $D0/weight
set ga [grp "accumulators (lane 0 = output channel 0)" $g]
w $ga dec $D0/prod $D0/acc
set go [grp "outputs (8 lanes = 8 output channels)" $g]
for {set i 0} {$i < 8} {incr i} { w $go dec "u_dense/u_pe/g_pe\[$i\]/u_mac/acc" }

set g [grp "4 2:4 core (accel24_top)"]
set gi [grp "inputs" $g]
w $gi unsigned s_bw s_len u_s24/u_stream/rd_addr_w u_s24/u_stream/grp1
w $gi "" u_s24/pe_valid
w $gi dec $S0/data
set gw [grp "kept weights + 2-bit index" $g]
w $gw dec $S0/weight
w $gw bin u_s24/u_stream/rd_data_idx
set ga [grp "accumulators (lane 0 = output channel 0)" $g]
w $ga dec $S0/prod $S0/acc
set go [grp "outputs (8 lanes = 8 output channels)" $g]
for {set i 0} {$i < 8} {incr i} { w $go dec "u_s24/u_pe/g_pe\[$i\]/u_mac/acc" }

set g [grp "5 Result check (testbench)"]
w $g dec got exp
w $g unsigned cyc jobs_c2d jobs_c2s values errs
puts "DEMO_INFO: $::nadd signals added, $::nmiss missing"

# ---- markers + zoom: first conv2 dense job and the 2:4 job right after it
# The testbench is fixed-sequence (tb_stagec_cores.v): conv1 = 676 pairs of 9-beat jobs on the dense core, then per
# conv2 position 72 patch loads (288 cycles), d_job(72 beats), one idle cycle, s_job(36 beats). So the first job with
# d_len == 72 is the first conv2 dense job, and the next s_go is the 2:4 job for the same position.
# Found by stepping the simulation and reading values with get_value (no add_condition: it failed in the first GUI run).
# Sampling at 2 ns past each 10 ns boundary: negedges (testbench drives go) are at 10n ns, posedges (done) at 10n+5 ns.
proc now_ns {} {
    set t [current_time]
    if {![regexp {([0-9.eE+-]+)\s*([a-z]*)} $t -> v u]} { error "cannot parse current_time '$t'" }
    set f [dict create fs 1e-6 ps 1e-3 ns 1.0 us 1e3 ms 1e6 s 1e9 {} 1.0]
    if {![dict exists $f $u]} { error "unknown time unit '$u' in current_time '$t'" }
    return [expr {round($v * [dict get $f $u])}]
}
# run in steps of $step until $test (a Tcl expression) is true; at most $max steps
proc step_until {step max test} {
    for {set i 0} {$i < $max} {incr i} {
        if {[uplevel #0 [list expr $test]]} { return 1 }
        run $step
    }
    return [uplevel #0 [list expr $test]]
}
set ::mk [dict create]
if {[catch {
    run 2 ns
    if {![step_until 2us 1000 {[val jobs_c1s] >= 672}]} { error "conv1 end not reached (jobs_c1s = [val jobs_c1s])" }
    if {![step_until 100ns 200 {[val d_len] == 72}]}    { error "no dense job with length 72 found" }
    # go was raised at the negedge [cyc] cycles before the last one (cyc = 1 one cycle after go, +1 per cycle)
    set tn [expr {[now_ns] - 2}]
    if {[val d_go] == 1} { set t0 $tn } else { set t0 [expr {$tn - 10 * [val cyc]}] }
    dict set ::mk d0 $t0
    if {![step_until 10ns 200 {[val d_done] == 1}]} { error "dense job done not seen" }
    dict set ::mk d1 [expr {[now_ns] - 7}]
    if {![step_until 10ns 50 {[val s_go] == 1}]}    { error "2:4 job go not seen" }
    dict set ::mk s0 [expr {[now_ns] - 2}]
    if {![step_until 10ns 100 {[val s_done] == 1}]} { error "2:4 job done not seen" }
    dict set ::mk s1 [expr {[now_ns] - 7}]
} err]} { puts "DEMO_WARN: marker search failed at [current_time]: $err" }
run all

set labels {d0 "dense job: go (72 beats)" d1 "dense job: done" s0 "2:4 job: go (36 beats)" s1 "2:4 job: done"}
foreach {k lab} $labels {
    if {![dict exists $::mk $k]} { puts "DEMO_MARK: $lab NOT FOUND"; continue }
    set t [dict get $::mk $k]
    if {[catch {add_wave_marker -name $lab $t ns} e1]} {
        if {[catch {add_wave_marker $t ns} e2]} {
            puts "DEMO_WARN: add_wave_marker failed for '$lab' at $t ns: with -name: $e1 | without -name: $e2"
        } else { puts "DEMO_WARN: add_wave_marker -name failed ($e1); placed an unnamed marker at $t ns" }
    }
    puts "DEMO_MARK: $lab at $t ns"
}
if {[dict exists $::mk d0] && [dict exists $::mk s1]} {
    set a [expr {[dict get $::mk d0] - 200}]; set b [expr {[dict get $::mk s1] + 200}]
    if {[catch {wave_zoom_range ${a}ns ${b}ns} e1]} {
        if {[catch {wave_zoom_range "$a ns" "$b ns"} e2]} {
            puts "DEMO_WARN: wave_zoom_range $a..$b ns failed: $e1 | $e2 (zoom by hand: View > Zoom, or drag between the markers)"
        } else { puts "DEMO_ZOOM: $a ns .. $b ns" }
    } else { puts "DEMO_ZOOM: $a ns .. $b ns" }
} else { puts "DEMO_WARN: no zoom: first dense conv2 job and/or its 2:4 job not found" }
puts "DEMO: done. Dense job = 72 beats on 8 lanes; 2:4 job = 36 beats (2 kept weights per 4) for the same output position."
puts "DEMO: the PASS line above (STAGEC_CORES_RESULT ... errs=0 PASS) means every accumulator matched the Python model."
