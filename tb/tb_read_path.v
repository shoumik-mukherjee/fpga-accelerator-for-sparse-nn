// tb/tb_read_path.v
// stream_rd_ctrl + 2x simple_dp_bram + pe_array (GATE_EN=1 and 0), checked
// against tb/vectors/*.mem generated from golden_model.py.
`timescale 1ns/1ps
module tb_read_path;
    localparam N_PE      = 8;
    localparam ADDR_W    = 15;
    localparam DATA_W    = N_PE*8;
    localparam MAX_BEATS = 32768;
    localparam MAX_CASES = 1024;
    localparam D_OFF     = 3;     // data BRAM address = weight BRAM address + D_OFF
    localparam DRAIN     = 6;

    reg clk = 0, rst = 1;
    always #5 clk = ~clk;

    reg                start = 0;
    reg  [ADDR_W-1:0]  base_w = 0, base_d = 0;
    reg  [ADDR_W:0]    length = 0;
    reg                clear = 0;
    reg                we = 0;
    reg  [ADDR_W-1:0]  waddr = 0;
    reg  [DATA_W-1:0]  wdata_w = 0, wdata_d = 0;

    wire               busy, done, rd_en;
    wire [ADDR_W-1:0]  rd_addr_w, rd_addr_d;
    wire [DATA_W-1:0]  rd_data_w, rd_data_d;
    wire               pe_valid, pe_last;
    wire [DATA_W-1:0]  pe_w, pe_d;

    wire [ADDR_W-1:0]  waddr_d = waddr + D_OFF;

    stream_rd_ctrl #(.ADDR_W(ADDR_W), .DATA_W(DATA_W)) u_ctrl (
        .clk(clk), .rst(rst),
        .start(start), .base_w(base_w), .base_d(base_d), .length(length),
        .busy(busy), .done(done),
        .rd_en(rd_en), .rd_addr_w(rd_addr_w), .rd_addr_d(rd_addr_d),
        .rd_data_w(rd_data_w), .rd_data_d(rd_data_d),
        .pe_valid(pe_valid), .pe_last(pe_last),
        .pe_weight_flat(pe_w), .pe_data_flat(pe_d));

    simple_dp_bram #(.ADDR_W(ADDR_W), .DATA_W(DATA_W)) u_bram_w (
        .clk(clk), .we(we), .waddr(waddr), .wdata(wdata_w),
        .re(rd_en), .raddr(rd_addr_w), .rdata(rd_data_w));

    simple_dp_bram #(.ADDR_W(ADDR_W), .DATA_W(DATA_W)) u_bram_d (
        .clk(clk), .we(we), .waddr(waddr_d), .wdata(wdata_d),
        .re(rd_en), .raddr(rd_addr_d), .rdata(rd_data_d));

    wire [N_PE*32-1:0] acc_g, skip_g, acc_b, skip_b;
    wire               vo_g, vo_b;

    pe_array #(.N_PE(N_PE), .GATE_EN(1)) dut_g (
        .clk(clk), .rst(rst), .valid_in(pe_valid), .clear(clear),
        .weight_flat(pe_w), .data_flat(pe_d),
        .acc_flat(acc_g), .skip_flat(skip_g), .valid_out(vo_g));

    pe_array #(.N_PE(N_PE), .GATE_EN(0)) dut_b (
        .clk(clk), .rst(rst), .valid_in(pe_valid), .clear(clear),
        .weight_flat(pe_w), .data_flat(pe_d),
        .acc_flat(acc_b), .skip_flat(skip_b), .valid_out(vo_b));

    reg [DATA_W-1:0]  w_mem    [0:MAX_BEATS-1];
    reg [DATA_W-1:0]  d_mem    [0:MAX_BEATS-1];
    reg [31:0]        len_mem  [0:MAX_CASES-1];
    reg [N_PE*32-1:0] acc_mem  [0:MAX_CASES-1];
    reg [N_PE*32-1:0] skip_mem [0:MAX_CASES-1];
    reg [31:0]        nc_mem   [0:0];

    reg [N_PE*32-1:0] exp_acc, exp_skip;
    integer c, i, l, n, beat, total_beats, ncases, errors, timeout;
    integer cnt_vg, cnt_vb, cnt_last, cnt_done;

    initial begin
        cnt_vg = 0; cnt_vb = 0; cnt_last = 0; cnt_done = 0;
    end

    always @(posedge clk) begin
        if (vo_g)     cnt_vg   <= cnt_vg + 1;
        if (vo_b)     cnt_vb   <= cnt_vb + 1;
        if (pe_last)  cnt_last <= cnt_last + 1;
        if (done)     cnt_done <= cnt_done + 1;
    end

    initial begin
        #5_000_000;
        $display("FAIL: timeout");
        $finish;
    end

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

        // Preload both BRAMs through their write ports
        for (i = 0; i < total_beats; i = i + 1) begin
            we      = 1;
            waddr   = i;
            wdata_w = w_mem[i];
            wdata_d = d_mem[i];
            @(negedge clk);
        end
        we = 0;
        @(negedge clk);

        for (c = 0; c < ncases; c = c + 1) begin
            n = len_mem[c];

            @(negedge clk);
            clear = 1;
            cnt_vg = 0; cnt_vb = 0; cnt_last = 0; cnt_done = 0;
            @(negedge clk);
            clear  = 0;
            start  = 1;
            base_w = beat;
            base_d = beat + D_OFF;
            length = n;
            @(negedge clk);
            start  = 0;

            timeout = 0;
            while (cnt_done == 0 && timeout < n + 40) begin
                @(negedge clk);
                timeout = timeout + 1;
            end
            repeat (DRAIN) @(negedge clk);
            beat = beat + n;

            exp_acc  = acc_mem[c];
            exp_skip = skip_mem[c];

            if (timeout >= n + 40 || cnt_done !== 1 || cnt_last !== 1 ||
                cnt_vg !== n || cnt_vb !== n || busy !== 1'b0) begin
                errors = errors + 1;
                if (errors <= 20)
                    $display("FAIL case %0d ctrl: n=%0d done=%0d last=%0d vg=%0d vb=%0d busy=%0d timeout=%0d",
                             c, n, cnt_done, cnt_last, cnt_vg, cnt_vb, busy, timeout);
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

        // Zero-length transfer: immediate done pulse, no data beats
        @(negedge clk);
        clear = 1;
        cnt_vg = 0; cnt_vb = 0; cnt_last = 0; cnt_done = 0;
        @(negedge clk);
        clear  = 0;
        start  = 1;
        base_w = 0;
        base_d = 0;
        length = 0;
        @(negedge clk);
        start  = 0;
        repeat (6) @(negedge clk);
        if (cnt_done !== 1 || cnt_vg !== 0 || cnt_vb !== 0 || cnt_last !== 0 ||
            busy !== 1'b0 || rd_en !== 1'b0) begin
            errors = errors + 1;
            $display("FAIL zero-length: done=%0d vg=%0d vb=%0d last=%0d busy=%0d rd_en=%0d",
                     cnt_done, cnt_vg, cnt_vb, cnt_last, busy, rd_en);
        end

        if (errors == 0)
            $display("PASS: %0d cases + zero-length through BRAM read path, both GATE_EN configs", ncases);
        else
            $display("FAIL: %0d mismatch(es)", errors);
        $finish;
    end
endmodule