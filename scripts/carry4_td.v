// scripts/carry4_td.v -- simulation model of the Xilinx CARRY4 with one transport delay per input-to-output path.
// SIMULATION ONLY, never synthesized. Appended to the timing netlist by scripts/sdf_flat_names.py (command "carry").
//
// Why: with cell delays on, xsim 2026.1 handles the library CARRY4 wrongly. When several inputs with different path
// delays to one output switch close together, a later event overtakes a pending one and the output can keep a WRONG
// static value (seen: O[0] of an address counter stuck, 20 wrong scores). Here every input is delayed separately for
// every output and the carry function is evaluated on the delayed inputs, so the settled value is always right.
//
// D: delay in ps = SDF wire delay + SDF IOPATH delay, 16 bits per path, path index 10*out + in
//   in : 0 CI, 1 CYINIT, 2..5 DI[0..3], 6..9 S[0..3]        out: 0..3 O[0..3], 4..7 CO[0..3]
// A path that does not exist in the SDF (constant input, open output) has delay 0.
`timescale 1ps/1ps
`celldefine
module CARRY4_TD #(parameter [1279:0] D = 0) (output [3:0] CO, output [3:0] O, input CI, input CYINIT, input [3:0] DI, input [3:0] S);
  wire [9:0] in = {S, DI, CYINIT, CI};
  wire [7:0] r;
  assign O = r[3:0]; assign CO = r[7:4];
  genvar i, j;
  generate for (j = 0; j < 8; j = j + 1) begin : g_o
    reg [9:0] x;
    for (i = 0; i < 10; i = i + 1) begin : g_i
      initial begin #1 x[i] = in[i]; end
      always @(in[i]) x[i] <= #(D[16*(10*j+i) +: 16]) in[i];
    end
    wire [4:0] c;
    assign c[0] = x[0] | x[1];
    assign c[1] = x[6] ? c[0] : x[2];
    assign c[2] = x[7] ? c[1] : x[3];
    assign c[3] = x[8] ? c[2] : x[4];
    assign c[4] = x[9] ? c[3] : x[5];
    if (j < 4) assign r[j] = x[6+j] ^ c[j];
    else       assign r[j] = c[j-3];
  end endgenerate
endmodule
`endcelldefine
