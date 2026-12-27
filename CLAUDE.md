# CLAUDE.md

## 1. Project
Low-power FPGA accelerator for sparse neural-network inference.
Current approach: **2:4 structured sparsity** (`rtl_nn/accel24_top.v`), compared against a dense
always-on design (`rtl_nn/accel_top.v`, with/without Phase-2 zero gating).
Main board: **EDGE Artix 7** (Invent Logics, `xc7a50tftg256-1`), branch `phase5-edge`, worktree `D:\Shoumik\wt-phase5`; **not yet tested on the board**.
The Basys 3 was the board of Phase 3; its results stay "measured on the Basys 3".
(Basys 3 version of Phase 5: branch `phase5`. Phase 4: branch `el-phase4`, worktree `D:\Shoumik\wt-phase4`. Phase 3: branch `el-phase3`, worktree `D:\Shoumik\wt-phase3`; main checkout: `D:\Shoumik\fpga-accelerator-for-sparse-nn`).

### Status and results
**PHASE 5 on the EDGE Artix 7 (2026-12-28): design, bitstream, programming script, dashboard and energy done; not yet tested on the board.**
Report: `results/evidence/phase5_edge.md`. Lab guide: `docs/BOARD_TEST_EDGE.md`.
- Design: overlapped jobs in the cores (`rtl_nn/*_ov.v`, from branch `exp-job-overlap`) and new weights (messy B, seed 0, `board/mem_phase5/`). The older cores and `board/mem/` are unchanged.
- SIMULATION, bit-exact 20/20: one model alone 25165 (dense) / 17567 (2:4) cycles (`results/evidence/phase5/ov_top_mode1.log:136`, `ov_top_mode2.log:136`); COMPUTED: 17567/25165 - 1 = -30.2%.
- SIMULATION, EDGE top from the 50 MHz pin, both models: 33984 / 26386 cycles, 20/20 images, UART frames 20/20 (`results/evidence/phase5_edge/edge_board.log:156`, `edge_board_uart.log:157`); COMPUTED: 26386/33984 - 1 = -22.4%.
- VIVADO REPORT, EDGE build at 100 MHz: WNS +1.361 / WHS +0.036 ns (`results/evidence/phase5_edge/board_build_timing.rpt:141`); 1828 Slice LUTs, 2017 registers, 30.5 BRAM tiles, 18 DSPs (`board_build_util.rpt:35,40,106,121`).
- Accuracy, 20,000 test images (SIMULATION, Python integer model, not xsim): 94.93% dense, 94.30% 2:4 (`results/evidence/phase5/export.log:21`).
- Whole-CNN energy per inference, 2:4 vs dense, gated flow (COMPUTED from VIVADO REPORT power). Two chips: never mix or compare them as if they were the same:
  xc7a35t: dynamic 10047.00 vs 7043.40 nJ, **-29.9%**; incl. static 29675.70 vs 20921.33 nJ, **-29.5%** (`results/evidence/phase5_power_gated.md`);
  xc7a50t (EDGE): dynamic 10047.00 vs 7043.40 nJ, **-29.9%**; incl. static 29675.70 vs 20921.33 nJ, **-29.5%**; own run, equal because Vivado gives the same netlist and delays for both chips, so not an independent confirmation (`results/evidence/phase5_edge_power_gated.md`).
- Basys 3 bitstream of the same design: `board/out/phase5/basys3_phase5.bit`, not run on a board either (`results/evidence/phase5.md`).
- The dashboard on this branch shows Phase 5; its energy figures still say "being updated".

**Next:** board test of `board/out/phase5_edge/edge_phase5.bit`: double-click `1_Program_Board.bat`, then follow `docs/BOARD_TEST_EDGE.md`.

