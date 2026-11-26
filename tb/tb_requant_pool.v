// tb/tb_requant_pool.v -- Stage C step 3: requant_pool vs the step-1 dumps and IntNet edge cases.
// Part A (pooled): for 20 board images x {dense, 2:4} x {conv1, conv2}, the dumped conv sums (c1acc / c2acc) are fed
//   one sample per clock in 2x2-window order (window, then position in window, then channel), with the exported
//   B (sc_bias_*.mem) and M/S (sc_rq_*.mem); every pooled output must equal the dumped q1 / q2.
//   conv2 uses positions 0..9 x 0..9 only (the floor pool drops row/col 10). An idle cycle every 13 samples
//   checks the valid gating.
// Part B (requant only, in_first = in_last = 1): requant_edge.mem, expected q from IntNet.requant (cnn_24.py:267-269).
// Files: c1_d c1_s c2_d c2_s q1_d q1_s q2_d q2_s sc_bias_d sc_bias_s sc_rq_d sc_rq_s requant_edge (.mem)
// Output: RQP_RESULT: ... errs=0 PASS
`timescale 1ns/1ps
module tb_requant_pool;
    parameter NIMG = 20;
    localparam MAXE = 4096, MAXQ = 131072, MAXS = 300000;

    reg clk = 1'b0;
    always #5 clk = ~clk;
    reg rst = 1'b1;

    // one array per model (index m: 0 = dense, 1 = 2:4)
    reg [31:0] c1_d [0:NIMG*5408-1], c1_s [0:NIMG*5408-1];
    reg [31:0] c2_d [0:NIMG*1936-1], c2_s [0:NIMG*1936-1];
    reg [7:0]  q1_d [0:NIMG*1352-1], q1_s [0:NIMG*1352-1];
    reg [7:0]  q2_d [0:NIMG*400-1],  q2_s [0:NIMG*400-1];
    reg [31:0] b_d [0:23], b_s [0:23];
    reg [31:0] rq_d [0:3], rq_s [0:3];
    reg [95:0] ev [0:MAXE-1];
    initial begin
        $readmemh("c1_d.mem", c1_d); $readmemh("c1_s.mem", c1_s);
        $readmemh("c2_d.mem", c2_d); $readmemh("c2_s.mem", c2_s);
        $readmemh("q1_d.mem", q1_d); $readmemh("q1_s.mem", q1_s);
        $readmemh("q2_d.mem", q2_d); $readmemh("q2_s.mem", q2_s);
        $readmemh("sc_bias_d.mem", b_d); $readmemh("sc_bias_s.mem", b_s);
        $readmemh("sc_rq_d.mem", rq_d); $readmemh("sc_rq_s.mem", rq_s);
        $readmemh("requant_edge.mem", ev);
    end
    function [31:0] C1(input integer mm, input integer i); C1 = mm ? c1_s[i] : c1_d[i]; endfunction
    function [31:0] C2(input integer mm, input integer i); C2 = mm ? c2_s[i] : c2_d[i]; endfunction
    function [7:0]  Q1(input integer mm, input integer i); Q1 = mm ? q1_s[i] : q1_d[i]; endfunction
    function [7:0]  Q2(input integer mm, input integer i); Q2 = mm ? q2_s[i] : q2_d[i]; endfunction
    function [31:0] BI(input integer mm, input integer i); BI = mm ? b_s[i]  : b_d[i];  endfunction
    function [31:0] RQ(input integer mm, input integer i); RQ = mm ? rq_s[i] : rq_d[i]; endfunction

    reg               in_valid = 1'b0, in_first = 1'b0, in_last = 1'b0;
    reg signed [31:0] in_acc = 0, in_bias = 0;
    reg        [14:0] in_m = 0;
    reg        [4:0]  in_s = 1;
    reg        [3:0]  in_ch = 0;
    wire              rq_valid, out_valid;
    wire       [3:0]  rq_ch, out_ch;
    wire       [6:0]  rq_q, out_q;
    requant_pool #(.N_CH(16), .CH_W(4)) dut (
        .clk(clk), .rst(rst),
        .in_valid(in_valid), .in_acc(in_acc), .in_bias(in_bias), .in_m(in_m), .in_s(in_s), .in_ch(in_ch),
        .in_first(in_first), .in_last(in_last),
        .rq_valid(rq_valid), .rq_ch(rq_ch), .rq_q(rq_q),
        .out_valid(out_valid), .out_ch(out_ch), .out_q(out_q));

    // expected-output FIFO (filled by the driver on every in_last sample)
    reg [3:0] e_ch [0:MAXQ-1];
    reg [6:0] e_q  [0:MAXQ-1];
    reg       e_ev [0:MAXQ-1];
    // per-sample FIFO for the pre-pool output rq_q: checked only for edge samples (expected = IntNet.requant)
    reg [6:0] r_q  [0:MAXS-1];
    reg       r_chk [0:MAXS-1];
    integer   rwr = 0, rrd = 0, rq_ok = 0;
    integer wr = 0, rd = 0, errs = 0, samples = 0, pooled_ok = 0, ev_n = 0, ev_ok = 0, clamp0 = 0, clamp127 = 0;
    integer m, k, L, py, px, qd, ch, n, NW, NC, W, H, fed;
    reg [6:0] exp_q;

    always @(negedge clk) begin
        if (out_valid) begin
            if (rd >= wr) begin
                errs = errs + 1; $display("ERROR: unexpected output ch %0d q %0d", out_ch, out_q);
            end else begin
                if (out_ch !== e_ch[rd] || out_q !== e_q[rd]) begin
                    errs = errs + 1;
                    if (errs <= 10) $display("MISMATCH #%0d %s: ch %0d q %0d (rq %0d), expected ch %0d q %0d", rd,
                                             e_ev[rd] ? "edge" : "pool", out_ch, out_q, rq_q, e_ch[rd], e_q[rd]);
                    // (rq_q shown for information; it is checked against its own FIFO below)
                end else if (e_ev[rd]) ev_ok = ev_ok + 1;
                else pooled_ok = pooled_ok + 1;
                rd = rd + 1;
            end
        end
    end

    always @(negedge clk) begin
        if (rq_valid) begin
            if (rrd >= rwr) begin errs = errs + 1; $display("ERROR: unexpected rq_valid"); end
            else begin
                if (r_chk[rrd]) begin
                    if (rq_q !== r_q[rrd]) begin
                        errs = errs + 1;
                        if (errs <= 10) $display("MISMATCH rq sample #%0d: rq %0d expected %0d", rrd, rq_q, r_q[rrd]);
                    end else rq_ok = rq_ok + 1;
                end
                rrd = rrd + 1;
            end
        end
    end

    task feed(input signed [31:0] acc, input signed [31:0] b, input [14:0] mm, input [4:0] ss, input [3:0] c,
              input f, input l, input [6:0] eq, input is_ev);
        begin
            @(negedge clk);
            in_valid = 1'b1; in_acc = acc; in_bias = b; in_m = mm; in_s = ss; in_ch = c; in_first = f; in_last = l;
            if (l) begin e_ch[wr] = c; e_q[wr] = eq; e_ev[wr] = is_ev; wr = wr + 1; end
            r_q[rwr] = eq; r_chk[rwr] = is_ev; rwr = rwr + 1;
            samples = samples + 1; fed = fed + 1;
            if (fed % 13 == 0) begin @(negedge clk); in_valid = 1'b0; end
        end
    endtask

    initial begin
        fed = 0;
        repeat (10) @(negedge clk);
        rst = 1'b0;
        repeat (3) @(negedge clk);
        // ---------------- part A: pooled, from the dumps
        for (m = 0; m < 2; m = m + 1)
            for (k = 0; k < NIMG; k = k + 1)
                for (L = 1; L <= 2; L = L + 1) begin
                    NW = (L == 1) ? 13 : 5;  NC = (L == 1) ? 8 : 16;  W = (L == 1) ? 26 : 11;
                    for (py = 0; py < NW; py = py + 1)
                        for (px = 0; px < NW; px = px + 1)
                            for (qd = 0; qd < 4; qd = qd + 1)
                                for (ch = 0; ch < NC; ch = ch + 1) begin
                                    if (L == 1) begin
                                        exp_q = Q1(m, k*1352 + ch*169 + py*13 + px);
                                        feed(C1(m, k*5408 + ch*676 + (2*py + qd/2)*W + 2*px + qd%2), BI(m, ch),
                                             RQ(m, 0), RQ(m, 1), ch, qd == 0, qd == 3, exp_q, 1'b0);
                                    end else begin
                                        exp_q = Q2(m, k*400 + ch*25 + py*5 + px);
                                        feed(C2(m, k*1936 + ch*121 + (2*py + qd/2)*W + 2*px + qd%2), BI(m, 8 + ch),
                                             RQ(m, 2), RQ(m, 3), ch, qd == 0, qd == 3, exp_q, 1'b0);
                                    end
                                end
                end
        // ---------------- part B: requant edge cases (no pooling)
        for (n = 0; n < MAXE && ev[n] !== {96{1'bx}}; n = n + 1) begin
            feed(ev[n][95:64], ev[n][63:32], ev[n][30:16], ev[n][12:8], 4'd0, 1'b1, 1'b1,
                 ev[n][6:0], 1'b1);
            ev_n = ev_n + 1;
            if (ev[n][7:0] == 0) clamp0 = clamp0 + 1;
            if (ev[n][7:0] == 127) clamp127 = clamp127 + 1;
        end
        @(negedge clk); in_valid = 1'b0;
        repeat (12) @(negedge clk);
        if (rd != wr) begin errs = errs + 1; $display("ERROR: %0d outputs expected, %0d arrived", wr, rd); end
        if (rrd != rwr) begin errs = errs + 1; $display("ERROR: %0d rq samples expected, %0d arrived", rwr, rrd); end
        $display("RQP_POOL: models=2 images=%0d layers=2 samples_in=%0d pooled_checked=%0d", NIMG, samples - ev_n, pooled_ok);
        $display("RQP_EDGE: cases=%0d out_q_ok=%0d rq_q_ok=%0d (expected q=0: %0d, q=127: %0d)", ev_n, ev_ok, rq_ok, clamp0, clamp127);
        $display("RQP_RESULT: cases=%0d values_in=%0d errs=%0d %s", wr, samples, errs,
                 (errs == 0 && rd == wr && rrd == rwr && pooled_ok + ev_ok == wr && rq_ok == ev_n) ? "PASS" : "FAIL");
        $finish;
    end
endmodule
