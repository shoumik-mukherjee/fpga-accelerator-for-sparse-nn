# scripts/make_project.tcl -- Vivado project: vivado_proj/sparse_nn_accel.xpr (xc7a35tcpg236-1)
#
# Create the project (no synthesis, no implementation; about a minute):
#   vivado -mode batch -nojournal -log vivado_proj_create.log -source scripts/make_project.tcl
#   vivado -mode batch -nojournal -log vivado_proj_create.log -source scripts/make_project.tcl -tclargs force
#     (force: delete an existing vivado_proj/ first; it only holds generated files)
# Optional, after creating it: synthesis + implementation inside the project (no bitstream):
#   vivado -mode batch -nojournal -log vivado_proj_impl.log -source scripts/make_project.tcl -tclargs impl
#
# Project contents (repo files are REFERENCED with add_files, not copied: the repo stays the source of truth):
#   sources_1  rtl_nn/*.v + board/rtl/*.v, top basys3_stagec (the Stage C board top); board/mem/*.mem (Memory Files:
#              used by synthesis and copied into every simulation run directory)
#   constrs_1  board/basys3.xdc
#   sim_1      (active) tb/tb_stagec_cores.v, top tb_stagec_cores, no generic (default NIMG = 20; with a generic
#              the top scope becomes the escaped "\tb_stagec_cores(NIMG=1) " and plain paths fail); the 7 golden dumps it reads
#              (q0, q1_d, q1_s, c1_d, c1_s, c2_d, c2_s .mem); xsim.simulate.custom_tcl = scripts/sim_waves.tcl;
#              xsim.view = vivado_proj/sparse_nn_accel.wcfg (copied from scripts/sparse_nn_accel.wcfg)
#   sim_2      board/tb/tb_board_stagec.v (top) + board/tb/tb_board_stagec_uart.v: the full basys3_stagec board top
# The golden dumps are the one exception to "reference, don't copy": the testbench reads them under other names
# (q1_d.mem = vivado_nn24/stagec/board/dense/q1.mem, ...), so they are copied, all 20 images (the testbench loops over
# NIMG = 20 images; image-0-only data would leave images 1..19 unloaded), to vivado_proj/sim_data/ (same as the
# regression's staging).
# vivado_nn24/ is generated (python/cnn_24.py --task mix20 --stagec), so this does not duplicate repo files.
#
# Run settings follow board/build_board_stagec.tcl (non-project: synth_design, opt_design, place_design,
# route_design, all with default directives): synth_1 = Vivado Synthesis Defaults, impl_1 = Vivado Implementation
# Defaults with the steps that script does not run switched off (power_opt, post-place and post-route phys_opt)
# and no automatic incremental checkpoints.

set part xc7a35tcpg236-1
set root [file normalize [file join [file dirname [info script]] ..]]
cd $root
set pdir [file join $root vivado_proj]
set xpr  [file join $pdir sparse_nn_accel.xpr]
set mode [lindex $argv 0]

proc need {f hint} { if {![file exists $f]} { error "PROJ: missing [file tail $f] ($f): $hint" } }

# ------------------------------------------------------------------ optional: synthesis + implementation
if {$mode eq "impl"} {
    if {![file exists $xpr]} { error "PROJ: $xpr not found; create it first (no -tclargs)" }
    open_project $xpr
    reset_run synth_1
    puts "PROJ: launching synth_1 + impl_1 (to route_design, no bitstream) ..."
    launch_runs impl_1 -jobs 4
    wait_on_run impl_1
    foreach r {synth_1 impl_1} { puts "PROJ: $r status: [get_property STATUS [get_runs $r]]" }
    if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} { error "PROJ: impl_1 did not complete, see $pdir/sparse_nn_accel.runs/impl_1/runme.log" }
    open_run impl_1
    set rep [file join $pdir reports]
    file mkdir $rep
    report_utilization    -file $rep/util.rpt
    report_timing_summary -file $rep/timing.rpt
    report_drc            -file $rep/drc.rpt
    set wns [get_property SLACK [get_timing_paths -delay_type max -max_paths 1]]
    set whs [get_property SLACK [get_timing_paths -delay_type min -max_paths 1]]
    set lat [llength [get_cells -quiet -hier -filter {PRIMITIVE_TYPE =~ REGISTER.LATCH.*}]]
    set cnt {}
    foreach {lbl flt} {LUT {REF_NAME =~ LUT*} FF {REF_NAME =~ FD*} DSP {REF_NAME == DSP48E1} BRAM {REF_NAME =~ RAMB*}} {
        lappend cnt "$lbl=[llength [get_cells -quiet -hier -filter $flt]]"
    }
    puts "PROJ_IMPL: $cnt latches=$lat WNS=$wns WHS=$whs (100 MHz)"
    puts "PROJ_IMPL: reports in $rep (util.rpt, timing.rpt, drc.rpt)"
    close_project
    return
}

