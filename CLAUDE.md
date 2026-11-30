# CLAUDE.md

## 1. Project
Low-power FPGA accelerator for sparse neural-network inference.
Current approach: **2:4 structured sparsity** (`rtl_nn/accel24_top.v`), compared against a dense
always-on design (`rtl_nn/accel_top.v`, with/without Phase-2 zero gating).
Branch `el-phase3`, worktree `D:\Shoumik\wt-phase3` (main checkout: `D:\Shoumik\fpga-accelerator-for-sparse-nn`).

### Status and measured results
Done (from commit history): Step 3b 4-design flow (pbase / pgated / s24base / s24gated);
Step 5 real INT8 MNIST CNN, FC layer on hardware; Step 6 SDF sign-off; Step 7 Stage A/B Basys-3 demo
+ USB-UART; 20-class demo network; dashboard (Welcome / Hardware / How it works).

Measured, s24base (2:4) vs dense always-on (sources copied from `vivado_nn24/` into `results/evidence/`):
- Energy/inference **-30.3%** (glitch-aware SDF sign-off, mean of img0..4, vs fbase):
  `results/evidence/signoff.log:994`
- LUTs **-3.3%** (88 vs 91, vs pbase): `results/evidence/power_cnn.log:2869` (same in `results/evidence/power_nn24.log:2332`)
  88 = Slice LUTs (physical sites, `results/evidence/s24base_util.rpt:35`; pbase 91 at `results/evidence/pbase_util.rpt:35`); 104 in `results/evidence/s24base_summary.txt` counts LUT primitives (16 dual-use sites).
- **Bit-exact**: SDF 6.0 ns img0..4 `PASS errs=0` (+ 5.0 ns margin run): `results/evidence/signoff.log:285-293`
- WNS **+1.377 ns** at 6.0 ns / 166.667 MHz: `results/evidence/s24base_timing.rpt:141,154`
- Finding: clock-enable gating saved nothing in Vivado's power model (pgated energy/job +2.3..+3.1% vs
  fbase; s24gated worse than s24base): `results/evidence/power_cnn.log:2806-2810`. Skipping work (2:4) saves energy.

Demo (per handoff, not file-verified): 20-class "mix20" network (MNIST digits + 10 Quick, Draw! doodle classes) on Basys-3, with a
browser dashboard over USB-UART.

Board (per handoff, not file-verified): Basys-3 has arrived; **bring-up not started** (hardware manager, Stage A switches, pyserial ping,
dashboard link). Verified by the user before connecting: ROM files identical after re-export, board
regression passed, dashboard model re-exported with score_scale and pushed.

**Next step: Stage C** = whole CNN on the FPGA. **Decision confirmed: option C** (`docs/STAGE_C_PLAN.md`): reuse the two
FC cores as conv engines; dense core runs both conv1s, each model's core its conv2 + fc; skip the 21 pool-dropped conv2 positions.
Remaining roadmap after Stage C: board bring-up, final report, PPT, paper.

## 2. Repo map
| Path | Contents |
|---|---|
| `rtl_nn/` | Accelerator RTL (single source): `accel24_top.v` (2:4 top), `stream_rd_24.v`, `accel_top.v` (dense top), `accel_ctrl.v`, `pe_array.v`, `sparse_mac.v`, `stream_rd_ctrl.v`, `simple_dp_bram.v` |
| `rtl/` | `mac_array_top.v` only: Phase-4 MAC-array power benchmark |
| `tb/` | Self-checking testbenches: `tb_nn24.v` (2:4), `tb_nn.v` (dense), `tb_accel_top.v`, `tb_pe_array_replay.v`, `tb_read_path.v`, `tb_top.v`, GUI/wave demos |
| `board/` | Basys-3 demo: `rtl/basys3_top.v` + uart_rx/tx, seg7, bin2bcd; `basys3.xdc`; `build_board.tcl`; `mem/` ROMs; `tb/tb_board*.v`; `out/` (ignored) |
| `python/` | `golden_model.py`, `gen_24.py` (2:4 pruning + golden vectors), `gen_sparse.py`, `gen_vectors.py`, `cnn_24.py` (MNIST/mix20 CNN, IntNet, `--board`/`--web` export), `requirements.txt` |
| `scripts/` | `regress.py` (one-command regression); `synth_nn24.tcl`, `power_nn24.tcl`, `signoff_nn24.tcl` (Phase 3 flow); `export_dash.py`; older flows `synth_nn/top.tcl`, `power_nn/top.tcl`, `measure_power.tcl`, `power_demo_*.tcl`; SAIF repair `fix_saif.py`, `check_saif_fix.tcl`; `synth_check.tcl` |
| `constrs/` | `accel_ooc.xdc` (out-of-context constraints) |
| `constraints/`, `docs/`, `mem/` | Empty (`.gitkeep` only) |
| `dashboard/` | Browser dashboard: `index.html`, `selftest.html`, `js/` (`cnn.js` = bit-exact IntNet), `data/hw.js` (from `export_dash.py`) |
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
Dashboard data from measured logs:
```powershell
python scripts/export_dash.py
python scripts/export_dash.py --power vivado_nn24/power_cnn.log --signoff vivado_nn24/signoff.log
```
Measured-result sources: `vivado_nn24/*_power.rpt`, `*_util.rpt`, `*_timing.rpt`, `*_summary.txt`,
`vivado_nn24/power_*.log`, `vivado_nn24/signoff.log`, `vivado_nn24/signoff/`, `board/out/{timing,util,drc}.rpt`,
`build/regress/` logs; mix20 accuracy: `results/evidence/mix20_eval.log:7-13` (`python/cnn_24.py` output).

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
