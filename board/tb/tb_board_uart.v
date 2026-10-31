// board/tb/tb_board_uart.v -- Stage B: the testbench plays the PC/dashboard over the UART pins.
//   1. ping -> 5A 00 'G' 'K' 03 <NCLS> <chk>
//   2. every stored image sent as a classify frame (the dashboard sends exactly these bytes for a drawing):
//      reply checked byte by byte (predictions, cycles, 2*NCLS scores, checksum) against
//      python/cnn_24.py --board, plus the board's own LEDs
//   3. a frame with a wrong checksum -> status 01 reply, no run
//   4. the Stage-A button path still works afterwards
// Fast simulation settings: 8 clocks per UART bit, short debounce/refresh/timeout.
`timescale 1ns/1ps
module tb_board_uart;
    localparam NCLS = 20, NIMG = 20, RLEN = 8 + 8 * NCLS + 1;
    localparam CPB = 8;                                  // clocks per bit in simulation
    localparam BT  = CPB * 10;                           // bit time in ns (10 ns clock)
    reg clk = 0, btnC = 0, btnU = 0, rx = 1;
    reg [15:0] sw = 0;
    wire [15:0] led;
    wire [6:0] seg;
    wire dp, txo;
    wire [3:0] an;
    always #5 clk = ~clk;

    basys3_top #(.DEB_BITS(3), .REFRESH_BITS(3), .CLKS_PER_BIT(CPB), .TO_BITS(12)) dut (
        .clk(clk), .btnC(btnC), .btnU(btnU), .sw(sw), .led(led), .seg(seg), .dp(dp), .an(an),
        .RsRx(rx), .RsTx(txo));

    reg [7:0]  actd [0:16383];
    reg [7:0]  acts [0:16383];
    reg [23:0] expl [0:NIMG-1];
    reg [31:0] scor [0:NIMG*2*NCLS-1];
    reg [7:0]  rb   [0:255];
    integer errs, k, n;
    reg [7:0] chk, sum;
    reg [7:0] lab, ed, es;
    reg [31:0] w;

    task send(input [7:0] d);                            // PC -> board, 8N1, LSB first
        integer j;
        begin
            rx = 0; #(BT);
            for (j = 0; j < 8; j = j + 1) begin rx = d[j]; #(BT); end
            rx = 1; #(BT);
        end
    endtask
    task recv(output [7:0] d);                           // board -> PC, sample mid-bit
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
            send(8'hA5); send(8'h01); chk = 8'h01;
            for (j = 0; j < 400; j = j + 1) begin send(actd[img*512 + j]); chk = chk + actd[img*512 + j]; end
            for (j = 0; j < 400; j = j + 1) begin send(acts[img*512 + j]); chk = chk + acts[img*512 + j]; end
            send(corrupt ? ~chk : chk);
        end
    endtask

    initial begin
        $readmemh("actd.mem", actd);
        $readmemh("acts.mem", acts);
        $readmemh("expect.mem", expl);
        $readmemh("scores.mem", scor);
        errs = 0;
        repeat (2500) @(posedge clk);

        // 1. ping
        send(8'hA5); send(8'h00); get_reply(7);
        if (rb[1] !== 8'h00 || rb[2] !== 8'h47 || rb[3] !== 8'h4B || rb[4] !== 8'h03 || rb[5] !== NCLS) begin
            errs = errs + 1; $display("ERROR ping reply %h %h %h %h %h", rb[1], rb[2], rb[3], rb[4], rb[5]); end
        else $display("ping OK: board id %s v%0d, %0d classes", {rb[2], rb[3]}, rb[4], rb[5]);

        // 2. classify every stored image through the UART
        for (k = 0; k < NIMG; k = k + 1) begin
            fork classify(k, 0); get_reply(RLEN); join
            {lab, ed, es} = expl[k];
            if (rb[1] !== 0 || rb[2] !== ed || rb[3] !== es) begin
                errs = errs + 1; $display("ERROR img%0d status %0d pred %0d/%0d exp %0d/%0d", k, rb[1], rb[2], rb[3], ed, es); end
            if ({rb[4], rb[5]} !== dut.d_cyc || {rb[6], rb[7]} !== dut.s_cyc) begin
                errs = errs + 1; $display("ERROR img%0d cycles", k); end
            for (n = 0; n < 2 * NCLS; n = n + 1) begin
                w = {rb[8 + 4*n], rb[9 + 4*n], rb[10 + 4*n], rb[11 + 4*n]};
                if (w !== scor[k*2*NCLS + n]) begin errs = errs + 1; $display("ERROR img%0d score %0d got %h exp %h", k, n, w, scor[k*2*NCLS + n]); end
            end
            if (!led[9] || !led[11] || led[13] || dut.pred_d !== ed) begin
                errs = errs + 1; $display("ERROR img%0d board LEDs after UART run", k); end
            $display("UART img%-2d -> dense %2d (%0d cyc) | 2:4 %2d (%0d cyc) | expected %0d/%0d", k, rb[2], {rb[4], rb[5]}, rb[3], {rb[6], rb[7]}, ed, es);
        end

        // 3. corrupted frame -> status 01, full-length reply, nothing else changes
        fork classify(5, 1); get_reply(RLEN); join
        if (rb[1] !== 8'h01 || rb[2] !== 0) begin errs = errs + 1; $display("ERROR bad-checksum frame not rejected"); end
        else $display("bad checksum rejected OK");

        // 4. Stage-A button path still works
        sw[4:0] = 5'd13; repeat (5) @(posedge clk);
        btnC = 1; repeat (40) @(posedge clk); btnC = 0;
        n = 0; while (!(led[11] && !led[12] && !led[9]) && n < 8000) begin @(posedge clk); n = n + 1; end
        {lab, ed, es} = expl[13];
        if (dut.pred_d !== ed || dut.pred_s !== es || led[13] !== (ed == lab)) begin
            errs = errs + 1; $display("ERROR button run after UART runs"); end
        else $display("button path OK after UART runs");

        $display("UART_RESULT: frames=%0d errs=%0d", NIMG, errs);
        $finish;
    end
    initial begin #400_000_000; $display("ERROR timeout"); $display("UART_RESULT: frames=0 errs=999"); $finish; end
endmodule
