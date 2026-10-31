// Loads BRAMs (outside the SAIF window), pulses go, waits for done, checks acc/skip vs exp.mem.
// SAIF window is driven from xsim: opens at (LEN+32)*T, closes when the DUT's done is seen high.
// Assumes: signed INT8 operands, PE i = byte lane i, skip = (w==0)|(d==0) per word.
// done is a short pulse: it is latched in 'seen' and results are read after it (they hold until the next go).
`timescale 1ns/1ps
module tb_nn #(
    parameter PERIOD_PS = 5000,
    parameter LEN       = 512,
    parameter RST_CYC   = 30                 // reset cycles; must cover the 100 ns GSR pulse of glbl.v
);                                           // (synth_nn.tcl raises it for fast simulation clocks)
    localparam N_PE = 8, ADDR_W = 10;
    localparam real P = PERIOD_PS / 1000.0;

    reg clk = 1'b0, rst = 1'b1, go = 1'b0, ld_we = 1'b0;
    reg [ADDR_W-1:0] base_w = 0, base_d = 0, ld_addr_w = 0, ld_addr_d = 0;
    reg [ADDR_W:0]   length = 0;
    reg [N_PE*8-1:0] ld_data_w = 0, ld_data_d = 0;
    wire busy, done;
    wire [N_PE*32-1:0] acc_flat, skip_flat;
    wire done_w = done;

    accel_top dut (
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
        $readmemh("w.mem", wmem);
        $readmemh("d.mem", dmem);
        $readmemh("exp.mem", emem);
        errs = 0; skip_total = 0; seen = 0;
        repeat (RST_CYC) @(posedge clk);
        #(P*0.25) rst = 1'b0;
        for (i = 0; i < LEN; i = i + 1) begin
            @(posedge clk); #(P*0.25);
            ld_we = 1'b1; ld_addr_w = i; ld_addr_d = i;
            ld_data_w = wmem[i]; ld_data_d = dmem[i];
        end
        @(posedge clk); #(P*0.25); ld_we = 1'b0; ld_data_w = 0; ld_data_d = 0;
        @(posedge clk);                                   // idle
        @(posedge clk); #(P*0.25); base_w = 0; base_d = 0; length = LEN; go = 1'b1;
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
                 LEN, errs, skip_total, cyc, PERIOD_PS, seen);
    end
endmodule