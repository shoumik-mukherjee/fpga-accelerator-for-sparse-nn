# Board bring-up step 17: Stage C UART pixel frames (A5 02), all 20 stored images, all 40 scores

Date: 2026-11-30. Board: `basys3_stagec.bit`, already programmed over JTAG. Port COM15. The dashboard was closed.
Nothing was programmed, rebuilt or simulated in this step.

Labels:
- **[HW-me]** = measured on hardware by me (`results/evidence/bringup_step17_uart_frames.log`).
- **[M]** = measured from a file or an offline command.
- **[E]** = expected.
- **[calc]** = computed.

> **Primary log: `results/evidence/bringup_step18_uart_frames_rerun.log`**. It is the user's clean rerun of `scripts/board_frame.py` after a USB drop, a power cycle and a Stage C reprogram. Result: `images=20 score_errs=0 pred_errs=0 cyc_errs=0 neg_errs=0` (its line 26).
> That file is **UTF-16LE with BOM and CRLF** (PowerShell 5.1 `Tee-Object`), committed unmodified. Read it with `Get-Content`, or `iconv -f UTF-16 -t UTF-8`.
> `bringup_step17_uart_frames.log` (below) is the first run. It was restored after a conversion mistake, so treat it as secondary.

## Result
**PASS [HW-me]:**
- All 20 frames returned status 00.
- pred_d and pred_s were correct for every image.
- All 40 scores per image (800 in total) were bit-exact with the golden reference.
- The cycle counts were 68973 / 61376 on every image.
- The bad-checksum frame was rejected with status 01 and did not run.
- The follow-up frame after it was correct.

Final line: `images=20 score_errs=0 pred_errs=0 cyc_errs=0 neg_errs=0` (log line 26), and the script exited with code 0.

Command (run once):
```powershell
& D:\Shoumik\fpga-accelerator-for-sparse-nn\.venv\Scripts\python.exe scripts/board_frame.py --port COM15
```
COM15 traffic was exactly what was allowed: 1 ping, 20 A5 02 frames (images 0-19), 1 bad-checksum frame (image 5), and 1 follow-up
frame (image 13). There were no retries.

## 1. Facts confirmed before writing the script
| Question | Answer | Source |
|---|---|---|
| Does the A5 02 frame carry raw pixels or q0? | **Raw pixels 0..255.** The board computes q0 = (254p+255)//510 itself, using shifts, when the pixel is written | `basys3_stagec.v:9` ("784 pixels 0..255"); `stagec_top.v:2,9,23` (`px_data` "pixel write (0..255)"), `:93-98` (q0 = ((254p+255)·32897)>>24 into `u_q0`) |
| What does `sc_pix.mem` hold? | **Raw pixels**: `pixels(xte[bsel])` = round(x·255) clamped to 0..255, image k at k·784, [y][x] | `python/cnn_24.py:242-243, 613, 644`. Value range 0..255, 15680 entries [M] |
| Frame source | `board/mem/sc_pix.mem`. It is byte-identical to the step-1 dump `vivado_nn24/stagec/board/pix.mem` [M, `cmp`] | — |
| Reply layout | `5A, status, pred_d, pred_s, cyc_d[23:0], cyc_s[23:0], 20×score_d, 20×score_s, chk`. 171 B (RLEN = 10+8·20+1), scores 32-bit big-endian, signed, checksum over bytes 1..169 | `basys3_stagec.v:12-13, 36, 177-179, 193-213, 218` |
| Status codes | 00 ok, 01 bad checksum (rest 0, no run), 02 unsupported | `basys3_stagec.v:14, 157-159, 201-202` |

## 2. Golden reference
- Scores: **`board/mem/scores.mem`**. For each image it holds 20 dense scores, then 20 2:4 scores (`python/cnn_24.py --board`, l.469-498). The xsim UART testbench uses the same file.
- Predictions: **`board/mem/expect.mem`** (label, pred_d, pred_s).
- Cross-check [M, offline]: `board/mem/scores.mem` is equal to the Stage C step-1 per-layer dumps
  `vivado_nn24/stagec/board/dense/scores.mem` + `s24/scores.mem` for all 20 images. Those dumps come from the IntNet trace,
  which is asserted equal to `IntNet.scores` in `cnn_24.py:585-586`.
- Cycles: expected 68973 / 61376 (`results/evidence/stagec_step6_sim.log:117`).

## 3. Offline checks before touching the board [M]
- **Frame for image 0:** `board_frame.py --build-only 0` builds 787 bytes with chk `98`. A separate re-implementation of
  `tb_board_stagec_uart.v` `classify(0,0)` (l.66-73) builds the **same 787 bytes**, both from `sc_pix.mem` and from the step-1
  `pix.mem`. The bad-checksum frame uses the same corruption as the testbench (`send(~chk)`, l.72).
- **Decoder self-test:** I encoded all 20 golden replies the way the RTL does (`basys3_stagec.v:197-213`). All 20 decode with no errors.
  The checks catch an injected score error (+1 on 2:4 score 3), a wrong cycle count and a flipped reply byte.
  622 of the 800 golden scores are negative, so the signed decoding was exercised.

## 4. Hardware run [HW-me]
| Check | Result | Log |
|---|---|---|
| Ping | `5a 00 47 4b 04 14 aa`, version 04 → continue | l.2-3 |
| Images 0-19 | status 00; pred = label on both models (k/k); cyc 68973/61376; 40 scores match | l.4-23 |
| Bad checksum (image 5, chk inverted) | status 01, payload all zero, 0 extra bytes in the next 0.5 s | l.24 |
| Follow-up (image 13) | status 00, pred 13/13, cyc 68973/61376, 40 scores match | l.25 |
| Summary | `images=20 score_errs=0 pred_errs=0 cyc_errs=0 neg_errs=0` | l.26 |

Round trip was 95-97 ms per frame [HW-me, log l.4-23]. A lower bound for this [calc] is:
- sending 787 B at 11520 B/s (8N1) ≈ 68.3 ms,
- receiving 171 B ≈ 14.8 ms,
- the 0.69 ms run.

That adds up to about 83.8 ms. The remaining ~12 ms is presumably USB/driver latency [U].

## Unconfirmed / limits
- **"Did not run" for the bad frame is inferred over the UART only.** The evidence is the status-01 reply, an all-zero payload, no
  result reply within 0.5 s, and a correct next frame. The RTL sets `uart_pend` only on a good checksum
  (`basys3_stagec.v:158`), and the xsim testbench proves directly that the run counter does not change (`tb_board_stagec_uart.v:117-121`). I did not watch the board's LEDs.
- The bad frame does overwrite the board's pixel buffer (`basys3_stagec.v:153` writes regardless of the checksum). This has no effect,
  because every valid frame rewrites all 784 bytes. The follow-up check (image 13 after image-5 data) shows this.
- The log was captured with PowerShell `Tee-Object`, which wrote UTF-8 with a BOM and CRLF. I then mis-converted it and
  restored it by reversing that conversion. The committed log is the original 26 lines with the BOM and CRs stripped. The
  `exit code: 0` line came from PowerShell (`$LASTEXITCODE`), not from the script, so it is not in the log.
