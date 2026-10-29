// Copyright 1986-2022 Xilinx, Inc. All Rights Reserved.
// Copyright 2022-2026 Advanced Micro Devices, Inc. All Rights Reserved.
// --------------------------------------------------------------------------------
// Tool Version: Vivado v.2026.1 (win64) Build 6511674 Tue Jun 16 11:02:23 MDT 2026
// Date        : Tue Oct 27 23:46:06 2026
// Host        : LAPTOP-VM089JVN running 64-bit major release  (build 9200)
// Command     : write_verilog -force -mode funcsim vivado_out/netlist_gated.v
// Design      : accel_top
// Purpose     : This verilog netlist is a functional simulation representation of the design and should not be modified
//               or synthesized. This netlist cannot be used for SDF annotated simulation.
// Device      : xc7a35tcpg236-1
// --------------------------------------------------------------------------------
`timescale 1 ps / 1 ps

module accel_ctrl
   (busy,
    E,
    busy_r_reg,
    \len_r_reg[10]_0 ,
    rd_en_r_reg,
    Q,
    done,
    pe_clear,
    rd_en_r_reg_0,
    rst_0,
    \bw_r_reg[9]_0 ,
    \bd_r_reg[9]_0 ,
    go,
    rd_en_r_reg_1,
    busy_r_reg_0,
    rd_en,
    \FSM_sequential_state_reg[0]_0 ,
    rst,
    last_r,
    clk,
    length,
    base_w,
    base_d);
  output busy;
  output [0:0]E;
  output [0:0]busy_r_reg;
  output \len_r_reg[10]_0 ;
  output rd_en_r_reg;
  output [10:0]Q;
  output done;
  output pe_clear;
  output rd_en_r_reg_0;
  output rst_0;
  output [9:0]\bw_r_reg[9]_0 ;
  output [9:0]\bd_r_reg[9]_0 ;
  input go;
  input rd_en_r_reg_1;
  input busy_r_reg_0;
  input rd_en;
  input \FSM_sequential_state_reg[0]_0 ;
  input rst;
  input last_r;
  input clk;
  input [10:0]length;
  input [9:0]base_w;
  input [9:0]base_d;

  wire [0:0]E;
  wire \FSM_sequential_state[0]_i_1_n_0 ;
  wire \FSM_sequential_state[0]_i_2_n_0 ;
  wire \FSM_sequential_state[1]_i_1_n_0 ;
  wire \FSM_sequential_state[2]_i_1_n_0 ;
  wire \FSM_sequential_state_reg[0]_0 ;
  wire [10:0]Q;
  wire [9:0]base_d;
  wire [9:0]base_w;
  wire [9:0]\bd_r_reg[9]_0 ;
  wire busy;
  wire [0:0]busy_r_reg;
  wire busy_r_reg_0;
  wire [0:0]bw_r;
  wire [9:0]\bw_r_reg[9]_0 ;
  wire clk;
  wire done;
  wire done_r_i_4_n_0;
  wire done_r_i_5_n_0;
  wire [3:0]drain_cnt;
  wire \drain_cnt[3]_i_1_n_0 ;
  wire [3:0]drain_cnt_0;
  wire go;
  wire last_r;
  wire \len_r_reg[10]_0 ;
  wire [10:0]length;
  wire pe_clear;
  wire rd_en;
  wire rd_en_r_reg;
  wire rd_en_r_reg_0;
  wire rd_en_r_reg_1;
  wire rst;
  wire rst_0;
  wire [2:0]state;

  LUT6 #(
    .INIT(64'hF00500FCF005F0FC)) 
    \FSM_sequential_state[0]_i_1 
       (.I0(\FSM_sequential_state[0]_i_2_n_0 ),
        .I1(go),
        .I2(state[1]),
        .I3(state[0]),
        .I4(state[2]),
        .I5(\FSM_sequential_state_reg[0]_0 ),
        .O(\FSM_sequential_state[0]_i_1_n_0 ));
  LUT3 #(
    .INIT(8'hFE)) 
    \FSM_sequential_state[0]_i_2 
       (.I0(drain_cnt[2]),
        .I1(drain_cnt[1]),
        .I2(drain_cnt[3]),
        .O(\FSM_sequential_state[0]_i_2_n_0 ));
  (* SOFT_HLUTNM = "soft_lutpair4" *) 
  LUT4 #(
    .INIT(16'hA6AE)) 
    \FSM_sequential_state[1]_i_1 
       (.I0(state[1]),
        .I1(state[0]),
        .I2(state[2]),
        .I3(\FSM_sequential_state_reg[0]_0 ),
        .O(\FSM_sequential_state[1]_i_1_n_0 ));
  (* SOFT_HLUTNM = "soft_lutpair4" *) 
  LUT4 #(
    .INIT(16'hB8B0)) 
    \FSM_sequential_state[2]_i_1 
       (.I0(state[1]),
        .I1(state[0]),
        .I2(state[2]),
        .I3(\FSM_sequential_state_reg[0]_0 ),
        .O(\FSM_sequential_state[2]_i_1_n_0 ));
  (* FSM_ENCODED_STATES = "S_IDLE:000,S_CLEAR:001,S_KICK:010,S_RUN:011,S_DRAIN:100,S_DONE:101," *) 
  FDRE \FSM_sequential_state_reg[0] 
       (.C(clk),
        .CE(1'b1),
        .D(\FSM_sequential_state[0]_i_1_n_0 ),
        .Q(state[0]),
        .R(rst));
  (* FSM_ENCODED_STATES = "S_IDLE:000,S_CLEAR:001,S_KICK:010,S_RUN:011,S_DRAIN:100,S_DONE:101," *) 
  FDRE \FSM_sequential_state_reg[1] 
       (.C(clk),
        .CE(1'b1),
        .D(\FSM_sequential_state[1]_i_1_n_0 ),
        .Q(state[1]),
        .R(rst));
  (* FSM_ENCODED_STATES = "S_IDLE:000,S_CLEAR:001,S_KICK:010,S_RUN:011,S_DRAIN:100,S_DONE:101," *) 
  FDRE \FSM_sequential_state_reg[2] 
       (.C(clk),
        .CE(1'b1),
        .D(\FSM_sequential_state[2]_i_1_n_0 ),
        .Q(state[2]),
        .R(rst));
  (* SOFT_HLUTNM = "soft_lutpair3" *) 
  LUT2 #(
    .INIT(4'h8)) 
    \addr_w_r[9]_i_1 
       (.I0(busy_r_reg),
        .I1(rd_en_r_reg_1),
        .O(E));
  FDRE \bd_r_reg[0] 
       (.C(clk),
        .CE(bw_r),
        .D(base_d[0]),
        .Q(\bd_r_reg[9]_0 [0]),
        .R(rst));
  FDRE \bd_r_reg[1] 
       (.C(clk),
        .CE(bw_r),
        .D(base_d[1]),
        .Q(\bd_r_reg[9]_0 [1]),
        .R(rst));
  FDRE \bd_r_reg[2] 
       (.C(clk),
        .CE(bw_r),
        .D(base_d[2]),
        .Q(\bd_r_reg[9]_0 [2]),
        .R(rst));
  FDRE \bd_r_reg[3] 
       (.C(clk),
        .CE(bw_r),
        .D(base_d[3]),
        .Q(\bd_r_reg[9]_0 [3]),
        .R(rst));
  FDRE \bd_r_reg[4] 
       (.C(clk),
        .CE(bw_r),
        .D(base_d[4]),
        .Q(\bd_r_reg[9]_0 [4]),
        .R(rst));
  FDRE \bd_r_reg[5] 
       (.C(clk),
        .CE(bw_r),
        .D(base_d[5]),
        .Q(\bd_r_reg[9]_0 [5]),
        .R(rst));
  FDRE \bd_r_reg[6] 
       (.C(clk),
        .CE(bw_r),
        .D(base_d[6]),
        .Q(\bd_r_reg[9]_0 [6]),
        .R(rst));
  FDRE \bd_r_reg[7] 
       (.C(clk),
        .CE(bw_r),
        .D(base_d[7]),
        .Q(\bd_r_reg[9]_0 [7]),
        .R(rst));
  FDRE \bd_r_reg[8] 
       (.C(clk),
        .CE(bw_r),
        .D(base_d[8]),
        .Q(\bd_r_reg[9]_0 [8]),
        .R(rst));
  FDRE \bd_r_reg[9] 
       (.C(clk),
        .CE(bw_r),
        .D(base_d[9]),
        .Q(\bd_r_reg[9]_0 [9]),
        .R(rst));
  (* SOFT_HLUTNM = "soft_lutpair0" *) 
  LUT3 #(
    .INIT(8'hFE)) 
    busy_INST_0
       (.I0(state[0]),
        .I1(state[2]),
        .I2(state[1]),
        .O(busy));
  LUT5 #(
    .INIT(32'h10551010)) 
    busy_r_i_1
       (.I0(rst),
        .I1(rd_en_r_reg),
        .I2(\len_r_reg[10]_0 ),
        .I3(last_r),
        .I4(busy_r_reg_0),
        .O(rst_0));
  FDRE \bw_r_reg[0] 
       (.C(clk),
        .CE(bw_r),
        .D(base_w[0]),
        .Q(\bw_r_reg[9]_0 [0]),
        .R(rst));
  FDRE \bw_r_reg[1] 
       (.C(clk),
        .CE(bw_r),
        .D(base_w[1]),
        .Q(\bw_r_reg[9]_0 [1]),
        .R(rst));
  FDRE \bw_r_reg[2] 
       (.C(clk),
        .CE(bw_r),
        .D(base_w[2]),
        .Q(\bw_r_reg[9]_0 [2]),
        .R(rst));
  FDRE \bw_r_reg[3] 
       (.C(clk),
        .CE(bw_r),
        .D(base_w[3]),
        .Q(\bw_r_reg[9]_0 [3]),
        .R(rst));
  FDRE \bw_r_reg[4] 
       (.C(clk),
        .CE(bw_r),
        .D(base_w[4]),
        .Q(\bw_r_reg[9]_0 [4]),
        .R(rst));
  FDRE \bw_r_reg[5] 
       (.C(clk),
        .CE(bw_r),
        .D(base_w[5]),
        .Q(\bw_r_reg[9]_0 [5]),
        .R(rst));
  FDRE \bw_r_reg[6] 
       (.C(clk),
        .CE(bw_r),
        .D(base_w[6]),
        .Q(\bw_r_reg[9]_0 [6]),
        .R(rst));
  FDRE \bw_r_reg[7] 
       (.C(clk),
        .CE(bw_r),
        .D(base_w[7]),
        .Q(\bw_r_reg[9]_0 [7]),
        .R(rst));
  FDRE \bw_r_reg[8] 
       (.C(clk),
        .CE(bw_r),
        .D(base_w[8]),
        .Q(\bw_r_reg[9]_0 [8]),
        .R(rst));
  FDRE \bw_r_reg[9] 
       (.C(clk),
        .CE(bw_r),
        .D(base_w[9]),
        .Q(\bw_r_reg[9]_0 [9]),
        .R(rst));
  (* SOFT_HLUTNM = "soft_lutpair5" *) 
  LUT3 #(
    .INIT(8'h04)) 
    clr_q_i_1
       (.I0(state[2]),
        .I1(state[0]),
        .I2(state[1]),
        .O(pe_clear));
  (* SOFT_HLUTNM = "soft_lutpair5" *) 
  LUT3 #(
    .INIT(8'h40)) 
    done_INST_0
       (.I0(state[1]),
        .I1(state[2]),
        .I2(state[0]),
        .O(done));
  (* SOFT_HLUTNM = "soft_lutpair0" *) 
  LUT5 #(
    .INIT(32'hFFFFFEFF)) 
    done_r_i_2
       (.I0(rd_en),
        .I1(state[2]),
        .I2(state[0]),
        .I3(state[1]),
        .I4(busy_r_reg_0),
        .O(rd_en_r_reg));
  LUT5 #(
    .INIT(32'hFFFFFFFE)) 
    done_r_i_3
       (.I0(Q[10]),
        .I1(Q[9]),
        .I2(Q[0]),
        .I3(done_r_i_4_n_0),
        .I4(done_r_i_5_n_0),
        .O(\len_r_reg[10]_0 ));
  LUT4 #(
    .INIT(16'hFFFE)) 
    done_r_i_4
       (.I0(Q[6]),
        .I1(Q[5]),
        .I2(Q[8]),
        .I3(Q[7]),
        .O(done_r_i_4_n_0));
  LUT4 #(
    .INIT(16'hFFFE)) 
    done_r_i_5
       (.I0(Q[2]),
        .I1(Q[1]),
        .I2(Q[4]),
        .I3(Q[3]),
        .O(done_r_i_5_n_0));
  (* SOFT_HLUTNM = "soft_lutpair2" *) 
  LUT3 #(
    .INIT(8'h1F)) 
    \drain_cnt[0]_i_1 
       (.I0(drain_cnt[0]),
        .I1(state[1]),
        .I2(state[2]),
        .O(drain_cnt_0[0]));
  (* SOFT_HLUTNM = "soft_lutpair2" *) 
  LUT4 #(
    .INIT(16'h7557)) 
    \drain_cnt[1]_i_1 
       (.I0(state[2]),
        .I1(state[1]),
        .I2(drain_cnt[0]),
        .I3(drain_cnt[1]),
        .O(drain_cnt_0[1]));
  (* SOFT_HLUTNM = "soft_lutpair1" *) 
  LUT4 #(
    .INIT(16'h4441)) 
    \drain_cnt[2]_i_1 
       (.I0(state[1]),
        .I1(drain_cnt[2]),
        .I2(drain_cnt[1]),
        .I3(drain_cnt[0]),
        .O(drain_cnt_0[2]));
  LUT5 #(
    .INIT(32'h00A00C00)) 
    \drain_cnt[3]_i_1 
       (.I0(\FSM_sequential_state_reg[0]_0 ),
        .I1(\FSM_sequential_state[0]_i_2_n_0 ),
        .I2(state[1]),
        .I3(state[2]),
        .I4(state[0]),
        .O(\drain_cnt[3]_i_1_n_0 ));
  (* SOFT_HLUTNM = "soft_lutpair1" *) 
  LUT5 #(
    .INIT(32'h00F000E1)) 
    \drain_cnt[3]_i_2 
       (.I0(drain_cnt[2]),
        .I1(drain_cnt[1]),
        .I2(drain_cnt[3]),
        .I3(state[1]),
        .I4(drain_cnt[0]),
        .O(drain_cnt_0[3]));
  FDRE \drain_cnt_reg[0] 
       (.C(clk),
        .CE(\drain_cnt[3]_i_1_n_0 ),
        .D(drain_cnt_0[0]),
        .Q(drain_cnt[0]),
        .R(rst));
  FDRE \drain_cnt_reg[1] 
       (.C(clk),
        .CE(\drain_cnt[3]_i_1_n_0 ),
        .D(drain_cnt_0[1]),
        .Q(drain_cnt[1]),
        .R(rst));
  FDRE \drain_cnt_reg[2] 
       (.C(clk),
        .CE(\drain_cnt[3]_i_1_n_0 ),
        .D(drain_cnt_0[2]),
        .Q(drain_cnt[2]),
        .R(rst));
  FDRE \drain_cnt_reg[3] 
       (.C(clk),
        .CE(\drain_cnt[3]_i_1_n_0 ),
        .D(drain_cnt_0[3]),
        .Q(drain_cnt[3]),
        .R(rst));
  LUT4 #(
    .INIT(16'h0004)) 
    \len_r[10]_i_1 
       (.I0(state[1]),
        .I1(go),
        .I2(state[0]),
        .I3(state[2]),
        .O(bw_r));
  FDRE \len_r_reg[0] 
       (.C(clk),
        .CE(bw_r),
        .D(length[0]),
        .Q(Q[0]),
        .R(rst));
  FDRE \len_r_reg[10] 
       (.C(clk),
        .CE(bw_r),
        .D(length[10]),
        .Q(Q[10]),
        .R(rst));
  FDRE \len_r_reg[1] 
       (.C(clk),
        .CE(bw_r),
        .D(length[1]),
        .Q(Q[1]),
        .R(rst));
  FDRE \len_r_reg[2] 
       (.C(clk),
        .CE(bw_r),
        .D(length[2]),
        .Q(Q[2]),
        .R(rst));
  FDRE \len_r_reg[3] 
       (.C(clk),
        .CE(bw_r),
        .D(length[3]),
        .Q(Q[3]),
        .R(rst));
  FDRE \len_r_reg[4] 
       (.C(clk),
        .CE(bw_r),
        .D(length[4]),
        .Q(Q[4]),
        .R(rst));
  FDRE \len_r_reg[5] 
       (.C(clk),
        .CE(bw_r),
        .D(length[5]),
        .Q(Q[5]),
        .R(rst));
  FDRE \len_r_reg[6] 
       (.C(clk),
        .CE(bw_r),
        .D(length[6]),
        .Q(Q[6]),
        .R(rst));
  FDRE \len_r_reg[7] 
       (.C(clk),
        .CE(bw_r),
        .D(length[7]),
        .Q(Q[7]),
        .R(rst));
  FDRE \len_r_reg[8] 
       (.C(clk),
        .CE(bw_r),
        .D(length[8]),
        .Q(Q[8]),
        .R(rst));
  FDRE \len_r_reg[9] 
       (.C(clk),
        .CE(bw_r),
        .D(length[9]),
        .Q(Q[9]),
        .R(rst));
  (* SOFT_HLUTNM = "soft_lutpair3" *) 
  LUT4 #(
    .INIT(16'hF545)) 
    rd_en_r_i_1
       (.I0(rd_en_r_reg),
        .I1(\len_r_reg[10]_0 ),
        .I2(rd_en_r_reg_1),
        .I3(rd_en),
        .O(rd_en_r_reg_0));
  LUT6 #(
    .INIT(64'hFFFFFFFF00040000)) 
    \rem_r[10]_i_1 
       (.I0(busy_r_reg_0),
        .I1(state[1]),
        .I2(state[0]),
        .I3(state[2]),
        .I4(\len_r_reg[10]_0 ),
        .I5(rd_en),
        .O(busy_r_reg));
endmodule

(* ADDR_W = "10" *) (* DATA_W = "64" *) (* GATE_EN = "1" *) 
(* N_PE = "8" *) 
(* NotValidForBitStream *)
module accel_top
   (clk,
    rst,
    go,
    base_w,
    base_d,
    length,
    busy,
    done,
    ld_we,
    ld_addr_w,
    ld_addr_d,
    ld_data_w,
    ld_data_d,
    acc_flat,
    skip_flat);
  input clk;
  input rst;
  input go;
  input [9:0]base_w;
  input [9:0]base_d;
  input [10:0]length;
  output busy;
  output done;
  input ld_we;
  input [9:0]ld_addr_w;
  input [9:0]ld_addr_d;
  input [63:0]ld_data_w;
  input [63:0]ld_data_d;
  output [255:0]acc_flat;
  output [255:0]skip_flat;

  wire [255:0]acc_flat;
  wire addr_w_r0;
  wire [9:0]base_d;
  wire [9:0]base_w;
  wire [9:0]bd_r;
  wire busy;
  wire [9:0]bw_r;
  wire clk;
  wire done;
  wire \g_pe[0].u_mac/ld ;
  wire \g_pe[0].u_mac/zero_in ;
  wire \g_pe[1].u_mac/ld ;
  wire \g_pe[1].u_mac/zero_in ;
  wire \g_pe[2].u_mac/ld ;
  wire \g_pe[2].u_mac/zero_in ;
  wire \g_pe[3].u_mac/ld ;
  wire \g_pe[3].u_mac/zero_in ;
  wire \g_pe[4].u_mac/ld ;
  wire \g_pe[4].u_mac/zero_in ;
  wire \g_pe[5].u_mac/ld ;
  wire \g_pe[5].u_mac/zero_in ;
  wire \g_pe[6].u_mac/ld ;
  wire \g_pe[6].u_mac/zero_in ;
  wire \g_pe[7].u_mac/ld ;
  wire \g_pe[7].u_mac/zero_in ;
  wire go;
  wire last_r;
  wire [9:0]ld_addr_d;
  wire [9:0]ld_addr_w;
  wire [63:0]ld_data_d;
  wire [63:0]ld_data_w;
  wire ld_we;
  wire [10:0]len_r;
  wire [10:0]length;
  wire pe_clear;
  wire pe_valid;
  wire [9:0]rd_addr_d;
  wire [9:0]rd_addr_w;
  wire [63:0]rd_data_d;
  wire [63:0]rd_data_w;
  wire rd_en;
  wire rst;
  wire s_done;
  wire [255:0]skip_flat;
  wire u_bram_d_n_0;
  wire u_bram_d_n_65;
  wire u_bram_d_n_66;
  wire u_bram_d_n_67;
  wire u_bram_d_n_68;
  wire u_bram_d_n_69;
  wire u_bram_d_n_70;
  wire u_bram_d_n_71;
  wire u_bram_d_n_72;
  wire u_bram_d_n_73;
  wire u_bram_d_n_74;
  wire u_bram_d_n_75;
  wire u_bram_d_n_76;
  wire u_bram_d_n_77;
  wire u_bram_d_n_78;
  wire u_bram_d_n_79;
  wire u_ctrl_n_18;
  wire u_ctrl_n_19;
  wire u_ctrl_n_2;
  wire u_ctrl_n_3;
  wire u_ctrl_n_4;
  wire u_stream_n_3;
  wire u_stream_n_4;

  simple_dp_bram u_bram_d
       (.Q(rd_addr_d),
        .clk(clk),
        .ld_addr_d(ld_addr_d),
        .ld_data_d(ld_data_d),
        .ld_we(ld_we),
        .mem_reg_0_0(u_bram_d_n_0),
        .mem_reg_0_1(u_bram_d_n_65),
        .mem_reg_0_2(u_bram_d_n_66),
        .mem_reg_0_3(u_bram_d_n_67),
        .mem_reg_0_4(u_bram_d_n_68),
        .mem_reg_0_5(u_bram_d_n_72),
        .mem_reg_0_6(u_bram_d_n_73),
        .mem_reg_0_7(u_bram_d_n_74),
        .mem_reg_0_8(u_bram_d_n_75),
        .mem_reg_1_0(u_bram_d_n_69),
        .mem_reg_1_1(u_bram_d_n_70),
        .mem_reg_1_2(u_bram_d_n_71),
        .mem_reg_1_3(u_bram_d_n_76),
        .mem_reg_1_4(u_bram_d_n_77),
        .mem_reg_1_5(u_bram_d_n_78),
        .mem_reg_1_6(u_bram_d_n_79),
        .rd_en(rd_en),
        .rdata(rd_data_d));
  simple_dp_bram_0 u_bram_w
       (.Q(rd_addr_w),
        .acc_reg(u_bram_d_n_72),
        .acc_reg_0(u_bram_d_n_0),
        .acc_reg_1(u_bram_d_n_73),
        .acc_reg_10(u_bram_d_n_69),
        .acc_reg_11(u_bram_d_n_78),
        .acc_reg_12(u_bram_d_n_70),
        .acc_reg_13(u_bram_d_n_79),
        .acc_reg_14(u_bram_d_n_71),
        .acc_reg_2(u_bram_d_n_65),
        .acc_reg_3(u_bram_d_n_74),
        .acc_reg_4(u_bram_d_n_66),
        .acc_reg_5(u_bram_d_n_75),
        .acc_reg_6(u_bram_d_n_67),
        .acc_reg_7(u_bram_d_n_76),
        .acc_reg_8(u_bram_d_n_68),
        .acc_reg_9(u_bram_d_n_77),
        .clk(clk),
        .ld(\g_pe[0].u_mac/ld ),
        .ld_0(\g_pe[1].u_mac/ld ),
        .ld_10(\g_pe[6].u_mac/ld ),
        .ld_12(\g_pe[7].u_mac/ld ),
        .ld_2(\g_pe[2].u_mac/ld ),
        .ld_4(\g_pe[3].u_mac/ld ),
        .ld_6(\g_pe[4].u_mac/ld ),
        .ld_8(\g_pe[5].u_mac/ld ),
        .ld_addr_w(ld_addr_w),
        .ld_data_w(ld_data_w),
        .ld_we(ld_we),
        .pe_valid(pe_valid),
        .rd_en(rd_en),
        .rdata(rd_data_w),
        .zero_in(\g_pe[0].u_mac/zero_in ),
        .zero_in_1(\g_pe[1].u_mac/zero_in ),
        .zero_in_11(\g_pe[6].u_mac/zero_in ),
        .zero_in_13(\g_pe[7].u_mac/zero_in ),
        .zero_in_3(\g_pe[2].u_mac/zero_in ),
        .zero_in_5(\g_pe[3].u_mac/zero_in ),
        .zero_in_7(\g_pe[4].u_mac/zero_in ),
        .zero_in_9(\g_pe[5].u_mac/zero_in ),
        .zero_q_reg({rd_data_d[63:62],rd_data_d[55:54],rd_data_d[47:46],rd_data_d[39:38],rd_data_d[31:30],rd_data_d[23:22],rd_data_d[15:14],rd_data_d[7:6]}));
  accel_ctrl u_ctrl
       (.E(addr_w_r0),
        .\FSM_sequential_state_reg[0]_0 (s_done),
        .Q(len_r),
        .base_d(base_d),
        .base_w(base_w),
        .\bd_r_reg[9]_0 (bd_r),
        .busy(busy),
        .busy_r_reg(u_ctrl_n_2),
        .busy_r_reg_0(u_stream_n_3),
        .\bw_r_reg[9]_0 (bw_r),
        .clk(clk),
        .done(done),
        .go(go),
        .last_r(last_r),
        .\len_r_reg[10]_0 (u_ctrl_n_3),
        .length(length),
        .pe_clear(pe_clear),
        .rd_en(rd_en),
        .rd_en_r_reg(u_ctrl_n_4),
        .rd_en_r_reg_0(u_ctrl_n_18),
        .rd_en_r_reg_1(u_stream_n_4),
        .rst(rst),
        .rst_0(u_ctrl_n_19));
  pe_array u_pe
       (.acc_flat(acc_flat),
        .acc_reg(rd_data_w),
        .clk(clk),
        .ld(\g_pe[0].u_mac/ld ),
        .ld_0(\g_pe[1].u_mac/ld ),
        .ld_1(\g_pe[2].u_mac/ld ),
        .ld_2(\g_pe[3].u_mac/ld ),
        .ld_3(\g_pe[4].u_mac/ld ),
        .ld_4(\g_pe[5].u_mac/ld ),
        .ld_5(\g_pe[6].u_mac/ld ),
        .ld_6(\g_pe[7].u_mac/ld ),
        .pe_clear(pe_clear),
        .pe_valid(pe_valid),
        .rdata(rd_data_d),
        .rst(rst),
        .skip_flat(skip_flat),
        .zero_in(\g_pe[0].u_mac/zero_in ),
        .zero_in_10(\g_pe[4].u_mac/zero_in ),
        .zero_in_11(\g_pe[5].u_mac/zero_in ),
        .zero_in_12(\g_pe[6].u_mac/zero_in ),
        .zero_in_13(\g_pe[7].u_mac/zero_in ),
        .zero_in_7(\g_pe[1].u_mac/zero_in ),
        .zero_in_8(\g_pe[2].u_mac/zero_in ),
        .zero_in_9(\g_pe[3].u_mac/zero_in ));
  stream_rd_ctrl u_stream
       (.E(u_ctrl_n_2),
        .Q(len_r),
        .\addr_d_r_reg[9]_0 (rd_addr_d),
        .\addr_d_r_reg[9]_1 (bd_r),
        .\addr_w_r_reg[9]_0 (rd_addr_w),
        .\addr_w_r_reg[9]_1 (bw_r),
        .\addr_w_r_reg[9]_2 (addr_w_r0),
        .busy_r_reg_0(u_stream_n_3),
        .busy_r_reg_1(u_ctrl_n_19),
        .clk(clk),
        .done_r_reg_0(s_done),
        .done_r_reg_1(u_ctrl_n_4),
        .done_r_reg_2(u_ctrl_n_3),
        .last_r(last_r),
        .pe_valid(pe_valid),
        .rd_en(rd_en),
        .rd_en_r_reg_0(u_ctrl_n_18),
        .\rem_r_reg[0]_0 (u_stream_n_4),
        .rst(rst));
endmodule

module pe_array
   (acc_flat,
    skip_flat,
    rst,
    zero_in,
    clk,
    pe_valid,
    pe_clear,
    ld,
    rdata,
    acc_reg,
    ld_0,
    ld_1,
    ld_2,
    ld_3,
    ld_4,
    ld_5,
    ld_6,
    zero_in_7,
    zero_in_8,
    zero_in_9,
    zero_in_10,
    zero_in_11,
    zero_in_12,
    zero_in_13);
  output [255:0]acc_flat;
  output [255:0]skip_flat;
  input rst;
  input zero_in;
  input clk;
  input pe_valid;
  input pe_clear;
  input ld;
  input [63:0]rdata;
  input [63:0]acc_reg;
  input ld_0;
  input ld_1;
  input ld_2;
  input ld_3;
  input ld_4;
  input ld_5;
  input ld_6;
  input zero_in_7;
  input zero_in_8;
  input zero_in_9;
  input zero_in_10;
  input zero_in_11;
  input zero_in_12;
  input zero_in_13;

  wire RSTP;
  wire [255:0]acc_flat;
  wire [63:0]acc_reg;
  wire ce0;
  wire ce0_1;
  wire ce0_11;
  wire ce0_3;
  wire ce0_5;
  wire ce0_7;
  wire ce0_9;
  wire clk;
  wire ld;
  wire ld_0;
  wire ld_1;
  wire ld_2;
  wire ld_3;
  wire ld_4;
  wire ld_5;
  wire ld_6;
  wire pe_clear;
  wire pe_valid;
  wire [63:0]rdata;
  wire rst;
  wire skip10;
  wire skip10_0;
  wire skip10_10;
  wire skip10_2;
  wire skip10_4;
  wire skip10_6;
  wire skip10_8;
  wire [255:0]skip_flat;
  wire zero_in;
  wire zero_in_10;
  wire zero_in_11;
  wire zero_in_12;
  wire zero_in_13;
  wire zero_in_7;
  wire zero_in_8;
  wire zero_in_9;
  wire zero_q;
  wire zero_q_12;
  wire zero_q_13;
  wire zero_q_14;
  wire zero_q_15;
  wire zero_q_16;
  wire zero_q_17;

  sparse_mac \g_pe[0].u_mac 
       (.RSTP(RSTP),
        .acc_flat(acc_flat[31:0]),
        .acc_reg_0(acc_reg[7:0]),
        .ce0(ce0_11),
        .ce0_0(ce0_9),
        .ce0_10(ce0),
        .ce0_2(ce0_7),
        .ce0_4(ce0_5),
        .ce0_6(ce0_3),
        .ce0_8(ce0_1),
        .clk(clk),
        .ld(ld),
        .pe_clear(pe_clear),
        .pe_valid(pe_valid),
        .rdata(rdata[7:0]),
        .rst(rst),
        .skip10(skip10_10),
        .skip10_1(skip10_8),
        .skip10_11(skip10),
        .skip10_3(skip10_6),
        .skip10_5(skip10_4),
        .skip10_7(skip10_2),
        .skip10_9(skip10_0),
        .skip_flat(skip_flat[31:0]),
        .zero_in(zero_in),
        .zero_q(zero_q),
        .zero_q_12(zero_q_12),
        .zero_q_13(zero_q_13),
        .zero_q_14(zero_q_14),
        .zero_q_15(zero_q_15),
        .zero_q_16(zero_q_16),
        .zero_q_17(zero_q_17));
  sparse_mac_1 \g_pe[1].u_mac 
       (.RSTP(RSTP),
        .acc_flat(acc_flat[63:32]),
        .acc_reg_0(acc_reg[15:8]),
        .ce0(ce0_11),
        .clk(clk),
        .ld_0(ld_0),
        .rdata(rdata[15:8]),
        .rst(rst),
        .skip10(skip10_10),
        .skip_flat(skip_flat[63:32]),
        .zero_in_7(zero_in_7),
        .zero_q(zero_q));
  sparse_mac_2 \g_pe[2].u_mac 
       (.RSTP(RSTP),
        .acc_flat(acc_flat[95:64]),
        .acc_reg_0(acc_reg[23:16]),
        .ce0(ce0_9),
        .clk(clk),
        .ld_1(ld_1),
        .rdata(rdata[23:16]),
        .rst(rst),
        .skip10(skip10_8),
        .skip_flat(skip_flat[95:64]),
        .zero_in_8(zero_in_8),
        .zero_q(zero_q_12));
  sparse_mac_3 \g_pe[3].u_mac 
       (.RSTP(RSTP),
        .acc_flat(acc_flat[127:96]),
        .acc_reg_0(acc_reg[31:24]),
        .ce0(ce0_7),
        .clk(clk),
        .ld_2(ld_2),
        .rdata(rdata[31:24]),
        .rst(rst),
        .skip10(skip10_6),
        .skip_flat(skip_flat[127:96]),
        .zero_in_9(zero_in_9),
        .zero_q(zero_q_13));
  sparse_mac_4 \g_pe[4].u_mac 
       (.RSTP(RSTP),
        .acc_flat(acc_flat[159:128]),
        .acc_reg_0(acc_reg[39:32]),
        .ce0(ce0_5),
        .clk(clk),
        .ld_3(ld_3),
        .rdata(rdata[39:32]),
        .rst(rst),
        .skip10(skip10_4),
        .skip_flat(skip_flat[159:128]),
        .zero_in_10(zero_in_10),
        .zero_q(zero_q_14));
  sparse_mac_5 \g_pe[5].u_mac 
       (.RSTP(RSTP),
        .acc_flat(acc_flat[191:160]),
        .acc_reg_0(acc_reg[47:40]),
        .ce0(ce0_3),
        .clk(clk),
        .ld_4(ld_4),
        .rdata(rdata[47:40]),
        .rst(rst),
        .skip10(skip10_2),
        .skip_flat(skip_flat[191:160]),
        .zero_in_11(zero_in_11),
        .zero_q(zero_q_15));
  sparse_mac_6 \g_pe[6].u_mac 
       (.RSTP(RSTP),
        .acc_flat(acc_flat[223:192]),
        .acc_reg_0(acc_reg[55:48]),
        .ce0(ce0_1),
        .clk(clk),
        .ld_5(ld_5),
        .rdata(rdata[55:48]),
        .rst(rst),
        .skip10(skip10_0),
        .skip_flat(skip_flat[223:192]),
        .zero_in_12(zero_in_12),
        .zero_q(zero_q_16));
  sparse_mac_7 \g_pe[7].u_mac 
       (.RSTP(RSTP),
        .acc_flat(acc_flat[255:224]),
        .acc_reg_0(acc_reg[63:56]),
        .ce0(ce0),
        .clk(clk),
        .ld_6(ld_6),
        .rdata(rdata[63:56]),
        .rst(rst),
        .skip10(skip10),
        .skip_flat(skip_flat[255:224]),
        .zero_in_13(zero_in_13),
        .zero_q(zero_q_17));
endmodule

module simple_dp_bram
   (mem_reg_0_0,
    rdata,
    mem_reg_0_1,
    mem_reg_0_2,
    mem_reg_0_3,
    mem_reg_0_4,
    mem_reg_1_0,
    mem_reg_1_1,
    mem_reg_1_2,
    mem_reg_0_5,
    mem_reg_0_6,
    mem_reg_0_7,
    mem_reg_0_8,
    mem_reg_1_3,
    mem_reg_1_4,
    mem_reg_1_5,
    mem_reg_1_6,
    clk,
    ld_we,
    rd_en,
    ld_addr_d,
    Q,
    ld_data_d);
  output mem_reg_0_0;
  output [63:0]rdata;
  output mem_reg_0_1;
  output mem_reg_0_2;
  output mem_reg_0_3;
  output mem_reg_0_4;
  output mem_reg_1_0;
  output mem_reg_1_1;
  output mem_reg_1_2;
  output mem_reg_0_5;
  output mem_reg_0_6;
  output mem_reg_0_7;
  output mem_reg_0_8;
  output mem_reg_1_3;
  output mem_reg_1_4;
  output mem_reg_1_5;
  output mem_reg_1_6;
  input clk;
  input ld_we;
  input rd_en;
  input [9:0]ld_addr_d;
  input [9:0]Q;
  input [63:0]ld_data_d;

  wire [9:0]Q;
  wire clk;
  wire [9:0]ld_addr_d;
  wire [63:0]ld_data_d;
  wire ld_we;
  wire mem_reg_0_0;
  wire mem_reg_0_1;
  wire mem_reg_0_2;
  wire mem_reg_0_3;
  wire mem_reg_0_4;
  wire mem_reg_0_5;
  wire mem_reg_0_6;
  wire mem_reg_0_7;
  wire mem_reg_0_8;
  wire mem_reg_1_0;
  wire mem_reg_1_1;
  wire mem_reg_1_2;
  wire mem_reg_1_3;
  wire mem_reg_1_4;
  wire mem_reg_1_5;
  wire mem_reg_1_6;
  wire rd_en;
  wire [63:0]rdata;
  wire NLW_mem_reg_0_CASCADEOUTA_UNCONNECTED;
  wire NLW_mem_reg_0_CASCADEOUTB_UNCONNECTED;
  wire NLW_mem_reg_0_DBITERR_UNCONNECTED;
  wire NLW_mem_reg_0_INJECTDBITERR_UNCONNECTED;
  wire NLW_mem_reg_0_INJECTSBITERR_UNCONNECTED;
  wire NLW_mem_reg_0_SBITERR_UNCONNECTED;
  wire [31:0]NLW_mem_reg_0_DOADO_UNCONNECTED;
  wire [3:0]NLW_mem_reg_0_DOPADOP_UNCONNECTED;
  wire [7:0]NLW_mem_reg_0_ECCPARITY_UNCONNECTED;
  wire [8:0]NLW_mem_reg_0_RDADDRECC_UNCONNECTED;
  wire NLW_mem_reg_1_CASCADEOUTA_UNCONNECTED;
  wire NLW_mem_reg_1_CASCADEOUTB_UNCONNECTED;
  wire NLW_mem_reg_1_DBITERR_UNCONNECTED;
  wire NLW_mem_reg_1_INJECTDBITERR_UNCONNECTED;
  wire NLW_mem_reg_1_INJECTSBITERR_UNCONNECTED;
  wire NLW_mem_reg_1_SBITERR_UNCONNECTED;
  wire [31:0]NLW_mem_reg_1_DOADO_UNCONNECTED;
  wire [31:28]NLW_mem_reg_1_DOBDO_UNCONNECTED;
  wire [3:0]NLW_mem_reg_1_DOPADOP_UNCONNECTED;
  wire [3:0]NLW_mem_reg_1_DOPBDOP_UNCONNECTED;
  wire [7:0]NLW_mem_reg_1_ECCPARITY_UNCONNECTED;
  wire [8:0]NLW_mem_reg_1_RDADDRECC_UNCONNECTED;

  LUT2 #(
    .INIT(4'hE)) 
    acc_reg_i_3__0
       (.I0(rdata[6]),
        .I1(rdata[7]),
        .O(mem_reg_0_5));
  LUT2 #(
    .INIT(4'hE)) 
    acc_reg_i_3__1
       (.I0(rdata[14]),
        .I1(rdata[15]),
        .O(mem_reg_0_6));
  LUT2 #(
    .INIT(4'hE)) 
    acc_reg_i_3__2
       (.I0(rdata[22]),
        .I1(rdata[23]),
        .O(mem_reg_0_7));
  LUT2 #(
    .INIT(4'hE)) 
    acc_reg_i_3__3
       (.I0(rdata[30]),
        .I1(rdata[31]),
        .O(mem_reg_0_8));
  LUT2 #(
    .INIT(4'hE)) 
    acc_reg_i_3__4
       (.I0(rdata[38]),
        .I1(rdata[39]),
        .O(mem_reg_1_3));
  LUT2 #(
    .INIT(4'hE)) 
    acc_reg_i_3__5
       (.I0(rdata[46]),
        .I1(rdata[47]),
        .O(mem_reg_1_4));
  LUT2 #(
    .INIT(4'hE)) 
    acc_reg_i_3__6
       (.I0(rdata[54]),
        .I1(rdata[55]),
        .O(mem_reg_1_5));
  LUT6 #(
    .INIT(64'hFFFFFFFFFFFFFFFE)) 
    acc_reg_i_4
       (.I0(rdata[0]),
        .I1(rdata[1]),
        .I2(rdata[2]),
        .I3(rdata[3]),
        .I4(rdata[4]),
        .I5(rdata[5]),
        .O(mem_reg_0_0));
  LUT6 #(
    .INIT(64'hFFFFFFFFFFFFFFFE)) 
    acc_reg_i_4__0
       (.I0(rdata[8]),
        .I1(rdata[9]),
        .I2(rdata[10]),
        .I3(rdata[11]),
        .I4(rdata[12]),
        .I5(rdata[13]),
        .O(mem_reg_0_1));
  LUT6 #(
    .INIT(64'hFFFFFFFFFFFFFFFE)) 
    acc_reg_i_4__1
       (.I0(rdata[16]),
        .I1(rdata[17]),
        .I2(rdata[18]),
        .I3(rdata[19]),
        .I4(rdata[20]),
        .I5(rdata[21]),
        .O(mem_reg_0_2));
  LUT6 #(
    .INIT(64'hFFFFFFFFFFFFFFFE)) 
    acc_reg_i_4__2
       (.I0(rdata[24]),
        .I1(rdata[25]),
        .I2(rdata[26]),
        .I3(rdata[27]),
        .I4(rdata[28]),
        .I5(rdata[29]),
        .O(mem_reg_0_3));
  LUT6 #(
    .INIT(64'hFFFFFFFFFFFFFFFE)) 
    acc_reg_i_4__3
       (.I0(rdata[32]),
        .I1(rdata[33]),
        .I2(rdata[34]),
        .I3(rdata[35]),
        .I4(rdata[36]),
        .I5(rdata[37]),
        .O(mem_reg_0_4));
  LUT6 #(
    .INIT(64'hFFFFFFFFFFFFFFFE)) 
    acc_reg_i_4__4
       (.I0(rdata[40]),
        .I1(rdata[41]),
        .I2(rdata[42]),
        .I3(rdata[43]),
        .I4(rdata[44]),
        .I5(rdata[45]),
        .O(mem_reg_1_0));
  LUT6 #(
    .INIT(64'hFFFFFFFFFFFFFFFE)) 
    acc_reg_i_4__5
       (.I0(rdata[48]),
        .I1(rdata[49]),
        .I2(rdata[50]),
        .I3(rdata[51]),
        .I4(rdata[52]),
        .I5(rdata[53]),
        .O(mem_reg_1_1));
  LUT2 #(
    .INIT(4'hE)) 
    acc_reg_i_4__6
       (.I0(rdata[62]),
        .I1(rdata[63]),
        .O(mem_reg_1_6));
  LUT6 #(
    .INIT(64'hFFFFFFFFFFFFFFFE)) 
    acc_reg_i_5__6
       (.I0(rdata[56]),
        .I1(rdata[57]),
        .I2(rdata[58]),
        .I3(rdata[59]),
        .I4(rdata[60]),
        .I5(rdata[61]),
        .O(mem_reg_1_2));
  (* \MEM.PORTA.DATA_BIT_LAYOUT  = "p4_d32" *) 
  (* \MEM.PORTB.DATA_BIT_LAYOUT  = "p4_d32" *) 
  (* METHODOLOGY_DRC_VIOS = "{SYNTH-6 {cell *THIS*}}" *) 
  (* RTL_RAM_BITS = "65536" *) 
  (* RTL_RAM_NAME = "accel_top/u_bram_d/mem_reg" *) 
  (* RTL_RAM_STYLE = "block" *) 
  (* RTL_RAM_TYPE = "RAM_SDP" *) 
  (* ram_addr_begin = "0" *) 
  (* ram_addr_end = "1023" *) 
  (* ram_offset = "0" *) 
  (* ram_slice_begin = "0" *) 
  (* ram_slice_end = "35" *) 
  RAMB36E1 #(
    .DOA_REG(0),
    .DOB_REG(0),
    .EN_ECC_READ("FALSE"),
    .EN_ECC_WRITE("FALSE"),
    .INIT_A(36'h000000000),
    .INIT_B(36'h000000000),
    .RAM_EXTENSION_A("NONE"),
    .RAM_EXTENSION_B("NONE"),
    .RAM_MODE("TDP"),
    .RDADDR_COLLISION_HWCONFIG("DELAYED_WRITE"),
    .READ_WIDTH_A(36),
    .READ_WIDTH_B(36),
    .RSTREG_PRIORITY_A("RSTREG"),
    .RSTREG_PRIORITY_B("RSTREG"),
    .SIM_COLLISION_CHECK("ALL"),
    .SIM_DEVICE("7SERIES"),
    .SRVAL_A(36'h000000000),
    .SRVAL_B(36'h000000000),
    .WRITE_MODE_A("READ_FIRST"),
    .WRITE_MODE_B("WRITE_FIRST"),
    .WRITE_WIDTH_A(36),
    .WRITE_WIDTH_B(36)) 
    mem_reg_0
       (.ADDRARDADDR({1'b1,ld_addr_d,1'b1,1'b1,1'b1,1'b1,1'b1}),
        .ADDRBWRADDR({1'b1,Q,1'b1,1'b1,1'b1,1'b1,1'b1}),
        .CASCADEINA(1'b1),
        .CASCADEINB(1'b1),
        .CASCADEOUTA(NLW_mem_reg_0_CASCADEOUTA_UNCONNECTED),
        .CASCADEOUTB(NLW_mem_reg_0_CASCADEOUTB_UNCONNECTED),
        .CLKARDCLK(clk),
        .CLKBWRCLK(clk),
        .DBITERR(NLW_mem_reg_0_DBITERR_UNCONNECTED),
        .DIADI(ld_data_d[31:0]),
        .DIBDI({1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1}),
        .DIPADIP(ld_data_d[35:32]),
        .DIPBDIP({1'b1,1'b1,1'b1,1'b1}),
        .DOADO(NLW_mem_reg_0_DOADO_UNCONNECTED[31:0]),
        .DOBDO(rdata[31:0]),
        .DOPADOP(NLW_mem_reg_0_DOPADOP_UNCONNECTED[3:0]),
        .DOPBDOP(rdata[35:32]),
        .ECCPARITY(NLW_mem_reg_0_ECCPARITY_UNCONNECTED[7:0]),
        .ENARDEN(ld_we),
        .ENBWREN(rd_en),
        .INJECTDBITERR(NLW_mem_reg_0_INJECTDBITERR_UNCONNECTED),
        .INJECTSBITERR(NLW_mem_reg_0_INJECTSBITERR_UNCONNECTED),
        .RDADDRECC(NLW_mem_reg_0_RDADDRECC_UNCONNECTED[8:0]),
        .REGCEAREGCE(1'b0),
        .REGCEB(1'b0),
        .RSTRAMARSTRAM(1'b0),
        .RSTRAMB(1'b0),
        .RSTREGARSTREG(1'b0),
        .RSTREGB(1'b0),
        .SBITERR(NLW_mem_reg_0_SBITERR_UNCONNECTED),
        .WEA({1'b1,1'b1,1'b1,1'b1}),
        .WEBWE({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0}));
  (* \MEM.PORTA.DATA_BIT_LAYOUT  = "p0_d28" *) 
  (* \MEM.PORTB.DATA_BIT_LAYOUT  = "p0_d28" *) 
  (* METHODOLOGY_DRC_VIOS = "{SYNTH-6 {cell *THIS*}}" *) 
  (* RTL_RAM_BITS = "65536" *) 
  (* RTL_RAM_NAME = "accel_top/u_bram_d/mem_reg" *) 
  (* RTL_RAM_STYLE = "block" *) 
  (* RTL_RAM_TYPE = "RAM_SDP" *) 
  (* ram_addr_begin = "0" *) 
  (* ram_addr_end = "1023" *) 
  (* ram_offset = "0" *) 
  (* ram_slice_begin = "36" *) 
  (* ram_slice_end = "63" *) 
  RAMB36E1 #(
    .DOA_REG(0),
    .DOB_REG(0),
    .EN_ECC_READ("FALSE"),
    .EN_ECC_WRITE("FALSE"),
    .INIT_A(36'h000000000),
    .INIT_B(36'h000000000),
    .RAM_EXTENSION_A("NONE"),
    .RAM_EXTENSION_B("NONE"),
    .RAM_MODE("TDP"),
    .RDADDR_COLLISION_HWCONFIG("DELAYED_WRITE"),
    .READ_WIDTH_A(36),
    .READ_WIDTH_B(36),
    .RSTREG_PRIORITY_A("RSTREG"),
    .RSTREG_PRIORITY_B("RSTREG"),
    .SIM_COLLISION_CHECK("ALL"),
    .SIM_DEVICE("7SERIES"),
    .SRVAL_A(36'h000000000),
    .SRVAL_B(36'h000000000),
    .WRITE_MODE_A("READ_FIRST"),
    .WRITE_MODE_B("WRITE_FIRST"),
    .WRITE_WIDTH_A(36),
    .WRITE_WIDTH_B(36)) 
    mem_reg_1
       (.ADDRARDADDR({1'b1,ld_addr_d,1'b1,1'b1,1'b1,1'b1,1'b1}),
        .ADDRBWRADDR({1'b1,Q,1'b1,1'b1,1'b1,1'b1,1'b1}),
        .CASCADEINA(1'b1),
        .CASCADEINB(1'b1),
        .CASCADEOUTA(NLW_mem_reg_1_CASCADEOUTA_UNCONNECTED),
        .CASCADEOUTB(NLW_mem_reg_1_CASCADEOUTB_UNCONNECTED),
        .CLKARDCLK(clk),
        .CLKBWRCLK(clk),
        .DBITERR(NLW_mem_reg_1_DBITERR_UNCONNECTED),
        .DIADI({1'b0,1'b0,1'b0,1'b0,ld_data_d[63:36]}),
        .DIBDI({1'b0,1'b0,1'b0,1'b0,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1}),
        .DIPADIP({1'b0,1'b0,1'b0,1'b0}),
        .DIPBDIP({1'b0,1'b0,1'b0,1'b0}),
        .DOADO(NLW_mem_reg_1_DOADO_UNCONNECTED[31:0]),
        .DOBDO({NLW_mem_reg_1_DOBDO_UNCONNECTED[31:28],rdata[63:36]}),
        .DOPADOP(NLW_mem_reg_1_DOPADOP_UNCONNECTED[3:0]),
        .DOPBDOP(NLW_mem_reg_1_DOPBDOP_UNCONNECTED[3:0]),
        .ECCPARITY(NLW_mem_reg_1_ECCPARITY_UNCONNECTED[7:0]),
        .ENARDEN(ld_we),
        .ENBWREN(rd_en),
        .INJECTDBITERR(NLW_mem_reg_1_INJECTDBITERR_UNCONNECTED),
        .INJECTSBITERR(NLW_mem_reg_1_INJECTSBITERR_UNCONNECTED),
        .RDADDRECC(NLW_mem_reg_1_RDADDRECC_UNCONNECTED[8:0]),
        .REGCEAREGCE(1'b0),
        .REGCEB(1'b0),
        .RSTRAMARSTRAM(1'b0),
        .RSTRAMB(1'b0),
        .RSTREGARSTREG(1'b0),
        .RSTREGB(1'b0),
        .SBITERR(NLW_mem_reg_1_SBITERR_UNCONNECTED),
        .WEA({1'b1,1'b1,1'b1,1'b1}),
        .WEBWE({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0}));
endmodule

(* ORIG_REF_NAME = "simple_dp_bram" *) 
module simple_dp_bram_0
   (ld,
    rdata,
    zero_in,
    ld_0,
    zero_in_1,
    ld_2,
    zero_in_3,
    ld_4,
    zero_in_5,
    ld_6,
    zero_in_7,
    ld_8,
    zero_in_9,
    ld_10,
    zero_in_11,
    ld_12,
    zero_in_13,
    pe_valid,
    acc_reg,
    acc_reg_0,
    zero_q_reg,
    acc_reg_1,
    acc_reg_2,
    acc_reg_3,
    acc_reg_4,
    acc_reg_5,
    acc_reg_6,
    acc_reg_7,
    acc_reg_8,
    acc_reg_9,
    acc_reg_10,
    acc_reg_11,
    acc_reg_12,
    acc_reg_13,
    acc_reg_14,
    clk,
    ld_we,
    rd_en,
    ld_addr_w,
    Q,
    ld_data_w);
  output ld;
  output [63:0]rdata;
  output zero_in;
  output ld_0;
  output zero_in_1;
  output ld_2;
  output zero_in_3;
  output ld_4;
  output zero_in_5;
  output ld_6;
  output zero_in_7;
  output ld_8;
  output zero_in_9;
  output ld_10;
  output zero_in_11;
  output ld_12;
  output zero_in_13;
  input pe_valid;
  input acc_reg;
  input acc_reg_0;
  input [15:0]zero_q_reg;
  input acc_reg_1;
  input acc_reg_2;
  input acc_reg_3;
  input acc_reg_4;
  input acc_reg_5;
  input acc_reg_6;
  input acc_reg_7;
  input acc_reg_8;
  input acc_reg_9;
  input acc_reg_10;
  input acc_reg_11;
  input acc_reg_12;
  input acc_reg_13;
  input acc_reg_14;
  input clk;
  input ld_we;
  input rd_en;
  input [9:0]ld_addr_w;
  input [9:0]Q;
  input [63:0]ld_data_w;

  wire [9:0]Q;
  wire acc_reg;
  wire acc_reg_0;
  wire acc_reg_1;
  wire acc_reg_10;
  wire acc_reg_11;
  wire acc_reg_12;
  wire acc_reg_13;
  wire acc_reg_14;
  wire acc_reg_2;
  wire acc_reg_3;
  wire acc_reg_4;
  wire acc_reg_5;
  wire acc_reg_6;
  wire acc_reg_7;
  wire acc_reg_8;
  wire acc_reg_9;
  wire acc_reg_i_5__0_n_0;
  wire acc_reg_i_5__1_n_0;
  wire acc_reg_i_5__2_n_0;
  wire acc_reg_i_5__3_n_0;
  wire acc_reg_i_5__4_n_0;
  wire acc_reg_i_5__5_n_0;
  wire acc_reg_i_5_n_0;
  wire acc_reg_i_6_n_0;
  wire clk;
  wire ld;
  wire ld_0;
  wire ld_10;
  wire ld_12;
  wire ld_2;
  wire ld_4;
  wire ld_6;
  wire ld_8;
  wire [9:0]ld_addr_w;
  wire [63:0]ld_data_w;
  wire ld_we;
  wire pe_valid;
  wire rd_en;
  wire [63:0]rdata;
  wire zero_in;
  wire zero_in_1;
  wire zero_in_11;
  wire zero_in_13;
  wire zero_in_3;
  wire zero_in_5;
  wire zero_in_7;
  wire zero_in_9;
  wire [15:0]zero_q_reg;
  wire NLW_mem_reg_0_CASCADEOUTA_UNCONNECTED;
  wire NLW_mem_reg_0_CASCADEOUTB_UNCONNECTED;
  wire NLW_mem_reg_0_DBITERR_UNCONNECTED;
  wire NLW_mem_reg_0_INJECTDBITERR_UNCONNECTED;
  wire NLW_mem_reg_0_INJECTSBITERR_UNCONNECTED;
  wire NLW_mem_reg_0_SBITERR_UNCONNECTED;
  wire [31:0]NLW_mem_reg_0_DOADO_UNCONNECTED;
  wire [3:0]NLW_mem_reg_0_DOPADOP_UNCONNECTED;
  wire [7:0]NLW_mem_reg_0_ECCPARITY_UNCONNECTED;
  wire [8:0]NLW_mem_reg_0_RDADDRECC_UNCONNECTED;
  wire NLW_mem_reg_1_CASCADEOUTA_UNCONNECTED;
  wire NLW_mem_reg_1_CASCADEOUTB_UNCONNECTED;
  wire NLW_mem_reg_1_DBITERR_UNCONNECTED;
  wire NLW_mem_reg_1_INJECTDBITERR_UNCONNECTED;
  wire NLW_mem_reg_1_INJECTSBITERR_UNCONNECTED;
  wire NLW_mem_reg_1_SBITERR_UNCONNECTED;
  wire [31:0]NLW_mem_reg_1_DOADO_UNCONNECTED;
  wire [31:28]NLW_mem_reg_1_DOBDO_UNCONNECTED;
  wire [3:0]NLW_mem_reg_1_DOPADOP_UNCONNECTED;
  wire [3:0]NLW_mem_reg_1_DOPBDOP_UNCONNECTED;
  wire [7:0]NLW_mem_reg_1_ECCPARITY_UNCONNECTED;
  wire [8:0]NLW_mem_reg_1_RDADDRECC_UNCONNECTED;

  LUT6 #(
    .INIT(64'hA8A8A8A8A8A8A800)) 
    acc_reg_i_1
       (.I0(pe_valid),
        .I1(acc_reg),
        .I2(acc_reg_0),
        .I3(rdata[7]),
        .I4(rdata[6]),
        .I5(acc_reg_i_5_n_0),
        .O(ld));
  LUT6 #(
    .INIT(64'hA8A8A8A8A8A8A800)) 
    acc_reg_i_1__0
       (.I0(pe_valid),
        .I1(acc_reg_1),
        .I2(acc_reg_2),
        .I3(rdata[15]),
        .I4(rdata[14]),
        .I5(acc_reg_i_5__0_n_0),
        .O(ld_0));
  LUT6 #(
    .INIT(64'hA8A8A8A8A8A8A800)) 
    acc_reg_i_1__1
       (.I0(pe_valid),
        .I1(acc_reg_3),
        .I2(acc_reg_4),
        .I3(rdata[23]),
        .I4(rdata[22]),
        .I5(acc_reg_i_5__1_n_0),
        .O(ld_2));
  LUT6 #(
    .INIT(64'hA8A8A8A8A8A8A800)) 
    acc_reg_i_1__2
       (.I0(pe_valid),
        .I1(acc_reg_5),
        .I2(acc_reg_6),
        .I3(rdata[31]),
        .I4(rdata[30]),
        .I5(acc_reg_i_5__2_n_0),
        .O(ld_4));
  LUT6 #(
    .INIT(64'hA8A8A8A8A8A8A800)) 
    acc_reg_i_1__3
       (.I0(pe_valid),
        .I1(acc_reg_7),
        .I2(acc_reg_8),
        .I3(rdata[39]),
        .I4(rdata[38]),
        .I5(acc_reg_i_5__3_n_0),
        .O(ld_6));
  LUT6 #(
    .INIT(64'hA8A8A8A8A8A8A800)) 
    acc_reg_i_1__4
       (.I0(pe_valid),
        .I1(acc_reg_9),
        .I2(acc_reg_10),
        .I3(rdata[47]),
        .I4(rdata[46]),
        .I5(acc_reg_i_5__4_n_0),
        .O(ld_8));
  LUT6 #(
    .INIT(64'hA8A8A8A8A8A8A800)) 
    acc_reg_i_1__5
       (.I0(pe_valid),
        .I1(acc_reg_11),
        .I2(acc_reg_12),
        .I3(rdata[55]),
        .I4(rdata[54]),
        .I5(acc_reg_i_5__5_n_0),
        .O(ld_10));
  LUT6 #(
    .INIT(64'hA8A8A8A8A8A8A800)) 
    acc_reg_i_1__6
       (.I0(pe_valid),
        .I1(acc_reg_13),
        .I2(acc_reg_14),
        .I3(rdata[63]),
        .I4(rdata[62]),
        .I5(acc_reg_i_6_n_0),
        .O(ld_12));
  LUT6 #(
    .INIT(64'hFFFFFFFFFFFFFFFE)) 
    acc_reg_i_5
       (.I0(rdata[0]),
        .I1(rdata[1]),
        .I2(rdata[2]),
        .I3(rdata[3]),
        .I4(rdata[4]),
        .I5(rdata[5]),
        .O(acc_reg_i_5_n_0));
  LUT6 #(
    .INIT(64'hFFFFFFFFFFFFFFFE)) 
    acc_reg_i_5__0
       (.I0(rdata[8]),
        .I1(rdata[9]),
        .I2(rdata[10]),
        .I3(rdata[11]),
        .I4(rdata[12]),
        .I5(rdata[13]),
        .O(acc_reg_i_5__0_n_0));
  LUT6 #(
    .INIT(64'hFFFFFFFFFFFFFFFE)) 
    acc_reg_i_5__1
       (.I0(rdata[16]),
        .I1(rdata[17]),
        .I2(rdata[18]),
        .I3(rdata[19]),
        .I4(rdata[20]),
        .I5(rdata[21]),
        .O(acc_reg_i_5__1_n_0));
  LUT6 #(
    .INIT(64'hFFFFFFFFFFFFFFFE)) 
    acc_reg_i_5__2
       (.I0(rdata[24]),
        .I1(rdata[25]),
        .I2(rdata[26]),
        .I3(rdata[27]),
        .I4(rdata[28]),
        .I5(rdata[29]),
        .O(acc_reg_i_5__2_n_0));
  LUT6 #(
    .INIT(64'hFFFFFFFFFFFFFFFE)) 
    acc_reg_i_5__3
       (.I0(rdata[32]),
        .I1(rdata[33]),
        .I2(rdata[34]),
        .I3(rdata[35]),
        .I4(rdata[36]),
        .I5(rdata[37]),
        .O(acc_reg_i_5__3_n_0));
  LUT6 #(
    .INIT(64'hFFFFFFFFFFFFFFFE)) 
    acc_reg_i_5__4
       (.I0(rdata[40]),
        .I1(rdata[41]),
        .I2(rdata[42]),
        .I3(rdata[43]),
        .I4(rdata[44]),
        .I5(rdata[45]),
        .O(acc_reg_i_5__4_n_0));
  LUT6 #(
    .INIT(64'hFFFFFFFFFFFFFFFE)) 
    acc_reg_i_5__5
       (.I0(rdata[48]),
        .I1(rdata[49]),
        .I2(rdata[50]),
        .I3(rdata[51]),
        .I4(rdata[52]),
        .I5(rdata[53]),
        .O(acc_reg_i_5__5_n_0));
  LUT6 #(
    .INIT(64'hFFFFFFFFFFFFFFFE)) 
    acc_reg_i_6
       (.I0(rdata[56]),
        .I1(rdata[57]),
        .I2(rdata[58]),
        .I3(rdata[59]),
        .I4(rdata[60]),
        .I5(rdata[61]),
        .O(acc_reg_i_6_n_0));
  (* \MEM.PORTA.DATA_BIT_LAYOUT  = "p4_d32" *) 
  (* \MEM.PORTB.DATA_BIT_LAYOUT  = "p4_d32" *) 
  (* METHODOLOGY_DRC_VIOS = "{SYNTH-6 {cell *THIS*}}" *) 
  (* RTL_RAM_BITS = "65536" *) 
  (* RTL_RAM_NAME = "accel_top/u_bram_w/mem_reg" *) 
  (* RTL_RAM_STYLE = "block" *) 
  (* RTL_RAM_TYPE = "RAM_SDP" *) 
  (* ram_addr_begin = "0" *) 
  (* ram_addr_end = "1023" *) 
  (* ram_offset = "0" *) 
  (* ram_slice_begin = "0" *) 
  (* ram_slice_end = "35" *) 
  RAMB36E1 #(
    .DOA_REG(0),
    .DOB_REG(0),
    .EN_ECC_READ("FALSE"),
    .EN_ECC_WRITE("FALSE"),
    .INIT_A(36'h000000000),
    .INIT_B(36'h000000000),
    .RAM_EXTENSION_A("NONE"),
    .RAM_EXTENSION_B("NONE"),
    .RAM_MODE("TDP"),
    .RDADDR_COLLISION_HWCONFIG("DELAYED_WRITE"),
    .READ_WIDTH_A(36),
    .READ_WIDTH_B(36),
    .RSTREG_PRIORITY_A("RSTREG"),
    .RSTREG_PRIORITY_B("RSTREG"),
    .SIM_COLLISION_CHECK("ALL"),
    .SIM_DEVICE("7SERIES"),
    .SRVAL_A(36'h000000000),
    .SRVAL_B(36'h000000000),
    .WRITE_MODE_A("READ_FIRST"),
    .WRITE_MODE_B("WRITE_FIRST"),
    .WRITE_WIDTH_A(36),
    .WRITE_WIDTH_B(36)) 
    mem_reg_0
       (.ADDRARDADDR({1'b1,ld_addr_w,1'b1,1'b1,1'b1,1'b1,1'b1}),
        .ADDRBWRADDR({1'b1,Q,1'b1,1'b1,1'b1,1'b1,1'b1}),
        .CASCADEINA(1'b1),
        .CASCADEINB(1'b1),
        .CASCADEOUTA(NLW_mem_reg_0_CASCADEOUTA_UNCONNECTED),
        .CASCADEOUTB(NLW_mem_reg_0_CASCADEOUTB_UNCONNECTED),
        .CLKARDCLK(clk),
        .CLKBWRCLK(clk),
        .DBITERR(NLW_mem_reg_0_DBITERR_UNCONNECTED),
        .DIADI(ld_data_w[31:0]),
        .DIBDI({1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1}),
        .DIPADIP(ld_data_w[35:32]),
        .DIPBDIP({1'b1,1'b1,1'b1,1'b1}),
        .DOADO(NLW_mem_reg_0_DOADO_UNCONNECTED[31:0]),
        .DOBDO(rdata[31:0]),
        .DOPADOP(NLW_mem_reg_0_DOPADOP_UNCONNECTED[3:0]),
        .DOPBDOP(rdata[35:32]),
        .ECCPARITY(NLW_mem_reg_0_ECCPARITY_UNCONNECTED[7:0]),
        .ENARDEN(ld_we),
        .ENBWREN(rd_en),
        .INJECTDBITERR(NLW_mem_reg_0_INJECTDBITERR_UNCONNECTED),
        .INJECTSBITERR(NLW_mem_reg_0_INJECTSBITERR_UNCONNECTED),
        .RDADDRECC(NLW_mem_reg_0_RDADDRECC_UNCONNECTED[8:0]),
        .REGCEAREGCE(1'b0),
        .REGCEB(1'b0),
        .RSTRAMARSTRAM(1'b0),
        .RSTRAMB(1'b0),
        .RSTREGARSTREG(1'b0),
        .RSTREGB(1'b0),
        .SBITERR(NLW_mem_reg_0_SBITERR_UNCONNECTED),
        .WEA({1'b1,1'b1,1'b1,1'b1}),
        .WEBWE({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0}));
  (* \MEM.PORTA.DATA_BIT_LAYOUT  = "p0_d28" *) 
  (* \MEM.PORTB.DATA_BIT_LAYOUT  = "p0_d28" *) 
  (* METHODOLOGY_DRC_VIOS = "{SYNTH-6 {cell *THIS*}}" *) 
  (* RTL_RAM_BITS = "65536" *) 
  (* RTL_RAM_NAME = "accel_top/u_bram_w/mem_reg" *) 
  (* RTL_RAM_STYLE = "block" *) 
  (* RTL_RAM_TYPE = "RAM_SDP" *) 
  (* ram_addr_begin = "0" *) 
  (* ram_addr_end = "1023" *) 
  (* ram_offset = "0" *) 
  (* ram_slice_begin = "36" *) 
  (* ram_slice_end = "63" *) 
  RAMB36E1 #(
    .DOA_REG(0),
    .DOB_REG(0),
    .EN_ECC_READ("FALSE"),
    .EN_ECC_WRITE("FALSE"),
    .INIT_A(36'h000000000),
    .INIT_B(36'h000000000),
    .RAM_EXTENSION_A("NONE"),
    .RAM_EXTENSION_B("NONE"),
    .RAM_MODE("TDP"),
    .RDADDR_COLLISION_HWCONFIG("DELAYED_WRITE"),
    .READ_WIDTH_A(36),
    .READ_WIDTH_B(36),
    .RSTREG_PRIORITY_A("RSTREG"),
    .RSTREG_PRIORITY_B("RSTREG"),
    .SIM_COLLISION_CHECK("ALL"),
    .SIM_DEVICE("7SERIES"),
    .SRVAL_A(36'h000000000),
    .SRVAL_B(36'h000000000),
    .WRITE_MODE_A("READ_FIRST"),
    .WRITE_MODE_B("WRITE_FIRST"),
    .WRITE_WIDTH_A(36),
    .WRITE_WIDTH_B(36)) 
    mem_reg_1
       (.ADDRARDADDR({1'b1,ld_addr_w,1'b1,1'b1,1'b1,1'b1,1'b1}),
        .ADDRBWRADDR({1'b1,Q,1'b1,1'b1,1'b1,1'b1,1'b1}),
        .CASCADEINA(1'b1),
        .CASCADEINB(1'b1),
        .CASCADEOUTA(NLW_mem_reg_1_CASCADEOUTA_UNCONNECTED),
        .CASCADEOUTB(NLW_mem_reg_1_CASCADEOUTB_UNCONNECTED),
        .CLKARDCLK(clk),
        .CLKBWRCLK(clk),
        .DBITERR(NLW_mem_reg_1_DBITERR_UNCONNECTED),
        .DIADI({1'b0,1'b0,1'b0,1'b0,ld_data_w[63:36]}),
        .DIBDI({1'b0,1'b0,1'b0,1'b0,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1}),
        .DIPADIP({1'b0,1'b0,1'b0,1'b0}),
        .DIPBDIP({1'b0,1'b0,1'b0,1'b0}),
        .DOADO(NLW_mem_reg_1_DOADO_UNCONNECTED[31:0]),
        .DOBDO({NLW_mem_reg_1_DOBDO_UNCONNECTED[31:28],rdata[63:36]}),
        .DOPADOP(NLW_mem_reg_1_DOPADOP_UNCONNECTED[3:0]),
        .DOPBDOP(NLW_mem_reg_1_DOPBDOP_UNCONNECTED[3:0]),
        .ECCPARITY(NLW_mem_reg_1_ECCPARITY_UNCONNECTED[7:0]),
        .ENARDEN(ld_we),
        .ENBWREN(rd_en),
        .INJECTDBITERR(NLW_mem_reg_1_INJECTDBITERR_UNCONNECTED),
        .INJECTSBITERR(NLW_mem_reg_1_INJECTSBITERR_UNCONNECTED),
        .RDADDRECC(NLW_mem_reg_1_RDADDRECC_UNCONNECTED[8:0]),
        .REGCEAREGCE(1'b0),
        .REGCEB(1'b0),
        .RSTRAMARSTRAM(1'b0),
        .RSTRAMB(1'b0),
        .RSTREGARSTREG(1'b0),
        .RSTREGB(1'b0),
        .SBITERR(NLW_mem_reg_1_SBITERR_UNCONNECTED),
        .WEA({1'b1,1'b1,1'b1,1'b1}),
        .WEBWE({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0}));
  LUT6 #(
    .INIT(64'h01010101010101FF)) 
    zero_q_i_1
       (.I0(acc_reg_i_5_n_0),
        .I1(rdata[6]),
        .I2(rdata[7]),
        .I3(acc_reg_0),
        .I4(zero_q_reg[0]),
        .I5(zero_q_reg[1]),
        .O(zero_in));
  LUT6 #(
    .INIT(64'h01010101010101FF)) 
    zero_q_i_1__0
       (.I0(acc_reg_i_5__0_n_0),
        .I1(rdata[14]),
        .I2(rdata[15]),
        .I3(acc_reg_2),
        .I4(zero_q_reg[2]),
        .I5(zero_q_reg[3]),
        .O(zero_in_1));
  LUT6 #(
    .INIT(64'h01010101010101FF)) 
    zero_q_i_1__1
       (.I0(acc_reg_i_5__1_n_0),
        .I1(rdata[22]),
        .I2(rdata[23]),
        .I3(acc_reg_4),
        .I4(zero_q_reg[4]),
        .I5(zero_q_reg[5]),
        .O(zero_in_3));
  LUT6 #(
    .INIT(64'h01010101010101FF)) 
    zero_q_i_1__2
       (.I0(acc_reg_i_5__2_n_0),
        .I1(rdata[30]),
        .I2(rdata[31]),
        .I3(acc_reg_6),
        .I4(zero_q_reg[6]),
        .I5(zero_q_reg[7]),
        .O(zero_in_5));
  LUT6 #(
    .INIT(64'h01010101010101FF)) 
    zero_q_i_1__3
       (.I0(acc_reg_i_5__3_n_0),
        .I1(rdata[38]),
        .I2(rdata[39]),
        .I3(acc_reg_8),
        .I4(zero_q_reg[8]),
        .I5(zero_q_reg[9]),
        .O(zero_in_7));
  LUT6 #(
    .INIT(64'h01010101010101FF)) 
    zero_q_i_1__4
       (.I0(acc_reg_i_5__4_n_0),
        .I1(rdata[46]),
        .I2(rdata[47]),
        .I3(acc_reg_10),
        .I4(zero_q_reg[10]),
        .I5(zero_q_reg[11]),
        .O(zero_in_9));
  LUT6 #(
    .INIT(64'h01010101010101FF)) 
    zero_q_i_1__5
       (.I0(acc_reg_i_5__5_n_0),
        .I1(rdata[54]),
        .I2(rdata[55]),
        .I3(acc_reg_12),
        .I4(zero_q_reg[12]),
        .I5(zero_q_reg[13]),
        .O(zero_in_11));
  LUT6 #(
    .INIT(64'h01010101010101FF)) 
    zero_q_i_1__6
       (.I0(acc_reg_i_6_n_0),
        .I1(rdata[62]),
        .I2(rdata[63]),
        .I3(acc_reg_14),
        .I4(zero_q_reg[14]),
        .I5(zero_q_reg[15]),
        .O(zero_in_13));
endmodule

module sparse_mac
   (acc_flat,
    RSTP,
    skip_flat,
    ce0,
    skip10,
    ce0_0,
    skip10_1,
    ce0_2,
    skip10_3,
    ce0_4,
    skip10_5,
    ce0_6,
    skip10_7,
    ce0_8,
    skip10_9,
    ce0_10,
    skip10_11,
    rst,
    zero_in,
    clk,
    pe_valid,
    pe_clear,
    ld,
    rdata,
    acc_reg_0,
    zero_q,
    zero_q_12,
    zero_q_13,
    zero_q_14,
    zero_q_15,
    zero_q_16,
    zero_q_17);
  output [31:0]acc_flat;
  output RSTP;
  output [31:0]skip_flat;
  output ce0;
  output skip10;
  output ce0_0;
  output skip10_1;
  output ce0_2;
  output skip10_3;
  output ce0_4;
  output skip10_5;
  output ce0_6;
  output skip10_7;
  output ce0_8;
  output skip10_9;
  output ce0_10;
  output skip10_11;
  input rst;
  input zero_in;
  input clk;
  input pe_valid;
  input pe_clear;
  input ld;
  input [7:0]rdata;
  input [7:0]acc_reg_0;
  input zero_q;
  input zero_q_12;
  input zero_q_13;
  input zero_q_14;
  input zero_q_15;
  input zero_q_16;
  input zero_q_17;

  wire RSTP;
  wire [31:0]acc_flat;
  wire [7:0]acc_reg_0;
  wire ce0;
  wire ce0_0;
  wire ce0_1;
  wire ce0_10;
  wire ce0_2;
  wire ce0_4;
  wire ce0_6;
  wire ce0_8;
  wire ce1;
  wire clk;
  wire clr1;
  wire clr_q;
  wire \g_pe[7].u_mac/v_q ;
  wire ld;
  wire pe_clear;
  wire pe_valid;
  wire [7:0]rdata;
  wire rst;
  wire skip1;
  wire skip10;
  wire skip10_1;
  wire skip10_11;
  wire skip10_2;
  wire skip10_3;
  wire skip10_5;
  wire skip10_7;
  wire skip10_9;
  wire \skip_count[3]_i_2_n_0 ;
  wire \skip_count_reg[11]_i_1_n_0 ;
  wire \skip_count_reg[11]_i_1_n_1 ;
  wire \skip_count_reg[11]_i_1_n_2 ;
  wire \skip_count_reg[11]_i_1_n_3 ;
  wire \skip_count_reg[11]_i_1_n_4 ;
  wire \skip_count_reg[11]_i_1_n_5 ;
  wire \skip_count_reg[11]_i_1_n_6 ;
  wire \skip_count_reg[11]_i_1_n_7 ;
  wire \skip_count_reg[15]_i_1_n_0 ;
  wire \skip_count_reg[15]_i_1_n_1 ;
  wire \skip_count_reg[15]_i_1_n_2 ;
  wire \skip_count_reg[15]_i_1_n_3 ;
  wire \skip_count_reg[15]_i_1_n_4 ;
  wire \skip_count_reg[15]_i_1_n_5 ;
  wire \skip_count_reg[15]_i_1_n_6 ;
  wire \skip_count_reg[15]_i_1_n_7 ;
  wire \skip_count_reg[19]_i_1_n_0 ;
  wire \skip_count_reg[19]_i_1_n_1 ;
  wire \skip_count_reg[19]_i_1_n_2 ;
  wire \skip_count_reg[19]_i_1_n_3 ;
  wire \skip_count_reg[19]_i_1_n_4 ;
  wire \skip_count_reg[19]_i_1_n_5 ;
  wire \skip_count_reg[19]_i_1_n_6 ;
  wire \skip_count_reg[19]_i_1_n_7 ;
  wire \skip_count_reg[23]_i_1_n_0 ;
  wire \skip_count_reg[23]_i_1_n_1 ;
  wire \skip_count_reg[23]_i_1_n_2 ;
  wire \skip_count_reg[23]_i_1_n_3 ;
  wire \skip_count_reg[23]_i_1_n_4 ;
  wire \skip_count_reg[23]_i_1_n_5 ;
  wire \skip_count_reg[23]_i_1_n_6 ;
  wire \skip_count_reg[23]_i_1_n_7 ;
  wire \skip_count_reg[27]_i_1_n_0 ;
  wire \skip_count_reg[27]_i_1_n_1 ;
  wire \skip_count_reg[27]_i_1_n_2 ;
  wire \skip_count_reg[27]_i_1_n_3 ;
  wire \skip_count_reg[27]_i_1_n_4 ;
  wire \skip_count_reg[27]_i_1_n_5 ;
  wire \skip_count_reg[27]_i_1_n_6 ;
  wire \skip_count_reg[27]_i_1_n_7 ;
  wire \skip_count_reg[31]_i_1_n_1 ;
  wire \skip_count_reg[31]_i_1_n_2 ;
  wire \skip_count_reg[31]_i_1_n_3 ;
  wire \skip_count_reg[31]_i_1_n_4 ;
  wire \skip_count_reg[31]_i_1_n_5 ;
  wire \skip_count_reg[31]_i_1_n_6 ;
  wire \skip_count_reg[31]_i_1_n_7 ;
  wire \skip_count_reg[3]_i_1_n_0 ;
  wire \skip_count_reg[3]_i_1_n_1 ;
  wire \skip_count_reg[3]_i_1_n_2 ;
  wire \skip_count_reg[3]_i_1_n_3 ;
  wire \skip_count_reg[3]_i_1_n_4 ;
  wire \skip_count_reg[3]_i_1_n_5 ;
  wire \skip_count_reg[3]_i_1_n_6 ;
  wire \skip_count_reg[3]_i_1_n_7 ;
  wire \skip_count_reg[7]_i_1_n_0 ;
  wire \skip_count_reg[7]_i_1_n_1 ;
  wire \skip_count_reg[7]_i_1_n_2 ;
  wire \skip_count_reg[7]_i_1_n_3 ;
  wire \skip_count_reg[7]_i_1_n_4 ;
  wire \skip_count_reg[7]_i_1_n_5 ;
  wire \skip_count_reg[7]_i_1_n_6 ;
  wire \skip_count_reg[7]_i_1_n_7 ;
  wire [31:0]skip_flat;
  wire zero_in;
  wire zero_q;
  wire zero_q_0;
  wire zero_q_12;
  wire zero_q_13;
  wire zero_q_14;
  wire zero_q_15;
  wire zero_q_16;
  wire zero_q_17;
  wire NLW_acc_reg_CARRYCASCOUT_UNCONNECTED;
  wire NLW_acc_reg_MULTSIGNOUT_UNCONNECTED;
  wire NLW_acc_reg_OVERFLOW_UNCONNECTED;
  wire NLW_acc_reg_PATTERNBDETECT_UNCONNECTED;
  wire NLW_acc_reg_PATTERNDETECT_UNCONNECTED;
  wire NLW_acc_reg_UNDERFLOW_UNCONNECTED;
  wire [29:0]NLW_acc_reg_ACOUT_UNCONNECTED;
  wire [17:0]NLW_acc_reg_BCOUT_UNCONNECTED;
  wire [3:0]NLW_acc_reg_CARRYOUT_UNCONNECTED;
  wire [47:32]NLW_acc_reg_P_UNCONNECTED;
  wire [47:0]NLW_acc_reg_PCOUT_UNCONNECTED;
  wire [3:3]\NLW_skip_count_reg[31]_i_1_CO_UNCONNECTED ;

  DSP48E1 #(
    .ACASCREG(1),
    .ADREG(1),
    .ALUMODEREG(0),
    .AREG(1),
    .AUTORESET_PATDET("NO_RESET"),
    .A_INPUT("DIRECT"),
    .BCASCREG(1),
    .BREG(1),
    .B_INPUT("DIRECT"),
    .CARRYINREG(0),
    .CARRYINSELREG(0),
    .CREG(1),
    .DREG(1),
    .INMODEREG(0),
    .MASK(48'h3FFFFFFFFFFF),
    .MREG(1),
    .OPMODEREG(0),
    .PATTERN(48'h000000000000),
    .PREG(1),
    .SEL_MASK("MASK"),
    .SEL_PATTERN("PATTERN"),
    .USE_DPORT("FALSE"),
    .USE_MULT("MULTIPLY"),
    .USE_PATTERN_DETECT("NO_PATDET"),
    .USE_SIMD("ONE48")) 
    acc_reg
       (.A({acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0}),
        .ACIN({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0}),
        .ACOUT(NLW_acc_reg_ACOUT_UNCONNECTED[29:0]),
        .ALUMODE({1'b0,1'b0,1'b0,1'b0}),
        .B({rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata}),
        .BCIN({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0}),
        .BCOUT(NLW_acc_reg_BCOUT_UNCONNECTED[17:0]),
        .C({1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1}),
        .CARRYCASCIN(1'b0),
        .CARRYCASCOUT(NLW_acc_reg_CARRYCASCOUT_UNCONNECTED),
        .CARRYIN(1'b0),
        .CARRYINSEL({1'b0,1'b0,1'b0}),
        .CARRYOUT(NLW_acc_reg_CARRYOUT_UNCONNECTED[3:0]),
        .CEA1(1'b0),
        .CEA2(ld),
        .CEAD(1'b0),
        .CEALUMODE(1'b0),
        .CEB1(1'b0),
        .CEB2(ld),
        .CEC(1'b0),
        .CECARRYIN(1'b0),
        .CECTRL(1'b0),
        .CED(1'b0),
        .CEINMODE(1'b0),
        .CEM(ce0_1),
        .CEP(ce1),
        .CLK(clk),
        .D({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0}),
        .INMODE({1'b0,1'b0,1'b0,1'b0,1'b0}),
        .MULTSIGNIN(1'b0),
        .MULTSIGNOUT(NLW_acc_reg_MULTSIGNOUT_UNCONNECTED),
        .OPMODE({1'b0,1'b1,1'b0,1'b0,1'b1,1'b0,1'b1}),
        .OVERFLOW(NLW_acc_reg_OVERFLOW_UNCONNECTED),
        .P({NLW_acc_reg_P_UNCONNECTED[47:32],acc_flat}),
        .PATTERNBDETECT(NLW_acc_reg_PATTERNBDETECT_UNCONNECTED),
        .PATTERNDETECT(NLW_acc_reg_PATTERNDETECT_UNCONNECTED),
        .PCIN({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0}),
        .PCOUT(NLW_acc_reg_PCOUT_UNCONNECTED[47:0]),
        .RSTA(rst),
        .RSTALLCARRYIN(1'b0),
        .RSTALUMODE(1'b0),
        .RSTB(rst),
        .RSTC(1'b0),
        .RSTCTRL(1'b0),
        .RSTD(1'b0),
        .RSTINMODE(1'b0),
        .RSTM(rst),
        .RSTP(RSTP),
        .UNDERFLOW(NLW_acc_reg_UNDERFLOW_UNCONNECTED));
  LUT2 #(
    .INIT(4'h2)) 
    acc_reg_i_2
       (.I0(\g_pe[7].u_mac/v_q ),
        .I1(zero_q_0),
        .O(ce0_1));
  LUT2 #(
    .INIT(4'h2)) 
    acc_reg_i_2__0
       (.I0(\g_pe[7].u_mac/v_q ),
        .I1(zero_q),
        .O(ce0));
  LUT2 #(
    .INIT(4'h2)) 
    acc_reg_i_2__1
       (.I0(\g_pe[7].u_mac/v_q ),
        .I1(zero_q_12),
        .O(ce0_0));
  LUT2 #(
    .INIT(4'h2)) 
    acc_reg_i_2__2
       (.I0(\g_pe[7].u_mac/v_q ),
        .I1(zero_q_13),
        .O(ce0_2));
  LUT2 #(
    .INIT(4'h2)) 
    acc_reg_i_2__3
       (.I0(\g_pe[7].u_mac/v_q ),
        .I1(zero_q_14),
        .O(ce0_4));
  LUT2 #(
    .INIT(4'h2)) 
    acc_reg_i_2__4
       (.I0(\g_pe[7].u_mac/v_q ),
        .I1(zero_q_15),
        .O(ce0_6));
  LUT2 #(
    .INIT(4'h2)) 
    acc_reg_i_2__5
       (.I0(\g_pe[7].u_mac/v_q ),
        .I1(zero_q_16),
        .O(ce0_8));
  LUT2 #(
    .INIT(4'h2)) 
    acc_reg_i_2__6
       (.I0(\g_pe[7].u_mac/v_q ),
        .I1(zero_q_17),
        .O(ce0_10));
  LUT2 #(
    .INIT(4'hE)) 
    acc_reg_i_3
       (.I0(clr1),
        .I1(rst),
        .O(RSTP));
  FDRE ce1_reg
       (.C(clk),
        .CE(1'b1),
        .D(ce0_1),
        .Q(ce1),
        .R(rst));
  FDRE clr1_reg
       (.C(clk),
        .CE(1'b1),
        .D(clr_q),
        .Q(clr1),
        .R(rst));
  FDRE clr_q_reg
       (.C(clk),
        .CE(1'b1),
        .D(pe_clear),
        .Q(clr_q),
        .R(rst));
  (* SOFT_HLUTNM = "soft_lutpair6" *) 
  LUT2 #(
    .INIT(4'h8)) 
    skip1_i_1
       (.I0(\g_pe[7].u_mac/v_q ),
        .I1(zero_q_0),
        .O(skip10_2));
  (* SOFT_HLUTNM = "soft_lutpair6" *) 
  LUT2 #(
    .INIT(4'h8)) 
    skip1_i_1__0
       (.I0(\g_pe[7].u_mac/v_q ),
        .I1(zero_q),
        .O(skip10));
  (* SOFT_HLUTNM = "soft_lutpair7" *) 
  LUT2 #(
    .INIT(4'h8)) 
    skip1_i_1__1
       (.I0(\g_pe[7].u_mac/v_q ),
        .I1(zero_q_12),
        .O(skip10_1));
  (* SOFT_HLUTNM = "soft_lutpair7" *) 
  LUT2 #(
    .INIT(4'h8)) 
    skip1_i_1__2
       (.I0(\g_pe[7].u_mac/v_q ),
        .I1(zero_q_13),
        .O(skip10_3));
  (* SOFT_HLUTNM = "soft_lutpair8" *) 
  LUT2 #(
    .INIT(4'h8)) 
    skip1_i_1__3
       (.I0(\g_pe[7].u_mac/v_q ),
        .I1(zero_q_14),
        .O(skip10_5));
  (* SOFT_HLUTNM = "soft_lutpair8" *) 
  LUT2 #(
    .INIT(4'h8)) 
    skip1_i_1__4
       (.I0(\g_pe[7].u_mac/v_q ),
        .I1(zero_q_15),
        .O(skip10_7));
  (* SOFT_HLUTNM = "soft_lutpair9" *) 
  LUT2 #(
    .INIT(4'h8)) 
    skip1_i_1__5
       (.I0(\g_pe[7].u_mac/v_q ),
        .I1(zero_q_16),
        .O(skip10_9));
  (* SOFT_HLUTNM = "soft_lutpair9" *) 
  LUT2 #(
    .INIT(4'h8)) 
    skip1_i_1__6
       (.I0(\g_pe[7].u_mac/v_q ),
        .I1(zero_q_17),
        .O(skip10_11));
  FDRE skip1_reg
       (.C(clk),
        .CE(1'b1),
        .D(skip10_2),
        .Q(skip1),
        .R(rst));
  LUT1 #(
    .INIT(2'h1)) 
    \skip_count[3]_i_2 
       (.I0(skip_flat[0]),
        .O(\skip_count[3]_i_2_n_0 ));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[0] 
       (.C(clk),
        .CE(skip1),
        .D(\skip_count_reg[3]_i_1_n_7 ),
        .Q(skip_flat[0]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[10] 
       (.C(clk),
        .CE(skip1),
        .D(\skip_count_reg[11]_i_1_n_5 ),
        .Q(skip_flat[10]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[11] 
       (.C(clk),
        .CE(skip1),
        .D(\skip_count_reg[11]_i_1_n_4 ),
        .Q(skip_flat[11]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[11]_i_1 
       (.CI(\skip_count_reg[7]_i_1_n_0 ),
        .CO({\skip_count_reg[11]_i_1_n_0 ,\skip_count_reg[11]_i_1_n_1 ,\skip_count_reg[11]_i_1_n_2 ,\skip_count_reg[11]_i_1_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[11]_i_1_n_4 ,\skip_count_reg[11]_i_1_n_5 ,\skip_count_reg[11]_i_1_n_6 ,\skip_count_reg[11]_i_1_n_7 }),
        .S(skip_flat[11:8]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[12] 
       (.C(clk),
        .CE(skip1),
        .D(\skip_count_reg[15]_i_1_n_7 ),
        .Q(skip_flat[12]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[13] 
       (.C(clk),
        .CE(skip1),
        .D(\skip_count_reg[15]_i_1_n_6 ),
        .Q(skip_flat[13]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[14] 
       (.C(clk),
        .CE(skip1),
        .D(\skip_count_reg[15]_i_1_n_5 ),
        .Q(skip_flat[14]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[15] 
       (.C(clk),
        .CE(skip1),
        .D(\skip_count_reg[15]_i_1_n_4 ),
        .Q(skip_flat[15]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[15]_i_1 
       (.CI(\skip_count_reg[11]_i_1_n_0 ),
        .CO({\skip_count_reg[15]_i_1_n_0 ,\skip_count_reg[15]_i_1_n_1 ,\skip_count_reg[15]_i_1_n_2 ,\skip_count_reg[15]_i_1_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[15]_i_1_n_4 ,\skip_count_reg[15]_i_1_n_5 ,\skip_count_reg[15]_i_1_n_6 ,\skip_count_reg[15]_i_1_n_7 }),
        .S(skip_flat[15:12]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[16] 
       (.C(clk),
        .CE(skip1),
        .D(\skip_count_reg[19]_i_1_n_7 ),
        .Q(skip_flat[16]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[17] 
       (.C(clk),
        .CE(skip1),
        .D(\skip_count_reg[19]_i_1_n_6 ),
        .Q(skip_flat[17]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[18] 
       (.C(clk),
        .CE(skip1),
        .D(\skip_count_reg[19]_i_1_n_5 ),
        .Q(skip_flat[18]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[19] 
       (.C(clk),
        .CE(skip1),
        .D(\skip_count_reg[19]_i_1_n_4 ),
        .Q(skip_flat[19]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[19]_i_1 
       (.CI(\skip_count_reg[15]_i_1_n_0 ),
        .CO({\skip_count_reg[19]_i_1_n_0 ,\skip_count_reg[19]_i_1_n_1 ,\skip_count_reg[19]_i_1_n_2 ,\skip_count_reg[19]_i_1_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[19]_i_1_n_4 ,\skip_count_reg[19]_i_1_n_5 ,\skip_count_reg[19]_i_1_n_6 ,\skip_count_reg[19]_i_1_n_7 }),
        .S(skip_flat[19:16]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[1] 
       (.C(clk),
        .CE(skip1),
        .D(\skip_count_reg[3]_i_1_n_6 ),
        .Q(skip_flat[1]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[20] 
       (.C(clk),
        .CE(skip1),
        .D(\skip_count_reg[23]_i_1_n_7 ),
        .Q(skip_flat[20]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[21] 
       (.C(clk),
        .CE(skip1),
        .D(\skip_count_reg[23]_i_1_n_6 ),
        .Q(skip_flat[21]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[22] 
       (.C(clk),
        .CE(skip1),
        .D(\skip_count_reg[23]_i_1_n_5 ),
        .Q(skip_flat[22]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[23] 
       (.C(clk),
        .CE(skip1),
        .D(\skip_count_reg[23]_i_1_n_4 ),
        .Q(skip_flat[23]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[23]_i_1 
       (.CI(\skip_count_reg[19]_i_1_n_0 ),
        .CO({\skip_count_reg[23]_i_1_n_0 ,\skip_count_reg[23]_i_1_n_1 ,\skip_count_reg[23]_i_1_n_2 ,\skip_count_reg[23]_i_1_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[23]_i_1_n_4 ,\skip_count_reg[23]_i_1_n_5 ,\skip_count_reg[23]_i_1_n_6 ,\skip_count_reg[23]_i_1_n_7 }),
        .S(skip_flat[23:20]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[24] 
       (.C(clk),
        .CE(skip1),
        .D(\skip_count_reg[27]_i_1_n_7 ),
        .Q(skip_flat[24]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[25] 
       (.C(clk),
        .CE(skip1),
        .D(\skip_count_reg[27]_i_1_n_6 ),
        .Q(skip_flat[25]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[26] 
       (.C(clk),
        .CE(skip1),
        .D(\skip_count_reg[27]_i_1_n_5 ),
        .Q(skip_flat[26]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[27] 
       (.C(clk),
        .CE(skip1),
        .D(\skip_count_reg[27]_i_1_n_4 ),
        .Q(skip_flat[27]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[27]_i_1 
       (.CI(\skip_count_reg[23]_i_1_n_0 ),
        .CO({\skip_count_reg[27]_i_1_n_0 ,\skip_count_reg[27]_i_1_n_1 ,\skip_count_reg[27]_i_1_n_2 ,\skip_count_reg[27]_i_1_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[27]_i_1_n_4 ,\skip_count_reg[27]_i_1_n_5 ,\skip_count_reg[27]_i_1_n_6 ,\skip_count_reg[27]_i_1_n_7 }),
        .S(skip_flat[27:24]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[28] 
       (.C(clk),
        .CE(skip1),
        .D(\skip_count_reg[31]_i_1_n_7 ),
        .Q(skip_flat[28]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[29] 
       (.C(clk),
        .CE(skip1),
        .D(\skip_count_reg[31]_i_1_n_6 ),
        .Q(skip_flat[29]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[2] 
       (.C(clk),
        .CE(skip1),
        .D(\skip_count_reg[3]_i_1_n_5 ),
        .Q(skip_flat[2]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[30] 
       (.C(clk),
        .CE(skip1),
        .D(\skip_count_reg[31]_i_1_n_5 ),
        .Q(skip_flat[30]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[31] 
       (.C(clk),
        .CE(skip1),
        .D(\skip_count_reg[31]_i_1_n_4 ),
        .Q(skip_flat[31]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[31]_i_1 
       (.CI(\skip_count_reg[27]_i_1_n_0 ),
        .CO({\NLW_skip_count_reg[31]_i_1_CO_UNCONNECTED [3],\skip_count_reg[31]_i_1_n_1 ,\skip_count_reg[31]_i_1_n_2 ,\skip_count_reg[31]_i_1_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[31]_i_1_n_4 ,\skip_count_reg[31]_i_1_n_5 ,\skip_count_reg[31]_i_1_n_6 ,\skip_count_reg[31]_i_1_n_7 }),
        .S(skip_flat[31:28]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[3] 
       (.C(clk),
        .CE(skip1),
        .D(\skip_count_reg[3]_i_1_n_4 ),
        .Q(skip_flat[3]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[3]_i_1 
       (.CI(1'b0),
        .CO({\skip_count_reg[3]_i_1_n_0 ,\skip_count_reg[3]_i_1_n_1 ,\skip_count_reg[3]_i_1_n_2 ,\skip_count_reg[3]_i_1_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b1}),
        .O({\skip_count_reg[3]_i_1_n_4 ,\skip_count_reg[3]_i_1_n_5 ,\skip_count_reg[3]_i_1_n_6 ,\skip_count_reg[3]_i_1_n_7 }),
        .S({skip_flat[3:1],\skip_count[3]_i_2_n_0 }));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[4] 
       (.C(clk),
        .CE(skip1),
        .D(\skip_count_reg[7]_i_1_n_7 ),
        .Q(skip_flat[4]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[5] 
       (.C(clk),
        .CE(skip1),
        .D(\skip_count_reg[7]_i_1_n_6 ),
        .Q(skip_flat[5]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[6] 
       (.C(clk),
        .CE(skip1),
        .D(\skip_count_reg[7]_i_1_n_5 ),
        .Q(skip_flat[6]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[7] 
       (.C(clk),
        .CE(skip1),
        .D(\skip_count_reg[7]_i_1_n_4 ),
        .Q(skip_flat[7]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[7]_i_1 
       (.CI(\skip_count_reg[3]_i_1_n_0 ),
        .CO({\skip_count_reg[7]_i_1_n_0 ,\skip_count_reg[7]_i_1_n_1 ,\skip_count_reg[7]_i_1_n_2 ,\skip_count_reg[7]_i_1_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[7]_i_1_n_4 ,\skip_count_reg[7]_i_1_n_5 ,\skip_count_reg[7]_i_1_n_6 ,\skip_count_reg[7]_i_1_n_7 }),
        .S(skip_flat[7:4]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[8] 
       (.C(clk),
        .CE(skip1),
        .D(\skip_count_reg[11]_i_1_n_7 ),
        .Q(skip_flat[8]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[9] 
       (.C(clk),
        .CE(skip1),
        .D(\skip_count_reg[11]_i_1_n_6 ),
        .Q(skip_flat[9]),
        .R(RSTP));
  FDRE v_q_reg
       (.C(clk),
        .CE(1'b1),
        .D(pe_valid),
        .Q(\g_pe[7].u_mac/v_q ),
        .R(rst));
  FDRE zero_q_reg
       (.C(clk),
        .CE(1'b1),
        .D(zero_in),
        .Q(zero_q_0),
        .R(rst));
endmodule

(* ORIG_REF_NAME = "sparse_mac" *) 
module sparse_mac_1
   (acc_flat,
    zero_q,
    skip_flat,
    rst,
    ce0,
    clk,
    ld_0,
    RSTP,
    rdata,
    acc_reg_0,
    skip10,
    zero_in_7);
  output [31:0]acc_flat;
  output zero_q;
  output [31:0]skip_flat;
  input rst;
  input ce0;
  input clk;
  input ld_0;
  input RSTP;
  input [7:0]rdata;
  input [7:0]acc_reg_0;
  input skip10;
  input zero_in_7;

  wire RSTP;
  wire [31:0]acc_flat;
  wire [7:0]acc_reg_0;
  wire ce0;
  wire ce1_reg_n_0;
  wire clk;
  wire ld_0;
  wire [7:0]rdata;
  wire rst;
  wire skip10;
  wire skip1_reg_n_0;
  wire \skip_count[3]_i_2__0_n_0 ;
  wire \skip_count_reg[11]_i_1__0_n_0 ;
  wire \skip_count_reg[11]_i_1__0_n_1 ;
  wire \skip_count_reg[11]_i_1__0_n_2 ;
  wire \skip_count_reg[11]_i_1__0_n_3 ;
  wire \skip_count_reg[11]_i_1__0_n_4 ;
  wire \skip_count_reg[11]_i_1__0_n_5 ;
  wire \skip_count_reg[11]_i_1__0_n_6 ;
  wire \skip_count_reg[11]_i_1__0_n_7 ;
  wire \skip_count_reg[15]_i_1__0_n_0 ;
  wire \skip_count_reg[15]_i_1__0_n_1 ;
  wire \skip_count_reg[15]_i_1__0_n_2 ;
  wire \skip_count_reg[15]_i_1__0_n_3 ;
  wire \skip_count_reg[15]_i_1__0_n_4 ;
  wire \skip_count_reg[15]_i_1__0_n_5 ;
  wire \skip_count_reg[15]_i_1__0_n_6 ;
  wire \skip_count_reg[15]_i_1__0_n_7 ;
  wire \skip_count_reg[19]_i_1__0_n_0 ;
  wire \skip_count_reg[19]_i_1__0_n_1 ;
  wire \skip_count_reg[19]_i_1__0_n_2 ;
  wire \skip_count_reg[19]_i_1__0_n_3 ;
  wire \skip_count_reg[19]_i_1__0_n_4 ;
  wire \skip_count_reg[19]_i_1__0_n_5 ;
  wire \skip_count_reg[19]_i_1__0_n_6 ;
  wire \skip_count_reg[19]_i_1__0_n_7 ;
  wire \skip_count_reg[23]_i_1__0_n_0 ;
  wire \skip_count_reg[23]_i_1__0_n_1 ;
  wire \skip_count_reg[23]_i_1__0_n_2 ;
  wire \skip_count_reg[23]_i_1__0_n_3 ;
  wire \skip_count_reg[23]_i_1__0_n_4 ;
  wire \skip_count_reg[23]_i_1__0_n_5 ;
  wire \skip_count_reg[23]_i_1__0_n_6 ;
  wire \skip_count_reg[23]_i_1__0_n_7 ;
  wire \skip_count_reg[27]_i_1__0_n_0 ;
  wire \skip_count_reg[27]_i_1__0_n_1 ;
  wire \skip_count_reg[27]_i_1__0_n_2 ;
  wire \skip_count_reg[27]_i_1__0_n_3 ;
  wire \skip_count_reg[27]_i_1__0_n_4 ;
  wire \skip_count_reg[27]_i_1__0_n_5 ;
  wire \skip_count_reg[27]_i_1__0_n_6 ;
  wire \skip_count_reg[27]_i_1__0_n_7 ;
  wire \skip_count_reg[31]_i_1__0_n_1 ;
  wire \skip_count_reg[31]_i_1__0_n_2 ;
  wire \skip_count_reg[31]_i_1__0_n_3 ;
  wire \skip_count_reg[31]_i_1__0_n_4 ;
  wire \skip_count_reg[31]_i_1__0_n_5 ;
  wire \skip_count_reg[31]_i_1__0_n_6 ;
  wire \skip_count_reg[31]_i_1__0_n_7 ;
  wire \skip_count_reg[3]_i_1__0_n_0 ;
  wire \skip_count_reg[3]_i_1__0_n_1 ;
  wire \skip_count_reg[3]_i_1__0_n_2 ;
  wire \skip_count_reg[3]_i_1__0_n_3 ;
  wire \skip_count_reg[3]_i_1__0_n_4 ;
  wire \skip_count_reg[3]_i_1__0_n_5 ;
  wire \skip_count_reg[3]_i_1__0_n_6 ;
  wire \skip_count_reg[3]_i_1__0_n_7 ;
  wire \skip_count_reg[7]_i_1__0_n_0 ;
  wire \skip_count_reg[7]_i_1__0_n_1 ;
  wire \skip_count_reg[7]_i_1__0_n_2 ;
  wire \skip_count_reg[7]_i_1__0_n_3 ;
  wire \skip_count_reg[7]_i_1__0_n_4 ;
  wire \skip_count_reg[7]_i_1__0_n_5 ;
  wire \skip_count_reg[7]_i_1__0_n_6 ;
  wire \skip_count_reg[7]_i_1__0_n_7 ;
  wire [31:0]skip_flat;
  wire zero_in_7;
  wire zero_q;
  wire NLW_acc_reg_CARRYCASCOUT_UNCONNECTED;
  wire NLW_acc_reg_MULTSIGNOUT_UNCONNECTED;
  wire NLW_acc_reg_OVERFLOW_UNCONNECTED;
  wire NLW_acc_reg_PATTERNBDETECT_UNCONNECTED;
  wire NLW_acc_reg_PATTERNDETECT_UNCONNECTED;
  wire NLW_acc_reg_UNDERFLOW_UNCONNECTED;
  wire [29:0]NLW_acc_reg_ACOUT_UNCONNECTED;
  wire [17:0]NLW_acc_reg_BCOUT_UNCONNECTED;
  wire [3:0]NLW_acc_reg_CARRYOUT_UNCONNECTED;
  wire [47:32]NLW_acc_reg_P_UNCONNECTED;
  wire [47:0]NLW_acc_reg_PCOUT_UNCONNECTED;
  wire [3:3]\NLW_skip_count_reg[31]_i_1__0_CO_UNCONNECTED ;

  DSP48E1 #(
    .ACASCREG(1),
    .ADREG(1),
    .ALUMODEREG(0),
    .AREG(1),
    .AUTORESET_PATDET("NO_RESET"),
    .A_INPUT("DIRECT"),
    .BCASCREG(1),
    .BREG(1),
    .B_INPUT("DIRECT"),
    .CARRYINREG(0),
    .CARRYINSELREG(0),
    .CREG(1),
    .DREG(1),
    .INMODEREG(0),
    .MASK(48'h3FFFFFFFFFFF),
    .MREG(1),
    .OPMODEREG(0),
    .PATTERN(48'h000000000000),
    .PREG(1),
    .SEL_MASK("MASK"),
    .SEL_PATTERN("PATTERN"),
    .USE_DPORT("FALSE"),
    .USE_MULT("MULTIPLY"),
    .USE_PATTERN_DETECT("NO_PATDET"),
    .USE_SIMD("ONE48")) 
    acc_reg
       (.A({acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0}),
        .ACIN({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0}),
        .ACOUT(NLW_acc_reg_ACOUT_UNCONNECTED[29:0]),
        .ALUMODE({1'b0,1'b0,1'b0,1'b0}),
        .B({rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata}),
        .BCIN({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0}),
        .BCOUT(NLW_acc_reg_BCOUT_UNCONNECTED[17:0]),
        .C({1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1}),
        .CARRYCASCIN(1'b0),
        .CARRYCASCOUT(NLW_acc_reg_CARRYCASCOUT_UNCONNECTED),
        .CARRYIN(1'b0),
        .CARRYINSEL({1'b0,1'b0,1'b0}),
        .CARRYOUT(NLW_acc_reg_CARRYOUT_UNCONNECTED[3:0]),
        .CEA1(1'b0),
        .CEA2(ld_0),
        .CEAD(1'b0),
        .CEALUMODE(1'b0),
        .CEB1(1'b0),
        .CEB2(ld_0),
        .CEC(1'b0),
        .CECARRYIN(1'b0),
        .CECTRL(1'b0),
        .CED(1'b0),
        .CEINMODE(1'b0),
        .CEM(ce0),
        .CEP(ce1_reg_n_0),
        .CLK(clk),
        .D({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0}),
        .INMODE({1'b0,1'b0,1'b0,1'b0,1'b0}),
        .MULTSIGNIN(1'b0),
        .MULTSIGNOUT(NLW_acc_reg_MULTSIGNOUT_UNCONNECTED),
        .OPMODE({1'b0,1'b1,1'b0,1'b0,1'b1,1'b0,1'b1}),
        .OVERFLOW(NLW_acc_reg_OVERFLOW_UNCONNECTED),
        .P({NLW_acc_reg_P_UNCONNECTED[47:32],acc_flat}),
        .PATTERNBDETECT(NLW_acc_reg_PATTERNBDETECT_UNCONNECTED),
        .PATTERNDETECT(NLW_acc_reg_PATTERNDETECT_UNCONNECTED),
        .PCIN({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0}),
        .PCOUT(NLW_acc_reg_PCOUT_UNCONNECTED[47:0]),
        .RSTA(rst),
        .RSTALLCARRYIN(1'b0),
        .RSTALUMODE(1'b0),
        .RSTB(rst),
        .RSTC(1'b0),
        .RSTCTRL(1'b0),
        .RSTD(1'b0),
        .RSTINMODE(1'b0),
        .RSTM(rst),
        .RSTP(RSTP),
        .UNDERFLOW(NLW_acc_reg_UNDERFLOW_UNCONNECTED));
  FDRE ce1_reg
       (.C(clk),
        .CE(1'b1),
        .D(ce0),
        .Q(ce1_reg_n_0),
        .R(rst));
  FDRE skip1_reg
       (.C(clk),
        .CE(1'b1),
        .D(skip10),
        .Q(skip1_reg_n_0),
        .R(rst));
  LUT1 #(
    .INIT(2'h1)) 
    \skip_count[3]_i_2__0 
       (.I0(skip_flat[0]),
        .O(\skip_count[3]_i_2__0_n_0 ));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[0] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[3]_i_1__0_n_7 ),
        .Q(skip_flat[0]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[10] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[11]_i_1__0_n_5 ),
        .Q(skip_flat[10]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[11] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[11]_i_1__0_n_4 ),
        .Q(skip_flat[11]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[11]_i_1__0 
       (.CI(\skip_count_reg[7]_i_1__0_n_0 ),
        .CO({\skip_count_reg[11]_i_1__0_n_0 ,\skip_count_reg[11]_i_1__0_n_1 ,\skip_count_reg[11]_i_1__0_n_2 ,\skip_count_reg[11]_i_1__0_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[11]_i_1__0_n_4 ,\skip_count_reg[11]_i_1__0_n_5 ,\skip_count_reg[11]_i_1__0_n_6 ,\skip_count_reg[11]_i_1__0_n_7 }),
        .S(skip_flat[11:8]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[12] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[15]_i_1__0_n_7 ),
        .Q(skip_flat[12]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[13] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[15]_i_1__0_n_6 ),
        .Q(skip_flat[13]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[14] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[15]_i_1__0_n_5 ),
        .Q(skip_flat[14]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[15] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[15]_i_1__0_n_4 ),
        .Q(skip_flat[15]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[15]_i_1__0 
       (.CI(\skip_count_reg[11]_i_1__0_n_0 ),
        .CO({\skip_count_reg[15]_i_1__0_n_0 ,\skip_count_reg[15]_i_1__0_n_1 ,\skip_count_reg[15]_i_1__0_n_2 ,\skip_count_reg[15]_i_1__0_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[15]_i_1__0_n_4 ,\skip_count_reg[15]_i_1__0_n_5 ,\skip_count_reg[15]_i_1__0_n_6 ,\skip_count_reg[15]_i_1__0_n_7 }),
        .S(skip_flat[15:12]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[16] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[19]_i_1__0_n_7 ),
        .Q(skip_flat[16]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[17] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[19]_i_1__0_n_6 ),
        .Q(skip_flat[17]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[18] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[19]_i_1__0_n_5 ),
        .Q(skip_flat[18]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[19] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[19]_i_1__0_n_4 ),
        .Q(skip_flat[19]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[19]_i_1__0 
       (.CI(\skip_count_reg[15]_i_1__0_n_0 ),
        .CO({\skip_count_reg[19]_i_1__0_n_0 ,\skip_count_reg[19]_i_1__0_n_1 ,\skip_count_reg[19]_i_1__0_n_2 ,\skip_count_reg[19]_i_1__0_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[19]_i_1__0_n_4 ,\skip_count_reg[19]_i_1__0_n_5 ,\skip_count_reg[19]_i_1__0_n_6 ,\skip_count_reg[19]_i_1__0_n_7 }),
        .S(skip_flat[19:16]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[1] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[3]_i_1__0_n_6 ),
        .Q(skip_flat[1]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[20] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[23]_i_1__0_n_7 ),
        .Q(skip_flat[20]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[21] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[23]_i_1__0_n_6 ),
        .Q(skip_flat[21]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[22] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[23]_i_1__0_n_5 ),
        .Q(skip_flat[22]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[23] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[23]_i_1__0_n_4 ),
        .Q(skip_flat[23]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[23]_i_1__0 
       (.CI(\skip_count_reg[19]_i_1__0_n_0 ),
        .CO({\skip_count_reg[23]_i_1__0_n_0 ,\skip_count_reg[23]_i_1__0_n_1 ,\skip_count_reg[23]_i_1__0_n_2 ,\skip_count_reg[23]_i_1__0_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[23]_i_1__0_n_4 ,\skip_count_reg[23]_i_1__0_n_5 ,\skip_count_reg[23]_i_1__0_n_6 ,\skip_count_reg[23]_i_1__0_n_7 }),
        .S(skip_flat[23:20]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[24] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[27]_i_1__0_n_7 ),
        .Q(skip_flat[24]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[25] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[27]_i_1__0_n_6 ),
        .Q(skip_flat[25]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[26] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[27]_i_1__0_n_5 ),
        .Q(skip_flat[26]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[27] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[27]_i_1__0_n_4 ),
        .Q(skip_flat[27]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[27]_i_1__0 
       (.CI(\skip_count_reg[23]_i_1__0_n_0 ),
        .CO({\skip_count_reg[27]_i_1__0_n_0 ,\skip_count_reg[27]_i_1__0_n_1 ,\skip_count_reg[27]_i_1__0_n_2 ,\skip_count_reg[27]_i_1__0_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[27]_i_1__0_n_4 ,\skip_count_reg[27]_i_1__0_n_5 ,\skip_count_reg[27]_i_1__0_n_6 ,\skip_count_reg[27]_i_1__0_n_7 }),
        .S(skip_flat[27:24]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[28] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[31]_i_1__0_n_7 ),
        .Q(skip_flat[28]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[29] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[31]_i_1__0_n_6 ),
        .Q(skip_flat[29]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[2] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[3]_i_1__0_n_5 ),
        .Q(skip_flat[2]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[30] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[31]_i_1__0_n_5 ),
        .Q(skip_flat[30]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[31] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[31]_i_1__0_n_4 ),
        .Q(skip_flat[31]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[31]_i_1__0 
       (.CI(\skip_count_reg[27]_i_1__0_n_0 ),
        .CO({\NLW_skip_count_reg[31]_i_1__0_CO_UNCONNECTED [3],\skip_count_reg[31]_i_1__0_n_1 ,\skip_count_reg[31]_i_1__0_n_2 ,\skip_count_reg[31]_i_1__0_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[31]_i_1__0_n_4 ,\skip_count_reg[31]_i_1__0_n_5 ,\skip_count_reg[31]_i_1__0_n_6 ,\skip_count_reg[31]_i_1__0_n_7 }),
        .S(skip_flat[31:28]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[3] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[3]_i_1__0_n_4 ),
        .Q(skip_flat[3]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[3]_i_1__0 
       (.CI(1'b0),
        .CO({\skip_count_reg[3]_i_1__0_n_0 ,\skip_count_reg[3]_i_1__0_n_1 ,\skip_count_reg[3]_i_1__0_n_2 ,\skip_count_reg[3]_i_1__0_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b1}),
        .O({\skip_count_reg[3]_i_1__0_n_4 ,\skip_count_reg[3]_i_1__0_n_5 ,\skip_count_reg[3]_i_1__0_n_6 ,\skip_count_reg[3]_i_1__0_n_7 }),
        .S({skip_flat[3:1],\skip_count[3]_i_2__0_n_0 }));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[4] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[7]_i_1__0_n_7 ),
        .Q(skip_flat[4]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[5] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[7]_i_1__0_n_6 ),
        .Q(skip_flat[5]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[6] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[7]_i_1__0_n_5 ),
        .Q(skip_flat[6]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[7] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[7]_i_1__0_n_4 ),
        .Q(skip_flat[7]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[7]_i_1__0 
       (.CI(\skip_count_reg[3]_i_1__0_n_0 ),
        .CO({\skip_count_reg[7]_i_1__0_n_0 ,\skip_count_reg[7]_i_1__0_n_1 ,\skip_count_reg[7]_i_1__0_n_2 ,\skip_count_reg[7]_i_1__0_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[7]_i_1__0_n_4 ,\skip_count_reg[7]_i_1__0_n_5 ,\skip_count_reg[7]_i_1__0_n_6 ,\skip_count_reg[7]_i_1__0_n_7 }),
        .S(skip_flat[7:4]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[8] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[11]_i_1__0_n_7 ),
        .Q(skip_flat[8]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[9] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[11]_i_1__0_n_6 ),
        .Q(skip_flat[9]),
        .R(RSTP));
  FDRE zero_q_reg
       (.C(clk),
        .CE(1'b1),
        .D(zero_in_7),
        .Q(zero_q),
        .R(rst));
endmodule

(* ORIG_REF_NAME = "sparse_mac" *) 
module sparse_mac_2
   (acc_flat,
    zero_q,
    skip_flat,
    rst,
    ce0,
    clk,
    ld_1,
    RSTP,
    rdata,
    acc_reg_0,
    skip10,
    zero_in_8);
  output [31:0]acc_flat;
  output zero_q;
  output [31:0]skip_flat;
  input rst;
  input ce0;
  input clk;
  input ld_1;
  input RSTP;
  input [7:0]rdata;
  input [7:0]acc_reg_0;
  input skip10;
  input zero_in_8;

  wire RSTP;
  wire [31:0]acc_flat;
  wire [7:0]acc_reg_0;
  wire ce0;
  wire ce1_reg_n_0;
  wire clk;
  wire ld_1;
  wire [7:0]rdata;
  wire rst;
  wire skip10;
  wire skip1_reg_n_0;
  wire \skip_count[3]_i_2__1_n_0 ;
  wire \skip_count_reg[11]_i_1__1_n_0 ;
  wire \skip_count_reg[11]_i_1__1_n_1 ;
  wire \skip_count_reg[11]_i_1__1_n_2 ;
  wire \skip_count_reg[11]_i_1__1_n_3 ;
  wire \skip_count_reg[11]_i_1__1_n_4 ;
  wire \skip_count_reg[11]_i_1__1_n_5 ;
  wire \skip_count_reg[11]_i_1__1_n_6 ;
  wire \skip_count_reg[11]_i_1__1_n_7 ;
  wire \skip_count_reg[15]_i_1__1_n_0 ;
  wire \skip_count_reg[15]_i_1__1_n_1 ;
  wire \skip_count_reg[15]_i_1__1_n_2 ;
  wire \skip_count_reg[15]_i_1__1_n_3 ;
  wire \skip_count_reg[15]_i_1__1_n_4 ;
  wire \skip_count_reg[15]_i_1__1_n_5 ;
  wire \skip_count_reg[15]_i_1__1_n_6 ;
  wire \skip_count_reg[15]_i_1__1_n_7 ;
  wire \skip_count_reg[19]_i_1__1_n_0 ;
  wire \skip_count_reg[19]_i_1__1_n_1 ;
  wire \skip_count_reg[19]_i_1__1_n_2 ;
  wire \skip_count_reg[19]_i_1__1_n_3 ;
  wire \skip_count_reg[19]_i_1__1_n_4 ;
  wire \skip_count_reg[19]_i_1__1_n_5 ;
  wire \skip_count_reg[19]_i_1__1_n_6 ;
  wire \skip_count_reg[19]_i_1__1_n_7 ;
  wire \skip_count_reg[23]_i_1__1_n_0 ;
  wire \skip_count_reg[23]_i_1__1_n_1 ;
  wire \skip_count_reg[23]_i_1__1_n_2 ;
  wire \skip_count_reg[23]_i_1__1_n_3 ;
  wire \skip_count_reg[23]_i_1__1_n_4 ;
  wire \skip_count_reg[23]_i_1__1_n_5 ;
  wire \skip_count_reg[23]_i_1__1_n_6 ;
  wire \skip_count_reg[23]_i_1__1_n_7 ;
  wire \skip_count_reg[27]_i_1__1_n_0 ;
  wire \skip_count_reg[27]_i_1__1_n_1 ;
  wire \skip_count_reg[27]_i_1__1_n_2 ;
  wire \skip_count_reg[27]_i_1__1_n_3 ;
  wire \skip_count_reg[27]_i_1__1_n_4 ;
  wire \skip_count_reg[27]_i_1__1_n_5 ;
  wire \skip_count_reg[27]_i_1__1_n_6 ;
  wire \skip_count_reg[27]_i_1__1_n_7 ;
  wire \skip_count_reg[31]_i_1__1_n_1 ;
  wire \skip_count_reg[31]_i_1__1_n_2 ;
  wire \skip_count_reg[31]_i_1__1_n_3 ;
  wire \skip_count_reg[31]_i_1__1_n_4 ;
  wire \skip_count_reg[31]_i_1__1_n_5 ;
  wire \skip_count_reg[31]_i_1__1_n_6 ;
  wire \skip_count_reg[31]_i_1__1_n_7 ;
  wire \skip_count_reg[3]_i_1__1_n_0 ;
  wire \skip_count_reg[3]_i_1__1_n_1 ;
  wire \skip_count_reg[3]_i_1__1_n_2 ;
  wire \skip_count_reg[3]_i_1__1_n_3 ;
  wire \skip_count_reg[3]_i_1__1_n_4 ;
  wire \skip_count_reg[3]_i_1__1_n_5 ;
  wire \skip_count_reg[3]_i_1__1_n_6 ;
  wire \skip_count_reg[3]_i_1__1_n_7 ;
  wire \skip_count_reg[7]_i_1__1_n_0 ;
  wire \skip_count_reg[7]_i_1__1_n_1 ;
  wire \skip_count_reg[7]_i_1__1_n_2 ;
  wire \skip_count_reg[7]_i_1__1_n_3 ;
  wire \skip_count_reg[7]_i_1__1_n_4 ;
  wire \skip_count_reg[7]_i_1__1_n_5 ;
  wire \skip_count_reg[7]_i_1__1_n_6 ;
  wire \skip_count_reg[7]_i_1__1_n_7 ;
  wire [31:0]skip_flat;
  wire zero_in_8;
  wire zero_q;
  wire NLW_acc_reg_CARRYCASCOUT_UNCONNECTED;
  wire NLW_acc_reg_MULTSIGNOUT_UNCONNECTED;
  wire NLW_acc_reg_OVERFLOW_UNCONNECTED;
  wire NLW_acc_reg_PATTERNBDETECT_UNCONNECTED;
  wire NLW_acc_reg_PATTERNDETECT_UNCONNECTED;
  wire NLW_acc_reg_UNDERFLOW_UNCONNECTED;
  wire [29:0]NLW_acc_reg_ACOUT_UNCONNECTED;
  wire [17:0]NLW_acc_reg_BCOUT_UNCONNECTED;
  wire [3:0]NLW_acc_reg_CARRYOUT_UNCONNECTED;
  wire [47:32]NLW_acc_reg_P_UNCONNECTED;
  wire [47:0]NLW_acc_reg_PCOUT_UNCONNECTED;
  wire [3:3]\NLW_skip_count_reg[31]_i_1__1_CO_UNCONNECTED ;

  DSP48E1 #(
    .ACASCREG(1),
    .ADREG(1),
    .ALUMODEREG(0),
    .AREG(1),
    .AUTORESET_PATDET("NO_RESET"),
    .A_INPUT("DIRECT"),
    .BCASCREG(1),
    .BREG(1),
    .B_INPUT("DIRECT"),
    .CARRYINREG(0),
    .CARRYINSELREG(0),
    .CREG(1),
    .DREG(1),
    .INMODEREG(0),
    .MASK(48'h3FFFFFFFFFFF),
    .MREG(1),
    .OPMODEREG(0),
    .PATTERN(48'h000000000000),
    .PREG(1),
    .SEL_MASK("MASK"),
    .SEL_PATTERN("PATTERN"),
    .USE_DPORT("FALSE"),
    .USE_MULT("MULTIPLY"),
    .USE_PATTERN_DETECT("NO_PATDET"),
    .USE_SIMD("ONE48")) 
    acc_reg
       (.A({acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0}),
        .ACIN({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0}),
        .ACOUT(NLW_acc_reg_ACOUT_UNCONNECTED[29:0]),
        .ALUMODE({1'b0,1'b0,1'b0,1'b0}),
        .B({rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata}),
        .BCIN({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0}),
        .BCOUT(NLW_acc_reg_BCOUT_UNCONNECTED[17:0]),
        .C({1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1}),
        .CARRYCASCIN(1'b0),
        .CARRYCASCOUT(NLW_acc_reg_CARRYCASCOUT_UNCONNECTED),
        .CARRYIN(1'b0),
        .CARRYINSEL({1'b0,1'b0,1'b0}),
        .CARRYOUT(NLW_acc_reg_CARRYOUT_UNCONNECTED[3:0]),
        .CEA1(1'b0),
        .CEA2(ld_1),
        .CEAD(1'b0),
        .CEALUMODE(1'b0),
        .CEB1(1'b0),
        .CEB2(ld_1),
        .CEC(1'b0),
        .CECARRYIN(1'b0),
        .CECTRL(1'b0),
        .CED(1'b0),
        .CEINMODE(1'b0),
        .CEM(ce0),
        .CEP(ce1_reg_n_0),
        .CLK(clk),
        .D({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0}),
        .INMODE({1'b0,1'b0,1'b0,1'b0,1'b0}),
        .MULTSIGNIN(1'b0),
        .MULTSIGNOUT(NLW_acc_reg_MULTSIGNOUT_UNCONNECTED),
        .OPMODE({1'b0,1'b1,1'b0,1'b0,1'b1,1'b0,1'b1}),
        .OVERFLOW(NLW_acc_reg_OVERFLOW_UNCONNECTED),
        .P({NLW_acc_reg_P_UNCONNECTED[47:32],acc_flat}),
        .PATTERNBDETECT(NLW_acc_reg_PATTERNBDETECT_UNCONNECTED),
        .PATTERNDETECT(NLW_acc_reg_PATTERNDETECT_UNCONNECTED),
        .PCIN({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0}),
        .PCOUT(NLW_acc_reg_PCOUT_UNCONNECTED[47:0]),
        .RSTA(rst),
        .RSTALLCARRYIN(1'b0),
        .RSTALUMODE(1'b0),
        .RSTB(rst),
        .RSTC(1'b0),
        .RSTCTRL(1'b0),
        .RSTD(1'b0),
        .RSTINMODE(1'b0),
        .RSTM(rst),
        .RSTP(RSTP),
        .UNDERFLOW(NLW_acc_reg_UNDERFLOW_UNCONNECTED));
  FDRE ce1_reg
       (.C(clk),
        .CE(1'b1),
        .D(ce0),
        .Q(ce1_reg_n_0),
        .R(rst));
  FDRE skip1_reg
       (.C(clk),
        .CE(1'b1),
        .D(skip10),
        .Q(skip1_reg_n_0),
        .R(rst));
  LUT1 #(
    .INIT(2'h1)) 
    \skip_count[3]_i_2__1 
       (.I0(skip_flat[0]),
        .O(\skip_count[3]_i_2__1_n_0 ));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[0] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[3]_i_1__1_n_7 ),
        .Q(skip_flat[0]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[10] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[11]_i_1__1_n_5 ),
        .Q(skip_flat[10]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[11] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[11]_i_1__1_n_4 ),
        .Q(skip_flat[11]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[11]_i_1__1 
       (.CI(\skip_count_reg[7]_i_1__1_n_0 ),
        .CO({\skip_count_reg[11]_i_1__1_n_0 ,\skip_count_reg[11]_i_1__1_n_1 ,\skip_count_reg[11]_i_1__1_n_2 ,\skip_count_reg[11]_i_1__1_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[11]_i_1__1_n_4 ,\skip_count_reg[11]_i_1__1_n_5 ,\skip_count_reg[11]_i_1__1_n_6 ,\skip_count_reg[11]_i_1__1_n_7 }),
        .S(skip_flat[11:8]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[12] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[15]_i_1__1_n_7 ),
        .Q(skip_flat[12]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[13] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[15]_i_1__1_n_6 ),
        .Q(skip_flat[13]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[14] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[15]_i_1__1_n_5 ),
        .Q(skip_flat[14]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[15] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[15]_i_1__1_n_4 ),
        .Q(skip_flat[15]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[15]_i_1__1 
       (.CI(\skip_count_reg[11]_i_1__1_n_0 ),
        .CO({\skip_count_reg[15]_i_1__1_n_0 ,\skip_count_reg[15]_i_1__1_n_1 ,\skip_count_reg[15]_i_1__1_n_2 ,\skip_count_reg[15]_i_1__1_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[15]_i_1__1_n_4 ,\skip_count_reg[15]_i_1__1_n_5 ,\skip_count_reg[15]_i_1__1_n_6 ,\skip_count_reg[15]_i_1__1_n_7 }),
        .S(skip_flat[15:12]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[16] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[19]_i_1__1_n_7 ),
        .Q(skip_flat[16]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[17] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[19]_i_1__1_n_6 ),
        .Q(skip_flat[17]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[18] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[19]_i_1__1_n_5 ),
        .Q(skip_flat[18]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[19] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[19]_i_1__1_n_4 ),
        .Q(skip_flat[19]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[19]_i_1__1 
       (.CI(\skip_count_reg[15]_i_1__1_n_0 ),
        .CO({\skip_count_reg[19]_i_1__1_n_0 ,\skip_count_reg[19]_i_1__1_n_1 ,\skip_count_reg[19]_i_1__1_n_2 ,\skip_count_reg[19]_i_1__1_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[19]_i_1__1_n_4 ,\skip_count_reg[19]_i_1__1_n_5 ,\skip_count_reg[19]_i_1__1_n_6 ,\skip_count_reg[19]_i_1__1_n_7 }),
        .S(skip_flat[19:16]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[1] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[3]_i_1__1_n_6 ),
        .Q(skip_flat[1]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[20] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[23]_i_1__1_n_7 ),
        .Q(skip_flat[20]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[21] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[23]_i_1__1_n_6 ),
        .Q(skip_flat[21]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[22] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[23]_i_1__1_n_5 ),
        .Q(skip_flat[22]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[23] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[23]_i_1__1_n_4 ),
        .Q(skip_flat[23]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[23]_i_1__1 
       (.CI(\skip_count_reg[19]_i_1__1_n_0 ),
        .CO({\skip_count_reg[23]_i_1__1_n_0 ,\skip_count_reg[23]_i_1__1_n_1 ,\skip_count_reg[23]_i_1__1_n_2 ,\skip_count_reg[23]_i_1__1_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[23]_i_1__1_n_4 ,\skip_count_reg[23]_i_1__1_n_5 ,\skip_count_reg[23]_i_1__1_n_6 ,\skip_count_reg[23]_i_1__1_n_7 }),
        .S(skip_flat[23:20]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[24] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[27]_i_1__1_n_7 ),
        .Q(skip_flat[24]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[25] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[27]_i_1__1_n_6 ),
        .Q(skip_flat[25]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[26] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[27]_i_1__1_n_5 ),
        .Q(skip_flat[26]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[27] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[27]_i_1__1_n_4 ),
        .Q(skip_flat[27]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[27]_i_1__1 
       (.CI(\skip_count_reg[23]_i_1__1_n_0 ),
        .CO({\skip_count_reg[27]_i_1__1_n_0 ,\skip_count_reg[27]_i_1__1_n_1 ,\skip_count_reg[27]_i_1__1_n_2 ,\skip_count_reg[27]_i_1__1_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[27]_i_1__1_n_4 ,\skip_count_reg[27]_i_1__1_n_5 ,\skip_count_reg[27]_i_1__1_n_6 ,\skip_count_reg[27]_i_1__1_n_7 }),
        .S(skip_flat[27:24]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[28] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[31]_i_1__1_n_7 ),
        .Q(skip_flat[28]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[29] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[31]_i_1__1_n_6 ),
        .Q(skip_flat[29]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[2] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[3]_i_1__1_n_5 ),
        .Q(skip_flat[2]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[30] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[31]_i_1__1_n_5 ),
        .Q(skip_flat[30]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[31] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[31]_i_1__1_n_4 ),
        .Q(skip_flat[31]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[31]_i_1__1 
       (.CI(\skip_count_reg[27]_i_1__1_n_0 ),
        .CO({\NLW_skip_count_reg[31]_i_1__1_CO_UNCONNECTED [3],\skip_count_reg[31]_i_1__1_n_1 ,\skip_count_reg[31]_i_1__1_n_2 ,\skip_count_reg[31]_i_1__1_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[31]_i_1__1_n_4 ,\skip_count_reg[31]_i_1__1_n_5 ,\skip_count_reg[31]_i_1__1_n_6 ,\skip_count_reg[31]_i_1__1_n_7 }),
        .S(skip_flat[31:28]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[3] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[3]_i_1__1_n_4 ),
        .Q(skip_flat[3]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[3]_i_1__1 
       (.CI(1'b0),
        .CO({\skip_count_reg[3]_i_1__1_n_0 ,\skip_count_reg[3]_i_1__1_n_1 ,\skip_count_reg[3]_i_1__1_n_2 ,\skip_count_reg[3]_i_1__1_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b1}),
        .O({\skip_count_reg[3]_i_1__1_n_4 ,\skip_count_reg[3]_i_1__1_n_5 ,\skip_count_reg[3]_i_1__1_n_6 ,\skip_count_reg[3]_i_1__1_n_7 }),
        .S({skip_flat[3:1],\skip_count[3]_i_2__1_n_0 }));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[4] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[7]_i_1__1_n_7 ),
        .Q(skip_flat[4]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[5] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[7]_i_1__1_n_6 ),
        .Q(skip_flat[5]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[6] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[7]_i_1__1_n_5 ),
        .Q(skip_flat[6]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[7] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[7]_i_1__1_n_4 ),
        .Q(skip_flat[7]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[7]_i_1__1 
       (.CI(\skip_count_reg[3]_i_1__1_n_0 ),
        .CO({\skip_count_reg[7]_i_1__1_n_0 ,\skip_count_reg[7]_i_1__1_n_1 ,\skip_count_reg[7]_i_1__1_n_2 ,\skip_count_reg[7]_i_1__1_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[7]_i_1__1_n_4 ,\skip_count_reg[7]_i_1__1_n_5 ,\skip_count_reg[7]_i_1__1_n_6 ,\skip_count_reg[7]_i_1__1_n_7 }),
        .S(skip_flat[7:4]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[8] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[11]_i_1__1_n_7 ),
        .Q(skip_flat[8]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[9] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[11]_i_1__1_n_6 ),
        .Q(skip_flat[9]),
        .R(RSTP));
  FDRE zero_q_reg
       (.C(clk),
        .CE(1'b1),
        .D(zero_in_8),
        .Q(zero_q),
        .R(rst));
endmodule

(* ORIG_REF_NAME = "sparse_mac" *) 
module sparse_mac_3
   (acc_flat,
    zero_q,
    skip_flat,
    rst,
    ce0,
    clk,
    ld_2,
    RSTP,
    rdata,
    acc_reg_0,
    skip10,
    zero_in_9);
  output [31:0]acc_flat;
  output zero_q;
  output [31:0]skip_flat;
  input rst;
  input ce0;
  input clk;
  input ld_2;
  input RSTP;
  input [7:0]rdata;
  input [7:0]acc_reg_0;
  input skip10;
  input zero_in_9;

  wire RSTP;
  wire [31:0]acc_flat;
  wire [7:0]acc_reg_0;
  wire ce0;
  wire ce1_reg_n_0;
  wire clk;
  wire ld_2;
  wire [7:0]rdata;
  wire rst;
  wire skip10;
  wire skip1_reg_n_0;
  wire \skip_count[3]_i_2__2_n_0 ;
  wire \skip_count_reg[11]_i_1__2_n_0 ;
  wire \skip_count_reg[11]_i_1__2_n_1 ;
  wire \skip_count_reg[11]_i_1__2_n_2 ;
  wire \skip_count_reg[11]_i_1__2_n_3 ;
  wire \skip_count_reg[11]_i_1__2_n_4 ;
  wire \skip_count_reg[11]_i_1__2_n_5 ;
  wire \skip_count_reg[11]_i_1__2_n_6 ;
  wire \skip_count_reg[11]_i_1__2_n_7 ;
  wire \skip_count_reg[15]_i_1__2_n_0 ;
  wire \skip_count_reg[15]_i_1__2_n_1 ;
  wire \skip_count_reg[15]_i_1__2_n_2 ;
  wire \skip_count_reg[15]_i_1__2_n_3 ;
  wire \skip_count_reg[15]_i_1__2_n_4 ;
  wire \skip_count_reg[15]_i_1__2_n_5 ;
  wire \skip_count_reg[15]_i_1__2_n_6 ;
  wire \skip_count_reg[15]_i_1__2_n_7 ;
  wire \skip_count_reg[19]_i_1__2_n_0 ;
  wire \skip_count_reg[19]_i_1__2_n_1 ;
  wire \skip_count_reg[19]_i_1__2_n_2 ;
  wire \skip_count_reg[19]_i_1__2_n_3 ;
  wire \skip_count_reg[19]_i_1__2_n_4 ;
  wire \skip_count_reg[19]_i_1__2_n_5 ;
  wire \skip_count_reg[19]_i_1__2_n_6 ;
  wire \skip_count_reg[19]_i_1__2_n_7 ;
  wire \skip_count_reg[23]_i_1__2_n_0 ;
  wire \skip_count_reg[23]_i_1__2_n_1 ;
  wire \skip_count_reg[23]_i_1__2_n_2 ;
  wire \skip_count_reg[23]_i_1__2_n_3 ;
  wire \skip_count_reg[23]_i_1__2_n_4 ;
  wire \skip_count_reg[23]_i_1__2_n_5 ;
  wire \skip_count_reg[23]_i_1__2_n_6 ;
  wire \skip_count_reg[23]_i_1__2_n_7 ;
  wire \skip_count_reg[27]_i_1__2_n_0 ;
  wire \skip_count_reg[27]_i_1__2_n_1 ;
  wire \skip_count_reg[27]_i_1__2_n_2 ;
  wire \skip_count_reg[27]_i_1__2_n_3 ;
  wire \skip_count_reg[27]_i_1__2_n_4 ;
  wire \skip_count_reg[27]_i_1__2_n_5 ;
  wire \skip_count_reg[27]_i_1__2_n_6 ;
  wire \skip_count_reg[27]_i_1__2_n_7 ;
  wire \skip_count_reg[31]_i_1__2_n_1 ;
  wire \skip_count_reg[31]_i_1__2_n_2 ;
  wire \skip_count_reg[31]_i_1__2_n_3 ;
  wire \skip_count_reg[31]_i_1__2_n_4 ;
  wire \skip_count_reg[31]_i_1__2_n_5 ;
  wire \skip_count_reg[31]_i_1__2_n_6 ;
  wire \skip_count_reg[31]_i_1__2_n_7 ;
  wire \skip_count_reg[3]_i_1__2_n_0 ;
  wire \skip_count_reg[3]_i_1__2_n_1 ;
  wire \skip_count_reg[3]_i_1__2_n_2 ;
  wire \skip_count_reg[3]_i_1__2_n_3 ;
  wire \skip_count_reg[3]_i_1__2_n_4 ;
  wire \skip_count_reg[3]_i_1__2_n_5 ;
  wire \skip_count_reg[3]_i_1__2_n_6 ;
  wire \skip_count_reg[3]_i_1__2_n_7 ;
  wire \skip_count_reg[7]_i_1__2_n_0 ;
  wire \skip_count_reg[7]_i_1__2_n_1 ;
  wire \skip_count_reg[7]_i_1__2_n_2 ;
  wire \skip_count_reg[7]_i_1__2_n_3 ;
  wire \skip_count_reg[7]_i_1__2_n_4 ;
  wire \skip_count_reg[7]_i_1__2_n_5 ;
  wire \skip_count_reg[7]_i_1__2_n_6 ;
  wire \skip_count_reg[7]_i_1__2_n_7 ;
  wire [31:0]skip_flat;
  wire zero_in_9;
  wire zero_q;
  wire NLW_acc_reg_CARRYCASCOUT_UNCONNECTED;
  wire NLW_acc_reg_MULTSIGNOUT_UNCONNECTED;
  wire NLW_acc_reg_OVERFLOW_UNCONNECTED;
  wire NLW_acc_reg_PATTERNBDETECT_UNCONNECTED;
  wire NLW_acc_reg_PATTERNDETECT_UNCONNECTED;
  wire NLW_acc_reg_UNDERFLOW_UNCONNECTED;
  wire [29:0]NLW_acc_reg_ACOUT_UNCONNECTED;
  wire [17:0]NLW_acc_reg_BCOUT_UNCONNECTED;
  wire [3:0]NLW_acc_reg_CARRYOUT_UNCONNECTED;
  wire [47:32]NLW_acc_reg_P_UNCONNECTED;
  wire [47:0]NLW_acc_reg_PCOUT_UNCONNECTED;
  wire [3:3]\NLW_skip_count_reg[31]_i_1__2_CO_UNCONNECTED ;

  DSP48E1 #(
    .ACASCREG(1),
    .ADREG(1),
    .ALUMODEREG(0),
    .AREG(1),
    .AUTORESET_PATDET("NO_RESET"),
    .A_INPUT("DIRECT"),
    .BCASCREG(1),
    .BREG(1),
    .B_INPUT("DIRECT"),
    .CARRYINREG(0),
    .CARRYINSELREG(0),
    .CREG(1),
    .DREG(1),
    .INMODEREG(0),
    .MASK(48'h3FFFFFFFFFFF),
    .MREG(1),
    .OPMODEREG(0),
    .PATTERN(48'h000000000000),
    .PREG(1),
    .SEL_MASK("MASK"),
    .SEL_PATTERN("PATTERN"),
    .USE_DPORT("FALSE"),
    .USE_MULT("MULTIPLY"),
    .USE_PATTERN_DETECT("NO_PATDET"),
    .USE_SIMD("ONE48")) 
    acc_reg
       (.A({acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0}),
        .ACIN({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0}),
        .ACOUT(NLW_acc_reg_ACOUT_UNCONNECTED[29:0]),
        .ALUMODE({1'b0,1'b0,1'b0,1'b0}),
        .B({rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata}),
        .BCIN({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0}),
        .BCOUT(NLW_acc_reg_BCOUT_UNCONNECTED[17:0]),
        .C({1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1}),
        .CARRYCASCIN(1'b0),
        .CARRYCASCOUT(NLW_acc_reg_CARRYCASCOUT_UNCONNECTED),
        .CARRYIN(1'b0),
        .CARRYINSEL({1'b0,1'b0,1'b0}),
        .CARRYOUT(NLW_acc_reg_CARRYOUT_UNCONNECTED[3:0]),
        .CEA1(1'b0),
        .CEA2(ld_2),
        .CEAD(1'b0),
        .CEALUMODE(1'b0),
        .CEB1(1'b0),
        .CEB2(ld_2),
        .CEC(1'b0),
        .CECARRYIN(1'b0),
        .CECTRL(1'b0),
        .CED(1'b0),
        .CEINMODE(1'b0),
        .CEM(ce0),
        .CEP(ce1_reg_n_0),
        .CLK(clk),
        .D({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0}),
        .INMODE({1'b0,1'b0,1'b0,1'b0,1'b0}),
        .MULTSIGNIN(1'b0),
        .MULTSIGNOUT(NLW_acc_reg_MULTSIGNOUT_UNCONNECTED),
        .OPMODE({1'b0,1'b1,1'b0,1'b0,1'b1,1'b0,1'b1}),
        .OVERFLOW(NLW_acc_reg_OVERFLOW_UNCONNECTED),
        .P({NLW_acc_reg_P_UNCONNECTED[47:32],acc_flat}),
        .PATTERNBDETECT(NLW_acc_reg_PATTERNBDETECT_UNCONNECTED),
        .PATTERNDETECT(NLW_acc_reg_PATTERNDETECT_UNCONNECTED),
        .PCIN({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0}),
        .PCOUT(NLW_acc_reg_PCOUT_UNCONNECTED[47:0]),
        .RSTA(rst),
        .RSTALLCARRYIN(1'b0),
        .RSTALUMODE(1'b0),
        .RSTB(rst),
        .RSTC(1'b0),
        .RSTCTRL(1'b0),
        .RSTD(1'b0),
        .RSTINMODE(1'b0),
        .RSTM(rst),
        .RSTP(RSTP),
        .UNDERFLOW(NLW_acc_reg_UNDERFLOW_UNCONNECTED));
  FDRE ce1_reg
       (.C(clk),
        .CE(1'b1),
        .D(ce0),
        .Q(ce1_reg_n_0),
        .R(rst));
  FDRE skip1_reg
       (.C(clk),
        .CE(1'b1),
        .D(skip10),
        .Q(skip1_reg_n_0),
        .R(rst));
  LUT1 #(
    .INIT(2'h1)) 
    \skip_count[3]_i_2__2 
       (.I0(skip_flat[0]),
        .O(\skip_count[3]_i_2__2_n_0 ));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[0] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[3]_i_1__2_n_7 ),
        .Q(skip_flat[0]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[10] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[11]_i_1__2_n_5 ),
        .Q(skip_flat[10]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[11] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[11]_i_1__2_n_4 ),
        .Q(skip_flat[11]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[11]_i_1__2 
       (.CI(\skip_count_reg[7]_i_1__2_n_0 ),
        .CO({\skip_count_reg[11]_i_1__2_n_0 ,\skip_count_reg[11]_i_1__2_n_1 ,\skip_count_reg[11]_i_1__2_n_2 ,\skip_count_reg[11]_i_1__2_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[11]_i_1__2_n_4 ,\skip_count_reg[11]_i_1__2_n_5 ,\skip_count_reg[11]_i_1__2_n_6 ,\skip_count_reg[11]_i_1__2_n_7 }),
        .S(skip_flat[11:8]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[12] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[15]_i_1__2_n_7 ),
        .Q(skip_flat[12]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[13] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[15]_i_1__2_n_6 ),
        .Q(skip_flat[13]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[14] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[15]_i_1__2_n_5 ),
        .Q(skip_flat[14]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[15] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[15]_i_1__2_n_4 ),
        .Q(skip_flat[15]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[15]_i_1__2 
       (.CI(\skip_count_reg[11]_i_1__2_n_0 ),
        .CO({\skip_count_reg[15]_i_1__2_n_0 ,\skip_count_reg[15]_i_1__2_n_1 ,\skip_count_reg[15]_i_1__2_n_2 ,\skip_count_reg[15]_i_1__2_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[15]_i_1__2_n_4 ,\skip_count_reg[15]_i_1__2_n_5 ,\skip_count_reg[15]_i_1__2_n_6 ,\skip_count_reg[15]_i_1__2_n_7 }),
        .S(skip_flat[15:12]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[16] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[19]_i_1__2_n_7 ),
        .Q(skip_flat[16]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[17] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[19]_i_1__2_n_6 ),
        .Q(skip_flat[17]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[18] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[19]_i_1__2_n_5 ),
        .Q(skip_flat[18]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[19] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[19]_i_1__2_n_4 ),
        .Q(skip_flat[19]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[19]_i_1__2 
       (.CI(\skip_count_reg[15]_i_1__2_n_0 ),
        .CO({\skip_count_reg[19]_i_1__2_n_0 ,\skip_count_reg[19]_i_1__2_n_1 ,\skip_count_reg[19]_i_1__2_n_2 ,\skip_count_reg[19]_i_1__2_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[19]_i_1__2_n_4 ,\skip_count_reg[19]_i_1__2_n_5 ,\skip_count_reg[19]_i_1__2_n_6 ,\skip_count_reg[19]_i_1__2_n_7 }),
        .S(skip_flat[19:16]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[1] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[3]_i_1__2_n_6 ),
        .Q(skip_flat[1]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[20] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[23]_i_1__2_n_7 ),
        .Q(skip_flat[20]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[21] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[23]_i_1__2_n_6 ),
        .Q(skip_flat[21]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[22] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[23]_i_1__2_n_5 ),
        .Q(skip_flat[22]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[23] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[23]_i_1__2_n_4 ),
        .Q(skip_flat[23]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[23]_i_1__2 
       (.CI(\skip_count_reg[19]_i_1__2_n_0 ),
        .CO({\skip_count_reg[23]_i_1__2_n_0 ,\skip_count_reg[23]_i_1__2_n_1 ,\skip_count_reg[23]_i_1__2_n_2 ,\skip_count_reg[23]_i_1__2_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[23]_i_1__2_n_4 ,\skip_count_reg[23]_i_1__2_n_5 ,\skip_count_reg[23]_i_1__2_n_6 ,\skip_count_reg[23]_i_1__2_n_7 }),
        .S(skip_flat[23:20]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[24] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[27]_i_1__2_n_7 ),
        .Q(skip_flat[24]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[25] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[27]_i_1__2_n_6 ),
        .Q(skip_flat[25]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[26] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[27]_i_1__2_n_5 ),
        .Q(skip_flat[26]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[27] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[27]_i_1__2_n_4 ),
        .Q(skip_flat[27]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[27]_i_1__2 
       (.CI(\skip_count_reg[23]_i_1__2_n_0 ),
        .CO({\skip_count_reg[27]_i_1__2_n_0 ,\skip_count_reg[27]_i_1__2_n_1 ,\skip_count_reg[27]_i_1__2_n_2 ,\skip_count_reg[27]_i_1__2_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[27]_i_1__2_n_4 ,\skip_count_reg[27]_i_1__2_n_5 ,\skip_count_reg[27]_i_1__2_n_6 ,\skip_count_reg[27]_i_1__2_n_7 }),
        .S(skip_flat[27:24]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[28] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[31]_i_1__2_n_7 ),
        .Q(skip_flat[28]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[29] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[31]_i_1__2_n_6 ),
        .Q(skip_flat[29]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[2] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[3]_i_1__2_n_5 ),
        .Q(skip_flat[2]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[30] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[31]_i_1__2_n_5 ),
        .Q(skip_flat[30]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[31] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[31]_i_1__2_n_4 ),
        .Q(skip_flat[31]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[31]_i_1__2 
       (.CI(\skip_count_reg[27]_i_1__2_n_0 ),
        .CO({\NLW_skip_count_reg[31]_i_1__2_CO_UNCONNECTED [3],\skip_count_reg[31]_i_1__2_n_1 ,\skip_count_reg[31]_i_1__2_n_2 ,\skip_count_reg[31]_i_1__2_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[31]_i_1__2_n_4 ,\skip_count_reg[31]_i_1__2_n_5 ,\skip_count_reg[31]_i_1__2_n_6 ,\skip_count_reg[31]_i_1__2_n_7 }),
        .S(skip_flat[31:28]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[3] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[3]_i_1__2_n_4 ),
        .Q(skip_flat[3]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[3]_i_1__2 
       (.CI(1'b0),
        .CO({\skip_count_reg[3]_i_1__2_n_0 ,\skip_count_reg[3]_i_1__2_n_1 ,\skip_count_reg[3]_i_1__2_n_2 ,\skip_count_reg[3]_i_1__2_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b1}),
        .O({\skip_count_reg[3]_i_1__2_n_4 ,\skip_count_reg[3]_i_1__2_n_5 ,\skip_count_reg[3]_i_1__2_n_6 ,\skip_count_reg[3]_i_1__2_n_7 }),
        .S({skip_flat[3:1],\skip_count[3]_i_2__2_n_0 }));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[4] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[7]_i_1__2_n_7 ),
        .Q(skip_flat[4]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[5] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[7]_i_1__2_n_6 ),
        .Q(skip_flat[5]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[6] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[7]_i_1__2_n_5 ),
        .Q(skip_flat[6]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[7] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[7]_i_1__2_n_4 ),
        .Q(skip_flat[7]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[7]_i_1__2 
       (.CI(\skip_count_reg[3]_i_1__2_n_0 ),
        .CO({\skip_count_reg[7]_i_1__2_n_0 ,\skip_count_reg[7]_i_1__2_n_1 ,\skip_count_reg[7]_i_1__2_n_2 ,\skip_count_reg[7]_i_1__2_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[7]_i_1__2_n_4 ,\skip_count_reg[7]_i_1__2_n_5 ,\skip_count_reg[7]_i_1__2_n_6 ,\skip_count_reg[7]_i_1__2_n_7 }),
        .S(skip_flat[7:4]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[8] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[11]_i_1__2_n_7 ),
        .Q(skip_flat[8]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[9] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[11]_i_1__2_n_6 ),
        .Q(skip_flat[9]),
        .R(RSTP));
  FDRE zero_q_reg
       (.C(clk),
        .CE(1'b1),
        .D(zero_in_9),
        .Q(zero_q),
        .R(rst));
endmodule

(* ORIG_REF_NAME = "sparse_mac" *) 
module sparse_mac_4
   (acc_flat,
    zero_q,
    skip_flat,
    rst,
    ce0,
    clk,
    ld_3,
    RSTP,
    rdata,
    acc_reg_0,
    skip10,
    zero_in_10);
  output [31:0]acc_flat;
  output zero_q;
  output [31:0]skip_flat;
  input rst;
  input ce0;
  input clk;
  input ld_3;
  input RSTP;
  input [7:0]rdata;
  input [7:0]acc_reg_0;
  input skip10;
  input zero_in_10;

  wire RSTP;
  wire [31:0]acc_flat;
  wire [7:0]acc_reg_0;
  wire ce0;
  wire ce1_reg_n_0;
  wire clk;
  wire ld_3;
  wire [7:0]rdata;
  wire rst;
  wire skip10;
  wire skip1_reg_n_0;
  wire \skip_count[3]_i_2__3_n_0 ;
  wire \skip_count_reg[11]_i_1__3_n_0 ;
  wire \skip_count_reg[11]_i_1__3_n_1 ;
  wire \skip_count_reg[11]_i_1__3_n_2 ;
  wire \skip_count_reg[11]_i_1__3_n_3 ;
  wire \skip_count_reg[11]_i_1__3_n_4 ;
  wire \skip_count_reg[11]_i_1__3_n_5 ;
  wire \skip_count_reg[11]_i_1__3_n_6 ;
  wire \skip_count_reg[11]_i_1__3_n_7 ;
  wire \skip_count_reg[15]_i_1__3_n_0 ;
  wire \skip_count_reg[15]_i_1__3_n_1 ;
  wire \skip_count_reg[15]_i_1__3_n_2 ;
  wire \skip_count_reg[15]_i_1__3_n_3 ;
  wire \skip_count_reg[15]_i_1__3_n_4 ;
  wire \skip_count_reg[15]_i_1__3_n_5 ;
  wire \skip_count_reg[15]_i_1__3_n_6 ;
  wire \skip_count_reg[15]_i_1__3_n_7 ;
  wire \skip_count_reg[19]_i_1__3_n_0 ;
  wire \skip_count_reg[19]_i_1__3_n_1 ;
  wire \skip_count_reg[19]_i_1__3_n_2 ;
  wire \skip_count_reg[19]_i_1__3_n_3 ;
  wire \skip_count_reg[19]_i_1__3_n_4 ;
  wire \skip_count_reg[19]_i_1__3_n_5 ;
  wire \skip_count_reg[19]_i_1__3_n_6 ;
  wire \skip_count_reg[19]_i_1__3_n_7 ;
  wire \skip_count_reg[23]_i_1__3_n_0 ;
  wire \skip_count_reg[23]_i_1__3_n_1 ;
  wire \skip_count_reg[23]_i_1__3_n_2 ;
  wire \skip_count_reg[23]_i_1__3_n_3 ;
  wire \skip_count_reg[23]_i_1__3_n_4 ;
  wire \skip_count_reg[23]_i_1__3_n_5 ;
  wire \skip_count_reg[23]_i_1__3_n_6 ;
  wire \skip_count_reg[23]_i_1__3_n_7 ;
  wire \skip_count_reg[27]_i_1__3_n_0 ;
  wire \skip_count_reg[27]_i_1__3_n_1 ;
  wire \skip_count_reg[27]_i_1__3_n_2 ;
  wire \skip_count_reg[27]_i_1__3_n_3 ;
  wire \skip_count_reg[27]_i_1__3_n_4 ;
  wire \skip_count_reg[27]_i_1__3_n_5 ;
  wire \skip_count_reg[27]_i_1__3_n_6 ;
  wire \skip_count_reg[27]_i_1__3_n_7 ;
  wire \skip_count_reg[31]_i_1__3_n_1 ;
  wire \skip_count_reg[31]_i_1__3_n_2 ;
  wire \skip_count_reg[31]_i_1__3_n_3 ;
  wire \skip_count_reg[31]_i_1__3_n_4 ;
  wire \skip_count_reg[31]_i_1__3_n_5 ;
  wire \skip_count_reg[31]_i_1__3_n_6 ;
  wire \skip_count_reg[31]_i_1__3_n_7 ;
  wire \skip_count_reg[3]_i_1__3_n_0 ;
  wire \skip_count_reg[3]_i_1__3_n_1 ;
  wire \skip_count_reg[3]_i_1__3_n_2 ;
  wire \skip_count_reg[3]_i_1__3_n_3 ;
  wire \skip_count_reg[3]_i_1__3_n_4 ;
  wire \skip_count_reg[3]_i_1__3_n_5 ;
  wire \skip_count_reg[3]_i_1__3_n_6 ;
  wire \skip_count_reg[3]_i_1__3_n_7 ;
  wire \skip_count_reg[7]_i_1__3_n_0 ;
  wire \skip_count_reg[7]_i_1__3_n_1 ;
  wire \skip_count_reg[7]_i_1__3_n_2 ;
  wire \skip_count_reg[7]_i_1__3_n_3 ;
  wire \skip_count_reg[7]_i_1__3_n_4 ;
  wire \skip_count_reg[7]_i_1__3_n_5 ;
  wire \skip_count_reg[7]_i_1__3_n_6 ;
  wire \skip_count_reg[7]_i_1__3_n_7 ;
  wire [31:0]skip_flat;
  wire zero_in_10;
  wire zero_q;
  wire NLW_acc_reg_CARRYCASCOUT_UNCONNECTED;
  wire NLW_acc_reg_MULTSIGNOUT_UNCONNECTED;
  wire NLW_acc_reg_OVERFLOW_UNCONNECTED;
  wire NLW_acc_reg_PATTERNBDETECT_UNCONNECTED;
  wire NLW_acc_reg_PATTERNDETECT_UNCONNECTED;
  wire NLW_acc_reg_UNDERFLOW_UNCONNECTED;
  wire [29:0]NLW_acc_reg_ACOUT_UNCONNECTED;
  wire [17:0]NLW_acc_reg_BCOUT_UNCONNECTED;
  wire [3:0]NLW_acc_reg_CARRYOUT_UNCONNECTED;
  wire [47:32]NLW_acc_reg_P_UNCONNECTED;
  wire [47:0]NLW_acc_reg_PCOUT_UNCONNECTED;
  wire [3:3]\NLW_skip_count_reg[31]_i_1__3_CO_UNCONNECTED ;

  DSP48E1 #(
    .ACASCREG(1),
    .ADREG(1),
    .ALUMODEREG(0),
    .AREG(1),
    .AUTORESET_PATDET("NO_RESET"),
    .A_INPUT("DIRECT"),
    .BCASCREG(1),
    .BREG(1),
    .B_INPUT("DIRECT"),
    .CARRYINREG(0),
    .CARRYINSELREG(0),
    .CREG(1),
    .DREG(1),
    .INMODEREG(0),
    .MASK(48'h3FFFFFFFFFFF),
    .MREG(1),
    .OPMODEREG(0),
    .PATTERN(48'h000000000000),
    .PREG(1),
    .SEL_MASK("MASK"),
    .SEL_PATTERN("PATTERN"),
    .USE_DPORT("FALSE"),
    .USE_MULT("MULTIPLY"),
    .USE_PATTERN_DETECT("NO_PATDET"),
    .USE_SIMD("ONE48")) 
    acc_reg
       (.A({acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0}),
        .ACIN({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0}),
        .ACOUT(NLW_acc_reg_ACOUT_UNCONNECTED[29:0]),
        .ALUMODE({1'b0,1'b0,1'b0,1'b0}),
        .B({rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata}),
        .BCIN({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0}),
        .BCOUT(NLW_acc_reg_BCOUT_UNCONNECTED[17:0]),
        .C({1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1}),
        .CARRYCASCIN(1'b0),
        .CARRYCASCOUT(NLW_acc_reg_CARRYCASCOUT_UNCONNECTED),
        .CARRYIN(1'b0),
        .CARRYINSEL({1'b0,1'b0,1'b0}),
        .CARRYOUT(NLW_acc_reg_CARRYOUT_UNCONNECTED[3:0]),
        .CEA1(1'b0),
        .CEA2(ld_3),
        .CEAD(1'b0),
        .CEALUMODE(1'b0),
        .CEB1(1'b0),
        .CEB2(ld_3),
        .CEC(1'b0),
        .CECARRYIN(1'b0),
        .CECTRL(1'b0),
        .CED(1'b0),
        .CEINMODE(1'b0),
        .CEM(ce0),
        .CEP(ce1_reg_n_0),
        .CLK(clk),
        .D({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0}),
        .INMODE({1'b0,1'b0,1'b0,1'b0,1'b0}),
        .MULTSIGNIN(1'b0),
        .MULTSIGNOUT(NLW_acc_reg_MULTSIGNOUT_UNCONNECTED),
        .OPMODE({1'b0,1'b1,1'b0,1'b0,1'b1,1'b0,1'b1}),
        .OVERFLOW(NLW_acc_reg_OVERFLOW_UNCONNECTED),
        .P({NLW_acc_reg_P_UNCONNECTED[47:32],acc_flat}),
        .PATTERNBDETECT(NLW_acc_reg_PATTERNBDETECT_UNCONNECTED),
        .PATTERNDETECT(NLW_acc_reg_PATTERNDETECT_UNCONNECTED),
        .PCIN({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0}),
        .PCOUT(NLW_acc_reg_PCOUT_UNCONNECTED[47:0]),
        .RSTA(rst),
        .RSTALLCARRYIN(1'b0),
        .RSTALUMODE(1'b0),
        .RSTB(rst),
        .RSTC(1'b0),
        .RSTCTRL(1'b0),
        .RSTD(1'b0),
        .RSTINMODE(1'b0),
        .RSTM(rst),
        .RSTP(RSTP),
        .UNDERFLOW(NLW_acc_reg_UNDERFLOW_UNCONNECTED));
  FDRE ce1_reg
       (.C(clk),
        .CE(1'b1),
        .D(ce0),
        .Q(ce1_reg_n_0),
        .R(rst));
  FDRE skip1_reg
       (.C(clk),
        .CE(1'b1),
        .D(skip10),
        .Q(skip1_reg_n_0),
        .R(rst));
  LUT1 #(
    .INIT(2'h1)) 
    \skip_count[3]_i_2__3 
       (.I0(skip_flat[0]),
        .O(\skip_count[3]_i_2__3_n_0 ));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[0] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[3]_i_1__3_n_7 ),
        .Q(skip_flat[0]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[10] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[11]_i_1__3_n_5 ),
        .Q(skip_flat[10]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[11] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[11]_i_1__3_n_4 ),
        .Q(skip_flat[11]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[11]_i_1__3 
       (.CI(\skip_count_reg[7]_i_1__3_n_0 ),
        .CO({\skip_count_reg[11]_i_1__3_n_0 ,\skip_count_reg[11]_i_1__3_n_1 ,\skip_count_reg[11]_i_1__3_n_2 ,\skip_count_reg[11]_i_1__3_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[11]_i_1__3_n_4 ,\skip_count_reg[11]_i_1__3_n_5 ,\skip_count_reg[11]_i_1__3_n_6 ,\skip_count_reg[11]_i_1__3_n_7 }),
        .S(skip_flat[11:8]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[12] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[15]_i_1__3_n_7 ),
        .Q(skip_flat[12]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[13] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[15]_i_1__3_n_6 ),
        .Q(skip_flat[13]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[14] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[15]_i_1__3_n_5 ),
        .Q(skip_flat[14]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[15] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[15]_i_1__3_n_4 ),
        .Q(skip_flat[15]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[15]_i_1__3 
       (.CI(\skip_count_reg[11]_i_1__3_n_0 ),
        .CO({\skip_count_reg[15]_i_1__3_n_0 ,\skip_count_reg[15]_i_1__3_n_1 ,\skip_count_reg[15]_i_1__3_n_2 ,\skip_count_reg[15]_i_1__3_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[15]_i_1__3_n_4 ,\skip_count_reg[15]_i_1__3_n_5 ,\skip_count_reg[15]_i_1__3_n_6 ,\skip_count_reg[15]_i_1__3_n_7 }),
        .S(skip_flat[15:12]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[16] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[19]_i_1__3_n_7 ),
        .Q(skip_flat[16]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[17] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[19]_i_1__3_n_6 ),
        .Q(skip_flat[17]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[18] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[19]_i_1__3_n_5 ),
        .Q(skip_flat[18]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[19] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[19]_i_1__3_n_4 ),
        .Q(skip_flat[19]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[19]_i_1__3 
       (.CI(\skip_count_reg[15]_i_1__3_n_0 ),
        .CO({\skip_count_reg[19]_i_1__3_n_0 ,\skip_count_reg[19]_i_1__3_n_1 ,\skip_count_reg[19]_i_1__3_n_2 ,\skip_count_reg[19]_i_1__3_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[19]_i_1__3_n_4 ,\skip_count_reg[19]_i_1__3_n_5 ,\skip_count_reg[19]_i_1__3_n_6 ,\skip_count_reg[19]_i_1__3_n_7 }),
        .S(skip_flat[19:16]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[1] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[3]_i_1__3_n_6 ),
        .Q(skip_flat[1]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[20] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[23]_i_1__3_n_7 ),
        .Q(skip_flat[20]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[21] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[23]_i_1__3_n_6 ),
        .Q(skip_flat[21]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[22] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[23]_i_1__3_n_5 ),
        .Q(skip_flat[22]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[23] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[23]_i_1__3_n_4 ),
        .Q(skip_flat[23]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[23]_i_1__3 
       (.CI(\skip_count_reg[19]_i_1__3_n_0 ),
        .CO({\skip_count_reg[23]_i_1__3_n_0 ,\skip_count_reg[23]_i_1__3_n_1 ,\skip_count_reg[23]_i_1__3_n_2 ,\skip_count_reg[23]_i_1__3_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[23]_i_1__3_n_4 ,\skip_count_reg[23]_i_1__3_n_5 ,\skip_count_reg[23]_i_1__3_n_6 ,\skip_count_reg[23]_i_1__3_n_7 }),
        .S(skip_flat[23:20]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[24] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[27]_i_1__3_n_7 ),
        .Q(skip_flat[24]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[25] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[27]_i_1__3_n_6 ),
        .Q(skip_flat[25]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[26] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[27]_i_1__3_n_5 ),
        .Q(skip_flat[26]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[27] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[27]_i_1__3_n_4 ),
        .Q(skip_flat[27]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[27]_i_1__3 
       (.CI(\skip_count_reg[23]_i_1__3_n_0 ),
        .CO({\skip_count_reg[27]_i_1__3_n_0 ,\skip_count_reg[27]_i_1__3_n_1 ,\skip_count_reg[27]_i_1__3_n_2 ,\skip_count_reg[27]_i_1__3_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[27]_i_1__3_n_4 ,\skip_count_reg[27]_i_1__3_n_5 ,\skip_count_reg[27]_i_1__3_n_6 ,\skip_count_reg[27]_i_1__3_n_7 }),
        .S(skip_flat[27:24]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[28] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[31]_i_1__3_n_7 ),
        .Q(skip_flat[28]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[29] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[31]_i_1__3_n_6 ),
        .Q(skip_flat[29]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[2] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[3]_i_1__3_n_5 ),
        .Q(skip_flat[2]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[30] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[31]_i_1__3_n_5 ),
        .Q(skip_flat[30]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[31] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[31]_i_1__3_n_4 ),
        .Q(skip_flat[31]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[31]_i_1__3 
       (.CI(\skip_count_reg[27]_i_1__3_n_0 ),
        .CO({\NLW_skip_count_reg[31]_i_1__3_CO_UNCONNECTED [3],\skip_count_reg[31]_i_1__3_n_1 ,\skip_count_reg[31]_i_1__3_n_2 ,\skip_count_reg[31]_i_1__3_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[31]_i_1__3_n_4 ,\skip_count_reg[31]_i_1__3_n_5 ,\skip_count_reg[31]_i_1__3_n_6 ,\skip_count_reg[31]_i_1__3_n_7 }),
        .S(skip_flat[31:28]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[3] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[3]_i_1__3_n_4 ),
        .Q(skip_flat[3]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[3]_i_1__3 
       (.CI(1'b0),
        .CO({\skip_count_reg[3]_i_1__3_n_0 ,\skip_count_reg[3]_i_1__3_n_1 ,\skip_count_reg[3]_i_1__3_n_2 ,\skip_count_reg[3]_i_1__3_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b1}),
        .O({\skip_count_reg[3]_i_1__3_n_4 ,\skip_count_reg[3]_i_1__3_n_5 ,\skip_count_reg[3]_i_1__3_n_6 ,\skip_count_reg[3]_i_1__3_n_7 }),
        .S({skip_flat[3:1],\skip_count[3]_i_2__3_n_0 }));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[4] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[7]_i_1__3_n_7 ),
        .Q(skip_flat[4]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[5] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[7]_i_1__3_n_6 ),
        .Q(skip_flat[5]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[6] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[7]_i_1__3_n_5 ),
        .Q(skip_flat[6]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[7] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[7]_i_1__3_n_4 ),
        .Q(skip_flat[7]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[7]_i_1__3 
       (.CI(\skip_count_reg[3]_i_1__3_n_0 ),
        .CO({\skip_count_reg[7]_i_1__3_n_0 ,\skip_count_reg[7]_i_1__3_n_1 ,\skip_count_reg[7]_i_1__3_n_2 ,\skip_count_reg[7]_i_1__3_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[7]_i_1__3_n_4 ,\skip_count_reg[7]_i_1__3_n_5 ,\skip_count_reg[7]_i_1__3_n_6 ,\skip_count_reg[7]_i_1__3_n_7 }),
        .S(skip_flat[7:4]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[8] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[11]_i_1__3_n_7 ),
        .Q(skip_flat[8]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[9] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[11]_i_1__3_n_6 ),
        .Q(skip_flat[9]),
        .R(RSTP));
  FDRE zero_q_reg
       (.C(clk),
        .CE(1'b1),
        .D(zero_in_10),
        .Q(zero_q),
        .R(rst));
endmodule

(* ORIG_REF_NAME = "sparse_mac" *) 
module sparse_mac_5
   (acc_flat,
    zero_q,
    skip_flat,
    rst,
    ce0,
    clk,
    ld_4,
    RSTP,
    rdata,
    acc_reg_0,
    skip10,
    zero_in_11);
  output [31:0]acc_flat;
  output zero_q;
  output [31:0]skip_flat;
  input rst;
  input ce0;
  input clk;
  input ld_4;
  input RSTP;
  input [7:0]rdata;
  input [7:0]acc_reg_0;
  input skip10;
  input zero_in_11;

  wire RSTP;
  wire [31:0]acc_flat;
  wire [7:0]acc_reg_0;
  wire ce0;
  wire ce1_reg_n_0;
  wire clk;
  wire ld_4;
  wire [7:0]rdata;
  wire rst;
  wire skip10;
  wire skip1_reg_n_0;
  wire \skip_count[3]_i_2__4_n_0 ;
  wire \skip_count_reg[11]_i_1__4_n_0 ;
  wire \skip_count_reg[11]_i_1__4_n_1 ;
  wire \skip_count_reg[11]_i_1__4_n_2 ;
  wire \skip_count_reg[11]_i_1__4_n_3 ;
  wire \skip_count_reg[11]_i_1__4_n_4 ;
  wire \skip_count_reg[11]_i_1__4_n_5 ;
  wire \skip_count_reg[11]_i_1__4_n_6 ;
  wire \skip_count_reg[11]_i_1__4_n_7 ;
  wire \skip_count_reg[15]_i_1__4_n_0 ;
  wire \skip_count_reg[15]_i_1__4_n_1 ;
  wire \skip_count_reg[15]_i_1__4_n_2 ;
  wire \skip_count_reg[15]_i_1__4_n_3 ;
  wire \skip_count_reg[15]_i_1__4_n_4 ;
  wire \skip_count_reg[15]_i_1__4_n_5 ;
  wire \skip_count_reg[15]_i_1__4_n_6 ;
  wire \skip_count_reg[15]_i_1__4_n_7 ;
  wire \skip_count_reg[19]_i_1__4_n_0 ;
  wire \skip_count_reg[19]_i_1__4_n_1 ;
  wire \skip_count_reg[19]_i_1__4_n_2 ;
  wire \skip_count_reg[19]_i_1__4_n_3 ;
  wire \skip_count_reg[19]_i_1__4_n_4 ;
  wire \skip_count_reg[19]_i_1__4_n_5 ;
  wire \skip_count_reg[19]_i_1__4_n_6 ;
  wire \skip_count_reg[19]_i_1__4_n_7 ;
  wire \skip_count_reg[23]_i_1__4_n_0 ;
  wire \skip_count_reg[23]_i_1__4_n_1 ;
  wire \skip_count_reg[23]_i_1__4_n_2 ;
  wire \skip_count_reg[23]_i_1__4_n_3 ;
  wire \skip_count_reg[23]_i_1__4_n_4 ;
  wire \skip_count_reg[23]_i_1__4_n_5 ;
  wire \skip_count_reg[23]_i_1__4_n_6 ;
  wire \skip_count_reg[23]_i_1__4_n_7 ;
  wire \skip_count_reg[27]_i_1__4_n_0 ;
  wire \skip_count_reg[27]_i_1__4_n_1 ;
  wire \skip_count_reg[27]_i_1__4_n_2 ;
  wire \skip_count_reg[27]_i_1__4_n_3 ;
  wire \skip_count_reg[27]_i_1__4_n_4 ;
  wire \skip_count_reg[27]_i_1__4_n_5 ;
  wire \skip_count_reg[27]_i_1__4_n_6 ;
  wire \skip_count_reg[27]_i_1__4_n_7 ;
  wire \skip_count_reg[31]_i_1__4_n_1 ;
  wire \skip_count_reg[31]_i_1__4_n_2 ;
  wire \skip_count_reg[31]_i_1__4_n_3 ;
  wire \skip_count_reg[31]_i_1__4_n_4 ;
  wire \skip_count_reg[31]_i_1__4_n_5 ;
  wire \skip_count_reg[31]_i_1__4_n_6 ;
  wire \skip_count_reg[31]_i_1__4_n_7 ;
  wire \skip_count_reg[3]_i_1__4_n_0 ;
  wire \skip_count_reg[3]_i_1__4_n_1 ;
  wire \skip_count_reg[3]_i_1__4_n_2 ;
  wire \skip_count_reg[3]_i_1__4_n_3 ;
  wire \skip_count_reg[3]_i_1__4_n_4 ;
  wire \skip_count_reg[3]_i_1__4_n_5 ;
  wire \skip_count_reg[3]_i_1__4_n_6 ;
  wire \skip_count_reg[3]_i_1__4_n_7 ;
  wire \skip_count_reg[7]_i_1__4_n_0 ;
  wire \skip_count_reg[7]_i_1__4_n_1 ;
  wire \skip_count_reg[7]_i_1__4_n_2 ;
  wire \skip_count_reg[7]_i_1__4_n_3 ;
  wire \skip_count_reg[7]_i_1__4_n_4 ;
  wire \skip_count_reg[7]_i_1__4_n_5 ;
  wire \skip_count_reg[7]_i_1__4_n_6 ;
  wire \skip_count_reg[7]_i_1__4_n_7 ;
  wire [31:0]skip_flat;
  wire zero_in_11;
  wire zero_q;
  wire NLW_acc_reg_CARRYCASCOUT_UNCONNECTED;
  wire NLW_acc_reg_MULTSIGNOUT_UNCONNECTED;
  wire NLW_acc_reg_OVERFLOW_UNCONNECTED;
  wire NLW_acc_reg_PATTERNBDETECT_UNCONNECTED;
  wire NLW_acc_reg_PATTERNDETECT_UNCONNECTED;
  wire NLW_acc_reg_UNDERFLOW_UNCONNECTED;
  wire [29:0]NLW_acc_reg_ACOUT_UNCONNECTED;
  wire [17:0]NLW_acc_reg_BCOUT_UNCONNECTED;
  wire [3:0]NLW_acc_reg_CARRYOUT_UNCONNECTED;
  wire [47:32]NLW_acc_reg_P_UNCONNECTED;
  wire [47:0]NLW_acc_reg_PCOUT_UNCONNECTED;
  wire [3:3]\NLW_skip_count_reg[31]_i_1__4_CO_UNCONNECTED ;

  DSP48E1 #(
    .ACASCREG(1),
    .ADREG(1),
    .ALUMODEREG(0),
    .AREG(1),
    .AUTORESET_PATDET("NO_RESET"),
    .A_INPUT("DIRECT"),
    .BCASCREG(1),
    .BREG(1),
    .B_INPUT("DIRECT"),
    .CARRYINREG(0),
    .CARRYINSELREG(0),
    .CREG(1),
    .DREG(1),
    .INMODEREG(0),
    .MASK(48'h3FFFFFFFFFFF),
    .MREG(1),
    .OPMODEREG(0),
    .PATTERN(48'h000000000000),
    .PREG(1),
    .SEL_MASK("MASK"),
    .SEL_PATTERN("PATTERN"),
    .USE_DPORT("FALSE"),
    .USE_MULT("MULTIPLY"),
    .USE_PATTERN_DETECT("NO_PATDET"),
    .USE_SIMD("ONE48")) 
    acc_reg
       (.A({acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0}),
        .ACIN({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0}),
        .ACOUT(NLW_acc_reg_ACOUT_UNCONNECTED[29:0]),
        .ALUMODE({1'b0,1'b0,1'b0,1'b0}),
        .B({rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata}),
        .BCIN({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0}),
        .BCOUT(NLW_acc_reg_BCOUT_UNCONNECTED[17:0]),
        .C({1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1}),
        .CARRYCASCIN(1'b0),
        .CARRYCASCOUT(NLW_acc_reg_CARRYCASCOUT_UNCONNECTED),
        .CARRYIN(1'b0),
        .CARRYINSEL({1'b0,1'b0,1'b0}),
        .CARRYOUT(NLW_acc_reg_CARRYOUT_UNCONNECTED[3:0]),
        .CEA1(1'b0),
        .CEA2(ld_4),
        .CEAD(1'b0),
        .CEALUMODE(1'b0),
        .CEB1(1'b0),
        .CEB2(ld_4),
        .CEC(1'b0),
        .CECARRYIN(1'b0),
        .CECTRL(1'b0),
        .CED(1'b0),
        .CEINMODE(1'b0),
        .CEM(ce0),
        .CEP(ce1_reg_n_0),
        .CLK(clk),
        .D({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0}),
        .INMODE({1'b0,1'b0,1'b0,1'b0,1'b0}),
        .MULTSIGNIN(1'b0),
        .MULTSIGNOUT(NLW_acc_reg_MULTSIGNOUT_UNCONNECTED),
        .OPMODE({1'b0,1'b1,1'b0,1'b0,1'b1,1'b0,1'b1}),
        .OVERFLOW(NLW_acc_reg_OVERFLOW_UNCONNECTED),
        .P({NLW_acc_reg_P_UNCONNECTED[47:32],acc_flat}),
        .PATTERNBDETECT(NLW_acc_reg_PATTERNBDETECT_UNCONNECTED),
        .PATTERNDETECT(NLW_acc_reg_PATTERNDETECT_UNCONNECTED),
        .PCIN({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0}),
        .PCOUT(NLW_acc_reg_PCOUT_UNCONNECTED[47:0]),
        .RSTA(rst),
        .RSTALLCARRYIN(1'b0),
        .RSTALUMODE(1'b0),
        .RSTB(rst),
        .RSTC(1'b0),
        .RSTCTRL(1'b0),
        .RSTD(1'b0),
        .RSTINMODE(1'b0),
        .RSTM(rst),
        .RSTP(RSTP),
        .UNDERFLOW(NLW_acc_reg_UNDERFLOW_UNCONNECTED));
  FDRE ce1_reg
       (.C(clk),
        .CE(1'b1),
        .D(ce0),
        .Q(ce1_reg_n_0),
        .R(rst));
  FDRE skip1_reg
       (.C(clk),
        .CE(1'b1),
        .D(skip10),
        .Q(skip1_reg_n_0),
        .R(rst));
  LUT1 #(
    .INIT(2'h1)) 
    \skip_count[3]_i_2__4 
       (.I0(skip_flat[0]),
        .O(\skip_count[3]_i_2__4_n_0 ));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[0] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[3]_i_1__4_n_7 ),
        .Q(skip_flat[0]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[10] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[11]_i_1__4_n_5 ),
        .Q(skip_flat[10]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[11] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[11]_i_1__4_n_4 ),
        .Q(skip_flat[11]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[11]_i_1__4 
       (.CI(\skip_count_reg[7]_i_1__4_n_0 ),
        .CO({\skip_count_reg[11]_i_1__4_n_0 ,\skip_count_reg[11]_i_1__4_n_1 ,\skip_count_reg[11]_i_1__4_n_2 ,\skip_count_reg[11]_i_1__4_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[11]_i_1__4_n_4 ,\skip_count_reg[11]_i_1__4_n_5 ,\skip_count_reg[11]_i_1__4_n_6 ,\skip_count_reg[11]_i_1__4_n_7 }),
        .S(skip_flat[11:8]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[12] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[15]_i_1__4_n_7 ),
        .Q(skip_flat[12]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[13] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[15]_i_1__4_n_6 ),
        .Q(skip_flat[13]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[14] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[15]_i_1__4_n_5 ),
        .Q(skip_flat[14]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[15] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[15]_i_1__4_n_4 ),
        .Q(skip_flat[15]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[15]_i_1__4 
       (.CI(\skip_count_reg[11]_i_1__4_n_0 ),
        .CO({\skip_count_reg[15]_i_1__4_n_0 ,\skip_count_reg[15]_i_1__4_n_1 ,\skip_count_reg[15]_i_1__4_n_2 ,\skip_count_reg[15]_i_1__4_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[15]_i_1__4_n_4 ,\skip_count_reg[15]_i_1__4_n_5 ,\skip_count_reg[15]_i_1__4_n_6 ,\skip_count_reg[15]_i_1__4_n_7 }),
        .S(skip_flat[15:12]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[16] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[19]_i_1__4_n_7 ),
        .Q(skip_flat[16]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[17] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[19]_i_1__4_n_6 ),
        .Q(skip_flat[17]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[18] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[19]_i_1__4_n_5 ),
        .Q(skip_flat[18]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[19] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[19]_i_1__4_n_4 ),
        .Q(skip_flat[19]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[19]_i_1__4 
       (.CI(\skip_count_reg[15]_i_1__4_n_0 ),
        .CO({\skip_count_reg[19]_i_1__4_n_0 ,\skip_count_reg[19]_i_1__4_n_1 ,\skip_count_reg[19]_i_1__4_n_2 ,\skip_count_reg[19]_i_1__4_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[19]_i_1__4_n_4 ,\skip_count_reg[19]_i_1__4_n_5 ,\skip_count_reg[19]_i_1__4_n_6 ,\skip_count_reg[19]_i_1__4_n_7 }),
        .S(skip_flat[19:16]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[1] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[3]_i_1__4_n_6 ),
        .Q(skip_flat[1]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[20] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[23]_i_1__4_n_7 ),
        .Q(skip_flat[20]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[21] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[23]_i_1__4_n_6 ),
        .Q(skip_flat[21]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[22] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[23]_i_1__4_n_5 ),
        .Q(skip_flat[22]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[23] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[23]_i_1__4_n_4 ),
        .Q(skip_flat[23]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[23]_i_1__4 
       (.CI(\skip_count_reg[19]_i_1__4_n_0 ),
        .CO({\skip_count_reg[23]_i_1__4_n_0 ,\skip_count_reg[23]_i_1__4_n_1 ,\skip_count_reg[23]_i_1__4_n_2 ,\skip_count_reg[23]_i_1__4_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[23]_i_1__4_n_4 ,\skip_count_reg[23]_i_1__4_n_5 ,\skip_count_reg[23]_i_1__4_n_6 ,\skip_count_reg[23]_i_1__4_n_7 }),
        .S(skip_flat[23:20]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[24] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[27]_i_1__4_n_7 ),
        .Q(skip_flat[24]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[25] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[27]_i_1__4_n_6 ),
        .Q(skip_flat[25]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[26] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[27]_i_1__4_n_5 ),
        .Q(skip_flat[26]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[27] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[27]_i_1__4_n_4 ),
        .Q(skip_flat[27]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[27]_i_1__4 
       (.CI(\skip_count_reg[23]_i_1__4_n_0 ),
        .CO({\skip_count_reg[27]_i_1__4_n_0 ,\skip_count_reg[27]_i_1__4_n_1 ,\skip_count_reg[27]_i_1__4_n_2 ,\skip_count_reg[27]_i_1__4_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[27]_i_1__4_n_4 ,\skip_count_reg[27]_i_1__4_n_5 ,\skip_count_reg[27]_i_1__4_n_6 ,\skip_count_reg[27]_i_1__4_n_7 }),
        .S(skip_flat[27:24]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[28] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[31]_i_1__4_n_7 ),
        .Q(skip_flat[28]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[29] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[31]_i_1__4_n_6 ),
        .Q(skip_flat[29]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[2] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[3]_i_1__4_n_5 ),
        .Q(skip_flat[2]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[30] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[31]_i_1__4_n_5 ),
        .Q(skip_flat[30]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[31] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[31]_i_1__4_n_4 ),
        .Q(skip_flat[31]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[31]_i_1__4 
       (.CI(\skip_count_reg[27]_i_1__4_n_0 ),
        .CO({\NLW_skip_count_reg[31]_i_1__4_CO_UNCONNECTED [3],\skip_count_reg[31]_i_1__4_n_1 ,\skip_count_reg[31]_i_1__4_n_2 ,\skip_count_reg[31]_i_1__4_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[31]_i_1__4_n_4 ,\skip_count_reg[31]_i_1__4_n_5 ,\skip_count_reg[31]_i_1__4_n_6 ,\skip_count_reg[31]_i_1__4_n_7 }),
        .S(skip_flat[31:28]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[3] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[3]_i_1__4_n_4 ),
        .Q(skip_flat[3]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[3]_i_1__4 
       (.CI(1'b0),
        .CO({\skip_count_reg[3]_i_1__4_n_0 ,\skip_count_reg[3]_i_1__4_n_1 ,\skip_count_reg[3]_i_1__4_n_2 ,\skip_count_reg[3]_i_1__4_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b1}),
        .O({\skip_count_reg[3]_i_1__4_n_4 ,\skip_count_reg[3]_i_1__4_n_5 ,\skip_count_reg[3]_i_1__4_n_6 ,\skip_count_reg[3]_i_1__4_n_7 }),
        .S({skip_flat[3:1],\skip_count[3]_i_2__4_n_0 }));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[4] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[7]_i_1__4_n_7 ),
        .Q(skip_flat[4]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[5] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[7]_i_1__4_n_6 ),
        .Q(skip_flat[5]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[6] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[7]_i_1__4_n_5 ),
        .Q(skip_flat[6]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[7] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[7]_i_1__4_n_4 ),
        .Q(skip_flat[7]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[7]_i_1__4 
       (.CI(\skip_count_reg[3]_i_1__4_n_0 ),
        .CO({\skip_count_reg[7]_i_1__4_n_0 ,\skip_count_reg[7]_i_1__4_n_1 ,\skip_count_reg[7]_i_1__4_n_2 ,\skip_count_reg[7]_i_1__4_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[7]_i_1__4_n_4 ,\skip_count_reg[7]_i_1__4_n_5 ,\skip_count_reg[7]_i_1__4_n_6 ,\skip_count_reg[7]_i_1__4_n_7 }),
        .S(skip_flat[7:4]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[8] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[11]_i_1__4_n_7 ),
        .Q(skip_flat[8]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[9] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[11]_i_1__4_n_6 ),
        .Q(skip_flat[9]),
        .R(RSTP));
  FDRE zero_q_reg
       (.C(clk),
        .CE(1'b1),
        .D(zero_in_11),
        .Q(zero_q),
        .R(rst));
endmodule

(* ORIG_REF_NAME = "sparse_mac" *) 
module sparse_mac_6
   (acc_flat,
    zero_q,
    skip_flat,
    rst,
    ce0,
    clk,
    ld_5,
    RSTP,
    rdata,
    acc_reg_0,
    skip10,
    zero_in_12);
  output [31:0]acc_flat;
  output zero_q;
  output [31:0]skip_flat;
  input rst;
  input ce0;
  input clk;
  input ld_5;
  input RSTP;
  input [7:0]rdata;
  input [7:0]acc_reg_0;
  input skip10;
  input zero_in_12;

  wire RSTP;
  wire [31:0]acc_flat;
  wire [7:0]acc_reg_0;
  wire ce0;
  wire ce1_reg_n_0;
  wire clk;
  wire ld_5;
  wire [7:0]rdata;
  wire rst;
  wire skip10;
  wire skip1_reg_n_0;
  wire \skip_count[3]_i_2__5_n_0 ;
  wire \skip_count_reg[11]_i_1__5_n_0 ;
  wire \skip_count_reg[11]_i_1__5_n_1 ;
  wire \skip_count_reg[11]_i_1__5_n_2 ;
  wire \skip_count_reg[11]_i_1__5_n_3 ;
  wire \skip_count_reg[11]_i_1__5_n_4 ;
  wire \skip_count_reg[11]_i_1__5_n_5 ;
  wire \skip_count_reg[11]_i_1__5_n_6 ;
  wire \skip_count_reg[11]_i_1__5_n_7 ;
  wire \skip_count_reg[15]_i_1__5_n_0 ;
  wire \skip_count_reg[15]_i_1__5_n_1 ;
  wire \skip_count_reg[15]_i_1__5_n_2 ;
  wire \skip_count_reg[15]_i_1__5_n_3 ;
  wire \skip_count_reg[15]_i_1__5_n_4 ;
  wire \skip_count_reg[15]_i_1__5_n_5 ;
  wire \skip_count_reg[15]_i_1__5_n_6 ;
  wire \skip_count_reg[15]_i_1__5_n_7 ;
  wire \skip_count_reg[19]_i_1__5_n_0 ;
  wire \skip_count_reg[19]_i_1__5_n_1 ;
  wire \skip_count_reg[19]_i_1__5_n_2 ;
  wire \skip_count_reg[19]_i_1__5_n_3 ;
  wire \skip_count_reg[19]_i_1__5_n_4 ;
  wire \skip_count_reg[19]_i_1__5_n_5 ;
  wire \skip_count_reg[19]_i_1__5_n_6 ;
  wire \skip_count_reg[19]_i_1__5_n_7 ;
  wire \skip_count_reg[23]_i_1__5_n_0 ;
  wire \skip_count_reg[23]_i_1__5_n_1 ;
  wire \skip_count_reg[23]_i_1__5_n_2 ;
  wire \skip_count_reg[23]_i_1__5_n_3 ;
  wire \skip_count_reg[23]_i_1__5_n_4 ;
  wire \skip_count_reg[23]_i_1__5_n_5 ;
  wire \skip_count_reg[23]_i_1__5_n_6 ;
  wire \skip_count_reg[23]_i_1__5_n_7 ;
  wire \skip_count_reg[27]_i_1__5_n_0 ;
  wire \skip_count_reg[27]_i_1__5_n_1 ;
  wire \skip_count_reg[27]_i_1__5_n_2 ;
  wire \skip_count_reg[27]_i_1__5_n_3 ;
  wire \skip_count_reg[27]_i_1__5_n_4 ;
  wire \skip_count_reg[27]_i_1__5_n_5 ;
  wire \skip_count_reg[27]_i_1__5_n_6 ;
  wire \skip_count_reg[27]_i_1__5_n_7 ;
  wire \skip_count_reg[31]_i_1__5_n_1 ;
  wire \skip_count_reg[31]_i_1__5_n_2 ;
  wire \skip_count_reg[31]_i_1__5_n_3 ;
  wire \skip_count_reg[31]_i_1__5_n_4 ;
  wire \skip_count_reg[31]_i_1__5_n_5 ;
  wire \skip_count_reg[31]_i_1__5_n_6 ;
  wire \skip_count_reg[31]_i_1__5_n_7 ;
  wire \skip_count_reg[3]_i_1__5_n_0 ;
  wire \skip_count_reg[3]_i_1__5_n_1 ;
  wire \skip_count_reg[3]_i_1__5_n_2 ;
  wire \skip_count_reg[3]_i_1__5_n_3 ;
  wire \skip_count_reg[3]_i_1__5_n_4 ;
  wire \skip_count_reg[3]_i_1__5_n_5 ;
  wire \skip_count_reg[3]_i_1__5_n_6 ;
  wire \skip_count_reg[3]_i_1__5_n_7 ;
  wire \skip_count_reg[7]_i_1__5_n_0 ;
  wire \skip_count_reg[7]_i_1__5_n_1 ;
  wire \skip_count_reg[7]_i_1__5_n_2 ;
  wire \skip_count_reg[7]_i_1__5_n_3 ;
  wire \skip_count_reg[7]_i_1__5_n_4 ;
  wire \skip_count_reg[7]_i_1__5_n_5 ;
  wire \skip_count_reg[7]_i_1__5_n_6 ;
  wire \skip_count_reg[7]_i_1__5_n_7 ;
  wire [31:0]skip_flat;
  wire zero_in_12;
  wire zero_q;
  wire NLW_acc_reg_CARRYCASCOUT_UNCONNECTED;
  wire NLW_acc_reg_MULTSIGNOUT_UNCONNECTED;
  wire NLW_acc_reg_OVERFLOW_UNCONNECTED;
  wire NLW_acc_reg_PATTERNBDETECT_UNCONNECTED;
  wire NLW_acc_reg_PATTERNDETECT_UNCONNECTED;
  wire NLW_acc_reg_UNDERFLOW_UNCONNECTED;
  wire [29:0]NLW_acc_reg_ACOUT_UNCONNECTED;
  wire [17:0]NLW_acc_reg_BCOUT_UNCONNECTED;
  wire [3:0]NLW_acc_reg_CARRYOUT_UNCONNECTED;
  wire [47:32]NLW_acc_reg_P_UNCONNECTED;
  wire [47:0]NLW_acc_reg_PCOUT_UNCONNECTED;
  wire [3:3]\NLW_skip_count_reg[31]_i_1__5_CO_UNCONNECTED ;

  DSP48E1 #(
    .ACASCREG(1),
    .ADREG(1),
    .ALUMODEREG(0),
    .AREG(1),
    .AUTORESET_PATDET("NO_RESET"),
    .A_INPUT("DIRECT"),
    .BCASCREG(1),
    .BREG(1),
    .B_INPUT("DIRECT"),
    .CARRYINREG(0),
    .CARRYINSELREG(0),
    .CREG(1),
    .DREG(1),
    .INMODEREG(0),
    .MASK(48'h3FFFFFFFFFFF),
    .MREG(1),
    .OPMODEREG(0),
    .PATTERN(48'h000000000000),
    .PREG(1),
    .SEL_MASK("MASK"),
    .SEL_PATTERN("PATTERN"),
    .USE_DPORT("FALSE"),
    .USE_MULT("MULTIPLY"),
    .USE_PATTERN_DETECT("NO_PATDET"),
    .USE_SIMD("ONE48")) 
    acc_reg
       (.A({acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0}),
        .ACIN({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0}),
        .ACOUT(NLW_acc_reg_ACOUT_UNCONNECTED[29:0]),
        .ALUMODE({1'b0,1'b0,1'b0,1'b0}),
        .B({rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata}),
        .BCIN({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0}),
        .BCOUT(NLW_acc_reg_BCOUT_UNCONNECTED[17:0]),
        .C({1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1}),
        .CARRYCASCIN(1'b0),
        .CARRYCASCOUT(NLW_acc_reg_CARRYCASCOUT_UNCONNECTED),
        .CARRYIN(1'b0),
        .CARRYINSEL({1'b0,1'b0,1'b0}),
        .CARRYOUT(NLW_acc_reg_CARRYOUT_UNCONNECTED[3:0]),
        .CEA1(1'b0),
        .CEA2(ld_5),
        .CEAD(1'b0),
        .CEALUMODE(1'b0),
        .CEB1(1'b0),
        .CEB2(ld_5),
        .CEC(1'b0),
        .CECARRYIN(1'b0),
        .CECTRL(1'b0),
        .CED(1'b0),
        .CEINMODE(1'b0),
        .CEM(ce0),
        .CEP(ce1_reg_n_0),
        .CLK(clk),
        .D({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0}),
        .INMODE({1'b0,1'b0,1'b0,1'b0,1'b0}),
        .MULTSIGNIN(1'b0),
        .MULTSIGNOUT(NLW_acc_reg_MULTSIGNOUT_UNCONNECTED),
        .OPMODE({1'b0,1'b1,1'b0,1'b0,1'b1,1'b0,1'b1}),
        .OVERFLOW(NLW_acc_reg_OVERFLOW_UNCONNECTED),
        .P({NLW_acc_reg_P_UNCONNECTED[47:32],acc_flat}),
        .PATTERNBDETECT(NLW_acc_reg_PATTERNBDETECT_UNCONNECTED),
        .PATTERNDETECT(NLW_acc_reg_PATTERNDETECT_UNCONNECTED),
        .PCIN({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0}),
        .PCOUT(NLW_acc_reg_PCOUT_UNCONNECTED[47:0]),
        .RSTA(rst),
        .RSTALLCARRYIN(1'b0),
        .RSTALUMODE(1'b0),
        .RSTB(rst),
        .RSTC(1'b0),
        .RSTCTRL(1'b0),
        .RSTD(1'b0),
        .RSTINMODE(1'b0),
        .RSTM(rst),
        .RSTP(RSTP),
        .UNDERFLOW(NLW_acc_reg_UNDERFLOW_UNCONNECTED));
  FDRE ce1_reg
       (.C(clk),
        .CE(1'b1),
        .D(ce0),
        .Q(ce1_reg_n_0),
        .R(rst));
  FDRE skip1_reg
       (.C(clk),
        .CE(1'b1),
        .D(skip10),
        .Q(skip1_reg_n_0),
        .R(rst));
  LUT1 #(
    .INIT(2'h1)) 
    \skip_count[3]_i_2__5 
       (.I0(skip_flat[0]),
        .O(\skip_count[3]_i_2__5_n_0 ));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[0] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[3]_i_1__5_n_7 ),
        .Q(skip_flat[0]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[10] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[11]_i_1__5_n_5 ),
        .Q(skip_flat[10]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[11] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[11]_i_1__5_n_4 ),
        .Q(skip_flat[11]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[11]_i_1__5 
       (.CI(\skip_count_reg[7]_i_1__5_n_0 ),
        .CO({\skip_count_reg[11]_i_1__5_n_0 ,\skip_count_reg[11]_i_1__5_n_1 ,\skip_count_reg[11]_i_1__5_n_2 ,\skip_count_reg[11]_i_1__5_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[11]_i_1__5_n_4 ,\skip_count_reg[11]_i_1__5_n_5 ,\skip_count_reg[11]_i_1__5_n_6 ,\skip_count_reg[11]_i_1__5_n_7 }),
        .S(skip_flat[11:8]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[12] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[15]_i_1__5_n_7 ),
        .Q(skip_flat[12]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[13] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[15]_i_1__5_n_6 ),
        .Q(skip_flat[13]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[14] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[15]_i_1__5_n_5 ),
        .Q(skip_flat[14]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[15] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[15]_i_1__5_n_4 ),
        .Q(skip_flat[15]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[15]_i_1__5 
       (.CI(\skip_count_reg[11]_i_1__5_n_0 ),
        .CO({\skip_count_reg[15]_i_1__5_n_0 ,\skip_count_reg[15]_i_1__5_n_1 ,\skip_count_reg[15]_i_1__5_n_2 ,\skip_count_reg[15]_i_1__5_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[15]_i_1__5_n_4 ,\skip_count_reg[15]_i_1__5_n_5 ,\skip_count_reg[15]_i_1__5_n_6 ,\skip_count_reg[15]_i_1__5_n_7 }),
        .S(skip_flat[15:12]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[16] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[19]_i_1__5_n_7 ),
        .Q(skip_flat[16]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[17] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[19]_i_1__5_n_6 ),
        .Q(skip_flat[17]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[18] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[19]_i_1__5_n_5 ),
        .Q(skip_flat[18]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[19] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[19]_i_1__5_n_4 ),
        .Q(skip_flat[19]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[19]_i_1__5 
       (.CI(\skip_count_reg[15]_i_1__5_n_0 ),
        .CO({\skip_count_reg[19]_i_1__5_n_0 ,\skip_count_reg[19]_i_1__5_n_1 ,\skip_count_reg[19]_i_1__5_n_2 ,\skip_count_reg[19]_i_1__5_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[19]_i_1__5_n_4 ,\skip_count_reg[19]_i_1__5_n_5 ,\skip_count_reg[19]_i_1__5_n_6 ,\skip_count_reg[19]_i_1__5_n_7 }),
        .S(skip_flat[19:16]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[1] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[3]_i_1__5_n_6 ),
        .Q(skip_flat[1]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[20] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[23]_i_1__5_n_7 ),
        .Q(skip_flat[20]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[21] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[23]_i_1__5_n_6 ),
        .Q(skip_flat[21]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[22] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[23]_i_1__5_n_5 ),
        .Q(skip_flat[22]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[23] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[23]_i_1__5_n_4 ),
        .Q(skip_flat[23]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[23]_i_1__5 
       (.CI(\skip_count_reg[19]_i_1__5_n_0 ),
        .CO({\skip_count_reg[23]_i_1__5_n_0 ,\skip_count_reg[23]_i_1__5_n_1 ,\skip_count_reg[23]_i_1__5_n_2 ,\skip_count_reg[23]_i_1__5_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[23]_i_1__5_n_4 ,\skip_count_reg[23]_i_1__5_n_5 ,\skip_count_reg[23]_i_1__5_n_6 ,\skip_count_reg[23]_i_1__5_n_7 }),
        .S(skip_flat[23:20]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[24] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[27]_i_1__5_n_7 ),
        .Q(skip_flat[24]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[25] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[27]_i_1__5_n_6 ),
        .Q(skip_flat[25]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[26] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[27]_i_1__5_n_5 ),
        .Q(skip_flat[26]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[27] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[27]_i_1__5_n_4 ),
        .Q(skip_flat[27]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[27]_i_1__5 
       (.CI(\skip_count_reg[23]_i_1__5_n_0 ),
        .CO({\skip_count_reg[27]_i_1__5_n_0 ,\skip_count_reg[27]_i_1__5_n_1 ,\skip_count_reg[27]_i_1__5_n_2 ,\skip_count_reg[27]_i_1__5_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[27]_i_1__5_n_4 ,\skip_count_reg[27]_i_1__5_n_5 ,\skip_count_reg[27]_i_1__5_n_6 ,\skip_count_reg[27]_i_1__5_n_7 }),
        .S(skip_flat[27:24]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[28] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[31]_i_1__5_n_7 ),
        .Q(skip_flat[28]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[29] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[31]_i_1__5_n_6 ),
        .Q(skip_flat[29]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[2] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[3]_i_1__5_n_5 ),
        .Q(skip_flat[2]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[30] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[31]_i_1__5_n_5 ),
        .Q(skip_flat[30]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[31] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[31]_i_1__5_n_4 ),
        .Q(skip_flat[31]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[31]_i_1__5 
       (.CI(\skip_count_reg[27]_i_1__5_n_0 ),
        .CO({\NLW_skip_count_reg[31]_i_1__5_CO_UNCONNECTED [3],\skip_count_reg[31]_i_1__5_n_1 ,\skip_count_reg[31]_i_1__5_n_2 ,\skip_count_reg[31]_i_1__5_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[31]_i_1__5_n_4 ,\skip_count_reg[31]_i_1__5_n_5 ,\skip_count_reg[31]_i_1__5_n_6 ,\skip_count_reg[31]_i_1__5_n_7 }),
        .S(skip_flat[31:28]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[3] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[3]_i_1__5_n_4 ),
        .Q(skip_flat[3]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[3]_i_1__5 
       (.CI(1'b0),
        .CO({\skip_count_reg[3]_i_1__5_n_0 ,\skip_count_reg[3]_i_1__5_n_1 ,\skip_count_reg[3]_i_1__5_n_2 ,\skip_count_reg[3]_i_1__5_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b1}),
        .O({\skip_count_reg[3]_i_1__5_n_4 ,\skip_count_reg[3]_i_1__5_n_5 ,\skip_count_reg[3]_i_1__5_n_6 ,\skip_count_reg[3]_i_1__5_n_7 }),
        .S({skip_flat[3:1],\skip_count[3]_i_2__5_n_0 }));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[4] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[7]_i_1__5_n_7 ),
        .Q(skip_flat[4]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[5] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[7]_i_1__5_n_6 ),
        .Q(skip_flat[5]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[6] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[7]_i_1__5_n_5 ),
        .Q(skip_flat[6]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[7] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[7]_i_1__5_n_4 ),
        .Q(skip_flat[7]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[7]_i_1__5 
       (.CI(\skip_count_reg[3]_i_1__5_n_0 ),
        .CO({\skip_count_reg[7]_i_1__5_n_0 ,\skip_count_reg[7]_i_1__5_n_1 ,\skip_count_reg[7]_i_1__5_n_2 ,\skip_count_reg[7]_i_1__5_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[7]_i_1__5_n_4 ,\skip_count_reg[7]_i_1__5_n_5 ,\skip_count_reg[7]_i_1__5_n_6 ,\skip_count_reg[7]_i_1__5_n_7 }),
        .S(skip_flat[7:4]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[8] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[11]_i_1__5_n_7 ),
        .Q(skip_flat[8]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[9] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[11]_i_1__5_n_6 ),
        .Q(skip_flat[9]),
        .R(RSTP));
  FDRE zero_q_reg
       (.C(clk),
        .CE(1'b1),
        .D(zero_in_12),
        .Q(zero_q),
        .R(rst));
endmodule

(* ORIG_REF_NAME = "sparse_mac" *) 
module sparse_mac_7
   (acc_flat,
    zero_q,
    skip_flat,
    rst,
    ce0,
    clk,
    ld_6,
    RSTP,
    rdata,
    acc_reg_0,
    skip10,
    zero_in_13);
  output [31:0]acc_flat;
  output zero_q;
  output [31:0]skip_flat;
  input rst;
  input ce0;
  input clk;
  input ld_6;
  input RSTP;
  input [7:0]rdata;
  input [7:0]acc_reg_0;
  input skip10;
  input zero_in_13;

  wire RSTP;
  wire [31:0]acc_flat;
  wire [7:0]acc_reg_0;
  wire ce0;
  wire ce1_reg_n_0;
  wire clk;
  wire ld_6;
  wire [7:0]rdata;
  wire rst;
  wire skip10;
  wire skip1_reg_n_0;
  wire \skip_count[3]_i_2__6_n_0 ;
  wire \skip_count_reg[11]_i_1__6_n_0 ;
  wire \skip_count_reg[11]_i_1__6_n_1 ;
  wire \skip_count_reg[11]_i_1__6_n_2 ;
  wire \skip_count_reg[11]_i_1__6_n_3 ;
  wire \skip_count_reg[11]_i_1__6_n_4 ;
  wire \skip_count_reg[11]_i_1__6_n_5 ;
  wire \skip_count_reg[11]_i_1__6_n_6 ;
  wire \skip_count_reg[11]_i_1__6_n_7 ;
  wire \skip_count_reg[15]_i_1__6_n_0 ;
  wire \skip_count_reg[15]_i_1__6_n_1 ;
  wire \skip_count_reg[15]_i_1__6_n_2 ;
  wire \skip_count_reg[15]_i_1__6_n_3 ;
  wire \skip_count_reg[15]_i_1__6_n_4 ;
  wire \skip_count_reg[15]_i_1__6_n_5 ;
  wire \skip_count_reg[15]_i_1__6_n_6 ;
  wire \skip_count_reg[15]_i_1__6_n_7 ;
  wire \skip_count_reg[19]_i_1__6_n_0 ;
  wire \skip_count_reg[19]_i_1__6_n_1 ;
  wire \skip_count_reg[19]_i_1__6_n_2 ;
  wire \skip_count_reg[19]_i_1__6_n_3 ;
  wire \skip_count_reg[19]_i_1__6_n_4 ;
  wire \skip_count_reg[19]_i_1__6_n_5 ;
  wire \skip_count_reg[19]_i_1__6_n_6 ;
  wire \skip_count_reg[19]_i_1__6_n_7 ;
  wire \skip_count_reg[23]_i_1__6_n_0 ;
  wire \skip_count_reg[23]_i_1__6_n_1 ;
  wire \skip_count_reg[23]_i_1__6_n_2 ;
  wire \skip_count_reg[23]_i_1__6_n_3 ;
  wire \skip_count_reg[23]_i_1__6_n_4 ;
  wire \skip_count_reg[23]_i_1__6_n_5 ;
  wire \skip_count_reg[23]_i_1__6_n_6 ;
  wire \skip_count_reg[23]_i_1__6_n_7 ;
  wire \skip_count_reg[27]_i_1__6_n_0 ;
  wire \skip_count_reg[27]_i_1__6_n_1 ;
  wire \skip_count_reg[27]_i_1__6_n_2 ;
  wire \skip_count_reg[27]_i_1__6_n_3 ;
  wire \skip_count_reg[27]_i_1__6_n_4 ;
  wire \skip_count_reg[27]_i_1__6_n_5 ;
  wire \skip_count_reg[27]_i_1__6_n_6 ;
  wire \skip_count_reg[27]_i_1__6_n_7 ;
  wire \skip_count_reg[31]_i_1__6_n_1 ;
  wire \skip_count_reg[31]_i_1__6_n_2 ;
  wire \skip_count_reg[31]_i_1__6_n_3 ;
  wire \skip_count_reg[31]_i_1__6_n_4 ;
  wire \skip_count_reg[31]_i_1__6_n_5 ;
  wire \skip_count_reg[31]_i_1__6_n_6 ;
  wire \skip_count_reg[31]_i_1__6_n_7 ;
  wire \skip_count_reg[3]_i_1__6_n_0 ;
  wire \skip_count_reg[3]_i_1__6_n_1 ;
  wire \skip_count_reg[3]_i_1__6_n_2 ;
  wire \skip_count_reg[3]_i_1__6_n_3 ;
  wire \skip_count_reg[3]_i_1__6_n_4 ;
  wire \skip_count_reg[3]_i_1__6_n_5 ;
  wire \skip_count_reg[3]_i_1__6_n_6 ;
  wire \skip_count_reg[3]_i_1__6_n_7 ;
  wire \skip_count_reg[7]_i_1__6_n_0 ;
  wire \skip_count_reg[7]_i_1__6_n_1 ;
  wire \skip_count_reg[7]_i_1__6_n_2 ;
  wire \skip_count_reg[7]_i_1__6_n_3 ;
  wire \skip_count_reg[7]_i_1__6_n_4 ;
  wire \skip_count_reg[7]_i_1__6_n_5 ;
  wire \skip_count_reg[7]_i_1__6_n_6 ;
  wire \skip_count_reg[7]_i_1__6_n_7 ;
  wire [31:0]skip_flat;
  wire zero_in_13;
  wire zero_q;
  wire NLW_acc_reg_CARRYCASCOUT_UNCONNECTED;
  wire NLW_acc_reg_MULTSIGNOUT_UNCONNECTED;
  wire NLW_acc_reg_OVERFLOW_UNCONNECTED;
  wire NLW_acc_reg_PATTERNBDETECT_UNCONNECTED;
  wire NLW_acc_reg_PATTERNDETECT_UNCONNECTED;
  wire NLW_acc_reg_UNDERFLOW_UNCONNECTED;
  wire [29:0]NLW_acc_reg_ACOUT_UNCONNECTED;
  wire [17:0]NLW_acc_reg_BCOUT_UNCONNECTED;
  wire [3:0]NLW_acc_reg_CARRYOUT_UNCONNECTED;
  wire [47:32]NLW_acc_reg_P_UNCONNECTED;
  wire [47:0]NLW_acc_reg_PCOUT_UNCONNECTED;
  wire [3:3]\NLW_skip_count_reg[31]_i_1__6_CO_UNCONNECTED ;

  DSP48E1 #(
    .ACASCREG(1),
    .ADREG(1),
    .ALUMODEREG(0),
    .AREG(1),
    .AUTORESET_PATDET("NO_RESET"),
    .A_INPUT("DIRECT"),
    .BCASCREG(1),
    .BREG(1),
    .B_INPUT("DIRECT"),
    .CARRYINREG(0),
    .CARRYINSELREG(0),
    .CREG(1),
    .DREG(1),
    .INMODEREG(0),
    .MASK(48'h3FFFFFFFFFFF),
    .MREG(1),
    .OPMODEREG(0),
    .PATTERN(48'h000000000000),
    .PREG(1),
    .SEL_MASK("MASK"),
    .SEL_PATTERN("PATTERN"),
    .USE_DPORT("FALSE"),
    .USE_MULT("MULTIPLY"),
    .USE_PATTERN_DETECT("NO_PATDET"),
    .USE_SIMD("ONE48")) 
    acc_reg
       (.A({acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0[7],acc_reg_0}),
        .ACIN({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0}),
        .ACOUT(NLW_acc_reg_ACOUT_UNCONNECTED[29:0]),
        .ALUMODE({1'b0,1'b0,1'b0,1'b0}),
        .B({rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata[7],rdata}),
        .BCIN({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0}),
        .BCOUT(NLW_acc_reg_BCOUT_UNCONNECTED[17:0]),
        .C({1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1}),
        .CARRYCASCIN(1'b0),
        .CARRYCASCOUT(NLW_acc_reg_CARRYCASCOUT_UNCONNECTED),
        .CARRYIN(1'b0),
        .CARRYINSEL({1'b0,1'b0,1'b0}),
        .CARRYOUT(NLW_acc_reg_CARRYOUT_UNCONNECTED[3:0]),
        .CEA1(1'b0),
        .CEA2(ld_6),
        .CEAD(1'b0),
        .CEALUMODE(1'b0),
        .CEB1(1'b0),
        .CEB2(ld_6),
        .CEC(1'b0),
        .CECARRYIN(1'b0),
        .CECTRL(1'b0),
        .CED(1'b0),
        .CEINMODE(1'b0),
        .CEM(ce0),
        .CEP(ce1_reg_n_0),
        .CLK(clk),
        .D({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0}),
        .INMODE({1'b0,1'b0,1'b0,1'b0,1'b0}),
        .MULTSIGNIN(1'b0),
        .MULTSIGNOUT(NLW_acc_reg_MULTSIGNOUT_UNCONNECTED),
        .OPMODE({1'b0,1'b1,1'b0,1'b0,1'b1,1'b0,1'b1}),
        .OVERFLOW(NLW_acc_reg_OVERFLOW_UNCONNECTED),
        .P({NLW_acc_reg_P_UNCONNECTED[47:32],acc_flat}),
        .PATTERNBDETECT(NLW_acc_reg_PATTERNBDETECT_UNCONNECTED),
        .PATTERNDETECT(NLW_acc_reg_PATTERNDETECT_UNCONNECTED),
        .PCIN({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0}),
        .PCOUT(NLW_acc_reg_PCOUT_UNCONNECTED[47:0]),
        .RSTA(rst),
        .RSTALLCARRYIN(1'b0),
        .RSTALUMODE(1'b0),
        .RSTB(rst),
        .RSTC(1'b0),
        .RSTCTRL(1'b0),
        .RSTD(1'b0),
        .RSTINMODE(1'b0),
        .RSTM(rst),
        .RSTP(RSTP),
        .UNDERFLOW(NLW_acc_reg_UNDERFLOW_UNCONNECTED));
  FDRE ce1_reg
       (.C(clk),
        .CE(1'b1),
        .D(ce0),
        .Q(ce1_reg_n_0),
        .R(rst));
  FDRE skip1_reg
       (.C(clk),
        .CE(1'b1),
        .D(skip10),
        .Q(skip1_reg_n_0),
        .R(rst));
  LUT1 #(
    .INIT(2'h1)) 
    \skip_count[3]_i_2__6 
       (.I0(skip_flat[0]),
        .O(\skip_count[3]_i_2__6_n_0 ));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[0] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[3]_i_1__6_n_7 ),
        .Q(skip_flat[0]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[10] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[11]_i_1__6_n_5 ),
        .Q(skip_flat[10]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[11] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[11]_i_1__6_n_4 ),
        .Q(skip_flat[11]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[11]_i_1__6 
       (.CI(\skip_count_reg[7]_i_1__6_n_0 ),
        .CO({\skip_count_reg[11]_i_1__6_n_0 ,\skip_count_reg[11]_i_1__6_n_1 ,\skip_count_reg[11]_i_1__6_n_2 ,\skip_count_reg[11]_i_1__6_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[11]_i_1__6_n_4 ,\skip_count_reg[11]_i_1__6_n_5 ,\skip_count_reg[11]_i_1__6_n_6 ,\skip_count_reg[11]_i_1__6_n_7 }),
        .S(skip_flat[11:8]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[12] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[15]_i_1__6_n_7 ),
        .Q(skip_flat[12]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[13] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[15]_i_1__6_n_6 ),
        .Q(skip_flat[13]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[14] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[15]_i_1__6_n_5 ),
        .Q(skip_flat[14]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[15] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[15]_i_1__6_n_4 ),
        .Q(skip_flat[15]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[15]_i_1__6 
       (.CI(\skip_count_reg[11]_i_1__6_n_0 ),
        .CO({\skip_count_reg[15]_i_1__6_n_0 ,\skip_count_reg[15]_i_1__6_n_1 ,\skip_count_reg[15]_i_1__6_n_2 ,\skip_count_reg[15]_i_1__6_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[15]_i_1__6_n_4 ,\skip_count_reg[15]_i_1__6_n_5 ,\skip_count_reg[15]_i_1__6_n_6 ,\skip_count_reg[15]_i_1__6_n_7 }),
        .S(skip_flat[15:12]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[16] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[19]_i_1__6_n_7 ),
        .Q(skip_flat[16]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[17] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[19]_i_1__6_n_6 ),
        .Q(skip_flat[17]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[18] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[19]_i_1__6_n_5 ),
        .Q(skip_flat[18]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[19] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[19]_i_1__6_n_4 ),
        .Q(skip_flat[19]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[19]_i_1__6 
       (.CI(\skip_count_reg[15]_i_1__6_n_0 ),
        .CO({\skip_count_reg[19]_i_1__6_n_0 ,\skip_count_reg[19]_i_1__6_n_1 ,\skip_count_reg[19]_i_1__6_n_2 ,\skip_count_reg[19]_i_1__6_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[19]_i_1__6_n_4 ,\skip_count_reg[19]_i_1__6_n_5 ,\skip_count_reg[19]_i_1__6_n_6 ,\skip_count_reg[19]_i_1__6_n_7 }),
        .S(skip_flat[19:16]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[1] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[3]_i_1__6_n_6 ),
        .Q(skip_flat[1]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[20] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[23]_i_1__6_n_7 ),
        .Q(skip_flat[20]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[21] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[23]_i_1__6_n_6 ),
        .Q(skip_flat[21]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[22] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[23]_i_1__6_n_5 ),
        .Q(skip_flat[22]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[23] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[23]_i_1__6_n_4 ),
        .Q(skip_flat[23]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[23]_i_1__6 
       (.CI(\skip_count_reg[19]_i_1__6_n_0 ),
        .CO({\skip_count_reg[23]_i_1__6_n_0 ,\skip_count_reg[23]_i_1__6_n_1 ,\skip_count_reg[23]_i_1__6_n_2 ,\skip_count_reg[23]_i_1__6_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[23]_i_1__6_n_4 ,\skip_count_reg[23]_i_1__6_n_5 ,\skip_count_reg[23]_i_1__6_n_6 ,\skip_count_reg[23]_i_1__6_n_7 }),
        .S(skip_flat[23:20]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[24] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[27]_i_1__6_n_7 ),
        .Q(skip_flat[24]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[25] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[27]_i_1__6_n_6 ),
        .Q(skip_flat[25]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[26] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[27]_i_1__6_n_5 ),
        .Q(skip_flat[26]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[27] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[27]_i_1__6_n_4 ),
        .Q(skip_flat[27]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[27]_i_1__6 
       (.CI(\skip_count_reg[23]_i_1__6_n_0 ),
        .CO({\skip_count_reg[27]_i_1__6_n_0 ,\skip_count_reg[27]_i_1__6_n_1 ,\skip_count_reg[27]_i_1__6_n_2 ,\skip_count_reg[27]_i_1__6_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[27]_i_1__6_n_4 ,\skip_count_reg[27]_i_1__6_n_5 ,\skip_count_reg[27]_i_1__6_n_6 ,\skip_count_reg[27]_i_1__6_n_7 }),
        .S(skip_flat[27:24]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[28] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[31]_i_1__6_n_7 ),
        .Q(skip_flat[28]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[29] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[31]_i_1__6_n_6 ),
        .Q(skip_flat[29]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[2] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[3]_i_1__6_n_5 ),
        .Q(skip_flat[2]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[30] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[31]_i_1__6_n_5 ),
        .Q(skip_flat[30]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[31] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[31]_i_1__6_n_4 ),
        .Q(skip_flat[31]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[31]_i_1__6 
       (.CI(\skip_count_reg[27]_i_1__6_n_0 ),
        .CO({\NLW_skip_count_reg[31]_i_1__6_CO_UNCONNECTED [3],\skip_count_reg[31]_i_1__6_n_1 ,\skip_count_reg[31]_i_1__6_n_2 ,\skip_count_reg[31]_i_1__6_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[31]_i_1__6_n_4 ,\skip_count_reg[31]_i_1__6_n_5 ,\skip_count_reg[31]_i_1__6_n_6 ,\skip_count_reg[31]_i_1__6_n_7 }),
        .S(skip_flat[31:28]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[3] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[3]_i_1__6_n_4 ),
        .Q(skip_flat[3]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[3]_i_1__6 
       (.CI(1'b0),
        .CO({\skip_count_reg[3]_i_1__6_n_0 ,\skip_count_reg[3]_i_1__6_n_1 ,\skip_count_reg[3]_i_1__6_n_2 ,\skip_count_reg[3]_i_1__6_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b1}),
        .O({\skip_count_reg[3]_i_1__6_n_4 ,\skip_count_reg[3]_i_1__6_n_5 ,\skip_count_reg[3]_i_1__6_n_6 ,\skip_count_reg[3]_i_1__6_n_7 }),
        .S({skip_flat[3:1],\skip_count[3]_i_2__6_n_0 }));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[4] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[7]_i_1__6_n_7 ),
        .Q(skip_flat[4]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[5] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[7]_i_1__6_n_6 ),
        .Q(skip_flat[5]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[6] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[7]_i_1__6_n_5 ),
        .Q(skip_flat[6]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[7] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[7]_i_1__6_n_4 ),
        .Q(skip_flat[7]),
        .R(RSTP));
  (* ADDER_THRESHOLD = "35" *) 
  CARRY4 \skip_count_reg[7]_i_1__6 
       (.CI(\skip_count_reg[3]_i_1__6_n_0 ),
        .CO({\skip_count_reg[7]_i_1__6_n_0 ,\skip_count_reg[7]_i_1__6_n_1 ,\skip_count_reg[7]_i_1__6_n_2 ,\skip_count_reg[7]_i_1__6_n_3 }),
        .CYINIT(1'b0),
        .DI({1'b0,1'b0,1'b0,1'b0}),
        .O({\skip_count_reg[7]_i_1__6_n_4 ,\skip_count_reg[7]_i_1__6_n_5 ,\skip_count_reg[7]_i_1__6_n_6 ,\skip_count_reg[7]_i_1__6_n_7 }),
        .S(skip_flat[7:4]));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[8] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[11]_i_1__6_n_7 ),
        .Q(skip_flat[8]),
        .R(RSTP));
  (* USE_DSP = "NO" *) 
  FDRE \skip_count_reg[9] 
       (.C(clk),
        .CE(skip1_reg_n_0),
        .D(\skip_count_reg[11]_i_1__6_n_6 ),
        .Q(skip_flat[9]),
        .R(RSTP));
  FDRE zero_q_reg
       (.C(clk),
        .CE(1'b1),
        .D(zero_in_13),
        .Q(zero_q),
        .R(rst));
endmodule

module stream_rd_ctrl
   (last_r,
    pe_valid,
    rd_en,
    busy_r_reg_0,
    \rem_r_reg[0]_0 ,
    \addr_w_r_reg[9]_0 ,
    \addr_d_r_reg[9]_0 ,
    done_r_reg_0,
    rst,
    clk,
    rd_en_r_reg_0,
    busy_r_reg_1,
    Q,
    \addr_w_r_reg[9]_1 ,
    \addr_d_r_reg[9]_1 ,
    done_r_reg_1,
    done_r_reg_2,
    E,
    \addr_w_r_reg[9]_2 );
  output last_r;
  output pe_valid;
  output rd_en;
  output busy_r_reg_0;
  output \rem_r_reg[0]_0 ;
  output [9:0]\addr_w_r_reg[9]_0 ;
  output [9:0]\addr_d_r_reg[9]_0 ;
  output done_r_reg_0;
  input rst;
  input clk;
  input rd_en_r_reg_0;
  input busy_r_reg_1;
  input [10:0]Q;
  input [9:0]\addr_w_r_reg[9]_1 ;
  input [9:0]\addr_d_r_reg[9]_1 ;
  input done_r_reg_1;
  input done_r_reg_2;
  input [0:0]E;
  input [0:0]\addr_w_r_reg[9]_2 ;

  wire [0:0]E;
  wire [10:0]Q;
  wire \addr_d_r[4]_i_2_n_0 ;
  wire \addr_d_r[5]_i_2_n_0 ;
  wire \addr_d_r[8]_i_2_n_0 ;
  wire \addr_d_r[9]_i_2_n_0 ;
  wire [9:0]\addr_d_r_reg[9]_0 ;
  wire [9:0]\addr_d_r_reg[9]_1 ;
  wire \addr_w_r[4]_i_2_n_0 ;
  wire \addr_w_r[5]_i_2_n_0 ;
  wire \addr_w_r[8]_i_2_n_0 ;
  wire \addr_w_r[9]_i_3_n_0 ;
  wire [9:0]\addr_w_r_reg[9]_0 ;
  wire [9:0]\addr_w_r_reg[9]_1 ;
  wire [0:0]\addr_w_r_reg[9]_2 ;
  wire busy_r_reg_0;
  wire busy_r_reg_1;
  wire clk;
  wire done_r_i_1_n_0;
  wire done_r_reg_0;
  wire done_r_reg_1;
  wire done_r_reg_2;
  wire last_r;
  wire last_r0;
  wire last_r_i_3_n_0;
  wire last_r_i_4_n_0;
  wire [10:0]p_0_in;
  wire [9:0]p_0_in__0;
  wire [9:0]p_0_in__1;
  wire pe_valid;
  wire rd_en;
  wire rd_en_r_reg_0;
  wire \rem_r[10]_i_3_n_0 ;
  wire \rem_r[5]_i_2_n_0 ;
  wire \rem_r[8]_i_2_n_0 ;
  wire [10:0]rem_r_reg;
  wire \rem_r_reg[0]_0 ;
  wire rst;

  (* SOFT_HLUTNM = "soft_lutpair16" *) 
  LUT3 #(
    .INIT(8'h74)) 
    \addr_d_r[0]_i_1 
       (.I0(\addr_d_r_reg[9]_0 [0]),
        .I1(rd_en),
        .I2(\addr_d_r_reg[9]_1 [0]),
        .O(p_0_in__1[0]));
  (* SOFT_HLUTNM = "soft_lutpair16" *) 
  LUT4 #(
    .INIT(16'h2EE2)) 
    \addr_d_r[1]_i_1 
       (.I0(\addr_d_r_reg[9]_1 [1]),
        .I1(rd_en),
        .I2(\addr_d_r_reg[9]_0 [1]),
        .I3(\addr_d_r_reg[9]_0 [0]),
        .O(p_0_in__1[1]));
  LUT5 #(
    .INIT(32'h3FAAC0AA)) 
    \addr_d_r[2]_i_1 
       (.I0(\addr_d_r_reg[9]_1 [2]),
        .I1(\addr_d_r_reg[9]_0 [1]),
        .I2(\addr_d_r_reg[9]_0 [0]),
        .I3(rd_en),
        .I4(\addr_d_r_reg[9]_0 [2]),
        .O(p_0_in__1[2]));
  LUT6 #(
    .INIT(64'h3FFFAAAAC000AAAA)) 
    \addr_d_r[3]_i_1 
       (.I0(\addr_d_r_reg[9]_1 [3]),
        .I1(\addr_d_r_reg[9]_0 [0]),
        .I2(\addr_d_r_reg[9]_0 [1]),
        .I3(\addr_d_r_reg[9]_0 [2]),
        .I4(rd_en),
        .I5(\addr_d_r_reg[9]_0 [3]),
        .O(p_0_in__1[3]));
  LUT4 #(
    .INIT(16'hCA3A)) 
    \addr_d_r[4]_i_1 
       (.I0(\addr_d_r_reg[9]_1 [4]),
        .I1(\addr_d_r[4]_i_2_n_0 ),
        .I2(rd_en),
        .I3(\addr_d_r_reg[9]_0 [4]),
        .O(p_0_in__1[4]));
  (* SOFT_HLUTNM = "soft_lutpair13" *) 
  LUT4 #(
    .INIT(16'h7FFF)) 
    \addr_d_r[4]_i_2 
       (.I0(\addr_d_r_reg[9]_0 [2]),
        .I1(\addr_d_r_reg[9]_0 [1]),
        .I2(\addr_d_r_reg[9]_0 [0]),
        .I3(\addr_d_r_reg[9]_0 [3]),
        .O(\addr_d_r[4]_i_2_n_0 ));
  LUT4 #(
    .INIT(16'h3ACA)) 
    \addr_d_r[5]_i_1 
       (.I0(\addr_d_r_reg[9]_1 [5]),
        .I1(\addr_d_r[5]_i_2_n_0 ),
        .I2(rd_en),
        .I3(\addr_d_r_reg[9]_0 [5]),
        .O(p_0_in__1[5]));
  (* SOFT_HLUTNM = "soft_lutpair13" *) 
  LUT5 #(
    .INIT(32'h80000000)) 
    \addr_d_r[5]_i_2 
       (.I0(\addr_d_r_reg[9]_0 [4]),
        .I1(\addr_d_r_reg[9]_0 [3]),
        .I2(\addr_d_r_reg[9]_0 [0]),
        .I3(\addr_d_r_reg[9]_0 [1]),
        .I4(\addr_d_r_reg[9]_0 [2]),
        .O(\addr_d_r[5]_i_2_n_0 ));
  LUT4 #(
    .INIT(16'hCA3A)) 
    \addr_d_r[6]_i_1 
       (.I0(\addr_d_r_reg[9]_1 [6]),
        .I1(\addr_d_r[8]_i_2_n_0 ),
        .I2(rd_en),
        .I3(\addr_d_r_reg[9]_0 [6]),
        .O(p_0_in__1[6]));
  (* SOFT_HLUTNM = "soft_lutpair12" *) 
  LUT5 #(
    .INIT(32'hF3AA0CAA)) 
    \addr_d_r[7]_i_1 
       (.I0(\addr_d_r_reg[9]_1 [7]),
        .I1(\addr_d_r_reg[9]_0 [6]),
        .I2(\addr_d_r[8]_i_2_n_0 ),
        .I3(rd_en),
        .I4(\addr_d_r_reg[9]_0 [7]),
        .O(p_0_in__1[7]));
  LUT6 #(
    .INIT(64'hF3FFAAAA0C00AAAA)) 
    \addr_d_r[8]_i_1 
       (.I0(\addr_d_r_reg[9]_1 [8]),
        .I1(\addr_d_r_reg[9]_0 [7]),
        .I2(\addr_d_r[8]_i_2_n_0 ),
        .I3(\addr_d_r_reg[9]_0 [6]),
        .I4(rd_en),
        .I5(\addr_d_r_reg[9]_0 [8]),
        .O(p_0_in__1[8]));
  LUT6 #(
    .INIT(64'h7FFFFFFFFFFFFFFF)) 
    \addr_d_r[8]_i_2 
       (.I0(\addr_d_r_reg[9]_0 [5]),
        .I1(\addr_d_r_reg[9]_0 [2]),
        .I2(\addr_d_r_reg[9]_0 [1]),
        .I3(\addr_d_r_reg[9]_0 [0]),
        .I4(\addr_d_r_reg[9]_0 [3]),
        .I5(\addr_d_r_reg[9]_0 [4]),
        .O(\addr_d_r[8]_i_2_n_0 ));
  LUT5 #(
    .INIT(32'hCFAA30AA)) 
    \addr_d_r[9]_i_1 
       (.I0(\addr_d_r_reg[9]_1 [9]),
        .I1(\addr_d_r[9]_i_2_n_0 ),
        .I2(\addr_d_r_reg[9]_0 [8]),
        .I3(rd_en),
        .I4(\addr_d_r_reg[9]_0 [9]),
        .O(p_0_in__1[9]));
  (* SOFT_HLUTNM = "soft_lutpair12" *) 
  LUT3 #(
    .INIT(8'hDF)) 
    \addr_d_r[9]_i_2 
       (.I0(\addr_d_r_reg[9]_0 [7]),
        .I1(\addr_d_r[8]_i_2_n_0 ),
        .I2(\addr_d_r_reg[9]_0 [6]),
        .O(\addr_d_r[9]_i_2_n_0 ));
  FDRE \addr_d_r_reg[0] 
       (.C(clk),
        .CE(\addr_w_r_reg[9]_2 ),
        .D(p_0_in__1[0]),
        .Q(\addr_d_r_reg[9]_0 [0]),
        .R(rst));
  FDRE \addr_d_r_reg[1] 
       (.C(clk),
        .CE(\addr_w_r_reg[9]_2 ),
        .D(p_0_in__1[1]),
        .Q(\addr_d_r_reg[9]_0 [1]),
        .R(rst));
  FDRE \addr_d_r_reg[2] 
       (.C(clk),
        .CE(\addr_w_r_reg[9]_2 ),
        .D(p_0_in__1[2]),
        .Q(\addr_d_r_reg[9]_0 [2]),
        .R(rst));
  FDRE \addr_d_r_reg[3] 
       (.C(clk),
        .CE(\addr_w_r_reg[9]_2 ),
        .D(p_0_in__1[3]),
        .Q(\addr_d_r_reg[9]_0 [3]),
        .R(rst));
  FDRE \addr_d_r_reg[4] 
       (.C(clk),
        .CE(\addr_w_r_reg[9]_2 ),
        .D(p_0_in__1[4]),
        .Q(\addr_d_r_reg[9]_0 [4]),
        .R(rst));
  FDRE \addr_d_r_reg[5] 
       (.C(clk),
        .CE(\addr_w_r_reg[9]_2 ),
        .D(p_0_in__1[5]),
        .Q(\addr_d_r_reg[9]_0 [5]),
        .R(rst));
  FDRE \addr_d_r_reg[6] 
       (.C(clk),
        .CE(\addr_w_r_reg[9]_2 ),
        .D(p_0_in__1[6]),
        .Q(\addr_d_r_reg[9]_0 [6]),
        .R(rst));
  FDRE \addr_d_r_reg[7] 
       (.C(clk),
        .CE(\addr_w_r_reg[9]_2 ),
        .D(p_0_in__1[7]),
        .Q(\addr_d_r_reg[9]_0 [7]),
        .R(rst));
  FDRE \addr_d_r_reg[8] 
       (.C(clk),
        .CE(\addr_w_r_reg[9]_2 ),
        .D(p_0_in__1[8]),
        .Q(\addr_d_r_reg[9]_0 [8]),
        .R(rst));
  FDRE \addr_d_r_reg[9] 
       (.C(clk),
        .CE(\addr_w_r_reg[9]_2 ),
        .D(p_0_in__1[9]),
        .Q(\addr_d_r_reg[9]_0 [9]),
        .R(rst));
  (* SOFT_HLUTNM = "soft_lutpair15" *) 
  LUT3 #(
    .INIT(8'h74)) 
    \addr_w_r[0]_i_1 
       (.I0(\addr_w_r_reg[9]_0 [0]),
        .I1(rd_en),
        .I2(\addr_w_r_reg[9]_1 [0]),
        .O(p_0_in__0[0]));
  (* SOFT_HLUTNM = "soft_lutpair15" *) 
  LUT4 #(
    .INIT(16'h2EE2)) 
    \addr_w_r[1]_i_1 
       (.I0(\addr_w_r_reg[9]_1 [1]),
        .I1(rd_en),
        .I2(\addr_w_r_reg[9]_0 [1]),
        .I3(\addr_w_r_reg[9]_0 [0]),
        .O(p_0_in__0[1]));
  LUT5 #(
    .INIT(32'h3FAAC0AA)) 
    \addr_w_r[2]_i_1 
       (.I0(\addr_w_r_reg[9]_1 [2]),
        .I1(\addr_w_r_reg[9]_0 [1]),
        .I2(\addr_w_r_reg[9]_0 [0]),
        .I3(rd_en),
        .I4(\addr_w_r_reg[9]_0 [2]),
        .O(p_0_in__0[2]));
  LUT6 #(
    .INIT(64'h3FFFAAAAC000AAAA)) 
    \addr_w_r[3]_i_1 
       (.I0(\addr_w_r_reg[9]_1 [3]),
        .I1(\addr_w_r_reg[9]_0 [0]),
        .I2(\addr_w_r_reg[9]_0 [1]),
        .I3(\addr_w_r_reg[9]_0 [2]),
        .I4(rd_en),
        .I5(\addr_w_r_reg[9]_0 [3]),
        .O(p_0_in__0[3]));
  LUT4 #(
    .INIT(16'hCA3A)) 
    \addr_w_r[4]_i_1 
       (.I0(\addr_w_r_reg[9]_1 [4]),
        .I1(\addr_w_r[4]_i_2_n_0 ),
        .I2(rd_en),
        .I3(\addr_w_r_reg[9]_0 [4]),
        .O(p_0_in__0[4]));
  (* SOFT_HLUTNM = "soft_lutpair11" *) 
  LUT4 #(
    .INIT(16'h7FFF)) 
    \addr_w_r[4]_i_2 
       (.I0(\addr_w_r_reg[9]_0 [2]),
        .I1(\addr_w_r_reg[9]_0 [1]),
        .I2(\addr_w_r_reg[9]_0 [0]),
        .I3(\addr_w_r_reg[9]_0 [3]),
        .O(\addr_w_r[4]_i_2_n_0 ));
  LUT4 #(
    .INIT(16'h3ACA)) 
    \addr_w_r[5]_i_1 
       (.I0(\addr_w_r_reg[9]_1 [5]),
        .I1(\addr_w_r[5]_i_2_n_0 ),
        .I2(rd_en),
        .I3(\addr_w_r_reg[9]_0 [5]),
        .O(p_0_in__0[5]));
  (* SOFT_HLUTNM = "soft_lutpair11" *) 
  LUT5 #(
    .INIT(32'h80000000)) 
    \addr_w_r[5]_i_2 
       (.I0(\addr_w_r_reg[9]_0 [4]),
        .I1(\addr_w_r_reg[9]_0 [3]),
        .I2(\addr_w_r_reg[9]_0 [0]),
        .I3(\addr_w_r_reg[9]_0 [1]),
        .I4(\addr_w_r_reg[9]_0 [2]),
        .O(\addr_w_r[5]_i_2_n_0 ));
  LUT4 #(
    .INIT(16'hCA3A)) 
    \addr_w_r[6]_i_1 
       (.I0(\addr_w_r_reg[9]_1 [6]),
        .I1(\addr_w_r[8]_i_2_n_0 ),
        .I2(rd_en),
        .I3(\addr_w_r_reg[9]_0 [6]),
        .O(p_0_in__0[6]));
  (* SOFT_HLUTNM = "soft_lutpair10" *) 
  LUT5 #(
    .INIT(32'hF3AA0CAA)) 
    \addr_w_r[7]_i_1 
       (.I0(\addr_w_r_reg[9]_1 [7]),
        .I1(\addr_w_r_reg[9]_0 [6]),
        .I2(\addr_w_r[8]_i_2_n_0 ),
        .I3(rd_en),
        .I4(\addr_w_r_reg[9]_0 [7]),
        .O(p_0_in__0[7]));
  LUT6 #(
    .INIT(64'hF3FFAAAA0C00AAAA)) 
    \addr_w_r[8]_i_1 
       (.I0(\addr_w_r_reg[9]_1 [8]),
        .I1(\addr_w_r_reg[9]_0 [7]),
        .I2(\addr_w_r[8]_i_2_n_0 ),
        .I3(\addr_w_r_reg[9]_0 [6]),
        .I4(rd_en),
        .I5(\addr_w_r_reg[9]_0 [8]),
        .O(p_0_in__0[8]));
  LUT6 #(
    .INIT(64'h7FFFFFFFFFFFFFFF)) 
    \addr_w_r[8]_i_2 
       (.I0(\addr_w_r_reg[9]_0 [5]),
        .I1(\addr_w_r_reg[9]_0 [2]),
        .I2(\addr_w_r_reg[9]_0 [1]),
        .I3(\addr_w_r_reg[9]_0 [0]),
        .I4(\addr_w_r_reg[9]_0 [3]),
        .I5(\addr_w_r_reg[9]_0 [4]),
        .O(\addr_w_r[8]_i_2_n_0 ));
  LUT5 #(
    .INIT(32'hCFAA30AA)) 
    \addr_w_r[9]_i_2 
       (.I0(\addr_w_r_reg[9]_1 [9]),
        .I1(\addr_w_r[9]_i_3_n_0 ),
        .I2(\addr_w_r_reg[9]_0 [8]),
        .I3(rd_en),
        .I4(\addr_w_r_reg[9]_0 [9]),
        .O(p_0_in__0[9]));
  (* SOFT_HLUTNM = "soft_lutpair10" *) 
  LUT3 #(
    .INIT(8'hDF)) 
    \addr_w_r[9]_i_3 
       (.I0(\addr_w_r_reg[9]_0 [7]),
        .I1(\addr_w_r[8]_i_2_n_0 ),
        .I2(\addr_w_r_reg[9]_0 [6]),
        .O(\addr_w_r[9]_i_3_n_0 ));
  FDRE \addr_w_r_reg[0] 
       (.C(clk),
        .CE(\addr_w_r_reg[9]_2 ),
        .D(p_0_in__0[0]),
        .Q(\addr_w_r_reg[9]_0 [0]),
        .R(rst));
  FDRE \addr_w_r_reg[1] 
       (.C(clk),
        .CE(\addr_w_r_reg[9]_2 ),
        .D(p_0_in__0[1]),
        .Q(\addr_w_r_reg[9]_0 [1]),
        .R(rst));
  FDRE \addr_w_r_reg[2] 
       (.C(clk),
        .CE(\addr_w_r_reg[9]_2 ),
        .D(p_0_in__0[2]),
        .Q(\addr_w_r_reg[9]_0 [2]),
        .R(rst));
  FDRE \addr_w_r_reg[3] 
       (.C(clk),
        .CE(\addr_w_r_reg[9]_2 ),
        .D(p_0_in__0[3]),
        .Q(\addr_w_r_reg[9]_0 [3]),
        .R(rst));
  FDRE \addr_w_r_reg[4] 
       (.C(clk),
        .CE(\addr_w_r_reg[9]_2 ),
        .D(p_0_in__0[4]),
        .Q(\addr_w_r_reg[9]_0 [4]),
        .R(rst));
  FDRE \addr_w_r_reg[5] 
       (.C(clk),
        .CE(\addr_w_r_reg[9]_2 ),
        .D(p_0_in__0[5]),
        .Q(\addr_w_r_reg[9]_0 [5]),
        .R(rst));
  FDRE \addr_w_r_reg[6] 
       (.C(clk),
        .CE(\addr_w_r_reg[9]_2 ),
        .D(p_0_in__0[6]),
        .Q(\addr_w_r_reg[9]_0 [6]),
        .R(rst));
  FDRE \addr_w_r_reg[7] 
       (.C(clk),
        .CE(\addr_w_r_reg[9]_2 ),
        .D(p_0_in__0[7]),
        .Q(\addr_w_r_reg[9]_0 [7]),
        .R(rst));
  FDRE \addr_w_r_reg[8] 
       (.C(clk),
        .CE(\addr_w_r_reg[9]_2 ),
        .D(p_0_in__0[8]),
        .Q(\addr_w_r_reg[9]_0 [8]),
        .R(rst));
  FDRE \addr_w_r_reg[9] 
       (.C(clk),
        .CE(\addr_w_r_reg[9]_2 ),
        .D(p_0_in__0[9]),
        .Q(\addr_w_r_reg[9]_0 [9]),
        .R(rst));
  FDRE busy_r_reg
       (.C(clk),
        .CE(1'b1),
        .D(busy_r_reg_1),
        .Q(busy_r_reg_0),
        .R(1'b0));
  LUT3 #(
    .INIT(8'hAB)) 
    done_r_i_1
       (.I0(last_r),
        .I1(done_r_reg_1),
        .I2(done_r_reg_2),
        .O(done_r_i_1_n_0));
  FDRE done_r_reg
       (.C(clk),
        .CE(1'b1),
        .D(done_r_i_1_n_0),
        .Q(done_r_reg_0),
        .R(rst));
  LUT1 #(
    .INIT(2'h1)) 
    last_r_i_1
       (.I0(\rem_r_reg[0]_0 ),
        .O(last_r0));
  LUT5 #(
    .INIT(32'hFFFFFFFD)) 
    last_r_i_2
       (.I0(rem_r_reg[0]),
        .I1(rem_r_reg[1]),
        .I2(rem_r_reg[8]),
        .I3(last_r_i_3_n_0),
        .I4(last_r_i_4_n_0),
        .O(\rem_r_reg[0]_0 ));
  LUT4 #(
    .INIT(16'hFFFE)) 
    last_r_i_3
       (.I0(rem_r_reg[4]),
        .I1(rem_r_reg[5]),
        .I2(rem_r_reg[2]),
        .I3(rem_r_reg[3]),
        .O(last_r_i_3_n_0));
  LUT5 #(
    .INIT(32'hFFFEFFFF)) 
    last_r_i_4
       (.I0(rem_r_reg[6]),
        .I1(rem_r_reg[7]),
        .I2(rem_r_reg[10]),
        .I3(rem_r_reg[9]),
        .I4(rd_en),
        .O(last_r_i_4_n_0));
  FDRE last_r_reg
       (.C(clk),
        .CE(1'b1),
        .D(last_r0),
        .Q(last_r),
        .R(rst));
  FDRE rd_en_r_reg
       (.C(clk),
        .CE(1'b1),
        .D(rd_en_r_reg_0),
        .Q(rd_en),
        .R(rst));
  (* SOFT_HLUTNM = "soft_lutpair14" *) 
  LUT3 #(
    .INIT(8'h74)) 
    \rem_r[0]_i_1 
       (.I0(rem_r_reg[0]),
        .I1(rd_en),
        .I2(Q[0]),
        .O(p_0_in[0]));
  LUT5 #(
    .INIT(32'hFCAA03AA)) 
    \rem_r[10]_i_2 
       (.I0(Q[10]),
        .I1(\rem_r[10]_i_3_n_0 ),
        .I2(rem_r_reg[9]),
        .I3(rd_en),
        .I4(rem_r_reg[10]),
        .O(p_0_in[10]));
  LUT4 #(
    .INIT(16'hFFFE)) 
    \rem_r[10]_i_3 
       (.I0(rem_r_reg[7]),
        .I1(\rem_r[8]_i_2_n_0 ),
        .I2(rem_r_reg[6]),
        .I3(rem_r_reg[8]),
        .O(\rem_r[10]_i_3_n_0 ));
  (* SOFT_HLUTNM = "soft_lutpair14" *) 
  LUT4 #(
    .INIT(16'hE22E)) 
    \rem_r[1]_i_1 
       (.I0(Q[1]),
        .I1(rd_en),
        .I2(rem_r_reg[0]),
        .I3(rem_r_reg[1]),
        .O(p_0_in[1]));
  LUT5 #(
    .INIT(32'hFC03AAAA)) 
    \rem_r[2]_i_1 
       (.I0(Q[2]),
        .I1(rem_r_reg[1]),
        .I2(rem_r_reg[0]),
        .I3(rem_r_reg[2]),
        .I4(rd_en),
        .O(p_0_in[2]));
  LUT6 #(
    .INIT(64'hFFFC0003AAAAAAAA)) 
    \rem_r[3]_i_1 
       (.I0(Q[3]),
        .I1(rem_r_reg[2]),
        .I2(rem_r_reg[0]),
        .I3(rem_r_reg[1]),
        .I4(rem_r_reg[3]),
        .I5(rd_en),
        .O(p_0_in[3]));
  LUT4 #(
    .INIT(16'hCA3A)) 
    \rem_r[4]_i_1 
       (.I0(Q[4]),
        .I1(\rem_r[5]_i_2_n_0 ),
        .I2(rd_en),
        .I3(rem_r_reg[4]),
        .O(p_0_in[4]));
  LUT5 #(
    .INIT(32'hFC03AAAA)) 
    \rem_r[5]_i_1 
       (.I0(Q[5]),
        .I1(rem_r_reg[4]),
        .I2(\rem_r[5]_i_2_n_0 ),
        .I3(rem_r_reg[5]),
        .I4(rd_en),
        .O(p_0_in[5]));
  LUT4 #(
    .INIT(16'hFFFE)) 
    \rem_r[5]_i_2 
       (.I0(rem_r_reg[2]),
        .I1(rem_r_reg[0]),
        .I2(rem_r_reg[1]),
        .I3(rem_r_reg[3]),
        .O(\rem_r[5]_i_2_n_0 ));
  LUT4 #(
    .INIT(16'hCA3A)) 
    \rem_r[6]_i_1 
       (.I0(Q[6]),
        .I1(\rem_r[8]_i_2_n_0 ),
        .I2(rd_en),
        .I3(rem_r_reg[6]),
        .O(p_0_in[6]));
  LUT5 #(
    .INIT(32'hFC03AAAA)) 
    \rem_r[7]_i_1 
       (.I0(Q[7]),
        .I1(rem_r_reg[6]),
        .I2(\rem_r[8]_i_2_n_0 ),
        .I3(rem_r_reg[7]),
        .I4(rd_en),
        .O(p_0_in[7]));
  LUT6 #(
    .INIT(64'hFFFC0003AAAAAAAA)) 
    \rem_r[8]_i_1 
       (.I0(Q[8]),
        .I1(rem_r_reg[7]),
        .I2(\rem_r[8]_i_2_n_0 ),
        .I3(rem_r_reg[6]),
        .I4(rem_r_reg[8]),
        .I5(rd_en),
        .O(p_0_in[8]));
  LUT6 #(
    .INIT(64'hFFFFFFFFFFFFFFFE)) 
    \rem_r[8]_i_2 
       (.I0(rem_r_reg[4]),
        .I1(rem_r_reg[2]),
        .I2(rem_r_reg[0]),
        .I3(rem_r_reg[1]),
        .I4(rem_r_reg[3]),
        .I5(rem_r_reg[5]),
        .O(\rem_r[8]_i_2_n_0 ));
  LUT4 #(
    .INIT(16'hCA3A)) 
    \rem_r[9]_i_1 
       (.I0(Q[9]),
        .I1(\rem_r[10]_i_3_n_0 ),
        .I2(rd_en),
        .I3(rem_r_reg[9]),
        .O(p_0_in[9]));
  FDRE \rem_r_reg[0] 
       (.C(clk),
        .CE(E),
        .D(p_0_in[0]),
        .Q(rem_r_reg[0]),
        .R(rst));
  FDRE \rem_r_reg[10] 
       (.C(clk),
        .CE(E),
        .D(p_0_in[10]),
        .Q(rem_r_reg[10]),
        .R(rst));
  FDRE \rem_r_reg[1] 
       (.C(clk),
        .CE(E),
        .D(p_0_in[1]),
        .Q(rem_r_reg[1]),
        .R(rst));
  FDRE \rem_r_reg[2] 
       (.C(clk),
        .CE(E),
        .D(p_0_in[2]),
        .Q(rem_r_reg[2]),
        .R(rst));
  FDRE \rem_r_reg[3] 
       (.C(clk),
        .CE(E),
        .D(p_0_in[3]),
        .Q(rem_r_reg[3]),
        .R(rst));
  FDRE \rem_r_reg[4] 
       (.C(clk),
        .CE(E),
        .D(p_0_in[4]),
        .Q(rem_r_reg[4]),
        .R(rst));
  FDRE \rem_r_reg[5] 
       (.C(clk),
        .CE(E),
        .D(p_0_in[5]),
        .Q(rem_r_reg[5]),
        .R(rst));
  FDRE \rem_r_reg[6] 
       (.C(clk),
        .CE(E),
        .D(p_0_in[6]),
        .Q(rem_r_reg[6]),
        .R(rst));
  FDRE \rem_r_reg[7] 
       (.C(clk),
        .CE(E),
        .D(p_0_in[7]),
        .Q(rem_r_reg[7]),
        .R(rst));
  FDRE \rem_r_reg[8] 
       (.C(clk),
        .CE(E),
        .D(p_0_in[8]),
        .Q(rem_r_reg[8]),
        .R(rst));
  FDRE \rem_r_reg[9] 
       (.C(clk),
        .CE(E),
        .D(p_0_in[9]),
        .Q(rem_r_reg[9]),
        .R(rst));
  FDRE valid_r_reg
       (.C(clk),
        .CE(1'b1),
        .D(rd_en),
        .Q(pe_valid),
        .R(rst));
endmodule
`ifndef GLBL
`define GLBL
`timescale  1 ps / 1 ps

