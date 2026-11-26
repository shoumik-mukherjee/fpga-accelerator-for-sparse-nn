// rtl_nn/fc_runner.v -- Stage C step 5b: the FC layer (400 -> NOUT) on one unchanged core, then the first argmax.
// Loads the 400 FC inputs (q2, [ch][y][x] = flatten order) from a registered-read BRAM into the core's activation
// memory (c_ld_row = input index; the wrapper repeats the byte in all 8 lanes), runs NPASS jobs (pass p: weight base
// p*step, lanes = outputs 8p..8p+7), and for each output adds its bias: score = acc + B (IntNet, cnn_24.py :275-276
// scores). pred = first index of the maximum score (strictly-greater update in index order = torch/numpy argmax).
// The lane sums are read from c_acc, which the core holds until its next go. done pulses after the last score.
`default_nettype none

module fc_runner #(
    parameter NOUT  = 20,
    parameter NPASS = 3
) (
    input  wire          clk,
    input  wire          rst,
    input  wire          start,
    input  wire [10:0]   step,           // weight base increment per pass (dense rows 400 / 2:4 beats 200)
    input  wire [8:0]    len,            // job length (dense 400 / 2:4 200 beats)
    output wire          busy,
    output reg           done,
    // FC inputs (registered-read BRAM outside)
    output reg  [8:0]    fm_raddr,
    input  wire [7:0]    fm_rdata,
    // bias lookup (combinational, outside)
    output wire [4:0]    b_idx,
    input  wire [31:0]   b_val,
    // scores
    output reg           sc_we,
    output reg  [4:0]    sc_idx,
    output reg  [31:0]   sc_val,
    output reg  [4:0]    pred,
    // core
    output reg           c_go,
    output reg  [10:0]   c_base_w,
    output reg  [8:0]    c_len,
    output reg           c_ld_we,
    output reg  [8:0]    c_ld_row,
    output reg  [7:0]    c_ld_byte,
    input  wire          c_done,
    input  wire [255:0]  c_acc
);
    localparam S_IDLE = 3'd0, S_LOAD = 3'd1, S_GO = 3'd2, S_WAIT = 3'd3, S_SER = 3'd4;
    reg [2:0]  st;
    reg [10:0] stp, base;
    reg [8:0]  ln;
    reg        rd_v, rd_last;
    reg [8:0]  rd_row;
    reg [1:0]  pass;
    reg [2:0]  lane;
    reg signed [31:0] best;
    wire [4:0]  idx = {pass, lane};
    wire signed [31:0] score = $signed(c_acc[lane*32 +: 32]) + $signed(b_val);
    assign b_idx = idx;
    assign busy  = (st != S_IDLE);

    always @(posedge clk) begin
        if (rst) begin
            st <= S_IDLE; done <= 1'b0; c_go <= 1'b0; c_ld_we <= 1'b0; rd_v <= 1'b0; rd_last <= 1'b0; sc_we <= 1'b0;
        end else begin
            done <= 1'b0; c_go <= 1'b0; sc_we <= 1'b0;
            // FC-input load pipeline: address -> registered read -> core activation row
            rd_v <= (st == S_LOAD); rd_last <= (st == S_LOAD) && (fm_raddr == 9'd399); rd_row <= fm_raddr;
            c_ld_we <= rd_v; c_ld_row <= rd_row; c_ld_byte <= fm_rdata;
            case (st)
                S_IDLE: if (start) begin
                    stp <= step; ln <= len; base <= 11'd0; pass <= 2'd0; fm_raddr <= 9'd0; st <= S_LOAD;
                end
                S_LOAD: if (fm_raddr == 9'd399) st <= S_GO; else fm_raddr <= fm_raddr + 9'd1;
                S_GO: if (!rd_v && !rd_last && !c_ld_we) begin    // last activation row written
                    c_go <= 1'b1; c_base_w <= base; c_len <= ln; st <= S_WAIT;
                end
                S_WAIT: if (c_done) begin lane <= 3'd0; st <= S_SER; end
                S_SER: begin
                    if (idx < NOUT) begin
                        sc_we <= 1'b1; sc_idx <= idx; sc_val <= score;
                        if (idx == 5'd0 || score > best) begin best <= score; pred <= idx; end
                    end
                    lane <= lane + 3'd1;
                    if (lane == 3'd7) begin
                        if (pass == NPASS - 1) begin done <= 1'b1; st <= S_IDLE; end
                        else begin pass <= pass + 2'd1; base <= base + stp; st <= S_GO; end
                    end
                end
                default: st <= S_IDLE;
            endcase
        end
    end
endmodule

`default_nettype wire
