// scripts/stagec_bufg_wrap_ov.v -- phase5 power runs (scripts/impl_phase5.tcl): stagec_top_ov behind one BUFG, as in Phase 4,
// so both models (MODE 1 dense, MODE 2 2:4) are built and power-analysed with the same, explicit global clock buffer
// inside the out-of-context design. Same ports as stagec_top_ov; the timing netlists are written with -rename_top stagec_top
// so the unchanged testbench tb/tb_stagec_power.v can simulate them. Not part of the RTL (rtl_nn/ is unchanged).
`default_nettype none
module stagec_bufg_wrap_ov #(
    parameter MODE = 1
) (
    input  wire         clk,
    input  wire         rst,
    input  wire         px_we,
    input  wire [9:0]   px_addr,
    input  wire [7:0]   px_data,
    input  wire         run,
    output wire         init_done,
    output wire         busy,
    output wire         done,
    output wire [4:0]   pred_d,
    output wire [4:0]   pred_s,
    output wire [19:0]  cyc_d,
    output wire [19:0]  cyc_s,
    input  wire         sc_model,
    input  wire [4:0]   sc_idx,
    output wire [31:0]  sc_val
);
    wire gclk;
    BUFG u_bufg (.I(clk), .O(gclk));
    stagec_top_ov #(.MODE(MODE)) u_core (
        .clk(gclk), .rst(rst), .px_we(px_we), .px_addr(px_addr), .px_data(px_data), .run(run),
        .init_done(init_done), .busy(busy), .done(done), .pred_d(pred_d), .pred_s(pred_s), .cyc_d(cyc_d), .cyc_s(cyc_s),
        .sc_model(sc_model), .sc_idx(sc_idx), .sc_val(sc_val));
endmodule
`default_nettype wire
