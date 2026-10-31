// board/rtl/seg7_mux.v -- 4-digit multiplexed 7-segment driver for the Basys-3 (common anode, active low)
// digits[15:12] = leftmost digit. Codes 0..9 = numerals, 4'hE = '-', 4'hF = blank (A..D also blank).
// dp_mask bit k lights the decimal point of digit k (bit 3 = leftmost).
`default_nettype none

module seg7_mux #(
    parameter REFRESH_BITS = 17
) (
    input  wire        clk,
    input  wire [15:0] digits,
    input  wire [3:0]  dp_mask,
    output reg  [6:0]  seg,               // {g,f,e,d,c,b,a}
    output reg         dp,
    output reg  [3:0]  an
);
    reg [REFRESH_BITS+1:0] cnt = 0;
    always @(posedge clk) cnt <= cnt + 1'b1;
    wire [1:0] k = cnt[REFRESH_BITS+1:REFRESH_BITS];

    wire [3:0] code = digits[k*4 +: 4];
    reg  [6:0] s;                         // active-high pattern {g,f,e,d,c,b,a}
    always @* begin
        case (code)
            4'd0: s = 7'b0111111;  4'd1: s = 7'b0000110;  4'd2: s = 7'b1011011;  4'd3: s = 7'b1001111;
            4'd4: s = 7'b1100110;  4'd5: s = 7'b1101101;  4'd6: s = 7'b1111101;  4'd7: s = 7'b0000111;
            4'd8: s = 7'b1111111;  4'd9: s = 7'b1101111;  4'hE: s = 7'b1000000;
            default: s = 7'b0000000;
        endcase
    end
    always @(posedge clk) begin
        seg <= ~s;
        dp  <= ~dp_mask[k];
        an  <= ~(4'b0001 << k);
    end
endmodule

`default_nettype wire
