// rtl_nn/stagec_top_ov.v -- stagec_top with overlapped conv jobs: the whole mix20 CNN of both models on two cores.
//   pixels (px_*) -> q0 = (254p+255)//510 -> conv1 dense model, then conv1 2:4 model       (dense core, conv_runner D)
//   -> conv2 dense model (dense core, runner D)  ||  conv2 2:4 model (2:4 core, conv_runner S)
//   -> FC + bias + first argmax per core (fc_runner D / S) -> scores, pred_d / pred_s, cycle counts
// Difference to stagec_top: accel_top_ov / accel24_top_ov / conv_runner_ov. The conv runners offer the next job while
// the previous one still runs (go held until rdy) and capture the sums on res_v. fc_runner is unchanged: it pulses go for
// one clock on an idle core with len 400 / 200, which is accepted at once (rdy needs no reads running and len >= 7 is
// always enough), takes res_v as done, and may read acc_flat after it because no new job follows until its next go.
// Weights come from ROM files (board/mem): FC rows wd.mem / w24.mem + idx24.mem, conv rows sc_wd.mem at dense row
// DROWS and sc_w24.mem / sc_idx24.mem at 2:4 beat SROWS; they are loaded into the cores once after reset (init_done).
// Weight-overwrite rule (plan step 5): after init, accel_top_ov's ld_addr_w is tied to the reserved row 2047, so
// activation loads can never touch a weight row. Feature maps: simple_dp_bram, 1-cycle registered read.
// Activation banks (Phase 4 step 1): the conv runners load the next patch into one bank (row 0 / 128 of the activation
// memory) while the core computes from the other (accel_top_ov base_d = 0 / 128, accel24_top_ov base_g = 0 / 32 groups).
// FC jobs use base 0 and all 400 rows; they start only after the conv runner of that core is done.
// q0: (254p+255)//510 == ((254p+255)*32897) >> 24 for every p in 0..255 (checked exhaustively), built from shifts.
// MODE (step 6p, energy runs): 0 = both models (default, the verified 5b behaviour); 1 = dense model only
// (conv1 dense -> conv2 dense -> FC on the dense core); 2 = 2:4 model only (conv1 2:4 on the dense core -> conv2 2:4
// -> FC on the 2:4 core). done then follows the selected model only.
`default_nettype none

module stagec_top_ov #(
    parameter NCLS  = 20,
    parameter MODE  = 0,             // 0 both models, 1 dense only, 2 2:4 only
    parameter DROWS = 1200,          // FC rows in front of the conv region (3 passes x 400)
    parameter SROWS = 600            // FC beats in front of the conv region (3 passes x 200)
) (
    input  wire         clk,
    input  wire         rst,
    input  wire         px_we,       // pixel write (0..255), address y*28 + x
    input  wire [9:0]   px_addr,
    input  wire [7:0]   px_data,
    input  wire         run,         // classify the stored image with both models
    output wire         init_done,
    output wire         busy,
    output reg          done,
    output wire [4:0]   pred_d,
    output wire [4:0]   pred_s,
    output reg  [19:0]  cyc_d,       // clocks from run to the dense model's last score
    output reg  [19:0]  cyc_s,       // clocks from run to the 2:4 model's last score
    input  wire         sc_model,    // score read port: 0 dense, 1 2:4
    input  wire [4:0]   sc_idx,
    output wire [31:0]  sc_val
);
    localparam DAW = 11, SAW = 10;
    localparam [10:0] B_C1D = DROWS, B_C1S = DROWS + 9, B_C2D0 = DROWS + 18, B_C2D1 = DROWS + 90,   // dense rows
                      B_C2S0 = SROWS, B_C2S1 = SROWS + 36;                                          // 2:4 beats
    // ---------------------------------------------------------------- ROMs (memory init files)
    (* rom_style = "block" *) reg [63:0] rom_wd  [0:DROWS-1];
    (* rom_style = "block" *) reg [63:0] rom_cwd [0:161];
    (* rom_style = "block" *) reg [63:0] rom_w24 [0:SROWS-1];
    (* rom_style = "block" *) reg [15:0] rom_i24 [0:SROWS-1];
    reg [63:0] rom_cw24 [0:71];
    reg [15:0] rom_ci24 [0:71];
    reg [31:0] cb_d [0:23], cb_s [0:23], fb_d [0:31], fb_s [0:31], rq_d [0:3], rq_s [0:3];
    initial begin
        $readmemh("wd.mem", rom_wd);   $readmemh("sc_wd.mem", rom_cwd);
        $readmemh("w24.mem", rom_w24); $readmemh("idx24.mem", rom_i24);
        $readmemh("sc_w24.mem", rom_cw24); $readmemh("sc_idx24.mem", rom_ci24);
        $readmemh("sc_bias_d.mem", cb_d); $readmemh("sc_bias_s.mem", cb_s);
        $readmemh("biasd.mem", fb_d);     $readmemh("biass.mem", fb_s);
        $readmemh("sc_rq_d.mem", rq_d);   $readmemh("sc_rq_s.mem", rq_s);
    end

    // ---------------------------------------------------------------- weight init after reset
    reg [10:0] ir;                       // ROM row being read
    reg        i_on, i_v, i_done;
    reg [10:0] i_row;
    reg [63:0] i_wfc, i_wcv, i_w24fc, i_w24cv;
    reg [15:0] i_i24fc, i_i24cv;
    always @(posedge clk) begin
        if (rst) begin ir <= 11'd0; i_on <= 1'b1; i_v <= 1'b0; i_done <= 1'b0; end
        else begin
            i_v <= i_on; i_row <= ir;
            if (i_on) begin
                if (ir == DROWS + 161) i_on <= 1'b0; else ir <= ir + 11'd1;
            end
            if (i_v && i_row == DROWS + 161) i_done <= 1'b1;
        end
        // registered ROM reads (one clock), selected by the registered row
        i_wfc  <= rom_wd[(ir < DROWS) ? ir : 11'd0];
        i_wcv  <= rom_cwd[(ir >= DROWS) ? ir - DROWS : 11'd0];
        i_w24fc <= rom_w24[(ir < SROWS) ? ir[9:0] : 10'd0];
        i_i24fc <= rom_i24[(ir < SROWS) ? ir[9:0] : 10'd0];
        i_w24cv <= rom_cw24[(ir >= SROWS && ir < SROWS + 72) ? ir - SROWS : 11'd0];
        i_i24cv <= rom_ci24[(ir >= SROWS && ir < SROWS + 72) ? ir - SROWS : 11'd0];
    end
    assign init_done = i_done;
    wire        i_dwe = i_v;
    wire        i_swe = i_v && (i_row < SROWS + 72);

    // ---------------------------------------------------------------- feature maps (registered read)
    wire [7:0]  q0_rd, q1d_rd, q1s_rd, q2d_rd, q2s_rd;
    wire [10:0] rA_addr, rB_addr;        // conv_runner D / S read addresses
    wire [8:0]  fD_addr, fS_addr;        // fc_runner D / S read addresses
    wire        oA_we, oB_we;
    wire [10:0] oA_addr, oB_addr;
    wire [6:0]  oA_data, oB_data;
    reg  [1:0]  ph;                      // runner D layer: 0 conv1 dense, 1 conv1 2:4, 2 conv2 dense
    wire [16:0] px17 = {9'd0, px_data};
    wire [16:0] qx   = (px17 << 8) - (px17 << 1) + 17'd255;                   // 254p + 255
    wire [32:0] qx33 = {16'd0, qx};
    wire [32:0] qm   = (qx33 << 15) + (qx33 << 7) + qx33;                     // * 32897
    wire [7:0]  q0_w = {1'b0, qm[30:24]};                                     // >> 24
    simple_dp_bram #(.ADDR_W(10), .DATA_W(8)) u_q0  (.clk(clk), .we(px_we), .waddr(px_addr), .wdata(q0_w),
        .re(1'b1), .raddr(rA_addr[9:0]), .rdata(q0_rd));
    simple_dp_bram #(.ADDR_W(11), .DATA_W(8)) u_q1d (.clk(clk), .we(oA_we && ph == 2'd0), .waddr(oA_addr), .wdata({1'b0, oA_data}),
        .re(1'b1), .raddr(rA_addr), .rdata(q1d_rd));
    simple_dp_bram #(.ADDR_W(11), .DATA_W(8)) u_q1s (.clk(clk), .we(oA_we && ph == 2'd1), .waddr(oA_addr), .wdata({1'b0, oA_data}),
        .re(1'b1), .raddr(rB_addr), .rdata(q1s_rd));
    simple_dp_bram #(.ADDR_W(9), .DATA_W(8)) u_q2d  (.clk(clk), .we(oA_we && ph == 2'd2), .waddr(oA_addr[8:0]), .wdata({1'b0, oA_data}),
        .re(1'b1), .raddr(fD_addr), .rdata(q2d_rd));
    simple_dp_bram #(.ADDR_W(9), .DATA_W(8)) u_q2s  (.clk(clk), .we(oB_we), .waddr(oB_addr[8:0]), .wdata({1'b0, oB_data}),
        .re(1'b1), .raddr(fS_addr), .rdata(q2s_rd));

    // ---------------------------------------------------------------- sequencer
    localparam T_IDLE = 2'd0, T_RUN = 2'd1;
    reg        tst, rA_start, rB_start, fD_start, fS_start, d_fc, s_fc, d_fin, s_fin;
    reg [19:0] cyc;
    wire       rA_done, rB_done, fD_done, fS_done, rA_busy, rB_busy, fD_busy, fS_busy;
    assign busy = tst;
    always @(posedge clk) begin
        if (rst) begin
            tst <= 1'b0; ph <= 2'd0; rA_start <= 1'b0; rB_start <= 1'b0; fD_start <= 1'b0; fS_start <= 1'b0;
            d_fc <= 1'b0; s_fc <= 1'b0; d_fin <= 1'b0; s_fin <= 1'b0; done <= 1'b0;
        end else begin
            rA_start <= 1'b0; rB_start <= 1'b0; fD_start <= 1'b0; fS_start <= 1'b0; done <= 1'b0;
            if (tst) cyc <= cyc + 20'd1;
            if (!tst) begin
                if (run && i_done) begin
                    tst <= 1'b1; cyc <= 20'd1; ph <= 2'd0; d_fc <= 1'b0; s_fc <= 1'b0; d_fin <= 1'b0; s_fin <= 1'b0;
                    if (MODE == 2) ph <= 2'd1;
                    rA_start <= 1'b1;
                end
            end else begin
                if (rA_done && ph == 2'd0) begin ph <= (MODE == 1) ? 2'd2 : 2'd1; rA_start <= 1'b1; end
                if (rA_done && ph == 2'd1) begin
                    if (MODE == 2) rB_start <= 1'b1;
                    else begin ph <= 2'd2; rA_start <= 1'b1; rB_start <= 1'b1; end
                end
                if (rA_done && ph == 2'd2) begin d_fc <= 1'b1; fD_start <= 1'b1; end
                if (rB_done)               begin s_fc <= 1'b1; fS_start <= 1'b1; end
                if (fD_done) begin d_fin <= 1'b1; cyc_d <= cyc; end
                if (fS_done) begin s_fin <= 1'b1; cyc_s <= cyc; end
                if ((MODE == 1) ? d_fin : (MODE == 2) ? s_fin : (d_fin && s_fin)) begin tst <= 1'b0; done <= 1'b1; end
            end
        end
    end

    // ---------------------------------------------------------------- conv runner D (dense core) and S (2:4 core)
    wire        rA_go, rA_ldwe, rB_go, rB_ldwe;
    wire        rA_gbk, rA_lbk, rB_gbk, rB_lbk;                      // activation bank of the job / of the load
    wire [10:0] rA_bw, rB_bw;
    wire [7:0]  rA_len, rB_len, rA_ldb, rB_ldb;
    wire [6:0]  rA_ldr, rB_ldr;
    wire [3:0]  rA_bch, rB_bch;
    wire        d_rdy, s_rdy, d_alast, s_alast, d_resv, s_resv;      // core handshake: ready, last act. read, result valid
    wire [255:0] d_acc, s_acc;
    wire        mA = (ph == 2'd1);                                   // model of runner D's layer: 0 dense, 1 2:4
    conv_runner_ov u_rA (.clk(clk), .rst(rst), .start(rA_start), .layer(ph == 2'd2), .npass(ph == 2'd2),
        .base_w0(ph == 2'd0 ? B_C1D : ph == 2'd1 ? B_C1S : B_C2D0), .base_w1(B_C2D1),
        .len(ph == 2'd2 ? 8'd72 : 8'd9),
        .rq_m(ph == 2'd2 ? rq_d[2][14:0] : mA ? rq_s[0][14:0] : rq_d[0][14:0]),
        .rq_s(ph == 2'd2 ? rq_d[3][4:0]  : mA ? rq_s[1][4:0]  : rq_d[1][4:0]),
        .busy(rA_busy), .done(rA_done),
        .fm_raddr(rA_addr), .fm_rdata(ph == 2'd2 ? q1d_rd : q0_rd),
        .b_ch(rA_bch), .b_val(ph == 2'd2 ? cb_d[8 + rA_bch] : mA ? cb_s[rA_bch] : cb_d[rA_bch]),
        .o_we(oA_we), .o_addr(oA_addr), .o_data(oA_data),
        .c_go(rA_go), .c_go_bank(rA_gbk), .c_base_w(rA_bw), .c_len(rA_len), .c_ld_we(rA_ldwe), .c_ld_bank(rA_lbk), .c_ld_row(rA_ldr), .c_ld_byte(rA_ldb),
        .c_rdy(d_rdy), .c_act_last(d_alast & ~d_fc), .c_res_v(d_resv & ~d_fc), .c_acc(d_acc));
    conv_runner_ov u_rB (.clk(clk), .rst(rst), .start(rB_start), .layer(1'b1), .npass(1'b1),
        .base_w0(B_C2S0), .base_w1(B_C2S1), .len(8'd36), .rq_m(rq_s[2][14:0]), .rq_s(rq_s[3][4:0]),
        .busy(rB_busy), .done(rB_done),
        .fm_raddr(rB_addr), .fm_rdata(q1s_rd),
        .b_ch(rB_bch), .b_val(cb_s[8 + rB_bch]),
        .o_we(oB_we), .o_addr(oB_addr), .o_data(oB_data),
        .c_go(rB_go), .c_go_bank(rB_gbk), .c_base_w(rB_bw), .c_len(rB_len), .c_ld_we(rB_ldwe), .c_ld_bank(rB_lbk), .c_ld_row(rB_ldr), .c_ld_byte(rB_ldb),
        .c_rdy(s_rdy), .c_act_last(s_alast & ~s_fc), .c_res_v(s_resv & ~s_fc), .c_acc(s_acc));

    // ---------------------------------------------------------------- FC runners
    wire        fD_go, fD_ldwe, fS_go, fS_ldwe, fD_scwe, fS_scwe;
    wire [10:0] fD_bw, fS_bw;
    wire [8:0]  fD_len, fS_len, fD_ldr, fS_ldr;
    wire [7:0]  fD_ldb, fS_ldb;
    wire [4:0]  fD_bi, fS_bi, fD_sci, fS_sci;
    wire [31:0] fD_scv, fS_scv;
    fc_runner #(.NOUT(NCLS), .NPASS(3)) u_fD (.clk(clk), .rst(rst), .start(fD_start), .step(11'd400), .len(9'd400),
        .busy(fD_busy), .done(fD_done), .fm_raddr(fD_addr), .fm_rdata(q2d_rd), .b_idx(fD_bi), .b_val(fb_d[fD_bi]),
        .sc_we(fD_scwe), .sc_idx(fD_sci), .sc_val(fD_scv), .pred(pred_d),
        .c_go(fD_go), .c_base_w(fD_bw), .c_len(fD_len), .c_ld_we(fD_ldwe), .c_ld_row(fD_ldr), .c_ld_byte(fD_ldb),
        .c_done(d_resv & d_fc), .c_acc(d_acc));
    fc_runner #(.NOUT(NCLS), .NPASS(3)) u_fS (.clk(clk), .rst(rst), .start(fS_start), .step(11'd200), .len(9'd200),
        .busy(fS_busy), .done(fS_done), .fm_raddr(fS_addr), .fm_rdata(q2s_rd), .b_idx(fS_bi), .b_val(fb_s[fS_bi]),
        .sc_we(fS_scwe), .sc_idx(fS_sci), .sc_val(fS_scv), .pred(pred_s),
        .c_go(fS_go), .c_base_w(fS_bw), .c_len(fS_len), .c_ld_we(fS_ldwe), .c_ld_row(fS_ldr), .c_ld_byte(fS_ldb),
        .c_done(s_resv & s_fc), .c_acc(s_acc));
    reg [31:0] sc_d [0:31], sc_s [0:31];
    always @(posedge clk) begin
        if (fD_scwe) sc_d[fD_sci] <= fD_scv;
        if (fS_scwe) sc_s[fS_sci] <= fS_scv;
    end
    assign sc_val = sc_model ? sc_s[sc_idx] : sc_d[sc_idx];

    // ---------------------------------------------------------------- the two cores + load mapping
    wire        d_go   = d_fc ? fD_go : rA_go;
    wire [10:0] d_bw   = d_fc ? fD_bw : rA_bw;
    wire [8:0]  d_len  = d_fc ? fD_len : {1'b0, rA_len};
    wire        d_awe  = d_fc ? fD_ldwe : rA_ldwe;
    wire [8:0]  d_arow = d_fc ? fD_ldr : {1'b0, rA_lbk, rA_ldr};
    wire [7:0]  d_abyt = d_fc ? fD_ldb : rA_ldb;
    wire [DAW-1:0] d_bd = d_fc ? {DAW{1'b0}} : {3'd0, rA_gbk, 7'd0};  // activation base row 0 / 128
    accel_top_ov #(.N_PE(8), .ADDR_W(DAW), .GATE_EN(0)) u_dense (
        .clk(clk), .rst(rst), .go(d_go), .base_w(d_bw), .base_d(d_bd), .length({3'd0, d_len}),
        .rdy(d_rdy), .busy(), .act_last(d_alast), .res_v(d_resv),
        .ld_we(i_dwe | d_awe),
        .ld_addr_w(i_done ? {DAW{1'b1}} : i_row),                   // reserved row 2047 for every activation load
        .ld_addr_d(i_done ? {2'd0, d_arow} : {DAW{1'b0}}),
        .ld_data_w(i_done ? 64'd0 : (i_row < DROWS ? i_wfc : i_wcv)),
        .ld_data_d({8{d_abyt}}),
        .acc_flat(d_acc), .skip_flat());
    wire        s_go   = s_fc ? fS_go : rB_go;
    wire [10:0] s_bw   = s_fc ? fS_bw : rB_bw;
    wire [8:0]  s_len  = s_fc ? fS_len : {1'b0, rB_len};
    wire        s_awe  = s_fc ? fS_ldwe : rB_ldwe;
    wire [8:0]  s_arow = s_fc ? fS_ldr : {1'b0, rB_lbk, rB_ldr};
    wire [7:0]  s_abyt = s_fc ? fS_ldb : rB_ldb;
    wire [SAW-1:0] s_bg = s_fc ? {SAW{1'b0}} : {4'd0, rB_gbk, 5'd0};  // activation base group 0 / 32 = row 0 / 128
    accel24_top_ov #(.N_PE(8), .ADDR_W(SAW), .GATE_EN(0)) u_s24 (
        .clk(clk), .rst(rst), .go(s_go), .base_w(s_bw[SAW-1:0]), .base_g(s_bg), .length({2'd0, s_len}),
        .rdy(s_rdy), .busy(), .act_last(s_alast), .res_v(s_resv),
        .ld_we_w(i_swe), .ld_addr_w(i_row[SAW-1:0]),
        .ld_data_w(i_row < SROWS ? i_w24fc : i_w24cv), .ld_data_idx(i_row < SROWS ? i_i24fc : i_i24cv),
        .ld_we_a(s_awe), .ld_addr_a({2'd0, s_arow}), .ld_data_a({8{s_abyt}}),
        .acc_flat(s_acc), .skip_flat());
endmodule

`default_nettype wire
