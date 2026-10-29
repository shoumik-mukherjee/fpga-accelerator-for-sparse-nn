run -all
open_saif vivado_out/gated.saif
log_saif [get_objects -r /tb_top/dut/*]
run -all
close_saif
quit
