// tb/tb_patch_gen.v -- Stage C step 4: patch_gen vs the Python reference and the step-1 dumps.
// For both models x 20 board images: conv1 over q0 and conv2 over that model's q1. Per streamed row:
//   (a) addr / row / x / y / flags == python/gen_patch_ref.py seq_conv*.mem (same layout rules, written in Python)
//   (b) the feature-map byte at a_addr == im2col_*.mem (built in Python from the dumps by [c][y][x] indexing)
//   (c) checks computed here, independent of the reference: 2x2-window order (position n: dy,dx = n%4, window
//       n/4 row-major, win_first/win_last), conv2 never emits row 10 or column 10, first/last position,
//       position counts 676 / 100, a_row = 0..len-1 with a_last on the last, done exactly once with the last row.
// The driver waits 0..4 idle cycles between positions and also pulses step mid-stream (must be ignored).
// Files: seq_conv1 seq_conv2 im2col_c1 im2col_c2_d im2col_c2_s q0 q1_d q1_s (.mem)
// Output: PG_RESULT: ... errs=0 PASS
`timescale 1ns/1ps
module tb_patch_gen;
    parameter NIMG = 20;
    localparam L1 = 676 * 9, L2 = 100 * 72;

    reg clk = 1'b0;
    always #5 clk = ~clk;
    reg rst = 1'b1, start = 1'b0, layer = 1'b0, step = 1'b0;

    reg [31:0] seq1 [0:L1-1];
    reg [31:0] seq2 [0:L2-1];
    reg [7:0]  im1 [0:NIMG*L1-1];
    reg [7:0]  im2_d [0:NIMG*L2-1], im2_s [0:NIMG*L2-1];
    reg [7:0]  q0 [0:NIMG*784-1];
    reg [7:0]  q1_d [0:NIMG*1352-1], q1_s [0:NIMG*1352-1];
    initial begin
        $readmemh("seq_conv1.mem", seq1);  $readmemh("seq_conv2.mem", seq2);
        $readmemh("im2col_c1.mem", im1);
        $readmemh("im2col_c2_d.mem", im2_d); $readmemh("im2col_c2_s.mem", im2_s);
        $readmemh("q0.mem", q0); $readmemh("q1_d.mem", q1_d); $readmemh("q1_s.mem", q1_s);
    end

    wire        a_valid, a_last, p_win_first, p_win_last, p_layer_last, busy, done;
    wire [10:0] a_addr;
    wire [6:0]  a_row;
    wire [4:0]  p_y, p_x;
    patch_gen dut (.clk(clk), .rst(rst), .start(start), .layer(layer), .step(step),
                   .a_valid(a_valid), .a_addr(a_addr), .a_row(a_row), .a_last(a_last),
                   .p_y(p_y), .p_x(p_x), .p_win_first(p_win_first), .p_win_last(p_win_last),
                   .p_layer_last(p_layer_last), .busy(busy), .done(done));

    // run context
    integer m = 0, k = 0, L = 1, i = 0, npos = 0, plen = 9, nw = 13, runs = 0;
    integer err_seq = 0, err_val = 0, err_ord = 0, err_skip = 0, err_row = 0, err_end = 0;
    integer rows_checked = 0, pos_checked = 0, skip_seen = 0, dones = 0, win;
    reg [31:0] ref;
    reg [7:0]  fm, exp_b;

    function [7:0] FM(input integer addr);
        FM = (L == 1) ? q0[k*784 + addr] : (m ? q1_s[k*1352 + addr] : q1_d[k*1352 + addr]);
    endfunction
    function [7:0] IM(input integer j);
        IM = (L == 1) ? im1[k*L1 + j] : (m ? im2_s[k*L2 + j] : im2_d[k*L2 + j]);
    endfunction

    always @(negedge clk) begin
        if (done) dones = dones + 1;
        if (a_valid) begin
            // (a) reference stream
            ref = (L == 1) ? seq1[i] : seq2[i];
            if (a_addr !== ref[10:0] || a_row !== ref[17:11] || p_x !== ref[22:18] || p_y !== ref[27:23] ||
                a_last !== ref[28] || p_win_first !== ref[29] || p_win_last !== ref[30] || p_layer_last !== ref[31]) begin
                err_seq = err_seq + 1;
                if (err_seq <= 5) $display("SEQ MISMATCH L%0d row %0d: addr %0d row %0d y %0d x %0d | ref %08h", L, i, a_addr, a_row, p_y, p_x, ref);
            end
            // (b) patch contents
            fm = FM(a_addr); exp_b = IM(i);
            if (fm !== exp_b) begin
                err_val = err_val + 1;
                if (err_val <= 5) $display("VALUE MISMATCH m%0d img %0d L%0d row %0d: %0d expected %0d", m, k, L, i, fm, exp_b);
            end
            // (c) row counter inside the patch
            if (a_row !== (i % plen) || a_last !== ((i % plen) == plen - 1)) err_row = err_row + 1;
            // (c) position checks on the first row of each patch
            if (a_row == 0) begin
                win = npos / 4;
                if (p_y[0] !== (npos % 4) / 2 || p_x[0] !== (npos % 4) % 2 ||
                    p_y[4:1] !== win / nw || p_x[4:1] !== win % nw ||
                    p_win_first !== (npos % 4 == 0) || p_win_last !== (npos % 4 == 3) ||
                    p_layer_last !== (npos == 4*nw*nw - 1)) begin
                    err_ord = err_ord + 1;
                    if (err_ord <= 5) $display("ORDER ERROR L%0d pos %0d: y %0d x %0d wf %b wl %b ll %b", L, npos, p_y, p_x, p_win_first, p_win_last, p_layer_last);
                end
                if (L == 2 && (p_y >= 10 || p_x >= 10)) begin err_skip = err_skip + 1; skip_seen = skip_seen + 1; end
                if (npos == 0 && (p_y != 0 || p_x != 0)) err_end = err_end + 1;
                if (npos == 4*nw*nw - 1 && (p_y != 2*nw - 1 || p_x != 2*nw - 1)) err_end = err_end + 1;
                npos = npos + 1; pos_checked = pos_checked + 1;
            end
            if (done && !(a_last && p_layer_last)) err_end = err_end + 1;
            i = i + 1; rows_checked = rows_checked + 1;
        end else if (done) err_end = err_end + 1;
    end

    task run_layer(input integer mm, input integer kk, input integer ll);
        integer d0, g;
        begin
            m = mm; k = kk; L = ll; i = 0; npos = 0; plen = (ll == 1) ? 9 : 72; nw = (ll == 1) ? 13 : 5;
            d0 = dones;
            @(negedge clk); start = 1'b1; layer = (ll == 2);
            @(negedge clk); start = 1'b0;
            while (dones == d0) begin
                for (g = 0; g < npos % 5; g = g + 1) @(negedge clk);
                step = 1'b1; @(negedge clk); step = 1'b0;
                if (npos % 7 == 3) begin @(negedge clk); step = 1'b1; @(negedge clk); step = 1'b0; end  // ignored
                while (busy) @(negedge clk);
            end
            if (dones != d0 + 1) err_end = err_end + 1;
            if (npos != 4*nw*nw || i != ((ll == 1) ? L1 : L2)) begin
                err_end = err_end + 1;
                $display("COUNT ERROR m%0d img %0d L%0d: positions %0d rows %0d", mm, kk, ll, npos, i);
            end
            // step after done must do nothing
            @(negedge clk); step = 1'b1; @(negedge clk); step = 1'b0;
            repeat (3) @(negedge clk);
            if (i != ((ll == 1) ? L1 : L2)) err_end = err_end + 1;
            runs = runs + 1;
        end
    endtask

    integer mi, ki, errs;
    initial begin
        repeat (5) @(negedge clk);
        rst = 1'b0;
        repeat (2) @(negedge clk);
        for (mi = 0; mi < 2; mi = mi + 1)
            for (ki = 0; ki < NIMG; ki = ki + 1) begin
                run_layer(mi, ki, 1);
                run_layer(mi, ki, 2);
            end
        errs = err_seq + err_val + err_ord + err_skip + err_row + err_end;
        $display("PG_CHECKS: seq=%0d value=%0d order=%0d skip=%0d (row/col 10 positions seen: %0d) row=%0d end=%0d",
                 err_seq, err_val, err_ord, err_skip, skip_seen, err_row, err_end);
        $display("PG_COUNTS: runs=%0d (2 models x %0d images x 2 layers) done_pulses=%0d", runs, NIMG, dones);
        $display("PG_RESULT: positions=%0d values=%0d errs=%0d %s", pos_checked, rows_checked, errs,
                 (errs == 0 && runs == 4*NIMG && dones == runs && pos_checked == 2*NIMG*(676+100)
                  && rows_checked == 2*NIMG*(L1+L2)) ? "PASS" : "FAIL");
        $finish;
    end
endmodule
