// rtl_nn/patch_gen.v -- Stage C: im2col address generator for the conv layers (option C, docs/STAGE_C_PLAN.md step 4).
// Feature maps are stored [c][y][x] (the step-1 dump layout):
//   conv1 input q0: 1 x 28 x 28, address y*28 + x            -> 26 x 26 output positions, patch 9 rows
//   conv2 input q1: 8 x 13 x 13, address c*169 + y*13 + x    -> 10 x 10 output positions used, patch 72 rows
// One `step` streams the patch of the current output position, one address per clock, in [c][ky][kx] order
// (a_row = c*9 + ky*3 + kx = the core's activation row). Positions advance in 2x2-pool-window order, as
// requant_pool requires: window (wy, wx) row-major, inside it (dy, dx) = (0,0) (0,1) (1,0) (1,1);
// y = 2*wy + dy, x = 2*wx + dx. conv2 runs 5 x 5 windows = positions 0..9 only (the floor pool drops row/col 10).
// p_* describe the position being streamed; they change on `step` and hold until the next `step`.
// done pulses with the last address of the last position. step is ignored while busy or before start.
`default_nettype none

module patch_gen (
    input  wire        clk,
    input  wire        rst,
    input  wire        start,          // begin a layer: position (0,0)
    input  wire        layer,          // 0 = conv1, 1 = conv2 (sampled on start)
    input  wire        step,           // stream the next position's patch
    output reg         a_valid,
    output reg  [10:0] a_addr,         // feature-map address
    output reg  [6:0]  a_row,          // patch row (core activation row)
    output reg         a_last,         // last row of this patch
    output reg  [4:0]  p_y,            // output position being streamed
    output reg  [4:0]  p_x,
    output reg         p_win_first,    // first position of its 2x2 window
    output reg         p_win_last,     // last position of its 2x2 window
    output reg         p_layer_last,   // last position of the layer
    output wire        busy,
    output reg         done
);
    reg        lay, armed, stream;
    reg [3:0]  wy, wx;                 // window
    reg [1:0]  q;                      // position in window: {dy, dx}
    reg [2:0]  c;
    reg [1:0]  ky, kx;
    reg [6:0]  row;
    reg [10:0] addr, rbase, cbase;

    wire [3:0]  nw_m1 = lay ? 4'd4 : 4'd12;                 // windows per side - 1
    wire [4:0]  y = {wy, q[1]};
    wire [4:0]  x = {wx, q[0]};
    wire [10:0] y11 = {6'd0, y};
    wire [10:0] yw = lay ? ((y11 << 3) + (y11 << 2) + y11)  // y * 13
                         : ((y11 << 4) + (y11 << 3) + (y11 << 2)); // y * 28
    wire [10:0] pbase = yw + {6'd0, x};
    wire [10:0] wdt   = lay ? 11'd13 : 11'd28;
    wire        last_row = (kx == 2'd2) && (ky == 2'd2) && (!lay || c == 3'd7);
    wire        last_pos = (wy == nw_m1) && (wx == nw_m1) && (q == 2'd3);

    assign busy = stream;

    always @(posedge clk) begin
        if (rst) begin
            lay <= 1'b0; armed <= 1'b0; stream <= 1'b0; a_valid <= 1'b0; a_last <= 1'b0; done <= 1'b0;
            wy <= 4'd0; wx <= 4'd0; q <= 2'd0;
        end else begin
            a_valid <= 1'b0; a_last <= 1'b0; done <= 1'b0;
            if (start) begin
                lay <= layer; armed <= 1'b1; stream <= 1'b0;
                wy <= 4'd0; wx <= 4'd0; q <= 2'd0;
            end else if (stream) begin
                a_valid <= 1'b1; a_addr <= addr; a_row <= row; a_last <= last_row;
                row <= row + 7'd1;
                if (kx != 2'd2) begin
                    kx <= kx + 2'd1; addr <= addr + 11'd1;
                end else if (ky != 2'd2) begin
                    kx <= 2'd0; ky <= ky + 2'd1; rbase <= rbase + wdt; addr <= rbase + wdt;
                end else begin
                    kx <= 2'd0; ky <= 2'd0; c <= c + 3'd1;
                    cbase <= cbase + 11'd169; rbase <= cbase + 11'd169; addr <= cbase + 11'd169;
                end
                if (last_row) begin
                    stream <= 1'b0;
                    q <= q + 2'd1;
                    if (q == 2'd3) begin
                        if (wx == nw_m1) begin wx <= 4'd0; wy <= wy + 4'd1; end
                        else wx <= wx + 4'd1;
                    end
                    if (p_layer_last) begin armed <= 1'b0; done <= 1'b1; end
                end
            end else if (step && armed) begin
                stream <= 1'b1;
                addr <= pbase; rbase <= pbase; cbase <= pbase;
                c <= 3'd0; ky <= 2'd0; kx <= 2'd0; row <= 7'd0;
                p_y <= y; p_x <= x;
                p_win_first <= (q == 2'd0); p_win_last <= (q == 2'd3); p_layer_last <= last_pos;
            end
        end
    end
endmodule

`default_nettype wire
