// rtl_nn/accel24_top_ov.v -- accel24_top (2:4 core) with overlapped jobs: period length+1 clocks (accel_ctrl_ov).
//   go & rdy -> accel_ctrl_ov -> stream_rd_24_ov -> {weight BRAM, index BRAM, 8 lane activation BRAMs} -> pe_array
// Data layout as in accel24_top: weights 2:4 pruned and packed OFFLINE (python/gen_24.py), 2 kept weights per group of
// 4 with a 2-bit position index each; activations dense, one memory per lane, read at address {group, index}.
// Capacity: 2^ADDR_W beats = 2^(ADDR_W+1) dense positions (ADDR_W=9 matches accel_top ADDR_W=10).
// Hold go, base_w, base_g and length until rdy. length must be even and >= 2.
// Results (acc_flat/skip_flat) are final in the one clock where res_v is high; they hold after it only if no new job
// follows. act_last = clock of the job's last activation read: its rows may be reloaded from the next clock on.
// Load the memories through ld_* only at rows no accepted or waiting job reads.
`default_nettype none

module accel24_top_ov #(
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
    output wire                rdy,
    output wire                busy,
    output wire                act_last,
    output wire                res_v,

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

    wire              pe_clear, s_start, pe_last;

    wire                 rd_en_w, rd_en_a;
    wire [ADDR_W-1:0]    rd_addr_w;
    wire [N_PE*8-1:0]    rd_data_w, rd_data_a;
    wire [N_PE*2-1:0]    rd_data_idx;
    wire [N_PE*AW-1:0]   rd_addr_a;

    wire              pe_valid;
    wire [N_PE*8-1:0] pe_weight_flat, pe_data_flat;

    accel_ctrl_ov #(.ADDR_W(ADDR_W), .LAT(2)) u_ctrl (
        .clk(clk), .rst(rst),
        .go(go), .length(length), .rdy(rdy), .start(s_start),
        .pe_clear(pe_clear), .res_v(res_v), .busy(busy),
        .s_rd_en(rd_en_w), .s_pe_last(pe_last));

    stream_rd_24_ov #(.N_PE(N_PE), .ADDR_W(ADDR_W)) u_stream (
        .clk(clk), .rst(rst),
        .start(s_start), .base_w(base_w), .base_g(base_g), .length(length),
        .act_last(act_last),
        .rd_en_w(rd_en_w), .rd_addr_w(rd_addr_w),
        .rd_data_w(rd_data_w), .rd_data_idx(rd_data_idx),
        .rd_en_a(rd_en_a), .rd_addr_a(rd_addr_a), .rd_data_a(rd_data_a),
        .pe_valid(pe_valid), .pe_last(pe_last),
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
