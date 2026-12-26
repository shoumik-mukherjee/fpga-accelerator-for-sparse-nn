// rtl_nn/stream_rd_ctrl_ov.v -- stream_rd_ctrl for overlapped jobs (used with accel_ctrl_ov).
// Streams `length` beats from two sync-read BRAMs into pe_array.
// Registered rd_en/rd_addr; BRAM read latency = 1 cycle, so pe_valid = rd_en delayed 1.
// start loads base/length and the first read is in the next clock. It may come in the clock right after the last read
// of the previous job: only rd_en must be 0 (accel_ctrl_ov guarantees it). length must be >= 1.
// act_last = 1 in the clock of the job's last read.
`default_nettype none

module stream_rd_ctrl_ov #(
    parameter ADDR_W = 10,
    parameter DATA_W = 64                 // N_PE*8
) (
    input  wire                clk,
    input  wire                rst,

    input  wire                start,
    input  wire [ADDR_W-1:0]   base_w,
    input  wire [ADDR_W-1:0]   base_d,
    input  wire [ADDR_W:0]     length,
    output wire                act_last,

    output wire                rd_en,
    output wire [ADDR_W-1:0]   rd_addr_w,
    output wire [ADDR_W-1:0]   rd_addr_d,
    input  wire [DATA_W-1:0]   rd_data_w,
    input  wire [DATA_W-1:0]   rd_data_d,

    output wire                pe_valid,
    output wire                pe_last,
    output wire [DATA_W-1:0]   pe_weight_flat,
    output wire [DATA_W-1:0]   pe_data_flat
);

    reg                rd_en_r, valid_r, last_r;
    reg [ADDR_W-1:0]   addr_w_r, addr_d_r;
    reg [ADDR_W:0]     rem_r;

    assign act_last = rd_en_r & (rem_r == 1);

    always @(posedge clk) begin
        if (rst) begin
            rd_en_r  <= 1'b0;
            valid_r  <= 1'b0;
            last_r   <= 1'b0;
            addr_w_r <= {ADDR_W{1'b0}};
            addr_d_r <= {ADDR_W{1'b0}};
            rem_r    <= {(ADDR_W+1){1'b0}};
        end else begin
            valid_r <= rd_en_r;
            last_r  <= act_last;

            if (rd_en_r) begin
                if (act_last) begin
                    rd_en_r <= 1'b0;
                end else begin
                    addr_w_r <= addr_w_r + 1'b1;
                    addr_d_r <= addr_d_r + 1'b1;
                end
                rem_r <= rem_r - 1'b1;
            end else if (start) begin
                addr_w_r <= base_w;
                addr_d_r <= base_d;
                rem_r    <= length;
                rd_en_r  <= 1'b1;
            end
        end
    end

    assign rd_en          = rd_en_r;
    assign rd_addr_w      = addr_w_r;
    assign rd_addr_d      = addr_d_r;
    assign pe_valid       = valid_r;
    assign pe_last        = last_r;
    assign pe_weight_flat = rd_data_w;
    assign pe_data_flat   = rd_data_d;

endmodule

`default_nettype wire