# ------------------------------------------------------------------ create the project (no runs launched)
set rtl  [lsort [concat [glob rtl_nn/*.v] [glob board/rtl/*.v]]]
set mems [lsort [glob board/mem/*.mem]]
need board/rtl/basys3_stagec.v "Stage C board top"
need board/basys3.xdc "board constraints"
need tb/tb_stagec_cores.v "sim_1 testbench"
need board/tb/tb_board_stagec.v "sim_2 testbench"
need board/tb/tb_board_stagec_uart.v "sim_2 UART testbench"
need scripts/sim_waves.tcl "sim_1 waveform script"
need scripts/sparse_nn_accel.wcfg "sim_1 saved wave view"
foreach f {wd w24 idx24 sc_wd sc_w24 sc_idx24 sc_bias_d sc_bias_s sc_rq_d sc_rq_s biasd biass labels sc_pix expect scores} {
    need board/mem/$f.mem "run: python python/cnn_24.py --task mix20 --board --stagec"
}
set gold [file join $root vivado_nn24 stagec board]
set dumps {q0.mem q0.mem  dense/q1.mem q1_d.mem  s24/q1.mem q1_s.mem
           dense/c1acc.mem c1_d.mem  s24/c1acc.mem c1_s.mem  dense/c2acc.mem c2_d.mem  s24/c2acc.mem c2_s.mem}
foreach {src dst} $dumps { need $gold/$src "run: python python/cnn_24.py --task mix20 --stagec" }

if {[file exists $pdir]} {
    if {$mode ne "force"} { error "PROJ: $pdir exists; rerun with -tclargs force to rebuild it (generated files only)" }
    if {[glob -nocomplain -directory $pdir *] ne "" && ![file exists $xpr] && ![file exists $pdir/sim_data]} {
        error "PROJ: $pdir does not look like this script's output; not deleting it"
    }
    file delete -force $pdir
}
file mkdir $pdir/sim_data
foreach {src dst} $dumps { file copy -force $gold/$src $pdir/sim_data/$dst }

create_project sparse_nn_accel $pdir -part $part
set_property target_language Verilog [current_project]
set_property simulator_language Verilog [current_project]
set_property target_simulator XSim [current_project]

# design
add_files -norecurse -fileset sources_1 $rtl
add_files -norecurse -fileset sources_1 $mems
foreach f $mems { catch {set_property file_type {Memory File} [get_files -of_objects [get_filesets sources_1] [file normalize $f]]} }
set_property top basys3_stagec [get_filesets sources_1]
add_files -norecurse -fileset constrs_1 board/basys3.xdc

# runs: same steps as board/build_board_stagec.tcl
set_property strategy {Vivado Synthesis Defaults}      [get_runs synth_1]
set_property strategy {Vivado Implementation Defaults} [get_runs impl_1]
foreach {r p v} {synth_1 AUTO_INCREMENTAL_CHECKPOINT 0  impl_1 AUTO_INCREMENTAL_CHECKPOINT 0
                 impl_1 STEPS.POWER_OPT_DESIGN.IS_ENABLED 0  impl_1 STEPS.POST_PLACE_POWER_OPT_DESIGN.IS_ENABLED 0
                 impl_1 STEPS.PHYS_OPT_DESIGN.IS_ENABLED 0  impl_1 STEPS.POST_ROUTE_PHYS_OPT_DESIGN.IS_ENABLED 0} {
    if {[catch {set_property $p $v [get_runs $r]} e]} { puts "PROJ: note: $r $p not set ($e)" }
}

# sim_1: dense core vs 2:4 core, 20 images, waveform view (scripts/sim_waves.tcl adds the waves itself only if
# the saved view below is missing)
set s1 [get_filesets sim_1]
add_files -norecurse -fileset sim_1 tb/tb_stagec_cores.v
set sd [lsort [glob $pdir/sim_data/*.mem]]
add_files -norecurse -fileset sim_1 $sd
foreach f $sd { catch {set_property file_type {Memory File} [get_files -of_objects $s1 [file normalize $f]]} }
set_property top tb_stagec_cores $s1
set_property top_lib xil_defaultlib $s1
set_property -name xsim.elaborate.debug_level -value typical -objects $s1
set_property -name xsim.elaborate.xelab.more_options -value {--timescale 1ns/1ps} -objects $s1
set_property -name xsim.simulate.custom_tcl -value [file normalize scripts/sim_waves.tcl] -objects $s1
set_property -name xsim.simulate.runtime -value all -objects $s1
# saved wave view (52 signals, 13 groups, 4 markers, zoom 401,950..403,615 ns, cursor 402,150 ns): a copy of
# scripts/sparse_nn_accel.wcfg in the project, opened by every Run Behavioral Simulation (sim_waves.tcl never overwrites it)
set wcfg [file join $pdir sparse_nn_accel.wcfg]
file copy -force scripts/sparse_nn_accel.wcfg $wcfg
set_property -name xsim.view -value [list $wcfg] -objects $s1

# sim_2: the whole board top (button path; switch top to tb_board_stagec_uart for the UART frames)
create_fileset -simset sim_2
set s2 [get_filesets sim_2]
add_files -norecurse -fileset sim_2 [list board/tb/tb_board_stagec.v board/tb/tb_board_stagec_uart.v]
set_property top tb_board_stagec $s2
# create_fileset copies the current simset's options: sim_2 must not run sim_1's waveform script
set_property -name xsim.simulate.custom_tcl -value {} -objects $s2
catch {set_property -name xsim.view -value {} -objects $s2}
set_property top_lib xil_defaultlib $s2
set_property -name xsim.elaborate.xelab.more_options -value {--timescale 1ns/1ps} -objects $s2
set_property -name xsim.simulate.runtime -value all -objects $s2

current_fileset -simset $s1
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
update_compile_order -fileset sim_2

puts "PROJ: design top [get_property top [get_filesets sources_1]], [llength $rtl] Verilog files, [llength $mems] .mem files (referenced)"
puts "PROJ: sim_1 top [get_property top $s1] (no generic), custom_tcl [get_property xsim.simulate.custom_tcl $s1]"
puts "PROJ: sim_1 view [get_property xsim.view $s1]"
puts "PROJ: sim_2 top [get_property top $s2]; active simset [current_fileset -simset]"
puts "PROJ: created $xpr (no synthesis run)"
close_project
