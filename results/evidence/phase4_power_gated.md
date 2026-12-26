# Phase 4: whole-CNN energy with cell delays (gated rerun, 2026-12-26)

Post-route simulation with cell delays, same routed design, windows and power method as `phase4_power.md`. That run had no cell delays.
Paths: `g/` = `results/evidence/phase4_power_gated/`, `S` = `g/summary.log`, `p4/` = `results/evidence/phase4_power/`.
Labels: power = **VIVADO REPORT**, scaled to 100 MHz; energy, sums, % and differences = **COMPUTED** (energy = power x cycles x 10 ns,
`S:740`); cycles, toggles, delays, gate counts, errs = **SIMULATION**. Other labels are given in place.
There is no power sensor on the board, so none of this is measured.

## 1. Result (mean of 20 images)
**The 2:4 saving went down: dynamic -28.4% -> -27.1%, including static -25.0% -> -24.6%.** conv1 now costs the 2:4 build
+5.8% (was +2.6%). conv1 is dense in both builds; the saving comes from conv2 and fc.

| Energy per inference (nJ) | dense old | dense new | 2:4 old | 2:4 new | 2:4 vs dense old | new | Source |
|---|---|---|---|---|---|---|---|
| conv1 | 3721.87 | 3754.06 | 3819.39 | 3970.99 | +2.6% | **+5.8%** | `S:763,787,791,796` |
| conv2 | 5944.49 | 5967.58 | 3171.37 | 3187.99 | -46.7% | **-46.6%** | `S:764,788,792,797` |
| fc | 398.16 | 398.37 | 213.67 | 213.99 | -46.3% | **-46.3%** | `S:765,789,793,798` |
| **total dynamic** | 10064.52 | **10120.01** | 7204.44 | **7372.97** | -28.4% | **-27.1%** | `S:766,790,794,795` |
| static | 24200.28 | 24200.28 | 18508.91 | 18508.91 | | | `S:802,805` |
| **including static** | 34264.80 | **34320.29** | 25713.35 | **25881.88** | -25.0% | **-24.6%** | `S:803,806,808` |

- New against old, dynamic: dense +0.6%, 2:4 +2.3% (`S:790,794`). Old = superseded (no cell delays).
- Device Static is 0.078 W (dense) and 0.079 W (2:4) in both runs (VIVADO REPORT, `S:804,807`).

## 2. What moved
Mean power in mW, only the parts that changed (`S:812-853`). Clocks, BRAM and DSP are equal in every layer of both builds.

| Layer | Logic dense old -> new | Signals dense old -> new | Logic 2:4 old -> new | Signals 2:4 old -> new |
|---|---|---|---|---|
| conv1 | 2.330 -> 2.480 | 3.310 -> 3.415 | 2.343 -> **3.110** (+32.8%) | 2.885 -> **3.290** (+14.0%) |
| conv2 | 1.373 -> 1.467 | 3.433 -> 3.482 | 1.965 -> 2.065 | 4.125 -> 4.200 |
| fc | 0.445 -> 0.445 | 1.695 -> 1.697 | 0.503 -> 0.505 | 1.705 -> 1.722 |

Energy per inference by component, nJ (`S:830-835,854-859`):

| Part | dense old | dense new | 2:4 old | 2:4 new |
|---|---|---|---|---|
| Clocks | 1332.46 | 1332.46 | 1385.46 | 1385.46 |
| Logic | 533.71 | 568.69 | 493.45 | 601.77 |
| Signals | 1020.37 | 1042.18 | 781.11 | 840.55 |
| BRAM | 6606.67 | 6606.67 | 4121.93 | 4121.93 |
| DSP | 597.26 | 597.26 | 445.99 | 445.99 |

Glitch power of image 0 in mW (COMPUTED: dynamic power with cell delays minus zero delay, `S:863-893`):

| Layer | dense zero delay | glitch old | glitch new | 2:4 zero delay | glitch old | glitch new |
|---|---|---|---|---|---|---|
| conv1 | 28.000 | 1.200 | 1.500 | 29.000 | 1.000 | **2.150** |
| conv2 | 35.850 | 0.600 | 0.750 | 32.750 | 0.850 | 1.050 |
| fc | 23.850 | 0.100 | 0.150 | 19.950 | 0.150 | 0.200 |

- Glitch power of the 2:4 build in conv1 more than doubled. This one item is most of the change: +151.59 of +168.52 nJ (`S:791,794`).
- **One report step** is 0.050 mW at 100 MHz (`S:900`). As energy: total 15.51 nJ dense, 11.71 nJ 2:4 (`S:905,909`).
  The fc differences (0.21 and 0.32 nJ) are smaller than one step, so the reports cannot resolve a change in fc. conv1, conv2 and the totals
  moved by more than one step (`S:902-909`).

