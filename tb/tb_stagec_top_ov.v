// tb/tb_stagec_top_ov.v -- tb_stagec_top for stagec_top_ov (overlapped core jobs): pixels in, scores out, both models.
// For each of the 20 board images (sc_pix.mem): write 784 pixels, pulse run, wait done, then
//   scores (20 per model, via the score port) == board/mem/scores.mem, predictions == board/mem/expect.mem;
//   every intermediate map read back from the design's BRAMs == the step-1 dumps (q0, q1 dense/2:4, q2 dense/2:4),
//   so a failure names the layer.
// Rules: weight rows of both cores (dense 0..2046, 2:4 weights + idx 0..1023) after all images == right after init (and
// == the ROM files); every post-init activation load into the dense core uses weight row 2047; neither patch_gen ever
// gets step while busy. The design's feature maps are simple_dp_bram (registered read).
// act_bank_mon_ov (one per core, on the core pins) counts any unsafe load / read / job start as an error, in the conv
// phase (two activation banks) and in the FC phase (rows 0..399, base 0).
// job_ov_mon (one per core, on the core pins and the capture register of the conv runner that uses the core): results
// captured in the right clock, no beat of one job added to another, no capture while the serializer is busy (this
// replaces the "capture while serializing" check of tb_stagec_top). In the FC phase only acc_flat / res_v are checked.
// Overlap must happen (n_b2b > 0) on the dense core when conv2 dense runs and on the 2:4 core when conv2 2:4 runs. It is
// not required of conv1: a patch takes 13 clocks to load and a conv1 job only 10, so conv1 jobs wait for the loader.
// MODE (default 0 = both models) is passed to stagec_top_ov; MODE 1 / 2 check only the maps, scores and prediction of the
// dense / 2:4 model, which is the only one that runs.
// Run-to-done cycles (TOP_DONE) are counted like tb_stagec_power (STAGEC_BOUND done= in phase4_step1_mode1_bounds.log):
// rising edges from the one that samples run = 1 (edge 0) to the one after which done is 1. That is one more than
// cyc_d / cyc_s in MODE 1 / 2: the design stores its counter one clock before it raises done.
// Output: TOP_RESULT: ... errs=0 PASS. An image without done after 200000 clocks ends the run with FAIL.
`timescale 1ns/1ps
module tb_stagec_top_ov;
    parameter NIMG = 20, NCLS = 20, MODE = 0;           // NIMG 1..20
    localparam NF = 20;                                 // images in the data files
    localparam WD = 200000;                             // watchdog, clocks per image
    localparam CKD = (MODE != 2), CKS = (MODE != 1);    // which models run
    localparam DAW = 11, SAW = 10;
    reg clk = 1'b0;
    always #5 clk = ~clk;                     // 100 MHz
    reg rst = 1'b1;

    reg [7:0]  pix [0:NF*784-1];
    reg [31:0] scores [0:NF*2*NCLS-1];
    reg [23:0] exp_m [0:NF-1];
    reg [7:0]  g_q0 [0:NF*784-1], g_q1d [0:NF*1352-1], g_q1s [0:NF*1352-1], g_q2d [0:NF*400-1], g_q2s [0:NF*400-1];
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
    stagec_top_ov #(.NCLS(NCLS), .MODE(MODE)) u (.clk(clk), .rst(rst), .px_we(px_we), .px_addr(px_addr), .px_data(px_data), .run(run),
        .init_done(init_done), .busy(busy), .done(done), .pred_d(pred_d), .pred_s(pred_s), .cyc_d(cyc_d), .cyc_s(cyc_s),
        .sc_model(sc_model), .sc_idx(sc_idx), .sc_val(sc_val));

    // ---------------------------------------------------------------- rule monitors
    integer v_step = 0, v_wrow = 0;
    always @(negedge clk) begin
        if ((u.u_rA.pg_step && u.u_rA.pg_busy) || (u.u_rB.pg_step && u.u_rB.pg_busy)) v_step = v_step + 1;
        if (init_done && u.u_dense.ld_we && u.u_dense.ld_addr_w != {DAW{1'b1}}) v_wrow = v_wrow + 1;
    end

    wire       d_acpt = u.u_dense.go & u.u_dense.rdy, s_acpt = u.u_s24.go & u.u_s24.rdy;    // job accepted
    wire       mon_en = !rst && init_done;
    reg        flush = 1'b0;
    act_bank_mon_ov #(.NL(1), .AW(DAW), .HAS_W2047(1)) mon_d (.clk(clk), .en(mon_en), .layer_start(u.rA_start),
        .fc(u.d_fc), .rows(u.d_fc ? 9'd400 : u.ph == 2'd2 ? 9'd72 : 9'd9), .npass(u.ph == 2'd2 ? 2'd2 : 2'd1),
        .go(d_acpt), .base_row(u.u_dense.base_d), .len_rows(u.u_dense.length), .len_rd(u.u_dense.length), .rd_last(u.u_dense.act_last),
        .ld_we(u.u_dense.ld_we), .ld_row(u.u_dense.ld_addr_d), .rd_en(u.u_dense.rd_en), .rd_row(u.u_dense.rd_addr_d),
        .w_rd_en(u.u_dense.rd_en), .w_rd_row(u.u_dense.rd_addr_w));
    act_bank_mon_ov #(.NL(8), .AW(SAW+1), .HAS_W2047(0)) mon_s (.clk(clk), .en(mon_en), .layer_start(u.rB_start),
        .fc(u.s_fc), .rows(u.s_fc ? 9'd400 : 9'd72), .npass(2'd2),
        .go(s_acpt), .base_row({u.u_s24.base_g[SAW-2:0], 2'b00}), .len_rows({u.u_s24.length, 1'b0}), .len_rd({1'b0, u.u_s24.length}),
        .rd_last(u.u_s24.act_last),
        .ld_we(u.u_s24.ld_we_a), .ld_row(u.u_s24.ld_addr_a), .rd_en(u.u_s24.rd_en_a), .rd_row(u.u_s24.rd_addr_a),
        .w_rd_en(1'b0), .w_rd_row(11'd0));
    job_ov_mon #(.ID(0)) job_d (.clk(clk), .en(mon_en), .flush(flush), .accept(d_acpt), .len(u.u_dense.length),
        .pe_valid(u.u_dense.pe_valid), .pe_clear(u.u_dense.pe_clear), .w_flat(u.u_dense.pe_weight_flat), .d_flat(u.u_dense.pe_data_flat),
        .res_v(u.u_dense.res_v), .acc_flat(u.u_dense.acc_flat),
        .cap_en(!u.d_fc), .acc_r(u.u_rA.acc_r), .ser_on(u.u_rA.ser_on), .ser_last(u.u_rA.ser_on && u.u_rA.ser_lane == 3'd7));
    job_ov_mon #(.ID(1)) job_s (.clk(clk), .en(mon_en), .flush(flush), .accept(s_acpt), .len({1'b0, u.u_s24.length}),
        .pe_valid(u.u_s24.pe_valid), .pe_clear(u.u_s24.pe_clear), .w_flat(u.u_s24.pe_weight_flat), .d_flat(u.u_s24.pe_data_flat),
        .res_v(u.u_s24.res_v), .acc_flat(u.u_s24.acc_flat),
        .cap_en(!u.s_fc), .acc_r(u.u_rB.acc_r), .ser_on(u.u_rB.ser_on), .ser_last(u.u_rB.ser_on && u.u_rB.ser_lane == 3'd7));

    // conv layer lengths of the last image, runner start pulse -> done pulse
    integer t = 0, t_a = 0, t_b = 0, l_c1d = 0, l_c1s = 0, l_c2d = 0, l_c2s = 0;
    // conv jobs per layer (0 conv1 dense, 1 conv1 2:4, 2 conv2 dense, 3 conv2 2:4): count, min / max accept distance
    integer pj [0:3], pmin [0:3], pmax [0:3], pa_d = -1, pa_s = -1, y;
    initial for (y = 0; y < 4; y = y + 1) begin pj[y] = 0; pmin[y] = 0; pmax[y] = 0; end
    task per; input integer ly, prev; begin
        pj[ly] = pj[ly] + 1;
        if (prev >= 0) begin
            if (pmin[ly] == 0 || t - prev < pmin[ly]) pmin[ly] = t - prev;
            if (t - prev > pmax[ly]) pmax[ly] = t - prev;
        end
    end endtask
    always @(negedge clk) begin
        t = t + 1;
        if (u.rA_done) case (u.ph) 2'd0: l_c1d = t - t_a; 2'd1: l_c1s = t - t_a; default: l_c2d = t - t_a; endcase
        if (u.rB_done) l_c2s = t - t_b;
        if (u.rA_start) begin t_a = t; pa_d = -1; end
        if (u.rB_start) begin t_b = t; pa_s = -1; end
        if (mon_en && d_acpt && !u.d_fc) begin per(u.ph, pa_d); pa_d = t; end
        if (mon_en && s_acpt && !u.s_fc) begin per(3, pa_s); pa_s = t; end
    end

    // rising clock edges, for run .. done
    integer pcyc = 0, t_go, d_cyc, dmin = 0, dmax = 0;
    always @(posedge clk) pcyc <= pcyc + 1;

    reg [63:0] snap_dw [0:(1<<DAW)-2];
    reg [63:0] snap_sw [0:(1<<SAW)-1];
    reg [15:0] snap_si [0:(1<<SAW)-1];
    integer k, i, r, w, tmo = 0, e_job, e_sc = 0, e_pred = 0, e_q0 = 0, e_q1d = 0, e_q1s = 0, e_q2d = 0, e_q2s = 0, e_rom = 0, w_changed = 0;
    integer n_sc = 0, n_pred = 0, ok_d = 0, ok_s = 0, cd0, cs0, cdmin, cdmax, csmin, csmax, cdsum = 0, cssum = 0, errs;

    initial begin
        repeat (20) @(negedge clk);
        rst = 1'b0;
        w = 0;
        while (!init_done && w < WD) begin @(negedge clk); w = w + 1; end
        if (!init_done) begin tmo = 1; $display("TOP_TIMEOUT: init_done missing: FAIL"); end
        repeat (2) @(negedge clk);
        // weights after init == ROM files, then snapshot
        for (r = 0; r < 1362; r = r + 1) if (u.u_dense.u_bram_w.mem[r] !== (r < 1200 ? r_wd[r] : r_cwd[r - 1200])) e_rom = e_rom + 1;
        for (r = 0; r < 672; r = r + 1)
            if (u.u_s24.u_bram_w.mem[r] !== (r < 600 ? r_w24[r] : r_cw24[r - 600]) ||
                u.u_s24.u_bram_idx.mem[r] !== (r < 600 ? r_i24[r] : r_ci24[r - 600])) e_rom = e_rom + 1;
        for (r = 0; r < (1<<DAW) - 1; r = r + 1) snap_dw[r] = u.u_dense.u_bram_w.mem[r];
        for (r = 0; r < (1<<SAW); r = r + 1) begin snap_sw[r] = u.u_s24.u_bram_w.mem[r]; snap_si[r] = u.u_s24.u_bram_idx.mem[r]; end

        for (k = 0; k < NIMG && tmo == 0; k = k + 1) begin
            for (i = 0; i < 784; i = i + 1) begin
                @(negedge clk); px_we = 1'b1; px_addr = i; px_data = pix[k*784 + i];
            end
            @(negedge clk); px_we = 1'b0;
            @(negedge clk); run = 1'b1; t_go = pcyc + 1; @(negedge clk); run = 1'b0;   // run is sampled at edge t_go
            w = 0;
            while (!done && w < WD) begin @(negedge clk); w = w + 1; end
            if (!done) begin tmo = 1; $display("TOP_TIMEOUT: img %0d, no done after %0d clocks: FAIL", k, WD); end
            d_cyc = pcyc - t_go;
            if (k == 0 || d_cyc < dmin) dmin = d_cyc;
            if (k == 0 || d_cyc > dmax) dmax = d_cyc;
            @(negedge clk);
            // scores and predictions
            for (i = (CKD ? 0 : NCLS); i < (CKS ? 2*NCLS : NCLS); i = i + 1) begin
                sc_model = (i >= NCLS); sc_idx = i % NCLS; #1;
                n_sc = n_sc + 1;
                if (sc_val !== scores[k*2*NCLS + i]) begin
                    e_sc = e_sc + 1;
                    if (e_sc <= 5) $display("SCORE MISMATCH img %0d %s[%0d]: %0d expected %0d", k, sc_model ? "s24" : "dense",
                                            sc_idx, $signed(sc_val), $signed(scores[k*2*NCLS + i]));
                end
            end
            n_pred = n_pred + CKD + CKS;
            if ((CKD && pred_d !== exp_m[k][15:8]) || (CKS && pred_s !== exp_m[k][7:0])) begin
                e_pred = e_pred + 1; $display("PRED MISMATCH img %0d: dense %0d 2:4 %0d expected %0d %0d", k, pred_d, pred_s, exp_m[k][15:8], exp_m[k][7:0]);
            end
            if (pred_d == exp_m[k][23:16]) ok_d = ok_d + 1;
            if (pred_s == exp_m[k][23:16]) ok_s = ok_s + 1;
            // intermediate maps
            for (i = 0; i < 784; i = i + 1)  if (u.u_q0.mem[i]  !== g_q0[k*784 + i])   e_q0 = e_q0 + 1;
            if (CKD) for (i = 0; i < 1352; i = i + 1) if (u.u_q1d.mem[i] !== g_q1d[k*1352 + i]) e_q1d = e_q1d + 1;
            if (CKS) for (i = 0; i < 1352; i = i + 1) if (u.u_q1s.mem[i] !== g_q1s[k*1352 + i]) e_q1s = e_q1s + 1;
            if (CKD) for (i = 0; i < 400; i = i + 1)  if (u.u_q2d.mem[i] !== g_q2d[k*400 + i])  e_q2d = e_q2d + 1;
            if (CKS) for (i = 0; i < 400; i = i + 1)  if (u.u_q2s.mem[i] !== g_q2s[k*400 + i])  e_q2s = e_q2s + 1;
            if (k == 0) begin cdmin = cyc_d; cdmax = cyc_d; csmin = cyc_s; csmax = cyc_s; cd0 = cyc_d; cs0 = cyc_s; end
            if (cyc_d < cdmin) cdmin = cyc_d; if (cyc_d > cdmax) cdmax = cyc_d;
            if (cyc_s < csmin) csmin = cyc_s; if (cyc_s > csmax) csmax = cyc_s;
            cdsum = cdsum + cyc_d; cssum = cssum + cyc_s;
            $display("TOP: img %0d label %0d pred dense %0d 2:4 %0d | cycles dense %0d 2:4 %0d | errs so far sc %0d pred %0d maps %0d",
                     k, exp_m[k][23:16], pred_d, pred_s, cyc_d, cyc_s, e_sc, e_pred, e_q0 + e_q1d + e_q1s + e_q2d + e_q2s);
        end
        @(negedge clk); #1 flush = 1'b1;                 // the monitors look for unfinished jobs
        repeat (2) @(negedge clk); #1;
        for (r = 0; r < (1<<DAW) - 1; r = r + 1) if (u.u_dense.u_bram_w.mem[r] !== snap_dw[r]) w_changed = w_changed + 1;
        for (r = 0; r < (1<<SAW); r = r + 1)
            if (u.u_s24.u_bram_w.mem[r] !== snap_sw[r] || u.u_s24.u_bram_idx.mem[r] !== snap_si[r]) w_changed = w_changed + 1;
        // every accepted job finished and gave one result; jobs overlap where the loader is not the limit
        e_job = (job_d.n_acc != job_d.n_res) + (job_d.n_acc != job_d.n_job) + (job_s.n_acc != job_s.n_res) + (job_s.n_acc != job_s.n_job)
              + (job_d.n_acc == 0) + (CKS && job_s.n_acc == 0) + (CKD && job_d.n_b2b == 0) + (CKS && job_s.n_b2b == 0);
        errs = e_sc + e_pred + e_q0 + e_q1d + e_q1s + e_q2d + e_q2s + e_rom + w_changed + v_step + v_wrow + tmo
             + mon_d.errs + mon_s.errs + (mon_d.n_ov == 0) + (CKS && mon_s.n_ov == 0) + job_d.errs + job_s.errs + e_job;
        $display("TOP_LAYERS: q0=%0d q1_dense=%0d q1_s24=%0d q2_dense=%0d q2_s24=%0d mismatching bytes over %0d images",
                 e_q0, e_q1d, e_q1s, e_q2d, e_q2s, NIMG);
        $display("TOP_SCORES: scores_checked=%0d score_errs=%0d preds_checked=%0d pred_errs=%0d | correct vs label: dense %0d/%0d 2:4 %0d/%0d",
                 n_sc, e_sc, n_pred, e_pred, ok_d, NIMG, ok_s, NIMG);
        $display("TOP_RULES: weights_after_init_vs_rom=%0d weight_rows_changed=%0d act_loads_not_row2047=%0d step_while_busy=%0d",
                 e_rom, w_changed, v_wrow, v_step);
        $display("TOP_BANKS: a_load_into_read_bank=%0d b_same_addr_rd_wr=%0d c_job_on_incomplete_bank=%0d d_weight_rd_2047_during_load=%0d leftover=%0d e_r=%0d | jobs %0d, load clocks %0d, conv load clocks while computing: dense core %0d 2:4 core %0d",
                 mon_d.e_a + mon_s.e_a, mon_d.e_b + mon_s.e_b, mon_d.e_c + mon_s.e_c, mon_d.e_d, mon_d.e_l + mon_s.e_l, mon_d.e_r + mon_s.e_r,
                 mon_d.n_job + mon_s.n_job, mon_d.n_ld + mon_s.n_ld, mon_d.n_ov, mon_s.n_ov);
        $display("TOP_JOBS: e_cap=%0d e_mix=%0d e_ser=%0d e_left=%0d count_errs=%0d | dense core: accepted %0d finished %0d results %0d back-to-back %0d | 2:4 core: accepted %0d finished %0d results %0d back-to-back %0d",
                 job_d.e_cap + job_s.e_cap, job_d.e_mix + job_s.e_mix, job_d.e_ser + job_s.e_ser, job_d.e_left + job_s.e_left, e_job,
                 job_d.n_acc, job_d.n_job, job_d.n_res, job_d.n_b2b, job_s.n_acc, job_s.n_job, job_s.n_res, job_s.n_b2b);
        $display("TOP_PERIODS (accept to accept, min..max, all images; 0 = did not run): conv1_dense=%0d..%0d (%0d jobs) conv1_s24=%0d..%0d (%0d jobs) conv2_dense=%0d..%0d (%0d jobs) conv2_s24=%0d..%0d (%0d jobs)",
                 pmin[0], pmax[0], pj[0], pmin[1], pmax[1], pj[1], pmin[2], pmax[2], pj[2], pmin[3], pmax[3], pj[3]);
        $display("TOP_LAYER_CYCLES (MODE=%0d, last image, runner start..done, 0 = did not run): conv1_dense=%0d conv1_s24=%0d conv2_dense=%0d conv2_s24=%0d",
                 MODE, l_c1d, l_c1s, l_c2d, l_c2s);
        $display("TOP_CYCLES (run..last score, 10 ns clock): dense img0 %0d min %0d max %0d mean %0d | 2:4 img0 %0d min %0d max %0d mean %0d",
                 cd0, cdmin, cdmax, cdsum / NIMG, cs0, csmin, csmax, cssum / NIMG);
        $display("TOP_DONE (run..done, counted as in phase4_step1_mode1_bounds.log): mode=%0d min=%0d max=%0d", MODE, dmin, dmax);
        $display("TOP_RESULT: mode=%0d images=%0d scores=%0d preds=%0d errs=%0d %s", MODE, NIMG, n_sc, n_pred, errs,
                 (errs == 0 && n_sc == NIMG*(CKD + CKS)*NCLS && n_pred == (CKD + CKS)*NIMG) ? "PASS" : "FAIL");
        $finish;
    end
endmodule
