// rtl/pe_array.v
// N_PE lockstep lanes; shared valid_in/clear, per-lane operands.
// Zero-skip gating (CEM/CEP) is derived per lane inside each sparse_mac from
// that lane's own weight/data, so no CE is shared across lanes.
// Lane latency = 3 cycles (same as sparse_mac).
`default_nettype none

module pe_array #(
    parameter N_PE    = 8,
    parameter GATE_EN = 1,
    parameter SKIP_W  = 32
) (
    input  wire                clk,
    input  wire                rst,
    input  wire                valid_in,
    input  wire                clear,        // assert in a cycle with valid_in = 0
    input  wire [N_PE*8-1:0]   weight_flat,  // lane i = [i*8 +: 8], signed INT8
    input  wire [N_PE*8-1:0]   data_flat,    // lane i = [i*8 +: 8], signed INT8
    output wire [N_PE*32-1:0]  acc_flat,     // lane i = [i*32 +: 32], signed INT32
    output wire [N_PE*32-1:0]  skip_flat,    // lane i = [i*32 +: 32]
    output wire                valid_out
);

    wire [N_PE-1:0] vo;

    genvar i;
    generate
        for (i = 0; i < N_PE; i = i + 1) begin : g_pe
            wire signed [7:0]  w = weight_flat[i*8 +: 8];
            wire signed [7:0]  d = data_flat[i*8 +: 8];
            wire signed [31:0] a;
            wire        [31:0] s;

            sparse_mac #(.GATE_EN(GATE_EN), .SKIP_W(SKIP_W)) u_mac (
                .clk        (clk),
                .rst        (rst),
                .valid_in   (valid_in),
                .clear      (clear),
                .weight     (w),
                .data       (d),
                .acc        (a),
                .skip_count (s),
                .valid_out  (vo[i])
            );

            assign acc_flat[i*32 +: 32]  = a;
            assign skip_flat[i*32 +: 32] = s;
        end
    endgenerate

    assign valid_out = vo[0];

endmodule

`default_nettype wire