## 3. Proof that the activity is new
| | MODE 1 (dense) | MODE 2 (2:4) | Source |
|---|---|---|---|
| Dates of the 60 windows with cell delays, old | 2026-12-23 23:12 to 23:45 | 2026-12-23 23:51 to 2026-12-24 00:37 | `g/activity_m1.log:9-68`, `g/activity_m2.log:9-68` |
| same, new | 2026-12-26 15:23 to 16:35 | 2026-12-26 16:45 to 18:33 | same lines |
| Content hash, image 0 conv1, old / new | f9658c08ed82 / 36dc1b59cb16 | 214381cc437d / 16b5777f322f | `:9` in both |
| Windows with a different hash | 60 of 60 | 60 of 60 | `:76` in both |
| Toggles conv1, old / new | 74043029 / 79325940 (+7.13%) | 68492045 / 92475793 (**+35.02%**) | `:70` in both |
| Toggles conv2, old / new | 73078781 / 77424717 (+5.95%) | 53225818 / 56090567 (+5.38%) | `:71` in both |
| Toggles fc, old / new | 3145901 / 3175150 (+0.93%) | 2019400 / 2033060 (+0.68%) | `:72` in both |
| **Toggles total, old / new** | 150267711 / 159925807 (**+6.43%**) | 123737263 / 150599420 (**+21.71%**) | `:73` in both |
| Zero-delay windows identical to the old ones | 6 of 6 | 6 of 6 | `:75` in both |

The identical zero-delay windows show that the method did not change; only the delays did. The routed checkpoints and netlists are
the old ones, compared by SHA-256 (`g/flow_m1.log:735-738`, `g/flow_m2.log:735-738`).

## 4. Gate results
| Check | MODE 1 (dense) | MODE 2 (2:4) | Source in `g/gate/` |
|---|---|---|---|
| Bit-exact, done cycle | 20 of 20, errs=0, 31026 | 20 of 20, errs=0, 23429 | `m1_sdf.txt:121`, `m2_sdf.txt:121` |
| Skipped cells (elaboration warnings) | 0 | 0 | `:9` in both |
| Cells in SDF / netlist | 2067 / 2067 | 3395 / 3395 | `:30` in both |
| Output transitions checked / exact | 2590343 / 2584565 | 3015575 / 3003211 | `:51` in both |
| Rest: early bus bits / lost wires / unexplained | 5778 (max 37 ps) / 0 / 0 | 12364 (max 40 ps) / 0 / 0 | `:33-51` in both (sums COMPUTED) |
| Flip-flops / LUTs, all exact | 135 / 592 | 241 / 1061 | `:55-56` in both |
| Timing violations | 0 | 0 | `:96` in both |
| X or Z on connected nets | 0 | 0 | `:98,101` in both |
| Settled logic checks / wrong | 14704080 / 0 | 24006420 / 0 | `:113` in both |
| Parameters read back | MODE 1, 20 images, 10000 ps | MODE 2, 20 images, 10000 ps | `:115-120` in both |
| Pin check (1 image): transitions / exact / unexplained | 2420018 / 2345996 / 0 | 3946135 / 3862102 / 0 | `pins_m1.txt:90`, `pins_m2.txt:91` |
| Verdict of both gates | PASS | PASS | `S:734-737` |

The layer ends are the same as before (`S:742-743`). All 60 windows with cell delays per build match 100% of the nets; the lowest
match, 99.28%, is a zero-delay window (`S:744`).

## 5. xsim faults found
| Fault | Evidence | Fix |
|---|---|---|
| 1. `-sdfmax` with `-generic_top` skips every cell delay, and xelab still reports success | old runs: 2067 (MODE 1) and 3395 (MODE 2) cells skipped, `phase4_audit.md:14-15`; cause in `phase4_sdf_fix.md:24-26` | values are defaults of a testbench copy, no `-generic_top` |
| 2. Wire delays into cells whose name has an escaped slash are dropped without a message | small circuit, only the names differ: net switches 1700 ps earlier, 4 false violations instead of 0, `g/faults/slash_name_test.txt:12-13,24-25` | same renaming in netlist and SDF (`scripts/sdf_flat_names.py`) |
| 3. The library CARRY4 can end on a wrong value when its input paths have different delays | one-image probe: 20 of 20 scores wrong; one carry output wrong at 121 and 198 clock edges, `g/faults/carry4_library_fault.txt:3-4,7` | own delay model `scripts/carry4_td.v`, delays from the SDF |
| 4. RAM32 cells with the same inner name share the delays of the first one | first smoke run with shared names: gate FAIL, 517 RAMD32 / RAMS32 transitions wrong (`g/faults/ram32_names_smoke1_gate.txt:48-49,142`) | unique names: 79 cells (MODE 1), 102 (MODE 2), `g/flow_m1.log:739`, `g/flow_m2.log:739` |

