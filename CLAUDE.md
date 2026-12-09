# CLAUDE.md

## 1. Project
Low-power FPGA accelerator for sparse neural-network inference.
Current approach: **2:4 structured sparsity** (`rtl_nn/accel24_top.v`), compared against a dense
always-on design (`rtl_nn/accel_top.v`, with/without Phase-2 zero gating).
Branch `el-phase3`, worktree `D:\Shoumik\wt-phase3` (main checkout: `D:\Shoumik\fpga-accelerator-for-sparse-nn`).

### Status and results
**PHASE 3 COMPLETE (2026-12-09)**, pushed to origin `el-phase3`. Final energy figures, all with matched clock modelling
(one BUFG in every out-of-context build; bit-exact simulation before every power number; VIVADO REPORT power, COMPUTED %):
- Whole CNN (Stage C), 2:4 vs dense: dynamic energy per inference **-23.9%** (10465.98 vs 7969.79 nJ,
  `results/evidence/stagec_power_mc/summary.log:406`), incl. static **-16.9%** (`results/evidence/stagec_power_matched_clock.md`).
- FC layer, s24base vs fbase (SDF sign-off, mean of img0..4): **-30.8%** (`results/evidence/fc_power_mc/signoff.log:995`).
- Clock-enable gating, same weights: **+1.7..+3.4%** more energy (pgated vs pbase, s24gated vs s24base,
  `results/evidence/fc_power_matched_clock.md:67-68`): gating saves nothing, skipping work (2:4) does.
- Dashboard v5 with the hologram replay of the board run (Demo), matched-clock figures only. Final check:
  `results/evidence/final_check_phase3.log` (Node ALL PASS + selftest 64/64, Demo browser 21 PASS, regress -k nn 23/23,
  verified modules unchanged since `dash-before-holo`).
The older figures below (-30.3% FC, +2.3..+3.1% gating, -43.3% / -25.6% / -18.0% whole CNN) were made with an unbuffered,
unrouted out-of-context clock and are superseded by the ones above; they are kept for the record.

Done (from commit history): Step 3b 4-design flow (pbase / pgated / s24base / s24gated);
Step 5 real INT8 MNIST CNN, FC layer on hardware; Step 6 SDF sign-off; Step 7 Stage A/B Basys-3 demo
+ USB-UART; 20-class demo network; Stage C (whole CNN on chip, `docs/STAGE_C_PLAN.md` option C);
dashboard v5 (Welcome / Guide / Demo / Hardware / How it works / Pipeline; whole-CNN figures only, matched-clock
energy (-23.9%); Demo with v3 + v4 board link, hologram replay of the board run (real conv1 weights), `?fakeboard=4|3` test mode); board bring-up.

FC layer, s24base (2:4) vs dense always-on (sources copied from `vivado_nn24/` into `results/evidence/`):
- VIVADO REPORT: energy/inference **-30.3%** (power from the glitch-aware SDF sign-off activity, mean of img0..4, vs fbase):
  `results/evidence/signoff.log:994`
- VIVADO REPORT: LUTs **-3.3%** (88 vs 91, vs pbase): `results/evidence/power_cnn.log:2869` (same in `results/evidence/power_nn24.log:2332`)
  88 = Slice LUTs (physical sites, `results/evidence/s24base_util.rpt:35`; pbase 91 at `results/evidence/pbase_util.rpt:35`); 104 in `results/evidence/s24base_summary.txt` counts LUT primitives (16 dual-use sites).
- SIMULATION: **bit-exact**, SDF 6.0 ns img0..4 `PASS errs=0` (+ 5.0 ns margin run): `results/evidence/signoff.log:292-298`
- VIVADO REPORT: WNS **+1.377 ns** at 6.0 ns / 166.667 MHz: `results/evidence/s24base_timing.rpt:141,154` (old unbuffered-clock build; matched-clock s24base WNS is +1.102 ns: `results/evidence/fc_power_mc/s24base_timing.rpt:141,154`)
- VIVADO REPORT, finding: clock-enable gating saved nothing in Vivado's power model (pgated energy/job +2.3..+3.1% vs
  fbase; s24gated worse than s24base): `results/evidence/power_cnn.log:2806-2810`. Skipping work (2:4) saves energy.

