// tb/tb_stagec_cores.v -- Stage C step 2: the exported conv layouts (board/mem/sc_*.mem) on the UNCHANGED cores.
// Option C (docs/STAGE_C_PLAN.md): one output position per job, lane i = output channel, same patch in every lane.
//   dense core accel_top   (ADDR_W 11, as on the board): FC rows 0..DROWS-1 from wd.mem, conv rows from sc_wd.mem at DROWS
//       conv1 dense model  base_w DROWS+0,  length 9    (676 positions)
//       conv1 2:4 model    base_w DROWS+9,  length 9    (676 positions)
//       conv2 dense model  base_w DROWS+18+72p, length 72, p = 0,1 (channels 8p..8p+7), positions y,x 0..9
//   2:4 core accel24_top   (ADDR_W 10): FC beats from w24.mem/idx24.mem, conv beats from sc_*24.mem at SROWS
//       conv2 2:4 model    base_w SROWS+36p, base_g 0, length 36 beats, positions y,x 0..9
// Patches come from the step-1 dumps (q0 for conv1, q1 of each model for conv2), in [c][ky][kx] order; every lane's
// accumulator is compared with the step-1 conv sums (c1acc / c2acc). The dense core writes a weight row and a data
// row on the same ld_we, so activation loads point ld_addr_w at the unused row 2^ADDR_W-1.
// Files (in the simulation directory): wd.mem sc_wd.mem w24.mem idx24.mem sc_w24.mem sc_idx24.mem
//   q0.mem q1_d.mem q1_s.mem c1_d.mem c1_s.mem c2_d.mem c2_s.mem
// Output: STAGEC_CORES_RESULT: ... errs=0 = PASS
`timescale 1ns/1ps
module tb_stagec_cores;
    parameter NIMG  = 20;
    parameter DROWS = 1200, SROWS = 600;           // FC rows / beats in front of the conv region (mix20: 3 passes)
    localparam DAW = 11, SAW = 10;

    reg clk = 1'b0;
    always #5 clk = ~clk;
    reg rst = 1'b1;

    // ---------------------------------------------------------------- memories (golden + layouts)
    reg [63:0] wd_fc  [0:DROWS-1];
    reg [63:0] sc_wd  [0:161];
    reg [63:0] w24_fc [0:SROWS-1];
    reg [15:0] idx_fc [0:SROWS-1];
    reg [63:0] sc_w24 [0:71];
    reg [15:0] sc_idx [0:71];
    reg [7:0]  q0   [0:NIMG*784-1];
    reg [7:0]  q1_d [0:NIMG*1352-1];
    reg [7:0]  q1_s [0:NIMG*1352-1];
    reg [31:0] c1_d [0:NIMG*5408-1];
    reg [31:0] c1_s [0:NIMG*5408-1];
    reg [31:0] c2_d [0:NIMG*1936-1];
    reg [31:0] c2_s [0:NIMG*1936-1];
    initial begin
        $readmemh("wd.mem", wd_fc);     $readmemh("sc_wd.mem", sc_wd);
        $readmemh("w24.mem", w24_fc);   $readmemh("idx24.mem", idx_fc);
        $readmemh("sc_w24.mem", sc_w24); $readmemh("sc_idx24.mem", sc_idx);
        $readmemh("q0.mem", q0);        $readmemh("q1_d.mem", q1_d);   $readmemh("q1_s.mem", q1_s);
        $readmemh("c1_d.mem", c1_d);    $readmemh("c1_s.mem", c1_s);
        $readmemh("c2_d.mem", c2_d);    $readmemh("c2_s.mem", c2_s);
    end

    // ---------------------------------------------------------------- dense core
    reg            d_go = 1'b0, d_we = 1'b0;
    reg [DAW-1:0]  d_bw = 0, d_aw = 0, d_ad = 0;
    reg [DAW:0]    d_len = 0;
    reg [63:0]     d_dw = 0, d_dd = 0;
    wire           d_busy, d_done;
    wire [255:0]   d_acc;
    accel_top #(.N_PE(8), .ADDR_W(DAW), .GATE_EN(0)) u_dense (
        .clk(clk), .rst(rst), .go(d_go), .base_w(d_bw), .base_d({DAW{1'b0}}), .length(d_len),
        .busy(d_busy), .done(d_done),
        .ld_we(d_we), .ld_addr_w(d_aw), .ld_addr_d(d_ad), .ld_data_w(d_dw), .ld_data_d(d_dd),
        .acc_flat(d_acc), .skip_flat());

    // ---------------------------------------------------------------- 2:4 core
    reg            s_go = 1'b0, s_wew = 1'b0, s_wea = 1'b0;
    reg [SAW-1:0]  s_bw = 0, s_aw = 0;
    reg [SAW:0]    s_len = 0, s_aa = 0;
    reg [63:0]     s_dw = 0, s_da = 0;
    reg [15:0]     s_di = 0;
    wire           s_busy, s_done;
    wire [255:0]   s_acc;
    accel24_top #(.N_PE(8), .ADDR_W(SAW), .GATE_EN(0)) u_s24 (
        .clk(clk), .rst(rst), .go(s_go), .base_w(s_bw), .base_g({SAW{1'b0}}), .length(s_len),
        .busy(s_busy), .done(s_done),
        .ld_we_w(s_wew), .ld_addr_w(s_aw), .ld_data_w(s_dw), .ld_data_idx(s_di),
        .ld_we_a(s_wea), .ld_addr_a(s_aa), .ld_data_a(s_da),
        .acc_flat(s_acc), .skip_flat());

    // ---------------------------------------------------------------- bookkeeping
    integer errs = 0, values = 0, cases = 0, cyc = 0;
    integer jobs_c1d = 0, jobs_c1s = 0, jobs_c2d = 0, jobs_c2s = 0;
    integer cyc_c1 = 0, cyc_c2d = 0, cyc_c2s = 0;           // run cycles (go .. done) of one job, image 0
    integer k, y, x, c, ky, kx, p, r, i;
    reg signed [31:0] got, exp;

    task d_load(input integer row, input [7:0] b);          // one patch byte -> dense data row (all lanes)
        begin
            @(negedge clk); d_we = 1'b1; d_ad = row; d_aw = {DAW{1'b1}}; d_dw = 64'd0; d_dd = {8{b}};
            @(negedge clk); d_we = 1'b0;
        end
    endtask
    task s_load(input integer row, input [7:0] b);          // one patch byte -> 8 lane activation memories
        begin
            @(negedge clk); s_wea = 1'b1; s_aa = row; s_da = {8{b}};
            @(negedge clk); s_wea = 1'b0;
        end
    endtask
    task d_job(input integer bw, input integer len);
        begin
            @(negedge clk); d_bw = bw; d_len = len; d_go = 1'b1;
            @(negedge clk); d_go = 1'b0; cyc = 1;
            while (!d_done) begin @(negedge clk); cyc = cyc + 1; end
        end
    endtask
    task s_job(input integer bw, input integer len);
        begin
            @(negedge clk); s_bw = bw; s_len = len; s_go = 1'b1;
            @(negedge clk); s_go = 1'b0; cyc = 1;
            while (!s_done) begin @(negedge clk); cyc = cyc + 1; end
        end
    endtask
    task cmp(input [255:0] acc, input [31:0] e, input integer lane);
        begin
            got = acc[lane*32 +: 32]; exp = e; values = values + 1;
            if (got !== exp) begin
                errs = errs + 1;
                if (errs <= 10) $display("MISMATCH img %0d y %0d x %0d lane %0d: got %0d exp %0d (t=%0t)", k, y, x, lane, got, exp, $time);
            end
        end
    endtask

    initial begin
        repeat (30) @(negedge clk);
        rst = 1'b0;
        repeat (5) @(negedge clk);
        // weights: FC region (as on the board) + conv region at DROWS / SROWS
        for (r = 0; r < DROWS + 162; r = r + 1) begin
            @(negedge clk); d_we = 1'b1; d_aw = r; d_dw = (r < DROWS) ? wd_fc[r] : sc_wd[r - DROWS]; d_ad = 0; d_dd = 64'd0;
        end
        for (r = 0; r < SROWS + 72; r = r + 1) begin
            @(negedge clk); d_we = 1'b0; s_wew = 1'b1; s_aw = r;
            s_dw = (r < SROWS) ? w24_fc[r] : sc_w24[r - SROWS];
            s_di = (r < SROWS) ? idx_fc[r] : sc_idx[r - SROWS];
        end
        @(negedge clk); d_we = 1'b0; s_wew = 1'b0;

        for (k = 0; k < NIMG; k = k + 1) begin
            // conv1, both models, dense core
            for (y = 0; y < 26; y = y + 1)
                for (x = 0; x < 26; x = x + 1) begin
                    for (ky = 0; ky < 3; ky = ky + 1)
                        for (kx = 0; kx < 3; kx = kx + 1)
                            d_load(ky * 3 + kx, q0[k*784 + (y+ky)*28 + x+kx]);
                    d_job(DROWS + 0, 9);
                    if (k == 0 && y == 0 && x == 0) cyc_c1 = cyc;
                    for (i = 0; i < 8; i = i + 1) cmp(d_acc, c1_d[k*5408 + i*676 + y*26 + x], i);
                    jobs_c1d = jobs_c1d + 1; @(negedge clk);
                    d_job(DROWS + 9, 9);
                    for (i = 0; i < 8; i = i + 1) cmp(d_acc, c1_s[k*5408 + i*676 + y*26 + x], i);
                    jobs_c1s = jobs_c1s + 1; @(negedge clk);
                end
            // conv2, positions 0..9 x 0..9: dense model on the dense core, 2:4 model on the 2:4 core
            for (y = 0; y < 10; y = y + 1)
                for (x = 0; x < 10; x = x + 1) begin
                    for (c = 0; c < 8; c = c + 1)
                        for (ky = 0; ky < 3; ky = ky + 1)
                            for (kx = 0; kx < 3; kx = kx + 1) begin
                                d_load(c*9 + ky*3 + kx, q1_d[k*1352 + c*169 + (y+ky)*13 + x+kx]);
                                s_load(c*9 + ky*3 + kx, q1_s[k*1352 + c*169 + (y+ky)*13 + x+kx]);
                            end
                    for (p = 0; p < 2; p = p + 1) begin
                        d_job(DROWS + 18 + 72*p, 72);
                        if (k == 0 && y == 0 && x == 0 && p == 0) cyc_c2d = cyc;
                        for (i = 0; i < 8; i = i + 1) cmp(d_acc, c2_d[k*1936 + (8*p+i)*121 + y*11 + x], i);
                        jobs_c2d = jobs_c2d + 1; @(negedge clk);
                        s_job(SROWS + 36*p, 36);
                        if (k == 0 && y == 0 && x == 0 && p == 0) cyc_c2s = cyc;
                        for (i = 0; i < 8; i = i + 1) cmp(s_acc, c2_s[k*1936 + (8*p+i)*121 + y*11 + x], i);
                        jobs_c2s = jobs_c2s + 1; @(negedge clk);
                    end
                end
            $display("STAGEC_CORES: img %0d done, errs so far %0d (t=%0t)", k, errs, $time);
        end
        cases = jobs_c1d + jobs_c1s + jobs_c2d + jobs_c2s;
        $display("STAGEC_CORES_JOBS: conv1_dense=%0d conv1_s24=%0d conv2_dense=%0d conv2_s24=%0d",
                 jobs_c1d, jobs_c1s, jobs_c2d, jobs_c2s);
        $display("STAGEC_CORES_CYCLES (go..done, one job): conv1=%0d conv2_dense=%0d conv2_s24=%0d", cyc_c1, cyc_c2d, cyc_c2s);
        $display("STAGEC_CORES_RESULT: images=%0d cases=%0d values=%0d errs=%0d %s",
                 NIMG, cases, values, errs, (errs == 0 && values == cases * 8) ? "PASS" : "FAIL");
        $finish;
    end
endmodule
