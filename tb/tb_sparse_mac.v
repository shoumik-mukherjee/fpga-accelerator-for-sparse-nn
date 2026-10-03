`timescale 1ns/1ps
module tb_sparse_mac;
    reg clk = 0, rst = 1, valid_in = 0, clear = 0;
    reg signed [7:0] weight = 0, data = 0;
    wire signed [31:0] acc_g, acc_b;
    wire [31:0] skip_g, skip_b;
    wire vo_g, vo_b;

    sparse_mac #(.GATE_EN(1)) dut_g (.clk(clk), .rst(rst), .valid_in(valid_in), .clear(clear),
        .weight(weight), .data(data), .acc(acc_g), .skip_count(skip_g), .valid_out(vo_g));
    sparse_mac #(.GATE_EN(0)) dut_b (.clk(clk), .rst(rst), .valid_in(valid_in), .clear(clear),
        .weight(weight), .data(data), .acc(acc_b), .skip_count(skip_b), .valid_out(vo_b));

    always #5 clk = ~clk;

    reg signed [7:0] wv [0:63];
    reg signed [7:0] dv [0:63];
    integer i, v, len, errors, exp_acc, exp_skip;

    task run_vec(input integer n);
        begin
            @(negedge clk); clear = 1; valid_in = 0;
            @(negedge clk); clear = 0;
            exp_acc = 0; exp_skip = 0;
            for (i = 0; i < n; i = i + 1) begin
                weight = wv[i]; data = dv[i]; valid_in = 1;
                exp_acc = exp_acc + wv[i] * dv[i];
                if (wv[i] == 0 || dv[i] == 0) exp_skip = exp_skip + 1;
                @(negedge clk);
            end
            valid_in = 0; weight = 0; data = 0;
            repeat (4) @(negedge clk);
            if (acc_g !== exp_acc || skip_g !== exp_skip ||
                acc_b !== exp_acc || skip_b !== exp_skip) begin
                errors = errors + 1;
                $display("FAIL len=%0d exp=(%0d,%0d) gated=(%0d,%0d) base=(%0d,%0d)",
                         n, exp_acc, exp_skip, acc_g, skip_g, acc_b, skip_b);
            end
        end
    endtask

    initial begin
        errors = 0;
        repeat (3) @(negedge clk); rst = 0; @(negedge clk);

        // Directed 1: expected (16386, 2)
        wv[0]=1;    dv[0]=2;
        wv[1]=0;    dv[1]=7;
        wv[2]=-128; dv[2]=-128;
        wv[3]=5;    dv[3]=0;
        run_vec(4);

        // Directed 2: worst-case magnitude, expected 262144
        for (i = 0; i < 16; i = i + 1) begin wv[i] = -128; dv[i] = -128; end
        run_vec(16);

        // 200 random vectors, ~50% zero density
        for (v = 0; v < 200; v = v + 1) begin
            len = 1 + ({$random} % 64);
            for (i = 0; i < len; i = i + 1) begin
                wv[i] = $random; dv[i] = $random;
                if (($random & 1) == 0) wv[i] = 0;
                if (($random & 1) == 0) dv[i] = 0;
            end
            run_vec(len);
        end

        if (errors == 0) $display("PASS: 202 vectors, both GATE_EN configs");
        else             $display("FAIL: %0d vector(s) mismatched", errors);
        $finish;
    end
endmodule