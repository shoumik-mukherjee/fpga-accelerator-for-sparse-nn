# Phase 5: whole-CNN energy with cell delays, chip xc7a35t (2026-12-28)

Same method as `phase4_power_gated.md`: post-route simulation with cell delays, matched clock (one BUFG), 100 MHz, 20 images, the same gates.
One step was added: the wire delays into vector ports are put back (section 5).
`g/` = `results/evidence/phase5_power_gated/`, `S` = `g/summary.log`.
Power = **VIVADO REPORT**, scaled to 100 MHz. Energy, sums and % = **COMPUTED** (power x cycles x 10 ns). Cycles, transitions, errs = **SIMULATION**.
Nothing here was measured on a board.

**Two things changed since Phase 4: the design (overlapped layers, fewer cycles) and the weights (messy B, seed 0). Every "Phase 4 -> Phase 5"
figure mixes both. How much each one contributes was not separated.**

## 1. Result (mean of 20 images)
| Energy per inference (nJ) | Phase 4 dense | Phase 4 2:4 | Phase 5 dense | Phase 5 2:4 | 2:4 vs dense, Phase 4 | Phase 5 | Source |
|---|---|---|---|---|---|---|---|
| conv1 | 3754.06 | 3970.99 | 3678.16 | 3685.88 | +5.8% | **+0.2%** | `S:777,801,805,810` |
| conv2 | 5967.58 | 3187.99 | 5972.90 | 3137.10 | -46.6% | **-47.5%** | `S:778,802,806,811` |
| fc | 398.37 | 213.99 | 395.94 | 220.42 | -46.3% | **-44.3%** | `S:779,803,807,812` |
| **total dynamic** | 10120.01 | 7372.97 | **10047.00** | **7043.40** | -27.1% | **-29.9%** | `S:780,804,808,809` |
| static | 24200.28 | 18508.91 | 19628.70 | 13877.93 | | | `S:816,819` |
| **including static** | 34320.29 | 25881.88 | **29675.70** | **20921.33** | -24.6% | **-29.5%** | `S:817,820,824` |

Cycles, one model alone: 25165 dense, 17567 2:4 (Phase 4: 31026 / 23429), `S:754,756`.

## 2. Gates (fixed before the run)
| Gate | Limit | Result | Verdict | Source |
|---|---|---|---|---|
| 2:4 energy including static at least 10% below Phase 4 | 23293.69 nJ | 20921.33 nJ (**-19.2%**) | **PASS** | `S:822` |
| 2:4 against dense, dynamic, no worse than Phase 4 | -27.1% | **-29.895%** | **PASS** | `S:823` |

## 3. Where the change comes from
- **Mostly time, not switching.** Of the 4960.54 nJ that the 2:4 model saves against Phase 4, 4630.98 nJ are static energy: the chip is on for
  fewer cycles (`S:819,820`). Dynamic energy went down by 4.5% (2:4) and 0.7% (dense) (`S:804,808`).
- **Power went up while the job got shorter.** 2:4 conv1: 30.845 -> 41.790 mW; conv2: 33.583 -> 40.758 mW (`S:852,858`). Each layer does the same number of multiplies in fewer cycles (the weight values also changed).
- conv1 is dense in both models. It now costs the 2:4 build almost the same as the dense build (+0.2%; Phase 4: +5.8%). The cause was not investigated.
- fc saves a little less (-44.3% instead of -46.3%).
- One step of the power report is 8.78 nJ (2:4 total) and 12.58 nJ (dense total). Only the conv2 change of the dense model is smaller than one step (`S:918-925`).

