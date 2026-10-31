// rtl/simple_dp_bram.v
// Simple dual-port BRAM: sync write port, sync read port, read latency = 1 cycle.
// Connect re to stream_rd_ctrl.rd_en and raddr to rd_addr_w / rd_addr_d.
`default_nettype none

module simple_dp_bram #(
    parameter ADDR_W = 10,
    parameter DATA_W = 64
) (
    input  wire              clk,

    input  wire              we,
    input  wire [ADDR_W-1:0] waddr,
    input  wire [DATA_W-1:0] wdata,

    input  wire              re,
    input  wire [ADDR_W-1:0] raddr,
    output reg  [DATA_W-1:0] rdata
);

    (* ram_style = "block" *) reg [DATA_W-1:0] mem [0:(1<<ADDR_W)-1];

    always @(posedge clk) begin
        if (we) mem[waddr] <= wdata;
        if (re) rdata      <= mem[raddr];
    end

endmodule

`default_nettype wire