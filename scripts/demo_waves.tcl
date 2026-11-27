# scripts/demo_waves.tcl -- waveform demo for the Vivado PROJECT vivado_demo/stagec_demo.xpr (sim_1).
# Set as sim_1's xsim.simulate.custom_tcl by scripts/make_demo_project.tcl, so "Run Behavioral Simulation" sources
# it instead of Vivado's default "run 1000ns" script. Testbench: tb/tb_stagec_cores.v with NIMG=1 (board image 0):
# conv1 of both models on the dense core, then conv2 for 100 positions, dense model on the dense core (72-beat jobs)
# and 2:4 model on the 2:4 core (36-beat jobs), every accumulator checked against the Python dumps.
# What it does: logs all signals (log_wave -r /), builds the labelled groups (1 clock/reset, 2 control, 3 dense core,
# 4 2:4 core, 5 result check), steps to the first conv2 dense job and the 2:4 job after it, runs to the end
# (STAGEC_CORES_RESULT ... errs=0 PASS), places 4 markers (dense go/done, 2:4 go/done) and zooms on the two jobs.
#
# Names. With the NIMG generic the top scope is an escaped identifier, e.g. "/\tb_stagec_cores(NIMG=1) " (backslash,
# trailing space), and a project simulation starts with current_scope inside an initial block. So nothing is
# hard-coded: the top is taken from get_scopes exactly as returned, every scope under it is visited with
# current_scope and its objects are listed with get_objects; a wanted signal is then looked up in that list by a
# normalised key (no backslashes/spaces, "." = "/", lower case), and the name xsim returned is what add_wave and
# get_value get. A name not in the list prints DEMO_WARN and is skipped.
# Everything lives in namespace ::demo and is called fully qualified: Vivado sources this file inside its own
# namespace, so unqualified procs called from global level (uplevel #0) are not found.
# The whole script runs inside one catch: it prints DEMO_WARN and never stops the simulation with a Tcl error.

namespace eval ::demo {
    variable top ""
    variable idx [dict create]
    variable res [dict create]
    variable nadd 0
    variable nmiss 0
    variable mk [dict create]
}

proc ::demo::norm {p} { return [string tolower [string map [list "\\" "" " " "" "." "/"] [string trim $p "/ "]]] }
proc ::demo::q {cmd args} {
    if {![catch {$cmd -quiet {*}$args} r]} { return $r }
    if {![catch {$cmd {*}$args} r]} { return $r }
    return {}
}
proc ::demo::esc {p} { return [string map {[ \\[ ] \\]} $p] }

