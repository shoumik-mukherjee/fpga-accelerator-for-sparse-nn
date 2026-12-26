// rtl_nn/conv_runner_ov.v -- conv_runner for the overlapped cores (accel_top_ov / accel24_top_ov).
// Option C (docs/STAGE_C_PLAN.md): one output position per core job, lane i = output channel i (+8 for pass 1).
//   patch_gen  -> feature-map read (fm_raddr, BRAM with 1-cycle read latency) -> core activation load
//      (two activation banks: the next patch loads into one bank while the core computes from the other, then swap)
//   -> npass core jobs (base_w0 / base_w1, length len) -> capture the 8 lane sums -> requant_pool, 1 lane per clock
//   -> pooled q written to the output map, [ch][wy][wx] (conv1: ch*169 + wy*13 + wx, conv2: ch*25 + wy*5 + wx).
// Overlap: the job issuer does not wait for results. The next job is offered while the previous one still runs, and the
// core takes it one empty beat after the last read. Results come back on c_res_v, so every job carries its own tag
// (bank, pass, window position) from accept to capture; live bank registers are never read at capture time.
// Banks: bank b = core activation rows b*128 .. b*128+71. c_ld_bank goes with c_ld_we, c_go_bank with c_go; the wrapper
// turns them into the core's load address and base_d (accel_top_ov: 0 / 128) or base_g (accel24_top_ov: 0 / 32 groups).
// A job is offered only on a completely written bank; a bank is reloaded only after the last read of its last pass.
// Rules (plan step 5): step goes to patch_gen only while its busy is low; a_row / a_last are delayed one clock to line
// up with the registered feature-map read. The dense-core weight-row rule (activation loads must point ld_addr_w at the
// reserved row) is applied by the wrapper that maps c_ld_* onto accel_top_ov; this block never drives weight rows.
// Core port (generic): c_go with c_go_bank / c_base_w / c_len is held until c_rdy (accept = c_go & c_rdy);
// c_ld_we / c_ld_row / c_ld_byte = one activation row (the wrapper repeats the byte in all 8 lanes); c_act_last = clock
// of the job's last activation read; c_res_v = the one clock in which c_acc is final.
// Layer constants are sampled on start. done pulses once every pooled output of the layer has been written.
`default_nettype none

module conv_runner_ov (
    input  wire          clk,
    input  wire          rst,
    // control
    input  wire          start,
    input  wire          layer,          // 0 = conv1 (26x26 -> 13x13 x 8 ch), 1 = conv2 (10x10 used -> 5x5 x 16 ch)
    input  wire          npass,          // 0 = one job per position (conv1), 1 = two (conv2: channels 0-7, 8-15)
    input  wire [10:0]   base_w0,        // core weight base of pass 0
    input  wire [10:0]   base_w1,        // core weight base of pass 1
    input  wire [7:0]    len,            // job length: dense rows (9 / 72) or 2:4 beats (36)
    input  wire [14:0]   rq_m,           // requant M of this layer
    input  wire [4:0]    rq_s,           // requant S of this layer
    output wire          busy,
    output reg           done,
    // input feature map (registered-read BRAM outside)
    output wire [10:0]   fm_raddr,
    input  wire [7:0]    fm_rdata,
    // bias lookup (combinational, outside)
    output wire [3:0]    b_ch,
    input  wire [31:0]   b_val,
    // output feature map write
    output reg           o_we,
    output reg  [10:0]   o_addr,
    output reg  [6:0]    o_data,
    // core
    output reg           c_go,           // held until c_rdy
    output reg           c_go_bank,      // activation bank this job reads (valid with c_go)
    output reg  [10:0]   c_base_w,
    output reg  [7:0]    c_len,
    output reg           c_ld_we,
    output reg           c_ld_bank,      // activation bank this row goes to (valid with c_ld_we)
    output reg  [6:0]    c_ld_row,
    output reg  [7:0]    c_ld_byte,
    input  wire          c_rdy,
    input  wire          c_act_last,
    input  wire          c_res_v,
    input  wire [255:0]  c_acc
);
    // ---------------------------------------------------------------- layer constants
    reg        lay, np;
    reg [10:0] bw0, bw1;
    reg [7:0]  ln;
    reg [14:0] m_r;
    reg [4:0]  s_r;

    // ---------------------------------------------------------------- patch_gen
    reg         pg_start, pg_step;
    wire        a_valid, a_last, p_win_first, p_win_last, p_layer_last, pg_busy, pg_done;
    wire [10:0] a_addr;
    wire [6:0]  a_row;
    wire [4:0]  p_y, p_x;
    patch_gen u_pg (.clk(clk), .rst(rst), .start(pg_start), .layer(lay), .step(pg_step),
                    .a_valid(a_valid), .a_addr(a_addr), .a_row(a_row), .a_last(a_last),
                    .p_y(p_y), .p_x(p_x), .p_win_first(p_win_first), .p_win_last(p_win_last),
                    .p_layer_last(p_layer_last), .busy(pg_busy), .done(pg_done));
    assign fm_raddr = a_addr;

    reg        lbank, cbank;                  // bank being loaded / bank of the job offered now or next
    // a_row / a_last delayed one clock: they line up with fm_rdata (1-cycle registered read)
    reg       ld_v, ld_last;
    reg [6:0] ld_row;
    always @(posedge clk) begin
        if (rst) begin ld_v <= 1'b0; ld_last <= 1'b0; end
        else begin ld_v <= a_valid; ld_last <= a_valid & a_last; end
        ld_row <= a_row;
    end
    always @(posedge clk) begin
        if (rst) c_ld_we <= 1'b0;
        else     c_ld_we <= ld_v;
        c_ld_row <= ld_row; c_ld_byte <= fm_rdata; c_ld_bank <= lbank;
    end

    // ---------------------------------------------------------------- lane serializer -> requant_pool
    reg [255:0] acc_r;
    reg         ser_on, ser_pass, ser_wf, ser_wl;
    reg [2:0]   ser_lane;
    // window of the last in_last sample (pooled output address). Written at the capture t of a window's last position,
    // pass 0. Its outputs leave requant_pool in t+6 .. t+13 (lane 0 enters in t+1, latency 5, 8 lanes); pass 1 is
    // captured later, at t2, and leaves in t2+6 .. t2+13. The next write is the last position of the next window, 4
    // positions on: at least 4 captures after t (1 pass) or 7 after t2 (2 passes). Captures are >= 8 clocks apart, so it
    // comes >= 32 clocks after the last capture that uses the value: never too early.
    reg [3:0]   wy_r, wx_r;
    wire [3:0]  ser_ch = {ser_pass, ser_lane};
    assign b_ch = ser_ch;
    wire        rq_v, out_v;
    wire [3:0]  rq_c, out_c;
    wire [6:0]  rq_qv, out_q;
    requant_pool #(.N_CH(16), .CH_W(4)) u_rq (
        .clk(clk), .rst(rst),
        .in_valid(ser_on), .in_acc(acc_r[ser_lane*32 +: 32]), .in_bias(b_val), .in_m(m_r), .in_s(s_r),
        .in_ch(ser_ch), .in_first(ser_wf), .in_last(ser_wl),
        .rq_valid(rq_v), .rq_ch(rq_c), .rq_q(rq_qv),
        .out_valid(out_v), .out_ch(out_c), .out_q(out_q));

    // ---------------------------------------------------------------- activation banks (2)
    // full[b] = bank b holds a complete patch that some pass still has to read. Set with the last row's write, cleared
    // by the last activation read of the last pass on it. The loader only fills a bank that is not full; a job is only
    // offered on a full bank.
    reg [1:0]  full;
    // position metadata, one copy per bank: loading the next patch never touches the copy of the bank in use
    reg [1:0]  m_last, m_wf, m_wl;
    reg [3:0]  m_wy0, m_wy1, m_wx0, m_wx1;

    // ---------------------------------------------------------------- job tags
    // t_run = the job the core is reading, t_cap = the job whose sums are about to be captured.
    // 2:4 core: the next accept may fall in the same clock as c_act_last of the old job; t_cap then still takes the old
    // t_run (nonblocking). t_cap cannot be overwritten before its capture: c_res_v comes 4 clocks after c_act_last, and
    // the next c_act_last at least 8 clocks after this one (spacing interlock of accel_ctrl_ov).
    reg        t_bank;                                      // only needed to release the bank
    reg [10:0] t_run, t_cap;                                // {pass, win_first, win_last, wy, wx}
    wire       tc_pass, tc_wf, tc_wl;
    wire [3:0] tc_wy, tc_wx;
    assign {tc_pass, tc_wf, tc_wl, tc_wy, tc_wx} = t_cap;

    // ---------------------------------------------------------------- loader: patch_gen -> inactive bank
    localparam L_IDLE = 2'd0, L_STEP = 2'd1, L_LOAD = 2'd2;
    localparam S_IDLE = 2'd0, S_ISSUE = 2'd1, S_DRAIN = 2'd2;
    reg [1:0]  ls;
    reg [1:0]  st;
    reg        pass;                                                      // pass of the job offered now or next
    wire       accept   = (st == S_IDLE) && start;
    wire       fill_end = (ls == L_LOAD) && ld_last;                      // last patch row is being written
    wire       job_acc  = c_go && c_rdy;                                  // the core takes the offered job
    wire       bank_end = c_act_last && (t_run[10] == np);                // last read of the last pass on bank t_bank
    always @(posedge clk) begin
        if (rst) begin
            ls <= L_IDLE; pg_start <= 1'b0; pg_step <= 1'b0; lbank <= 1'b0; full <= 2'b00;
        end else begin
            pg_start <= 1'b0; pg_step <= 1'b0;
            case (ls)
                L_IDLE: if (accept) begin pg_start <= 1'b1; lbank <= 1'b0; ls <= L_STEP; end
                L_STEP: if (!pg_busy && !pg_start && !full[lbank]) begin  // never step while patch_gen is busy
                    pg_step <= 1'b1; ls <= L_LOAD;
                end
                L_LOAD: if (ld_last) begin lbank <= ~lbank; ls <= p_layer_last ? L_IDLE : L_STEP; end
                default: ls <= L_IDLE;
            endcase
            if (accept) full <= 2'b00;
            else begin                                                    // never the same bank in one clock
                if (fill_end) full[lbank]  <= 1'b1;
                if (bank_end) full[t_bank] <= 1'b0;
            end
        end
        if (fill_end) begin
            m_last[lbank] <= p_layer_last; m_wf[lbank] <= p_win_first; m_wl[lbank] <= p_win_last;
            if (lbank) begin m_wy1 <= p_y[4:1]; m_wx1 <= p_x[4:1]; end
            else       begin m_wy0 <= p_y[4:1]; m_wx0 <= p_x[4:1]; end
        end
    end

    // ---------------------------------------------------------------- job issuer
    // full[cbank] always means a patch not issued yet: cbank returns to bank b one clock after the accept of the last
    // job on the other bank. That accept is at the earliest in the clock of b's own last activation read (2:4; dense:
    // one clock after it), so in the clock where cbank is b again, full[b] is already cleared by that read, and it is
    // set again only by a new fill.
    reg [10:0] n_out;
    wire [10:0] n_total = lay ? 11'd400 : 11'd1352;
    assign busy = (st != S_IDLE);

    always @(posedge clk) begin
        if (rst) begin
            st <= S_IDLE; c_go <= 1'b0; done <= 1'b0; cbank <= 1'b0; pass <= 1'b0;
        end else begin
            done <= 1'b0;
            case (st)
                S_IDLE: if (start) begin
                    lay <= layer; np <= npass; bw0 <= base_w0; bw1 <= base_w1; ln <= len; m_r <= rq_m; s_r <= rq_s;
                    cbank <= 1'b0; pass <= 1'b0; st <= S_ISSUE;
                end
                S_ISSUE: if (job_acc) begin
                    c_go <= 1'b0;
                    if (pass == np) begin
                        pass <= 1'b0; cbank <= ~cbank;
                        if (m_last[cbank]) st <= S_DRAIN;          // last job of the layer
                    end else pass <= 1'b1;
                end else if (!c_go && full[cbank]) begin           // c_go rises after the bank's last row is written
                    c_go <= 1'b1; c_go_bank <= cbank; c_base_w <= pass ? bw1 : bw0; c_len <= ln;
                end
                S_DRAIN: if (n_out == n_total) begin done <= 1'b1; st <= S_IDLE; end
                default: st <= S_IDLE;
            endcase
        end
        if (job_acc) begin                                         // cbank and pass still belong to the accepted job
            t_bank <= cbank;
            t_run  <= {pass, m_wf[cbank], m_wl[cbank], cbank ? m_wy1 : m_wy0, cbank ? m_wx1 : m_wx0};
        end
        if (c_act_last) t_cap <= t_run;
    end

    // ---------------------------------------------------------------- capture + serializer (8 lanes, one per clock)
    // c_acc is final only in the c_res_v clock. The core keeps captures >= 8 clocks apart, so the serializer is idle or
    // on its last lane; in that case the capture below overrides the ser_on clear and the lanes continue without a gap.
    always @(posedge clk) begin
        if (rst) ser_on <= 1'b0;
        else begin
            if (ser_on) begin
                ser_lane <= ser_lane + 3'd1;
                if (ser_lane == 3'd7) ser_on <= 1'b0;
            end
            if (c_res_v) begin
                acc_r <= c_acc; ser_on <= 1'b1; ser_lane <= 3'd0;
                ser_pass <= tc_pass; ser_wf <= tc_wf; ser_wl <= tc_wl;
                if (tc_wl && !tc_pass) begin wy_r <= tc_wy; wx_r <= tc_wx; end
            end
        end
    end

    // ---------------------------------------------------------------- pooled output writes
    wire [10:0] ch11 = {7'd0, out_c};
    wire [10:0] wy11 = {7'd0, wy_r}, wx11 = {7'd0, wx_r};
    wire [10:0] oaddr = lay ? ((ch11 << 4) + (ch11 << 3) + ch11 + (wy11 << 2) + wy11 + wx11)              // ch*25 + wy*5 + wx
                            : ((ch11 << 7) + (ch11 << 5) + (ch11 << 3) + ch11 + (wy11 << 3) + (wy11 << 2) + wy11 + wx11); // ch*169 + wy*13 + wx
    always @(posedge clk) begin
        if (rst) begin o_we <= 1'b0; n_out <= 11'd0; end
        else begin
            o_we <= out_v;
            if (st == S_IDLE && start) n_out <= 11'd0;
            else if (out_v) n_out <= n_out + 11'd1;
        end
        o_addr <= oaddr; o_data <= out_q;
    end
endmodule

`default_nettype wire
