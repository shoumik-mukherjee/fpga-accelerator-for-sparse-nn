// rtl_nn/accel24_top.v
// 2:4 structured-sparse accelerator (Phase 3). Same pe_array / sparse_mac / accel_ctrl as accel_top.
//   go -> accel_ctrl -> stream_rd_24 -> {weight BRAM, index BRAM, 8 lane activation BRAMs} -> pe_array
// Weights are 2:4 pruned and packed OFFLINE (python/gen_24.py): 2 kept weights per group of 4, each with
// a 2-bit position index. Activations are stored dense, one memory per lane; each lane reads only the
// activation its weight needs, at address {group, index}. Half the beats, half the activation reads.
// Capacity: 2^ADDR_W beats = 2^(ADDR_W+1) dense positions (ADDR_W=9 matches accel_top ADDR_W=10).
// Results (acc_flat/skip_flat) are final while done is high and hold until the next go.
// Load the memories through ld_* only while busy is low.
`default_nettype none

module accel24_top #(
    parameter N_PE    = 8,
    parameter ADDR_W  = 9,
    parameter GATE_EN = 1
) (
    input  wire                clk,
    input  wire                rst,

    // control
    input  wire                go,
    input  wire [ADDR_W-1:0]   base_w,      // first beat (even)
    input  wire [ADDR_W-1:0]   base_g,      // first group (= base_w / 2 for a packed layout)
    input  wire [ADDR_W:0]     length,      // beats (even) = dense length / 2
    output wire                busy,
    output wire                done,

    // load ports
    input  wire                ld_we_w,     // weight + index row
    input  wire [ADDR_W-1:0]   ld_addr_w,
    input  wire [N_PE*8-1:0]   ld_data_w,
    input  wire [N_PE*2-1:0]   ld_data_idx,
    input  wire                ld_we_a,     // one dense activation row: lane i byte -> lane i memory
    input  wire [ADDR_W:0]     ld_addr_a,
    input  wire [N_PE*8-1:0]   ld_data_a,

    // results
    output wire [N_PE*32-1:0]  acc_flat,
    output wire [N_PE*32-1:0]  skip_flat
);

    localparam AW = ADDR_W + 1;          // activation (dense) address width

    wire              pe_clear, s_start, s_done;
    wire [ADDR_W-1:0] s_base_w, s_base_g;
    wire [ADDR_W:0]   s_length;

    wire                 rd_en_w, rd_en_a;
    wire [ADDR_W-1:0]    rd_addr_w;
    wire [N_PE*8-1:0]    rd_data_w, rd_data_a;
    wire [N_PE*2-1:0]    rd_data_idx;
    wire [N_PE*AW-1:0]   rd_addr_a;

    wire              pe_valid;
    wire [N_PE*8-1:0] pe_weight_flat, pe_data_flat;

    accel_ctrl #(.ADDR_W(ADDR_W)) u_ctrl (
        .clk(clk), .rst(rst),
        .go(go), .base_w(base_w), .base_d(base_g), .length(length),
        .busy(busy), .done(done),
        .pe_clear(pe_clear),
        .s_start(s_start), .s_base_w(s_base_w), .s_base_d(s_base_g),
        .s_length(s_length), .s_done(s_done));

    stream_rd_24 #(.N_PE(N_PE), .ADDR_W(ADDR_W)) u_stream (
        .clk(clk), .rst(rst),
        .start(s_start), .base_w(s_base_w), .base_g(s_base_g), .length(s_length),
        .busy(), .done(s_done),
        .rd_en_w(rd_en_w), .rd_addr_w(rd_addr_w),
        .rd_data_w(rd_data_w), .rd_data_idx(rd_data_idx),
        .rd_en_a(rd_en_a), .rd_addr_a(rd_addr_a), .rd_data_a(rd_data_a),
        .pe_valid(pe_valid), .pe_last(),
        .pe_weight_flat(pe_weight_flat), .pe_data_flat(pe_data_flat));

    simple_dp_bram #(.ADDR_W(ADDR_W), .DATA_W(N_PE*8)) u_bram_w (
        .clk(clk),
        .we(ld_we_w), .waddr(ld_addr_w), .wdata(ld_data_w),
        .re(rd_en_w), .raddr(rd_addr_w), .rdata(rd_data_w));

    simple_dp_bram #(.ADDR_W(ADDR_W), .DATA_W(N_PE*2)) u_bram_idx (
        .clk(clk),
        .we(ld_we_w), .waddr(ld_addr_w), .wdata(ld_data_idx),
        .re(rd_en_w), .raddr(rd_addr_w), .rdata(rd_data_idx));

    genvar i;
    generate
        for (i = 0; i < N_PE; i = i + 1) begin : g_act
            simple_dp_bram #(.ADDR_W(AW), .DATA_W(8)) u_bram_a (
                .clk(clk),
                .we(ld_we_a), .waddr(ld_addr_a), .wdata(ld_data_a[i*8 +: 8]),
                .re(rd_en_a), .raddr(rd_addr_a[i*AW +: AW]), .rdata(rd_data_a[i*8 +: 8]));
        end
    endgenerate

    pe_array #(.N_PE(N_PE), .GATE_EN(GATE_EN)) u_pe (
        .clk(clk), .rst(rst),
        .valid_in(pe_valid), .clear(pe_clear),
        .weight_flat(pe_weight_flat), .data_flat(pe_data_flat),
        .acc_flat(acc_flat), .skip_flat(skip_flat), .valid_out());

endmodule

`default_nettype wire
