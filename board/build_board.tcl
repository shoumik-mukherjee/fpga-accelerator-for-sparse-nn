# board/build_board.tcl -- build the Basys-3 demo bitstream (Phase 3, Step 7, Stage A)
# Usage (project root):
#   vivado -mode batch -nojournal -log board/build_board.log -source board/build_board.tcl
# Needs board/mem/*.mem (python/cnn_24.py --board). Writes board/out/: basys3_demo.bit + reports.
set part xc7a35tcpg236-1
set root [file normalize [pwd]]
for {set i 0} {$i < 5 && ![file exists $root/board/rtl/basys3_top.v]} {incr i} { set root [file dirname $root] }
if {![file exists $root/board/rtl/basys3_top.v]} { error "project root not found from [pwd]" }
cd $root
set out $root/board/out
file mkdir $out

foreach f {wd w24 idx24 actd acts biasd biass labels} {
    if {![file exists board/mem/$f.mem]} { error "missing board/mem/$f.mem -- run: python python/cnn_24.py --board" }
}
foreach f [concat [glob rtl_nn/*.v] [glob board/rtl/*.v]] { puts "rtl: $f"; read_verilog $f }
read_mem [glob board/mem/*.mem]
read_xdc board/basys3.xdc

synth_design -top basys3_top -part $part
opt_design
place_design
route_design
write_checkpoint -force $out/basys3_demo.dcp   ;# open in the Vivado GUI to show the whole board design

report_utilization    -file $out/util.rpt
report_timing_summary -file $out/timing.rpt
report_drc            -file $out/drc.rpt

set wns [get_property SLACK [get_timing_paths -delay_type max -max_paths 1]]
set whs [get_property SLACK [get_timing_paths -delay_type min -max_paths 1]]
set cnt {}
foreach {lbl flt} {LUT {REF_NAME =~ LUT*} FF {REF_NAME =~ FD*} DSP {REF_NAME == DSP48E1} BRAM {REF_NAME =~ RAMB*}} {
    lappend cnt "$lbl=[llength [get_cells -quiet -hier -filter $flt]]"
}
puts "BOARD_BUILD: $cnt WNS=$wns WHS=$whs (100 MHz)"
if {$wns < 0 || $whs < 0} { error "timing not met (WNS=$wns WHS=$whs)" }

write_bitstream -force $out/basys3_demo.bit
puts "BOARD_BUILD: bitstream written to $out/basys3_demo.bit"
