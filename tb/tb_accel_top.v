// tb/tb_accel_top.v
`timescale 1ns/1ps
module tb_accel_top;
    localparam N_PE      = 8;
    localparam ADDR_W    = 15;
    localparam DATA_W    = N_PE*8;
    localparam MAX_BEATS = 32768;
    localparam MAX_CASES = 1024;
    localparam D_OFF     = 3;

    reg clk = 0, rst = 1;
    always #5 clk = ~clk;

    reg                go = 0;
    reg  [ADDR_W-1:0]  base_w = 0, base_d = 0;
    reg  [ADDR_W:0]    length = 0;
    reg                ld_we = 0;
    reg  [ADDR_W-1:0]  ld_addr_w = 0, ld_addr_d = 0;
    reg  [DATA_W-1:0]  ld_data_w = 0, ld_data_d = 0;

    wire               busy_g, done_g, busy_b, done_b;
    wire [N_PE*32-1:0] acc_g, skip_g, acc_b, skip_b;

    accel_top #(.N_PE(N_PE), .ADDR_W(ADDR_W), .GATE_EN(1)) dut_g (
        .clk(clk), .rst(rst),
        .go(go), .base_w(base_w), .base_d(base_d), .length(length),
        .busy(busy_g), .done(done_g),
        .ld_we(ld_we), .ld_addr_w(ld_addr_w), .ld_addr_d(ld_addr_d),
        .ld_data_w(ld_data_w), .ld_data_d(ld_data_d),
        .acc_flat(acc_g), .skip_flat(skip_g));

    accel_top #(.N_PE(N_PE), .ADDR_W(ADDR_W), .GATE_EN(0)) dut_b (
        .clk(clk), .rst(rst),
        .go(go), .base_w(base_w), .base_d(base_d), .length(length),
        .busy(busy_b), .done(done_b),
        .ld_we(ld_we), .ld_addr_w(ld_addr_w), .ld_addr_d(ld_addr_d),
        .ld_data_w(ld_data_w), .ld_data_d(ld_data_d),
        .acc_flat(acc_b), .skip_flat(skip_b));

    reg [DATA_W-1:0]  w_mem    [0:MAX_BEATS-1];
    reg [DATA_W-1:0]  d_mem    [0:MAX_BEATS-1];
    reg [31:0]        len_mem  [0:MAX_CASES-1];
    reg [N_PE*32-1:0] acc_mem  [0:MAX_CASES-1];
    reg [N_PE*32-1:0] skip_mem [0:MAX_CASES-1];
    reg [31:0]        nc_mem   [0:0];

    reg [N_PE*32-1:0] exp_acc, exp_skip;
    integer c, i, n, beat, total_beats, ncases, errors, timeout;
    integer done_cnt_g, done_cnt_b;

    initial begin
        done_cnt_g = 0;
        done_cnt_b = 0;
    end

    always @(posedge clk) begin
        if (done_g) done_cnt_g <= done_cnt_g + 1;
        if (done_b) done_cnt_b <= done_cnt_b + 1;
    end

    initial begin
        #5_000_000;
        $display("FAIL: timeout");
        $finish;
    end

    task check;
        input integer cc;
        input integer ph;                 // 0 = sampled at done, 1 = after hold
        input [N_PE*32-1:0] ea;
        input [N_PE*32-1:0] es;
        integer k;
        begin
            for (k = 0; k < N_PE; k = k + 1) begin
                if (acc_g[k*32 +: 32]  !== ea[k*32 +: 32] ||
                    skip_g[k*32 +: 32] !== es[k*32 +: 32] ||
                    acc_b[k*32 +: 32]  !== ea[k*32 +: 32] ||
                    skip_b[k*32 +: 32] !== es[k*32 +: 32]) begin
                    errors = errors + 1;
                    if (errors <= 20)
                        $display("FAIL case %0d phase %0d lane %0d exp=(%0d,%0d) gated=(%0d,%0d) base=(%0d,%0d)",
                                 cc, ph, k,
                                 $signed(ea[k*32 +: 32]),     es[k*32 +: 32],
                                 $signed(acc_g[k*32 +: 32]),  skip_g[k*32 +: 32],
                                 $signed(acc_b[k*32 +: 32]),  skip_b[k*32 +: 32]);
                end
            end
        end
    endtask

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

        total_beats = 0;
        for (c = 0; c < ncases; c = c + 1) total_beats = total_beats + len_mem[c];

        repeat (3) @(negedge clk);
        rst = 0;
        @(negedge clk);

        // Preload both BRAMs through the load port (data stored at +D_OFF)
        for (i = 0; i < total_beats; i = i + 1) begin
            ld_we     = 1;
            ld_addr_w = i;
            ld_addr_d = i + D_OFF;
            ld_data_w = w_mem[i];
            ld_data_d = d_mem[i];
            @(negedge clk);
        end
        ld_we = 0;
        @(negedge clk);

        for (c = 0; c < ncases; c = c + 1) begin
            n = len_mem[c];
            exp_acc  = acc_mem[c];
            exp_skip = skip_mem[c];

            @(negedge clk);
            done_cnt_g = 0; done_cnt_b = 0;
            go = 1; base_w = beat; base_d = beat + D_OFF; length = n;
            @(negedge clk);
            go = 0; base_w = 15'h1234; base_d = 15'h2345; length = 16'h0007;   // must have been latched

            // every 7th case: a go pulse while busy must be ignored
            if (c % 7 == 0) begin
                repeat (2) @(negedge clk);
                if (busy_g) begin
                    go = 1; base_w = 15'h0100; base_d = 15'h0200; length = 5;
                    @(negedge clk);
                    go = 0;
                end
            end

            timeout = 0;
            while (!done_g && timeout < n + 80) begin
                @(negedge clk);
                timeout = timeout + 1;
            end

            if (timeout >= n + 80 || done_g !== done_b) begin
                errors = errors + 1;
                if (errors <= 20)
                    $display("FAIL case %0d: timeout=%0d done_g=%b done_b=%b", c, timeout, done_g, done_b);
            end

            check(c, 0, exp_acc, exp_skip);          // results final while done is high

            repeat (4) @(negedge clk);
            check(c, 1, exp_acc, exp_skip);          // results hold
            if (busy_g !== 1'b0 || busy_b !== 1'b0 || done_cnt_g !== 1 || done_cnt_b !== 1) begin
                errors = errors + 1;
                if (errors <= 20)
                    $display("FAIL case %0d: busy=%b/%b done pulses=%0d/%0d",
                             c, busy_g, busy_b, done_cnt_g, done_cnt_b);
            end

            beat = beat + n;
        end

        // Zero-length run: expect done, all-zero results
        @(negedge clk);
        done_cnt_g = 0; done_cnt_b = 0;
        go = 1; base_w = 0; base_d = 0; length = 0;
        @(negedge clk);
        go = 0;
        timeout = 0;
        while (!done_g && timeout < 40) begin
            @(negedge clk);
            timeout = timeout + 1;
        end
        if (timeout >= 40) begin
            errors = errors + 1;
            $display("FAIL zero-length: timeout");
        end
        check(ncases, 0, {(N_PE*32){1'b0}}, {(N_PE*32){1'b0}});
        repeat (4) @(negedge clk);
        if (busy_g !== 1'b0 || done_cnt_g !== 1 || done_cnt_b !== 1) begin
            errors = errors + 1;
            $display("FAIL zero-length: busy=%b done pulses=%0d/%0d", busy_g, done_cnt_g, done_cnt_b);
        end

        if (errors == 0)
            $display("PASS: %0d cases + zero-length through accel_top, both GATE_EN configs", ncases);
        else
            $display("FAIL: %0d mismatch(es)", errors);
        $finish;
    end
endmodule