**PHASE 4 (2026-12-26): design, bitstream and whole-CNN energy done; its bitstream has not run on a board.**
- Change: `conv_runner` has two activation banks, so the next patch loads while the core computes. Same weights, conv1 dense in both models, cores unchanged: `results/evidence/phase4_step1.md`.
- SIMULATION, bit-exact 20/20: one model alone 31026 (dense) / 23429 (2:4) cycles (`results/evidence/phase4_step1_mode1_bounds.log:76`, `phase4_step1_mode2_bounds.log:76`); COMPUTED: 23429/31026 - 1 = -24.5%.
- SIMULATION, board build, both models running: 43899 / 36302 cycles (`results/evidence/phase4_regress_plain.log:38`); COMPUTED: 36302/43899 - 1 = -17.3%. Regression 40/40 (`:44`).
- Whole-CNN energy per inference, 2:4 vs dense, post-route simulation with cell delays, gated (COMPUTED from VIVADO REPORT power; `results/evidence/phase4_power_gated.md`):
  dynamic 10120.01 vs 7372.97 nJ, **-27.1%** (`results/evidence/phase4_power_gated/summary.log:766`); incl. static 34320.29 vs 25881.88 nJ, **-24.6%** (`:803,806,808`).
  Per layer: conv1 **+5.8%**, conv2 **-46.6%**, fc **-46.3%** (`:763-765`). Known xsim limits: section 6 of that note.
- VIVADO REPORT, board build at 100 MHz: WNS +1.210 / WHS +0.024 ns (`results/evidence/phase4_stagec_build_timing.rpt:141`); 1822 Slice LUTs, 1979 registers, 30.5 BRAM tiles, 18 DSPs (`results/evidence/phase4_stagec_build_util.rpt:35,40,106,121`).
- Step A, conv1 pruning (accuracy experiment): rejected, mean drop 0.320 points against a limit of 0.3 (SIMULATION, Python integer model, not xsim: `results/evidence/phase4_step2_conv1_prune.log:123,125`). Step B (pruned conv1 on the 2:4 core): skipped because of that (`results/evidence/phase4_overnight.md`).
- Clock trial, place and route only: timing met at 8.5 ns, WNS +0.602 ns (VIVADO REPORT, `results/evidence/phase4_clock_trial_p8.5_timing.rpt:141`). The board clock stays 100 MHz.
- Its board test (`docs/BOARD_TEST_PHASE4.md`) has not been done.

**PHASE 3 COMPLETE (2026-12-09)**, pushed to origin `el-phase3`.
Phase 3 whole-CNN energy: superseded (simulations without cell delays), see `results/evidence/phase4_sdf_fix.md`.
FC layer and gating figures use matched clock modelling (one BUFG in every out-of-context build; bit-exact simulation before every power number; VIVADO REPORT power, COMPUTED %):
- FC layer energy per inference, s24base vs fbase, post-route simulation with cell delays, gated, mean of img0..4: 59.24 vs 41.00 nJ, **-30.8%**
  (COMPUTED from VIVADO REPORT power, `results/evidence/phase4_sdf_fix/fc_all_delays/summary.log:747`; rerun 2026-12-26, limits: `results/evidence/phase4_sdf_fix.md`, section 5).
- Clock-enable gating, same weights: **+1.7..+3.4%** more energy (pgated vs pbase, s24gated vs s24base,
  `results/evidence/fc_power_matched_clock.md:67-68`): gating saves nothing, skipping work (2:4) does.
  The gating figures come from zero-delay simulations, so they contain no glitches (`results/evidence/phase4_sdf_fix.md`, section 6).
- Dashboard v5 with the hologram replay of the board run (Demo). Final check:
  `results/evidence/final_check_phase3.log` (Node ALL PASS + selftest 64/64, Demo browser 21 PASS, regress -k nn 23/23,
  verified modules unchanged since `dash-before-holo`).
The older gating figures below (+2.3..+3.1%) were made with an unbuffered,
unrouted out-of-context clock and are superseded by the ones above; they are kept for the record.

Done (from commit history): Step 3b 4-design flow (pbase / pgated / s24base / s24gated);
Step 5 real INT8 MNIST CNN, FC layer on hardware; Step 6 SDF simulation flow; Step 7 Stage A/B Basys-3 demo
+ USB-UART; 20-class demo network; Stage C (whole CNN on chip, `docs/STAGE_C_PLAN.md` option C);
dashboard v5 (Welcome / Guide / Demo / Hardware / How it works / Pipeline; whole-CNN figures
only; Demo with v3 + v4 board link, hologram replay of the board run (real conv1 weights), `?fakeboard=4|3` test mode); board bring-up.

