
set ROOT      D:/Shoumik/wt-phase3
set SP        50                 ;# 50% sparsity vectors
set PERIOD_NS 6.0
set PART      xc7a35tcpg236-1
set PROJ      $ROOT/vivado_gui

set rtl [glob -nocomplain $ROOT/rtl_nn/*.v]
if {[llength $rtl] == 0} { error "no RTL in $ROOT/rtl_nn" }
set mem $ROOT/vivado_nn/mem/s$SP
foreach f {w.mem d.mem exp.mem} { if {![file exists $mem/$f]} { error "missing $mem/$f" } }

# Constraint file (OOC clock)
file mkdir $ROOT/constrs
set fhc [open $ROOT/constrs/accel_ooc.xdc w]
puts $fhc "create_clock -period $PERIOD_NS -name clk \[get_ports clk\]"
close $fhc

# GUI testbench
set TB {
`timescale 1ns/1ps
module tb_nn_gui #(
    parameter GATE_EN   = 1,
    parameter ADDR_W    = 10,
    parameter PERIOD_PS = 10000,
    parameter LEN       = 512,
    parameter W_FILE    = "__W__",
    parameter D_FILE    = "__D__",
    parameter E_FILE    = "__E__"
);
    localparam N_PE = 8, RST_CYC = 30;
    localparam real P = PERIOD_PS / 1000.0;

    reg clk = 1'b0, rst = 1'b1, go = 1'b0, ld_we = 1'b0;
    reg [ADDR_W-1:0] base_w = 0, base_d = 0, ld_addr_w = 0, ld_addr_d = 0;
    reg [ADDR_W:0]   length = 0;
    reg [N_PE*8-1:0] ld_data_w = 0, ld_data_d = 0;
    wire busy, done;
    wire [N_PE*32-1:0] acc_flat, skip_flat;
    wire signed [31:0] acc_pe0  = acc_flat[31:0];
    wire        [31:0] skip_pe0 = skip_flat[31:0];

    accel_top #(.N_PE(N_PE), .ADDR_W(ADDR_W), .GATE_EN(GATE_EN)) dut (
        .clk(clk), .rst(rst), .go(go), .base_w(base_w), .base_d(base_d), .length(length),
        .busy(busy), .done(done),
        .ld_we(ld_we), .ld_addr_w(ld_addr_w), .ld_addr_d(ld_addr_d),
        .ld_data_w(ld_data_w), .ld_data_d(ld_data_d),
        .acc_flat(acc_flat), .skip_flat(skip_flat)
    );

    always #(P/2.0) clk = ~clk;

    reg [63:0] wmem [0:LEN-1];
    reg [63:0] dmem [0:LEN-1];
    reg [31:0] emem [0:15];
    integer i, p, cyc, errs, skip_total, seen;

    initial begin
        $readmemh(W_FILE, wmem);
        $readmemh(D_FILE, dmem);
        $readmemh(E_FILE, emem);
        errs = 0; skip_total = 0; seen = 0;
        $display("TB: GATE_EN=%0d ADDR_W=%0d LEN=%0d", GATE_EN, ADDR_W, LEN);
        repeat (RST_CYC) @(posedge clk);
        #(P*0.25) rst = 1'b0;
        for (i = 0; i < LEN; i = i + 1) begin
            @(posedge clk); #(P*0.25);
            ld_we = 1'b1; ld_addr_w = i; ld_addr_d = i;
            ld_data_w = wmem[i]; ld_data_d = dmem[i];
        end
        @(posedge clk); #(P*0.25); ld_we = 1'b0; ld_data_w = 0; ld_data_d = 0;
        @(posedge clk);
        @(posedge clk); #(P*0.25); base_w = 0; base_d = 0; length = LEN; go = 1'b1;
        @(posedge clk); #(P*0.25); go = 1'b0;
        cyc = 0;
        while (!seen && cyc < LEN + 500) begin
            @(posedge clk); cyc = cyc + 1;
            if (done) seen = 1;
        end
        #(P*0.25);
        for (p = 0; p < N_PE; p = p + 1) begin
            if (acc_flat[p*32 +: 32] !== emem[p]) begin
                errs = errs + 1;
                $display("MISMATCH acc[%0d] got %h exp %h", p, acc_flat[p*32 +: 32], emem[p]);
            end
            if (skip_flat[p*32 +: 32] !== emem[8+p]) begin
                errs = errs + 1;
                $display("MISMATCH skip[%0d] got %h exp %h", p, skip_flat[p*32 +: 32], emem[8+p]);
            end
            skip_total = skip_total + skip_flat[p*32 +: 32];
        end
        $display("NN_RESULT: %s  errs=%0d skip_total=%0d run_cycles=%0d GATE_EN=%0d",
                 (errs == 0 && seen) ? "PASS" : "FAIL", errs, skip_total, cyc, GATE_EN);
        $stop;
    end
endmodule
}
set fhtb [open $ROOT/tb/tb_nn_gui.v w]
puts $fhtb [string map [list __W__ $mem/w.mem __D__ $mem/d.mem __E__ $mem/exp.mem] $TB]
close $fhtb

catch {close_project}
create_project -force accel_gui $PROJ -part $PART
set_property target_language Verilog [current_project]
set_property simulator_language Verilog [current_project]

add_files -fileset sources_1 -norecurse $rtl
add_files -fileset constrs_1 -norecurse $ROOT/constrs/accel_ooc.xdc
add_files -fileset sim_1 -norecurse [list $ROOT/tb/tb_nn_gui.v $ROOT/tb/tb_nn.v]
add_files -fileset sim_1 -norecurse [list $mem/w.mem $mem/d.mem $mem/exp.mem]

set_property top accel_top  [get_filesets sources_1]
set_property top tb_nn_gui  [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1

set_property generic {GATE_EN=1 ADDR_W=10} [get_filesets sim_1]
set_property -name {xsim.simulate.runtime}         -value {all}  -objects [get_filesets sim_1]
set_property -name {xsim.simulate.log_all_signals} -value {true} -objects [get_filesets sim_1]

set_property -name {STEPS.SYNTH_DESIGN.ARGS.MORE OPTIONS}  -value {-mode out_of_context -generic ADDR_W=10 -generic GATE_EN=0} -objects [get_runs synth_1]
set_property STEPS.SYNTH_DESIGN.ARGS.FLATTEN_HIERARCHY full [get_runs synth_1]

create_run synth_gated -constrset constrs_1 -flow [get_property FLOW [get_runs synth_1]]
set_property -name {STEPS.SYNTH_DESIGN.ARGS.MORE OPTIONS}  -value {-mode out_of_context -generic ADDR_W=10 -generic GATE_EN=1} -objects [get_runs synth_gated]
set_property STEPS.SYNTH_DESIGN.ARGS.FLATTEN_HIERARCHY full [get_runs synth_gated]
create_run impl_gated -parent_run synth_gated -flow [get_property FLOW [get_runs impl_1]]

puts "=============================================================="
puts " Project: $PROJ/accel_gui.xpr"
puts " Project setup complete!"
puts "=============================================================="

