# scripts/power_demo_gated.tcl  -- one-click power demo (Tools -> Run Tcl Script...)
# Opens the routed gated checkpoint, applies the 50%-sparsity simulation activity
# (SAIF), and opens Vivado's Power report window. Same settings as power_nn.tcl:
# 6.0 ns clock, 40 C junction temperature.
set ROOT D:/Shoumik/wt-phase3
set V    gated
set SP   50                                 ;# change to 0 / 25 / 75 / 90 for other sparsities

catch {close_design}
open_checkpoint $ROOT/vivado_nn/impl_${V}.dcp
create_clock -period 6.0 -name clk [get_ports clk]
set_operating_conditions -junction_temp 40
read_saif -strip_path tb_nn/dut $ROOT/vivado_nn/${V}_s${SP}.saif
report_power -name ${V}_s${SP}

# Console summary (raw W at 166.7 MHz, and dynamic scaled x0.6 to 100 MHz as in the report)
set txt [report_power -return_string]
foreach k {tot dyn sta pct} { set $k ? }
regexp {Total On-Chip Power \(W\)\s*\|\s*([0-9.]+)} $txt -> tot
regexp {Dynamic \(W\)\s*\|\s*([0-9.]+)} $txt -> dyn
regexp {Device Static \(W\)\s*\|\s*([0-9.]+)} $txt -> sta
regexp {Design Nets Matched\s*\|\s*([0-9]+%)} $txt -> pct
puts "=============================================================="
puts " POWER DEMO: [string toupper $V]  sparsity ${SP}%"
puts "   Total $tot W | Dynamic $dyn W | Static $sta W | nets annotated $pct"
puts "   Dynamic @100 MHz = [format %.1f [expr {[string is double -strict $dyn] ? $dyn*1000*0.6 : 0}]] mW"
puts "=============================================================="
