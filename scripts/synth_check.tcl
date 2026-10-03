set g [lindex $argv 0]
read_verilog rtl/sparse_mac.v
synth_design -top sparse_mac -part xc7a35tcpg236-1 -generic GATE_EN=$g -mode out_of_context
report_utilization -file vivado_out/util_g$g.rpt
write_schematic -format pdf -force vivado_out/sch_g$g.pdf