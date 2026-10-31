// board/rtl/basys3_top.v -- Phase 3, Step 7, Stage A: live MNIST demo on the Basys-3 (xc7a35tcpg236-1)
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
// ROM files (board/mem, from python/cnn_24.py --board): wd w24 idx24 actd acts biasd biass labels
`default_nettype none

module basys3_top #(
    parameter DEB_BITS     = 20,          // button debounce: 2^20 x 10 ns = 10.5 ms
    parameter REFRESH_BITS = 17           // 7-segment: one digit every 2^17 x 10 ns = 1.3 ms
) (
    input  wire        clk,               // 100 MHz
    input  wire        btnC,
    input  wire        btnU,
    input  wire [15:0] sw,
    output wire [15:0] led,
    output wire [6:0]  seg,               // {g,f,e,d,c,b,a}, active low
    output wire        dp,
    output wire [3:0]  an                 // active low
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
    reg [3:0]  an_n;                      // argmax index
    reg        valid;

    // ROM reads (1-cycle latency); the write happens one cycle later with the registered row number
    reg [63:0] q_wd, q_w24;
    reg [15:0] q_idx;
    reg [7:0]  q_actd, q_acts;
    always @(posedge clk) begin
        q_wd   <= rom_wd[i];
        q_w24  <= rom_w24[i[8:0]];
        q_idx  <= rom_idx[i[8:0]];
        q_actd <= rom_actd[{img, i[8:0]}];
        q_acts <= rom_acts[{img, i[8:0]}];
    end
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
            mst <= M_INIT; i <= 0; img <= 0; cores_go <= 1'b0; valid <= 1'b0;
        end else begin
            cores_go <= 1'b0;
            case (mst)
                M_INIT: if (i == 799) begin i <= 0; mst <= M_IDLE; end else i <= i + 1'b1;
                M_IDLE: if (run_req) begin img <= sw[3:0]; i <= 0; valid <= 1'b0; mst <= M_LOAD; end
                M_LOAD: if (i == LEN - 1) begin i <= 0; mst <= M_RUN; cores_go <= 1'b1; end
                        else i <= i + 1'b1;
                M_RUN:  if (!cores_go && d_fin && s_fin) begin i <= 0; mst <= M_ARG; end
                M_ARG:  if (i == 11) begin valid <= 1'b1; mst <= M_IDLE; end else i <= i + 1'b1;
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
                if (vi == 0 || v_d > best_d) begin best_d <= v_d; arg_d <= vi; end
                if (vi == 0 || v_s > best_s) begin best_s <= v_s; arg_s <= vi; end
            end
            if (mst == M_ARG && i == 11) begin pred_d <= arg_d; pred_s <= arg_s; end
        end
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
    assign led[10:4] = 7'd0;
    assign led[11]   = valid;
    assign led[12]   = (mst != M_IDLE);
    assign led[13]   = valid & (pred == lab);
    assign led[14]   = valid & (pred_d == pred_s);
    assign led[15]   = sel;

endmodule

`default_nettype wire
