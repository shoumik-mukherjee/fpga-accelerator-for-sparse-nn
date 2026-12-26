// board/rtl/basys3_exp.v -- copy of basys3_stagec.v for the job-overlap experiment (branch exp-job-overlap). The only
// difference is the CNN: stagec_top_ov (overlapped core jobs) instead of stagec_top. Same pins, LEDs, display and UART
// protocol, so the ping (version 04) cannot tell the two apart; the cycle counts can.
// Board top (Basys-3, xc7a35tcpg236-1): the WHOLE CNN of both mix20 models on
// chip (rtl_nn/stagec_top_ov.v), fed with pixels. Replaces the Stage A/B datapath (basys3_top.v stays as it was).
// Stand-alone:  SW4..0 stored image 0..19 (board/mem/sc_pix.mem) | BTNC run | BTNU reset
//               SW15 display model: 0 dense, 1 2:4 (decimal point lit) | SW14 display: 0 class, 1 microseconds
// LEDs          LD4..0 image, LD15 = SW15, LD14 both models agree, LD13 displayed prediction correct (stored images),
//               LD12 busy, LD11 result valid, LD10 UART frame arriving, LD9 result from the PC
// USB-UART 115200 8N1, checksum = sum of the bytes after the marker, mod 256
//   PC -> board  ping     : A5 00
//                classify : A5 02 <784 pixels 0..255, row-major 28 x 28> <chk>
//                (A5 01 = the Stage B FC-input frame: consumed, answered with status 02 = unsupported)
//   board -> PC  ping     : 5A 00 'G' 'K' 04 <NCLS> <chk>                                         (7 bytes)
//                result   : 5A <status> <pred_d> <pred_s> <cyc_d:3> <cyc_s:3> <NCLS x score_d:4> <NCLS x score_s:4> <chk>
//                           10 + 8*NCLS + 1 bytes (171 for 20 classes), big-endian, scores signed;
//                           status 00 ok, 01 bad checksum, 02 unsupported command (rest 0)
// Pixels from the UART are buffered and copied into stagec_top_ov only while it is idle.
`default_nettype none

module basys3_exp #(
    parameter DEB_BITS     = 20,
    parameter REFRESH_BITS = 17,
    parameter CLKS_PER_BIT = 868,         // 100 MHz / 115200 baud
    parameter TO_BITS      = 23,          // UART frame timeout: 2^23 x 10 ns = 84 ms
    parameter NCLS         = 20,
    parameter NIMG         = 20
) (
    input  wire        clk,
    input  wire        btnC,
    input  wire        btnU,
    input  wire [15:0] sw,
    output wire [15:0] led,
    output wire [6:0]  seg,
    output wire        dp,
    output wire [3:0]  an,
    input  wire        RsRx,
    output wire        RsTx
);
    localparam RLEN = 10 + 8 * NCLS + 1;

    // ---------------------------------------------------------------- reset + buttons (as Stage A/B)
    reg [3:0] por = 4'hF;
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
    wire run_req = c_db & ~c_db_q;

    // ---------------------------------------------------------------- stored images + labels
    (* rom_style = "block" *) reg [7:0] rom_pix [0:NIMG*784-1];
    reg [7:0] rom_lab [0:31];
    initial begin
        $readmemh("sc_pix.mem", rom_pix);
        $readmemh("labels.mem", rom_lab);
    end
    reg [7:0] ubuf [0:1023];               // pixels of the last good UART frame

    // ---------------------------------------------------------------- the CNN
    reg        px_we, c_run;
    reg [9:0]  px_addr;
    reg [7:0]  px_data;
    reg        sc_model;
    reg [4:0]  sc_idx;
    wire       c_init, c_busy, c_done;
    wire [4:0] pred_d, pred_s;
    wire [19:0] cyc_d, cyc_s;
    wire [31:0] sc_val;
    stagec_top_ov #(.NCLS(NCLS)) u_cnn (.clk(clk), .rst(rst), .px_we(px_we), .px_addr(px_addr), .px_data(px_data),
        .run(c_run), .init_done(c_init), .busy(c_busy), .done(c_done), .pred_d(pred_d), .pred_s(pred_s),
        .cyc_d(cyc_d), .cyc_s(cyc_s), .sc_model(sc_model), .sc_idx(sc_idx), .sc_val(sc_val));

    // ---------------------------------------------------------------- main sequencer
    localparam [2:0] M_INIT = 3'd0, M_IDLE = 3'd1, M_LOAD = 3'd2, M_RUN = 3'd3, M_US = 3'd4;
    reg [2:0]  mst;
    reg [9:0]  i;
    reg [4:0]  img;
    reg        src_u, valid, uart_pend, uart_ack, resp_req, ld_v;
    reg [9:0]  ld_i;
    reg [13:0] pbase;                      // img * 784 (max 19*784 = 14896 < 2^14)
    reg [7:0]  q_rom, q_ubuf;
    reg [19:0] rem_d, rem_s;
    reg [10:0] us_d, us_s;                 // microseconds per inference (cycles / 100), shown on the display
    wire [4:0] sw_img = (sw[4:0] < NIMG) ? sw[4:0] : NIMG - 1;
    wire [13:0] sw_base = ({9'd0, sw_img} << 9) + ({9'd0, sw_img} << 8) + ({9'd0, sw_img} << 4);
    always @(posedge clk) begin
        q_rom  <= rom_pix[pbase + {4'd0, i}];
        q_ubuf <= ubuf[i];
    end
    always @(posedge clk) begin
        if (rst) begin
            mst <= M_INIT; i <= 0; img <= 0; src_u <= 1'b0; valid <= 1'b0; uart_ack <= 1'b0; resp_req <= 1'b0;
            ld_v <= 1'b0; px_we <= 1'b0; c_run <= 1'b0; us_d <= 0; us_s <= 0;
        end else begin
            uart_ack <= 1'b0; resp_req <= 1'b0; c_run <= 1'b0;
            ld_v <= (mst == M_LOAD); ld_i <= i;                                  // registered pixel read
            px_we <= ld_v; px_addr <= ld_i; px_data <= src_u ? q_ubuf : q_rom;
            case (mst)
                M_INIT: if (c_init) mst <= M_IDLE;
                M_IDLE: if (run_req) begin
                            img <= sw_img; pbase <= sw_base; src_u <= 1'b0; i <= 0; valid <= 1'b0; mst <= M_LOAD;
                        end else if (uart_pend) begin
                            src_u <= 1'b1; uart_ack <= 1'b1; i <= 0; valid <= 1'b0; mst <= M_LOAD;
                        end
                M_LOAD: if (i == 10'd783) mst <= M_RUN; else i <= i + 1'b1;
                M_RUN:  if (!ld_v && !px_we && !c_busy && !c_run && i != 0) begin c_run <= 1'b1; i <= 0; end
                        else if (c_done) begin rem_d <= cyc_d; rem_s <= cyc_s; us_d <= 0; us_s <= 0; mst <= M_US; end
                M_US:   begin                                                    // cycles / 100 by subtraction
                            if (rem_d >= 20'd100) begin rem_d <= rem_d - 20'd100; us_d <= us_d + 1'b1; end
                            if (rem_s >= 20'd100) begin rem_s <= rem_s - 20'd100; us_s <= us_s + 1'b1; end
                            if (rem_d < 20'd100 && rem_s < 20'd100) begin valid <= 1'b1; resp_req <= src_u; mst <= M_IDLE; end
                        end
                default: mst <= M_INIT;
            endcase
        end
    end

    // ---------------------------------------------------------------- UART receive + frame parser
    wire       rx_v;
    wire [7:0] rx_d;
    uart_rx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_rx (.clk(clk), .rst(rst), .rx(RsRx), .valid(rx_v), .data(rx_d));
    localparam [1:0] P_IDLE = 2'd0, P_CMD = 2'd1, P_DATA = 2'd2, P_CHK = 2'd3;
    reg [1:0]         pst;
    reg               pcmd;                // 0 = 02 pixel frame, 1 = 01 (unsupported, consumed)
    reg [9:0]         pcnt;
    reg [7:0]         psum;
    reg [TO_BITS-1:0] pto;
    reg               ping_req, err_req, uns_req;
    always @(posedge clk) begin
        ping_req <= 1'b0; err_req <= 1'b0; uns_req <= 1'b0;
        if (rst) begin
            pst <= P_IDLE; pcnt <= 0; psum <= 0; pto <= 0; uart_pend <= 1'b0; pcmd <= 1'b0;
        end else begin
            if (uart_ack) uart_pend <= 1'b0;
            if (pst != P_IDLE && !rx_v) begin pto <= pto + 1'b1; if (&pto) pst <= P_IDLE; end
            if (rx_v) begin
                pto <= 0;
                case (pst)
                    P_IDLE: if (rx_d == 8'hA5) pst <= P_CMD;
                    P_CMD:  begin
                                psum <= rx_d; pcnt <= 0;
                                if (rx_d == 8'h00)      begin ping_req <= 1'b1; pst <= P_IDLE; end
                                else if (rx_d == 8'h02) begin pcmd <= 1'b0; pst <= P_DATA; end
                                else if (rx_d == 8'h01) begin pcmd <= 1'b1; pst <= P_DATA; end
                                else                    pst <= P_IDLE;
                            end
                    P_DATA: begin
                                psum <= psum + rx_d;
                                if (!pcmd && !uart_pend && mst != M_LOAD) ubuf[pcnt] <= rx_d;
                                if (pcnt == (pcmd ? 10'd799 : 10'd783)) pst <= P_CHK; else pcnt <= pcnt + 1'b1;
                            end
                    P_CHK:  begin
                                if (pcmd)             uns_req <= 1'b1;
                                else if (rx_d == psum) uart_pend <= 1'b1;
                                else                  err_req <= 1'b1;
                                pst <= P_IDLE;
                            end
                endcase
            end
        end
    end

    // ---------------------------------------------------------------- UART response transmitter
    localparam [1:0] R_PING = 2'd0, R_RES = 2'd1, R_ERR = 2'd2, R_UNS = 2'd3;
    reg [1:0]  rkind;
    reg [7:0]  k, klast;
    reg [2:0]  tst;
    reg [31:0] tw;
    reg [7:0]  tb, tsum;
    reg        tx_go;
    wire       tx_busy;
    uart_tx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_tx (.clk(clk), .rst(rst), .start(tx_go), .data(tb), .tx(RsTx), .busy(tx_busy));
    wire [7:0] km = k - 8'd10;             // score byte index
    wire [5:0] kw = km[7:2];               // score word 0 .. 2*NCLS-1
    wire [23:0] cd24 = {4'd0, cyc_d}, cs24 = {4'd0, cyc_s};
    always @(posedge clk) begin
        tx_go <= 1'b0;
        if (rst) begin
            tst <= 0; k <= 0; klast <= 0; rkind <= R_PING; tw <= 0; tb <= 0; tsum <= 0; sc_model <= 1'b0; sc_idx <= 0;
        end else case (tst)
            3'd0: begin
                      k <= 0; tsum <= 0;
                      if (resp_req)      begin rkind <= R_RES;  klast <= RLEN - 1; tst <= 3'd1; end
                      else if (err_req)  begin rkind <= R_ERR;  klast <= RLEN - 1; tst <= 3'd1; end
                      else if (uns_req)  begin rkind <= R_UNS;  klast <= RLEN - 1; tst <= 3'd1; end
                      else if (ping_req) begin rkind <= R_PING; klast <= 8'd6;     tst <= 3'd1; end
                  end
            3'd1: begin                                                   // select the score word
                      sc_model <= (kw >= NCLS); sc_idx <= (kw >= NCLS) ? kw - NCLS : kw[4:0]; tst <= 3'd6;
                  end
            3'd6: begin tw <= sc_val; tst <= 3'd2; end                      // registered score read
            3'd2: begin
                      if (k == 0)                 tb <= 8'h5A;
                      else if (k == klast)        tb <= tsum;
                      else if (rkind == R_PING)   tb <= (k == 1) ? 8'h00 : (k == 2) ? 8'h47 : (k == 3) ? 8'h4B :
                                                        (k == 4) ? 8'h04 : NCLS;
                      else if (rkind == R_ERR)    tb <= (k == 1) ? 8'h01 : 8'h00;
                      else if (rkind == R_UNS)    tb <= (k == 1) ? 8'h02 : 8'h00;
                      else case (k)
                          8'd1: tb <= 8'h00;
                          8'd2: tb <= {3'd0, pred_d};
                          8'd3: tb <= {3'd0, pred_s};
                          8'd4: tb <= cd24[23:16];
                          8'd5: tb <= cd24[15:8];
                          8'd6: tb <= cd24[7:0];
                          8'd7: tb <= cs24[23:16];
                          8'd8: tb <= cs24[15:8];
                          8'd9: tb <= cs24[7:0];
                          default: tb <= tw[(3 - km[1:0]) * 8 +: 8];      // big-endian
                      endcase
                      tst <= 3'd3;
                  end
            3'd3: begin tx_go <= 1'b1; tst <= 3'd4; end
            3'd4: if (tx_busy) begin if (k != 0 && k != klast) tsum <= tsum + tb; tst <= 3'd5; end
            3'd5: if (!tx_busy) begin
                      if (k == klast) tst <= 3'd0; else begin k <= k + 1'b1; tst <= 3'd1; end
                  end
            default: tst <= 3'd0;
        endcase
    end

    // ---------------------------------------------------------------- display + LEDs
    wire        sel   = sw[15];
    wire        showt = sw[14];
    wire [4:0]  pred  = sel ? pred_s : pred_d;
    wire [10:0] us    = sel ? us_s : us_d;
    wire [3:0]  th, h, t, o;
    bin2bcd_seq u_bcd (.clk(clk), .bin(us), .th(th), .h(h), .t(t), .o(o));
    reg  [3:0]  ct, co;
    always @(posedge clk) begin ct <= (pred >= 10) ? 4'd1 : 4'd0; co <= (pred >= 10) ? pred - 5'd10 : pred[3:0]; end
    wire [7:0]  lab = rom_lab[img];
    wire [15:0] digits = !valid ? 16'hEEEE :
                         showt  ? {th, h, t, o} :
                                  {(ct == 0) ? 4'hF : ct, co, 4'hF, 4'hF};
    seg7_mux #(.REFRESH_BITS(REFRESH_BITS)) u_seg (
        .clk(clk), .digits(digits), .dp_mask((showt ? 4'b0001 : 4'b0100) & {4{sel & valid}}), .seg(seg), .dp(dp), .an(an));
    assign led[4:0]  = sw_img;
    assign led[8:5]  = 4'd0;
    assign led[9]    = valid & src_u;
    assign led[10]   = (pst != P_IDLE);
    assign led[11]   = valid;
    assign led[12]   = (mst != M_IDLE);
    assign led[13]   = valid & ~src_u & ({3'd0, pred} == lab);
    assign led[14]   = valid & (pred_d == pred_s);
    assign led[15]   = sel;
endmodule

`default_nettype wire
