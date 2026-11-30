# Board bring-up step 16: Stage C (`basys3_stagec.bit`) on hardware

Date: 2026-11-30. Board state: `basys3_stagec.bit` programmed over JTAG ("End of startup status: HIGH", reported by the user).
USB-UART is COM15 and the dashboard was closed. Nothing was programmed or rebuilt in this step. The only traffic on COM15 was one `A5 00` ping.

Labels:
- **[HW-user]** = measured on hardware, reported by the user (no log file).
- **[HW-me]** = measured on hardware by me (command output below).
- **[sim]** = measured in simulation (file:line).
- **[calc]** = computed from the cited numbers.

Expectations come from `results/evidence/bringup_step12_stagec_expect.md` ("step 12").

## Results

| # | Item | Result | Label | vs step 12 |
|---|---|---|---|---|
| 1 | After programming: display | `----` | HW-user | **matches**: idle display `----` (step 12 §1, `basys3_stagec.v:236`) |
| 2 | LD4..0 / LD15 | follow SW4..0 / SW15 | HW-user | **matches**: LD4..0 = selected image, LD15 = SW15 (step 12 §1 LED table) |
| 3 | LD11 before the first run | off | HW-user | **matches**: LD11 off until the first result (step 12 §1) |
| 4 | Image 0, class | 0 on dense and on 2:4; decimal point lit on 2:4 | HW-user | **matches**: image k → class k; dp after the 2nd digit when SW15=1 (step 12 §1) |
| 5 | Image 0, time | `0689` dense, `0613` 2:4 (rightmost dp) | HW-user | **matches**: `0689` / `0613`, rightmost dp on 2:4 (step 12 timing table) |
| 6 | All 20 stored images | image k → class k on both models, LD13 + LD14 lit every time | HW-user | **matches**: image k → class k, LD13/LD14 lit (step 12, `expect.mem`, sim `stagec_step6_sim.log:97-116`) |
| 7 | Image 19, time | `0689` / `0613`, leading zero shown | HW-user | **matches**: same cycle count for every image; leading zero shown (step 12, `bin2bcd_seq.v` has no blanking) |
| 8 | UART ping | `5a 00 47 4b 04 14 aa` (PING OK, exit 0) | HW-me | **matches**: expected `5A 00 47 4B 04 14 AA` (step 12 §2; sim `stagec_step6_sim.log:217`) |

All 8 items match step 12. Only item 8 was checked by me; items 1-7 are as reported by the user.

## Ping output (item 8) [HW-me]
Command (run once, from `D:\Shoumik\wt-phase3`):
```powershell
& D:\Shoumik\fpga-accelerator-for-sparse-nn\.venv\Scripts\python.exe scripts/board_ping.py --port COM15
```
Output:
```
sent    : a5 00  (COM15, 115200 8N1)
received: 5a 00 47 4b 04 14 aa  (7 bytes)
marker  : 5a  OK
status  : 00
id      : 47 4b = 'GK'  OK
version : 04  Stage C (basys3_stagec.bit)
classes : 20
checksum: got aa, computed aa  OK
PING OK
exit code: 0
```

## Note for the presentation: what the board's µs mean
- **On the board: `0689` / `0613` µs** [HW-user]. These are whole µs = cycles / 100, rounded down, from **68973 / 61376 cycles**
  [sim, `stagec_step6_sim.log:117`; also `stagec_step5b_sim.log:79`]. Each number is the **time until that model finishes while both
  models share the board**. The dense core runs both conv1 layers first (dense conv1, then 2:4 conv1). Only after that do the two conv2 + FC
  chains run in parallel on their own cores. Difference: (61376 − 68973) / 68973 = **−11.0 %** [calc].
- **Single model (not shown on the board, simulation only):** dense alone **47325 cycles = 0.473 ms**, 2:4 alone
  **39728 cycles = 0.397 ms** (MODE=1 / MODE=2 "done", `results/evidence/stagec_step6p_summary.log:345`). The 2:4 figure is SDF-confirmed equal to RTL in
  commit fd5baac. Difference: (39728 − 47325) / 47325 = **−16.1 %** [calc].
  - Citation correction: the task notes cited `stagec_step5b_sim.log:79` for these figures. That line holds the shared-board
    68973 / 61376 cycles, not the single-model ones. The single-model figures are at `stagec_step6p_summary.log:345`.
