// board/tb/tb_board_exp_uart.v -- copy of tb_board_stagec_uart.v on board/rtl/basys3_exp.v (overlapped core jobs), same
// checks: the testbench plays the PC/dashboard over the UART pins (whole CNN from pixels).
//   1. ping -> 5A 00 'G' 'K' 04 <NCLS> <chk>
//   2. every stored image sent as a pixel frame A5 02 <784 px> <chk> (sc_pix.mem = what the dashboard will send):
//      reply checked byte by byte (status, predictions, 3-byte cycle counts, 2*NCLS scores, checksum) against
//      python/cnn_24.py --board (expect.mem, scores.mem), plus the board's LEDs
//   3. a pixel frame with a wrong checksum -> status 01 reply, no run
//   4. a Stage B frame A5 01 <800 B> <chk> -> status 02 (unsupported) reply, no run
//   5. the button path still works afterwards
// Fast simulation settings: 8 clocks per UART bit, short debounce/refresh/timeout.
`timescale 1ns/1ps
module tb_board_exp_uart;
    localparam NCLS = 20, NIMG = 20, RLEN = 10 + 8 * NCLS + 1;
    localparam CPB = 8;
    localparam BT  = CPB * 10;
    reg clk = 0, btnC = 0, btnU = 0, rx = 1;
    reg [15:0] sw = 0;
    wire [15:0] led;
    wire [6:0] seg;
    wire dp, txo;
    wire [3:0] an;
    always #5 clk = ~clk;

    basys3_exp #(.DEB_BITS(3), .REFRESH_BITS(3), .CLKS_PER_BIT(CPB), .TO_BITS(12)) dut (
        .clk(clk), .btnC(btnC), .btnU(btnU), .sw(sw), .led(led), .seg(seg), .dp(dp), .an(an),
        .RsRx(rx), .RsTx(txo));

    reg [7:0]  pix  [0:NIMG*784-1];
    reg [23:0] expl [0:NIMG-1];
    reg [31:0] scor [0:NIMG*2*NCLS-1];
    reg [7:0]  rb   [0:255];
    integer errs, k, n, runs0;
    reg [7:0] chk, sum;
    reg [7:0] lab, ed, es;
    reg [31:0] w;

    task send(input [7:0] d);
        integer j;
        begin
            rx = 0; #(BT);
            for (j = 0; j < 8; j = j + 1) begin rx = d[j]; #(BT); end
            rx = 1; #(BT);
        end
    endtask
    task recv(output [7:0] d);
        integer j;
        begin
            @(negedge txo); #(BT/2);
            for (j = 0; j < 8; j = j + 1) begin #(BT); d[j] = txo; end
            #(BT);
            if (txo !== 1'b1) begin errs = errs + 1; $display("ERROR bad stop bit from board"); end
        end
    endtask
    task get_reply(input integer len);
        integer j;
        reg [7:0] d;
        begin
            for (j = 0; j < len; j = j + 1) begin recv(d); rb[j] = d; end
            sum = 0;
            for (j = 1; j < len - 1; j = j + 1) sum = sum + rb[j];
            if (rb[0] !== 8'h5A)   begin errs = errs + 1; $display("ERROR reply marker %h", rb[0]); end
            if (rb[len-1] !== sum) begin errs = errs + 1; $display("ERROR reply checksum %h exp %h", rb[len-1], sum); end
        end
    endtask
    task classify(input integer img, input corrupt);
        integer j;
        begin
            send(8'hA5); send(8'h02); chk = 8'h02;
            for (j = 0; j < 784; j = j + 1) begin send(pix[img*784 + j]); chk = chk + pix[img*784 + j]; end
            send(corrupt ? ~chk : chk);
        end
    endtask
    task stage_b_frame;
        integer j;
        begin
            send(8'hA5); send(8'h01); chk = 8'h01;
            for (j = 0; j < 800; j = j + 1) begin send(j[6:0]); chk = chk + j[6:0]; end
            send(chk);
        end
    endtask

    // count CNN runs (to prove rejected frames start nothing)
    integer runs = 0;
    always @(posedge clk) if (dut.c_run) runs = runs + 1;

    initial begin
        $readmemh("sc_pix.mem", pix);
        $readmemh("expect.mem", expl);
        $readmemh("scores.mem", scor);
        errs = 0;
        repeat (2500) @(posedge clk);

        // 1. ping
        send(8'hA5); send(8'h00); get_reply(7);
        if (rb[1] !== 8'h00 || rb[2] !== 8'h47 || rb[3] !== 8'h4B || rb[4] !== 8'h04 || rb[5] !== NCLS) begin
            errs = errs + 1; $display("ERROR ping reply %h %h %h %h %h", rb[1], rb[2], rb[3], rb[4], rb[5]); end
        else $display("ping OK: board id %s v%0d, %0d classes", {rb[2], rb[3]}, rb[4], rb[5]);

        // 2. classify every stored image from its pixels through the UART
        for (k = 0; k < NIMG; k = k + 1) begin
            fork classify(k, 0); get_reply(RLEN); join
            {lab, ed, es} = expl[k];
            if (rb[1] !== 0 || rb[2] !== ed || rb[3] !== es) begin
                errs = errs + 1; $display("ERROR img%0d status %0d pred %0d/%0d exp %0d/%0d", k, rb[1], rb[2], rb[3], ed, es); end
            if ({rb[4], rb[5], rb[6]} !== dut.cyc_d || {rb[7], rb[8], rb[9]} !== dut.cyc_s) begin
                errs = errs + 1; $display("ERROR img%0d cycles", k); end
            for (n = 0; n < 2 * NCLS; n = n + 1) begin
                w = {rb[10 + 4*n], rb[11 + 4*n], rb[12 + 4*n], rb[13 + 4*n]};
                if (w !== scor[k*2*NCLS + n]) begin errs = errs + 1; $display("ERROR img%0d score %0d got %h exp %h", k, n, w, scor[k*2*NCLS + n]); end
            end
            if (!led[9] || !led[11] || led[13] || dut.pred_d !== ed) begin
                errs = errs + 1; $display("ERROR img%0d board LEDs after UART run", k); end
            $display("UART img%-2d -> dense %2d (%0d cyc) | 2:4 %2d (%0d cyc) | expected %0d/%0d", k, rb[2],
                     {rb[4], rb[5], rb[6]}, rb[3], {rb[7], rb[8], rb[9]}, ed, es);
        end

        // 3. corrupted pixel frame -> status 01, no run
        runs0 = runs;
        fork classify(5, 1); get_reply(RLEN); join
        repeat (100) @(posedge clk);
        if (rb[1] !== 8'h01 || rb[2] !== 0 || runs != runs0) begin errs = errs + 1; $display("ERROR bad-checksum frame not rejected"); end
        else $display("bad checksum rejected OK");

        // 4. Stage B FC-input frame -> status 02 (unsupported), no run
        fork stage_b_frame; get_reply(RLEN); join
        repeat (100) @(posedge clk);
        if (rb[1] !== 8'h02 || rb[2] !== 0 || runs != runs0) begin errs = errs + 1; $display("ERROR Stage B frame not answered with status 02"); end
        else $display("Stage B frame answered unsupported OK");

        // 5. button path still works
        sw[4:0] = 5'd13; repeat (5) @(posedge clk);
        btnC = 1; repeat (40) @(posedge clk); btnC = 0;
        n = 0; while (!(led[11] && !led[12] && !led[9]) && n < 200000) begin @(posedge clk); n = n + 1; end
        {lab, ed, es} = expl[13];
        if (dut.pred_d !== ed || dut.pred_s !== es || led[13] !== (ed == lab)) begin
            errs = errs + 1; $display("ERROR button run after UART runs"); end
        else $display("button path OK after UART runs");

        $display("UARTC_RESULT: frames=%0d runs=%0d errs=%0d", NIMG, runs, errs);
        $finish;
    end
    initial begin #2_000_000_000; $display("ERROR timeout"); $display("UARTC_RESULT: frames=0 runs=0 errs=999"); $finish; end
endmodule
