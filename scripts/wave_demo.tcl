# scripts/wave_demo.tcl
# Lays out the waveform window for tb_wave_demo (gated vs baseline, lane 0).
# Use AFTER "Run Behavioral Simulation" has finished, in the Tcl Console:
#     source <path>/scripts/wave_demo.tcl
# (The project has log_all_signals = true, so the full history is shown.)
# If a path is rejected, open the Scope panel, select the instance and drag
# the signal into the wave window instead; generate-block names can differ
# slightly between Vivado versions (g_pe[0] vs \g_pe[0] ).

set T  /tb_wave_demo
set G  /tb_wave_demo/dut_g
set B  /tb_wave_demo/dut_b
set MG /tb_wave_demo/dut_g/u_pe/g_pe[0]/u_mac
set MB /tb_wave_demo/dut_b/u_pe/g_pe[0]/u_mac

catch {remove_wave [get_waves *]}

add_wave_divider "CONTROL"
add_wave $T/clk
add_wave $T/rst
add_wave $T/go
add_wave $T/busy_g
add_wave -radix unsigned $G/u_ctrl/state
add_wave $G/u_stream/rd_en
add_wave -radix unsigned $G/u_stream/rd_addr_w
add_wave $G/u_stream/pe_valid
add_wave $T/done_g

add_wave_divider "LANE 0 INPUTS"
add_wave -radix dec $MG/weight
add_wave -radix dec $MG/data
add_wave $MG/zero_in

add_wave_divider "GATED (GATE_EN=1)"
add_wave $MG/ld
add_wave -radix dec $MG/w_q
add_wave -radix dec $MG/d_q
add_wave $MG/ce0
add_wave -radix dec $MG/prod
add_wave $MG/ce1
add_wave -radix dec $MG/acc
add_wave -radix unsigned $MG/skip_count

add_wave_divider "BASELINE (GATE_EN=0)"
add_wave -radix dec $MB/w_q
add_wave -radix dec $MB/d_q
add_wave -radix dec $MB/prod
add_wave -radix dec $MB/acc
add_wave -radix unsigned $MB/skip_count

# Zoom to the compute burst (go at ~250 ns, done at ~490 ns)
catch {wave_zoom_range 230ns 520ns}
puts "wave_demo.tcl: layout done. Look at w_q/d_q: they HOLD on zero beats in the gated MAC, and toggle every beat in the baseline."
