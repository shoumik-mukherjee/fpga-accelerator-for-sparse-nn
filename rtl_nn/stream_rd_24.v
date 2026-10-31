// rtl_nn/stream_rd_24.v
// Read controller for the 2:4 structured-sparse datapath (Phase 3).
// Streams `length` compressed beats (2 per group of 4 dense positions) into pe_array.
//
//   cycle t   : read weight row + index row at beat address addr_w_r
//   cycle t+1 : weight/index are out of their BRAMs. Lane i reads ITS OWN activation memory at
//               {group, idx_i} -- the address is plain wiring, no selector logic. Weight is registered.
//   cycle t+2 : activation is out; pe_valid = 1 with (weight, activation) for every lane.
// Latency from read to pe_valid = 2 cycles (dense stream_rd_ctrl: 1).
// done = 1-cycle pulse the cycle after the last beat is presented (same as stream_rd_ctrl).
// Rules: length must be even (whole groups); base_w must be even; base_g = first group number.
// start is ignored while busy; length == 0 gives an immediate done pulse.
`default_nettype none

module stream_rd_24 #(
    parameter N_PE   = 8,
    parameter ADDR_W = 9                  // compressed beat address width; groups use ADDR_W-1 bits
) (
    input  wire                  clk,
    input  wire                  rst,

    input  wire                  start,
    input  wire [ADDR_W-1:0]     base_w,  // first beat
    input  wire [ADDR_W-1:0]     base_g,  // first group (only the low ADDR_W-1 bits are used)
    input  wire [ADDR_W:0]       length,  // beats
    output wire                  busy,
    output wire                  done,

    // weight + index memories (one shared address)
    output wire                  rd_en_w,
    output wire [ADDR_W-1:0]     rd_addr_w,
    input  wire [N_PE*8-1:0]     rd_data_w,
    input  wire [N_PE*2-1:0]     rd_data_idx,

    // per-lane activation memories, lane i address = rd_addr_a[i*(ADDR_W+1) +: ADDR_W+1]
    output wire                  rd_en_a,
    output wire [N_PE*(ADDR_W+1)-1:0] rd_addr_a,
    input  wire [N_PE*8-1:0]     rd_data_a,

    output wire                  pe_valid,
    output wire                  pe_last,
    output wire [N_PE*8-1:0]     pe_weight_flat,
    output wire [N_PE*8-1:0]     pe_data_flat
);

    localparam GW = ADDR_W - 1;           // group number width

    reg              rd_en_r, half_r, busy_r, done_r;
    reg [ADDR_W-1:0] addr_w_r;
    reg [GW-1:0]     grp_r;
    reg [ADDR_W:0]   rem_r;

    reg              v1, last1, v2, last2;   // stage 1 (weight out) / stage 2 (activation out)
    reg [GW-1:0]     grp1;
    reg [N_PE*8-1:0] w2;

    always @(posedge clk) begin
        if (rst) begin
            rd_en_r  <= 1'b0;
            half_r   <= 1'b0;
            busy_r   <= 1'b0;
            done_r   <= 1'b0;
            addr_w_r <= {ADDR_W{1'b0}};
            grp_r    <= {GW{1'b0}};
            rem_r    <= {(ADDR_W+1){1'b0}};
            v1 <= 1'b0; last1 <= 1'b0; v2 <= 1'b0; last2 <= 1'b0;
            grp1 <= {GW{1'b0}};
            w2   <= {(N_PE*8){1'b0}};
        end else begin
            // pipeline
            v1    <= rd_en_r;
            last1 <= rd_en_r & (rem_r == 1);
            grp1  <= grp_r;
            v2    <= v1;
            last2 <= last1;
            if (v1) w2 <= rd_data_w;          // hold weights between beats (no extra toggling)
            done_r <= last2;
            if (last2) busy_r <= 1'b0;

            // address generation
            if (rd_en_r) begin
                if (rem_r == 1) begin
                    rd_en_r <= 1'b0;
                end else begin
                    addr_w_r <= addr_w_r + 1'b1;
                    half_r   <= ~half_r;
                    if (half_r) grp_r <= grp_r + 1'b1;
                end
                rem_r <= rem_r - 1'b1;
            end else if (start && !busy_r) begin
                if (length == 0) begin
                    done_r <= 1'b1;
                end else begin
                    addr_w_r <= base_w;
                    grp_r    <= base_g[GW-1:0];
                    half_r   <= 1'b0;
                    rem_r    <= length;
                    rd_en_r  <= 1'b1;
                    busy_r   <= 1'b1;
                end
            end
        end
    end

    // activation address per lane = {group, 2-bit index}: wiring only
    genvar i;
    generate
        for (i = 0; i < N_PE; i = i + 1) begin : g_addr
            assign rd_addr_a[i*(ADDR_W+1) +: ADDR_W+1] = {grp1, rd_data_idx[i*2 +: 2]};
        end
    endgenerate

    assign busy           = busy_r;
    assign done           = done_r;
    assign rd_en_w        = rd_en_r;
    assign rd_addr_w      = addr_w_r;
    assign rd_en_a        = v1;
    assign pe_valid       = v2;
    assign pe_last        = last2;
    assign pe_weight_flat = w2;
    assign pe_data_flat   = rd_data_a;

endmodule

`default_nettype wire
