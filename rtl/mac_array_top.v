// rtl/mac_array_top.v
// ============================================================================
// N-lane DSP48E1 MAC array (25x18 signed multiply, 3-stage pipeline) with
// valid-qualified, per-stage clock-enable gating.
//
// TIMING CONTRACT (identical in both variants)
//   * 'en' LEADS the operands by one cycle: en sampled at edge e-1 qualifies the
//     a_flat/b_flat captured at edge e.
//   * p_valid is high in the cycle in which p_flat holds the product of a
//     qualified operand set, i.e. 3 clock edges after operand capture
//     (A/B reg -> M reg -> P reg). Latency is 3 edges in BOTH variants.
//   * Drain-on-disable: en is pipelined into per-stage enables (ce_a -> ce_m ->
//     ce_p -> vld_o), so an in-flight operand set always completes even after en
//     falls; no data is left trapped in the pipeline.
//
// OUTPUT SEMANTICS
//   * GATED=1: each stage's CE is its own valid bit, so p_flat HOLDS its last
//     value whenever p_valid is low.
//   * GATED=0: all CEs tied high; p_flat updates every cycle with don't-care
//     data. Only cycles with p_valid=1 are meaningful in either variant.
//   * The valid chain exists in BOTH variants so the comparison isolates CE gating.
//
// IMPLEMENTATION NOTES
//   * Gating uses dedicated DSP48E1 CE pins (CEA2/CEB2, CEM, CEP): 0 LUTs.
//   * The enable registers carry max_fanout=16 so synthesis replicates them.
// ============================================================================
`timescale 1ns/1ps

module mac_lane (
    input  wire               clk,
    input  wire               ce_a,   // CEA2/CEB2
    input  wire               ce_m,   // CEM
    input  wire               ce_p,   // CEP
    input  wire signed [24:0] a_in,
    input  wire signed [17:0] b_in,
    output reg  signed [47:0] p
);
    reg signed [24:0] a_r;
    reg signed [17:0] b_r;
    (* use_dsp = "yes" *) reg signed [42:0] m_r;

    always @(posedge clk) begin
        if (ce_a) begin a_r <= a_in; b_r <= b_in; end
        if (ce_m) m_r <= a_r * b_r;
        if (ce_p) p   <= {{5{m_r[42]}}, m_r};
    end
endmodule

module mac_array_top #(
    parameter GATED = 0,      // 0 = baseline (CE tied high), 1 = per-stage CE gating
    parameter N     = 16
) (
    input  wire            clk,
    input  wire            en,       // leads operands by 1 cycle (see contract)
    input  wire [N*25-1:0] a_flat,
    input  wire [N*18-1:0] b_flat,
    output wire [N*48-1:0] p_flat,
    output wire            p_valid   // high when p_flat holds a qualified product
);
    // Valid chain == per-stage clock enables (same chain in both variants)
    // Loads at N=16: 32 DSP pins (CEA2+CEB2) + 1 chain FF -> synth replicates to >=3 copies at limit 16.
    (* max_fanout = 16 *) reg ce_a  = 1'b0;
    // Loads at N=16: 16 CEM pins + 1 chain FF = 17 -> replicated into 2 copies at limit 16.
    (* max_fanout = 16 *) reg ce_m  = 1'b0;
    // Loads at N=16: 16 CEP pins + 1 chain FF = 17 -> replicated into 2 copies at limit 16.
    (* max_fanout = 16 *) reg ce_p  = 1'b0;
    reg                    vld_o = 1'b0;   // drives p_valid only

    always @(posedge clk) begin
        ce_a  <= en;
        ce_m  <= ce_a;
        ce_p  <= ce_m;
        vld_o <= ce_p;
    end
    assign p_valid = vld_o;

    wire l_a = GATED ? ce_a : 1'b1;
    wire l_m = GATED ? ce_m : 1'b1;
    wire l_p = GATED ? ce_p : 1'b1;

    genvar i;
    generate for (i = 0; i < N; i = i + 1) begin : lane
        mac_lane u (
            .clk (clk),
            .ce_a(l_a), .ce_m(l_m), .ce_p(l_p),
            .a_in(a_flat[i*25 +: 25]),
            .b_in(b_flat[i*18 +: 18]),
            .p   (p_flat[i*48 +: 48])
        );
    end endgenerate
endmodule