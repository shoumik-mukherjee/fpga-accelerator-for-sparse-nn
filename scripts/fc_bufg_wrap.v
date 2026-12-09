// scripts/fc_bufg_wrap.v -- matched-clock FC-layer power runs (scripts/synth_nn24_mc.tcl, power_nn24_mc.tcl,
// signoff_nn24_mc.tcl): accel_top / accel24_top behind one BUFG, so every FC build (pbase, pgated, s24base, s24gated)
// has an explicit global clock buffer inside the out-of-context design, like scripts/stagec_bufg_wrap.v for Stage C.
// Same ports and parameters as the cores; the netlists are written with -rename_top accel_top / accel24_top, so the
// unchanged testbenches tb/tb_nn.v and tb/tb_nn24.v simulate them. Not part of the RTL (rtl_nn/ is unchanged).
`default_nettype none
module fc_bufg_wrap_d #(
    parameter N_PE = 8, parameter ADDR_W = 15, parameter GATE_EN = 1
) (
    input  wire                clk,
    input  wire                rst,
    input  wire                go,
    input  wire [ADDR_W-1:0]   base_w,
    input  wire [ADDR_W-1:0]   base_d,
    input  wire [ADDR_W:0]     length,
    output wire                busy,
    output wire                done,
    input  wire                ld_we,
    input  wire [ADDR_W-1:0]   ld_addr_w,
    input  wire [ADDR_W-1:0]   ld_addr_d,
    input  wire [N_PE*8-1:0]   ld_data_w,
    input  wire [N_PE*8-1:0]   ld_data_d,
    output wire [N_PE*32-1:0]  acc_flat,
    output wire [N_PE*32-1:0]  skip_flat
);
    wire gclk;
    BUFG u_bufg (.I(clk), .O(gclk));
    accel_top #(.N_PE(N_PE), .ADDR_W(ADDR_W), .GATE_EN(GATE_EN)) u_core (
        .clk(gclk), .rst(rst), .go(go), .base_w(base_w), .base_d(base_d), .length(length), .busy(busy), .done(done),
        .ld_we(ld_we), .ld_addr_w(ld_addr_w), .ld_addr_d(ld_addr_d), .ld_data_w(ld_data_w), .ld_data_d(ld_data_d),
        .acc_flat(acc_flat), .skip_flat(skip_flat));
endmodule

module fc_bufg_wrap_24 #(
    parameter N_PE = 8, parameter ADDR_W = 9, parameter GATE_EN = 1
) (
    input  wire                clk,
    input  wire                rst,
    input  wire                go,
    input  wire [ADDR_W-1:0]   base_w,
    input  wire [ADDR_W-1:0]   base_g,
    input  wire [ADDR_W:0]     length,
    output wire                busy,
    output wire                done,
    input  wire                ld_we_w,
    input  wire [ADDR_W-1:0]   ld_addr_w,
    input  wire [N_PE*8-1:0]   ld_data_w,
    input  wire [N_PE*2-1:0]   ld_data_idx,
    input  wire                ld_we_a,
    input  wire [ADDR_W:0]     ld_addr_a,
    input  wire [N_PE*8-1:0]   ld_data_a,
    output wire [N_PE*32-1:0]  acc_flat,
    output wire [N_PE*32-1:0]  skip_flat
);
    wire gclk;
    BUFG u_bufg (.I(clk), .O(gclk));
    accel24_top #(.N_PE(N_PE), .ADDR_W(ADDR_W), .GATE_EN(GATE_EN)) u_core (
        .clk(gclk), .rst(rst), .go(go), .base_w(base_w), .base_g(base_g), .length(length), .busy(busy), .done(done),
        .ld_we_w(ld_we_w), .ld_addr_w(ld_addr_w), .ld_data_w(ld_data_w), .ld_data_idx(ld_data_idx),
        .ld_we_a(ld_we_a), .ld_addr_a(ld_addr_a), .ld_data_a(ld_data_a), .acc_flat(acc_flat), .skip_flat(skip_flat));
endmodule
`default_nettype wire
