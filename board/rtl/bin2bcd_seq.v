// board/rtl/bin2bcd_seq.v -- 11-bit binary (0..2047) to 4 BCD digits by repeated subtraction.
// Sequential on purpose: one compare/subtract per clock (at most ~40 cycles per conversion), so the
// display path has no long combinational divider. Restarts continuously; outputs update when done.
`default_nettype none

module bin2bcd_seq (
    input  wire        clk,
    input  wire [10:0] bin,
    output reg  [3:0]  th,
    output reg  [3:0]  h,
    output reg  [3:0]  t,
    output reg  [3:0]  o
);
    reg [2:0]  st = 0;                    // 0 load, 1 thousands, 2 hundreds, 3 tens, 4 done
    reg [10:0] v  = 0;
    reg [3:0]  cth = 0, ch = 0, ct = 0;
    initial begin th = 0; h = 0; t = 0; o = 0; end
    always @(posedge clk) begin
        case (st)
            3'd0: begin v <= bin; cth <= 0; ch <= 0; ct <= 0; st <= 3'd1; end
            3'd1: if (v >= 11'd1000) begin v <= v - 11'd1000; cth <= cth + 1'b1; end else st <= 3'd2;
            3'd2: if (v >= 11'd100)  begin v <= v - 11'd100;  ch  <= ch + 1'b1;  end else st <= 3'd3;
            3'd3: if (v >= 11'd10)   begin v <= v - 11'd10;   ct  <= ct + 1'b1;  end else st <= 3'd4;
            default: begin th <= cth; h <= ch; t <= ct; o <= v[3:0]; st <= 3'd0; end
        endcase
    end
endmodule

`default_nettype wire
