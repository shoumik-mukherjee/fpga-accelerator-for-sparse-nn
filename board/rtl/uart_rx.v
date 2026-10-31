// board/rtl/uart_rx.v -- 8N1 UART receiver. Samples each bit in its middle.
// CLKS_PER_BIT = f_clk / baud (100 MHz / 115200 = 868). Two-flop synchroniser on rx.
`default_nettype none

module uart_rx #(
    parameter CLKS_PER_BIT = 868
) (
    input  wire       clk,
    input  wire       rst,
    input  wire       rx,
    output reg        valid,              // 1-cycle pulse, data valid
    output reg  [7:0] data
);
    localparam CW = $clog2(CLKS_PER_BIT + 1);
    reg [1:0] sy = 2'b11;
    always @(posedge clk) sy <= {sy[0], rx};
    wire r = sy[1];

    reg [1:0]    st;                      // 0 idle, 1 start, 2 data, 3 stop
    reg [CW-1:0] cnt;
    reg [2:0]    bitn;
    always @(posedge clk) begin
        valid <= 1'b0;
        if (rst) begin
            st <= 0; cnt <= 0; bitn <= 0; data <= 0;
        end else case (st)
            2'd0: if (!r) begin st <= 2'd1; cnt <= 0; end
            2'd1: if (cnt == CLKS_PER_BIT/2 - 1) begin
                      cnt <= 0;
                      if (!r) begin st <= 2'd2; bitn <= 0; end else st <= 2'd0;   // glitch -> back to idle
                  end else cnt <= cnt + 1'b1;
            2'd2: if (cnt == CLKS_PER_BIT - 1) begin
                      cnt <= 0;
                      data <= {r, data[7:1]};                                      // LSB first
                      if (bitn == 3'd7) st <= 2'd3; else bitn <= bitn + 1'b1;
                  end else cnt <= cnt + 1'b1;
            2'd3: if (cnt == CLKS_PER_BIT - 1) begin
                      cnt <= 0; st <= 2'd0;
                      if (r) valid <= 1'b1;                                         // drop frames with a bad stop bit
                  end else cnt <= cnt + 1'b1;
        endcase
    end
endmodule

`default_nettype wire
