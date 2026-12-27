# board/build_board_phase5.tcl -- Basys-3 bitstream of phase5: the unchanged job-overlap design (board/rtl/basys3_exp.v with
# stagec_top_ov) with the NEW weights in board/mem_phase5. Same steps as build_board_exp.tcl; the other bitstreams are not touched.
# Usage (project root):
#   vivado -mode batch -nojournal -log board/out/phase5/build.log -source board/build_board_phase5.tcl
# Needs board/mem_phase5/*.mem (python/export_phase5.py). Writes board/out/phase5/ (git-ignored):
# basys3_phase5.bit + .dcp + util.rpt, timing.rpt, drc.rpt. Building only: programming the board is a separate step.
set part xc7a35tcpg236-1
set root [file normalize [pwd]]
for {set i 0} {$i < 5 && ![file exists $root/board/rtl/basys3_exp.v]} {incr i} { set root [file dirname $root] }
if {![file exists $root/board/rtl/basys3_exp.v]} { error "project root not found from [pwd]" }
cd $root
set out $root/board/out/phase5
file mkdir $out
foreach f {wd w24 idx24 sc_wd sc_w24 sc_idx24 sc_bias_d sc_bias_s sc_rq_d sc_rq_s biasd biass labels sc_pix} {
    if {![file exists board/mem_phase5/$f.mem]} { error "missing board/mem_phase5/$f.mem -- run: python python/export_phase5.py" }
}
foreach f [concat [glob rtl_nn/*.v] [glob board/rtl/*.v]] { puts "rtl: $f"; read_verilog $f }
read_mem [glob board/mem_phase5/*.mem]
read_xdc board/basys3.xdc

synth_design -top basys3_exp -part $part
opt_design
place_design
route_design
write_checkpoint -force $out/basys3_phase5.dcp

report_utilization    -file $out/util.rpt
report_timing_summary -file $out/timing.rpt
report_drc            -file $out/drc.rpt

set wns [get_property SLACK [get_timing_paths -delay_type max -max_paths 1]]
set whs [get_property SLACK [get_timing_paths -delay_type min -max_paths 1]]
set lat [llength [get_cells -quiet -hier -filter {PRIMITIVE_TYPE =~ REGISTER.LATCH.*}]]
set cnt {}
foreach {lbl flt} {LUT {REF_NAME =~ LUT*} FF {REF_NAME =~ FD*} DSP {REF_NAME == DSP48E1} BRAM {REF_NAME =~ RAMB*}} {
    lappend cnt "$lbl=[llength [get_cells -quiet -hier -filter $flt]]"
}
puts "BOARDC_BUILD: $cnt latches=$lat WNS=$wns WHS=$whs (100 MHz)"
if {$wns < 0 || $whs < 0} { error "timing not met (WNS=$wns WHS=$whs)" }

write_bitstream -force $out/basys3_phase5.bit
puts "BOARDC_BUILD: bitstream written to $out/basys3_phase5.bit"