# top scope + object index
proc ::demo::index {} {
    variable top; variable idx
    set cs0 [::demo::q current_scope]
    set scopes {}
    foreach pat {/* * /*/*} { lappend scopes {*}[::demo::q get_scopes $pat] }
    catch {current_scope /}
    lappend scopes {*}[::demo::q get_scopes /*]
    set scopes [lsort -unique $scopes]
    set top ""
    foreach s [lsort -command {apply {{a b} {expr {[string length $a] - [string length $b]}}}} $scopes] {
        set tail [string trimleft [lindex [split [string trim $s "/ "] /] end] "\\"]
        if {[string match -nocase "tb_stagec_cores*" $tail]} { set top $s; break }
    }
    if {$top eq ""} {
        puts "DEMO_WARN: no tb_stagec_cores* scope among: [lrange $scopes 0 14]"
        catch {current_scope $cs0}
        return
    }
    # every scope under the top (recursive), then the objects of each one
    set all [list $top]
    if {![catch {current_scope $top}]} { lappend all {*}[::demo::q get_scopes -r *] }
    set all [lsort -unique $all]
    set ntop [::demo::norm $top]
    set nobj 0
    foreach s $all {
        if {[catch {current_scope $s}]} { continue }
        foreach o [::demo::q get_objects *] {
            set k [::demo::norm $o]
            if {[string first "$ntop/" $k] == 0} { set k [string range $k [string length "$ntop/"] end] }
            if {![dict exists $idx $k]} { dict set idx $k $o; incr nobj }
        }
    }
    # also the recursive listing from the top, in case a scope could not be entered
    if {![catch {current_scope $top}]} {
        foreach o [::demo::q get_objects -r *] {
            set k [::demo::norm $o]
            if {[string first "$ntop/" $k] == 0} { set k [string range $k [string length "$ntop/"] end] }
            if {![dict exists $idx $k]} { dict set idx $k $o; incr nobj }
        }
    }
    # leave the current scope at the testbench top (a project sim starts inside an initial block)
    catch {current_scope $top}
    puts "DEMO_INFO: start scope '$cs0'; top '$top'; [llength $all] scopes, $nobj objects indexed"
}

# name xsim accepts for <top>/<rel>, or ""
proc ::demo::resolve {rel} {
    variable top; variable idx; variable res
    if {[dict exists $res $rel]} { return [dict get $res $rel] }
    set k [::demo::norm $rel]
    set hit ""
    if {[dict exists $idx $k]} { set hit [dict get $idx $k] }
    if {$hit eq "" && $top ne ""} {
        # not indexed: try the path built from the real top, plain and with escaped brackets
        foreach n [list "[string trimright $top /]/$rel" [::demo::esc "[string trimright $top /]/$rel"]] {
            if {[llength [::demo::q get_objects $n]] > 0} { set hit $n; break }
        }
    }
    dict set res $rel $hit
    return $hit
}
proc ::demo::val {rel} {
    variable top
    set p [::demo::resolve $rel]
    if {$p eq ""} { error "missing $top/$rel (not found by get_objects)" }
    return [get_value -radix unsigned $p]
}
proc ::demo::grp {name {parent ""}} {
    if {$parent ne "" && ![catch {add_wave_group -into $parent $name} g]} { return $g }
    if {![catch {add_wave_group $name} g]} { return $g }
    puts "DEMO_WARN: add_wave_group failed for '$name'; using a divider"; catch {add_wave_divider $name}; return ""
}
proc ::demo::w {g radix args} {
    variable top; variable nadd; variable nmiss
    foreach rel $args {
        set p [::demo::resolve $rel]
        if {$p eq ""} { incr nmiss; puts "DEMO_WARN: missing $top/$rel (not found by get_objects): not added"; continue }
        set opt {}
        if {$g ne ""}     { lappend opt -into $g }
        if {$radix ne ""} { lappend opt -radix $radix }
        if {![catch {add_wave {*}$opt $p}]} { incr nadd; continue }
        if {![catch {add_wave {*}$opt [::demo::esc $p]} e]} { incr nadd; continue }
        incr nmiss; puts "DEMO_WARN: add_wave $p failed: $e"
    }
}
proc ::demo::now_ns {} {
    set t [current_time]
    if {![regexp {([0-9.eE+-]+)\s*([a-z]*)} $t -> v u]} { error "cannot parse current_time '$t'" }
    set f [dict create fs 1e-6 ps 1e-3 ns 1.0 us 1e3 ms 1e6 s 1e9 {} 1.0]
    if {![dict exists $f $u]} { error "unknown time unit '$u' in current_time '$t'" }
    return [expr {round($v * [dict get $f $u])}]
}
# run in steps of $step until the expression $test is true (evaluated here; it calls ::demo::val); at most $max steps
proc ::demo::step_until {step max test} {
    for {set i 0} {$i < $max} {incr i} {
        if {[expr $test]} { return 1 }
        run $step
    }
    return [expr $test]
}

proc ::demo::main {} {
    variable nadd; variable nmiss; variable mk
    # a custom_tcl replaces Vivado's default script, which is what normally opens the wave window
    if {[catch {current_wave_config} wc] || $wc eq ""} {
        if {[catch {create_wave_config stagec_demo} e]} { puts "DEMO_WARN: create_wave_config failed: $e" }
    }
    if {[catch {log_wave -r /} e]} { puts "DEMO_WARN: log_wave -r / failed: $e (only the added signals are recorded)" } else {
        puts "DEMO_INFO: log_wave -r /: all signals recorded (drag any of them from the Scope/Objects panels)"
    }
    # the marker search assumes it starts at time 0 (re-sourced after a run: restart first)
    if {![catch {::demo::now_ns} t0] && $t0 != 0} {
        puts "DEMO_INFO: current time is $t0 ns, restarting the simulation"
        if {[catch {restart} e]} { puts "DEMO_WARN: restart failed: $e" }
    }
    ::demo::index

    set D0 {u_dense/u_pe/g_pe[0]/u_mac}
    set S0 {u_s24/u_pe/g_pe[0]/u_mac}
    set g [::demo::grp "1 Clock / reset"]
    ::demo::w $g "" clk rst
    set g [::demo::grp "2 Control (job position, go / busy / done)"]
    ::demo::w $g unsigned y x p
    ::demo::w $g "" d_go d_busy d_done s_go s_busy s_done

    set g [::demo::grp "3 Dense core (accel_top)"]
    set gi [::demo::grp "inputs" $g]
    ::demo::w $gi unsigned d_bw d_len u_dense/u_stream/rd_addr_w
    ::demo::w $gi "" u_dense/pe_valid
    ::demo::w $gi dec $D0/data
    set gw [::demo::grp "weights" $g]
    ::demo::w $gw dec $D0/weight
    set ga [::demo::grp "accumulators (lane 0 = output channel 0)" $g]
    ::demo::w $ga dec $D0/prod $D0/acc
    set go [::demo::grp "outputs (8 lanes = 8 output channels)" $g]
    for {set i 0} {$i < 8} {incr i} { ::demo::w $go dec "u_dense/u_pe/g_pe\[$i\]/u_mac/acc" }

    set g [::demo::grp "4 2:4 core (accel24_top)"]
    set gi [::demo::grp "inputs" $g]
    ::demo::w $gi unsigned s_bw s_len u_s24/u_stream/rd_addr_w u_s24/u_stream/grp1
    ::demo::w $gi "" u_s24/pe_valid
    ::demo::w $gi dec $S0/data
    set gw [::demo::grp "kept weights + 2-bit index" $g]
    ::demo::w $gw dec $S0/weight
    ::demo::w $gw bin u_s24/u_stream/rd_data_idx
    set ga [::demo::grp "accumulators (lane 0 = output channel 0)" $g]
    ::demo::w $ga dec $S0/prod $S0/acc
    set go [::demo::grp "outputs (8 lanes = 8 output channels)" $g]
    for {set i 0} {$i < 8} {incr i} { ::demo::w $go dec "u_s24/u_pe/g_pe\[$i\]/u_mac/acc" }

    set g [::demo::grp "5 Result check (testbench)"]
    ::demo::w $g dec got exp
    ::demo::w $g unsigned cyc jobs_c2d jobs_c2s values errs
    puts "DEMO_INFO: $nadd signals added, $nmiss missing"

    # ---- markers + zoom: first conv2 dense job and the 2:4 job right after it
    # tb_stagec_cores.v is fixed-sequence: conv1 = 676 pairs of 9-beat jobs on the dense core, then per conv2
    # position 72 patch loads (288 cycles), d_job(72 beats), one idle cycle, s_job(36 beats). So the first job with
    # d_len == 72 is the first conv2 dense job, and the next s_go is the 2:4 job for the same position.
    # Sampled at 2 ns past each 10 ns boundary: negedges (testbench drives go) at 10n ns, posedges (done) at 10n+5 ns.
    if {[catch {
        run 2 ns
        if {![::demo::step_until 2us 1000 {[::demo::val jobs_c1s] >= 672}]} { error "conv1 end not reached" }
        if {![::demo::step_until 100ns 200 {[::demo::val d_len] == 72}]}  { error "no dense job with length 72 found" }
        # go was raised [cyc] negedges before the last one (cyc = 1 one cycle after go, +1 per cycle)
        set tn [expr {[::demo::now_ns] - 2}]
        if {[::demo::val d_go] == 1} { set t0 $tn } else { set t0 [expr {$tn - 10 * [::demo::val cyc]}] }
        dict set mk d0 $t0
        if {![::demo::step_until 10ns 200 {[::demo::val d_done] == 1}]} { error "dense job done not seen" }
        dict set mk d1 [expr {[::demo::now_ns] - 7}]
        if {![::demo::step_until 10ns 50 {[::demo::val s_go] == 1}]}    { error "2:4 job go not seen" }
        dict set mk s0 [expr {[::demo::now_ns] - 2}]
        if {![::demo::step_until 10ns 100 {[::demo::val s_done] == 1}]} { error "2:4 job done not seen" }
        dict set mk s1 [expr {[::demo::now_ns] - 7}]
    } err]} { puts "DEMO_WARN: marker search failed at [current_time]: $err" }
    if {[catch {run all} e]} { puts "DEMO_WARN: run all: $e" }

    set labels {d0 "dense job: go (72 beats)" d1 "dense job: done" s0 "2:4 job: go (36 beats)" s1 "2:4 job: done"}
    foreach {k lab} $labels {
        if {![dict exists $mk $k]} { puts "DEMO_MARK: $lab NOT FOUND"; continue }
        set t [dict get $mk $k]
        if {[catch {add_wave_marker -name $lab $t ns} e1]} {
            if {[catch {add_wave_marker $t ns} e2]} {
                puts "DEMO_WARN: add_wave_marker failed for '$lab' at $t ns: with -name: $e1 | without -name: $e2"
            } else { puts "DEMO_WARN: add_wave_marker -name failed ($e1); placed an unnamed marker at $t ns" }
        }
        puts "DEMO_MARK: $lab at $t ns"
    }
    if {[dict exists $mk d0] && [dict exists $mk s1]} {
        set a [expr {[dict get $mk d0] - 200}]; set b [expr {[dict get $mk s1] + 200}]
        if {[catch {wave_zoom_range ${a}ns ${b}ns} e1]} {
            if {[catch {wave_zoom_range "$a ns" "$b ns"} e2]} {
                puts "DEMO_WARN: wave_zoom_range $a..$b ns failed: $e1 | $e2 (zoom by hand between the markers)"
            } else { puts "DEMO_ZOOM: $a ns .. $b ns" }
        } else { puts "DEMO_ZOOM: $a ns .. $b ns" }
    } else { puts "DEMO_WARN: no zoom: first dense conv2 job and/or its 2:4 job not found" }
    puts "DEMO: done. Dense job = 72 beats on 8 lanes; 2:4 job = 36 beats (2 kept weights per 4) for the same output position."
    puts "DEMO: the PASS line above (STAGEC_CORES_RESULT ... errs=0 PASS) means every accumulator matched the Python model."
}

if {[catch {::demo::main} e]} { puts "DEMO_WARN: demo_waves.tcl stopped early: $e" }