module glbl ();

    parameter ROC_WIDTH = 100000;
    parameter TOC_WIDTH = 0;
    parameter GRES_WIDTH = 10000;
    parameter GRES_START = 10000;

//--------   STARTUP Globals --------------
    wire GSR;
    wire GTS;
    wire GWE;
    wire PRLD;
    wire GRESTORE;
    tri1 p_up_tmp;
    tri (weak1, strong0) PLL_LOCKG = p_up_tmp;

    wire PROGB_GLBL;
    wire CCLKO_GLBL;
    wire FCSBO_GLBL;
    wire [3:0] DO_GLBL;
    wire [3:0] DI_GLBL;
   
    reg GSR_int;
    reg GTS_int;
    reg PRLD_int;
    reg GRESTORE_int;

//--------   JTAG Globals --------------
    wire JTAG_TDO_GLBL;
    wire JTAG_TCK_GLBL;
    wire JTAG_TDI_GLBL;
    wire JTAG_TMS_GLBL;
    wire JTAG_TRST_GLBL;

    reg JTAG_CAPTURE_GLBL;
    reg JTAG_RESET_GLBL;
    reg JTAG_SHIFT_GLBL;
    reg JTAG_UPDATE_GLBL;
    reg JTAG_RUNTEST_GLBL;

    reg JTAG_SEL1_GLBL = 0;
    reg JTAG_SEL2_GLBL = 0 ;
    reg JTAG_SEL3_GLBL = 0;
    reg JTAG_SEL4_GLBL = 0;

    reg JTAG_USER_TDO1_GLBL = 1'bz;
    reg JTAG_USER_TDO2_GLBL = 1'bz;
    reg JTAG_USER_TDO3_GLBL = 1'bz;
    reg JTAG_USER_TDO4_GLBL = 1'bz;

    assign (strong1, weak0) GSR = GSR_int;
    assign (strong1, weak0) GTS = GTS_int;
    assign (weak1, weak0) PRLD = PRLD_int;
    assign (strong1, weak0) GRESTORE = GRESTORE_int;

    initial begin
	GSR_int = 1'b1;
	PRLD_int = 1'b1;
	#(ROC_WIDTH)
	GSR_int = 1'b0;
	PRLD_int = 1'b0;
    end

    initial begin
	GTS_int = 1'b1;
	#(TOC_WIDTH)
	GTS_int = 1'b0;
    end

    initial begin 
	GRESTORE_int = 1'b0;
	#(GRES_START);
	GRESTORE_int = 1'b1;
	#(GRES_WIDTH);
	GRESTORE_int = 1'b0;
    end

endmodule
`endif
