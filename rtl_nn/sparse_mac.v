module sparse_mac #(parameter GATE_EN = 1) (
    input  wire               clk,
    input  wire               rst,        // synchronous
    input  wire               valid_in,
    input  wire               clear,      // assert in a cycle with valid_in = 0
    input  wire signed [7:0]  weight,
    input  wire signed [7:0]  data,
    (* use_dsp = "yes" *) output reg signed [31:0] acc,
    (* use_dsp = "no"  *) output reg        [31:0] skip_count,
    output reg                valid_out   // acc/skip_count updated; latency = 3 cycles
);
    // Operand isolation: hold A/B registers on zero or invalid beats
    wire zero_in = (weight == 8'sd0) || (data == 8'sd0);
    wire ld      = GATE_EN ? (valid_in & ~zero_in) : 1'b1;

    // Stage 0: operand regs (absorbed into DSP A/B regs) + control
    reg signed [7:0] w_q, d_q;
    reg v_q, zero_q, clr_q;

    // Stage 1: multiply
    (* use_dsp = "yes" *) reg signed [15:0] prod;
    reg v1, skip1, ce1, clr1;

    wire ce0 = GATE_EN ? (v_q & ~zero_q) : v_q;

    always @(posedge clk) begin
        if (rst) begin
            w_q <= 8'sd0;
            d_q <= 8'sd0;
        end else if (ld) begin
            w_q <= weight;
            d_q <= data;
        end
    end

    always @(posedge clk) begin
        if (rst) begin
            v_q <= 1'b0; zero_q <= 1'b0; clr_q <= 1'b0;
        end else begin
            v_q    <= valid_in;
            zero_q <= zero_in;
            clr_q  <= clear;
        end
    end

    always @(posedge clk) begin
        if (rst) begin
            prod <= 16'sd0;
            v1 <= 1'b0; skip1 <= 1'b0; ce1 <= 1'b0; clr1 <= 1'b0;
        end else begin
            v1    <= v_q;
            skip1 <= v_q & zero_q;
            ce1   <= ce0;
            clr1  <= clr_q;
            if (ce0) prod <= w_q * d_q;
        end
    end

    // Stage 2: accumulate (32-bit signed, wrapping) + skip counter
    always @(posedge clk) begin
        if (rst) begin
            acc <= 32'sd0; skip_count <= 32'd0; valid_out <= 1'b0;
        end else begin
            valid_out <= v1;
            if (clr1) begin
                acc <= 32'sd0; skip_count <= 32'd0;
            end else begin
                if (ce1)   acc        <= acc + prod;
                if (skip1) skip_count <= skip_count + 32'd1;
            end
        end
    end
endmodule