FC layer, s24base (2:4) vs dense always-on (sources copied from `vivado_nn24/` into `results/evidence/`):
- VIVADO REPORT: LUTs **-3.3%** (88 vs 91, vs pbase): `results/evidence/power_cnn.log:2869` (same in `results/evidence/power_nn24.log:2332`)
  88 = Slice LUTs (physical sites, `results/evidence/s24base_util.rpt:35`; pbase 91 at `results/evidence/pbase_util.rpt:35`); 104 in `results/evidence/s24base_summary.txt` counts LUT primitives (16 dual-use sites).
- SIMULATION: **bit-exact**, post-route simulation with cell delays, 6.0 ns img0..4 `PASS errs=0` (+ 5.0 ns margin run): `results/evidence/phase4_sdf_fix/fc_all_delays/full.log:603-611,618`
- VIVADO REPORT: WNS **+1.377 ns** at 6.0 ns / 166.667 MHz: `results/evidence/s24base_timing.rpt:141,154` (old unbuffered-clock build; matched-clock s24base WNS is +1.102 ns: `results/evidence/fc_power_mc/s24base_timing.rpt:141,154`)
- VIVADO REPORT, finding: clock-enable gating saved nothing in Vivado's power model (pgated energy/job +2.3..+3.1% vs
  fbase; s24gated worse than s24base; zero-delay runs): `results/evidence/power_cnn.log:2806-2810`. Skipping work (2:4) saves energy.

