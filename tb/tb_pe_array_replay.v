// tb/tb_pe_array_replay.v
`timescale 1ns/1ps
module tb_pe_array_replay;
    localparam N_PE      = 8;
    localparam MAX_BEATS = 32768;
    localparam MAX_CASES = 1024;
    localparam DRAIN     = 4;

    reg clk = 0, rst = 1, valid_in = 0, clear = 0;
    reg  [N_PE*8-1:0]  w_flat = 0, d_flat = 0;
    wire [N_PE*32-1:0] acc_g, skip_g, acc_b, skip_b;
    wire               vo_g, vo_b;

    pe_array #(.N_PE(N_PE), .GATE_EN(1)) dut_g (
        .clk(clk), .rst(rst), .valid_in(valid_in), .clear(clear),
        .weight_flat(w_flat), .data_flat(d_flat),
        .acc_flat(acc_g), .skip_flat(skip_g), .valid_out(vo_g));

    pe_array #(.N_PE(N_PE), .GATE_EN(0)) dut_b (
        .clk(clk), .rst(rst), .valid_in(valid_in), .clear(clear),
        .weight_flat(w_flat), .data_flat(d_flat),
        .acc_flat(acc_b), .skip_flat(skip_b), .valid_out(vo_b));

    always #5 clk = ~clk;

    reg [N_PE*8-1:0]  w_mem    [0:MAX_BEATS-1];
    reg [N_PE*8-1:0]  d_mem    [0:MAX_BEATS-1];
    reg [31:0]        len_mem  [0:MAX_CASES-1];
    reg [N_PE*32-1:0] acc_mem  [0:MAX_CASES-1];
    reg [N_PE*32-1:0] skip_mem [0:MAX_CASES-1];
    reg [31:0]        nc_mem   [0:0];

    reg [N_PE*32-1:0] exp_acc, exp_skip;
    integer c, t, l, beat, n, ncases, errors, cnt_g, cnt_b;

    initial begin
        $readmemh("tb/vectors/w.mem",        w_mem);
        $readmemh("tb/vectors/d.mem",        d_mem);
        $readmemh("tb/vectors/len.mem",      len_mem);
        $readmemh("tb/vectors/exp_acc.mem",  acc_mem);
        $readmemh("tb/vectors/exp_skip.mem", skip_mem);
        $readmemh("tb/vectors/ncases.mem",   nc_mem);
        ncases = nc_mem[0];
        errors = 0;
        beat   = 0;

        repeat (3) @(negedge clk);
        rst = 0;
        @(negedge clk);

        for (c = 0; c < ncases; c = c + 1) begin
            n = len_mem[c];

            @(negedge clk);
            clear = 1; valid_in = 0; w_flat = 0; d_flat = 0;
            @(negedge clk);
            clear = 0;

            cnt_g = 0; cnt_b = 0;
            for (t = 0; t < n + DRAIN; t = t + 1) begin
                if (t < n) begin
                    valid_in = 1;
                    w_flat   = w_mem[beat + t];
                    d_flat   = d_mem[beat + t];
                end else begin
                    valid_in = 0; w_flat = 0; d_flat = 0;
                end
                @(negedge clk);
                cnt_g = cnt_g + vo_g;
                cnt_b = cnt_b + vo_b;
            end
            beat = beat + n;

            exp_acc  = acc_mem[c];
            exp_skip = skip_mem[c];

            if (cnt_g !== n || cnt_b !== n) begin
                errors = errors + 1;
                if (errors <= 20)
                    $display("FAIL case %0d: valid_out cycles gated=%0d base=%0d expected=%0d",
                             c, cnt_g, cnt_b, n);
            end

            for (l = 0; l < N_PE; l = l + 1) begin
                if (acc_g[l*32 +: 32]  !== exp_acc[l*32 +: 32]  ||
                    skip_g[l*32 +: 32] !== exp_skip[l*32 +: 32] ||
                    acc_b[l*32 +: 32]  !== exp_acc[l*32 +: 32]  ||
                    skip_b[l*32 +: 32] !== exp_skip[l*32 +: 32]) begin
                    errors = errors + 1;
                    if (errors <= 20)
                        $display("FAIL case %0d lane %0d n=%0d exp=(%0d,%0d) gated=(%0d,%0d) base=(%0d,%0d)",
                                 c, l, n,
                                 $signed(exp_acc[l*32 +: 32]),  exp_skip[l*32 +: 32],
                                 $signed(acc_g[l*32 +: 32]),    skip_g[l*32 +: 32],
                                 $signed(acc_b[l*32 +: 32]),    skip_b[l*32 +: 32]);
                end
            end
        end

        if (errors == 0)
            $display("PASS: %0d cases, %0d lanes, both GATE_EN configs", ncases, N_PE);
        else
            $display("FAIL: %0d mismatch(es)", errors);
        $finish;
    end
endmodule