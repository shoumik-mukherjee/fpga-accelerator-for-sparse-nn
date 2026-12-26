// rtl_nn/accel_top_ov.v -- accel_top (dense core) with overlapped jobs: period length+1 clocks (accel_ctrl_ov).
// go & rdy -> accel_ctrl_ov -> stream_rd_ctrl_ov -> {weight BRAM, data BRAM} -> pe_array (unchanged).
// Hold go, base_w, base_d and length until rdy. length must be >= 1.
// Results (acc_flat/skip_flat) are final in the one clock where res_v is high; they hold after it only if no new job
// follows. act_last = clock of the job's last data-memory read: its rows may be reloaded from the next clock on.
// Load the BRAMs through ld_* only at rows no accepted or waiting job reads.
`default_nettype none

module accel_top_ov #(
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
    output wire                rdy,
    output wire                busy,
    output wire                act_last,
    output wire                res_v,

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

    // accel_ctrl_ov <-> stream_rd_ctrl_ov
    wire              pe_clear, s_start, pe_last;

    // stream_rd_ctrl_ov <-> BRAMs
    wire              rd_en;
    wire [ADDR_W-1:0] rd_addr_w, rd_addr_d;
    wire [DATA_W-1:0] rd_data_w, rd_data_d;

    // stream_rd_ctrl_ov -> pe_array
    wire              pe_valid;
    wire [DATA_W-1:0] pe_weight_flat, pe_data_flat;

    accel_ctrl_ov #(.ADDR_W(ADDR_W), .LAT(1)) u_ctrl (
        .clk(clk), .rst(rst),
        .go(go), .length(length), .rdy(rdy), .start(s_start),
        .pe_clear(pe_clear), .res_v(res_v), .busy(busy),
        .s_rd_en(rd_en), .s_pe_last(pe_last));

    stream_rd_ctrl_ov #(.ADDR_W(ADDR_W), .DATA_W(DATA_W)) u_stream (
        .clk(clk), .rst(rst),
        .start(s_start), .base_w(base_w), .base_d(base_d), .length(length),
        .act_last(act_last),
        .rd_en(rd_en), .rd_addr_w(rd_addr_w), .rd_addr_d(rd_addr_d),
        .rd_data_w(rd_data_w), .rd_data_d(rd_data_d),
        .pe_valid(pe_valid), .pe_last(pe_last),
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
