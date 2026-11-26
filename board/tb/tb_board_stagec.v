// board/tb/tb_board_stagec.v -- Stage C step 6: the stand-alone demo on board/rtl/basys3_stagec.v (whole CNN from pixels)
// Runs every stored image like a presenter would: set SW4..0, press BTNC, wait, read display + LEDs.
// Checks: both predictions and all 2*NCLS scores against python/cnn_24.py --board (expect.mem, scores.mem),
// the LEDs (agree / correct), and the digits actually driven on the 7-segment display: the class number
// (SW14 = 0) and the microseconds per inference = cycles / 100 (SW14 = 1), for both models (SW15).
// Needs the board/mem/*.mem files in the simulation directory.
`timescale 1ns/1ps
module tb_board_stagec;
    localparam NCLS = 20, NIMG = 20;
    reg clk = 0, btnC = 0, btnU = 0;
    reg [15:0] sw = 0;
    wire [15:0] led;
    wire [6:0] seg;
    wire dp;
    wire [3:0] an;
    always #5 clk = ~clk;                               // 100 MHz

    basys3_stagec #(.DEB_BITS(3), .REFRESH_BITS(3)) dut (
        .clk(clk), .btnC(btnC), .btnU(btnU), .sw(sw), .led(led), .seg(seg), .dp(dp), .an(an),
        .RsRx(1'b1), .RsTx());

    reg [23:0] expl [0:NIMG-1];
    reg [31:0] scor [0:NIMG*2*NCLS-1];
    integer k, n, errs, t, cyc_d_max, cyc_s_max;
    reg [7:0] lab, ed, es;
    reg [3:0] shown, d3, d2, d1, d0;

    function [3:0] decode(input [6:0] s);               // active-low {g..a} -> digit, 4'hE '-', 4'hF blank/other
        case (~s)
            7'b0111111: decode = 0;  7'b0000110: decode = 1;  7'b1011011: decode = 2;  7'b1001111: decode = 3;
            7'b1100110: decode = 4;  7'b1101101: decode = 5;  7'b1111101: decode = 6;  7'b0000111: decode = 7;
            7'b1111111: decode = 8;  7'b1101111: decode = 9;  7'b1000000: decode = 4'hE;
            default: decode = 4'hF;
        endcase
    endfunction
    task read_digit(input [1:0] pos, output [3:0] d);   // wait until digit `pos` (3 = leftmost) is driven
        begin
            @(posedge clk); while (an !== ~(4'b0001 << pos)) @(posedge clk);
            @(posedge clk); d = decode(seg);
        end
    endtask
    task read_all;
        begin read_digit(3, d3); read_digit(2, d2); read_digit(1, d1); read_digit(0, d0); end
    endtask
    task check_display(input integer kk, input [7:0] cls, input integer cyc, input [80*8-1:0] who);
        begin
            sw[14] = 0; repeat (80) @(posedge clk); read_all;
            if ((cls >= 10 ? d3 !== 1 : d3 !== 4'hF) || d2 !== cls % 10 || d1 !== 4'hF || d0 !== 4'hF) begin
                errs = errs + 1; $display("ERROR img%0d %0s class shown %h%h%h%h, expected %0d", kk, who, d3, d2, d1, d0, cls); end
            sw[14] = 1; repeat (80) @(posedge clk); read_all;
            if (d3 * 1000 + d2 * 100 + d1 * 10 + d0 !== cyc / 100) begin
                errs = errs + 1; $display("ERROR img%0d %0s microseconds shown %0d%0d%0d%0d, expected %0d", kk, who, d3, d2, d1, d0, cyc / 100); end
            sw[14] = 0;
        end
    endtask

    initial begin
        $readmemh("expect.mem", expl);
        $readmemh("scores.mem", scor);
        errs = 0; cyc_d_max = 0; cyc_s_max = 0;
        repeat (2500) @(posedge clk);                    // power-on reset + weight load (1362 rows)
        read_digit(3, shown);
        if (shown !== 4'hE) begin errs = errs + 1; $display("ERROR display before first run shows %h, expected '-'", shown); end
        for (k = 0; k < NIMG; k = k + 1) begin
            sw[4:0] = k;
            repeat (5) @(posedge clk);
            btnC = 1; repeat (40) @(posedge clk); btnC = 0;   // press (> debounce)
            t = 0;
            while (!(led[11] && !led[12]) && t < 200000) begin @(posedge clk); t = t + 1; end
            if (t >= 200000) begin errs = errs + 1; $display("ERROR img%0d: no result", k); end
            {lab, ed, es} = expl[k];
            if (dut.pred_d !== ed || dut.pred_s !== es) begin
                errs = errs + 1; $display("ERROR img%0d pred dense %0d/%0d 2:4 %0d/%0d (got/exp)", k, dut.pred_d, ed, dut.pred_s, es);
            end
            for (n = 0; n < NCLS; n = n + 1) begin
                if (dut.u_cnn.sc_d[n] !== scor[k*2*NCLS + n])        begin errs = errs + 1; $display("ERROR img%0d dense score %0d", k, n); end
                if (dut.u_cnn.sc_s[n] !== scor[k*2*NCLS + NCLS + n]) begin errs = errs + 1; $display("ERROR img%0d 2:4 score %0d", k, n); end
            end
            if (led[14] !== (ed == es)) begin errs = errs + 1; $display("ERROR img%0d LED14 agree", k); end
            sw[15] = 0; repeat (3) @(posedge clk);
            if (led[13] !== (ed == lab)) begin errs = errs + 1; $display("ERROR img%0d dense LED13", k); end
            check_display(k, ed, dut.cyc_d, "dense");
            sw[15] = 1; repeat (3) @(posedge clk);
            if (led[13] !== (es == lab)) begin errs = errs + 1; $display("ERROR img%0d 2:4 LED13", k); end
            check_display(k, es, dut.cyc_s, "2:4");
            if (dut.cyc_d > cyc_d_max) cyc_d_max = dut.cyc_d;
            if (dut.cyc_s > cyc_s_max) cyc_s_max = dut.cyc_s;
            $display("img%-2d label %2d | dense pred %2d cycles %0d | 2:4 pred %2d cycles %0d | agree %b",
                     k, lab, dut.pred_d, dut.cyc_d, dut.pred_s, dut.cyc_s, led[14]);
            sw[15] = 0;
        end
        $display("BOARDC_RESULT: images=%0d errs=%0d dense_cycles=%0d s24_cycles=%0d", NIMG, errs, cyc_d_max, cyc_s_max);
        $finish;
    end
endmodule
