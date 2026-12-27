// board/tb/tb_edge_uart.v -- UART test of the EDGE Artix 7 board top (board/rtl/edge_phase5.v): the testbench plays the
// PC/dashboard on the real pins, with the 50 MHz board clock and the real MMCM model. Checks of tb_board_exp_uart.v and more:
//   1. ping -> 5A 00 'G' 'K' 04 <NCLS> <chk>, bit time measured at the TX pin
//   2. a frame that stops half way: dropped after the timeout without a reply, the next ping is answered
//   3. every stored image sent as a pixel frame A5 02 <784 px> <chk> (sc_pix.mem = what the dashboard will send):
//      171-byte reply checked byte by byte (status, predictions, 3-byte cycle counts, 2*NCLS scores, checksum) against
//      expect.mem / scores.mem and 33984 / 26386 cycles, plus all LEDs (led[10] while the frame arrives, led[9] after it)
//   4. a pixel frame with a wrong checksum -> status 01 reply, rest 0, no run
//   5. a Stage B frame A5 01 <800 B> <chk> -> status 02 (unsupported) reply, rest 0, no run
//   6. the button path still works afterwards
// Fast simulation settings: 8 clocks (of 100 MHz) per UART bit, short debounce/refresh/timeout. The real 868 clocks per
// bit are tested in tb_edge.v.
`timescale 1ns/1ps
module tb_edge_uart;
    localparam NCLS = 20, NIMG = 20, RLEN = 10 + 8 * NCLS + 1, CYC_D = 33984, CYC_S = 26386;
    localparam CPB = 8;
    localparam BT  = CPB * 10;
    reg clk = 0, pb_run = 0, pb_rst = 0, rx = 1;
    reg [15:0] sw = 0;
    wire [15:0] led;
    wire [7:0] Seven_Seg;
    wire [3:0] digit;
    wire txo;
    always #10 clk = ~clk;                              // 50 MHz

    edge_phase5 #(.DEB_BITS(3), .REFRESH_BITS(3), .CLKS_PER_BIT(CPB), .TO_BITS(12)) dut (
        .clk(clk), .pb_run(pb_run), .pb_rst(pb_rst), .sw(sw), .led(led), .Seven_Seg(Seven_Seg), .digit(digit),
        .usb_uart_rxd(rx), .usb_uart_txd(txo));

    reg [7:0]  pix  [0:NIMG*784-1];
    reg [23:0] expl [0:NIMG-1];
    reg [31:0] scor [0:NIMG*2*NCLS-1];
    reg [7:0]  rb   [0:255];
    integer errs, k, n, runs0, falls0;
    reg [7:0] chk, sum;
    reg [7:0] lab, ed, es;
    reg [31:0] w;
    real t0, t1, t2;

    // count CNN runs (to prove rejected frames start nothing) and falling edges at the TX pin
    integer runs = 0, falls = 0;
    always @(posedge dut.clk100) if (dut.c_run) runs = runs + 1;
    always @(negedge txo) falls = falls + 1;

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
            for (j = 0; j < 784; j = j + 1) begin
                send(pix[img*784 + j]); chk = chk + pix[img*784 + j];
                if (j == 400 && led[10] !== 1'b1) begin errs = errs + 1; $display("ERROR img%0d LED10 off while a frame arrives", img); end
            end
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
    task ping;
        begin
            fork
                begin send(8'hA5); send(8'h00); end
                get_reply(7);
                begin                                    // 5A, LSB first: start + d0 low, d1 high, d2 low
                    @(negedge txo) t0 = $realtime;
                    @(posedge txo) t1 = $realtime;
                    @(negedge txo) t2 = $realtime;
                end
            join
            if (rb[1] !== 8'h00 || rb[2] !== 8'h47 || rb[3] !== 8'h4B || rb[4] !== 8'h04 || rb[5] !== NCLS) begin
                errs = errs + 1; $display("ERROR ping reply %h %h %h %h %h", rb[1], rb[2], rb[3], rb[4], rb[5]); end
            else $display("ping OK: board id %s v%0d, %0d classes", {rb[2], rb[3]}, rb[4], rb[5]);
            if (t1 - t0 < 2*BT - 0.5 || t1 - t0 > 2*BT + 0.5 || t2 - t1 < BT - 0.5 || t2 - t1 > BT + 0.5) begin
                errs = errs + 1; $display("ERROR TX bit time: 2 bits %0.3f ns, 1 bit %0.3f ns", t1 - t0, t2 - t1); end
        end
    endtask
    task check_led(input [15:0] ex, input [40*8-1:0] who);
        if (led !== ex) begin errs = errs + 1; $display("ERROR %0s (img%0d): LEDs %b, expected %b", who, k, led, ex); end
    endtask
    task check_reject(input [7:0] status, input [40*8-1:0] who);   // status reply, all other bytes 0, no run
        integer j, bad;
        begin
            #2000 bad = (rb[1] !== status) || (runs != runs0);
            for (j = 2; j < RLEN - 1; j = j + 1) if (rb[j] !== 8'h00) bad = 1;
            if (bad != 0) begin errs = errs + 1; $display("ERROR %0s: status %h, runs %0d -> %0d", who, rb[1], runs0, runs); end
            else $display("%0s OK (status %h, no run)", who, rb[1]);
        end
    endtask

    initial begin
        $readmemh("sc_pix.mem", pix);
        $readmemh("expect.mem", expl);
        $readmemh("scores.mem", scor);
        errs = 0; k = 0;
        @(posedge dut.mmcm_locked);
        #25000;                                          // reset release + weight load (1362 rows)
        check_led(16'h0000, "idle");
        sw[4:0] = 5'd3;                                  // the switches must not matter for UART frames

        // 1. ping
        ping;

        // 2. broken-off frame: 20 of 784 pixels, then nothing (timeout 2^12 clocks = 40.96 us)
        send(8'hA5); send(8'h02);
        for (n = 0; n < 20; n = n + 1) send(8'hFF);
        falls0 = falls;
        #1000  check_led(16'h0403, "broken-off frame, before the timeout");
        #45000 check_led(16'h0003, "broken-off frame, after the timeout");
        if (falls != falls0 || runs != 0) begin errs = errs + 1; $display("ERROR broken-off frame was answered or started a run"); end
        else $display("broken-off frame dropped OK");
        ping;

        // 3. classify every stored image from its pixels through the UART
        for (k = 0; k < NIMG; k = k + 1) begin
            sw[15] = k[0];
            fork classify(k, 0); get_reply(RLEN); join
            {lab, ed, es} = expl[k];
            if (rb[1] !== 0 || rb[2] !== ed || rb[3] !== es) begin
                errs = errs + 1; $display("ERROR img%0d status %0d pred %0d/%0d exp %0d/%0d", k, rb[1], rb[2], rb[3], ed, es); end
            if ({rb[4], rb[5], rb[6]} !== CYC_D || {rb[7], rb[8], rb[9]} !== CYC_S ||
                {rb[4], rb[5], rb[6]} !== dut.cyc_d || {rb[7], rb[8], rb[9]} !== dut.cyc_s) begin
                errs = errs + 1; $display("ERROR img%0d cycles", k); end
            for (n = 0; n < 2 * NCLS; n = n + 1) begin
                w = {rb[10 + 4*n], rb[11 + 4*n], rb[12 + 4*n], rb[13 + 4*n]};
                if (w !== scor[k*2*NCLS + n]) begin errs = errs + 1; $display("ERROR img%0d score %0d got %h exp %h", k, n, w, scor[k*2*NCLS + n]); end
            end
            // {sw15, agree, correct (stored images only), busy, valid, frame, from PC, 0000, switches}
            check_led({k[0], ed == es, 1'b0, 4'b0101, 4'b0000, 5'd3}, "after a UART run");
            if (dut.pred_d !== ed) begin errs = errs + 1; $display("ERROR img%0d dense prediction on the board", k); end
            $display("UART img%-2d -> dense %2d (%0d cyc) | 2:4 %2d (%0d cyc) | expected %0d/%0d", k, rb[2],
                     {rb[4], rb[5], rb[6]}, rb[3], {rb[7], rb[8], rb[9]}, ed, es);
        end
        sw[15] = 0;

        // 4. corrupted pixel frame -> status 01, no run
        runs0 = runs;
        fork classify(5, 1); get_reply(RLEN); join
        check_reject(8'h01, "bad checksum rejected");

        // 5. Stage B FC-input frame -> status 02 (unsupported), no run
        fork stage_b_frame; get_reply(RLEN); join
        check_reject(8'h02, "Stage B frame answered unsupported");

        // 6. button path still works
        sw[4:0] = 5'd13; k = 13; #100;
        pb_run = 1; #400 pb_run = 0;
        n = 0; while (!(led[11] && !led[12] && !led[9]) && n < 100000) begin @(posedge clk); n = n + 1; end
        {lab, ed, es} = expl[13];
        if (dut.pred_d !== ed || dut.pred_s !== es) begin errs = errs + 1; $display("ERROR button run after UART runs"); end
        else $display("button path after UART runs: dense %0d, 2:4 %0d", dut.pred_d, dut.pred_s);
        check_led({1'b0, ed == es, ed == lab, 4'b0100, 4'b0000, 5'd13}, "button run after UART runs");

        $display("EDGE_UART_RESULT: frames=%0d runs=%0d errs=%0d", NIMG, runs, errs);
        $finish;
    end
    initial begin #200_000_000; $display("ERROR timeout"); $display("EDGE_UART_RESULT: frames=0 runs=0 errs=999"); $finish; end
endmodule
