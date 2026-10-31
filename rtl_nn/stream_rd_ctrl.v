// rtl/stream_rd_ctrl.v
// Streams `length` beats from two sync-read BRAMs into pe_array.
// Registered rd_en/rd_addr; BRAM read latency = 1 cycle, so pe_valid = rd_en delayed 1.
// Connect: pe_valid -> pe_array.valid_in, pe_weight_flat/pe_data_flat -> weight_flat/data_flat.
// start is ignored while busy; length == 0 gives an immediate done pulse.
`default_nettype none

module stream_rd_ctrl #(
    parameter ADDR_W = 10,
    parameter DATA_W = 64                 // N_PE*8
) (
    input  wire                clk,
    input  wire                rst,

    input  wire                start,
    input  wire [ADDR_W-1:0]   base_w,
    input  wire [ADDR_W-1:0]   base_d,
    input  wire [ADDR_W:0]     length,
    output wire                busy,
    output wire                done,      // 1-cycle pulse after last beat is presented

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

    reg                rd_en_r, busy_r, valid_r, last_r, done_r;
    reg [ADDR_W-1:0]   addr_w_r, addr_d_r;
    reg [ADDR_W:0]     rem_r;

    always @(posedge clk) begin
        if (rst) begin
            rd_en_r  <= 1'b0;
            busy_r   <= 1'b0;
            valid_r  <= 1'b0;
            last_r   <= 1'b0;
            done_r   <= 1'b0;
            addr_w_r <= {ADDR_W{1'b0}};
            addr_d_r <= {ADDR_W{1'b0}};
            rem_r    <= {(ADDR_W+1){1'b0}};
        end else begin
            valid_r <= rd_en_r;
            last_r  <= rd_en_r & (rem_r == 1);
            done_r  <= last_r;
            if (last_r) busy_r <= 1'b0;

            if (rd_en_r) begin
                if (rem_r == 1) begin
                    rd_en_r <= 1'b0;
                end else begin
                    addr_w_r <= addr_w_r + 1'b1;
                    addr_d_r <= addr_d_r + 1'b1;
                end
                rem_r <= rem_r - 1'b1;
            end else if (start && !busy_r) begin
                if (length == 0) begin
                    done_r <= 1'b1;
                end else begin
                    addr_w_r <= base_w;
                    addr_d_r <= base_d;
                    rem_r    <= length;
                    rd_en_r  <= 1'b1;
                    busy_r   <= 1'b1;
                end
            end
        end
    end

    assign busy           = busy_r;
    assign done           = done_r;
    assign rd_en          = rd_en_r;
    assign rd_addr_w      = addr_w_r;
    assign rd_addr_d      = addr_d_r;
    assign pe_valid       = valid_r;
    assign pe_last        = last_r;
    assign pe_weight_flat = rd_data_w;
    assign pe_data_flat   = rd_data_d;

endmodule

`default_nettype wire