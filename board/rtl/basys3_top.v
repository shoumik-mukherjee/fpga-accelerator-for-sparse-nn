// board/rtl/basys3_top.v -- Phase 3, Step 7: live MNIST demo on the Basys-3 (xc7a35tcpg236-1)
// Stage A: 16 stored images, switches + button + 7-segment. Stage B: the same run requested over USB-UART
// by the dashboard (drawn digit), answer sent back. One bitstream does both.
//
// Two accelerators on one chip, both classify the SAME test image with the FC layer (400 -> 10):
//   dense core : accel_top   (GATE_EN=0, ADDR_W=10) running the UNPRUNED INT8 network  ("standard")
//   2:4 core   : accel24_top (GATE_EN=0, ADDR_W=9)  running the 2:4-pruned INT8 network ("ours")
// 10 neurons on 8 lanes = 2 passes per core. pred = argmax_n(acc_n + bias_n), first maximum wins
// (identical to numpy argmax in python/cnn_24.py --board, which also writes the ROM files below).
//
// Controls  SW3..SW0 image 0..15 | BTNC run | SW15 display 0 = dense, 1 = 2:4 | BTNU reset
// Display   digit 3 = predicted digit, digits 2..0 = clock cycles the displayed core needed (both passes)
//           "----" until the first run
// LEDs      LD3..0 = selected image, LD15 = SW15, LD14 = both cores agree, LD13 = displayed prediction
//           is correct (= true label), LD12 = busy, LD11 = result valid
// Display digits come from bin2bcd_seq (no long combinational divider in the display path).
// UART (115200 8N1, Basys-3 USB-serial)                                   checksum = sum of bytes after the marker, mod 256
//   PC -> board  ping     : A5 00
//                classify : A5 01 <400 B dense-model FC inputs> <400 B 2:4-model FC inputs> <chk>   (inputs 0..127)
//   board -> PC  ping     : 5A 00 'G' 'K' 02 <chk>                                           (6 bytes)
//                result   : 5A <status> <pred_d> <pred_s> <cyc_d:2> <cyc_s:2> <10 x score_d:4> <10 x score_s:4> <chk>
//                           89 bytes, big-endian, score = acc + bias (signed). status 00 ok, 01 bad checksum (rest 0)
//   A frame interrupted for > ~84 ms is dropped. A classify request waits if the board is busy.
// LEDs (Stage B): LD10 = UART frame being received, LD9 = shown result came from the PC (LD13 then off:
//   a drawn digit has no stored label).
// ROM files (board/mem, from python/cnn_24.py --board): wd w24 idx24 actd acts biasd biass labels
`default_nettype none

module basys3_top #(
    parameter DEB_BITS     = 20,          // button debounce: 2^20 x 10 ns = 10.5 ms
    parameter REFRESH_BITS = 17,          // 7-segment: one digit every 2^17 x 10 ns = 1.3 ms
    parameter CLKS_PER_BIT = 868,         // 100 MHz / 115200 baud
    parameter TO_BITS      = 23           // UART frame timeout: 2^23 x 10 ns = 84 ms
) (
    input  wire        clk,               // 100 MHz
    input  wire        btnC,
    input  wire        btnU,
    input  wire [15:0] sw,
    output wire [15:0] led,
    output wire [6:0]  seg,               // {g,f,e,d,c,b,a}, active low
    output wire        dp,
    output wire [3:0]  an,                // active low
    input  wire        RsRx,              // UART from the PC (USB-serial)
    output wire        RsTx               // UART to the PC
);
    localparam LEN = 400, BEATS = 200;

    // ------------------------------------------------------------------ reset + buttons
    reg [3:0] por = 4'hF;                 // power-on reset, 15 cycles
    always @(posedge clk) if (por != 0) por <= por - 1'b1;
    reg [2:0] u_s = 0, c_s = 0;
    always @(posedge clk) begin u_s <= {u_s[1:0], btnU}; c_s <= {c_s[1:0], btnC}; end
    reg [DEB_BITS-1:0] u_cnt = 0, c_cnt = 0;
    reg u_db = 0, c_db = 0, c_db_q = 0;
    always @(posedge clk) begin
        if (u_s[2] == u_db) u_cnt <= 0; else begin u_cnt <= u_cnt + 1'b1; if (&u_cnt) u_db <= u_s[2]; end
        if (c_s[2] == c_db) c_cnt <= 0; else begin c_cnt <= c_cnt + 1'b1; if (&c_cnt) c_db <= c_s[2]; end
        c_db_q <= c_db;
    end
    wire rst     = (por != 0) | u_db;
    wire run_req = c_db & ~c_db_q;        // rising edge of the debounced centre button

    // ------------------------------------------------------------------ ROMs
    (* rom_style = "block" *) reg [63:0] rom_wd  [0:799];
    (* rom_style = "block" *) reg [63:0] rom_w24 [0:399];
    (* rom_style = "block" *) reg [15:0] rom_idx [0:399];
    (* rom_style = "block" *) reg [7:0]  rom_actd[0:8191];
    (* rom_style = "block" *) reg [7:0]  rom_acts[0:8191];
    reg [31:0] rom_bd [0:15];
    reg [31:0] rom_bs [0:15];
    reg [3:0]  rom_lab[0:15];
    initial begin
        $readmemh("wd.mem", rom_wd);
        $readmemh("w24.mem", rom_w24);
        $readmemh("idx24.mem", rom_idx);
        $readmemh("actd.mem", rom_actd);
        $readmemh("acts.mem", rom_acts);
        $readmemh("biasd.mem", rom_bd);
        $readmemh("biass.mem", rom_bs);
        $readmemh("labels.mem", rom_lab);
    end

    // ------------------------------------------------------------------ main sequencer
    localparam [2:0] M_INIT = 3'd0, M_IDLE = 3'd1, M_LOAD = 3'd2, M_RUN = 3'd3, M_ARG = 3'd4;
    reg [2:0]  mst;
    reg [9:0]  i;                         // ROM row counter
    reg [3:0]  img;
    reg        cores_go;                  // 1-cycle start for both core sequencers
    wire       d_fin, s_fin;
    reg        valid;
    reg        uart_pend, uart_ack, resp_req;

    // ROM reads (1-cycle latency); the write happens one cycle later with the registered row number
    reg [63:0] q_wd, q_w24;
    reg [15:0] q_idx;
    reg [7:0]  qr_actd, qr_acts, qu_actd, qu_acts;
    reg        src_u;                     // 1 = activations from the UART buffers (drawn digit)
    reg  [7:0] ubuf_d [0:511];            // UART buffers, written by the frame parser below
    reg  [7:0] ubuf_s [0:511];
    always @(posedge clk) begin
        q_wd    <= rom_wd[i];
        q_w24   <= rom_w24[i[8:0]];
        q_idx   <= rom_idx[i[8:0]];
        qr_actd <= rom_actd[{img, i[8:0]}];
        qr_acts <= rom_acts[{img, i[8:0]}];
    end
    always @(posedge clk) qu_actd <= ubuf_d[i[8:0]];
    always @(posedge clk) qu_acts <= ubuf_s[i[8:0]];
    wire [7:0] q_actd = src_u ? qu_actd : qr_actd;
    wire [7:0] q_acts = src_u ? qu_acts : qr_acts;
    reg       wr_init, wr_act;
    reg [9:0] wr_i;
    always @(posedge clk) begin
        if (rst) begin wr_init <= 1'b0; wr_act <= 1'b0; wr_i <= 0; end
        else begin
            wr_init <= (mst == M_INIT);
            wr_act  <= (mst == M_LOAD);
            wr_i    <= i;
        end
    end

    always @(posedge clk) begin
        if (rst) begin
            mst <= M_INIT; i <= 0; img <= 0; cores_go <= 1'b0; valid <= 1'b0; src_u <= 1'b0;
            uart_ack <= 1'b0; resp_req <= 1'b0;
        end else begin
            cores_go <= 1'b0; uart_ack <= 1'b0; resp_req <= 1'b0;
            case (mst)
                M_INIT: if (i == 799) begin i <= 0; mst <= M_IDLE; end else i <= i + 1'b1;
                M_IDLE: if (run_req) begin
                            img <= sw[3:0]; src_u <= 1'b0; i <= 0; valid <= 1'b0; mst <= M_LOAD;
                        end else if (uart_pend) begin
                            src_u <= 1'b1; uart_ack <= 1'b1; i <= 0; valid <= 1'b0; mst <= M_LOAD;
                        end
                M_LOAD: if (i == LEN - 1) begin i <= 0; mst <= M_RUN; cores_go <= 1'b1; end
                        else i <= i + 1'b1;
                M_RUN:  if (!cores_go && d_fin && s_fin) begin i <= 0; mst <= M_ARG; end
                M_ARG:  if (i == 11) begin valid <= 1'b1; mst <= M_IDLE; resp_req <= src_u; end
                        else i <= i + 1'b1;
                default: mst <= M_INIT;
            endcase
        end
    end

    // ------------------------------------------------------------------ dense core
    reg        d_go, d_pass;
    reg [9:0]  d_cyc;
    reg [1:0]  d_st;                       // 0 idle, 1 pass running, 2 finished
    wire       d_done;
    wire [255:0] d_acc;
    accel_top #(.N_PE(8), .ADDR_W(10), .GATE_EN(0)) u_dense (
        .clk(clk), .rst(rst), .go(d_go),
        .base_w(d_pass ? 10'd400 : 10'd0), .base_d(10'd0), .length(11'd400),
        .busy(), .done(d_done),
        .ld_we(wr_init | wr_act), .ld_addr_w(wr_i), .ld_addr_d(wr_i),
        .ld_data_w(q_wd), .ld_data_d({8{q_actd}}),
        .acc_flat(d_acc), .skip_flat());

    // ------------------------------------------------------------------ 2:4 core
    reg        s_go, s_pass;
    reg [9:0]  s_cyc;
    reg [1:0]  s_st;
    wire       s_done;
    wire [255:0] s_acc;
    accel24_top #(.N_PE(8), .ADDR_W(9), .GATE_EN(0)) u_s24 (
        .clk(clk), .rst(rst), .go(s_go),
        .base_w(s_pass ? 9'd200 : 9'd0), .base_g(9'd0), .length(10'd200),
        .busy(), .done(s_done),
        .ld_we_w(wr_init & (wr_i < 400)), .ld_addr_w(wr_i[8:0]), .ld_data_w(q_w24), .ld_data_idx(q_idx),
        .ld_we_a(wr_act), .ld_addr_a(wr_i), .ld_data_a({8{q_acts}}),
        .acc_flat(s_acc), .skip_flat());

    // per-core pass sequencer: pass 0 -> neurons 0..7, pass 1 -> neurons 8,9; cycles from first go to last done
    reg signed [31:0] sc_d [0:15];
    reg signed [31:0] sc_s [0:15];
    integer n;
    always @(posedge clk) begin
        if (rst) begin
            d_st <= 0; d_go <= 0; d_pass <= 0; d_cyc <= 0;
            s_st <= 0; s_go <= 0; s_pass <= 0; s_cyc <= 0;
        end else begin
            d_go <= 1'b0; s_go <= 1'b0;
            if (cores_go) begin
                d_st <= 1; d_pass <= 0; d_go <= 1'b1; d_cyc <= 0;
                s_st <= 1; s_pass <= 0; s_go <= 1'b1; s_cyc <= 0;
            end else begin
                if (d_st == 1) begin
                    d_cyc <= d_cyc + 1'b1;
                    if (d_done) begin
                        if (!d_pass) begin
                            for (n = 0; n < 8; n = n + 1) sc_d[n] <= d_acc[n*32 +: 32];
                            d_pass <= 1'b1; d_go <= 1'b1;
                        end else begin
                            sc_d[8] <= d_acc[31:0]; sc_d[9] <= d_acc[63:32];
                            d_st <= 2;
                        end
                    end
                end
                if (s_st == 1) begin
                    s_cyc <= s_cyc + 1'b1;
                    if (s_done) begin
                        if (!s_pass) begin
                            for (n = 0; n < 8; n = n + 1) sc_s[n] <= s_acc[n*32 +: 32];
                            s_pass <= 1'b1; s_go <= 1'b1;
                        end else begin
                            sc_s[8] <= s_acc[31:0]; sc_s[9] <= s_acc[63:32];
                            s_st <= 2;
                        end
                    end
                end
            end
        end
    end
    assign d_fin = (d_st == 2);
    assign s_fin = (s_st == 2);

    // ------------------------------------------------------------------ argmax (2-stage pipeline, both cores)
    // stage 1 (i = 0..9): v = score[i] + bias[i] registered; stage 2: compare with the best so far.
    // Split in two so neither the 10:1 score select + 32-bit add nor the compare sits in one long path
    // (the first build's slowest path was select -> add -> compare -> best_s enable, 9.1 ns).
    reg signed [31:0] best_d, best_s, v_d, v_s;
    reg signed [31:0] fs_d [0:15];         // final scores (acc + bias), sent to the PC
    reg signed [31:0] fs_s [0:15];
    reg [3:0] arg_d, arg_s, pred_d, pred_s, vi;
    reg       vv;
    always @(posedge clk) begin
        if (rst) begin
            pred_d <= 0; pred_s <= 0; arg_d <= 0; arg_s <= 0; best_d <= 0; best_s <= 0;
            v_d <= 0; v_s <= 0; vi <= 0; vv <= 1'b0;
        end else begin
            vv <= (mst == M_ARG) && (i < 10);
            vi <= i[3:0];
            v_d <= sc_d[i[3:0]] + $signed(rom_bd[i[3:0]]);
            v_s <= sc_s[i[3:0]] + $signed(rom_bs[i[3:0]]);
            if (vv) begin
                fs_d[vi] <= v_d; fs_s[vi] <= v_s;
                if (vi == 0 || v_d > best_d) begin best_d <= v_d; arg_d <= vi; end
                if (vi == 0 || v_s > best_s) begin best_s <= v_s; arg_s <= vi; end
            end
            if (mst == M_ARG && i == 11) begin pred_d <= arg_d; pred_s <= arg_s; end
        end
    end

    // ------------------------------------------------------------------ UART: receive + frame parser
    wire       rx_v;
    wire [7:0] rx_d;
    uart_rx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_rx (.clk(clk), .rst(rst), .rx(RsRx), .valid(rx_v), .data(rx_d));

    localparam [1:0] P_IDLE = 2'd0, P_CMD = 2'd1, P_DATA = 2'd2, P_CHK = 2'd3;
    reg [1:0]         pst;
    reg [9:0]         pcnt;
    reg [7:0]         psum;
    reg [TO_BITS-1:0] pto;
    reg               ping_req, err_req;
    always @(posedge clk) begin
        ping_req <= 1'b0; err_req <= 1'b0;
        if (rst) begin
            pst <= P_IDLE; pcnt <= 0; psum <= 0; pto <= 0; uart_pend <= 1'b0;
        end else begin
            if (uart_ack) uart_pend <= 1'b0;
            if (pst != P_IDLE && !rx_v) begin
                pto <= pto + 1'b1;
                if (&pto) pst <= P_IDLE;                               // abandoned frame
            end
            if (rx_v) begin
                pto <= 0;
                case (pst)
                    P_IDLE: if (rx_d == 8'hA5) pst <= P_CMD;
                    P_CMD:  begin
                                psum <= rx_d; pcnt <= 0;
                                if (rx_d == 8'h00)      begin ping_req <= 1'b1; pst <= P_IDLE; end
                                else if (rx_d == 8'h01) pst <= P_DATA;
                                else                    pst <= P_IDLE;
                            end
                    P_DATA: begin
                                psum <= psum + rx_d;
                                if (pcnt < LEN) ubuf_d[pcnt[8:0]] <= rx_d;
                                else            ubuf_s[pcnt[8:0] - 9'd400] <= rx_d;
                                if (pcnt == 2*LEN - 1) pst <= P_CHK; else pcnt <= pcnt + 1'b1;
                            end
                    P_CHK:  begin
                                if (rx_d == psum) uart_pend <= 1'b1; else err_req <= 1'b1;
                                pst <= P_IDLE;
                            end
                endcase
            end
        end
    end

    // ------------------------------------------------------------------ UART: response transmitter
    // byte k of the reply is built over two registered steps (word select, then byte select) so no
    // long mux/add path is created; the UART needs 8.7 us per byte anyway.
    localparam [1:0] R_PING = 2'd0, R_RES = 2'd1, R_ERR = 2'd2;
    reg [1:0]  rkind;
    reg [6:0]  k, klast;
    reg [2:0]  tst;                        // 0 idle, 1 word, 2 byte, 3 send, 4 wait busy, 5 wait done
    reg [31:0] tw;
    reg [7:0]  tb, tsum;
    reg        tx_go;
    wire       tx_busy;
    uart_tx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_tx (.clk(clk), .rst(rst), .start(tx_go), .data(tb), .tx(RsTx), .busy(tx_busy));
    wire [6:0] km = k - 7'd8;              // score byte index
    wire [4:0] kw = km[6:2];               // 0..19: score word
    always @(posedge clk) begin
        tx_go <= 1'b0;
        if (rst) begin
            tst <= 0; k <= 0; klast <= 0; rkind <= R_PING; tw <= 0; tb <= 0; tsum <= 0;
        end else case (tst)
            3'd0: begin
                      k <= 0; tsum <= 0;
                      if (resp_req)      begin rkind <= R_RES;  klast <= 7'd88; tst <= 3'd1; end
                      else if (err_req)  begin rkind <= R_ERR;  klast <= 7'd88; tst <= 3'd1; end
                      else if (ping_req) begin rkind <= R_PING; klast <= 7'd5;  tst <= 3'd1; end
                  end
            3'd1: begin                                            // select the 32-bit word for byte k
                      if (kw < 10) tw <= fs_d[kw[3:0]]; else tw <= fs_s[kw[3:0] - 4'd10];
                      tst <= 3'd2;
                  end
            3'd2: begin                                            // select byte k
                      if (k == 0)                          tb <= 8'h5A;
                      else if (k == klast)                 tb <= tsum;
                      else if (rkind == R_PING)            tb <= (k == 1) ? 8'h00 : (k == 2) ? 8'h47 : (k == 3) ? 8'h4B : 8'h02;
                      else if (rkind == R_ERR)             tb <= (k == 1) ? 8'h01 : 8'h00;
                      else case (k)
                          7'd1: tb <= 8'h00;
                          7'd2: tb <= {4'd0, pred_d};
                          7'd3: tb <= {4'd0, pred_s};
                          7'd4: tb <= {6'd0, d_cyc[9:8]};
                          7'd5: tb <= d_cyc[7:0];
                          7'd6: tb <= {6'd0, s_cyc[9:8]};
                          7'd7: tb <= s_cyc[7:0];
                          default: tb <= tw[(3 - km[1:0]) * 8 +: 8];       // big-endian
                      endcase
                      tst <= 3'd3;
                  end
            3'd3: begin tx_go <= 1'b1; tst <= 3'd4; end
            3'd4: if (tx_busy) begin
                      if (k != 0 && k != klast) tsum <= tsum + tb;
                      tst <= 3'd5;
                  end
            3'd5: if (!tx_busy) begin
                      if (k == klast) tst <= 3'd0;
                      else begin k <= k + 1'b1; tst <= 3'd1; end
                  end
            default: tst <= 3'd0;
        endcase
    end

    // ------------------------------------------------------------------ display + LEDs
    wire       sel   = sw[15];
    wire [3:0] pred  = sel ? pred_s : pred_d;
    wire [9:0] cyc   = sel ? s_cyc  : d_cyc;
    wire [3:0] h, t, o;                    // decimal digits of cyc (sequential converter, ~20-cycle update)
    bin2bcd_seq u_bcd (.clk(clk), .bin(cyc), .h(h), .t(t), .o(o));
    wire [3:0] lab   = rom_lab[img];
    // digit code 0..9, 4'hE = '-', 4'hF = blank
    wire [15:0] digits = valid ? {pred, h, t, o} : 16'hEEEE;
    seg7_mux #(.REFRESH_BITS(REFRESH_BITS)) u_seg (
        .clk(clk), .digits(digits), .dp_mask(4'b1000 & {4{sel & valid}}), .seg(seg), .dp(dp), .an(an));

    assign led[3:0]  = sw[3:0];
    assign led[8:4]  = 5'd0;
    assign led[9]    = valid & src_u;
    assign led[10]   = (pst != P_IDLE);
    assign led[11]   = valid;
    assign led[12]   = (mst != M_IDLE);
    assign led[13]   = valid & ~src_u & (pred == lab);
    assign led[14]   = valid & (pred_d == pred_s);
    assign led[15]   = sel;

endmodule

`default_nettype wire
