# scripts/power_phase5_gated.tcl -- whole-CNN power of phase5 (stagec_top_ov, new weights) from a post-route simulation with cell
# delays that is really annotated and checked. Copy of scripts/power_phase4_gated.tcl (its header explains the four xsim faults
# that are avoided, the open limit at vector ports, and the gate). Only these things differ:
#   * inputs: build/power_phase5 (scripts/impl_phase5.tcl) and board/mem_phase5; RTL run on stagec_top_ov
#   * done after 25165 / 17567 cycles, image slots 28000 / 20200 cycles (the idle time between images is in no SAIF window)
#   * summary: OLD = the gated Phase 4 result (build/phase4_ref = copy of the energy_m*.tcl of build/power_phase4_gated)
# Design AND weights differ from Phase 4, so new against old mixes both changes.
#
# Usage (project root), one Vivado at a time, <N> = 1 (dense) or 2 (2:4):
#   vivado -mode batch -nojournal -log build/power_phase5_gated/smoke_m2.log -source scripts/power_phase5_gated.tcl -tclargs smoke 2
#   vivado -mode batch -nojournal -log build/power_phase5_gated/flow_m1.log -source scripts/power_phase5_gated.tcl -tclargs mode 1
#   vivado -mode batch -nojournal -log build/power_phase5_gated/flow_m2.log -source scripts/power_phase5_gated.tcl -tclargs mode 2
#   vivado -mode batch -nojournal -log build/power_phase5_gated/summary.log -source scripts/power_phase5_gated.tcl -tclargs summary
#   smoke N      = 1 image, RTL run + gated run with cell delays, seconds per step, no power
#   pins N       = 1 image, 5 VCD windows with the input pins of all clocked cells; scripts/check_sdf_pins.py compares their
#                  wire delays with the SDF (report: gate/pins_m<N>.txt), no power. A finished
#                  simulation with the same inputs is used again.
#   mode N       = all simulations of one model, then power. Finished simulations are used again after they were checked
#                  again from their files (same inputs, testbench and run script, bit-exact, SAIFs complete, gate PASS).
#   power mode N = as mode N, but stops if a simulation is missing (nothing is simulated)
#   summary      = tables from energy_m1.tcl / energy_m2.tcl, new against old
# The folder build/power_phase5_gated must exist before the first call, because Vivado opens the log file there.
# Python: env PYTHON_EXE, else the project venv.
set ref_ns   10.0
set comp     20
set ana_ns   [expr {$ref_ns / $comp}]
set scale    [expr {$ana_ns / $ref_ns}]
set tj_c     40.0
set T0       3000                       ;# first run edge (cycles), as in power_phase4.tcl
array set SLOTS {1 28000 2 20200}       ;# image slot (cycles) per mode
array set DONE  {1 25165 2 17567}       ;# run -> done (cycles), must come out of every simulation
set NIMG     20
set VCDC     200                        ;# clock cycles of one VCD sample window
set RST_CYC  22                         ;# timing violations after this cycle are a FAIL (reset ends at cycle 20)
set LAYERS   {conv1 conv2 fc}
set PARTS    {Dyn Clocks Logic Signals BRAM DSP}

# ------------------------------------------------------------------------------------------- arguments, paths
set cmd ""; set M ""
if {[info exists argv]} {
    if {[llength $argv] == 1 && [lindex $argv 0] eq "summary"} { set cmd summary }
    if {[llength $argv] == 2 && [lindex $argv 0] in {mode smoke pins}} { lassign $argv cmd M }
    if {[llength $argv] == 3 && [lrange $argv 0 1] eq "power mode"} { set cmd power; set M [lindex $argv 2] }
}
if {$cmd eq "" || ($cmd ne "summary" && $M ni {1 2})} { error "use -tclargs: smoke N | pins N | mode N | power mode N | summary   (N = 1 or 2)" }
if {$::tcl_platform(platform) ne "windows"} { error "this script writes .bat files and runs on Windows only" }

set root [file normalize [pwd]]
for {set i 0} {$i < 5 && ![file exists $root/rtl_nn/stagec_top_ov.v]} {incr i} { set root [file dirname $root] }
if {![file exists $root/rtl_nn/stagec_top_ov.v]} { error "project root not found from [pwd]" }
cd $root
set SRC [file normalize $root/build/power_phase5]
set REF [file normalize $root/build/phase4_ref]
set OUT [file normalize $root/build/power_phase5_gated]
file mkdir $OUT $OUT/gate $OUT/power
# first of all: a pin check that fails anywhere must not leave an old PASS for "summary"
if {$cmd eq "pins"} { file delete -force $OUT/gate/pins_m$M.txt }
set PY "D:/Shoumik/fpga-accelerator-for-sparse-nn/.venv/Scripts/python.exe"
if {[info exists ::env(PYTHON_EXE)] && $::env(PYTHON_EXE) ne ""} { set PY $::env(PYTHON_EXE) }
foreach f [list $PY $root/scripts/sdf_flat_names.py $root/scripts/check_sdf_cnn.py $root/scripts/check_sdf_delays.py $root/scripts/check_sdf_pins.py \
               $root/scripts/saif_prep.py $root/scripts/carry4_td.v $root/tb/tb_stagec_power.v] {
    if {![file exists $f]} { error "missing $f" }
}

