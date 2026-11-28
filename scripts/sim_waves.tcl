# scripts/sim_waves.tcl -- waveform setup for the Vivado project vivado_proj/sparse_nn_accel.xpr (sim_1).
# Set as sim_1's xsim.simulate.custom_tcl by scripts/make_project.tcl, so "Run Behavioral Simulation" sources it
# instead of Vivado's default "run 1000ns" script. Testbench: tb/tb_stagec_cores.v with its default NIMG = 20
# (no generic, so the top scope keeps its plain name /tb_stagec_cores): conv1 of both models on the dense core,
# then conv2 for 100 positions per image, dense model on the dense core (72-beat jobs) and 2:4 model on the 2:4
# core (36-beat jobs), every accumulator checked against the Python dumps.
#
# What it does:
#   1. adds the labelled groups (1 clock/reset, 2 control, 3 dense core, 4 2:4 core, 5 result check); only these
#      signals are logged (add_wave logs what it adds; no log_wave -r /, to keep memory low);
#   2. steps to the first conv2 dense job of image 0 and the 2:4 job after it, then runs to the end
#      (STAGEC_CORES_RESULT ... errs=0 PASS);
#   3. places 4 markers (dense go/done, 2:4 go/done) and zooms on the two jobs;
#   4. only if vivado_proj/sparse_nn_accel.wcfg does not exist: saves the wave config there and registers it on
#      sim_1 (xsim.view). An existing file is never overwritten. make_project.tcl installs scripts/sparse_nn_accel.wcfg
#      (zoom 401,950..403,615 ns, cursor at the dense go) and registers it, so normally the saved view is already
#      open: then steps 1 and 3 and the zoom are skipped (groups, markers, zoom and cursor come from the file) and
#      only the run is done. If the file exists but is not open, it is opened with open_wave_config.
#   5. after run all (which scrolls the view to the end), closes the wave config without saving and reopens the
#      .wcfg, so its stored zoom and cursor are shown.
# Paths are plain /tb_stagec_cores/...; each is checked with get_objects first, a missing one prints SIM_WARN and
# is skipped. All procs live in ::simw and are called fully qualified (Vivado sources this file inside its own
# namespace). The whole script runs inside one catch: it never stops the simulation with a Tcl error.
# Check mode (batch xsim): env SIM_WAVES_CHECK=1 runs only the path check and the marker search.
# env SIM_WAVES_WCFG=<file> overrides where the wave config is saved (for a batch test outside the project).

namespace eval ::simw {
    variable T /tb_stagec_cores
    variable res [dict create]
    variable nadd 0
    variable nmiss 0
    variable mk [dict create]
    variable check [info exists ::env(SIM_WAVES_CHECK)]
    variable here [file dirname [file normalize [info script]]]
}

