// tb/tb_nn24.v -- testbench for accel24_top (2:4 structured sparse). Mirrors tb/tb_nn.v.
// Files (python/gen_24.py): w24.mem (LEN/2 rows), idx24.mem (LEN/2 rows), d.mem (LEN rows), exp24.mem.
// Load phase lasts LEN cycles exactly like tb_nn (activation row every cycle, weight+index row in the
// first LEN/2 cycles), so the SAIF window of synth_nn.tcl lines up the same way: it opens after loading
// and closes when done is seen.
// LEN = dense length; the accelerator runs LEN/2 beats.
`timescale 1ns/1ps
module tb_nn24 #(
    parameter PERIOD_PS = 5000,
    parameter LEN       = 512,
    parameter RST_CYC   = 30                 // must cover the 100 ns GSR pulse of glbl.v
);
    localparam N_PE = 8, ADDR_W = 9, BEATS = LEN / 2;
    localparam real P = PERIOD_PS / 1000.0;

    reg clk = 1'b0, rst = 1'b1, go = 1'b0, ld_we_w = 1'b0, ld_we_a = 1'b0;
    reg [ADDR_W-1:0] base_w = 0, base_g = 0, ld_addr_w = 0;
    reg [ADDR_W:0]   ld_addr_a = 0, length = 0;
    reg [N_PE*8-1:0] ld_data_w = 0, ld_data_a = 0;
    reg [N_PE*2-1:0] ld_data_idx = 0;
    wire busy, done;
    wire [N_PE*32-1:0] acc_flat, skip_flat;

    accel24_top dut (
        .clk(clk), .rst(rst), .go(go), .base_w(base_w), .base_g(base_g), .length(length),
        .busy(busy), .done(done),
        .ld_we_w(ld_we_w), .ld_addr_w(ld_addr_w), .ld_data_w(ld_data_w), .ld_data_idx(ld_data_idx),
        .ld_we_a(ld_we_a), .ld_addr_a(ld_addr_a), .ld_data_a(ld_data_a),
        .acc_flat(acc_flat), .skip_flat(skip_flat)
    );

    always #(P/2.0) clk = ~clk;

    reg [63:0] wmem [0:BEATS-1];
    reg [15:0] imem [0:BEATS-1];
    reg [63:0] amem [0:LEN-1];
    reg [31:0] emem [0:15];
    integer i, p, cyc, errs, skip_total, seen;

    initial begin
        $readmemh("w24.mem", wmem);
        $readmemh("idx24.mem", imem);
        $readmemh("d.mem", amem);
        $readmemh("exp24.mem", emem);
        errs = 0; skip_total = 0; seen = 0;
        repeat (RST_CYC) @(posedge clk);
        #(P*0.25) rst = 1'b0;
        for (i = 0; i < LEN; i = i + 1) begin
            @(posedge clk); #(P*0.25);
            ld_we_a = 1'b1; ld_addr_a = i; ld_data_a = amem[i];
            if (i < BEATS) begin
                ld_we_w = 1'b1; ld_addr_w = i; ld_data_w = wmem[i]; ld_data_idx = imem[i];
            end else begin
                ld_we_w = 1'b0; ld_data_w = 0; ld_data_idx = 0;
            end
        end
        @(posedge clk); #(P*0.25);
        ld_we_a = 1'b0; ld_we_w = 1'b0; ld_data_a = 0; ld_data_w = 0; ld_data_idx = 0;
        @(posedge clk);                                   // idle
        @(posedge clk); #(P*0.25); base_w = 0; base_g = 0; length = BEATS; go = 1'b1;
        @(posedge clk); #(P*0.25); go = 1'b0;
        cyc = 0;
        while (!seen && cyc < LEN + 500) begin
            @(posedge clk);
            cyc = cyc + 1;
            if (done) seen = 1;
        end
        #(P*0.25);
        for (p = 0; p < N_PE; p = p + 1) begin
            if (acc_flat[p*32 +: 32] !== emem[p]) begin
                errs = errs + 1;
                if (errs <= 4) $display("MISMATCH acc[%0d] got %h exp %h", p, acc_flat[p*32 +: 32], emem[p]);
            end
            if (skip_flat[p*32 +: 32] !== emem[8+p]) begin
                errs = errs + 1;
                if (errs <= 4) $display("MISMATCH skip[%0d] got %h exp %h", p, skip_flat[p*32 +: 32], emem[8+p]);
            end
            skip_total = skip_total + skip_flat[p*32 +: 32];
        end
        $display("NN_RESULT: len=%0d errs=%0d skip_total=%0d run_cycles=%0d period_ps=%0d done=%0d",
                 BEATS, errs, skip_total, cyc, PERIOD_PS, seen);
    end
endmodule