proc nat {p} { return [file nativename [file normalize $p]] }
proc read_file {p} { if {![file exists $p]} { return "" }; set fh [open $p r]; set t [read $fh]; close $fh; return $t }
proc read_bin {p} { set fh [open $p rb]; set t [read $fh]; close $fh; return $t }
proc write_file {p text} { set fh [open $p w]; puts -nonewline $fh $text; close $fh }
proc tail_of {p n} { return [join [lrange [split [read_file $p] "\n"] end-$n end] "\n"] }
proc tool {name} {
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

# "PINS_SHA256: <file> <hash>" lines of the renamed netlist and SDF; they tie the pin check to the full simulation
proc pins_sha {m} {
    global OUT
    set o {}
    foreach f [list m${m}_ren.v m${m}_ren.sdf] {
        if {![file exists $OUT/$f]} { error "missing $OUT/$f" }
        set h [string trim [py -c {import hashlib,sys; print(hashlib.sha256(open(sys.argv[1],'rb').read()).hexdigest())} [nat $OUT/$f]]]
        if {![regexp {^[0-9a-f]{64}$} $h]} { error "no SHA-256 for $OUT/$f: $h" }
        lappend o "PINS_SHA256: $f $h"
    }
    return $o
}

# ------------------------------------------------------------------------------------------- inputs
# the same routed design as the old run: copies with equal SHA-256
proc copy_inputs {m} {
    global SRC OUT
    foreach f [list impl_m$m.dcp m${m}_timesim.v m${m}_timesim.sdf m${m}_funcsim.v] {
        if {![file exists $SRC/$f]} { error "missing $SRC/$f" }
        if {![file exists $OUT/$f]} {
            file copy -force $SRC/$f $OUT/$f.tmp
            file rename -force $OUT/$f.tmp $OUT/$f
        }
        set code {import hashlib,sys; [print(hashlib.sha256(open(f,'rb').read()).hexdigest()) for f in sys.argv[1:]]}
        lassign [split [string trim [py -c $code [nat $SRC/$f] [nat $OUT/$f]]] "\n"] a b
        set a [string trim $a]; set b [string trim $b]
        puts "PWRG_SHA256: $f source $a copy $b"
        if {[string length $a] != 64 || $a ne $b} { error "$OUT/$f is not the same file as $SRC/$f" }
    }
}
# generated files are written every time, but replaced only if the content changed (keeps the file time for the reuse check)
proc install {tmp dst} {
    if {[file exists $dst] && [read_bin $tmp] eq [read_bin $dst]} { file delete -force $tmp } else { file rename -force $tmp $dst }
}
proc make_simnet {m} {
    global OUT root
    set s [nat $root/scripts/sdf_flat_names.py]
    puts "   [py $s rename [nat $OUT/m${m}_timesim.v] [nat $OUT/m${m}_timesim.sdf] [nat $OUT/m${m}_ren.v.tmp] [nat $OUT/m${m}_ren.sdf.tmp]]"
    install $OUT/m${m}_ren.v.tmp $OUT/m${m}_ren.v
    install $OUT/m${m}_ren.sdf.tmp $OUT/m${m}_ren.sdf
    puts "   [py $s carry [nat $OUT/m${m}_ren.v] [nat $OUT/m${m}_ren.sdf] [nat $OUT/m${m}_simnet.v.carry] [nat $OUT/m${m}_simnet.sdf.tmp]]"
    # not in the Phase 4 flow: xsim drops the wire delays into multi-bit DSP / BRAM inputs; without them false hold violations at u_q1s
    puts "   [py [nat $root/scripts/sdf_add_vector_delays.py] [nat $OUT/m${m}_ren.v] [nat $OUT/m${m}_ren.sdf] [nat $OUT/m${m}_simnet.v.carry] [nat $OUT/m${m}_simnet.v.tmp] stagec_top]"
    file delete -force $OUT/m${m}_simnet.v.carry
    install $OUT/m${m}_simnet.v.tmp $OUT/m${m}_simnet.v
    install $OUT/m${m}_simnet.sdf.tmp $OUT/m${m}_simnet.sdf
}

# ------------------------------------------------------------------------------------------- files of one simulation
# testbench copy with the parameter values as defaults
proc tb_text {m nimg pps exp_done} {
    global root T0 SLOTS
    set t [read_file $root/tb/tb_stagec_power.v]
    foreach {old new} [list \
        "parameter MODE = 1, NIMG = 20, NCLS = 20;" "parameter MODE = $m, NIMG = $nimg, NCLS = 20;" \
        "parameter PERIOD_PS = 10000;"              "parameter PERIOD_PS = $pps;" \
        "parameter T0 = 3000, SLOT = 80000;"        "parameter T0 = $T0, SLOT = $SLOTS($m);" \
        "parameter EXP_DONE = 0;"                   "parameter EXP_DONE = $exp_done;" \
        "stagec_top #(.MODE(MODE)) dut ("           "stagec_top_ov #(.MODE(MODE)) dut ("] {
        set n [regexp -all "***=$old" $t]
        if {$n != 1} { error "testbench: '$old' found $n times, expected once" }
        set t [string map [list $old $new] $t]
    }
    return $t
}
# SAIF windows {name start_ns length_ns}, as in power_phase4.tcl
proc windows_for {m nimg period_ns bnd} {
    global T0 SLOTS
    lassign $bnd c1 c2 fc dn
    set w {}
    for {set k 0} {$k < $nimg} {incr k} {
        set s [expr {($T0 + $k * $SLOTS($m) - 0.5) * $period_ns}]     ;# run is sampled at rising edge e = time (e - 0.5) * P
        lappend w [list img${k}_conv1 [format %.3f $s] [format %.3f [expr {$c1 * $period_ns}]]]
        lappend w [list img${k}_conv2 [format %.3f [expr {$s + $c1 * $period_ns}]] [format %.3f [expr {($c2 - $c1) * $period_ns}]]]
        lappend w [list img${k}_fc    [format %.3f [expr {$s + $c2 * $period_ns}]] [format %.3f [expr {($dn - $c2) * $period_ns}]]]
    }
    return $w
}
# VCD sample windows for the gate: one image = five per layer; more images = one per layer and image, moving through the layer
proc vcds_for {nimg windows} {
    global VCDC ref_ns
    set v {}
    foreach w $windows {
        lassign $w name start len
        regexp {^img(\d+)_} $name -> k
        set room [expr {int(round($len / $ref_ns)) - $VCDC}]
        if {$nimg == 1} { set fr {0.0 0.25 0.5 0.75 1.0} } else { set fr [list [expr {double($k) / ($nimg - 1)}]] }
        set j 0
        foreach f $fr {
            lappend v [list ${name}_$j [expr {$start + int($room * $f) * $ref_ns + 2.5}] [expr {$VCDC * $ref_ns - 5.0}]]
            incr j
        }
    }
    return $v
}
proc run_text {windows vcds} {
    set o {}
    lappend o "current_scope /tb_stagec_power"
    lappend o {foreach p {MODE NIMG PERIOD_PS T0 SLOT EXP_DONE} { puts "PARAM $p [get_value -radix unsigned $p]" }}
    if {[llength $windows]} {
        lappend o "current_scope /tb_stagec_power/dut"
        # the inner signals of the carry model (CY4TD_*) are not nets of the design
        lappend o {set all [get_objects -r *]}
        lappend o {set objs {}}
        lappend o {foreach x $all { if {![string match {*CY4TD_*} $x]} { lappend objs $x } }}
        lappend o {catch { set f [get_objects -r -filter {NAME !~ "*CY4TD_*"} *]; if {[llength $f] == [llength $objs]} { set objs $f } }}
        lappend o {set dobjs {}; foreach x [get_objects *] { if {![string match {*CY4TD_*} $x]} { lappend dobjs $x } }}
        lappend o {puts "OBJECTS all [llength $all] saif [llength $objs] vcd [llength $dobjs]"}
    }
    lappend o "current_scope /"
    # events {time order command}; at the same time everything is closed before the next file is opened
    set ev {}
    foreach w $windows {
        lassign $w name start len
        lappend ev [list $start 2 "open_saif $name.saif; log_saif \$objs"] [list [expr {$start + $len}] 1 "close_saif"]
    }
    foreach w $vcds {
        lassign $w name start len
        lappend ev [list $start 3 "open_vcd $name.vcd; log_vcd \$dobjs"] [list [expr {$start + $len}] 0 "close_vcd"]
    }
    set t 0.0
    foreach e [lsort -real -index 0 [lsort -integer -index 1 $ev]] {
        lassign $e at order c
        if {$at - $t > 0.0005} { lappend o "run [format %.3f [expr {$at - $t}]] ns"; set t $at }
        lappend o $c
    }
    lappend o "run all" "puts DONE" "quit"
    return "[join $o "\n"]\n"
}
proc windows_text {m windows} {
    global T0 SLOTS
    set o [list "# MODE=$m SAIF windows (ns): name start length; start = run edge T0+k*SLOT (T0=$T0 SLOT=$SLOTS($m)), lengths from RTL c1/c2/done"]
    foreach w $windows { lappend o [join $w " "] }
    return "[join $o "\n"]\n"
}
# steps {name command log}
proc steps_for {m kind srcs sdf {mon {}}} {
    set glbl [nat [file join $::env(XILINX_VIVADO) data verilog src glbl.v]]
    set q {}; foreach s $srcs { lappend q "\"[nat $s]\"" }
    set q [join $q " "]
    switch -- $kind {
        rtl  { set c "-d RTL $q tb.v"; set e "tb_stagec_power -s snap" }
        sdf  { set c "$q tb.v [expr {$mon eq {} ? {} : "$mon.v "}]\"$glbl\""
               set e "--maxdelay -L simprims_ver -L secureip -transport_int_delays -pulse_r 0 -pulse_int_r 0 -pulse_e 0 -pulse_int_e 0 -sdfmax \"/tb_stagec_power/dut=[nat $sdf]\" tb_stagec_power [expr {$mon eq {} ? {} : "$mon "}]glbl -s snap" }
        zero { set c "$q tb.v \"$glbl\""; set e "-L unisims_ver -L secureip tb_stagec_power glbl -s snap" }
        default { error "unknown simulation kind $kind" }
    }
    return [list [list xvlog "\"[tool xvlog]\" $c" compile.log] \
                 [list xelab "\"[tool xelab]\" -debug typical $e" elab.log] \
                 [list xsim  "\"[tool xsim]\" snap -tclbatch run.tcl -onerror quit -onfinish quit -log xsim_run.log" sim.log]]
}
proc bat_text {sdir command log {extra {}}} {
    set o [list "@echo off" "cd /d \"[nat $sdir]\""]
    foreach x $extra { lappend o $x }
    lappend o "call $command < nul > $log 2>&1" "exit /b %errorlevel%"
    return "[join $o "\n"]\n"
}
proc run_bat {bat} {
    if {[catch {exec cmd /c [nat $bat]} out opt]} {
        set ec [dict get $opt -errorcode]
        return [expr {[lindex $ec 0] eq "CHILDSTATUS" ? [lindex $ec 2] : -1}]
    }
    return 0
}

# ------------------------------------------------------------------------------------------- results of one simulation
# list of problems; the boundaries c1 c2 fc done go to the variable bvar if the log has them (RTL run)
proc log_problems {sdir m nimg exp_done bvar} {
    upvar $bvar b
    set b {}
    set t [read_file $sdir/sim.log]
    if {![regexp {PWR_RESULT: mode=(\d+) images=(\d+) errs=(\d+) done_cycle=(\d+) (PASS|FAIL)} $t -> md ni e dc ok]} {
        return [list "no PWR_RESULT in $sdir/sim.log"]
    }
    set bad {}
    if {$ok ne "PASS" || $e != 0 || [regexp {PRED MISMATCH|SLOT ERROR|SCORE MISMATCH} $t]} { lappend bad "not bit-exact (errs=$e $ok)" }
    if {$md != $m || $ni != $nimg} { lappend bad "mode=$md images=$ni, expected $m and $nimg" }
    if {$dc != $exp_done} { lappend bad "done after $dc cycles, expected $exp_done" }
    if {[regexp {STAGEC_BOUND: mode=\d+ c1=(\d+) c2=(\d+) fc=(\d+) done=(\d+)} $t -> c1 c2 fc dn]} { set b [list $c1 $c2 $fc $dn] }
    return $bad
}
proc file_problems {sdir windows vcds} {
    set bad {}
    foreach {ext list} [list saif $windows vcd $vcds] {
        foreach w $list {
            set f $sdir/[lindex $w 0].$ext
            if {![file exists $f] || [file size $f] == 0} { lappend bad "missing or empty $f" }
        }
        set n [llength [glob -nocomplain $sdir/*.$ext]]
        if {$n != [llength $list]} { lappend bad "$n .$ext files, expected [llength $list]" }
    }
    return $bad
}

# One simulation, or a finished one checked again. Returns the boundaries (RTL run), stops the script on any problem.
#   kind rtl | sdf | zero; the gate runs for sdf
proc simulate {tag m kind nimg period_ns windows} {
    global OUT root DONE cmd SECS
    set sdir $OUT/sim_$tag
    set pps  [expr {int(round($period_ns * 1000))}]
    switch -- $kind {
        rtl  { set srcs [lsort [glob $root/rtl_nn/*.v]]; set sdf ""; set inputs $srcs; set exp 0 }
        sdf  { set srcs [list $OUT/m${m}_simnet.v]; set sdf $OUT/m${m}_simnet.sdf; set inputs [list $srcs $sdf]; set exp $DONE($m) }
        zero { set srcs [list $OUT/m${m}_funcsim.v]; set sdf ""; set inputs $srcs; set exp $DONE($m) }
    }
    set vcds [expr {$kind eq "sdf" ? [vcds_for $nimg $windows] : {}}]
    set steps [steps_for $m $kind $srcs $sdf]
    set files [list tb.v [tb_text $m $nimg $pps $exp] run.tcl [run_text $windows $vcds] windows.txt [windows_text $m $windows]]
    foreach s $steps { lappend files [lindex $s 0].bat [bat_text $sdir [lindex $s 1] [lindex $s 2]] }
    set mems [glob $root/board/mem_phase5/*.mem]
    foreach s {xvlog xelab xsim gate} { set SECS($tag,$s) "-" }

    # can the finished simulation be used?
    set why {}
    if {![file exists $sdir/sim.log]} {
        lappend why "no finished simulation"
    } else {
        foreach {f text} $files { if {[read_file $sdir/$f] ne $text} { lappend why "$f is different" } }
        foreach f $inputs { if {[file mtime $f] > [file mtime $sdir/compile.log]} { lappend why "[file tail $f] is newer" } }
        foreach f $mems {
            set g $sdir/[file tail $f]
            if {![file exists $g] || [read_bin $f] ne [read_bin $g]} { lappend why "[file tail $f] is different" }
        }
        set why [concat $why [log_problems $sdir $m $nimg $DONE($m) b] [file_problems $sdir $windows $vcds]]
    }
    if {[llength $why] == 0} {
        puts "   $tag: finished simulation used again (checked from its files)"
    } else {
        puts "   $tag: [join [lrange $why 0 4] {; }]"
        if {$cmd eq "power"} { error "power: $tag cannot be used, run -tclargs mode $m first" }
        if {[file exists $sdir]} {
            # a finished simulation is kept under another name, only an unfinished one is deleted
            if {[regexp {PWR_RESULT:} [read_file $sdir/sim.log]]} {
                set old ${sdir}_old_[clock format [clock seconds] -format %Y%m%d_%H%M%S]
                file rename $sdir $old
                puts "   $tag: older simulation kept in $old"
            } else {
                file delete -force $sdir
            }
        }
        file mkdir $sdir
        foreach f $mems { file copy -force $f $sdir/ }
        foreach {f text} $files { write_file $sdir/$f $text }
        foreach s $steps {
            lassign $s name command log
            set t1 [clock seconds]
            set rc [run_bat $sdir/$name.bat]
            set SECS($tag,$name) [expr {[clock seconds] - $t1}]
            puts "   $tag: $name $SECS($tag,$name) s"
            if {$rc != 0} {
                puts "---- tail of $sdir/$log ----\n[tail_of $sdir/$log 30]"
                error "$tag: $name failed (code $rc)"
            }
        }
        set bad [concat [log_problems $sdir $m $nimg $DONE($m) b] [file_problems $sdir $windows $vcds]]
        if {[llength $bad]} {
            puts "---- tail of $sdir/sim.log ----\n[tail_of $sdir/sim.log 30]"
            error "$tag: [join $bad {; }]"
        }
    }
    puts "PWRG_CHECK: $tag bit-exact on $nimg image(s), done $DONE($m)"
    if {$kind eq "sdf"} { gate $tag $m $nimg $pps }
    return $b
}

# compares the simulation with Vivado's SDF; anything but PASS stops the script, the simulation stays
proc gate {tag m nimg pps} {
    global OUT root PY T0 SLOTS DONE VCDC RST_CYC SECS
    set sdir $OUT/sim_$tag
    set c "\"[nat $PY]\" -I \"[nat $root/scripts/check_sdf_cnn.py]\" --netlist \"[nat $OUT/m${m}_ren.v]\" --sdf \"[nat $OUT/m${m}_ren.sdf]\""
    append c " --elab elab.log --sim sim.log --vcd . --saif . --windows windows.txt --mode $m --nimg $nimg --period_ps $pps"
    append c " --t0_cyc $T0 --slot $SLOTS($m) --exp_done $DONE($m) --t0_reset [expr {$RST_CYC * $pps}] --vcd_cycles $VCDC"
    append c " --label $tag --report gate_report.txt"
    file delete -force $sdir/gate.log $sdir/gate_report.txt $OUT/gate/$tag.txt
    write_file $sdir/gate.bat [bat_text $sdir $c gate.log {"set PYTHONHOME=" "set PYTHONPATH="}]
    set t1 [clock seconds]
    set rc [run_bat $sdir/gate.bat]
    set SECS($tag,gate) [expr {[clock seconds] - $t1}]
    set t [string trimright [read_file $sdir/gate.log]]
    if {[file exists $sdir/gate_report.txt]} { file copy -force $sdir/gate_report.txt $OUT/gate/$tag.txt }
    set last [lindex [split $t "\n"] end]
    if {$rc != 0 || [regexp -all -line {^SDF_GATE:} $t] != 1 || ![string match "SDF_GATE: PASS *" $last]} {
        puts "---- gate report $tag ----\n$t"
        error "$tag: the gate did not pass (code $rc); no power analysis. The simulation is kept in $sdir"
    }
    puts "   $tag: $last ($SECS($tag,gate) s)"
}

# problems of a finished pin simulation: parameters, end marker, VCD files
proc pins_problems {sdir params nvcd} {
    set bad {}
    set t [read_file $sdir/sim.log]
    foreach {p v} $params {
        if {![regexp -line "^PARAM $p $v\\s*\$" $t]} { lappend bad "parameter $p is not $v in the simulation" }
    }
    if {![regexp -line {^PINS_RUN_DONE} $t]} { lappend bad "the simulation did not reach its end" }
    set n 0
    foreach f [glob -nocomplain $sdir/*.vcd] { if {[file size $f] > 0} { incr n } }
    if {$n != $nvcd} { lappend bad "$n VCD files, expected $nvcd" }
    return $bad
}
# Separate run for the wire delays at the input pins of clocked cells. The SAIF runs are not touched.
proc pins_flow {m bnd} {
    global OUT root PY T0 SLOTS DONE RST_CYC ref_ns
    set sdir $OUT/sim_pins_m$m
    set pps  [expr {int(round($ref_ns * 1000))}]
    # VCD windows {start_ns end_ns}: weight load, start of conv1, end of conv1, inside conv2, end of conv2.
    # MODE 2: 157800, 200000 and 253000 ns; the same places relative to the layers in MODE 1
    lassign $bnd c1 c2
    set s  [expr {($T0 - 0.5) * $ref_ns}]
    set e1 [expr {$s + $c1 * $ref_ns}]
    set e2 [expr {$s + $c2 * $ref_ns}]
    set w  [list {1000 3000} {30000 32000}]
    foreach {at len} [list [expr {$e1 - 935}] 2200 [expr {$e1 + 0.4347 * ($e2 - $e1)}] 2000 [expr {$e2 - 665}] 3000] {
        set at [expr {int(round($at / 100.0)) * 100}]
        lappend w [list $at [expr {$at + $len}]]
    }
    puts "PINS: VCD windows (ns): $w"
    set c [nat $root/scripts/check_sdf_pins.py]
    set in [list --netlist [nat $OUT/m${m}_ren.v] --sdf [nat $OUT/m${m}_ren.sdf]]
    set mon $OUT/m${m}_pinmon.v
    puts "   [py $c gen {*}$in --mon [nat $mon]]"
    set o [list "current_scope /tb_stagec_power" \
        {foreach p {MODE NIMG PERIOD_PS T0 SLOT EXP_DONE} { puts "PARAM $p [get_value -radix unsigned $p]" }} \
        "current_scope /" {set dobjs {}; foreach x [get_objects /tb_stagec_power/dut/*] { if {![string match {*CY4TD_*} $x]} { lappend dobjs $x } }} {set pobjs [get_objects /pinmon/*]} \
        {puts "OBJECTS nets [llength $dobjs] pins [llength $pobjs]"}]
    set t 0; set j 0
    foreach x $w {
        lassign $x a b
        lappend o "run [expr {$a - $t}] ns" "open_vcd w$j.vcd; log_vcd \$dobjs; log_vcd \$pobjs" "run [expr {$b - $a}] ns" "close_vcd"
        set t $b; incr j
    }
    set inputs [list $OUT/m${m}_simnet.v $OUT/m${m}_simnet.sdf]
    set steps [steps_for $m sdf [lrange $inputs 0 0] [lindex $inputs 1] pinmon]
    set files [list tb.v [tb_text $m 1 $pps $DONE($m)] run.tcl "[join [concat $o [list {puts "PINS_RUN_DONE"} quit]] "\n"]\n"]
    foreach x $steps { lappend files [lindex $x 0].bat [bat_text $sdir [lindex $x 1] [lindex $x 2]] }
    set copies [concat [list $mon pinmon.v] [join [lmap f [glob $root/board/mem_phase5/*.mem] { list $f [file tail $f] }]]]
    set params [list MODE $m NIMG 1 PERIOD_PS $pps T0 $T0 SLOT $SLOTS($m) EXP_DONE $DONE($m)]

    # can the finished simulation be used?
    set why {}
    if {![file exists $sdir/sim.log]} {
        lappend why "no finished simulation"
    } else {
        foreach {f text} $files { if {[read_file $sdir/$f] ne $text} { lappend why "$f is different" } }
        foreach f $inputs { if {[file mtime $f] > [file mtime $sdir/compile.log]} { lappend why "[file tail $f] is newer" } }
        foreach {f g} $copies { if {![file exists $sdir/$g] || [read_bin $f] ne [read_bin $sdir/$g]} { lappend why "$g is different" } }
        set why [concat $why [pins_problems $sdir $params [llength $w]]]
    }
    if {![llength $why]} {
        puts "   pins_m$m: finished simulation used again (checked from its files)"
    } else {
        puts "   pins_m$m: [join [lrange $why 0 4] {; }]"
        file delete -force $sdir
        file mkdir $sdir
        foreach {f g} $copies { file copy -force $f $sdir/$g }
        foreach {f text} $files { write_file $sdir/$f $text }
        foreach x $steps {
            lassign $x name command log
            set t1 [clock seconds]
            set rc [run_bat $sdir/$name.bat]
            puts "   pins_m$m: $name [expr {[clock seconds] - $t1}] s"
            if {$rc != 0} { puts "---- tail of $sdir/$log ----\n[tail_of $sdir/$log 30]"; error "pins_m$m: $name failed (code $rc)" }
        }
        set bad [pins_problems $sdir $params [llength $w]]
        if {[llength $bad]} { error "pins_m$m: [join $bad {; }]" }
    }
    set c "\"[nat $PY]\" -I \"$c\" check --netlist \"[nat $OUT/m${m}_ren.v]\" --sdf \"[nat $OUT/m${m}_ren.sdf]\" --mon pinmon.v"
    append c " --elab elab.log --sim sim.log --vcd . --nvcd [llength $w] --t0_reset [expr {$RST_CYC * $pps}]"
    append c " --label pins_m$m --report pins_report.txt"
    file delete -force $sdir/pins_report.txt $sdir/check.log
    set sha [pins_sha $m]
    write_file $sdir/check.bat [bat_text $sdir $c check.log {"set PYTHONHOME=" "set PYTHONPATH="}]
    set rc [run_bat $sdir/check.bat]
    set t [string trimright [read_file $sdir/check.log]]
    if {[file exists $sdir/pins_report.txt]} {
        # hashes first, so that the result stays the last line
        write_file $OUT/gate/pins_m$m.txt "[join $sha "\n"]\n[read_file $sdir/pins_report.txt]"
    }
    puts "[join $sha "\n"]\n$t"
    if {$rc != 0 || ![string match "SDF_PINS: PASS *" [lindex [split $t "\n"] end]]} { error "pins_m$m: the pin check did not pass (code $rc)" }
}

# ------------------------------------------------------------------------------------------- power
proc dyn_of {txt} {
    array set r {}
    foreach {k row} {Dyn {Dynamic \(W\)} Clocks Clocks Logic {Slice Logic} Signals Signals BRAM {Block RAM} DSP DSPs} {
        set r($k) 0.0
        if {[regexp "\\|\\s*$row\\s*\\|\\s*(<?)\\s*(\[0-9.\]+)" $txt -> lt v]} { set r($k) [expr {$lt eq "<" ? 0.0005 : $v}] }
    }
    return [array get r]
}
proc static_of {txt what} {
    if {![regexp {\|\s*Device Static \(W\)\s*\|\s*([0-9.]+)} $txt -> v]} { error "no Device Static in $what" }
    return $v
}
proc power_mode {m bnd} {
    global OUT root LAYERS NIMG comp ana_ns scale tj_c SLOTS
    array set PW {}
    puts "== MODE=$m: report_power (66 windows)"
    open_checkpoint $OUT/impl_m$m.dcp
    create_clock -period $ana_ns -name clk [get_ports clk]
    catch {set_operating_conditions -junction_temp $tj_c}
    set nwin 0
    foreach {run f nimg} [list sdf $comp $NIMG zd10 $comp 1 zd05 1 1] {
        for {set k 0} {$k < $nimg} {incr k} {
            foreach L $LAYERS {
                incr nwin
                set what "MODE=$m $run img$k $L"
                set raw $OUT/sim_m${m}_$run/img${k}_$L.saif
                set org $OUT/power/m${m}_${run}_img${k}_${L}_names.saif
                set ps  $OUT/power/m${m}_${run}_img${k}_$L.saif
                set t1 [clock milliseconds]
                py [nat $root/scripts/sdf_flat_names.py] restore [nat $raw] [nat $org]
                py [nat $root/scripts/saif_prep.py] [nat $org] [nat $ps] $f
                set t2 [clock milliseconds]
                reset_switching_activity -all
                read_saif -strip_path tb_stagec_power/dut $ps
                set txt [report_power -return_string]
                set t3 [clock milliseconds]
                if {![regexp {Design Nets Matched\s*\|\s*[0-9.<]+%\s*\((\d+)/(\d+)\)} $txt -> a b] || $b == 0} { error "$what: no 'Design Nets Matched'" }
                set mt [expr {100.0 * $a / $b}]
                if {$mt < 99} { error "$what: only $a of $b nets matched" }
                write_file $OUT/power/m${m}_${run}_img${k}_${L}_power.rpt "$txt\n"
                set rr {}
                foreach {kk v} [dyn_of $txt] { lappend rr $kk [expr {$v * 1000.0 * $scale}] }
                if {[dict get $rr Dyn] <= 0} { error "$what: no dynamic power" }
                lappend rr StaticW [static_of $txt $what]
                set PW($m,$run,$k,$L) $rr
                set PW($m,$run,$k,$L,match) $mt
                set PW($m,$run,$k,$L,nets) [list $a $b]
                puts [format "PWRG_WIN: %2d m%d %-4s img%-2d %-5s Dyn %8.3f mW  matched %d/%d  prep %.1f s  power %.1f s" $nwin $m $run $k $L \
                    [dict get $rr Dyn] $a $b [expr {($t2 - $t1) / 1000.0}] [expr {($t3 - $t2) / 1000.0}]]
                file delete -force $org $ps
            }
        }
    }
    close_design
    set o [list "array set B [list [list $m $bnd]]" "array set PW [list [array get PW]]" "set SLOT_USED($m) $SLOTS($m)"]
    write_file $OUT/energy_m$m.tcl.tmp "[join $o "\n"]\n"
    file rename -force $OUT/energy_m$m.tcl.tmp $OUT/energy_m$m.tcl
    puts "PWRG_SAVED: $OUT/energy_m$m.tcl"
}

# ------------------------------------------------------------------------------------------- flow of one mode
proc flow {m} {
    global OUT cmd NIMG ref_ns ana_ns DONE SECS
    set smoke [expr {$cmd in {smoke pins}}]                ;# one image, no power
    set nimg  [expr {$smoke ? 1 : $NIMG}]
    set pre   [expr {$smoke ? "smoke_m$m" : "m$m"}]
    # a rerun that fails must not leave the old energies for "summary"
    if {!$smoke && [file exists $OUT/energy_m$m.tcl]} {
        file rename -force $OUT/energy_m$m.tcl $OUT/energy_m$m.prev.tcl
        puts "== MODE=$m: older results moved to energy_m$m.prev.tcl"
    }
    puts "== MODE=$m: inputs (routed design of build/power_phase5)"
    copy_inputs $m
    make_simnet $m
    puts "== MODE=$m: RTL simulation (layer boundaries), $nimg image(s)"
    set b [simulate ${pre}_rtl $m rtl $nimg $ref_ns {}]
    if {[llength $b] != 4 || [lindex $b 3] != $DONE($m)} { error "MODE=$m: RTL log has no usable STAGEC_BOUND ($b)" }
    puts "PWRG_BOUND: mode=$m c1=[lindex $b 0] c2=[lindex $b 1] fc=[lindex $b 2] done=[lindex $b 3]"
    if {$cmd eq "pins"} {
        puts "== MODE=$m: wire delays at the input pins of clocked cells"
        pins_flow $m $b
        return
    }
    puts "== MODE=$m: post-route simulation with cell delays @ 10 ns, $nimg image(s)"
    simulate ${pre}_sdf $m sdf $nimg $ref_ns [windows_for $m $nimg $ref_ns $b]
    if {$smoke} {
        set t [read_file $OUT/sim_${pre}_sdf/sim.log]
        puts "SMOKE: seconds per step ('-' = finished simulation used again)"
        foreach r {rtl sdf} { foreach s {xvlog xelab xsim gate} {
            puts [format "   %-14s %-6s %6s" ${pre}_$r $s $SECS(${pre}_$r,$s)]
        } }
        if {[regexp {\$finish called at time : (\d+) (ps|ns|us)} $t -> v u]} {
            set ns [expr {$v * [dict get {ps 0.001 ns 1.0 us 1000.0} $u]}]
            puts "SMOKE: simulated cycles with cell delays [expr {int(round($ns / $ref_ns))}]"
        }
        if {[regexp -line {xsimkernel Simulation Memory Usage.*$} $t x]} { puts "SMOKE: [string trim $x]" }
        puts "SMOKE: PASS MODE=$m, no power analysis"
        return
    }
    puts "== MODE=$m: zero-delay @ 10 ns and @ $ana_ns ns, img0 (compression check)"
    simulate m${m}_zd10 $m zero 1 $ref_ns [windows_for $m 1 $ref_ns $b]
    simulate m${m}_zd05 $m zero 1 $ana_ns [windows_for $m 1 $ana_ns $b]
    power_mode $m $b
    puts "PWRG_DONE: MODE=$m"
}

# ------------------------------------------------------------------------------------------- summary
# results go to the global arrays <v>PW and <v>B, v = new or old. The old reports give the static power of the old run.
proc load_energy {v dir m} {
    global LAYERS NIMG
    upvar #0 ${v}PW gp ${v}B gb
    set f $dir/energy_m$m.tcl
    if {![file exists $f]} { return 0 }
    array set PW {}; array set B {}
    eval [read_file $f]
    foreach {run nimg} [list sdf $NIMG zd10 1 zd05 1] {
        for {set k 0} {$k < $nimg} {incr k} {
            foreach L $LAYERS {
                if {![info exists PW($m,$run,$k,$L)]} { error "$f: no result for $run img$k $L" }
                if {![dict exists $PW($m,$run,$k,$L) StaticW]} {
                    set r $dir/power/m${m}_${run}_img${k}_${L}_power.rpt
                    dict set PW($m,$run,$k,$L) StaticW [static_of [read_file $r] $r]
                }
            }
        }
    }
    array set gp [array get PW]
    array set gb [array get B]
    return 1
}
proc g {v m run k L key} { upvar #0 ${v}PW P; return [dict get $P($m,$run,$k,$L) $key] }
proc cycles {v m L} {
    upvar #0 ${v}B B
    lassign $B($m) c1 c2 fc dn
    return [expr {$L eq "conv1" ? $c1 : $L eq "conv2" ? $c2 - $c1 : $dn - $c2}]
}
# mean power (mW) over the images, and energy (nJ) = mW x cycles x 10 ns / 1000
proc pmean {v m L key} {
    global NIMG
    set s 0.0
    for {set k 0} {$k < $NIMG} {incr k} { set s [expr {$s + [g $v $m sdf $k $L $key]}] }
    return [expr {$s / $NIMG}]
}
proc en {v m L key} { return [expr {[pmean $v $m $L $key] * [cycles $v $m $L] * $::ref_ns / 1000.0}] }
proc en_static {v m L} { return [expr {1000.0 * [en $v $m $L StaticW]}] }
proc total {fn v m args} { set s 0.0; foreach L $::LAYERS { set s [expr {$s + [$fn $v $m $L {*}$args]}] }; return $s }
proc pct {new old} { if {$old == 0} { return "-" }; return "[format %+.1f [expr {100.0 * ($new - $old) / $old}]]%" }
proc f2 {x} { return [format %.2f $x] }
proc f3 {x} { return [format %.3f $x] }
proc s2 {x} { return [format %+.2f $x] }
proc s3 {x} { return [format %+.3f $x] }

proc summary {} {
    global OUT REF LAYERS PARTS NIMG comp ref_ns scale
    set have {}
    foreach m {1 2} { if {[load_energy new $OUT $m]} { lappend have $m } }
    if {![llength $have]} { error "summary: no energy_m1.tcl or energy_m2.tcl in $OUT" }
    # the energies must belong to a simulation that passed the gate
    foreach m $have {
        set log $OUT/sim_m${m}_sdf/sim.log
        if {![file exists $log] || [file mtime $OUT/energy_m$m.tcl] <= [file mtime $log]} {
            error "summary: energy_m$m.tcl is not newer than $log; run -tclargs power mode $m"
        }
        foreach f [list m${m}_ren.v m${m}_ren.sdf m${m}_simnet.v m${m}_simnet.sdf] {
            if {![file exists $OUT/$f] || [file mtime $OUT/$f] > [file mtime $OUT/sim_m${m}_sdf/compile.log]} {
                error "summary: $f is missing or newer than the full simulation; run -tclargs mode $m"
            }
        }
        set last [lindex [split [string trimright [read_file $OUT/gate/m${m}_sdf.txt]] "\n"] end]
        if {![string match "SDF_GATE: PASS *" $last]} { error "summary: $OUT/gate/m${m}_sdf.txt does not end in SDF_GATE: PASS" }
        puts "MODE=$m: $last"
    }
    # the pin check of both modes must have passed on the same renamed netlist and SDF as the full simulation
    foreach m {1 2} {
        set f $OUT/gate/pins_m$m.txt
        set t [string trimright [read_file $f]]
        set last [lindex [split $t "\n"] end]
        if {[regexp -all -line {^SDF_PINS:} $t] != 1 || ![string match "SDF_PINS: PASS *" $last]} {
            error "summary: $f is missing or does not end in its only SDF_PINS line with PASS; run -tclargs pins $m"
        }
        set was [regexp -all -inline -line {^PINS_SHA256: .*$} $t]
        if {$was ne [pins_sha $m]} { error "summary: $f was made from another m${m}_ren.v / m${m}_ren.sdf; run -tclargs pins $m" }
        puts "MODE=$m: $last"
    }
    foreach m $have { if {![load_energy old $REF $m]} { error "summary: missing $REF/energy_m$m.tcl" } }
    set both [expr {[llength $have] == 2}]
    upvar #0 newPW PW newB NB oldB OB

    puts ""
    puts "================ Whole-CNN energy, post-route simulation with cell delays, gated ================"
    puts "Power = VIVADO REPORT (report_power) scaled to 100 MHz, mW. Energy = COMPUTED, power x cycles x 10 ns, nJ. Mean of $NIMG images."
    puts "NEW = [file tail $OUT]. OLD = Phase 4, gated (same method, other design and other weights)."
    foreach m $have {
        puts "MODE=$m layer ends (cycles, c1 c2 fc done): new $NB($m)   old $OB($m)"
        if {$NB($m) ne $OB($m)} { puts "   NOTE: the cycle counts differ, so the energies are not directly comparable" }
    }
    set low {}
    foreach key [array names PW *,match] { lappend low [list $PW($key) $key] }
    set x [lindex [lsort -real -index 0 $low] 0]
    set key [string range [lindex $x 1] 0 end-6]
    puts "Lowest net match: [f2 [lindex $x 0]]% = [join $PW($key,nets) /] ($key)"

    puts "\nC1. Compression check, img0, zero delay: dynamic power (mW) simulated @0.5 ns and @10 ns compressed /$comp"
    foreach m $have { foreach L $LAYERS {
        set a [g new $m zd05 0 $L Dyn]; set b [g new $m zd10 0 $L Dyn]
        puts [format "   MODE=%d %-5s %9s %9s  diff %s" $m $L [f3 $a] [f3 $b] [s3 [expr {$b - $a}]]]
    } }
    puts "\nC2. Dynamic power per layer (mW), window (cycles) and energy (nJ)"
    foreach m $have { foreach L $LAYERS {
        puts [format "   MODE=%d %-5s P %8s mW x %6d cycles -> E %9s nJ" $m $L [f3 [pmean new $m $L Dyn]] [cycles new $m $L] [f2 [en new $m $L Dyn]]]
    } }
    puts "\nC3. Dynamic energy per inference (nJ), 2:4 against dense"
    if {$both} {
        foreach L $LAYERS {
            set a [en new 1 $L Dyn]; set b [en new 2 $L Dyn]
            puts [format "   %-6s dense %9s   2:4 %9s   %8s" $L [f2 $a] [f2 $b] [pct $b $a]]
        }
        set a [total en new 1 Dyn]; set b [total en new 2 Dyn]
        puts [format "   %-6s dense %9s   2:4 %9s   %8s" TOTAL [f2 $a] [f2 $b] [pct $b $a]]
    } else { puts "   (needs both modes)" }
    puts "\nC4. img0 by component (mW)"
    puts [format "   %-6s %-5s %8s %8s %8s %8s %8s %8s" MODE layer {*}$PARTS]
    foreach m $have { foreach L $LAYERS {
        set row {}; foreach p $PARTS { lappend row [f3 [g new $m sdf 0 $L $p]] }
        puts [format "   %-6s %-5s %8s %8s %8s %8s %8s %8s" $m $L {*}$row]
    } }
    puts "\nC5. Clocks row (mW) and dynamic power (mW)"
    foreach m $have { foreach L $LAYERS {
        puts [format "   MODE=%d %-5s %8s  (%8s)" $m $L [f3 [pmean new $m $L Clocks]] [f3 [pmean new $m $L Dyn]]]
    } }

    set hd "   %-6s %-6s %10s %10s %10s %9s"
    puts "\nN1. OLD against NEW: dynamic energy per inference (nJ)"
    puts [format $hd MODE layer old new diff change]
    foreach m $have {
        foreach L $LAYERS {
            set a [en old $m $L Dyn]; set b [en new $m $L Dyn]
            puts [format $hd $m $L [f2 $a] [f2 $b] [s2 [expr {$b - $a}]] [pct $b $a]]
        }
        set a [total en old $m Dyn]; set b [total en new $m Dyn]
        puts [format $hd $m TOTAL [f2 $a] [f2 $b] [s2 [expr {$b - $a}]] [pct $b $a]]
    }
    if {$both} {
        puts "   2:4 against dense: total old [pct [total en old 2 Dyn] [total en old 1 Dyn]], new [pct [total en new 2 Dyn] [total en new 1 Dyn]]"
        foreach L $LAYERS { puts "      $L: old [pct [en old 2 $L Dyn] [en old 1 $L Dyn]], new [pct [en new 2 $L Dyn] [en new 1 $L Dyn]]" }
    }

    puts "\nN2. Energy with static power (nJ); static = Device Static of the reports x cycles x 10 ns"
    puts [format $hd MODE part old new diff change]
    foreach m $have {
        foreach v {old new} { set d($v) [total en $v $m Dyn]; set s($v) [total en_static $v $m]; set all($v,$m) [expr {$d($v) + $s($v)}] }
        puts [format $hd $m static [f2 $s(old)] [f2 $s(new)] [s2 [expr {$s(new) - $s(old)}]] [pct $s(new) $s(old)]]
        puts [format $hd $m sum [f2 $all(old,$m)] [f2 $all(new,$m)] [s2 [expr {$all(new,$m) - $all(old,$m)}]] [pct $all(new,$m) $all(old,$m)]]
        set sw {}
        foreach v {old new} { foreach L $LAYERS { lappend sw "$v $L [format %.4f [pmean $v $m $L StaticW]]" } }
        puts "      Device Static (W, mean): [join $sw {, }]"
    }
    if {$both} {
        # limits fixed before the run by the user
        set lim [expr {0.9 * 25881.88}]; set dy [expr {100.0 * ([total en new 2 Dyn] / [total en new 1 Dyn] - 1)}]
        puts "PHASE5_GATE 1: 2:4 energy with static [f2 $all(new,2)] nJ, limit [f2 $lim] nJ (10% below Phase 4, 25881.88 nJ): [expr {$all(new,2) <= $lim ? {PASS} : {FAIL}}]"
        puts "PHASE5_GATE 2: 2:4 against dense, dynamic [f3 $dy]%, limit -27.1%: [expr {$dy <= -27.1 ? {PASS} : {FAIL}}]"
    }
    if {$both} { puts "   2:4 against dense, with static: old [pct $all(old,2) $all(old,1)], new [pct $all(new,2) $all(new,1)]" }

    puts "\nN3. Mean power by component (mW), then energy per inference by component (nJ)"
    puts [format "   %-6s %-6s %-8s %10s %10s %10s %9s" MODE layer part old new diff change]
    foreach m $have {
        foreach L $LAYERS { foreach p $PARTS {
            set a [pmean old $m $L $p]; set b [pmean new $m $L $p]
            puts [format "   %-6s %-6s %-8s %10s %10s %10s %9s" $m $L $p [f3 $a] [f3 $b] [s3 [expr {$b - $a}]] [pct $b $a]]
        } }
        foreach p $PARTS {
            set a [total en old $m $p]; set b [total en new $m $p]
            puts [format "   %-6s %-6s %-8s %10s %10s %10s %9s" $m "E(nJ)" $p [f2 $a] [f2 $b] [s2 [expr {$b - $a}]] [pct $b $a]]
        }
    }

    puts "\nN4. Glitch power of img0 (mW) = simulation with cell delays - zero delay"
    puts [format "   %-6s %-6s %-8s %9s %9s %9s %9s %9s" MODE layer part "zero new" "glitch old" "of zero" "glitch new" "of zero"]
    foreach m $have { foreach L $LAYERS { foreach p $PARTS {
        set zo [g old $m zd10 0 $L $p]; set zn [g new $m zd10 0 $L $p]
        set go [expr {[g old $m sdf 0 $L $p] - $zo}]; set gn [expr {[g new $m sdf 0 $L $p] - $zn}]
        puts [format "   %-6s %-6s %-8s %9s %9s %9s %9s %9s" $m $L $p [f3 $zn] [s3 $go] [pct [expr {$zo + $go}] $zo] [s3 $gn] [pct [expr {$zn + $gn}] $zn]]
    } } }

    puts "\nN5. One step of the power report: 1 mW at the 0.5 ns analysis clock = [f3 $scale] mW at 100 MHz. As energy (nJ):"
    puts [format "   %-6s %-6s %10s %12s  %s" MODE layer "one step" "N1 |diff|" "verdict"]
    foreach m $have {
        foreach L [concat $LAYERS TOTAL] {
            if {$L eq "TOTAL"} {
                set c 0; foreach x $LAYERS { incr c [cycles new $m $x] }
                set df [expr {abs([total en new $m Dyn] - [total en old $m Dyn])}]
            } else {
                set c [cycles new $m $L]
                set df [expr {abs([en new $m $L Dyn] - [en old $m $L Dyn])}]
            }
            set st [expr {$scale * $c * $ref_ns / 1000.0}]
            puts [format "   %-6s %-6s %10s %12s  %s" $m $L [f2 $st] [f2 $df] [expr {$df < $st ? "smaller than one step" : "one step or more"}]]
        }
    }
    puts "\nReports: $OUT/power/*_power.rpt, gate reports: $OUT/gate/*.txt"
    puts "SUMMARY: DONE"
}

array set SECS {}
array set newPW {}; array set newB {}; array set oldPW {}; array set oldB {}
# a file called HOLD in the output folder makes MODE 2 wait before it starts (used to let other Vivado jobs go first)
if {$cmd eq "mode" && $M == 2} { while {[file exists $OUT/HOLD]} { after 5000 } }
if {$cmd eq "summary"} { summary } else { flow $M }
