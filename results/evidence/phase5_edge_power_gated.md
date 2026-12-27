# Phase 5: whole-CNN energy with cell delays, EDGE chip xc7a50t (2026-12-28)

Same method, images, windows and checks as `phase5_power_gated.md` (post-route simulation with cell delays, matched clock, 100 MHz, 20 images),
but built, simulated and analysed again for the EDGE board's chip, `xc7a50tftg256-1`. All files are separate.
`g/` = `results/evidence/phase5_edge_power_gated/`, `S` = `g/summary.log`.
Power = **VIVADO REPORT**, scaled to 100 MHz. Energy, sums and % = **COMPUTED** (power x cycles x 10 ns). Cycles, transitions, errs = **SIMULATION**.
Nothing here was measured on a board.

## 1. Result (mean of 20 images)
| Energy per inference (nJ) | Dense | 2:4 | 2:4 vs dense | Source |
|---|---|---|---|---|
| conv1 | 3678.16 | 3685.88 | **+0.2%** | `S:728` |
| conv2 | 5972.90 | 3137.10 | **-47.5%** | `S:729` |
| fc | 395.94 | 220.42 | **-44.3%** | `S:730` |
| **total dynamic** | **10047.00** | **7043.40** | **-29.9%** | `S:731` |
| static | 19628.70 | 13877.93 | | `S:752,754` |
| **including static** | **29675.70** | **20921.33** | **-29.5%** | `S:752,754,756` |

Cycles, one model alone: 25165 dense, 17567 2:4 (`S:707,708`). conv1 is dense in both models.
The two pass limits of the xc7a35t run compare with Phase 4 on that chip, so they do not apply here. No Phase 4 run exists for this chip.

## 2. These figures are equal to those of the xc7a35t. Why?
Every energy figure above is the same as in `phase5_power_gated.md`. That looked like a mix-up of files, so it was checked (`g/same_figures_check.txt`):
- It is not a mix-up: all 132 power reports of this run name `xc7a50tftg256-1`, none names the xc7a35t, and all 120 activity files were written during this run.
- Vivado made the same netlist for both chips, and the same set of delays: the delay files differ only in the order of the lines inside a cell
  (compared cell by cell with `scripts/cmp_chip_runs.py`). All 120 activity files are equal to those of the other run, apart from the date.
- With that input, dynamic and static power are the same in all 132 reports. The reports differ in what is available on the chip (for example 32600 instead of 20800 LUTs) and slightly in the package's thermal values.

So this run is not an independent confirmation of the xc7a35t result. It says what Vivado reports for this chip, and no more.
Do not mix the two sets or treat them as one chip: real chips and boards can differ where the Vivado model does not.

## 3. Checks
| Check | MODE 1 (dense) | MODE 2 (2:4) | Source in `g/gate/` |
|---|---|---|---|
| Bit-exact, done cycle | 20 of 20, errs=0, 25165 | 20 of 20, errs=0, 17567 | `m1_sdf.txt:121`, `m2_sdf.txt:121` |
| Output transitions checked / exact | 3442089 / 3426747 | 3438519 / 3429025 | `:51` in both |
| Largest early bus bit / lost wires | 37 ps / 0 | 40 ps / 0 | `:51` in both |
| Flip-flops / LUTs, all exact | 148 / 589 | 261 / 1023 | `:55-56` in both |
| Timing violations, X or Z | 0, 0 | 0, 0 | `:96,98,101` in both |
| Settled logic checks | 14562240 | 23486340 | `:135` in both |
| Input pins (1 image): transitions / exact / wire delay missing | 2526104 / 2526104 / 0 | 4038084 / 4038084 / 0 | last line of `pins_m1.txt`, `pins_m2.txt` |
| Verdict of both gates | PASS | PASS | `S:699-702` |
| Static timing at 10 ns, WNS / WHS | +1.373 / +0.024 ns | +1.581 / +0.028 ns | `g/impl.log:1395,2750` (VIVADO REPORT) |
| Slice LUTs / BRAM tiles / DSPs | 808 / 14.5 / 9 | 1287 / 25 / 18 | `g/m1_util.rpt:35,106,121`, `m2_util.rpt` (VIVADO REPORT) |

No gate or limit was changed. The wire delays into vector ports are put back as in the xc7a35t run (section 5 of that note).

## 4. Known limits
- Vivado estimate from simulated activity, no board measurement. One place-and-route run per build.
- Delays and settled logic are checked in sample windows: 11940 of 503300 cycles (dense) and of 351340 (2:4) (`g/gate/m1_sdf.txt:124`, `m2_sdf.txt:124`).
  Scores, violations and X time cover the whole simulation.
- Setup and hold come from static timing (section 3), not from this simulation. Some bus bits switch up to 40 ps early (section 3).
- One step of the power report is 12.58 nJ (dense total) and 8.78 nJ (2:4 total) (`S:778,779`).
- The builds hold one model each, without UART, display and clock generator. On the board both models share one design, so these are not board energies.

## 5. Repeat (one Vivado at a time; times from `g/chain.log`)
```powershell
New-Item -ItemType Directory -Force build/power_phase5_edge, build/power_phase5_edge_gated | Out-Null
vivado -mode batch -nojournal -log build/power_phase5_edge/impl.log -source scripts/impl_phase5_edge.tcl                                     # 157 s
vivado -mode batch -nojournal -log build/power_phase5_edge_gated/smoke_m2.log -source scripts/power_phase5_edge_gated.tcl -tclargs smoke 2   # 249 s
vivado -mode batch -nojournal -log build/power_phase5_edge_gated/pins_2.log -source scripts/power_phase5_edge_gated.tcl -tclargs pins 2      # 285 s
vivado -mode batch -nojournal -log build/power_phase5_edge_gated/smoke_m1.log -source scripts/power_phase5_edge_gated.tcl -tclargs smoke 1   # 190 s
vivado -mode batch -nojournal -log build/power_phase5_edge_gated/pins_1.log -source scripts/power_phase5_edge_gated.tcl -tclargs pins 1      # 215 s
vivado -mode batch -nojournal -log build/power_phase5_edge_gated/flow_m1.log -source scripts/power_phase5_edge_gated.tcl -tclargs mode 1     # 3138 s
vivado -mode batch -nojournal -log build/power_phase5_edge_gated/flow_m2.log -source scripts/power_phase5_edge_gated.tcl -tclargs mode 2     # 4126 s
vivado -mode batch -nojournal -log build/power_phase5_edge_gated/summary.log -source scripts/power_phase5_edge_gated.tcl -tclargs summary
```
