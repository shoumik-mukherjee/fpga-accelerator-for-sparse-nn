// rtl_nn/accel_ctrl_ov.v -- accel_ctrl for overlapped jobs.
// Idea: sparse_mac pipelines clear through the same 3 stages as the data, so the next job may start reading after ONE
// empty beat. Clear then travels on that beat and acc_flat is final for exactly one clock, marked by res_v.
//   g = accept (go & rdy), reads in g+1 .. e = g+length, next accept e+1 at the earliest: job period length+1.
//   pe_clear at g+LAT  (LAT = clocks from a weight read to pe_valid: 1 dense, 2 for 2:4), always on an empty beat.
//   res_v    = s_pe_last + 3 = e+LAT+3: capture acc_flat in this clock. It holds longer only if no new job follows.
// Rules: hold go, length and the bases stable until rdy. length 0 is not supported (it is never accepted).
// Spacing interlock: res_v pulses are at least SER_CYC clocks apart (the user of acc_flat is busy that long).
//   Distance = gap + length, gap = clocks since the last read e (1 in clock e+1). need_r counts SER_CYC - gap down to 1,
//   so the test gap + length >= SER_CYC becomes length >= need_r, without an adder. length >= SER_CYC-1 never waits.
// LAT must be 1 or 2, SER_CYC 2..16.
`default_nettype none

module accel_ctrl_ov #(
    parameter ADDR_W  = 15,
    parameter LAT     = 1,
    parameter SER_CYC = 8
) (
    input  wire              clk,
    input  wire              rst,

    input  wire              go,
    input  wire [ADDR_W:0]   length,
    output wire              rdy,
    output wire              start,        // go & rdy -> stream reader start
    output wire              pe_clear,     // -> pe_array.clear
    output wire              res_v,        // acc_flat is final in this clock
    output wire              busy,         // a job is reading or still in the pipeline (up to its res_v)

    input  wire              s_rd_en,      // <- stream reader: weight read in this clock
    input  wire              s_pe_last     // <- stream reader: last beat enters pe_array
);
    localparam [3:0] NEED0 = SER_CYC - 1;  // SER_CYC - gap in clock e+1

    reg [3:0]     need_r;
    reg [LAT-1:0] clr_r;                   // start delayed LAT clocks
    reg [2:0]     res_r;                   // s_pe_last delayed 3 clocks (sparse_mac latency)
    reg           rd_d;                    // for busy: covers clock e+1 when LAT = 2

    assign rdy   = !s_rd_en && (length >= need_r);
    assign start = go & rdy;

    always @(posedge clk) begin
        if (rst) begin
            need_r <= 4'd1;
            clr_r  <= {LAT{1'b0}};
            res_r  <= 3'd0;
            rd_d   <= 1'b0;
        end else begin
            if (s_rd_en)              need_r <= NEED0;
            else if (need_r != 4'd1)  need_r <= need_r - 4'd1;
            clr_r <= {clr_r, start};       // the oldest bit drops out
            res_r <= {res_r[1:0], s_pe_last};
            rd_d  <= s_rd_en;
        end
    end

    assign pe_clear = clr_r[LAT-1];
    assign res_v    = res_r[2];
    assign busy     = s_rd_en | rd_d | s_pe_last | (|res_r);

endmodule

`default_nettype wire
