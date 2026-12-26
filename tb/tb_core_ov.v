// tb/tb_core_ov.v -- unit test of the overlapped cores: accel_top_ov (ADDR_W 11) and accel24_top_ov (ADDR_W 10), GATE_EN 0.
// Each core gets fixed-seed random memories (about 1 byte in 8 is -128) and NJ random jobs; go is held until rdy.
//   job 0..999      any length, back-to-back (go already waiting)
//   job 1000..1999  short jobs only (dense 1..7, 2:4 2..6 beats), back-to-back: the 8-clock result spacing matters
//   job 2000..2999  any length, random idle gaps
//   job 3000..3999  half short, half any length, mostly back-to-back
// Dense lengths 1..80, 2:4 even lengths 2..80; bases random (2:4: base_w even, base_g independent of it). While go is 0
// the job inputs carry random values.
// Checks per core: golden sums from the TB's own copy of the memories, by address (not from the pins), at res_v and in the
// captured register; job_ov_mon on the pins with a model of the 8-lane serializer; act_last in the clock of the last
// activation read (dense accept + len, 2:4 accept + len + 1); when go was waiting, the accept distance is exactly
// previous len + max(1, 8 - len): one empty beat, or the 8-clock result spacing if the new job is shorter than 7 beats,
// so a core that waits too long fails as well; accepted == finished == results.
// The TB drives on the rising edge (nonblocking) and checks on the falling edge.
// Output: CORE_OV_RESULT: ... errs=0 PASS
`timescale 1ns/1ps
module ov_unit #(
    parameter S24  = 0,                      // 0 = accel_top_ov, 1 = accel24_top_ov
    parameter NJ   = 4000,
    parameter SEED = 1
) (
    input wire clk,
    output reg fin
);
    localparam WAW   = S24 ? 10 : 11;
    localparam WROWS = 1 << WAW;             // weight rows; activation rows: 2048 in both cores

    reg          rst = 1'b1, go = 1'b0, ld_a_we = 1'b0, ld_w_we = 1'b0, flush = 1'b0;
    reg  [10:0]  base_w = 0, base_x = 0, ld_row = 0;       // base_x = base_d (dense) / base_g (2:4)
    reg  [11:0]  len = 0;
    reg  [63:0]  ld_a = 0, ld_w = 0;
    reg  [15:0]  ld_i = 0;
    wire         rdy, res_v, act_last, pe_valid, pe_clear;
    wire [255:0] acc_flat;
    wire [63:0]  pe_w, pe_d;

    generate
        if (S24 == 0) begin : g_dense
            accel_top_ov #(.N_PE(8), .ADDR_W(11), .GATE_EN(0)) u_core (
                .clk(clk), .rst(rst), .go(go), .rdy(rdy), .base_w(base_w), .base_d(base_x), .length(len),
                .res_v(res_v), .act_last(act_last),
                .ld_we(ld_a_we), .ld_addr_w(ld_row), .ld_addr_d(ld_row), .ld_data_w(ld_w), .ld_data_d(ld_a),
                .acc_flat(acc_flat), .skip_flat());
            assign pe_valid = u_core.pe_valid;
            assign pe_clear = u_core.pe_clear;
            assign pe_w     = u_core.pe_weight_flat;
            assign pe_d     = u_core.pe_data_flat;
        end else begin : g_s24
            accel24_top_ov #(.N_PE(8), .ADDR_W(10), .GATE_EN(0)) u_core (
                .clk(clk), .rst(rst), .go(go), .rdy(rdy), .base_w(base_w[9:0]), .base_g(base_x[9:0]), .length(len[10:0]),
                .res_v(res_v), .act_last(act_last),
                .ld_we_w(ld_w_we), .ld_addr_w(ld_row[9:0]), .ld_data_w(ld_w), .ld_data_idx(ld_i),
                .ld_we_a(ld_a_we), .ld_addr_a(ld_row), .ld_data_a(ld_a),
                .acc_flat(acc_flat), .skip_flat());
            assign pe_valid = u_core.pe_valid;
            assign pe_clear = u_core.pe_clear;
            assign pe_w     = u_core.pe_weight_flat;
            assign pe_d     = u_core.pe_data_flat;
        end
    endgenerate

    // ---------------------------------------------------------------- model of the runner's capture + serializer
    reg [255:0] acc_r = 256'd0;
    reg         ser_on = 1'b0;
    reg [2:0]   ser_lane = 3'd0;
    always @(posedge clk) begin
        if (rst) ser_on <= 1'b0;
        else begin
            if (ser_on) begin
                ser_lane <= ser_lane + 3'd1;
                if (ser_lane == 3'd7) ser_on <= 1'b0;
            end
            if (res_v) begin acc_r <= acc_flat; ser_on <= 1'b1; ser_lane <= 3'd0; end
        end
    end
    job_ov_mon #(.ID(S24)) mon (.clk(clk), .en(!rst), .flush(flush), .accept(go & rdy), .len(len),
        .pe_valid(pe_valid), .pe_clear(pe_clear), .w_flat(pe_w), .d_flat(pe_d), .res_v(res_v), .acc_flat(acc_flat),
        .cap_en(1'b1), .acc_r(acc_r), .ser_on(ser_on), .ser_last(ser_on && ser_lane == 3'd7));

    // ---------------------------------------------------------------- stimulus and golden sums
    reg [63:0]  tw [0:2047], ta [0:2047];
    reg [15:0]  ti [0:2047];
    reg [255:0] gq [0:15];                   // golden sums of the accepted jobs
    integer     gwp = 0, grp = 0;
    integer     seed, cyc = 0, st = 0, row = 0, gap = 0, n_iss = 0, wcnt = 0;
    integer     n_acc = 0, n_res = 0, n_per = 0, e_per = 0, e_gold = 0, e_al = 0;
    integer     g_prev = 0, l_prev = 0, go_rise = 0, al_at = -1, per;
    reg         have_prev = 1'b0;
    reg [31:0]  r;
    reg [63:0]  rv, vw, va;
    reg [15:0]  vi;
    reg [255:0] gold;
    integer     i, b, l, s, ar;
    initial begin seed = SEED; fin = 1'b0; end

    task rnd64; begin                        // 8 random bytes, about 1 in 8 is -128
        for (i = 0; i < 8; i = i + 1) begin
            r = $random(seed);
            rv[i*8 +: 8] = (r[18:16] == 3'd0) ? 8'h80 : r[7:0];
        end
    end endtask

    task new_job; begin                      // random job for index n_iss
        r = $random(seed);
        if ((n_iss >= 1000 && n_iss < 2000) || (n_iss >= 3000 && r[30])) begin
            if (S24) len <= 2 * (1 + r[15:0] % 3); else len <= 1 + r[15:0] % 7;
        end else begin
            if (S24) len <= 2 * (1 + r[15:0] % 40); else len <= 1 + r[15:0] % 80;
        end
        r = $random(seed);
        if (S24) base_w <= 2 * (r[15:0] % ((WROWS - 80) / 2)); else base_w <= r[15:0] % (WROWS - 80);
        r = $random(seed);
        if (S24) base_x <= r[15:0] % (512 - 40); else base_x <= r[15:0] % (2048 - 80);
    end endtask

    task golden; begin                       // sums of the job on the inputs now, by address
        for (l = 0; l < 8; l = l + 1) begin
            s = 0;
            for (b = 0; b < len; b = b + 1) begin
                vw = tw[base_w + b]; vi = ti[base_w + b];
                if (S24) ar = (base_x + b / 2) * 4 + vi[l*2 +: 2]; else ar = base_x + b;
                va = ta[ar];
                s = s + $signed(vw[l*8 +: 8]) * $signed(va[l*8 +: 8]);
            end
            gold[l*32 +: 32] = s;
        end
    end endtask

    always @(posedge clk) begin
        cyc <= cyc + 1;
        case (st)
            0: if (cyc == 30) begin rst <= 1'b0; st = 1; end
            1: if (row < 2048) begin
                   rnd64; ta[row] = rv; ld_a <= rv;
                   rnd64; tw[row] = rv; ld_w <= rv;        // 2:4: only the rows below WROWS are loaded and used
                   r = $random(seed); ti[row] = r[15:0]; ld_i <= r[15:0];
                   ld_a_we <= 1'b1; ld_w_we <= (row < WROWS); ld_row <= row; row = row + 1;
               end else begin ld_a_we <= 1'b0; ld_w_we <= 1'b0; st = 2; end
            2: begin
                   if (go && rdy) begin                    // accepted in this clock
                       golden; gq[gwp & 15] = gold; gwp = gwp + 1; n_acc = n_acc + 1;
                       if (have_prev && go_rise <= g_prev + l_prev + 1) begin
                           n_per = n_per + 1;
                           per = l_prev + ((len >= 7) ? 1 : 8 - len);
                           if (cyc - g_prev != per) begin
                               e_per = e_per + 1;
                               if (e_per <= 3) $display("PERIOD ERROR core %0d: accept distance %0d, expected %0d, job of %0d beats after one of %0d (t=%0t)",
                                                        S24, cyc - g_prev, per, len, l_prev, $time);
                           end
                       end
                       have_prev = 1'b1; g_prev = cyc; l_prev = len; al_at = cyc + len + S24;
                       r = $random(seed);
                       if (n_iss >= 2000 && n_iss < 3000) gap = r[15:0] % 30;
                       else if (n_iss >= 3000 && r[17:16] == 2'd0) gap = r[15:0] % 100;
                       else gap = 0;
                   end
                   if (!go || rdy) begin
                       new_job;                            // random job inputs, also while go is 0
                       if (n_iss == NJ) begin go <= 1'b0; if (n_acc == NJ) st = 3; end
                       else if (gap == 0) begin go <= 1'b1; go_rise = cyc + 1; n_iss = n_iss + 1; end
                       else begin go <= 1'b0; gap = gap - 1; end
                   end
               end
            default: begin
                   wcnt = wcnt + 1;
                   // the last job may still need 80 beats + the pipeline + 8 serializer clocks after its accept
                   if (wcnt == 160) flush <= 1'b1;
                   if (wcnt == 164) fin <= 1'b1;
               end
        endcase
    end

    // ---------------------------------------------------------------- checks against the golden sums, act_last
    reg         chk = 1'b0;
    reg [255:0] gchk;
    always @(negedge clk) if (!rst) begin
        if (chk && acc_r !== gchk) begin
            e_gold = e_gold + 1; if (e_gold <= 3) $display("GOLD ERROR core %0d: captured register, job %0d (t=%0t)", S24, grp - 1, $time);
        end
        chk = 1'b0;
        if (res_v !== 1'b0) begin
            n_res = n_res + 1;
            if (grp == gwp || res_v !== 1'b1) e_gold = e_gold + 1;
            else begin
                gchk = gq[grp & 15]; chk = 1'b1;
                if (acc_flat !== gchk) begin
                    e_gold = e_gold + 1; if (e_gold <= 3) $display("GOLD ERROR core %0d: acc_flat at res_v, job %0d (t=%0t)", S24, grp, $time);
                end
                grp = grp + 1;
            end
        end
        if (act_last !== (cyc == al_at)) begin
            e_al = e_al + 1; if (e_al <= 3) $display("ACT_LAST ERROR core %0d: %b (t=%0t)", S24, act_last, $time);
        end
    end
    wire [31:0] errs = mon.errs + e_gold + e_per + e_al + (n_acc != NJ) + (n_res != NJ) + (mon.n_acc != NJ) + (mon.n_job != NJ)
                     + (mon.n_res != NJ) + (mon.n_b2b == 0) + (n_per == 0);
endmodule

module tb_core_ov;
    reg clk = 1'b0;
    always #5 clk = ~clk;
    wire fin_d, fin_s;
    ov_unit #(.S24(0), .SEED(32'h1234567)) u_d (.clk(clk), .fin(fin_d));
    ov_unit #(.S24(1), .SEED(32'h7654321)) u_s (.clk(clk), .fin(fin_s));

    integer w = 0, tmo, errs;
    initial begin
        while (!(fin_d && fin_s) && w < 1000000) begin @(negedge clk); w = w + 1; end
        #1;
        tmo = !(fin_d && fin_s);
        if (tmo) $display("CORE_OV timeout after %0d clocks: FAIL", w);
        errs = u_d.errs + u_s.errs + tmo;
        $display("CORE_OV_PERIOD: checked dense %0d 2:4 %0d accept distances with go waiting (previous len + max(1, 8 - len))", u_d.n_per, u_s.n_per);
        $display("CORE_OV_RESULT: jobs_dense=%0d jobs_s24=%0d b2b=%0d e_cap=%0d e_mix=%0d e_ser=%0d e_left=%0d gold=%0d period=%0d act_last=%0d errs=%0d %s",
                 u_d.n_res, u_s.n_res, u_d.mon.n_b2b + u_s.mon.n_b2b, u_d.mon.e_cap + u_s.mon.e_cap, u_d.mon.e_mix + u_s.mon.e_mix,
                 u_d.mon.e_ser + u_s.mon.e_ser, u_d.mon.e_left + u_s.mon.e_left, u_d.e_gold + u_s.e_gold, u_d.e_per + u_s.e_per,
                 u_d.e_al + u_s.e_al, errs, (errs == 0) ? "PASS" : "FAIL");
        $finish;
    end
endmodule