Wire delays lost by fault 2, counted in the SDF given to xsim (`g/faults/lost_wires.txt:3-12`):

| Run | Wires | Lost |
|---|---|---|
| Phase 3 FC matched clock, fbase / s24base | 2489 / 2754 | 1718 (69.0%) / 1999 (72.6%) |
| Phase 4 FC rerun (first gated one, superseded), fbase / s24base | 2489 / 2754 | 1718 (69.0%) / 1999 (72.6%) |
| Phase 4 FC rerun with all delays (-30.8%, unchanged), fbase / s24base; source `phase4_sdf_fix.md`, section 2b | 2177 / 2442 | 0 / 0 |
| Phase 3 whole CNN, MODE 1 / 2 | 8408 / 14109 | 4321 (51.4%) / 7258 (51.4%) |
| Phase 4 whole CNN, old, MODE 1 / 2 | 8535 / 14259 | 4373 (51.2%) / 7327 (51.4%) |
| **Phase 4 whole CNN, this run, MODE 1 / 2** | 8055 / 13514 | **0 / 0** |

This run has fewer wires because 480 / 745 of them are inside the carry model instead (`g/flow_m1.log:740`, `g/flow_m2.log:740`).

## 6. Known limits
- xsim drops the wire delays into vector ports of DSP and BRAM cells: 692 (MODE 1) and 1213 (MODE 2) active pins (`S:736-737`). The
  outputs of these cells depend only on the clock pin (`g/gate/pins_m1.txt:95-96`, `g/gate/pins_m2.txt:96-97`).
  Direct test, MODE 2, image 0, delays put back: total toggles are the same in all three windows. Only 4 outputs differ in
  conv1 and 4 in conv2, all unconnected (`NLW_*_UNCONNECTED`), and only in time: by 0.2 to 1.1 ps per toggle (COMPUTED: time
  difference / toggles, all 8 outputs, `g/faults/vector_ports.txt:10,12`). fc has no difference (`:13-14`; toggles `:9,11,13`). Not repeated for MODE 1, where the same clock-pin rule was checked.
- Some bus bits switch up to 40 ps early (section 4).
- Delays and settled logic are checked in sample windows only: 11940 of 620520 cycles (MODE 1) and of 468580 (MODE 2). Scores,
  violations and X time cover the whole simulation (`g/gate/m1_sdf.txt:124-125`, `g/gate/m2_sdf.txt:124-125`).
- Setup and hold come from static timing, not from this simulation.
- One place-and-route run per build, so small differences between the builds can also be placement. Why the 2:4 build
  glitches more in conv1 was not investigated.
- Phase 3 whole-CNN energy was not rerun and stays ON HOLD. It must not be compared with the figures above.

## 7. Run times and how to repeat
Times and memory are read from the run log (`g/chain.log:5,7,10,12,15`): tool run time, not a design result.

| Step | Time | Peak memory of the tools | Line in `g/chain.log` |
|---|---|---|---|
| Smoke test, MODE 2, 1 image | 334 s | 1,985 MB | `:5` |
| MODE 1, 20 images + power | 4,584 s | 1,410 MB | `:10` |
| MODE 2, 20 images + power | 7,194 s | 1,684 MB | `:12` |
| Pin check MODE 1 / MODE 2 | 497 s / 315 s | 1,540 / 1,671 MB | `:15`, `:7` |

After the first gated probe, 2 of the 3 allowed fix attempts were used (carry model, RAM names; from the session record, not a log).
Needs the old results in `build/power_phase4`. One Vivado at a time:
```powershell
New-Item -ItemType Directory -Force build/power_phase4_gated | Out-Null
vivado -mode batch -nojournal -log build/power_phase4_gated/smoke_m2.log -source scripts/power_phase4_gated.tcl -tclargs smoke 2
vivado -mode batch -nojournal -log build/power_phase4_gated/flow_m1.log -source scripts/power_phase4_gated.tcl -tclargs mode 1
vivado -mode batch -nojournal -log build/power_phase4_gated/flow_m2.log -source scripts/power_phase4_gated.tcl -tclargs mode 2
vivado -mode batch -nojournal -log build/power_phase4_gated/pins_1.log -source scripts/power_phase4_gated.tcl -tclargs pins 1
vivado -mode batch -nojournal -log build/power_phase4_gated/pins_2.log -source scripts/power_phase4_gated.tcl -tclargs pins 2
vivado -mode batch -nojournal -log build/power_phase4_gated/summary.log -source scripts/power_phase4_gated.tcl -tclargs summary
python -I scripts/compare_activity.py --old build/power_phase4 --new build/power_phase4_gated --mode 1    # and --mode 2
```
