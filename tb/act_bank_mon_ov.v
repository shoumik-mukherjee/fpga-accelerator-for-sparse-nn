// tb/act_bank_mon_ov.v -- act_bank_mon.v for overlapped core jobs (accel_top_ov / accel24_top_ov).
// Watches the PINS of one core, not conv_runner_ov's own flags. Everything is sampled on the falling clock edge.
// Differences to act_bank_mon: go is the ACCEPT of a job (go & rdy), and a job ends with its LAST ACTIVATION READ, not
// with done. The monitor finds that clock itself by counting activation read clocks; rd_last (act_last of the core) is
// checked against it. All e_* counters must stay 0:
//   e_a  a load into the bank being read: from the job's accept through the clock of the last read of the LAST pass on
//        that patch (covers pass 0, the gap between the passes and pass 1), or into a full bank not used yet, or
//        outside both banks
//   e_b  an activation read and an activation write at the same address in the same clock (any lane)
//   e_c  a job accepted on an incomplete bank: not every patch row written since the bank was last released, a row still
//        being written, no pass left on that bank, a base row that is not a bank, a length that is not the patch, or an
//        accept before the last activation read of the running job
//   e_d  a dense weight-memory read at the reserved row 2047 during an activation load
//   e_l  leftovers at the start of a layer: a loaded patch that was not consumed npass times
//   e_r  an activation read without a running job or outside the running job's bank, more read clocks than the job
//        length, or rd_last not exactly in the clock of the last read
// Order inside one clock: a 2:4 job can be accepted in the clock of the last activation read of the job before. So: read
// checks, judge the accepted job on the rows written BEFORE this clock, load check against the OLD state (a load in the
// clock of the last read is still an error), job end, job start.
// FC phase (fc = 1): the FC inputs use rows 0..399 across both banks, so any load while a job is running counts in e_a,
// and a base other than 0 or a missing row counts in e_c.
// Proof that the overlap really happens (must be > 0): n_ov = conv load clocks while a job is running.
`timescale 1ns/1ps
module act_bank_mon_ov #(
    parameter NL = 1,                        // activation read ports (dense 1, 2:4 8 lanes)
    parameter AW = 11,                       // activation row address width
    parameter HAS_W2047 = 1                  // 1 = check (d)
) (
    input wire             clk,
    input wire             en,               // 0 during reset and weight init
    input wire             layer_start,      // a conv layer starts on this core
    input wire             fc,
    input wire [8:0]       rows,             // patch rows (9 / 72; FC 400)
    input wire [1:0]       npass,            // jobs per patch (1 / 2)
    input wire             go,               // job accepted (go & rdy)
    input wire [AW-1:0]    base_row,         // first activation row of the job
    input wire [AW:0]      len_rows,         // job length in activation rows
    input wire [11:0]      len_rd,           // job length in activation read clocks (dense rows / 2:4 beats)
    input wire             rd_last,          // the core's act_last
    input wire             ld_we,
    input wire [AW-1:0]    ld_row,
    input wire             rd_en,
    input wire [NL*AW-1:0] rd_row,
    input wire             w_rd_en,
    input wire [10:0]      w_rd_row
);
    integer e_a = 0, e_b = 0, e_c = 0, e_d = 0, e_l = 0, e_r = 0, n_ov = 0, n_job = 0, n_ld = 0;
    reg [511:0]  wr = 512'd0;                // rows written since release: bank b = wr[b*128 +: 128], FC = wr[0 +: 400]
    reg [1:0]    owed0 = 2'd0, owed1 = 2'd0; // passes still to run on a completely written bank
    reg          run = 1'b0, rbank = 1'b0;
    integer      cnt = 0, jlen = 0;          // activation read clocks of the running job: so far / expected
    integer      i, miss, rb;
    reg          last, bad, in_bank, c_bad;
    reg [AW-1:0] row;
    wire         lb = ld_row[7];
    wire         gb = base_row[7];
    wire [31:0]  errs = e_a + e_b + e_c + e_d + e_l + e_r;

    always @(negedge clk) if (en) begin
        if (layer_start) begin
            if (owed0 != 0 || owed1 != 0 || run) e_l = e_l + 1;
            wr = 512'd0; owed0 = 0; owed1 = 0;
        end
        // (b), (d)
        for (i = 0; i < NL; i = i + 1) if (rd_en && ld_we && rd_row[i*AW +: AW] === ld_row) e_b = e_b + 1;
        if (HAS_W2047 && ld_we && w_rd_en && w_rd_row === 11'd2047) e_d = e_d + 1;
        // (r): reads belong to the running job and stay in its bank; find the last read of the job
        last = 1'b0;
        if (rd_en !== 1'b0) begin
            cnt = cnt + 1;
            bad = (rd_en !== 1'b1) || !run || (cnt > jlen);
            rb  = rbank ? 128 : 0;
            for (i = 0; i < NL; i = i + 1) begin
                row = rd_row[i*AW +: AW];
                in_bank = fc ? (row < 400) : (row >= rb && row < rb + rows);
                if (in_bank !== 1'b1) bad = 1'b1;
            end
            if (bad) begin
                e_r = e_r + 1;
                if (e_r <= 3) $display("MONITOR (r): bad activation read, lane 0 row %0d, bank %0d, read %0d of %0d, running %0d (t=%0t)",
                                       rd_row[0 +: AW], rbank, cnt, jlen, run, $time);
            end
            last = run && (cnt == jlen);
        end
        if (rd_last !== last) begin
            e_r = e_r + 1;
            if (e_r <= 3) $display("MONITOR (r): act_last is %b, expected %b, read %0d of %0d (t=%0t)", rd_last, last, cnt, jlen, $time);
        end
        // accepted job: judged on the rows written BEFORE this clock
        c_bad = 1'b0; miss = 0;
        if (go) begin
            for (i = 0; i < rows; i = i + 1) if (wr[base_row[8:0] + i] !== 1'b1) miss = miss + 1;
            c_bad = miss != 0 || len_rows != rows || (run && !last) ||
                    (fc ? (base_row != 0 || ld_we) : (base_row != 0 && base_row != 128) || (ld_we && lb == gb));
        end
        // load, against the state before this clock's job end
        if (ld_we) begin
            n_ld = n_ld + 1;
            if (!fc && run) n_ov = n_ov + 1;
            if (fc ? run : (ld_row >= 256 || ld_row[6:0] >= rows || (run && lb == rbank) || (lb ? owed1 != 0 : owed0 != 0))) begin
                e_a = e_a + 1;
                if (e_a <= 3) $display("MONITOR (a): load into row %0d while bank %0d is read or still needed (t=%0t)", ld_row, rbank, $time);
            end
            wr[ld_row[8:0]] = 1'b1;
            if (!fc && ld_row[6:0] == rows - 1) begin if (lb) owed1 = npass; else owed0 = npass; end
        end
        // job end: release the bank after the last read of its last pass
        if (last) begin
            run = 1'b0;
            if (!fc) begin
                if (rbank) begin if (owed1 != 0) owed1 = owed1 - 1; if (owed1 == 0) wr[128 +: 128] = 128'd0; end
                else       begin if (owed0 != 0) owed0 = owed0 - 1; if (owed0 == 0) wr[0   +: 128] = 128'd0; end
            end
        end
        // job start
        if (go) begin
            n_job = n_job + 1;
            if (!fc && (gb ? owed1 == 0 : owed0 == 0)) c_bad = 1'b1;       // its last pass is already over
            if (c_bad) begin
                e_c = e_c + 1;
                if (e_c <= 3) $display("MONITOR (c): job on base row %0d with %0d rows missing, len %0d (t=%0t)", base_row, miss, len_rows, $time);
            end
            run = 1'b1; rbank = gb; cnt = 0; jlen = len_rd;
        end
    end
endmodule