Board bring-up: **DONE (2026-11-30)** with the Phase 3 design, Basys 3, 20-class "mix20" network (MNIST digits + 10 Quick, Draw! doodles):
- MEASURED ON THE BOARD (reported by the user): Stage A/B `basys3_demo.bit` 20/20 stored images correct on both cores, 7-seg 1227 / 630 cycles, ping v03: `results/evidence/bringup_step3_bitstreams.md:193`.
- MEASURED ON THE BOARD (reported by the user): Stage C `basys3_stagec.bit` stand-alone, image k -> class k on both models for all 20, LD13 + LD14 lit, 7-seg 0689 / 0613 µs; ping `5a 00 47 4b 04 14 aa` (v04, run by Claude Code): `results/evidence/bringup_step16_stagec_hw.md:14-45`.
- MEASURED ON THE BOARD (user's rerun): UART pixel frames (A5 02) for 20/20 images, 800/800 scores bit-exact, 68973 / 61376 cycles, bad checksum rejected: `results/evidence/bringup_step18_uart_frames_rerun.log:26` (UTF-16).
- MEASURED ON THE BOARD (reported by the user): live drawing over Web Serial (Brave, file://), dashboard v4, "star", 40 scores bit-exact with the page model: `results/evidence/stagec_step7_dashboard.md:92`.
- MEASURED ON THE BOARD: `scripts/board_up.py` reprogram + ping, End of startup HIGH, `BOARD READY (version 04, 20 classes)`: `results/evidence/board_up_test.log:5,22`.
- COMPUTED: 61376/68973 - 1 = -11.0% (time until each model finishes, both sharing the board); SIMULATION: one model alone 47,325 / 39,728 cycles (`results/evidence/stagec_step6p_summary.log:345`).
- There is no power sensor on the board: all power and energy comes from Vivado. Why the Clocks row differed between the early unbuffered builds: `results/evidence/clock_power_investigation.md`.
- The old FC-layer builds (`vivado_nn24/impl_*.dcp`) have the same unbuffered, unrouted clock (superseded by the matched-clock builds); the gating +2.3..+3.1% vs fbase comes from the Clocks row (gating alone, same weights: +3.0..+3.6%; gating from zero-delay runs): `results/evidence/fc_clock_check.md`.

Dashboard v5 (2026-12-09): whole-CNN figures only, its energy figures are the superseded Phase 3 ones; Demo hologram replay of the board run; `?fakeboard=4|3` test mode. Checks are in `results/evidence/dash_final_check.log` (Node 45 PASS, selftest 64/64, regress -k nn 23/23, headless Demo 21 PASS, page passes at 5 sizes). Screenshots: `results/evidence/dash_final/`. Report: `results/evidence/dash_final_progress.md`.

Phase 3 deliverables done (report, PPT, paper, poster, team docs; pushed 2026-12-09). Optional later: 'Behind the numbers' slide, simulation video.

## 2. Repo map
| Path | Contents |
|---|---|
| `rtl_nn/` | Accelerator RTL (single source): `accel24_top.v` (2:4 top), `stream_rd_24.v`, `accel_top.v` (dense top), `accel_ctrl.v`, `pe_array.v`, `sparse_mac.v`, `stream_rd_ctrl.v`, `simple_dp_bram.v` |
| `rtl_nn/` Stage C | `stagec_top.v` (whole mix20 CNN of both models on the two unchanged cores, option C; `MODE` 0 both / 1 dense / 2 2:4), `conv_runner.v` (one conv layer on one core; since Phase 4 two activation banks, loading overlaps compute), `fc_runner.v` (FC layer 400 -> NOUT + first argmax), `patch_gen.v` (im2col addresses, 2x2-pool-window order), `requant_pool.v` (IntNet-exact requant + 2x2 max-pool, 1 DSP) |
| `rtl_nn/` Phase 5 | `*_ov.v`: overlapped-job versions of the cores and of the whole-CNN top (`stagec_top_ov.v`); the files without `_ov` are the unchanged Phase 4 design |
| `rtl/` | `mac_array_top.v` only: Phase-4 MAC-array power benchmark |
| `tb/` | Self-checking testbenches: `tb_nn24.v` (2:4), `tb_nn.v` (dense), `tb_accel_top.v`, `tb_pe_array_replay.v`, `tb_read_path.v`, `tb_top.v`, GUI/wave demos (`tb_nn_gui.v`, `tb_wave_demo.v`) |
| `tb/` Stage C | `tb_stagec_cores.v` (step 2: conv layouts on the unchanged cores), `tb_requant_pool.v` (step 3), `tb_patch_gen.v` (step 4), `tb_conv_runner.v` (step 5a: one layer at a time vs step-1 dumps), `tb_stagec_top.v` (step 5b: pixels in, scores out, both models), `tb_stagec_power.v` (step 6p: energy runs of one model, MODE 1/2), `act_bank_mon.v` (Phase 4: activation bank and row-2047 monitors on the core pins) |
| `board/` EDGE | `rtl/edge_phase5.v` (MMCM 50 -> 100 MHz, protocol v4), `edge_artix7.xdc` (pins from the official master XDC rev 2.1), `build_board_edge.tcl` (-> `out/phase5_edge/`), `tb/tb_edge.v`, `tb/tb_edge_uart.v` |
| `board/` Phase 5 | `rtl/basys3_exp.v` + `build_board_phase5.tcl` (Basys 3, -> `out/phase5/`), `mem_phase5/` (new weights, 20 images, golden scores; from `python/export_phase5.py`) |
| root | `1_Program_Board.bat`, `2_Open_Dashboard.bat`: double-click launchers for the EDGE board |
| `board/` | Basys-3 demo: `rtl/basys3_top.v` (Stage A/B, protocol v3) + uart_rx/tx, seg7, bin2bcd; `rtl/basys3_stagec.v` (Stage C: whole CNN from pixels, protocol v4); `basys3.xdc`; `build_board.tcl` / `build_board_stagec.tcl` / `build_board_phase4.tcl` (Phase 4 bitstream -> `out/phase4/`); `mem/` ROMs (Stage C: `sc_*.mem`); `tb/tb_board.v`, `tb_board_uart.v`, `tb_board_stagec.v` (stand-alone), `tb_board_stagec_uart.v` (PC side over UART); `out/` (ignored) |
| `python/` | `golden_model.py`, `gen_24.py` (2:4 pruning + golden vectors), `gen_sparse.py`, `gen_vectors.py`, `cnn_24.py` (MNIST/mix20 CNN, IntNet, `--board`/`--web`/`--stagec` export), `check_stagec.py` (step-1 done-check: recompute every layer, numpy only), `gen_patch_ref.py` (step 4: expected patch_gen streams), `exp_conv1_24.py` (Phase 4: conv1 pruning accuracy experiment), `requirements.txt` |
| `scripts/` | `regress.py` (one-command regression); `synth_nn24.tcl`, `power_nn24.tcl`, `signoff_nn24.tcl` (Phase 3 flow); `export_dash.py` (writes `dashboard/data/hw.js`); older flows `synth_nn.tcl`, `synth_top.tcl`, `power_nn.tcl`, `power_top.tcl`, `measure_power.tcl`, `power_demo_*.tcl`; SAIF repair `fix_saif.py`, `check_saif_fix.tcl`; `synth_check.tcl` |
| `scripts/` Stage C | `power_stagec.tcl` (step 6p: whole-CNN energy, dense vs 2:4), `saif_prep.py` (fast SAIF pre-pass for it), `check_saif_prep.tcl` (proves saif_prep.py == the old Tcl steps), `time_saif_steps.tcl` (times the old steps), `synth_ooc.tcl` (OOC synthesis of one Stage C module, 10 ns) |
| `scripts/` Phase 4 energy | `power_phase4_gated.tcl` (whole-CNN energy with cell delays, gated: use this one), `signoff_nn24_sdf.tcl` (FC layer, same idea), `power_phase4.tcl` (first Phase 4 run, no cell delays, superseded; its routed designs are the input of the gated flow) |
| `scripts/` Phase 5 | `impl_phase5.tcl` + `power_phase5_gated.tcl` (energy, xc7a35t), `impl_phase5_edge.tcl` + `power_phase5_edge_gated.tcl` (energy, xc7a50t), `sdf_add_vector_delays.py` (wire delays into vector ports), `cmp_saif.py`, `mutate_ov.py` |
| `scripts/` EDGE board | `board_up_edge.py` (program over JTAG + ping; refuses a wrong chip or a running Vivado), `program_edge.tcl`, `check_edge_pins.py`; offline tests `test_board_up_edge.py`, `test_program_edge.tcl` |
| `scripts/` SDF tools | `sdf_flat_names.py` (prepares netlist + SDF for xsim: cell names, carry model), `carry4_td.v` (CARRY4 delay model, simulation only), delay gates `check_sdf_cnn.py` (whole CNN), `check_sdf_fc.py` (FC), `check_sdf_pins.py` (input pins of clocked cells), `check_sdf_delays.py` (first FC gate; the others import it), `compare_activity.py` (proves that the SAIFs are new) |
| `scripts/` other | `clock_trial_phase4.tcl` (Phase 4 board design at a shorter clock period, no bitstream); matched-clock copies `synth_nn24_mc.tcl`, `power_nn24_mc.tcl`, `signoff_nn24_mc.tcl`, `power_stagec_mc.tcl` with `fc_bufg_wrap.v`, `stagec_bufg_wrap.v` |
| `scripts/` board | `board_up.py` (demo recovery: program over JTAG + ping, `BOARD READY` line; auto-detects the FTDI port), `program_board.tcl` (JTAG/SRAM programming of the single Digilent target, never flash), `board_ping.py` (A5 00 ping, decodes version / classes / checksum), `board_frame.py` (Stage C A5 02 pixel frames for the stored images vs golden scores + bad-checksum test) |
| `scripts/` GUI | `make_project.tcl` (Vivado project `vivado_proj/sparse_nn_accel.xpr`), `sim_waves.tcl` + `sparse_nn_accel.wcfg` (sim_1 wave view), `demo_gui.tcl` (xsim GUI demo, dense vs 2:4 on mix20 conv2), `make_gui_project.tcl`, `wave_demo.tcl` (wave layout for tb_wave_demo) |
| `scripts/` tests | `test_dashboard_v4.js` (Node: dashboard v4 frame/parser, fake board + `fakeboard.js` through `board.js`, wording, badges, whole-CNN figures, selftest 64/64), `dash_pages.js` (headless Edge page pass: every page/tab/step at one size, layout + console checks, shots; env W/H/RED/DIR) with `dash_cdp.js`, `dash_holo_shots.js` (hologram replay stages from `holo_demo.html`), `test_demo_fakeboard.js` (headless Edge over CDP: Demo hologram with `?fakeboard=`, skip/Esc/click, no reply, bad reply, different answers, USB drop, 10 drawings), `test_board_up.py` (board_up.py port picker, fake port lists), `test_program_board.tcl` (tclsh: program_board.tcl target choice with stubbed Vivado commands) |
| `constrs/` | `accel_ooc.xdc` (out-of-context constraints) |
| `docs/` | `BOARD_TEST_EDGE.md` (lab guide for the EDGE board), `BOARD_TEST_PHASE5.md` (same design on the Basys 3), `STAGE_C_PLAN.md` (Stage C plan, option C, MAC table), `BOARD_TEST_PHASE4.md` (commands, expected values and checklist for the Phase 4 board test) |
| `.claude/agents/` | Project subagents: `coder.md`, `reviewer.md`, `tester.md` |
| `constraints/`, `mem/` | Empty (`.gitkeep` only) |
| `dashboard/` | Browser dashboard: `index.html`, `selftest.html`, `js/` (`cnn.js` = bit-exact IntNet, `board.js` = Web Serial link v3 + v4, `demo.js`, `holo.js` (WebGL hologram replay in the Demo), `fakeboard.js` (test-only fake Web Serial board, inert without `?fakeboard=`), `hardware.js`, `pipeline.js`, `how.js`, `app.js`, `icons.js`), `css/holo.css`, `holo_demo.html` (stand-alone hologram prototype), `data/hw.js` (from `export_dash.py`), `data/model.js` + `selftest.js` (from `cnn_24.py --web`) |
| `results/evidence/` | Committed copies of the logs and reports every cited number comes from (Vivado, xsim, board runs) |
| `vivado_out/` | Committed Phase-4 reports (power/timing/util, baseline vs gated) |
| `vivado_nn24/`, `vivado_nn/`, `build/`, `data/`, `ref/` | Generated outputs (git-ignored) |

## 3. Toolchain
- Windows 11, PowerShell. Give every command in PowerShell syntax.
- Vivado v2026.1 (as the logs show), installed at `D:\vivado\2026.1\Vivado`. **xsim only; never use
  iverilog** (no `regress.py --sim iverilog`). `regress.py` finds xsim via `XILINX_VIVADO`, `--vivado <dir>`, or that path.
- Python: this worktree has no `.venv`. Activate the main checkout's venv:
  `D:\Shoumik\fpga-accelerator-for-sparse-nn\.venv\Scripts\Activate.ps1`
  Packages: `python/requirements.txt` (numpy, torch cpu, pyserial, ...).
- Main board: EDGE Artix 7 (Invent Logics), part `xc7a50tftg256-1`, 50 MHz clock on pin N11 (MMCM makes 100 MHz). USB-UART (FPGA TX C4, RX D4, 115200 baud)
  and JTAG share USB port U9 (FT2232H, USB 0403:6010). Display segments active low, digit enables active high, digit[0] is the left one.
- Phase 3 board: Digilent Basys 3, part `xc7a35tcpg236-1`, 100 MHz clock on pin W5. USB-UART (RsRx B18,
  RsTx A18) shares the PROG micro-USB with JTAG programming.

## 4. How to run (project root; commands as documented in the scripts)
Regression (run after every RTL change):
```powershell
python scripts/regress.py              # full run (xsim)
python scripts/regress.py --quick      # sparsity sweep only at 50 %
python scripts/regress.py --list       # list tests
python scripts/regress.py -k nn        # only tests whose name contains "nn"
python scripts/regress.py --data phase5 -j 4   # Phase 5 weights (board/mem_phase5), 4 tests at a time
```
Test data / models:
```powershell
python python/gen_24.py [out_dir]      # 2:4 vectors (synth_nn24.tcl generates them if missing)
python python/cnn_24.py                # train/reuse, evaluate, export FC layer to vivado_nn24/cnn
python python/cnn_24.py --task mix20   # 20-class demo network
python python/cnn_24.py --board        # Basys-3 ROMs -> board/mem/
python python/cnn_24.py --web          # model + self-test -> dashboard/data/
```
Stage C golden dumps + check (as run in step 1; `$s` = scratch dir, board/web outputs there were diffed vs committed):
```powershell
& D:\Shoumik\fpga-accelerator-for-sparse-nn\.venv\Scripts\python.exe python/cnn_24.py --task mix20 --stagec --board --board_out "$s\board_mem" --web --web_out "$s\web"
& D:\Shoumik\fpga-accelerator-for-sparse-nn\.venv\Scripts\python.exe python/check_stagec.py
```
Synthesis, power, SDF simulation (Phase 3):
```powershell
vivado -mode batch -source scripts/synth_nn24.tcl [-tclargs force] [-tclargs cnn]
vivado -mode batch -source scripts/power_nn24.tcl -log vivado_nn24/power_nn24.log
vivado -mode batch -source scripts/power_nn24.tcl -tclargs cnn       # after synth_nn24 -tclargs cnn
vivado -mode batch -nojournal -log vivado_nn24/signoff.log -source scripts/signoff_nn24.tcl
```
**Warning:** `signoff_nn24.tcl`, `signoff_nn24_mc.tcl`, `power_stagec.tcl`, `power_stagec_mc.tcl` and `power_phase4.tcl` lose the cell
delays in their SDF simulations (`results/evidence/phase4_sdf_fix.md`, sections 2 and 6). Do not use them for energy; use the gated flows below.

Whole-CNN energy with cell delays, gated (Phase 4; one Vivado at a time; needs the routed designs in `build/power_phase4`):
```powershell
New-Item -ItemType Directory -Force build/power_phase4_gated | Out-Null
vivado -mode batch -nojournal -log build/power_phase4_gated/smoke_m2.log -source scripts/power_phase4_gated.tcl -tclargs smoke 2   # 1 image, no power
vivado -mode batch -nojournal -log build/power_phase4_gated/flow_m1.log -source scripts/power_phase4_gated.tcl -tclargs mode 1     # dense, 20 images
vivado -mode batch -nojournal -log build/power_phase4_gated/flow_m2.log -source scripts/power_phase4_gated.tcl -tclargs mode 2     # 2:4, 20 images
vivado -mode batch -nojournal -log build/power_phase4_gated/pins_1.log -source scripts/power_phase4_gated.tcl -tclargs pins 1      # wire delays at input pins
vivado -mode batch -nojournal -log build/power_phase4_gated/pins_2.log -source scripts/power_phase4_gated.tcl -tclargs pins 2
vivado -mode batch -nojournal -log build/power_phase4_gated/summary.log -source scripts/power_phase4_gated.tcl -tclargs summary    # needs all of the above
```
FC-layer energy with cell delays, gated (needs the inputs in `build/sdf_fix/fc`):
```powershell
New-Item -ItemType Directory -Force build/sdf_fix/fc2 | Out-Null
vivado -mode batch -nojournal -log build/sdf_fix/fc2/selftest.log -source scripts/signoff_nn24_sdf.tcl -tclargs selftest   # negative tests of the gate
vivado -mode batch -nojournal -log build/sdf_fix/fc2/signoff.log -source scripts/signoff_nn24_sdf.tcl                      # full run
vivado -mode batch -nojournal -log build/sdf_fix/fc2/summary.log -source scripts/signoff_nn24_sdf.tcl -tclargs summary     # tables again, from the files
```
Board bitstream (build only; programming needs explicit OK, see rules):
```powershell
vivado -mode batch -nojournal -log board/build_board.log -source board/build_board.tcl
New-Item -ItemType Directory -Force board/out/phase4 | Out-Null
vivado -mode batch -nojournal -log board/out/phase4/build.log -source board/build_board_phase4.tcl   # Phase 4
```
EDGE board (Phase 5; build only):
```powershell
New-Item -ItemType Directory -Force board/out/phase5_edge | Out-Null
vivado -mode batch -nojournal -log board/out/phase5_edge/build.log -source board/build_board_edge.tcl
```
Programming (needs explicit OK, SRAM only): `python scripts/board_up_edge.py` or `1_Program_Board.bat`.
Phase 5 energy commands: section 7 of `results/evidence/phase5_power_gated.md` (xc7a35t), section 5 of `results/evidence/phase5_edge_power_gated.md` (xc7a50t).
Programming and testing the Phase 4 bitstream: `docs/BOARD_TEST_PHASE4.md` (`board_up.py` needs `--expect-version 4` for it).
Dashboard data from Vivado/simulation logs:
```powershell
python scripts/export_dash.py          # reads results/evidence/phase5 and phase5_edge; the old options are gone
```
Result sources (copies in `results/evidence/`):
- VIVADO REPORT: `vivado_nn24/*_power.rpt`, `*_util.rpt`, `*_timing.rpt`, `*_summary.txt`, `vivado_nn24/power_*.log`,
  `board/out/{timing,util,drc}.rpt`, `board/out/stagec/{timing,util,drc}.rpt`, `board/out/phase4/{timing,util,drc}.rpt`,
  `results/evidence/phase4_power_gated/summary.log` (whole-CNN power) and `results/evidence/phase4_sdf_fix/fc_all_delays/summary.log` (FC power); their energy lines are COMPUTED.
- SIMULATION: `vivado_nn24/signoff.log`, `vivado_nn24/signoff/` (SDF xsim runs without cell delays; their power figures are VIVADO REPORT),
  `build/regress/` logs, `results/evidence/phase4_step1_*.log`, `results/evidence/phase4_power_gated/gate/`,
  `results/evidence/stagec_step*_sim.log`; mix20 accuracy `results/evidence/mix20_eval.log:7-13`
  (`python/cnn_24.py` output, not xsim).
- MEASURED ON THE BOARD: `results/evidence/bringup_step16_stagec_hw.md`, `results/evidence/bringup_step18_uart_frames_rerun.log`
  (UTF-16), `results/evidence/board_up_test.log`.

### Demo recovery
EDGE board: double-click `1_Program_Board.bat` again (or run `scripts/board_up_edge.py`). The rest of this section is for the Basys 3.

If the board is power-cycled or the USB drops (JTAG programming is volatile; flash still holds an old design), run:
```powershell
& D:\Shoumik\fpga-accelerator-for-sparse-nn\.venv\Scripts\python.exe scripts/board_up.py                                # Stage C (default)
& D:\Shoumik\fpga-accelerator-for-sparse-nn\.venv\Scripts\python.exe scripts/board_up.py --bit board/out/basys3_demo.bit # Stage A/B
```
It works with any Basys 3: no serial number or COM name is hard-coded. It auto-detects the board's USB-UART (the one
serial port with USB vendor ID 0403, FTDI; `--port COMn` overrides) and programs the single Digilent JTAG target over
JTAG (SRAM only, never the QSPI flash) with `scripts/program_board.tcl`. Then it pings and ends with
`BOARD READY (version 04, 20 classes)` or the failing step. It fails clearly on zero or several FTDI ports / Digilent
targets (connect only one board). Close the dashboard first (it holds the COM port) and any Vivado Hardware Manager
(it may hold the JTAG target); `board_up.py` refuses to run while another Vivado is open.
Offline tests (no board): `python scripts/test_board_up.py` (port picker), `tclsh scripts/test_program_board.tcl <none|one|two|other_only>` (target choice).
If no COM port appears but Device Manager shows USB Serial Converter A and B: Device Manager > USB Serial Converter B > Properties > Advanced > tick Load VCP, then replug. (Seen 2026-12-09; port became COM12.)

## 5. Rules
- RTL must be synthesizable Verilog: no latches, aim for 0 synthesis warnings.
- Every RTL change is followed by the regression (`python scripts/regress.py`); results stay bit-exact vs the NumPy golden model.
- Honesty: label every number with exactly one of
  **MEASURED ON THE BOARD** (name the board; so far only the Basys 3 has results; cite the log or say "reported by the user"),
  **VIVADO REPORT** (read from a Vivado report/log: power and energy estimates, utilization, WNS/WHS; cite file:line),
  **SIMULATION** (from an xsim run: bit-exact checks, cycle counts, latency; cite the log line),
  **COMPUTED** (arithmetic on the above; state the formula and inputs), or
  **DESIGN** (a constant fixed in the RTL/Python source; cite file:line).
  Never call a Vivado or simulation number "measured", and never put "estimate" next to MEASURED ON THE BOARD.
  Never invent or estimate numbers and present them as results.
- Work one step at a time. After each step, stop and report what changed and what was verified.
- Never `git push`, merge, rebase, or delete branches without explicit OK. Commit only when asked.
- Do not program the board or open the hardware manager unless asked.
- Keep explanations short; prefer showing the command and the result.
- Utilization numbers come from the util report's `Slice LUTs` and `Block RAM Tile` rows, not from cell counts (`BOARDC_BUILD`/`*_summary.txt` count LUT/RAMB primitives).
- Stage C: `accel_top` writes a weight row and a data row on the same `ld_we`. Every activation load must point
  `ld_addr_w` at the reserved unused row (currently 2047); step 5's TB must check weight rows are unchanged.

## Notes
- `PHASE3_HANDOFF.md` was lost; its contents were supplied by the user and are recorded in "Status" above.
