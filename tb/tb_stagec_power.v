// tb/tb_stagec_power.v -- Stage C step 6p: energy runs of ONE model (stagec_top MODE 1 = dense, 2 = 2:4).
// Fixed schedule so the SAIF windows can be placed by time: reset, then image k is written into the pixel port and
// `run` is sampled at clock edge T0 + k*SLOT (cycles; clock PERIOD_PS). The inference is data-independent, so its
// layer boundaries are the same for every image.
//   RTL run (define RTL): prints the cycle offsets (from the run edge) where conv1, conv2 and FC finish, measured on
//     internal signals: STAGEC_BOUND: c1=.. c2=.. fc=..
//   netlist runs (funcsim / timesim with SDF): checks that done arrives at cycle EXP_DONE after run (same as RTL).
// Slot checks (the SAIF windows are placed from the run edge T0 + k*SLOT and the RTL done cycle): run must be sampled
// exactly at its scheduled edge, and done + the score readout must finish before the next image's pixel load starts
// (T0 + (k+1)*SLOT - 800); otherwise the run FAILS (SLOT too short).
// Scores are read 2 clock cycles after each index change (sc_val is a combinational mux; >1 ns in the timing netlist).
// Every run checks the model's NCLS scores and its prediction against board/mem (scores.mem, expect.mem).
// Output: PWR_RESULT: mode=.. images=.. errs=.. done_cycle=.. PASS|FAIL
`timescale 1ns/1ps
module tb_stagec_power;
    parameter MODE = 1, NIMG = 20, NCLS = 20;
    parameter PERIOD_PS = 10000;
    parameter T0 = 3000, SLOT = 80000;            // cycles (T0 after the ~1385-cycle weight init)
    parameter EXP_DONE = 0;                       // netlist runs: expected run->done cycles (0 = do not check)
    localparam real P = PERIOD_PS / 1000.0;
    reg clk = 1'b0;
    always #(P/2) clk = ~clk;
    reg rst = 1'b1;

    reg [7:0]  pix [0:NIMG*784-1];
    reg [31:0] scores [0:NIMG*2*NCLS-1];
    reg [23:0] exp_m [0:NIMG-1];
    initial begin $readmemh("sc_pix.mem", pix); $readmemh("scores.mem", scores); $readmemh("expect.mem", exp_m); end

    reg        px_we = 1'b0, run = 1'b0, sc_model = (MODE == 2);
    reg  [9:0] px_addr = 0;
    reg  [7:0] px_data = 0;
    reg  [4:0] sc_idx = 0;
    wire       init_done, busy, done;
    wire [4:0] pred_d, pred_s;
    wire [19:0] cyc_d, cyc_s;
    wire [31:0] sc_val;
`ifdef RTL
    stagec_top #(.MODE(MODE)) dut (
`else
    stagec_top dut (
`endif
        .clk(clk), .rst(rst), .px_we(px_we), .px_addr(px_addr), .px_data(px_data), .run(run),
        .init_done(init_done), .busy(busy), .done(done), .pred_d(pred_d), .pred_s(pred_s), .cyc_d(cyc_d), .cyc_s(cyc_s),
        .sc_model(sc_model), .sc_idx(sc_idx), .sc_val(sc_val));

    integer cyc = 0;
    always @(posedge clk) cyc <= cyc + 1;

`ifdef RTL
    // layer boundaries on internal signals (cycles from the run edge)
    integer t_run = 0, b_c1 = 0, b_c2 = 0, b_fc = 0;
    always @(posedge clk) begin
        if (run && dut.init_done && !dut.busy) t_run <= cyc;
        if (dut.rA_done && dut.ph == ((MODE == 2) ? 2'd1 : 2'd0)) b_c1 <= cyc - t_run;
        if ((MODE == 1 && dut.rA_done && dut.ph == 2'd2) || (MODE == 2 && dut.rB_done)) b_c2 <= cyc - t_run;
        if ((MODE == 1 && dut.fD_done) || (MODE == 2 && dut.fS_done)) b_fc <= cyc - t_run;
    end
`endif

    integer k, i, errs = 0, t_go, d_cyc = 0, d_first = -1;
    initial begin
        repeat (20) @(negedge clk);
        rst = 1'b0;
        for (k = 0; k < NIMG; k = k + 1) begin
            while (cyc < T0 + k*SLOT - 800) @(negedge clk);
            if (!init_done || busy) begin errs = errs + 1; $display("ERROR img %0d: not ready (init %b busy %b)", k, init_done, busy); end
            for (i = 0; i < 784; i = i + 1) begin @(negedge clk); px_we = 1'b1; px_addr = i; px_data = pix[k*784 + i]; end
            @(negedge clk); px_we = 1'b0;
            while (cyc < T0 + k*SLOT - 1) @(negedge clk);
            run = 1'b1; t_go = cyc + 1;                  // sampled at the next rising edge
            if (t_go != T0 + k*SLOT) begin errs = errs + 1; $display("SLOT ERROR img %0d: run at %0d, scheduled %0d", k, t_go, T0 + k*SLOT); end
            @(negedge clk); run = 1'b0;
            while (!done) @(negedge clk);
            d_cyc = cyc - t_go;
            if (d_first < 0) d_first = d_cyc;
            if (d_cyc != d_first) begin errs = errs + 1; $display("ERROR img %0d: done after %0d cycles, img0 %0d", k, d_cyc, d_first); end
            if (EXP_DONE != 0 && d_cyc != EXP_DONE) begin errs = errs + 1; $display("ERROR img %0d: done after %0d cycles, RTL %0d", k, d_cyc, EXP_DONE); end
            for (i = 0; i < NCLS; i = i + 1) begin
                sc_idx = i; @(negedge clk); @(negedge clk);
                if (sc_val !== scores[k*2*NCLS + ((MODE == 2) ? NCLS : 0) + i]) begin
                    errs = errs + 1;
                    if (errs <= 5) $display("SCORE MISMATCH img %0d [%0d]: %0d expected %0d", k, i, $signed(sc_val), $signed(scores[k*2*NCLS + ((MODE == 2) ? NCLS : 0) + i]));
                end
            end
            if (((MODE == 2) ? pred_s : pred_d) !== ((MODE == 2) ? exp_m[k][7:0] : exp_m[k][15:8])) begin
                errs = errs + 1; $display("PRED MISMATCH img %0d", k);
            end
            if (cyc >= T0 + (k+1)*SLOT - 800) begin
                errs = errs + 1; $display("SLOT ERROR img %0d: done+readout end at %0d, next load at %0d (SLOT %0d too short)", k, cyc, T0 + (k+1)*SLOT - 800, SLOT);
            end
        end
`ifdef RTL
        $display("STAGEC_BOUND: mode=%0d c1=%0d c2=%0d fc=%0d done=%0d", MODE, b_c1, b_c2, b_fc, d_first);
`endif
        $display("PWR_RESULT: mode=%0d images=%0d errs=%0d done_cycle=%0d %s", MODE, NIMG, errs, d_first, errs == 0 ? "PASS" : "FAIL");
        $finish;
    end
endmodule
