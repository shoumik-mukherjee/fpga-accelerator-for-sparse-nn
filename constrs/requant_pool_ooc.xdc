# constrs/requant_pool_ooc.xdc -- out-of-context constraints for rtl_nn/requant_pool.v (Stage C step 3)
create_clock -period 10.0 -name clk [get_ports clk]
set_property HD.CLK_SRC BUFGCTRL_X0Y0 [get_ports clk]