proc ::simw::q {cmd args} {
    if {![catch {$cmd -quiet {*}$args} r]} { return $r }
    if {![catch {$cmd {*}$args} r]} { return $r }
    return {}
}
# xsim's name for /tb_stagec_cores/<rel>. Measured in xsim 2026.1 (batch, this testbench): each generate
# instance g_pe[i]/u_mac is ONE escaped identifier "\g_pe[i].u_mac " (backslash, trailing space), so
# u_dense/u_pe/g_pe[0]/u_mac/acc is /tb_stagec_cores/u_dense/u_pe/\g_pe[0].u_mac /acc. Because of the space, such a
# name must reach get_objects / add_wave as one list element ([list $n]; a bare $n adds the whole scope), while
# get_value takes it as a plain string. Returns "" if get_objects does not find it.
proc ::simw::resolve {rel} {
    variable T; variable res
    if {[dict exists $res $rel]} { return [dict get $res $rel] }
    set c [list "$T/$rel"]
    if {[regexp {^(.*)/g_pe\[([0-9]+)\]/u_mac/(.*)$} $rel -> pre i sig]} {
        set bs "\\"
        set c [list "$T/$pre/${bs}g_pe\[$i\].u_mac /$sig" "$T/$rel"]
    }
    set hit ""
    foreach n $c {
        if {[llength [::simw::q get_objects [list $n]]] > 0} { set hit $n; break }
    }
    dict set res $rel $hit
    return $hit
}
proc ::simw::val {rel} {
    variable T
    set p [::simw::resolve $rel]
    if {$p eq ""} { error "missing $T/$rel (not found by get_objects)" }
    return [get_value -radix unsigned $p]
}
proc ::simw::grp {name {parent ""}} {
    variable check
    if {$check} { return "" }
    if {$parent ne "" && ![catch {add_wave_group -into $parent $name} g]} { return $g }
    if {![catch {add_wave_group $name} g]} { return $g }
    puts "SIM_WARN: add_wave_group failed for '$name'; using a divider"; catch {add_wave_divider $name}; return ""
}
# radix: unsigned = unsigned decimal, dec = signed decimal, bin = binary, "" = default
proc ::simw::w {g radix args} {
    variable T; variable nadd; variable nmiss; variable check
    foreach rel $args {
        set p [::simw::resolve $rel]
        if {$p eq ""} { incr nmiss; puts "SIM_WARN: missing $T/$rel (not found by get_objects): not added"; continue }
        if {$check} { incr nadd; continue }
        set opt {}
        if {$g ne ""}     { lappend opt -into $g }
        if {$radix ne ""} { lappend opt -radix $radix }
        if {[catch {add_wave {*}$opt [list $p]} e]} { incr nmiss; puts "SIM_WARN: add_wave $p failed: $e" } else { incr nadd }
    }
}
proc ::simw::now_ns {} {
    set t [current_time]
    if {![regexp {([0-9.eE+-]+)\s*([a-z]*)} $t -> v u]} { error "cannot parse current_time '$t'" }
    set f [dict create fs 1e-6 ps 1e-3 ns 1.0 us 1e3 ms 1e6 s 1e9 {} 1.0]
    if {![dict exists $f $u]} { error "unknown time unit '$u' in current_time '$t'" }
    return [expr {round($v * [dict get $f $u])}]
}
# run in steps of $step until the expression $test is true (evaluated here; it calls ::simw::val); at most $max steps
proc ::simw::step_until {step max test} {
    for {set i 0} {$i < $max} {incr i} {
        if {[expr $test]} { return 1 }
        run $step
    }
    return [expr $test]
}
proc ::simw::wcfg_file {} {
    variable here
    if {[info exists ::env(SIM_WAVES_WCFG)]} { return $::env(SIM_WAVES_WCFG) }
    if {![catch {get_property DIRECTORY [current_project]} d] && $d ne ""} { return [file join $d sparse_nn_accel.wcfg] }
    return [file join [file dirname $here] vivado_proj sparse_nn_accel.wcfg]
}

proc ::simw::add_groups {} {
    set D0 {u_dense/u_pe/g_pe[0]/u_mac}
    set S0 {u_s24/u_pe/g_pe[0]/u_mac}
    set g [::simw::grp "1 Clock / reset"]
    ::simw::w $g "" clk rst
    set g [::simw::grp "2 Control (job position, go / busy / done)"]
    ::simw::w $g unsigned y x p
    ::simw::w $g "" d_go d_busy d_done s_go s_busy s_done

    set g [::simw::grp "3 Dense core (accel_top)"]
    set gi [::simw::grp "inputs" $g]
    ::simw::w $gi unsigned d_bw d_len u_dense/u_stream/rd_addr_w
    ::simw::w $gi "" u_dense/pe_valid
    ::simw::w $gi dec $D0/data
    set gw [::simw::grp "weights" $g]
    ::simw::w $gw dec $D0/weight
    set ga [::simw::grp "accumulators (lane 0 = output channel 0)" $g]
    ::simw::w $ga dec $D0/prod $D0/acc
    set go [::simw::grp "outputs (8 lanes = 8 output channels)" $g]
    for {set i 0} {$i < 8} {incr i} { ::simw::w $go dec "u_dense/u_pe/g_pe\[$i\]/u_mac/acc" }

    set g [::simw::grp "4 2:4 core (accel24_top)"]
    set gi [::simw::grp "inputs" $g]
    ::simw::w $gi unsigned s_bw s_len u_s24/u_stream/rd_addr_w u_s24/u_stream/grp1
    ::simw::w $gi "" u_s24/pe_valid
    ::simw::w $gi dec $S0/data
    set gw [::simw::grp "kept weights + 2-bit index" $g]
    ::simw::w $gw dec $S0/weight
    ::simw::w $gw bin u_s24/u_stream/rd_data_idx
    set ga [::simw::grp "accumulators (lane 0 = output channel 0)" $g]
    ::simw::w $ga dec $S0/prod $S0/acc
    set go [::simw::grp "outputs (8 lanes = 8 output channels)" $g]
    for {set i 0} {$i < 8} {incr i} { ::simw::w $go dec "u_s24/u_pe/g_pe\[$i\]/u_mac/acc" }

    set g [::simw::grp "5 Result check (testbench)"]
    ::simw::w $g dec got exp
    ::simw::w $g unsigned cyc jobs_c2d jobs_c2s values errs
}

