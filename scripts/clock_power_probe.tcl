# scripts/clock_power_probe.tcl -- why is the Clocks row of report_power 12.7 mW (MODE=1, dense) but ~6.1 mW (MODE=2, 2:4)
# in the step-6p whole-CNN power run (scripts/power_stagec.tcl)? Read-only on the step-6p results: it opens the two routed
# checkpoints build/power_stagec/impl_m{1,2}.dcp and writes everything to build/clock_probe/.
# Usage (project root):
#   vivado -mode batch -nojournal -log build/clock_probe/probe.log -source scripts/clock_power_probe.tcl
# Per build:
#   A. clock structure: clock nets, buffers, loads by cell type, clock regions, clock-enable use of the loads
#      (report_clock_utilization, report_clock_networks, own counts printed as CPROBE_* lines)
#   B. report_power as in step 6p (0.5 ns analysis clock, Tj 40 C) for img0 conv2 SAIF (saif_prep.py, /20):
#      text report + XPE export (per-clock modelling: fanout, enable rates)
#   C. same, vectorless (no SAIF, default activity) -> is the difference structural or from the SAIF activity?
#   D. same SAIF, but the clock-enable / BRAM-enable nets forced to 100% enabled -> does the Clocks row follow the enables?
set part   xc7a35tcpg236-1
set ana_ns 0.5
set scale  0.05          ;# mW at 100 MHz = W at 2 GHz x 1000 x 0.05 (as power_stagec.tcl)
set root [file normalize [pwd]]
for {set i 0} {$i < 5 && ![file exists $root/rtl_nn/stagec_top.v]} {incr i} { set root [file dirname $root] }
cd $root
set IN  $root/build/power_stagec
set OUT $root/build/clock_probe
file mkdir $OUT
proc py_path {} {
    if {[info exists ::env(XILINX_VIVADO)]} { set p [file join $::env(XILINX_VIVADO) tps win64 python-3.13.0 python.exe]; if {[file exists $p]} { return $p } }
    return python
}
proc row {txt name} {
    if {[regexp "\\|\\s*$name\\s*\\|\\s*(<?)\\s*(\[0-9.\]+)" $txt -> lt v]} { return [expr {$lt eq "<" ? 0.0005 : $v}] }
    return -1
}
proc summ {tag txt} {
    global scale
    set o ""
    foreach {k r} {Dyn {Dynamic \(W\)} Clocks Clocks Logic {Slice Logic} Signals Signals BRAM {Block RAM} DSP DSPs} {
        append o [format " %s=%.3f" $k [expr {[row $txt $r] * 1000.0 * $scale}]]
    }
    puts "CPROBE_POWER: $tag (mW @100 MHz)$o"
}
foreach m {1 2} {
    puts "==================== MODE=$m"
    open_checkpoint $IN/impl_m$m.dcp
    # ---- A. structure
    set cnets [get_nets -of_objects [get_ports clk]]
    foreach x [get_nets -quiet -hier -filter {TYPE =~ *CLOCK*}] { set x [get_nets -quiet -top_net_of_hierarchical_group $x]; if {[lsearch $cnets $x] < 0} { lappend cnets $x } }
    puts "CPROBE_CLKNETS: mode=$m n=[llength $cnets] [join $cnets { }]"
    foreach n $cnets {
        set pins [get_pins -quiet -leaf -filter {DIRECTION == IN && IS_CLOCK} -of_objects [get_nets $n]]
        set by {}; foreach p $pins { dict incr by [get_property REF_NAME [get_cells -of_objects $p]] }
        set drv [get_pins -quiet -leaf -filter {DIRECTION == OUT} -of_objects [get_nets $n]]
        set drvc [expr {$drv eq "" ? "port" : [get_property REF_NAME [get_cells -of_objects $drv]]}]
        puts "CPROBE_NET: mode=$m net=$n driver=$drvc type=[get_property TYPE [get_nets $n]] route=[get_property -quiet ROUTE_STATUS [get_nets $n]] clock_loads=[llength $pins] by_type=$by"
        set regs {}
        foreach c [get_cells -quiet -of_objects $pins] { set s [get_property SITE $c]; if {$s ne ""} { dict incr regs [get_property CLOCK_REGION [get_sites $s]] } }
        puts "CPROBE_REGIONS: mode=$m net=$n $regs"
    }
    set cb [get_cells -quiet -hier -filter {PRIMITIVE_GROUP == CLOCK}]
    puts "CPROBE_BUFS: mode=$m clock primitives: [expr {[llength $cb] ? [lsort [get_property REF_NAME $cb]] : {none}}]"
    puts "CPROBE_PORTPROP: mode=$m HD.CLK_SRC=[get_property -quiet HD.CLK_SRC [get_ports clk]]"
    # clock enables: FFs whose CE is not tied to VCC, BRAM enables
    set ffs [get_cells -hier -filter {PRIMITIVE_GROUP == FLOP_LATCH}]
    set ce_tied 0; set ce_used 0; set cenets {}
    foreach f $ffs {
        set n [get_nets -quiet -of_objects [get_pins $f/CE]]
        if {$n eq "" || [get_property TYPE $n] eq "POWER" || [string match {*<const1>*} $n]} { incr ce_tied } else { incr ce_used; dict incr cenets $n }
    }
    puts "CPROBE_CE: mode=$m FFs=[llength $ffs] CE_tied_1=$ce_tied CE_used=$ce_used distinct_CE_nets=[dict size $cenets]"
    set brams [get_cells -quiet -hier -filter {PRIMITIVE_GROUP == BLOCKRAM}]
    set bt {}; foreach b $brams { dict incr bt [get_property REF_NAME $b] }
    puts "CPROBE_BRAM: mode=$m cells=[llength $brams] types=$bt"
    report_clock_utilization -file $OUT/m${m}_clock_util.rpt
    report_clock_networks    -file $OUT/m${m}_clock_networks.rpt
    report_utilization       -file $OUT/m${m}_util.rpt
    # ---- B. as step 6p
    create_clock -period $ana_ns -name clk [get_ports clk]
    catch {set_operating_conditions -junction_temp 40.0}
    set ps $OUT/m${m}_img0_conv2.saif
    exec [py_path] -I [file join $root scripts saif_prep.py] $IN/sim_m${m}_sdf/img0_conv2.saif $ps 20
    reset_switching_activity -all
    read_saif -strip_path tb_stagec_power/dut $ps
    set t [report_power -return_string -verbose]
    set fh [open $OUT/m${m}_B_saif_power.rpt w]; puts $fh $t; close $fh
    summ "mode=$m B saif img0 conv2" $t
    catch {report_power -xpe $OUT/m${m}_B_saif.xpe}
    # ---- D. same SAIF, every FF CE / BRAM enable forced to 1 (static probability 1, no toggles)
    set en {}
    foreach n [dict keys $cenets] { lappend en $n }
    foreach b $brams { foreach p {ENARDEN ENBWREN ENA ENB} { set n [get_nets -quiet -of_objects [get_pins -quiet $b/$p]]; if {$n ne "" && [get_property TYPE $n] ne "POWER" && [get_property TYPE $n] ne "GROUND"} { lappend en $n } } }
    set en [lsort -unique $en]
    if {[llength $en]} { set_switching_activity -static_probability 1.0 -toggle_rate 0 [get_nets $en] }
    set t [report_power -return_string]
    set fh [open $OUT/m${m}_D_enables1_power.rpt w]; puts $fh $t; close $fh
    summ "mode=$m D saif + [llength $en] enable nets forced to 1" $t
    # ---- C. vectorless
    reset_switching_activity -all
    set t [report_power -return_string]
    set fh [open $OUT/m${m}_C_vectorless_power.rpt w]; puts $fh $t; close $fh
    summ "mode=$m C vectorless" $t
    catch {report_power -xpe $OUT/m${m}_C_vectorless.xpe}
    file delete $ps
    close_design
}
puts "CPROBE_DONE"
