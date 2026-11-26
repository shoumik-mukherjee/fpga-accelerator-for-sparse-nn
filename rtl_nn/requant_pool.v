// rtl_nn/requant_pool.v -- Stage C: requantise conv sums to 0..127 activations and 2x2 max-pool them.
// Bit-exact with IntNet in python/cnn_24.py:
//   requant (:268-269)  q = clamp(floor(((acc + B) * M + 2^(S-1)) / 2^S), 0, 127)   (lower clamp = ReLU)
//   pool    (:273,:275) 2x2 max-pool, stride 2, applied AFTER the requant
// M, S come from fixmul (:245-248), computed offline. Preconditions: 1 <= S <= 30 and 2^13 <= M <= 2^14 (fixmul gives
// M in [2^13, 2^14]; exported S = 21, 22). The sum acc + B (33 bits) is saturated to 25 bits signed so the multiply
// fits one DSP48E1 (25x18). This is exact for every 32-bit acc / B under the preconditions: a negative sum gives q = 0
// either way, and a positive sum >= 2^24-1 gives q >= floor(((2^24-1)*2^13 + 2^29) / 2^30) = 128 -> 127 either way.
// Real conv sums are far smaller (|acc| <= 72*127*127 = 1,161,288).
// Pooling: the 4 positions of one 2x2 window arrive one after another per channel (in_first on the first,
// in_last on the fourth); channels may be interleaved (up to N_CH running maxima). in_first & in_last on the
// same sample = no pooling (out_q = rq_q). One sample per clock; latency 4 clocks (rq_*), 5 clocks (out_*).
`default_nettype none

module requant_pool #(
    parameter N_CH = 16,                  // running maxima (conv2 has 16 channels)
    parameter CH_W = 4
) (
    input  wire               clk,
    input  wire               rst,
    // one sample per clock
    input  wire               in_valid,
    input  wire signed [31:0] in_acc,     // conv sum from a core lane (int32)
    input  wire signed [31:0] in_bias,    // B of this channel (int32)
    input  wire        [14:0] in_m,       // M (unsigned, <= 2^14)
    input  wire        [4:0]  in_s,       // S (1..31)
    input  wire [CH_W-1:0]    in_ch,      // output channel
    input  wire               in_first,   // first sample of this channel's 2x2 window
    input  wire               in_last,    // last sample of the window -> out_valid
    // requantised sample (before pooling)
    output reg                rq_valid,
    output reg  [CH_W-1:0]    rq_ch,
    output reg  [6:0]         rq_q,
    // pooled result
    output reg                out_valid,
    output reg  [CH_W-1:0]    out_ch,
    output reg  [6:0]         out_q
);
    // ---- stage 1: sum = acc + B (33 bits), saturated to 25 bits
    reg               v1, f1, l1;
    reg [CH_W-1:0]    c1;
    reg signed [24:0] sum1;
    wire signed [32:0] sum0 = {in_acc[31], in_acc} + {in_bias[31], in_bias};
    wire        [24:0] sat0 = (sum0 > 33'sd16777215)  ? 25'h0FFFFFF :          //  2^24 - 1
                              (sum0 < -33'sd16777216) ? 25'h1000000 :          // -2^24
                                                        sum0[24:0];
    reg        [14:0] m1;
    reg        [4:0]  s1;
    // ---- stage 2: prod = sum * M (40 bits, one DSP48E1)
    reg               v2, f2, l2;
    reg [CH_W-1:0]    c2;
    reg signed [39:0] prod2;
    reg        [4:0]  s2;
    // ---- stage 3: v = prod + 2^(S-1) (41 bits)
    reg               v3, f3, l3;
    reg [CH_W-1:0]    c3;
    reg signed [40:0] rnd3;
    reg        [4:0]  s3;
    // ---- stage 4: floor(v / 2^S) = arithmetic shift, clamp 0..127
    wire signed [40:0] shr3 = rnd3 >>> s3;
    wire        [6:0]  q3 = shr3[40]          ? 7'd0   :        // negative -> 0 (ReLU)
                            (|shr3[39:7])     ? 7'd127 :        // > 127   -> 127
                                                shr3[6:0];
    reg               f4, l4;
    // ---- stage 5: running max per channel
    reg [6:0]         mx [0:N_CH-1];
    wire [6:0]        mx_old = mx[rq_ch];
    wire [6:0]        mx_new = (f4 || rq_q > mx_old) ? rq_q : mx_old;

    always @(posedge clk) begin
        if (rst) begin
            v1 <= 1'b0; v2 <= 1'b0; v3 <= 1'b0; rq_valid <= 1'b0; out_valid <= 1'b0;
        end else begin
            v1 <= in_valid;  v2 <= v1;  v3 <= v2;  rq_valid <= v3;
            out_valid <= rq_valid & l4;
        end
    end

    // datapath registers (no reset needed: qualified by the valid chain)
    always @(posedge clk) begin
        f1 <= in_first; l1 <= in_last; c1 <= in_ch;
        sum1 <= sat0;
        m1 <= in_m; s1 <= in_s;

        f2 <= f1; l2 <= l1; c2 <= c1; s2 <= s1;
        prod2 <= sum1 * $signed({1'b0, m1});

        f3 <= f2; l3 <= l2; c3 <= c2; s3 <= s2;
        rnd3 <= {prod2[39], prod2} + ({{40{1'b0}}, 1'b1} << (s2 - 5'd1));

        f4 <= f3; l4 <= l3; rq_ch <= c3; rq_q <= q3;

        if (rq_valid) mx[rq_ch] <= mx_new;
        out_ch <= rq_ch; out_q <= mx_new;
    end
endmodule

`default_nettype wire
