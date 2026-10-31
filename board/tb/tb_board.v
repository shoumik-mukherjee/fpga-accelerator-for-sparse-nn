// board/tb/tb_board.v -- simulation of the complete Basys-3 demo (board/rtl/basys3_top.v)
// Runs all 16 stored images like a presenter would: set SW3..0, press BTNC, wait, read display + LEDs.
// Checks: both predictions and all 20 scores against python/cnn_24.py --board (expect.mem, scores.mem),
// the LEDs (agree / correct), and all 4 digits actually driven on the 7-segment display (prediction and
// cycle count) for both SW15 settings.
// Needs the board/mem/*.mem files in the simulation directory.
`timescale 1ns/1ps
module tb_board;
    reg clk = 0, btnC = 0, btnU = 0;
    reg [15:0] sw = 0;
    wire [15:0] led;
    wire [6:0] seg;
    wire dp;
    wire [3:0] an;
    always #5 clk = ~clk;                               // 100 MHz

    basys3_top #(.DEB_BITS(3), .REFRESH_BITS(3)) dut (
        .clk(clk), .btnC(btnC), .btnU(btnU), .sw(sw), .led(led), .seg(seg), .dp(dp), .an(an),
        .RsRx(1'b1), .RsTx());

    reg [11:0] expl [0:15];
    reg [31:0] scor [0:319];
    integer k, n, errs, t, cyc_d_max, cyc_s_max;
    reg [3:0] lab, ed, es, shown;

    function [3:0] decode(input [6:0] s);               // active-low {g..a} -> digit, 4'hE '-', 4'hF other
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
    task read_left_digit(output [3:0] d);
        read_digit(3, d);
    endtask
    reg [3:0] dh, dt, dn;
    task check_cycles(input integer kk, input integer c, input [80*8-1:0] who);   // digits 2..0 = cycles
        begin
            repeat (60) @(posedge clk);                  // let the sequential BCD converter settle
            read_digit(2, dh); read_digit(1, dt); read_digit(0, dn);
            if (dh * 100 + dt * 10 + dn !== c) begin
                errs = errs + 1; $display("ERROR img%0d %0s cycles shown %0d%0d%0d, expected %0d", kk, who, dh, dt, dn, c);
            end
        end
    endtask

    initial begin
        $readmemh("expect.mem", expl);
        $readmemh("scores.mem", scor);
        errs = 0; cyc_d_max = 0; cyc_s_max = 0;
        repeat (2000) @(posedge clk);                    // power-on reset + weight load (800 rows)
        read_left_digit(shown);
        if (shown !== 4'hE) begin errs = errs + 1; $display("ERROR display before first run shows %h, expected '-'", shown); end
        for (k = 0; k < 16; k = k + 1) begin
            sw[3:0] = k;
            repeat (5) @(posedge clk);
            btnC = 1; repeat (40) @(posedge clk); btnC = 0;   // press (> debounce)
            t = 0;
            while (!(led[11] && !led[12]) && t < 5000) begin @(posedge clk); t = t + 1; end
            if (t >= 5000) begin errs = errs + 1; $display("ERROR img%0d: no result", k); end
            {lab, ed, es} = expl[k];
            if (dut.pred_d !== ed || dut.pred_s !== es) begin
                errs = errs + 1; $display("ERROR img%0d pred dense %0d/%0d 2:4 %0d/%0d (got/exp)", k, dut.pred_d, ed, dut.pred_s, es);
            end
            for (n = 0; n < 10; n = n + 1) begin
                if ($signed(dut.sc_d[n]) + $signed(dut.rom_bd[n]) !== $signed(scor[k*20 + n])) begin
                    errs = errs + 1; $display("ERROR img%0d dense score %0d", k, n); end
                if ($signed(dut.sc_s[n]) + $signed(dut.rom_bs[n]) !== $signed(scor[k*20 + 10 + n])) begin
                    errs = errs + 1; $display("ERROR img%0d 2:4 score %0d", k, n); end
            end
            if (led[14] !== (ed == es)) begin errs = errs + 1; $display("ERROR img%0d LED14 agree", k); end
            sw[15] = 0; repeat (3) @(posedge clk); read_left_digit(shown);
            if (shown !== ed || led[13] !== (ed == lab)) begin errs = errs + 1; $display("ERROR img%0d dense display %0d LED13 %b", k, shown, led[13]); end
            check_cycles(k, dut.d_cyc, "dense");
            sw[15] = 1; repeat (3) @(posedge clk); read_left_digit(shown);
            if (shown !== es || led[13] !== (es == lab)) begin errs = errs + 1; $display("ERROR img%0d 2:4 display %0d LED13 %b", k, shown, led[13]); end
            check_cycles(k, dut.s_cyc, "2:4");
            if (dut.d_cyc > cyc_d_max) cyc_d_max = dut.d_cyc;
            if (dut.s_cyc > cyc_s_max) cyc_s_max = dut.s_cyc;
            $display("img%-2d label %0d | dense pred %0d cycles %0d | 2:4 pred %0d cycles %0d | agree %b correct(2:4) %b",
                     k, lab, dut.pred_d, dut.d_cyc, dut.pred_s, dut.s_cyc, led[14], led[13]);
            sw[15] = 0;
        end
        $display("BOARD_RESULT: images=16 errs=%0d dense_cycles=%0d s24_cycles=%0d", errs, cyc_d_max, cyc_s_max);
        $finish;
    end
endmodule
