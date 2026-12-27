// board/tb/tb_edge.v -- stand-alone test of the EDGE Artix 7 board top (board/rtl/edge_phase5.v), driven only through the
// real pins from a 50 MHz clock, with the real MMCM model (unisims). Same checks as tb_board_exp.v and more:
//   1. clock and reset: no reset release before LOCKED, internal clock period 10.000 ns, digits dark until then
//   2. ping at the real bit rate (CLKS_PER_BIT = 868, PC side exactly 115200 baud), bit time measured at the TX pin
//   3. every stored image as a presenter would run it: sw[4:0], centre button, then for both models (sw[15]) the
//      class and the microseconds (sw[14]) DECODED FROM Seven_Seg / digit, left to right, with the decimal point,
//      all 16 LEDs, both predictions, all 40 scores (expect.mem, scores.mem) and the cycle counts 33984 / 26386
//   4. display always: exactly one digit on, segments steady while a digit is on; dashes before the first run
//   5. self-test of the display check: a mirrored digit order and a reversed segment order must be noticed
//   6. a button bounce starts nothing; switch values 20..31 select image 19; sw[13:5] do nothing
//   7. reset button and loss of lock: dashes, weights loaded again, the next run is correct
// Looks inside the design only for scores / predictions / cycles (as tb_board_exp.v) and for the clock / lock / reset check.
// Needs the board/mem*/*.mem files in the simulation directory, unisims_ver and glbl.v.
`timescale 1ns/1ps
module tb_edge;
    localparam NCLS = 20, NIMG = 20, CYC_D = 33984, CYC_S = 26386;
    localparam real BT = 1.0e9 / 115200.0;              // PC side bit time, ns
    reg clk = 0, pb_run = 0, pb_rst = 0, rx = 1;
    reg [15:0] sw = 0;
    wire [15:0] led;
    wire [7:0] Seven_Seg;
    wire [3:0] digit;
    wire txo;
    always #10 clk = ~clk;                              // 50 MHz

    edge_phase5 #(.DEB_BITS(3), .REFRESH_BITS(3)) dut (
        .clk(clk), .pb_run(pb_run), .pb_rst(pb_rst), .sw(sw), .led(led), .Seven_Seg(Seven_Seg), .digit(digit),
        .usb_uart_rxd(rx), .usb_uart_txd(txo));

    reg [23:0] expl [0:NIMG-1];
    reg [31:0] scor [0:NIMG*2*NCLS-1];
    integer errs = 0, k, n, t, cyc_d_max, cyc_s_max;
    reg [7:0]  lab, ed, es;
    reg [15:0] shown;                                   // decoded codes, shown[15:12] = left digit
    reg [3:0]  shown_dp;                                // decimal points, bit 3 = left digit

    task fail(input [80*8-1:0] what);
        begin errs = errs + 1; $display("ERROR at %0.3f ns: %0s", $realtime, what); end
    endtask

    // ---------------------------------------------------------------- clock, lock and reset monitor
    real t_lock = 0.0, t_prev = 0.0, per;
    integer nrel = 0, nper = 0, badper = 0, badrst = 0, baddig = 0, okc = 0;
    always @(posedge dut.mmcm_locked) t_lock = $realtime;
    always @(negedge dut.rst) begin                     // reset released
        nrel = nrel + 1;
        if (dut.mmcm_locked !== 1'b1)          fail("reset released without MMCM lock");
        else if ($realtime - t_lock < 150.0)   fail("reset released too early after MMCM lock");
    end
    always @(posedge dut.clk100) begin
        per = $realtime - t_prev; t_prev = $realtime;
        if (dut.mmcm_locked !== 1'b1 && dut.rst !== 1'b1) badrst = badrst + 1;
        if (dut.rst === 1'b0) begin nper = nper + 1; if (per < 9.9995 || per > 10.0005) badper = badper + 1; end
        if (dut.clk_ok !== 1'b1) okc = 0; else if (okc < 4) okc = okc + 1;
        if (okc == 4 && digit === 4'b0000) baddig = baddig + 1;                // a gap: no digit on
    end
    always @(digit) if ($realtime > 0.0 && digit !== 4'b0000 && digit !== 4'b0001 && digit !== 4'b0010 &&
                        digit !== 4'b0100 && digit !== 4'b1000) baddig = baddig + 1;

    // ---------------------------------------------------------------- display, from the pins only
    function [3:0] decode(input [6:0] s);               // 0 = on, s[0] = A .. s[6] = G; E dash, F blank, B not a digit
        case (~s)
            7'b0111111: decode = 0;  7'b0000110: decode = 1;  7'b1011011: decode = 2;  7'b1001111: decode = 3;
            7'b1100110: decode = 4;  7'b1101101: decode = 5;  7'b1111101: decode = 6;  7'b0000111: decode = 7;
            7'b1111111: decode = 8;  7'b1101111: decode = 9;  7'b1000000: decode = 4'hE;  7'b0000000: decode = 4'hF;
            default: decode = 4'hB;
        endcase
    endfunction
    task read_digit(input integer pos, output [7:0] s); // pins while digit `pos` (0 = left, as on the board) is on
        reg [7:0] s0;
        begin
            if (digit === (4'b0001 << pos)) @(digit);
            while (digit !== (4'b0001 << pos)) @(digit);
            #1 s0 = Seven_Seg;
            #70 s = Seven_Seg;                          // a digit is on for 8 clocks = 80 ns here
            if (digit !== (4'b0001 << pos)) fail("digit went off too early");
            if (s0 !== s)                   fail("segments changed while a digit was on");
        end
    endtask
    task read_display(input mirror);                    // mirror = 1: deliberately wrong order, for the self-test
        integer p;
        reg [7:0] s;
        begin
            for (p = 0; p < 4; p = p + 1) begin
                read_digit(mirror ? 3 - p : p, s);
                shown[(3 - p) * 4 +: 4] = decode(s[6:0]);
                shown_dp[3 - p] = ~s[7];
            end
        end
    endtask
    task check_display(input [15:0] ex, input [3:0] ex_dp, input [40*8-1:0] who);
        begin
            #1000 read_display(0);
            if (shown !== ex || shown_dp !== ex_dp) begin
                errs = errs + 1;
                $display("ERROR img%0d %0s: display %h dp %b, expected %h dp %b", k, who, shown, shown_dp, ex, ex_dp);
            end
        end
    endtask
    function [15:0] class_code(input [7:0] c);
        class_code = {(c >= 10) ? 4'd1 : 4'hF, (c >= 10) ? c[3:0] - 4'd10 : c[3:0], 8'hFF};
    endfunction
    function [15:0] us_code(input integer u);
        reg [3:0] a, b, c, d;
        begin a = u / 1000; b = (u / 100) % 10; c = (u / 10) % 10; d = u % 10; us_code = {a, b, c, d}; end
    endfunction
    task check_led(input [15:0] ex, input [40*8-1:0] who);
        if (led !== ex) begin errs = errs + 1; $display("ERROR img%0d %0s: LEDs %b, expected %b", k, who, led, ex); end
    endtask

    // ---------------------------------------------------------------- one run of stored image kk with the button
    task run_image(input integer kk);
        begin
            sw[15] = 0; sw[14] = 0; sw[4:0] = kk;
            sw[13:5] = kk[0] ? 9'h1FF : 9'h000;                    // unused switches: must not matter
            #100 pb_run = 1; #400;
            if (led[12] !== 1'b1 || led[11] !== 1'b0) fail("LEDs busy / valid after the run button");
            pb_run = 0; t = 0;
            while (!(led[11] === 1'b1 && led[12] === 1'b0) && t < 100000) begin @(posedge clk); t = t + 1; end
            if (t >= 100000) fail("no result");
            {lab, ed, es} = expl[kk];
            if (dut.pred_d !== ed || dut.pred_s !== es) begin
                errs = errs + 1; $display("ERROR img%0d pred dense %0d/%0d 2:4 %0d/%0d (got/exp)", kk, dut.pred_d, ed, dut.pred_s, es);
            end
            for (n = 0; n < NCLS; n = n + 1) begin
                if (dut.u_cnn.sc_d[n] !== scor[kk*2*NCLS + n])        begin errs = errs + 1; $display("ERROR img%0d dense score %0d", kk, n); end
                if (dut.u_cnn.sc_s[n] !== scor[kk*2*NCLS + NCLS + n]) begin errs = errs + 1; $display("ERROR img%0d 2:4 score %0d", kk, n); end
            end
            if (dut.cyc_d !== CYC_D || dut.cyc_s !== CYC_S) begin
                errs = errs + 1; $display("ERROR img%0d cycles %0d/%0d, expected %0d/%0d", kk, dut.cyc_d, dut.cyc_s, CYC_D, CYC_S);
            end
            if (dut.cyc_d > cyc_d_max) cyc_d_max = dut.cyc_d;
            if (dut.cyc_s > cyc_s_max) cyc_s_max = dut.cyc_s;
            // {sw15, agree, correct, busy, valid, frame, from PC, 0000, image}
            check_display(class_code(ed), 4'b0000, "dense class");
            check_led({1'b0, ed == es, ed == lab, 4'b0100, 4'b0000, kk[4:0]}, "dense");
            sw[14] = 1; check_display(us_code(CYC_D / 100), 4'b0000, "dense microseconds");
            sw[15] = 1; check_display(us_code(CYC_S / 100), 4'b0001, "2:4 microseconds");
            sw[14] = 0; check_display(class_code(es), 4'b0100, "2:4 class");
            check_led({1'b1, ed == es, es == lab, 4'b0100, 4'b0000, kk[4:0]}, "2:4");
        end
    endtask

    // ---------------------------------------------------------------- UART, PC side at 115200 baud
    reg [7:0] rb [0:6];
    reg [7:0] sum;
    real t0, t1, t2;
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
            @(negedge txo); #(BT / 2.0);
            for (j = 0; j < 8; j = j + 1) begin #(BT); d[j] = txo; end
            #(BT);
            if (txo !== 1'b1) fail("bad stop bit from board");
        end
    endtask
    task ping_real_rate;
        integer j;
        reg [7:0] d;
        begin
            fork
                begin send(8'hA5); send(8'h00); end
                for (j = 0; j < 7; j = j + 1) begin recv(d); rb[j] = d; end
                begin                                    // 5A, LSB first: start + d0 low, d1 high, d2 low
                    @(negedge txo) t0 = $realtime;
                    @(posedge txo) t1 = $realtime;
                    @(negedge txo) t2 = $realtime;
                end
            join
            sum = rb[1] + rb[2] + rb[3] + rb[4] + rb[5];
            if (rb[0] !== 8'h5A || rb[1] !== 8'h00 || rb[2] !== 8'h47 || rb[3] !== 8'h4B || rb[4] !== 8'h04 ||
                rb[5] !== NCLS || rb[6] !== sum) begin
                errs = errs + 1;
                $display("ERROR ping reply %h %h %h %h %h %h %h", rb[0], rb[1], rb[2], rb[3], rb[4], rb[5], rb[6]);
            end
            if (t1 - t0 < 17359.5 || t1 - t0 > 17360.5 || t2 - t1 < 8679.5 || t2 - t1 > 8680.5) begin
                errs = errs + 1; $display("ERROR TX bit time: 2 bits %0.3f ns, 1 bit %0.3f ns", t1 - t0, t2 - t1);
            end
            $display("ping at 115200 baud: %h %h %h %h %h %h %h, bit time at the TX pin %0.3f ns",
                     rb[0], rb[1], rb[2], rb[3], rb[4], rb[5], rb[6], t2 - t1);
        end
    endtask

    initial begin
        $readmemh("expect.mem", expl);
        $readmemh("scores.mem", scor);
        cyc_d_max = 0; cyc_s_max = 0; k = 0;

        // 1. before lock: reset held, digits dark; then lock, release, weight load
        #1;
        while (dut.mmcm_locked !== 1'b1) begin
            if (dut.rst !== 1'b1)      fail("reset not held before MMCM lock");
            if (digit !== 4'b0000)     fail("a digit is on before MMCM lock");
            @(posedge clk); #1;
        end
        if (nrel != 0) fail("reset was released before MMCM lock");
        $display("MMCM locked at %0.3f ns", t_lock);
        while (dut.rst !== 1'b0) @(posedge clk);
        $display("reset released %0.3f ns or less after lock", $realtime - t_lock);
        #200;
        check_led(16'h1000, "loading weights");
        #25000;                                          // 1362 weight rows
        check_led(16'h0000, "idle");
        check_display(16'hEEEE, 4'b0000, "before the first run");
        sw[15:14] = 2'b11;
        check_display(16'hEEEE, 4'b0000, "before the first run, 2:4 microseconds");
        sw = 16'd31; #100 check_led(16'd19, "switches 31 = image 19");
        sw = 16'd0;
        pb_run = 1; #40 pb_run = 0; #400;                // bounce: 4 clocks, shorter than the debounce time
        check_led(16'h0000, "after a button bounce");

        // 2. the real UART bit rate
        ping_real_rate;

        // 3. all stored images
        for (k = 0; k < NIMG; k = k + 1) begin
            run_image(k);
            $display("img%-2d label %2d | dense pred %2d cycles %0d | 2:4 pred %2d cycles %0d | agree %b | display %h",
                     k, lab, dut.pred_d, dut.cyc_d, dut.pred_s, dut.cyc_s, led[14], shown);
        end

        // 5. the display check itself: "19" with the digits read in the wrong order, segments read in the wrong order
        k = 19; read_display(1);
        if (shown === class_code(8'd19)) fail("self-test: mirrored digit order not noticed");
        else $display("display self-test: mirrored order reads %h instead of %h, noticed OK", shown, class_code(8'd19));
        read_digit(0, sum);
        if (decode({sum[0], sum[1], sum[2], sum[3], sum[4], sum[5], sum[6]}) === 4'd1) fail("self-test: segment order not noticed");

        // 7. reset button, then loss of lock: results gone, weights loaded again, next run correct
        k = 7; sw[4:0] = 5'd7;
        pb_rst = 1; #400;
        if (dut.rst !== 1'b1) fail("reset button does not reset");
        check_display(16'hEEEE, 4'b0000, "reset button pressed");
        pb_rst = 0; #400;
        check_led(16'h9007, "loading weights after the reset button");
        #25000;
        check_led(16'h8007, "idle after the reset button");
        check_display(16'hEEEE, 4'b0000, "after the reset button");
        run_image(7);
        k = 13;
        @(posedge clk); #3 force dut.mmcm_locked = 1'b0;
        #1 if (dut.rst !== 1'b1) fail("loss of lock does not reset at once");
        #200 if (digit !== 4'b0000) fail("a digit is on without lock");
        #300 release dut.mmcm_locked;
        #100 if (dut.rst !== 1'b1) fail("reset released too early after the lock came back");
        #25000;
        check_display(16'hEEEE, 4'b0000, "after loss of lock");
        run_image(13);

        if (nrel != 3)   begin errs = errs + 1; $display("ERROR %0d reset releases, expected 3", nrel); end
        if (badrst != 0) begin errs = errs + 1; $display("ERROR %0d clocks without lock and without reset", badrst); end
        if (baddig != 0) begin errs = errs + 1; $display("ERROR %0d times not exactly one digit on", baddig); end
        if (badper != 0 || nper < 1000) begin errs = errs + 1; $display("ERROR %0d of %0d clock periods are not 10.000 ns", badper, nper); end
        else $display("internal clock: %0d periods, all 10.000 ns", nper);
        $display("EDGE_RESULT: images=%0d errs=%0d dense_cycles=%0d s24_cycles=%0d", NIMG, errs, cyc_d_max, cyc_s_max);
        $finish;
    end
    initial begin #60_000_000; $display("ERROR timeout"); $display("EDGE_RESULT: images=0 errs=999 dense_cycles=0 s24_cycles=0"); $finish; end
endmodule