## 4. Checks
| Check | MODE 1 (dense) | MODE 2 (2:4) | Source in `g/gate/` |
|---|---|---|---|
| Bit-exact, done cycle | 20 of 20, errs=0, 25165 | 20 of 20, errs=0, 17567 | `m1_sdf.txt:121`, `m2_sdf.txt:121` |
| Output transitions checked / exact | 3442089 / 3426747 | 3438519 / 3429025 | `:51` in both |
| Largest early bus bit / lost wires | 37 ps / 0 | 40 ps / 0 | `:51` in both |
| Flip-flops / LUTs, all exact | 148 / 589 | 261 / 1023 | `:55-56` in both |
| Timing violations, X or Z | 0, 0 | 0, 0 | `:96,98,101` in both |
| Settled logic checks | 14562240 | 23486340 | `:135` in both |
| Input pins (1 image): transitions / exact / wire delay missing | 2526104 / 2526104 / 0 | 4038084 / 4038084 / 0 | last line of `pins_m1.txt`, `pins_m2.txt` |
| Verdict of both gates | PASS | PASS | `S:746-749` |
| Static timing at 10 ns, WNS / WHS | +1.373 / +0.024 ns | +1.581 / +0.028 ns | `g/impl.log:1394,2749` (VIVADO REPORT) |

## 5. The first try failed the gate
The first one-image test of the 2:4 build failed with 1037 hold violations at one block RAM (`g/first_try/smoke_m2_first_try_gate.txt:96`). They were false:
static timing shows at least +0.323 ns hold slack at those pins (`g/vector_delays.txt`). xsim drops the wire delays into vector ports, so the data arrived too early in the simulation
(a known limit of the Phase 4 run, harmless there). Fix: `scripts/sdf_add_vector_delays.py` puts these delays back. **No gate or limit was changed.**
For image 0, both builds, the switching activity with and without the fix is identical (`g/vector_delays.txt`, made with `scripts/cmp_saif.py`).
The other 19 images were not compared.

## 6. Known limits
- Vivado estimate from simulated activity, no board measurement. One place-and-route run per build, so small differences can be placement.
- Delays and settled logic are checked in sample windows: 11940 of 503300 cycles (dense) and of 351340 (2:4) (`g/gate/m1_sdf.txt:124`, `m2_sdf.txt:124`).
  Scores, violations and X time cover the whole simulation.
- Setup and hold come from static timing (section 4, last row), not from this simulation.
- Some bus bits switch up to 40 ps early (section 4).
- The builds hold one model each. On the board both models share one design, so these are not board energies.
- Chip: xc7a35t (Basys 3). Do not compare with the xc7a50t figures (EDGE board) as if it were the same chip.

## 7. Repeat (one Vivado at a time; times from `g/chain.log`)
```powershell
New-Item -ItemType Directory -Force build/power_phase5, build/power_phase5_gated | Out-Null    # the summary also needs build/phase4_ref (Phase 4 results)
vivado -mode batch -nojournal -log build/power_phase5/impl.log -source scripts/impl_phase5.tcl
vivado -mode batch -nojournal -log build/power_phase5_gated/smoke_m2.log -source scripts/power_phase5_gated.tcl -tclargs smoke 2   # 285 s
vivado -mode batch -nojournal -log build/power_phase5_gated/pins_2.log -source scripts/power_phase5_gated.tcl -tclargs pins 2      # 298 s
vivado -mode batch -nojournal -log build/power_phase5_gated/smoke_m1.log -source scripts/power_phase5_gated.tcl -tclargs smoke 1   # 242 s
vivado -mode batch -nojournal -log build/power_phase5_gated/pins_1.log -source scripts/power_phase5_gated.tcl -tclargs pins 1      # 458 s
vivado -mode batch -nojournal -log build/power_phase5_gated/flow_m1.log -source scripts/power_phase5_gated.tcl -tclargs mode 1     # 5232 s
vivado -mode batch -nojournal -log build/power_phase5_gated/flow_m2.log -source scripts/power_phase5_gated.tcl -tclargs mode 2     # 4903 s
vivado -mode batch -nojournal -log build/power_phase5_gated/summary.log -source scripts/power_phase5_gated.tcl -tclargs summary
```
