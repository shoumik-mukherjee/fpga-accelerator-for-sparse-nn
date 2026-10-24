// rtl/accel_ctrl.v
// go -> pe_clear (1 cycle) -> s_start (1 cycle) -> wait s_done -> drain -> done (1 cycle).
// Results in pe_array acc_flat/skip_flat are final while done is high and hold until the next go.
// DRAIN_CYC must be between 1 and 15.
`default_nettype none

module accel_ctrl #(
    parameter ADDR_W    = 15,
    parameter DRAIN_CYC = 3
) (
    input  wire              clk,
    input  wire              rst,

    input  wire              go,
    input  wire [ADDR_W-1:0] base_w,
    input  wire [ADDR_W-1:0] base_d,
    input  wire [ADDR_W:0]   length,
    output wire              busy,
    output wire              done,

    output wire              pe_clear,     // -> pe_array.clear
    output wire              s_start,      // -> stream_rd_ctrl.start
    output wire [ADDR_W-1:0] s_base_w,
    output wire [ADDR_W-1:0] s_base_d,
    output wire [ADDR_W:0]   s_length,
    input  wire              s_done        // <- stream_rd_ctrl.done
);

    localparam [2:0] S_IDLE  = 3'd0,
                     S_CLEAR = 3'd1,
                     S_KICK  = 3'd2,
                     S_RUN   = 3'd3,
                     S_DRAIN = 3'd4,
                     S_DONE  = 3'd5;

    reg [2:0]        state;
    reg [ADDR_W-1:0] bw_r, bd_r;
    reg [ADDR_W:0]   len_r;
    reg [3:0]        drain_cnt;

    always @(posedge clk) begin
        if (rst) begin
            state     <= S_IDLE;
            bw_r      <= {ADDR_W{1'b0}};
            bd_r      <= {ADDR_W{1'b0}};
            len_r     <= {(ADDR_W+1){1'b0}};
            drain_cnt <= 4'd0;
        end else begin
            case (state)
                S_IDLE: begin
                    if (go) begin
                        bw_r  <= base_w;
                        bd_r  <= base_d;
                        len_r <= length;
                        state <= S_CLEAR;
                    end
                end
                S_CLEAR: state <= S_KICK;
                S_KICK:  state <= S_RUN;
                S_RUN: begin
                    if (s_done) begin
                        drain_cnt <= DRAIN_CYC;
                        state     <= S_DRAIN;
                    end
                end
                S_DRAIN: begin
                    if (drain_cnt <= 4'd1) state <= S_DONE;
                    else                   drain_cnt <= drain_cnt - 4'd1;
                end
                S_DONE:  state <= S_IDLE;
                default: state <= S_IDLE;
            endcase
        end
    end

    assign busy     = (state != S_IDLE);
    assign done     = (state == S_DONE);
    assign pe_clear = (state == S_CLEAR);
    assign s_start  = (state == S_KICK);
    assign s_base_w = bw_r;
    assign s_base_d = bd_r;
    assign s_length = len_r;

endmodule

`default_nettype wire