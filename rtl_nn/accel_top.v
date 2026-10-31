// rtl/accel_top.v
// go -> accel_ctrl -> stream_rd_ctrl -> {weight BRAM, data BRAM} -> pe_array.
// Results (acc_flat/skip_flat) are final while done is high and hold until the next go.
// Load the BRAMs through ld_* only while busy is low.
`default_nettype none

module accel_top #(
    parameter N_PE    = 8,
    parameter ADDR_W  = 15,
    parameter GATE_EN = 1
) (
    input  wire                clk,
    input  wire                rst,

    // control
    input  wire                go,
    input  wire [ADDR_W-1:0]   base_w,
    input  wire [ADDR_W-1:0]   base_d,
    input  wire [ADDR_W:0]     length,
    output wire                busy,
    output wire                done,

    // BRAM load port (weight and data written in the same cycle)
    input  wire                ld_we,
    input  wire [ADDR_W-1:0]   ld_addr_w,
    input  wire [ADDR_W-1:0]   ld_addr_d,
    input  wire [N_PE*8-1:0]   ld_data_w,
    input  wire [N_PE*8-1:0]   ld_data_d,

    // results
    output wire [N_PE*32-1:0]  acc_flat,
    output wire [N_PE*32-1:0]  skip_flat
);

    localparam DATA_W = N_PE*8;

    // accel_ctrl <-> stream_rd_ctrl
    wire              pe_clear, s_start, s_done;
    wire [ADDR_W-1:0] s_base_w, s_base_d;
    wire [ADDR_W:0]   s_length;

    // stream_rd_ctrl <-> BRAMs
    wire              rd_en;
    wire [ADDR_W-1:0] rd_addr_w, rd_addr_d;
    wire [DATA_W-1:0] rd_data_w, rd_data_d;

    // stream_rd_ctrl -> pe_array
    wire              pe_valid;
    wire [DATA_W-1:0] pe_weight_flat, pe_data_flat;

    accel_ctrl #(.ADDR_W(ADDR_W)) u_ctrl (
        .clk(clk), .rst(rst),
        .go(go), .base_w(base_w), .base_d(base_d), .length(length),
        .busy(busy), .done(done),
        .pe_clear(pe_clear),
        .s_start(s_start), .s_base_w(s_base_w), .s_base_d(s_base_d),
        .s_length(s_length), .s_done(s_done));

    stream_rd_ctrl #(.ADDR_W(ADDR_W), .DATA_W(DATA_W)) u_stream (
        .clk(clk), .rst(rst),
        .start(s_start), .base_w(s_base_w), .base_d(s_base_d), .length(s_length),
        .busy(), .done(s_done),
        .rd_en(rd_en), .rd_addr_w(rd_addr_w), .rd_addr_d(rd_addr_d),
        .rd_data_w(rd_data_w), .rd_data_d(rd_data_d),
        .pe_valid(pe_valid), .pe_last(),
        .pe_weight_flat(pe_weight_flat), .pe_data_flat(pe_data_flat));

    simple_dp_bram #(.ADDR_W(ADDR_W), .DATA_W(DATA_W)) u_bram_w (
        .clk(clk),
        .we(ld_we), .waddr(ld_addr_w), .wdata(ld_data_w),
        .re(rd_en), .raddr(rd_addr_w), .rdata(rd_data_w));

    simple_dp_bram #(.ADDR_W(ADDR_W), .DATA_W(DATA_W)) u_bram_d (
        .clk(clk),
        .we(ld_we), .waddr(ld_addr_d), .wdata(ld_data_d),
        .re(rd_en), .raddr(rd_addr_d), .rdata(rd_data_d));

    pe_array #(.N_PE(N_PE), .GATE_EN(GATE_EN)) u_pe (
        .clk(clk), .rst(rst),
        .valid_in(pe_valid), .clear(pe_clear),
        .weight_flat(pe_weight_flat), .data_flat(pe_data_flat),
        .acc_flat(acc_flat), .skip_flat(skip_flat), .valid_out());

endmodule

`default_nettype wire