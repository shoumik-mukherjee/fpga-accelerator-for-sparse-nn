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
#   2. Inside the simulator GUI (env DEMO_GUI_WAVE=1): builds the waveform groups, arms conditions that find
#      the first conv2 dense job and the first conv2 2:4 job, runs to the end, places 4 markers, zooms in.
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
        foreach l [split $t "\n"] { if {[regexp {STAGEC_CORES_(RESULT|CYCLES|JOBS)|DEMO_MARK} $l]} { puts $l } }
    }
    return
}

# ---------------------------------------------------------------------- stage 2: inside the simulator GUI
proc grp {name {parent ""}} {
    if {$parent ne "" && ![catch {add_wave_group -into $parent $name} g]} { return $g }
    if {![catch {add_wave_group $name} g]} { return $g }
    puts "DEMO_WARN: add_wave_group failed for '$name'; using a divider"; catch {add_wave_divider $name}; return ""
}
# add one signal; generate scopes are named g_pe[0] etc., so try the plain name, then with escaped brackets
proc w {g radix args} {
    set r [expr {$radix eq "" ? {} : [list -radix $radix]}]
    set into [expr {$g eq "" ? {} : [list -into $g]}]
    foreach s $args {
        set ok 0
        foreach p [list $s [string map {[ \\[ ] \\]} $s]] {
            if {![catch {add_wave {*}$into {*}$r $p}]} { set ok 1; break }
        }
        if {!$ok} { puts "DEMO_WARN: could not add $s (drag it from the Scope panel instead)" }
    }
}

set D  $T/u_dense
set S  $T/u_s24
set D0 $T/u_dense/u_pe/g_pe\[0\]/u_mac
set S0 $T/u_s24/u_pe/g_pe\[0\]/u_mac

set g [grp "1 Clock / reset"]
w $g "" $T/clk $T/rst

set g [grp "2 Control (job position, go / busy / done)"]
w $g unsigned $T/y $T/x $T/p
w $g "" $T/d_go $T/d_busy $T/d_done $T/s_go $T/s_busy $T/s_done

set g [grp "3 Dense core (accel_top)"]
set gi [grp "inputs" $g]
w $gi unsigned $T/d_bw $T/d_len $D/u_stream/rd_addr_w
w $gi "" $D/pe_valid
w $gi dec $D0/data
set gw [grp "weights" $g]
w $gw dec $D0/weight
set ga [grp "accumulators (lane 0 = output channel 0)" $g]
w $ga dec $D0/prod $D0/acc
set go [grp "outputs (8 lanes = 8 output channels)" $g]
for {set i 0} {$i < 8} {incr i} { w $go dec $T/u_dense/u_pe/g_pe\[$i\]/u_mac/acc }

set g [grp "4 2:4 core (accel24_top)"]
set gi [grp "inputs" $g]
w $gi unsigned $T/s_bw $T/s_len $S/u_stream/rd_addr_w $S/u_stream/grp1
w $gi "" $S/pe_valid
w $gi dec $S0/data
set gw [grp "kept weights + 2-bit index" $g]
w $gw dec $S0/weight
w $gw bin $S/u_stream/rd_data_idx
set ga [grp "accumulators (lane 0 = output channel 0)" $g]
w $ga dec $S0/prod $S0/acc
set go [grp "outputs (8 lanes = 8 output channels)" $g]
for {set i 0} {$i < 8} {incr i} { w $go dec $T/u_s24/u_pe/g_pe\[$i\]/u_mac/acc }

set g [grp "5 Result check (testbench)"]
w $g dec $T/got $T/exp
w $g unsigned $T/cyc $T/jobs_c2d $T/jobs_c2s $T/values $T/errs

# markers: first conv2 dense job (go with length 72) and the 2:4 job right after it (first s_go, 36 beats)
set ::mk [dict create]
proc mark_now {key} {
    if {[dict exists $::mk $key]} { return }
    set t 0; set u ns
    regexp {([0-9.]+)\s*([a-z]*)} [current_time] -> t u
    if {$u eq ""} { set u ns }
    dict set ::mk $key [list $t $u]
}
if {[catch {
    add_condition -name c_dgo {/tb_stagec_cores/d_go == 1} {
        if {![dict exists $::mk d0] && [get_value -radix unsigned /tb_stagec_cores/d_len] == 72} { mark_now d0 }
    }
    add_condition -name c_ddone {/tb_stagec_cores/d_done == 1} {
        if {[dict exists $::mk d0] && ![dict exists $::mk d1]} { mark_now d1 }
    }
    add_condition -name c_sgo {/tb_stagec_cores/s_go == 1} { mark_now s0 }
    add_condition -name c_sdone {/tb_stagec_cores/s_done == 1} {
        if {[dict exists $::mk s0]} { mark_now s1 }
    }
} err]} { puts "DEMO_WARN: add_condition failed ($err): no automatic markers" }
run all
foreach c {c_dgo c_ddone c_sgo c_sdone} { catch {remove_condition $c} }

set labels {d0 "dense job: go (72 beats)" d1 "dense job: done" s0 "2:4 job: go (36 beats)" s1 "2:4 job: done"}
foreach {k lab} $labels {
    if {[dict exists $::mk $k]} {
        lassign [dict get $::mk $k] t u
        if {[catch {add_wave_marker -name $lab $t $u} err]} { catch {add_wave_marker $t $u} }
        puts "DEMO_MARK: $lab at $t $u"
    } else { puts "DEMO_MARK: $lab NOT FOUND" }
}
if {[dict exists $::mk d0] && [dict exists $::mk s1]} {
    lassign [dict get $::mk d0] t0 u0; lassign [dict get $::mk s1] t1 u1
    if {$u0 eq $u1} { catch {wave_zoom_range [expr {$t0 - 100}]$u0 [expr {$t1 + 100}]$u1} }
}
puts "DEMO: done. Dense job = 72 beats on 8 lanes; 2:4 job = 36 beats (2 kept weights per 4) for the same output position."
puts "DEMO: the PASS line above (STAGEC_CORES_RESULT ... errs=0 PASS) means every accumulator matched the Python model."
