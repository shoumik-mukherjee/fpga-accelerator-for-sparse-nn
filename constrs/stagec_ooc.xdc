# constrs/stagec_ooc.xdc -- out-of-context constraints for single Stage C modules (scripts/synth_ooc.tcl)
create_clock -period 10.0 -name clk [get_ports clk]
set_property HD.CLK_SRC BUFGCTRL_X0Y0 [get_ports clk]