proc ::simw::main {} {
    variable T; variable nadd; variable nmiss; variable mk; variable check
    # only for tb_stagec_cores: under any other testbench just run, add/save nothing
    if {[lsearch -exact [::simw::q get_scopes /*] $T] < 0} {
        puts "SIM_INFO: top $T not present (top scopes: [::simw::q get_scopes /*]); running without the waveform setup"
        if {[catch {run all} e]} { puts "SIM_WARN: run all: $e" }
        return
    }
    set wf [::simw::wcfg_file]
    set loaded 0
    if {!$check} {
        # the saved wave config is opened by Vivado (xsim.view) before this script runs
        if {![catch {get_waves *} wv] && [llength $wv] > 0} {
            set loaded 1
            puts "SIM_INFO: wave config already open ([llength $wv] waves, from $wf): groups and markers not added again"
        } elseif {[file exists $wf] && ![catch {open_wave_config $wf} e]} {
            # saved view exists but was not opened (xsim.view not set): open it, never rebuild or overwrite it
            set loaded 1
            puts "SIM_INFO: opened the saved wave config $wf: groups and markers not added again"
            catch {set_property xsim.view [list $wf] [get_filesets sim_1]}
        } elseif {[catch {current_wave_config} wc] || $wc eq ""} {
            if {[catch {create_wave_config sparse_nn_accel} e]} { puts "SIM_WARN: create_wave_config failed: $e" }
        }
    }
    # the marker search assumes it starts at time 0 (re-sourced after a run: restart first)
    if {![catch {::simw::now_ns} t0] && $t0 != 0} {
        puts "SIM_INFO: current time is $t0 ns, restarting the simulation"
        if {[catch {restart} e]} { puts "SIM_WARN: restart failed: $e" }
    }
    if {!$loaded} {
        ::simw::add_groups
        puts "SIM_INFO: $nadd found, $nmiss missing ([expr {$check ? {checked with get_objects} : {signals added}}])"
    }

    # ---- markers + zoom: first conv2 dense job (image 0) and the 2:4 job right after it
    # tb_stagec_cores.v is fixed-sequence: conv1 = 676 pairs of 9-beat jobs on the dense core, then per conv2
    # position 72 patch loads (288 cycles), d_job(72 beats), one idle cycle, s_job(36 beats). So the first job with
    # d_len == 72 is the first conv2 dense job, and the next s_go is the 2:4 job for the same position.
    # Sampled at 2 ns past each 10 ns boundary: negedges (testbench drives go) at 10n ns, posedges (done) at 10n+5 ns.
    if {[catch {
        run 2 ns
        if {![::simw::step_until 2us 1000 {[::simw::val jobs_c1s] >= 672}]} { error "conv1 end not reached" }
        if {![::simw::step_until 100ns 200 {[::simw::val d_len] == 72}]}  { error "no dense job with length 72 found" }
        # go was raised [cyc] negedges before the last one (cyc = 1 one cycle after go, +1 per cycle)
        set tn [expr {[::simw::now_ns] - 2}]
        if {[::simw::val d_go] == 1} { set t0 $tn } else { set t0 [expr {$tn - 10 * [::simw::val cyc]}] }
        dict set mk d0 $t0
        if {![::simw::step_until 10ns 200 {[::simw::val d_done] == 1}]} { error "dense job done not seen" }
        dict set mk d1 [expr {[::simw::now_ns] - 7}]
        if {![::simw::step_until 10ns 50 {[::simw::val s_go] == 1}]}    { error "2:4 job go not seen" }
        dict set mk s0 [expr {[::simw::now_ns] - 2}]
        if {![::simw::step_until 10ns 100 {[::simw::val s_done] == 1}]} { error "2:4 job done not seen" }
        dict set mk s1 [expr {[::simw::now_ns] - 7}]
    } err]} { puts "SIM_WARN: marker search failed at [current_time]: $err" }
    if {[catch {run all} e]} { puts "SIM_WARN: run all: $e" }

    set labels {d0 "dense job: go (72 beats)" d1 "dense job: done" s0 "2:4 job: go (36 beats)" s1 "2:4 job: done"}
    foreach {k lab} $labels {
        if {![dict exists $mk $k]} { puts "SIM_MARK: $lab NOT FOUND"; continue }
        set t [dict get $mk $k]
        if {!$check && !$loaded} {
            if {[catch {add_wave_marker -name $lab $t ns} e1]} {
                if {[catch {add_wave_marker $t ns} e2]} {
                    puts "SIM_WARN: add_wave_marker failed for '$lab' at $t ns: with -name: $e1 | without -name: $e2"
                } else { puts "SIM_WARN: add_wave_marker -name failed ($e1); placed an unnamed marker at $t ns" }
            }
        }
        puts "SIM_MARK: $lab at $t ns"
    }
    if {$check} { return }
    if {$loaded} {
        puts "SIM_INFO: zoom and cursor come from the saved wave config ($wf)"
    } elseif {[dict exists $mk d0] && [dict exists $mk s1]} {
        set a [expr {[dict get $mk d0] - 200}]; set b [expr {[dict get $mk s1] + 200}]
        if {[catch {wave_zoom_range ${a}ns ${b}ns} e1]} {
            if {[catch {wave_zoom_range "$a ns" "$b ns"} e2]} {
                puts "SIM_WARN: wave_zoom_range $a..$b ns failed: $e1 | $e2 (zoom by hand between the markers)"
            } else { puts "SIM_ZOOM: $a ns .. $b ns" }
        } else { puts "SIM_ZOOM: $a ns .. $b ns" }
    } else { puts "SIM_WARN: no zoom: first dense conv2 job and/or its 2:4 job not found" }

    # ---- save the wave config and register it on sim_1, so the next run opens it -- only if the file is missing:
    # an existing .wcfg (e.g. scripts/sparse_nn_accel.wcfg installed by make_project.tcl, with its zoom and cursor)
    # is never overwritten
    if {!$loaded && [file exists $wf]} {
        puts "SIM_INFO: $wf exists: not overwritten (delete it to save a new one)"
    } elseif {!$loaded} {
        if {[catch {save_wave_config $wf} e]} { puts "SIM_WARN: save_wave_config $wf failed: $e" } else {
            puts "SIM_INFO: wave config saved: $wf"
            if {[catch {set_property xsim.view [list $wf] [get_filesets sim_1]} e]} {
                puts "SIM_WARN: could not register $wf on sim_1 (xsim.view): $e"
            } else { puts "SIM_INFO: registered on sim_1 (xsim.view): opens with every Run Behavioral Simulation" }
        }
    }
    # ---- run all scrolls the wave window to the end (18.5 ms) and the stored zoom is lost: close the wave config
    # without saving and reopen the .wcfg, so its zoom (401,950..403,615 ns) and cursor (402,150 ns) apply.
    # Both commands are in Vivado 2026.1 (doc/eng/man/close_wave_config, doc/eng/man/open_wave_config).
    if {[file exists $wf]} {
        set closed 0
        if {![catch {close_wave_config -force [get_wave_configs]} e1]} { set closed 1 } elseif {![catch {close_wave_config -force} e2]} {
            set closed 1
        } else { puts "SIM_WARN: close_wave_config -force failed: $e1 | $e2 (zoom by hand: 401,950..403,615 ns)" }
        if {$closed} {
            if {[catch {open_wave_config $wf} e]} {
                puts "SIM_WARN: open_wave_config $wf failed: $e (reopen it with File > Simulation Waveform > Open Configuration)"
            } else { puts "SIM_INFO: reopened $wf after the run: stored zoom and cursor applied" }
        }
    }
    puts "SIM: done. Dense job = 72 beats on 8 lanes; 2:4 job = 36 beats (2 kept weights per 4) for the same output position."
    puts "SIM: the PASS line above (STAGEC_CORES_RESULT ... errs=0 PASS) means every accumulator matched the Python model."
}

if {[catch {::simw::main} e]} { puts "SIM_WARN: sim_waves.tcl stopped early: $e" }
