// tb/tb_wave_demo.v
// ============================================================================
// SHORT DIRECTED DEMO for waveform screenshots (Phase-2 review).
// Two accel_top instances side by side on identical inputs:
//   dut_g : GATE_EN = 1  (zero-skip: operand hold + CEM/CEP gating)
//   dut_b : GATE_EN = 0  (baseline: operand regs load every beat)
// 16 beats, 8 lanes. Lane 0 uses a hand-picked pattern so zero-skips are
// easy to see; lanes 1-7 use a fixed pseudo-random pattern with ~25% zeros per operand (~44% skipped pairs).
// Self-checking: compares all 8 acc + 8 skip counters of BOTH DUTs against
// a reference computed in this testbench. Prints PASS/FAIL and a cycle table.
// No .mem files needed -> no path problems in the Vivado GUI.
// Run time: "run all" (stops itself, ~1 us).
// ============================================================================
`timescale 1ns/1ps
module tb_wave_demo #(
    parameter GATE_EN = 1,   // unused: accepted only so the project's sim generics (GATE_EN, ADDR_W) elaborate
    parameter ADDR_W  = 10
);
    localparam N_PE   = 8;
    localparam LEN    = 16;
    localparam real P = 10.0;            // 100 MHz

    reg clk = 1'b0, rst = 1'b1, go = 1'b0, ld_we = 1'b0;
    reg [ADDR_W-1:0] base_w = 0, base_d = 0, ld_addr_w = 0, ld_addr_d = 0;
    reg [ADDR_W:0]   length = 0;
    reg [N_PE*8-1:0] ld_data_w = 0, ld_data_d = 0;

    wire busy_g, done_g, busy_b, done_b;
    wire [N_PE*32-1:0] acc_g, skip_g, acc_b, skip_b;

    always #(P/2.0) clk = ~clk;

    accel_top #(.N_PE(N_PE), .ADDR_W(ADDR_W), .GATE_EN(1)) dut_g (
        .clk(clk), .rst(rst), .go(go), .base_w(base_w), .base_d(base_d), .length(length),
        .busy(busy_g), .done(done_g),
        .ld_we(ld_we), .ld_addr_w(ld_addr_w), .ld_addr_d(ld_addr_d),
        .ld_data_w(ld_data_w), .ld_data_d(ld_data_d),
        .acc_flat(acc_g), .skip_flat(skip_g));

    accel_top #(.N_PE(N_PE), .ADDR_W(ADDR_W), .GATE_EN(0)) dut_b (
        .clk(clk), .rst(rst), .go(go), .base_w(base_w), .base_d(base_d), .length(length),
        .busy(busy_b), .done(done_b),
        .ld_we(ld_we), .ld_addr_w(ld_addr_w), .ld_addr_d(ld_addr_d),
        .ld_data_w(ld_data_w), .ld_data_d(ld_data_d),
        .acc_flat(acc_b), .skip_flat(skip_b));

    // ---- friendly probes for the waveform window (lane 0) ----
    wire signed [31:0] acc0_g  = acc_g[31:0];
    wire signed [31:0] acc0_b  = acc_b[31:0];
    wire        [31:0] skip0_g = skip_g[31:0];
    wire        [31:0] skip0_b = skip_b[31:0];

    // ---- stimulus tables ----
    reg signed [7:0] W [0:LEN-1][0:N_PE-1];
    reg signed [7:0] D [0:LEN-1][0:N_PE-1];
    reg signed [31:0] exp_acc  [0:N_PE-1];
    reg        [31:0] exp_skip [0:N_PE-1];

    // lane 0 pattern: (w, d)
    //  beat: 0     1     2     3     4      5    6     7     8     9    10      11    12   13    14     15
    //  w   : 3     0     5     -2    0      7    -128  4     0     6    1       0     9    -3    127    2
    //  d   : 4     9     0     6     0      -1   -128  0     3     5    -7      0     2    0     127    -8
    integer t, k, seed, errs, cyc;
    reg [31:0] r;
    initial begin
        W[0][0]=3;    D[0][0]=4;     W[1][0]=0;    D[1][0]=9;
        W[2][0]=5;    D[2][0]=0;     W[3][0]=-2;   D[3][0]=6;
        W[4][0]=0;    D[4][0]=0;     W[5][0]=7;    D[5][0]=-1;
        W[6][0]=-128; D[6][0]=-128;  W[7][0]=4;    D[7][0]=0;
        W[8][0]=0;    D[8][0]=3;     W[9][0]=6;    D[9][0]=5;
        W[10][0]=1;   D[10][0]=-7;   W[11][0]=0;   D[11][0]=0;
        W[12][0]=9;   D[12][0]=2;    W[13][0]=-3;  D[13][0]=0;
        W[14][0]=127; D[14][0]=127;  W[15][0]=2;   D[15][0]=-8;
        seed = 32'h5EED;
        for (t = 0; t < LEN; t = t + 1)
            for (k = 1; k < N_PE; k = k + 1) begin
                r = $random(seed); W[t][k] = r[7:0];  if (r[8] && r[10]) W[t][k] = 0;
                r = $random(seed); D[t][k] = r[7:0];  if (r[9] && r[11]) D[t][k] = 0;
            end
        for (k = 0; k < N_PE; k = k + 1) begin
            exp_acc[k] = 0; exp_skip[k] = 0;
            for (t = 0; t < LEN; t = t + 1) begin
                exp_acc[k] = exp_acc[k] + W[t][k] * D[t][k];
                if (W[t][k] == 0 || D[t][k] == 0) exp_skip[k] = exp_skip[k] + 1;
            end
        end
    end

    // ---- main sequence ----
    initial begin
        errs = 0;
        repeat (5) @(posedge clk);
        #(P*0.25) rst = 1'b0;

        // load both BRAMs through the load port
        for (t = 0; t < LEN; t = t + 1) begin
            @(posedge clk); #(P*0.25);
            ld_we = 1'b1; ld_addr_w = t; ld_addr_d = t;
            for (k = 0; k < N_PE; k = k + 1) begin
                ld_data_w[k*8 +: 8] = W[t][k];
                ld_data_d[k*8 +: 8] = D[t][k];
            end
        end
        @(posedge clk); #(P*0.25); ld_we = 1'b0; ld_data_w = 0; ld_data_d = 0;
        repeat (3) @(posedge clk);

        // run
        #(P*0.25); base_w = 0; base_d = 0; length = LEN; go = 1'b1;
        @(posedge clk); #(P*0.25); go = 1'b0;
        cyc = 0;
        while (!done_g && cyc < 200) begin @(posedge clk); #(P*0.25); cyc = cyc + 1; end

        // check (results are valid while done is high and hold afterwards)
        for (k = 0; k < N_PE; k = k + 1) begin
            if (acc_g[k*32 +: 32] !== exp_acc[k] || acc_b[k*32 +: 32] !== exp_acc[k] ||
                skip_g[k*32 +: 32] !== exp_skip[k] || skip_b[k*32 +: 32] !== exp_skip[k]) begin
                errs = errs + 1;
                $display("MISMATCH lane %0d exp=(%0d,%0d) gated=(%0d,%0d) base=(%0d,%0d)", k,
                         exp_acc[k], exp_skip[k], $signed(acc_g[k*32 +: 32]), skip_g[k*32 +: 32],
                         $signed(acc_b[k*32 +: 32]), skip_b[k*32 +: 32]);
            end
        end
        $display("----------------------------------------------------------------");
        $display(" lane |   expected acc  skip |  gated acc  skip |  base acc  skip");
        for (k = 0; k < N_PE; k = k + 1)
            $display("  %0d   | %12d  %4d | %10d  %4d | %9d  %4d", k,
                     exp_acc[k], exp_skip[k], $signed(acc_g[k*32 +: 32]), skip_g[k*32 +: 32],
                     $signed(acc_b[k*32 +: 32]), skip_b[k*32 +: 32]);
        $display("----------------------------------------------------------------");
        $display("DEMO_RESULT: %s  errs=%0d  beats=%0d  go->done=%0d cycles",
                 (errs == 0 && done_g && done_b) ? "PASS" : "FAIL", errs, LEN, cyc + 1);
        repeat (6) @(posedge clk);
        $finish;
    end

    // ---- per-beat trace of lane 0 inside the gated MAC (for the "truth table" slide) ----
    always @(posedge clk) if (dut_g.u_pe.valid_in)
        $display("TRACE t=%0t w=%0d d=%0d zero=%b ld_g=%b", $time,
                 $signed(dut_g.u_pe.weight_flat[7:0]), $signed(dut_g.u_pe.data_flat[7:0]),
                 dut_g.u_pe.g_pe[0].u_mac.zero_in, dut_g.u_pe.g_pe[0].u_mac.ld);

    initial begin
        $dumpfile("tb_wave_demo.vcd");
        $dumpvars(0, tb_wave_demo);
    end
endmodule
