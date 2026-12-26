// tb/job_ov_mon.v -- monitor for overlapped core jobs (accel_top_ov / accel24_top_ov) and the capture of their results.
// Watches the PINS of one core and the capture register behind it. Everything is sampled on the falling clock edge.
// What is right is derived from the accepted lengths and the beats alone: a job is `len` clocks with pe_valid, its 8 lane
// sums are computed here (signed 8x8 into 32 bit), and its result is due exactly 3 clocks after its last beat. The DUT's
// res_v is only compared with that. All e_* counters must stay 0:
//   e_cap   res_v missing, early, late or extra; acc_flat not the expected sums in the clock where the result is due;
//           with cap_en, acc_r not the expected sums one clock later; an unknown (X) operand in a beat
//   e_mix   beats of one job added to another: a first beat without exactly one pe_clear since the last beat of the job
//           before, pe_clear together with pe_valid or in the middle of a job, a beat without an accepted job
//   e_ser   with cap_en, a result captured while the serializer is busy: less than 8 clocks after the captured one before,
//           or ser_on without ser_last; also a capture that was not followed by exactly 8 ser_on clocks
//   e_left  a job that was accepted but not finished when `flush` rises (end of the run)
// n_acc accepts, n_job jobs finished (from beats), n_res res_v pulses: the TB checks that they are equal.
// n_b2b = jobs with exactly one empty beat in front of them: the proof that jobs really overlap.
`timescale 1ns/1ps
module job_ov_mon #(
    parameter ID = 0                         // printed in the messages
) (
    input wire         clk,
    input wire         en,                   // 0 during reset and weight init
    input wire         flush,                // rises once, at the end of the run
    input wire         accept,               // go & rdy
    input wire [11:0]  len,                  // beats
    input wire         pe_valid,
    input wire         pe_clear,
    input wire [63:0]  w_flat,
    input wire [63:0]  d_flat,
    input wire         res_v,
    input wire [255:0] acc_flat,
    input wire         cap_en,               // 1 = results are captured into acc_r and serialized
    input wire [255:0] acc_r,
    input wire         ser_on,
    input wire         ser_last              // ser_on on lane 7
);
    integer e_cap = 0, e_mix = 0, e_ser = 0, e_left = 0, n_acc = 0, n_job = 0, n_res = 0, n_b2b = 0;
    wire [31:0] errs = e_cap + e_mix + e_ser + e_left;

    reg [11:0]        q [0:15];              // lengths of accepted jobs whose first beat has not come yet
    integer           wp = 0, rp = 0;
    integer           t = 0, t_last = 0, t_cap = 0, nclr = 0, left = 0, lanes = 0, i;
    reg               act = 1'b0, have_cap = 1'b0, chk_r = 1'b0, fl = 1'b0;
    reg               p1 = 1'b0, p2 = 1'b0, p3 = 1'b0;      // job finished 1 / 2 / 3 clocks ago
    reg [255:0]       s1, s2, s3, cap_s;
    reg signed [31:0] sum [0:7];

    task f_cap; input [8*48-1:0] m; begin
        e_cap = e_cap + 1; if (e_cap <= 3) $display("JOB_MON %0d (e_cap): %0s (t=%0t)", ID, m, $time);
    end endtask
    task f_mix; input [8*48-1:0] m; begin
        e_mix = e_mix + 1; if (e_mix <= 3) $display("JOB_MON %0d (e_mix): %0s (t=%0t)", ID, m, $time);
    end endtask
    task f_ser; input [8*48-1:0] m; begin
        e_ser = e_ser + 1; if (e_ser <= 3) $display("JOB_MON %0d (e_ser): %0s (t=%0t)", ID, m, $time);
    end endtask

    always @(negedge clk) if (en) begin
        t = t + 1;
        // ---- capture register, one clock after the result was due
        if (chk_r && acc_r !== cap_s) f_cap("acc_r is not the sum of the job");
        chk_r = 1'b0;
        // ---- serializer clocks (a capture in clock r is serialized in r+1 .. r+8)
        if (ser_on === 1'b1) begin
            lanes = lanes + 1;
            if (!have_cap) f_ser("serializer runs without a capture");
        end
        // ---- result: due exactly 3 clocks after the last beat
        if (res_v !== p3) begin
            if (p3) f_cap("res_v missing in the clock it is due"); else f_cap("res_v in a wrong clock");
        end
        if (p3) begin
            if (acc_flat !== s3) f_cap("acc_flat is not the sum of the job");
            if (cap_en === 1'b1) begin chk_r = 1'b1; cap_s = s3; end
        end
        if (res_v === 1'b1) begin
            n_res = n_res + 1;
            if (cap_en === 1'b1) begin
                if (have_cap && t - t_cap < 8) f_ser("less than 8 clocks between two captures");
                if (ser_on === 1'b1 && ser_last !== 1'b1) f_ser("capture while the serializer is busy");
                if (have_cap && lanes != 8) f_ser("not exactly 8 lanes serialized per capture");
                have_cap = 1'b1; t_cap = t; lanes = 0;
            end
        end
        p3 = p2; s3 = s2; p2 = p1; s2 = s1; p1 = 1'b0;
        // ---- beats
        if (pe_valid === 1'b1) begin
            if ((^w_flat) === 1'bx || (^d_flat) === 1'bx) f_cap("unknown operand");   // X sums would compare equal to X
            if (!act) begin
                if (rp == wp) f_mix("beat without an accepted job");
                else begin
                    act = 1'b1; left = q[rp & 15]; rp = rp + 1;
                    for (i = 0; i < 8; i = i + 1) sum[i] = 32'sd0;
                    if (nclr != 1) f_mix("first beat without exactly one pe_clear");
                    if (n_job > 0 && t - t_last == 2) n_b2b = n_b2b + 1;
                end
            end
            if (act) begin
                for (i = 0; i < 8; i = i + 1) sum[i] = sum[i] + $signed(w_flat[i*8 +: 8]) * $signed(d_flat[i*8 +: 8]);
                left = left - 1;
                if (left == 0) begin
                    act = 1'b0; nclr = 0; t_last = t; n_job = n_job + 1; p1 = 1'b1;
                    for (i = 0; i < 8; i = i + 1) s1[i*32 +: 32] = sum[i];
                end
            end
            if (pe_clear !== 1'b0) f_mix("pe_clear together with a beat");
        end else begin
            if (pe_valid !== 1'b0 || (pe_clear !== 1'b0 && pe_clear !== 1'b1)) f_mix("pe_valid or pe_clear unknown");
            if (pe_clear === 1'b1) begin
                if (act) f_mix("pe_clear in the middle of a job"); else nclr = nclr + 1;
            end
        end
        // ---- accepted job: its first beat comes in a later clock, so this is last
        if (accept !== 1'b0) begin
            n_acc = n_acc + 1;
            if (accept !== 1'b1 || (^len) === 1'bx || len == 12'd0 || wp - rp > 14) f_mix("bad accept or length");
            else begin q[wp & 15] = len; wp = wp + 1; end
        end
        // ---- end of the run
        if (flush && !fl) begin
            if (act || rp != wp || p1 || p2 || p3) begin
                e_left = e_left + 1; $display("JOB_MON %0d (e_left): unfinished job at the end (t=%0t)", ID, $time);
            end
            if (have_cap && lanes != 8) f_ser("last capture not serialized in 8 clocks");
        end
        fl = flush;
    end
endmodule