Board bring-up: **DONE (2026-11-30)**, Basys 3, 20-class "mix20" network (MNIST digits + 10 Quick, Draw! doodles):
- MEASURED ON THE BOARD (reported by the user): Stage A/B `basys3_demo.bit` 20/20 stored images correct on both cores, 7-seg 1227 / 630 cycles, ping v03: `results/evidence/bringup_step3_bitstreams.md:193`.
- MEASURED ON THE BOARD (reported by the user): Stage C `basys3_stagec.bit` stand-alone, image k -> class k on both models for all 20, LD13 + LD14 lit, 7-seg 0689 / 0613 µs; ping `5a 00 47 4b 04 14 aa` (v04, run by Claude Code): `results/evidence/bringup_step16_stagec_hw.md:14-45`.
- MEASURED ON THE BOARD (user's rerun): UART pixel frames (A5 02) for 20/20 images, 800/800 scores bit-exact, 68973 / 61376 cycles, bad checksum rejected: `results/evidence/bringup_step18_uart_frames_rerun.log:26` (UTF-16).
- MEASURED ON THE BOARD (reported by the user): live drawing over Web Serial (Brave, file://), dashboard v4, "star", 40 scores bit-exact with the page model: `results/evidence/stagec_step7_dashboard.md:92`.
- MEASURED ON THE BOARD: `scripts/board_up.py` reprogram + ping, End of startup HIGH, `BOARD READY (version 04, 20 classes)`: `results/evidence/board_up_test.log:5,22`.
- COMPUTED: 61376/68973 - 1 = -11.0% (time until each model finishes, both sharing the board); SIMULATION: one model alone 47,325 / 39,728 cycles (`results/evidence/stagec_step6p_summary.log:345`).
- VIVADO REPORT only (no power sensor on the board): whole-CNN dynamic energy -43.3% raw (`results/evidence/stagec_step6p_summary.log:402`); -25.6% sparsity-only is COMPUTED from it.
- COMPUTED, clock-adjusted energy (`scripts/clock_adjusted_energy.py`): the 2:4 out-of-context build's Clocks row is about 6.1 mW vs 12.7 mW dense, so the 2:4 build is charged the dense clock power: whole-CNN dynamic **-25.6%**, incl. static **-18.0%** (`results/evidence/clock_adjusted_energy.md:31-32`). Investigation of the Clocks difference: `results/evidence/clock_power_investigation.md` Superseded by the matched-clock rerun below.
- VIVADO REPORT, matched clock (2026-12-09, both builds with one BUFG, `scripts/power_stagec_mc.tcl`, bit-exact SDF 20/20): whole-CNN dynamic energy 10465.98 vs 7969.79 nJ, **-23.9%** COMPUTED (`results/evidence/stagec_power_mc/summary.log:406`); incl. static **-16.9%** COMPUTED. Write-up: `results/evidence/stagec_power_matched_clock.md`. The dashboard uses these.
- FC-layer builds (`vivado_nn24/impl_*.dcp`) have the same unbuffered, unrouted clock; -30.3% holds under every clock assumption tried, the gating +2.3..+3.1% vs fbase comes from the Clocks row (gating alone, same weights: +3.0..+3.6%): `results/evidence/fc_clock_check.md`.

Dashboard v5 (2026-12-09): whole-CNN figures only, with matched-clock energy (-23.9%, `results/evidence/dash_matched_clock_check.log`; was clock-adjusted until then); Demo hologram replay of the board run; `?fakeboard=4|3` test mode. Checks are in `results/evidence/dash_final_check.log` (Node 45 PASS, selftest 64/64, regress -k nn 23/23, headless Demo 21 PASS, page passes at 5 sizes). Screenshots: `results/evidence/dash_final/`. Report: `results/evidence/dash_final_progress.md`.

**Next:** Phase 3 deliverables done (report, PPT, paper, poster, team docs; pushed 2026-12-09). Optional later: 'Behind the numbers' slide, simulation video, port to the EDGE Artix-7 board.

## 2. Repo map
| Path | Contents |
|---|---|
| `rtl_nn/` | Accelerator RTL (single source): `accel24_top.v` (2:4 top), `stream_rd_24.v`, `accel_top.v` (dense top), `accel_ctrl.v`, `pe_array.v`, `sparse_mac.v`, `stream_rd_ctrl.v`, `simple_dp_bram.v` |
| `rtl_nn/` Stage C | `stagec_top.v` (whole mix20 CNN of both models on the two unchanged cores, option C; `MODE` 0 both / 1 dense / 2 2:4), `conv_runner.v` (one conv layer on one core), `fc_runner.v` (FC layer 400 -> NOUT + first argmax), `patch_gen.v` (im2col addresses, 2x2-pool-window order), `requant_pool.v` (IntNet-exact requant + 2x2 max-pool, 1 DSP) |
| `rtl/` | `mac_array_top.v` only: Phase-4 MAC-array power benchmark |
| `tb/` | Self-checking testbenches: `tb_nn24.v` (2:4), `tb_nn.v` (dense), `tb_accel_top.v`, `tb_pe_array_replay.v`, `tb_read_path.v`, `tb_top.v`, GUI/wave demos (`tb_nn_gui.v`, `tb_wave_demo.v`) |
| `tb/` Stage C | `tb_stagec_cores.v` (step 2: conv layouts on the unchanged cores), `tb_requant_pool.v` (step 3), `tb_patch_gen.v` (step 4), `tb_conv_runner.v` (step 5a: one layer at a time vs step-1 dumps), `tb_stagec_top.v` (step 5b: pixels in, scores out, both models), `tb_stagec_power.v` (step 6p: energy runs of one model, MODE 1/2) |
| `board/` | Basys-3 demo: `rtl/basys3_top.v` (Stage A/B, protocol v3) + uart_rx/tx, seg7, bin2bcd; `rtl/basys3_stagec.v` (Stage C: whole CNN from pixels, protocol v4); `basys3.xdc`; `build_board.tcl` / `build_board_stagec.tcl`; `mem/` ROMs (Stage C: `sc_*.mem`); `tb/tb_board.v`, `tb_board_uart.v`, `tb_board_stagec.v` (stand-alone), `tb_board_stagec_uart.v` (PC side over UART); `out/` (ignored) |
| `python/` | `golden_model.py`, `gen_24.py` (2:4 pruning + golden vectors), `gen_sparse.py`, `gen_vectors.py`, `cnn_24.py` (MNIST/mix20 CNN, IntNet, `--board`/`--web`/`--stagec` export), `check_stagec.py` (step-1 done-check: recompute every layer, numpy only), `gen_patch_ref.py` (step 4: expected patch_gen streams), `requirements.txt` |
| `scripts/` | `regress.py` (one-command regression); `synth_nn24.tcl`, `power_nn24.tcl`, `signoff_nn24.tcl` (Phase 3 flow); `export_dash.py` (writes `dashboard/data/hw.js`); older flows `synth_nn.tcl`, `synth_top.tcl`, `power_nn.tcl`, `power_top.tcl`, `measure_power.tcl`, `power_demo_*.tcl`; SAIF repair `fix_saif.py`, `check_saif_fix.tcl`; `synth_check.tcl` |
| `scripts/` Stage C | `power_stagec.tcl` (step 6p: whole-CNN energy, dense vs 2:4), `saif_prep.py` (fast SAIF pre-pass for it), `check_saif_prep.tcl` (proves saif_prep.py == the old Tcl steps), `time_saif_steps.tcl` (times the old steps), `synth_ooc.tcl` (OOC synthesis of one Stage C module, 10 ns) |
| `scripts/` board | `board_up.py` (demo recovery: program over JTAG + ping, `BOARD READY` line; auto-detects the FTDI port), `program_board.tcl` (JTAG/SRAM programming of the single Digilent target, never flash), `board_ping.py` (A5 00 ping, decodes version / classes / checksum), `board_frame.py` (Stage C A5 02 pixel frames for the stored images vs golden scores + bad-checksum test) |
| `scripts/` GUI | `make_project.tcl` (Vivado project `vivado_proj/sparse_nn_accel.xpr`), `sim_waves.tcl` + `sparse_nn_accel.wcfg` (sim_1 wave view), `demo_gui.tcl` (xsim GUI demo, dense vs 2:4 on mix20 conv2), `make_gui_project.tcl`, `wave_demo.tcl` (wave layout for tb_wave_demo) |
| `scripts/` tests | `test_dashboard_v4.js` (Node: dashboard v4 frame/parser, fake board + `fakeboard.js` through `board.js`, wording, badges, whole-CNN figures, selftest 64/64), `dash_pages.js` (headless Edge page pass: every page/tab/step at one size, layout + console checks, shots; env W/H/RED/DIR) with `dash_cdp.js`, `dash_holo_shots.js` (hologram replay stages from `holo_demo.html`), `test_demo_fakeboard.js` (headless Edge over CDP: Demo hologram with `?fakeboard=`, skip/Esc/click, no reply, bad reply, different answers, USB drop, 10 drawings), `test_board_up.py` (board_up.py port picker, fake port lists), `test_program_board.tcl` (tclsh: program_board.tcl target choice with stubbed Vivado commands) |
| `constrs/` | `accel_ooc.xdc` (out-of-context constraints) |
| `docs/` | `STAGE_C_PLAN.md` (Stage C plan, option C, MAC table) |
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
- Board: Digilent Basys 3, part `xc7a35tcpg236-1`, 100 MHz clock on pin W5. USB-UART (RsRx B18,
  RsTx A18) shares the PROG micro-USB with JTAG programming.

## 4. How to run (project root; commands as documented in the scripts)
Regression (run after every RTL change):
```powershell
python scripts/regress.py              # full run (xsim)
python scripts/regress.py --quick      # sparsity sweep only at 50 %
python scripts/regress.py --list       # list tests
python scripts/regress.py -k nn        # only tests whose name contains "nn"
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
Synthesis, power, sign-off (Phase 3):
```powershell
vivado -mode batch -source scripts/synth_nn24.tcl [-tclargs force] [-tclargs cnn]
vivado -mode batch -source scripts/power_nn24.tcl -log vivado_nn24/power_nn24.log
vivado -mode batch -source scripts/power_nn24.tcl -tclargs cnn       # after synth_nn24 -tclargs cnn
vivado -mode batch -nojournal -log vivado_nn24/signoff.log -source scripts/signoff_nn24.tcl
```
Board bitstream (build only; programming needs explicit OK, see rules):
```powershell
vivado -mode batch -nojournal -log board/build_board.log -source board/build_board.tcl
```
Dashboard data from Vivado/simulation logs:
```powershell
python scripts/export_dash.py
python scripts/export_dash.py --power vivado_nn24/power_cnn.log --signoff vivado_nn24/signoff.log
```
Result sources (copies in `results/evidence/`):
- VIVADO REPORT: `vivado_nn24/*_power.rpt`, `*_util.rpt`, `*_timing.rpt`, `*_summary.txt`, `vivado_nn24/power_*.log`,
  `board/out/{timing,util,drc}.rpt`, `board/out/stagec/{timing,util,drc}.rpt`, `results/evidence/stagec_step6p_summary.log` (energy lines).
- SIMULATION: `vivado_nn24/signoff.log`, `vivado_nn24/signoff/` (SDF xsim runs; their power figures are VIVADO REPORT),
  `build/regress/` logs, `results/evidence/stagec_step*_sim.log`; mix20 accuracy `results/evidence/mix20_eval.log:7-13`
  (`python/cnn_24.py` output, not xsim).
- MEASURED ON THE BOARD: `results/evidence/bringup_step16_stagec_hw.md`, `results/evidence/bringup_step18_uart_frames_rerun.log`
  (UTF-16), `results/evidence/board_up_test.log`.

### Demo recovery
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
  **MEASURED ON THE BOARD** (seen on the Basys 3; cite the log or say "reported by the user"),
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
