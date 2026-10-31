// board/rtl/uart_tx.v -- 8N1 UART transmitter. Pulse start with data; busy until the stop bit ends.
`default_nettype none

module uart_tx #(
    parameter CLKS_PER_BIT = 868
) (
    input  wire       clk,
    input  wire       rst,
    input  wire       start,
    input  wire [7:0] data,
    output reg        tx,
    output wire       busy
);
    localparam CW = $clog2(CLKS_PER_BIT + 1);
    reg [9:0]    sh;                      // {stop, data[7:0], start}
    reg [3:0]    n;                       // bits left
    reg [CW-1:0] cnt;
    assign busy = (n != 0);
    always @(posedge clk) begin
        if (rst) begin
            tx <= 1'b1; n <= 0; cnt <= 0; sh <= 10'h3FF;
        end else if (n == 0) begin
            tx <= 1'b1;
            if (start) begin sh <= {1'b1, data, 1'b0}; n <= 4'd10; cnt <= 0; end
        end else begin
            tx <= sh[0];
            if (cnt == CLKS_PER_BIT - 1) begin cnt <= 0; sh <= {1'b1, sh[9:1]}; n <= n - 1'b1; end
            else cnt <= cnt + 1'b1;
        end
    end
endmodule

`default_nettype wire
