// tb/tb_stagec_top.v -- Stage C step 5b: the whole CNN on chip, pixels in, scores out, both models.
// For each of the 20 board images (sc_pix.mem): write 784 pixels, pulse run, wait done, then
//   scores (20 per model, via the score port) == board/mem/scores.mem, predictions == board/mem/expect.mem;
//   every intermediate map read back from the design's BRAMs == the step-1 dumps (q0, q1 dense/2:4, q2 dense/2:4),
//   so a failure names the layer.
// Rules: weight rows of both cores (dense 0..2046, 2:4 weights + idx 0..1023) after all 20 inferences == right after
// init (and == the ROM files); every post-init activation load into accel_top uses weight row 2047; neither
// patch_gen ever gets step while busy; no runner captures while serializing. The design's feature maps are
// simple_dp_bram (registered read).
// Output: TOP_RESULT: ... errs=0 PASS
`timescale 1ns/1ps
module tb_stagec_top;
    parameter NIMG = 20, NCLS = 20;
    localparam DAW = 11, SAW = 10;
    reg clk = 1'b0;
    always #5 clk = ~clk;                     // 100 MHz
    reg rst = 1'b1;

    reg [7:0]  pix [0:NIMG*784-1];
    reg [31:0] scores [0:NIMG*2*NCLS-1];
    reg [23:0] exp_m [0:NIMG-1];
    reg [7:0]  g_q0 [0:NIMG*784-1], g_q1d [0:NIMG*1352-1], g_q1s [0:NIMG*1352-1], g_q2d [0:NIMG*400-1], g_q2s [0:NIMG*400-1];
    reg [63:0] r_wd [0:1199], r_cwd [0:161], r_w24 [0:599], r_cw24 [0:71];
    reg [15:0] r_i24 [0:599], r_ci24 [0:71];
    initial begin
        $readmemh("sc_pix.mem", pix); $readmemh("scores.mem", scores); $readmemh("expect.mem", exp_m);
        $readmemh("g_q0.mem", g_q0); $readmemh("g_q1_d.mem", g_q1d); $readmemh("g_q1_s.mem", g_q1s);
        $readmemh("g_q2_d.mem", g_q2d); $readmemh("g_q2_s.mem", g_q2s);
        $readmemh("wd.mem", r_wd); $readmemh("sc_wd.mem", r_cwd); $readmemh("w24.mem", r_w24); $readmemh("sc_w24.mem", r_cw24);
        $readmemh("idx24.mem", r_i24); $readmemh("sc_idx24.mem", r_ci24);
    end

    reg        px_we = 1'b0, run = 1'b0, sc_model = 1'b0;
    reg  [9:0] px_addr = 0;
    reg  [7:0] px_data = 0;
    reg  [4:0] sc_idx = 0;
    wire       init_done, busy, done;
    wire [4:0] pred_d, pred_s;
    wire [19:0] cyc_d, cyc_s;
    wire [31:0] sc_val;
    stagec_top #(.NCLS(NCLS)) u (.clk(clk), .rst(rst), .px_we(px_we), .px_addr(px_addr), .px_data(px_data), .run(run),
        .init_done(init_done), .busy(busy), .done(done), .pred_d(pred_d), .pred_s(pred_s), .cyc_d(cyc_d), .cyc_s(cyc_s),
        .sc_model(sc_model), .sc_idx(sc_idx), .sc_val(sc_val));

    // ---------------------------------------------------------------- rule monitors
    integer v_step = 0, v_ser = 0, v_wrow = 0;
    always @(negedge clk) begin
        if ((u.u_rA.pg_step && u.u_rA.pg_busy) || (u.u_rB.pg_step && u.u_rB.pg_busy)) v_step = v_step + 1;
        if ((u.u_rA.st == 3'd4 && u.u_rA.c_done && u.u_rA.ser_on) || (u.u_rB.st == 3'd4 && u.u_rB.c_done && u.u_rB.ser_on)) v_ser = v_ser + 1;
        if (init_done && u.u_dense.ld_we && u.u_dense.ld_addr_w != {DAW{1'b1}}) v_wrow = v_wrow + 1;
    end

    reg [63:0] snap_dw [0:(1<<DAW)-2];
    reg [63:0] snap_sw [0:(1<<SAW)-1];
    reg [15:0] snap_si [0:(1<<SAW)-1];
    integer k, i, r, e_sc = 0, e_pred = 0, e_q0 = 0, e_q1d = 0, e_q1s = 0, e_q2d = 0, e_q2s = 0, e_rom = 0, w_changed = 0;
    integer n_sc = 0, n_pred = 0, ok_d = 0, ok_s = 0, cd0, cs0, cdmin, cdmax, csmin, csmax, cdsum = 0, cssum = 0, errs;
    reg [31:0] ex;

    initial begin
        repeat (20) @(negedge clk);
        rst = 1'b0;
        while (!init_done) @(negedge clk);
        repeat (2) @(negedge clk);
        // weights after init == ROM files, then snapshot
        for (r = 0; r < 1362; r = r + 1) if (u.u_dense.u_bram_w.mem[r] !== (r < 1200 ? r_wd[r] : r_cwd[r - 1200])) e_rom = e_rom + 1;
        for (r = 0; r < 672; r = r + 1)
            if (u.u_s24.u_bram_w.mem[r] !== (r < 600 ? r_w24[r] : r_cw24[r - 600]) ||
                u.u_s24.u_bram_idx.mem[r] !== (r < 600 ? r_i24[r] : r_ci24[r - 600])) e_rom = e_rom + 1;
        for (r = 0; r < (1<<DAW) - 1; r = r + 1) snap_dw[r] = u.u_dense.u_bram_w.mem[r];
        for (r = 0; r < (1<<SAW); r = r + 1) begin snap_sw[r] = u.u_s24.u_bram_w.mem[r]; snap_si[r] = u.u_s24.u_bram_idx.mem[r]; end

        for (k = 0; k < NIMG; k = k + 1) begin
            for (i = 0; i < 784; i = i + 1) begin
                @(negedge clk); px_we = 1'b1; px_addr = i; px_data = pix[k*784 + i];
            end
            @(negedge clk); px_we = 1'b0;
            @(negedge clk); run = 1'b1; @(negedge clk); run = 1'b0;
            while (!done) @(negedge clk);
            @(negedge clk);
            // scores and predictions
            for (i = 0; i < 2*NCLS; i = i + 1) begin
                sc_model = (i >= NCLS); sc_idx = i % NCLS; #1;
                n_sc = n_sc + 1;
                if (sc_val !== scores[k*2*NCLS + i]) begin
                    e_sc = e_sc + 1;
                    if (e_sc <= 5) $display("SCORE MISMATCH img %0d %s[%0d]: %0d expected %0d", k, sc_model ? "s24" : "dense",
                                            sc_idx, $signed(sc_val), $signed(scores[k*2*NCLS + i]));
                end
            end
            n_pred = n_pred + 2;
            if (pred_d !== exp_m[k][15:8] || pred_s !== exp_m[k][7:0]) begin
                e_pred = e_pred + 1; $display("PRED MISMATCH img %0d: dense %0d 2:4 %0d expected %0d %0d", k, pred_d, pred_s, exp_m[k][15:8], exp_m[k][7:0]);
            end
            if (pred_d == exp_m[k][23:16]) ok_d = ok_d + 1;
            if (pred_s == exp_m[k][23:16]) ok_s = ok_s + 1;
            // intermediate maps
            for (i = 0; i < 784; i = i + 1)  if (u.u_q0.mem[i]  !== g_q0[k*784 + i])   e_q0 = e_q0 + 1;
            for (i = 0; i < 1352; i = i + 1) if (u.u_q1d.mem[i] !== g_q1d[k*1352 + i]) e_q1d = e_q1d + 1;
            for (i = 0; i < 1352; i = i + 1) if (u.u_q1s.mem[i] !== g_q1s[k*1352 + i]) e_q1s = e_q1s + 1;
            for (i = 0; i < 400; i = i + 1)  if (u.u_q2d.mem[i] !== g_q2d[k*400 + i])  e_q2d = e_q2d + 1;
            for (i = 0; i < 400; i = i + 1)  if (u.u_q2s.mem[i] !== g_q2s[k*400 + i])  e_q2s = e_q2s + 1;
            if (k == 0) begin cdmin = cyc_d; cdmax = cyc_d; csmin = cyc_s; csmax = cyc_s; cd0 = cyc_d; cs0 = cyc_s; end
            if (cyc_d < cdmin) cdmin = cyc_d; if (cyc_d > cdmax) cdmax = cyc_d;
            if (cyc_s < csmin) csmin = cyc_s; if (cyc_s > csmax) csmax = cyc_s;
            cdsum = cdsum + cyc_d; cssum = cssum + cyc_s;
            $display("TOP: img %0d label %0d pred dense %0d 2:4 %0d | cycles dense %0d 2:4 %0d | errs so far sc %0d pred %0d maps %0d",
                     k, exp_m[k][23:16], pred_d, pred_s, cyc_d, cyc_s, e_sc, e_pred, e_q0 + e_q1d + e_q1s + e_q2d + e_q2s);
        end
        for (r = 0; r < (1<<DAW) - 1; r = r + 1) if (u.u_dense.u_bram_w.mem[r] !== snap_dw[r]) w_changed = w_changed + 1;
        for (r = 0; r < (1<<SAW); r = r + 1)
            if (u.u_s24.u_bram_w.mem[r] !== snap_sw[r] || u.u_s24.u_bram_idx.mem[r] !== snap_si[r]) w_changed = w_changed + 1;
        errs = e_sc + e_pred + e_q0 + e_q1d + e_q1s + e_q2d + e_q2s + e_rom + w_changed + v_step + v_ser + v_wrow;
        $display("TOP_LAYERS: q0=%0d q1_dense=%0d q1_s24=%0d q2_dense=%0d q2_s24=%0d mismatching bytes over %0d images",
                 e_q0, e_q1d, e_q1s, e_q2d, e_q2s, NIMG);
        $display("TOP_SCORES: scores_checked=%0d score_errs=%0d preds_checked=%0d pred_errs=%0d | correct vs label: dense %0d/%0d 2:4 %0d/%0d",
                 n_sc, e_sc, n_pred, e_pred, ok_d, NIMG, ok_s, NIMG);
        $display("TOP_RULES: weights_after_init_vs_rom=%0d weight_rows_changed=%0d act_loads_not_row2047=%0d step_while_busy=%0d capture_while_serializing=%0d",
                 e_rom, w_changed, v_wrow, v_step, v_ser);
        $display("TOP_CYCLES (run..last score, 10 ns clock): dense img0 %0d min %0d max %0d mean %0d | 2:4 img0 %0d min %0d max %0d mean %0d",
                 cd0, cdmin, cdmax, cdsum / NIMG, cs0, csmin, csmax, cssum / NIMG);
        $display("TOP_RESULT: images=%0d scores=%0d preds=%0d errs=%0d %s", NIMG, n_sc, n_pred, errs,
                 (errs == 0 && n_sc == NIMG*2*NCLS && n_pred == 2*NIMG) ? "PASS" : "FAIL");
        $finish;
    end
endmodule
