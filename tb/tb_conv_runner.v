// tb/tb_conv_runner.v -- Stage C step 5a: conv_runner + the UNCHANGED cores, one layer at a time, vs the step-1 dumps.
// Per board image (20), each layer runs in isolation from the dumped input, so a failure names the layer:
//   R1 conv1 dense model  on accel_top   (q0 -> q1_d)  base 1200, len 9
//   R2 conv1 2:4 model    on accel_top   (q0 -> q1_s)  base 1209, len 9
//   R3 conv2 dense model  on accel_top   (q1_d dump -> q2_d) base 1218 / 1290, len 72, 2 passes
//   R4 conv2 2:4 model    on accel24_top (q1_s dump -> q2_s) base 600 / 636, len 36 beats, 2 passes
// Rule checks (docs/STAGE_C_PLAN.md step 5): every activation load into accel_top uses weight row 2047; after all runs
// every weight row of both cores (and the 2:4 index rows) equals its value right after the initial load; patch_gen
// never sees step while busy; the serializer is idle at every capture. The feature-map BRAM model is a registered
// read (rdata <= mem[raddr] on the clock), never combinational.
// Phase 4 step 1: the patch of the next position loads into the other activation bank while the core computes;
// act_bank_mon (one per core, on the core pins) counts any unsafe load / read / job start as an error.
// Files: wd w24 idx24 sc_wd sc_w24 sc_idx24 sc_bias_d sc_bias_s sc_rq_d sc_rq_s q0 q1_d q1_s q2_d q2_s (.mem)
// Output: CR_RESULT: ... errs=0 PASS
`timescale 1ns/1ps
module tb_conv_runner;
    parameter NIMG = 20;
    parameter DROWS = 1200, SROWS = 600;
    localparam DAW = 11, SAW = 10;

    reg clk = 1'b0;
    always #5 clk = ~clk;
    reg rst = 1'b1;

    // ---------------------------------------------------------------- data
    reg [63:0] wd_fc [0:DROWS-1], sc_wd [0:161], w24_fc [0:SROWS-1], sc_w24 [0:71];
    reg [15:0] idx_fc [0:SROWS-1], sc_idx [0:71];
    reg [31:0] b_d [0:23], b_s [0:23], rq_d [0:3], rq_s [0:3];
    reg [7:0]  q0 [0:NIMG*784-1], q1_d [0:NIMG*1352-1], q1_s [0:NIMG*1352-1], q2_d [0:NIMG*400-1], q2_s [0:NIMG*400-1];
    initial begin
        $readmemh("wd.mem", wd_fc); $readmemh("sc_wd.mem", sc_wd); $readmemh("w24.mem", w24_fc); $readmemh("idx24.mem", idx_fc);
        $readmemh("sc_w24.mem", sc_w24); $readmemh("sc_idx24.mem", sc_idx);
        $readmemh("sc_bias_d.mem", b_d); $readmemh("sc_bias_s.mem", b_s); $readmemh("sc_rq_d.mem", rq_d); $readmemh("sc_rq_s.mem", rq_s);
        $readmemh("q0.mem", q0); $readmemh("q1_d.mem", q1_d); $readmemh("q1_s.mem", q1_s);
        $readmemh("q2_d.mem", q2_d); $readmemh("q2_s.mem", q2_s);
    end

    // ---------------------------------------------------------------- DUT
    reg         start = 1'b0, layer = 1'b0, npass = 1'b0;
    reg  [10:0] base_w0 = 0, base_w1 = 0;
    reg  [7:0]  len = 0;
    reg  [14:0] rq_m = 0;
    reg  [4:0]  rq_sv = 1;
    wire        busy, done, o_we, c_go, c_ld_we, c_done, c_go_bank, c_ld_bank;
    wire [10:0] fm_raddr, o_addr, c_base_w;
    reg  [7:0]  fm_rdata;
    wire [3:0]  b_ch;
    reg  [31:0] b_val;
    wire [6:0]  o_data, c_ld_row;
    wire [7:0]  c_len, c_ld_byte;
    wire [255:0] c_acc;
    conv_runner dut (.clk(clk), .rst(rst), .start(start), .layer(layer), .npass(npass), .base_w0(base_w0),
        .base_w1(base_w1), .len(len), .rq_m(rq_m), .rq_s(rq_sv), .busy(busy), .done(done),
        .fm_raddr(fm_raddr), .fm_rdata(fm_rdata), .b_ch(b_ch), .b_val(b_val),
        .o_we(o_we), .o_addr(o_addr), .o_data(o_data),
        .c_go(c_go), .c_go_bank(c_go_bank), .c_base_w(c_base_w), .c_len(c_len), .c_ld_we(c_ld_we), .c_ld_bank(c_ld_bank), .c_ld_row(c_ld_row), .c_ld_byte(c_ld_byte),
        .c_done(c_done), .c_acc(c_acc));

    // feature-map BRAM model: REGISTERED read (1-cycle latency)
    reg [7:0] fm [0:1351];
    always @(posedge clk) fm_rdata <= fm[fm_raddr];
    // output map
    reg [7:0] om [0:1351];
    reg       ow [0:1351];
    integer   o_writes = 0, o_bad_addr = 0, o_dup = 0;
    always @(posedge clk) if (o_we) begin
        if (o_addr > 1351) o_bad_addr = o_bad_addr + 1;
        else begin if (ow[o_addr]) o_dup = o_dup + 1; om[o_addr] <= {1'b0, o_data}; ow[o_addr] <= 1'b1; end
        o_writes = o_writes + 1;
    end
    // bias lookup per run
    integer bmodel = 0, boff = 0;
    always @(*) b_val = bmodel ? b_s[boff + b_ch] : b_d[boff + b_ch];

    // ---------------------------------------------------------------- the two cores + wrapper
    reg sel = 1'b0;                                    // 0 = dense core, 1 = 2:4 core
    reg init = 1'b0, i_we = 1'b0;
    reg [DAW-1:0] i_aw = 0;
    reg [63:0] i_dw = 0;
    reg [15:0] i_di = 0;
    wire d_done, s_done, d_busy, s_busy;
    wire [255:0] d_acc, s_acc;
    wire          d_ld_we   = init ? (i_we & ~sel) : (c_ld_we & ~sel);
    wire [DAW-1:0] d_ld_aw  = init ? i_aw : {DAW{1'b1}};          // activation loads -> reserved row 2047
    accel_top #(.N_PE(8), .ADDR_W(DAW), .GATE_EN(0)) u_dense (
        .clk(clk), .rst(rst), .go(c_go & ~sel), .base_w(c_base_w), .base_d({3'd0, c_go_bank, 7'd0}), .length({4'd0, c_len}),
        .busy(d_busy), .done(d_done),
        .ld_we(d_ld_we), .ld_addr_w(d_ld_aw), .ld_addr_d(init ? {DAW{1'b0}} : {3'd0, c_ld_bank, c_ld_row}),
        .ld_data_w(init ? i_dw : 64'd0), .ld_data_d({8{c_ld_byte}}),
        .acc_flat(d_acc), .skip_flat());
    accel24_top #(.N_PE(8), .ADDR_W(SAW), .GATE_EN(0)) u_s24 (
        .clk(clk), .rst(rst), .go(c_go & sel), .base_w(c_base_w[SAW-1:0]), .base_g({4'd0, c_go_bank, 5'd0}), .length({3'd0, c_len}),
        .busy(s_busy), .done(s_done),
        .ld_we_w(init & i_we & sel), .ld_addr_w(i_aw[SAW-1:0]), .ld_data_w(i_dw), .ld_data_idx(i_di),
        .ld_we_a(~init & c_ld_we & sel), .ld_addr_a({3'd0, c_ld_bank, c_ld_row}), .ld_data_a({8{c_ld_byte}}),
        .acc_flat(s_acc), .skip_flat());
    assign c_done = sel ? s_done : d_done;
    assign c_acc  = sel ? s_acc  : d_acc;

    // ---------------------------------------------------------------- rule monitors
    integer v_step_busy = 0, v_ser = 0, v_wrow = 0;
    always @(negedge clk) begin
        if (dut.pg_step && dut.pg_busy) v_step_busy = v_step_busy + 1;
        if (dut.st == 3'd4 && dut.c_done && dut.ser_on) v_ser = v_ser + 1;
        if (!init && d_ld_we && d_ld_aw != {DAW{1'b1}}) v_wrow = v_wrow + 1;
    end

    wire [8:0] m_rows = layer ? 9'd72 : 9'd9;
    wire [1:0] m_np   = npass ? 2'd2 : 2'd1;
    act_bank_mon #(.NL(1), .AW(DAW), .HAS_W2047(1)) mon_d (.clk(clk), .en(!rst && !init), .layer_start(start && !sel), .fc(1'b0),
        .rows(m_rows), .npass(m_np), .go(u_dense.go), .base_row(u_dense.base_d), .len_rows(u_dense.length), .done(u_dense.done),
        .ld_we(u_dense.ld_we), .ld_row(u_dense.ld_addr_d), .rd_en(u_dense.rd_en), .rd_row(u_dense.rd_addr_d),
        .w_rd_en(u_dense.rd_en), .w_rd_row(u_dense.rd_addr_w));
    act_bank_mon #(.NL(8), .AW(SAW+1), .HAS_W2047(0)) mon_s (.clk(clk), .en(!rst && !init), .layer_start(start && sel), .fc(1'b0),
        .rows(m_rows), .npass(m_np), .go(u_s24.go), .base_row({u_s24.base_g[SAW-2:0], 2'b00}), .len_rows({u_s24.length, 1'b0}),
        .done(u_s24.done), .ld_we(u_s24.ld_we_a), .ld_row(u_s24.ld_addr_a), .rd_en(u_s24.rd_en_a), .rd_row(u_s24.rd_addr_a),
        .w_rd_en(1'b0), .w_rd_row(11'd0));

    // weight snapshots
    reg [63:0] snap_dw [0:(1<<DAW)-2];
    reg [63:0] snap_sw [0:(1<<SAW)-1];
    reg [15:0] snap_si [0:(1<<SAW)-1];

    integer r, k, n, e, errs = 0, err_l [1:4], runs = 0, w_changed = 0, cyc, cyc_l [1:4], vals = 0;
    reg [7:0] ex;

    task run(input integer L);           // L = 1..4 as in the header; image k
        integer i, nout, base;
        begin
            // input map + parameters
            if (L <= 2) for (i = 0; i < 784; i = i + 1) fm[i] = q0[k*784 + i];
            else        for (i = 0; i < 1352; i = i + 1) fm[i] = (L == 3) ? q1_d[k*1352 + i] : q1_s[k*1352 + i];
            for (i = 0; i < 1352; i = i + 1) begin ow[i] = 1'b0; om[i] = 8'hxx; end
            sel = (L == 4); bmodel = (L == 2 || L == 4); boff = (L <= 2) ? 0 : 8;
            layer = (L >= 3); npass = (L >= 3);
            base_w0 = (L == 1) ? DROWS : (L == 2) ? DROWS + 9 : (L == 3) ? DROWS + 18 : SROWS;
            base_w1 = (L == 3) ? DROWS + 90 : SROWS + 36;
            len = (L <= 2) ? 9 : (L == 3) ? 72 : 36;
            rq_m  = bmodel ? rq_s[(L <= 2) ? 0 : 2] : rq_d[(L <= 2) ? 0 : 2];
            rq_sv = bmodel ? rq_s[(L <= 2) ? 1 : 3] : rq_d[(L <= 2) ? 1 : 3];
            o_writes = 0;
            @(negedge clk); start = 1'b1; @(negedge clk); start = 1'b0; cyc = 1;
            while (!done) begin @(negedge clk); cyc = cyc + 1; end
            repeat (3) @(negedge clk);
            if (k == 0) cyc_l[L] = cyc;
            // compare
            nout = (L <= 2) ? 1352 : 400;
            for (i = 0; i < nout; i = i + 1) begin
                ex = (L == 1) ? q1_d[k*1352 + i] : (L == 2) ? q1_s[k*1352 + i] : (L == 3) ? q2_d[k*400 + i] : q2_s[k*400 + i];
                vals = vals + 1;
                if (!ow[i] || om[i] !== ex) begin
                    err_l[L] = err_l[L] + 1;
                    if (err_l[L] <= 3) $display("MISMATCH R%0d img %0d out %0d: got %0d (written %b) expected %0d", L, k, i, om[i], ow[i], ex);
                end
            end
            if (o_writes != nout) begin err_l[L] = err_l[L] + 1; $display("COUNT R%0d img %0d: %0d writes, expected %0d", L, k, o_writes, nout); end
            runs = runs + 1;
        end
    endtask

    initial begin
        for (e = 1; e <= 4; e = e + 1) begin err_l[e] = 0; cyc_l[e] = 0; end
        repeat (30) @(negedge clk);
        rst = 1'b0;
        repeat (5) @(negedge clk);
        // initial weight load (FC region + conv region), as the board will do
        init = 1'b1; sel = 1'b0;
        for (r = 0; r < DROWS + 162; r = r + 1) begin
            @(negedge clk); i_we = 1'b1; i_aw = r; i_dw = (r < DROWS) ? wd_fc[r] : sc_wd[r - DROWS];
        end
        @(negedge clk); i_we = 1'b0; sel = 1'b1;
        for (r = 0; r < SROWS + 72; r = r + 1) begin
            @(negedge clk); i_we = 1'b1; i_aw = r;
            i_dw = (r < SROWS) ? w24_fc[r] : sc_w24[r - SROWS]; i_di = (r < SROWS) ? idx_fc[r] : sc_idx[r - SROWS];
        end
        @(negedge clk); i_we = 1'b0; init = 1'b0; sel = 1'b0;
        repeat (3) @(negedge clk);
        for (r = 0; r < (1<<DAW) - 1; r = r + 1) snap_dw[r] = u_dense.u_bram_w.mem[r];
        for (r = 0; r < (1<<SAW); r = r + 1) begin snap_sw[r] = u_s24.u_bram_w.mem[r]; snap_si[r] = u_s24.u_bram_idx.mem[r]; end

        for (k = 0; k < NIMG; k = k + 1) begin
            run(1); run(2); run(3); run(4);
            $display("CR: img %0d done, layer errors R1 %0d R2 %0d R3 %0d R4 %0d (t=%0t)", k, err_l[1], err_l[2], err_l[3], err_l[4], $time);
        end
        // weight rows after the full set of runs: every row of both cores unchanged (rows never written stay X)
        for (r = 0; r < (1<<DAW) - 1; r = r + 1) if (u_dense.u_bram_w.mem[r] !== snap_dw[r]) w_changed = w_changed + 1;
        for (r = 0; r < (1<<SAW); r = r + 1)
            if (u_s24.u_bram_w.mem[r] !== snap_sw[r] || u_s24.u_bram_idx.mem[r] !== snap_si[r]) w_changed = w_changed + 1;
        errs = err_l[1] + err_l[2] + err_l[3] + err_l[4] + w_changed + v_step_busy + v_ser + v_wrow + o_bad_addr + o_dup
             + mon_d.errs + mon_s.errs + (mon_d.n_ov == 0) + (mon_s.n_ov == 0);
        $display("CR_LAYERS: conv1_dense=%0d conv1_s24=%0d conv2_dense=%0d conv2_s24=%0d errors (each over %0d images)",
                 err_l[1], err_l[2], err_l[3], err_l[4], NIMG);
        $display("CR_RULES: weight_rows_changed=%0d (dense rows 0..2046 + 2:4 rows/idx 0..1023) act_loads_not_row2047=%0d step_while_busy=%0d capture_while_serializing=%0d bad_or_dup_writes=%0d",
                 w_changed, v_wrow, v_step_busy, v_ser, o_bad_addr + o_dup);
        $display("CR_BANKS: a_load_into_read_bank=%0d b_same_addr_rd_wr=%0d c_job_on_incomplete_bank=%0d d_weight_rd_2047_during_load=%0d leftover=%0d | jobs %0d, load clocks %0d, of them while computing: dense %0d 2:4 %0d (must be > 0)",
                 mon_d.e_a + mon_s.e_a, mon_d.e_b + mon_s.e_b, mon_d.e_c + mon_s.e_c, mon_d.e_d, mon_d.e_l + mon_s.e_l,
                 mon_d.n_job + mon_s.n_job, mon_d.n_ld + mon_s.n_ld, mon_d.n_ov, mon_s.n_ov);
        $display("CR_CYCLES (start..done, image 0): conv1_dense=%0d conv1_s24=%0d conv2_dense=%0d conv2_s24=%0d",
                 cyc_l[1], cyc_l[2], cyc_l[3], cyc_l[4]);
        $display("CR_RESULT: runs=%0d values=%0d errs=%0d %s", runs, vals, errs,
                 (errs == 0 && runs == 4*NIMG && vals == NIMG*2*(1352+400)) ? "PASS" : "FAIL");
        $finish;
    end
endmodule
