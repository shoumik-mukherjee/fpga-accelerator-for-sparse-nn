// tb/tb_top.v
// ============================================================================
// Scoreboard + duty sweep for post-route simulation of mac_array_top.
//
// CONTRACT CHECKED (see rtl/mac_array_top.v)
//   * en leads operands by one cycle; p_valid/p_flat appear 3 edges after capture.
//   * p_valid must match the expected valid chain exactly on every checked cycle
//     (this also proves drain-on-disable: it must fall exactly when expected).
//   * p_flat must equal the reference product on every valid cycle.
//   * Idle check: with no valid data in the P stage, p_flat must not change
//     (expected to hold for GATED=1; reported, not asserted, for the baseline).
//
// METHODOLOGY
//   * Inputs get fresh random data EVERY cycle, regardless of en.
//   * Drive at +0.25*T after posedge, sample at +0.90*T (safe for SDF delays).
//   * GSR: glbl.v holds all flops for 100 ns at t=0. Checking starts at
//     CHK_START = 100000/PERIOD_PS + 8 cycles (33 at 4 ns).
//   * SAIF window (set by the xsim script): opens after WARM cycles, spans NCYC.
//   * Overridden by xelab -generic_top: PERIOD_PS, DUTY_PCT, BURST, WARM, NCYC.
//   * WARM and NCYC must be multiples of FRAME = BURST*100/DUTY_PCT.
// ============================================================================
`timescale 1ns/1ps
module tb_top #(
    parameter PERIOD_PS = 4000,
    parameter DUTY_PCT  = 20,     // 100 / 50 / 20 / 5
    parameter BURST     = 32,     // consecutive en=1 cycles per frame
    parameter WARM      = 640,    // cycles before SAIF window
    parameter NCYC      = 2560,   // SAIF window length (cycles)
    parameter HOLD_IDLE = 0       // 1: operands freeze when the qualifier en=0 (data-quiet baseline)
);
    localparam N      = 16;
    localparam AW     = N*25;
    localparam BW     = N*18;
    localparam PW     = N*48;
    localparam AWORDS = (AW + 31) / 32;
    localparam BWORDS = (BW + 31) / 32;
    localparam FRAME  = (BURST * 100) / DUTY_PCT;
    localparam real PERIOD = PERIOD_PS / 1000.0;
    localparam real T_DRV  = PERIOD * 0.25;
    localparam real T_SMP  = PERIOD * 0.90;
    // GSR (glbl.v) holds all flops for 100 ns at t=0; start checking after release + margin
    localparam CHK_START = (100000 / PERIOD_PS) + 8;

    reg             clk    = 1'b0;
    reg             en     = 1'b0;
    reg  [AW-1:0]   a_flat = {AW{1'b0}};
    reg  [BW-1:0]   b_flat = {BW{1'b0}};
    wire [PW-1:0]   p_flat;
    wire            p_valid;

    mac_array_top dut (
        .clk(clk), .en(en), .a_flat(a_flat), .b_flat(b_flat),
        .p_flat(p_flat), .p_valid(p_valid)
    );

    always #(PERIOD/2.0) clk = ~clk;

    integer cyc = 0;                       // posedges seen so far
    always @(posedge clk) cyc <= cyc + 1;

    // Reference model: signed 25x18 -> 43b, sign-extended to 48b
    function [47:0] mac;
        input [24:0] a;
        input [17:0] b;
        reg signed [24:0] sa;
        reg signed [17:0] sb;
        reg signed [42:0] pm;
        begin
            sa = a; sb = b;
            pm = sa * sb;
            mac = {{5{pm[42]}}, pm};
        end
    endfunction

    // History indexed by capture-edge number (mod 16)
    reg [PW-1:0] h_exp [0:15];
    reg          h_vld [0:15];
    integer      k0;
    initial for (k0 = 0; k0 < 16; k0 = k0 + 1) begin h_vld[k0] = 1'b0; h_exp[k0] = {PW{1'b0}}; end

    // ---------------- stimulus ----------------
    integer             seed = 32'h1BADB002;
    integer             fc   = 0;
    integer             i, lane;
    reg [AWORDS*32-1:0] a_tmp;
    reg [BWORDS*32-1:0] b_tmp;
    reg [PW-1:0]        exp_tmp;

    always @(posedge clk) begin
        #(T_DRV);
        // 'en' still holds last cycle's value = qualifier for THIS operand set.
        // HOLD_IDLE=1: keep the previous operands when the qualifier is low.
        if (!HOLD_IDLE || en) begin
            for (i = 0; i < AWORDS; i = i + 1) a_tmp[i*32 +: 32] = $random(seed);
            for (i = 0; i < BWORDS; i = i + 1) b_tmp[i*32 +: 32] = $random(seed);
            a_flat = a_tmp[AW-1:0];
            b_flat = b_tmp[BW-1:0];
        end
        for (lane = 0; lane < N; lane = lane + 1)
            exp_tmp[lane*48 +: 48] = mac(a_flat[lane*25 +: 25], b_flat[lane*18 +: 18]);
        h_exp[(cyc+1) & 15] = exp_tmp;
        h_vld[(cyc+1) & 15] = en;
        // look-ahead qualifier for the NEXT operand set
        en = (fc < BURST);
        fc = (fc + 1 >= FRAME) ? 0 : fc + 1;
    end

    // ---------------- scoreboard ----------------
    integer      idx;
    integer      checked = 0, data_err = 0, vld_err = 0;
    integer      idle_cycles = 0, idle_toggles = 0;
    reg [PW-1:0] p_prev = {PW{1'b0}};

    always @(posedge clk) begin
        #(T_SMP);
        if (cyc >= CHK_START) begin
            idx = (cyc - 2) & 15;           // operand set captured 2 edges ago is now in P
            if (p_valid !== h_vld[idx]) begin
                vld_err = vld_err + 1;
                if (vld_err <= 3) $display("VLD_ERR cyc=%0d idx=%0d p_valid=%b exp=%b", cyc, idx, p_valid, h_vld[idx]);
            end else if (h_vld[idx]) begin
                checked = checked + 1;
                if (p_flat !== h_exp[idx]) data_err = data_err + 1;
            end
            // CEP must be low when no valid data is in the P stage -> p_flat frozen (gated variant)
            if (cyc >= WARM && !h_vld[idx]) begin
                idle_cycles = idle_cycles + 1;
                if (p_flat !== p_prev) idle_toggles = idle_toggles + 1;
            end
        end
        p_prev = p_flat;
        if (cyc == WARM + NCYC - 1)
            $display("TB_RESULT: duty=%0d burst=%0d checked=%0d data_err=%0d vld_err=%0d idle_cycles=%0d idle_toggles=%0d period_ps=%0d warm=%0d ncyc=%0d chk_start=%0d hold=%0d",
                     DUTY_PCT, BURST, checked, data_err, vld_err, idle_cycles, idle_toggles,
                     PERIOD_PS, WARM, NCYC, CHK_START, HOLD_IDLE);
    end
endmodule