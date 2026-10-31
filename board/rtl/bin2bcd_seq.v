// board/rtl/bin2bcd_seq.v -- 10-bit binary (0..999) to 3 BCD digits by repeated subtraction.
// Sequential on purpose: one compare/subtract per clock, at most ~20 cycles per conversion, so the
// display path has no long combinational divider (the first Stage-A build had a 9.7 ns /100 /10 chain).
// Restarts continuously; outputs update when a conversion finishes. Inputs above 999 show 999.
`default_nettype none

module bin2bcd_seq (
    input  wire       clk,
    input  wire [9:0] bin,
    output reg  [3:0] h,
    output reg  [3:0] t,
    output reg  [3:0] o
);
    reg [1:0] st = 0;                     // 0 load, 1 hundreds, 2 tens, 3 done
    reg [9:0] v  = 0;
    reg [3:0] ch = 0, ct = 0;
    initial begin h = 0; t = 0; o = 0; end
    always @(posedge clk) begin
        case (st)
            2'd0: begin v <= (bin > 10'd999) ? 10'd999 : bin; ch <= 0; ct <= 0; st <= 2'd1; end
            2'd1: if (v >= 10'd100) begin v <= v - 10'd100; ch <= ch + 1'b1; end else st <= 2'd2;
            2'd2: if (v >= 10'd10)  begin v <= v - 10'd10;  ct <= ct + 1'b1; end else st <= 2'd3;
            2'd3: begin h <= ch; t <= ct; o <= v[3:0]; st <= 2'd0; end
        endcase
    end
endmodule

`default_nettype wire
