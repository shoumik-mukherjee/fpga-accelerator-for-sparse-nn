// rtl_nn/conv_runner.v -- Stage C step 5a: run one conv layer on one (unchanged) core.
// Option C (docs/STAGE_C_PLAN.md): one output position per core job, lane i = output channel i (+8 for pass 1).
//   patch_gen  -> feature-map read (fm_raddr, BRAM with 1-cycle read latency) -> core activation load
//   -> npass core jobs (base_w0 / base_w1, length len) -> capture the 8 lane sums -> requant_pool, 1 lane per clock
//   -> pooled q written to the output map, [ch][wy][wx] (conv1: ch*169 + wy*13 + wx, conv2: ch*25 + wy*5 + wx).
// Rules (plan step 5): step goes to patch_gen only while its busy is low; a_row / a_last are delayed one clock to line
// up with the registered feature-map read. The dense-core weight-row rule (activation loads must point ld_addr_w at the
// reserved row) is applied by the wrapper that maps c_ld_* onto accel_top; this block never drives weight rows.
// Core port (generic): c_go pulse with c_base_w / c_len; c_ld_we / c_ld_row / c_ld_byte = one activation row
// (the wrapper repeats the byte in all 8 lanes); c_done = the core's done pulse; c_acc = acc_flat (held until next go).
// Layer constants are sampled on start. done pulses once every pooled output of the layer has been written.
`default_nettype none

module conv_runner (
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
    output reg           c_go,
    output reg  [10:0]   c_base_w,
    output reg  [7:0]    c_len,
    output reg           c_ld_we,
    output reg  [6:0]    c_ld_row,
    output reg  [7:0]    c_ld_byte,
    input  wire          c_done,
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
        c_ld_row <= ld_row; c_ld_byte <= fm_rdata;
    end

    // ---------------------------------------------------------------- lane serializer -> requant_pool
    reg [255:0] acc_r;
    reg         ser_on, ser_pass, ser_wf, ser_wl;
    reg [2:0]   ser_lane;
    reg [3:0]   wy_r, wx_r;                   // window of the last in_last sample (pooled output address)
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

    // ---------------------------------------------------------------- sequencer
    localparam S_IDLE = 3'd0, S_STEP = 3'd1, S_LOAD = 3'd2, S_GO = 3'd3, S_WAIT = 3'd4, S_DRAIN = 3'd5;
    reg [2:0]  st;
    reg        pass, last_pos, cap_wf, cap_wl;
    reg [3:0]  cap_wy, cap_wx;
    reg [10:0] n_out;
    wire [10:0] n_total = lay ? 11'd400 : 11'd1352;
    assign busy = (st != S_IDLE);

    always @(posedge clk) begin
        if (rst) begin
            st <= S_IDLE; pg_start <= 1'b0; pg_step <= 1'b0; c_go <= 1'b0; done <= 1'b0; ser_on <= 1'b0;
        end else begin
            pg_start <= 1'b0; pg_step <= 1'b0; c_go <= 1'b0; done <= 1'b0;
            // serializer: 8 lanes, one per clock, after each captured job
            if (ser_on) begin
                ser_lane <= ser_lane + 3'd1;
                if (ser_lane == 3'd7) ser_on <= 1'b0;
            end
            case (st)
                S_IDLE: if (start) begin
                    lay <= layer; np <= npass; bw0 <= base_w0; bw1 <= base_w1; ln <= len; m_r <= rq_m; s_r <= rq_s;
                    pg_start <= 1'b1; st <= S_STEP;
                end
                S_STEP: if (!pg_busy && !pg_start) begin           // never step while patch_gen is busy
                    pg_step <= 1'b1; st <= S_LOAD;
                end
                S_LOAD: if (ld_last) begin                         // last patch row is being written this clock
                    last_pos <= p_layer_last; cap_wf <= p_win_first; cap_wl <= p_win_last;
                    cap_wy <= p_y[4:1]; cap_wx <= p_x[4:1];
                    pass <= 1'b0; st <= S_GO;
                end
                S_GO: begin                                        // load write done one clock ago
                    c_go <= 1'b1; c_base_w <= pass ? bw1 : bw0; c_len <= ln; st <= S_WAIT;
                end
                S_WAIT: if (c_done) begin                          // capture; the serializer (8 clocks) is idle by
                                                                   // now: every job takes >= 17 clocks (TB asserts)
                    acc_r <= c_acc; ser_on <= 1'b1; ser_lane <= 3'd0; ser_pass <= pass;
                    ser_wf <= cap_wf; ser_wl <= cap_wl;
                    if (cap_wl && !pass) begin wy_r <= cap_wy; wx_r <= cap_wx; end
                    if (pass == np) st <= last_pos ? S_DRAIN : S_STEP;
                    else begin pass <= 1'b1; st <= S_GO; end
                end
                S_DRAIN: if (n_out == n_total) begin done <= 1'b1; st <= S_IDLE; end
                default: st <= S_IDLE;
            endcase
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
