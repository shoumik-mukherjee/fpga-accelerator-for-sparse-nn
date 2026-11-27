# scripts/demo_waves.tcl -- waveform demo for the Vivado PROJECT vivado_demo/stagec_demo.xpr (sim_1).
# Set as sim_1's xsim.simulate.custom_tcl by scripts/make_demo_project.tcl, so "Run Behavioral Simulation" sources
# it instead of Vivado's default "run 1000ns" script. Testbench: tb/tb_stagec_cores.v with NIMG=1 (board image 0):
# conv1 of both models on the dense core, then conv2 for 100 positions, dense model on the dense core (72-beat jobs)
# and 2:4 model on the 2:4 core (36-beat jobs), every accumulator checked against the Python dumps.
# What it does: logs all signals (log_wave -r /), builds the labelled groups (1 clock/reset, 2 control, 3 dense core,
# 4 2:4 core, 5 result check), steps to the first conv2 dense job and the 2:4 job after it, runs to the end
# (STAGEC_CORES_RESULT ... errs=0 PASS), places 4 markers (dense go/done, 2:4 go/done) and zooms on the two jobs.
# Signal names are found at run time with get_scopes/get_objects; a missing one prints DEMO_WARN and is skipped.
# The whole script runs inside one catch: it prints DEMO_WARN and never stops the simulation with a Tcl error.
# Same group/marker code as scripts/demo_gui.tcl stage 2 (the bare-xsim version of this demo).

proc demo_main {} {
    set T /tb_stagec_cores
    set ::T $T
    # a custom_tcl replaces Vivado's default script, which is what normally opens the wave window
    if {[catch {current_wave_config} wc] || $wc eq ""} {
        if {[catch {create_wave_config stagec_demo} e]} { puts "DEMO_WARN: create_wave_config failed: $e" }
    }
    if {[catch {log_wave -r /} e]} { puts "DEMO_WARN: log_wave -r / failed: $e (only the added signals are recorded)" } else {
        puts "DEMO_INFO: log_wave -r /: all signals recorded (drag any of them from the Scope/Objects panels)"
    }
    # the marker search assumes it starts at time 0 (relaunch / re-source after a run: restart first)
    if {![catch {current_time} t0] && ![regexp {^\s*0(\.0*)?\s*[a-z]*\s*$} $t0]} {
        puts "DEMO_INFO: current time is $t0, restarting the simulation"
        if {[catch {restart} e]} { puts "DEMO_WARN: restart failed: $e" }
    }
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
        # relative to the current scope (the testbench top when a project simulation starts)
        lappend c $rel [esc $rel]
        set k [norm $rel]
        if {[dict exists $::idx $k]} { set o [dict get $::idx $k]; lappend c $o [esc $o] }
        set hit ""
        foreach n $c { if {[llength [q_objects $n]] > 0} { set hit $n; break } }
        dict set ::res $rel $hit
        return $hit
    }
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
}
if {[catch demo_main e]} { puts "DEMO_WARN: demo_waves.tcl stopped early: $e" }
