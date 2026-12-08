# Low-Power FPGA Accelerator for Sparse NN Inference (2:4 Structured Sparsity)

## Summary

This project is a low-power FPGA accelerator for sparse neural-network inference. It uses **2:4 structured
sparsity**: in every group of 4 weights, 2 are kept and stored with a 2-bit position index, so the core streams half
the weights and reads half the activations. The 2:4 core (`rtl_nn/accel24_top.v`) is compared against a dense
always-on core (`rtl_nn/accel_top.v`) that uses the same PE array and controller. Both cores were signed off with
Vivado (power, timing, utilization) and post-route SDF simulation. They run on a Digilent Basys 3 (Artix-7
`xc7a35tcpg236-1`), where the whole 20-class CNN (MNIST digits plus 10 Quick, Draw! doodles) goes from 28×28 pixels
to class scores on chip. The board's scores are bit-exact with the integer Python model (`python/cnn_24.py`).

## Results

Every number carries exactly one label:

- **MEASURED ON THE BOARD**: seen on the Basys 3.
- **VIVADO REPORT**: read from a Vivado report or log (power, energy, utilization, timing).
- **SIMULATION**: from an xsim run; the accuracy row uses the bit-exact Python integer model (`python/cnn_24.py`).
- **COMPUTED**: arithmetic on the above, with the formula given.
- **DESIGN**: a constant in the source.

The board has no power sensor, so all energy and power numbers are Vivado estimates (VIVADO REPORT); none of them
were measured. Evidence files are committed copies of the original logs and reports in
[`results/evidence/`](results/evidence/).

### FC layer: 2:4 core vs dense core (INT8 MNIST CNN)

| Number | Label | Evidence |
|---|---|---|
| Energy per inference **−30.3%** vs the dense baseline. Power comes from glitch-aware SDF sign-off activity; the figure is the mean of img0..4 | VIVADO REPORT | [`signoff.log:994`](results/evidence/signoff.log#L994) |
| Slice LUTs **88 vs 91 (−3.3%)** | VIVADO REPORT | [`s24base_util.rpt:35`](results/evidence/s24base_util.rpt#L35), [`pbase_util.rpt:35`](results/evidence/pbase_util.rpt#L35), [`power_cnn.log:2869`](results/evidence/power_cnn.log#L2869) |
| **Bit-exact** in post-route SDF simulation at 6.0 ns: img0..4 `PASS errs=0`, plus a 5.0 ns (200 MHz) margin run | SIMULATION | [`signoff.log:292-298`](results/evidence/signoff.log#L292-L298) |
| WNS **+1.377 ns** at a 6.0 ns clock (166.667 MHz) | VIVADO REPORT | [`s24base_timing.rpt:141`](results/evidence/s24base_timing.rpt#L141), [`:154`](results/evidence/s24base_timing.rpt#L154) |
| Clock-enable gating saved nothing in Vivado's power model. Gated dense used **+2.3% to +3.1%** energy per job vs the dense baseline, and gated 2:4 used more than ungated 2:4. Skipping work (2:4) is what saves energy | VIVADO REPORT | [`power_cnn.log:2806-2810`](results/evidence/power_cnn.log#L2806-L2810) |

### Whole 20-class CNN on the Basys 3

| Number | Label | Evidence |
|---|---|---|
| FC-layer demo (`basys3_demo.bit`): **20/20** stored images correct on both cores; 7-segment cycle counts **1227 (dense) / 630 (2:4)** | MEASURED ON THE BOARD (observed by eye; recorded in the cited notes) | [`bringup_step3_bitstreams.md:193`](results/evidence/bringup_step3_bitstreams.md?plain=1#L193-L197) |
| Whole CNN stand-alone (`basys3_stagec.bit`): image k → class k on both models for all **20** images, LD13 + LD14 lit; 7-segment **0689 / 0613 µs** (dense / 2:4) | MEASURED ON THE BOARD (observed by eye; recorded in the cited notes) | [`bringup_step16_stagec_hw.md:14-45`](results/evidence/bringup_step16_stagec_hw.md?plain=1#L14-L45) |
| UART ping reply `5a 00 47 4b 04 14 aa` (design version 04, 20 classes) | MEASURED ON THE BOARD | [`bringup_step16_stagec_hw.md:36-45`](results/evidence/bringup_step16_stagec_hw.md?plain=1#L36-L45) |
| Pixel frames over USB-UART: **20/20** images, **800/800** scores bit-exact (20 images × 40 scores), **68973 / 61376** cycles (dense / 2:4), bad-checksum frame rejected | MEASURED ON THE BOARD | [`bringup_step18_uart_frames_rerun.log`](results/evidence/bringup_step18_uart_frames_rerun.log), line 26 (per image: lines 4-23; UTF-16 file) |
| Live drawing in the browser dashboard over Web Serial: a drawn "star", **40** scores bit-exact with the page's model | MEASURED ON THE BOARD (observed by eye; recorded in the cited notes) | [`stagec_step7_dashboard.md:92`](results/evidence/stagec_step7_dashboard.md?plain=1#L92-L101) |
| `scripts/board_up.py` reprograms the board and pings it: End of startup HIGH, `BOARD READY (version 04, 20 classes)` | MEASURED ON THE BOARD | [`board_up_test.log:5`](results/evidence/board_up_test.log#L5), [`:22`](results/evidence/board_up_test.log#L22) |
| The 2:4 model finishes **11.0%** sooner (time until each model finishes, both sharing the board): 61376 / 68973 − 1 = −11.0% | COMPUTED | inputs from the UART frame row above |
| One model alone: **47,325 / 39,728** cycles (dense / 2:4) | SIMULATION | [`stagec_step6p_summary.log:345`](results/evidence/stagec_step6p_summary.log#L345) |
| Whole-CNN dynamic energy per inference **−43.3%** raw, 2:4 vs dense (14563.38 → 8250.72 nJ) | VIVADO REPORT | [`stagec_step6p_summary.log:402`](results/evidence/stagec_step6p_summary.log#L402) |
| **−25.6%** from sparsity alone: the −43.3% recomputed with each layer's clock power in the 2:4 run replaced by the dense design's (`scripts/export_dash.py`). Vivado reported lower clock power for the 2:4 run (img0: 6.2 / 6.1 mW vs 12.7 mW dense) even though that run uses more hardware (1274 vs 785 Slice LUTs, 25 vs 14.5 Block RAM Tiles); the cause is not proven, so this conservative figure removes that difference | COMPUTED | [`stagec_step7_dashboard.md:128`](results/evidence/stagec_step7_dashboard.md?plain=1#L128), from [`stagec_step6p_summary.log:402`](results/evidence/stagec_step6p_summary.log#L402); clock power [`stagec_step6p_summary.log:414-419`](results/evidence/stagec_step6p_summary.log#L414-L419); hardware [`stagec_step6p_m2_util.rpt:35,106`](results/evidence/stagec_step6p_m2_util.rpt#L35) vs [`stagec_step6p_m1_util.rpt:35,106`](results/evidence/stagec_step6p_m1_util.rpt#L35) |
| Test accuracy of the integer model (20,000 test images): dense **94.64%**, 2:4 **94.45%** | SIMULATION (Python model `cnn_24.py`, not xsim) | [`mix20_eval.log:10`](results/evidence/mix20_eval.log#L10) |

## How it works

- **Two cores, one datapath.** Both cores use the same `pe_array` / `sparse_mac` / `accel_ctrl`, with 8 PE lanes
  (DESIGN, [`accel_top.v:8`](rtl_nn/accel_top.v#L8), [`accel24_top.v:13`](rtl_nn/accel24_top.v#L13)).
  - **Dense core** (`accel_top.v`): streams every weight.
  - **2:4 core** (`accel24_top.v`): weights are pruned and packed offline (`python/gen_24.py`) as 2 kept weights per
    group of 4, each with a 2-bit index. Activations stay dense, one memory per lane, and each lane reads only the
    activation its weight needs. The result is half the beats and half the activation reads.
- **Whole CNN on chip (Stage C, option C).** The two verified cores are reused **unchanged** as conv engines
  ([`docs/STAGE_C_PLAN.md`](docs/STAGE_C_PLAN.md), section 4). New blocks feed them:
  - `patch_gen.v` generates im2col patch addresses, so each conv output position becomes one FC-style job.
  - `requant_pool.v` does the integer requantization and 2×2 max-pool.
  - `conv_runner.v` / `fc_runner.v` sequence the layers.
  - `stagec_top.v` connects everything.
- **Which core runs what.**
  - conv1 is dense in both models, so the dense core runs both models' conv1.
  - Each model's own core then runs its conv2 and FC: dense model on the dense core, 2:4 model on the 2:4 core.
  - conv2 positions that the final pool drops are skipped.
- **Board top** ([`board/rtl/basys3_stagec.v`](board/rtl/basys3_stagec.v)). It takes 28×28 pixels from a stored
  image (switches) or a USB-UART frame, then shows the class or time on the 7-segment display and returns both models'
  scores and cycle counts over UART. The board clock is 100 MHz (DESIGN, [`board/basys3.xdc:6`](board/basys3.xdc#L6)).

## Repo map

| Path | Contents |
|---|---|
| `rtl_nn/` | Accelerator RTL: `accel24_top.v` (2:4 core), `accel_top.v` (dense core), `stream_rd_24.v`, `pe_array.v`, `sparse_mac.v`, `accel_ctrl.v`; Stage C `stagec_top.v`, `conv_runner.v`, `fc_runner.v`, `patch_gen.v`, `requant_pool.v` |
| `tb/` | Self-checking testbenches: `tb_nn24.v`, `tb_nn.v`, Stage C `tb_stagec_*.v`, `tb_conv_runner.v`, `tb_patch_gen.v`, `tb_requant_pool.v` |
| `board/` | Basys 3: `rtl/basys3_top.v` (FC-layer demo), `rtl/basys3_stagec.v` (whole CNN), UART / 7-seg, `basys3.xdc`, build scripts, `mem/` ROMs, board testbenches |
| `python/` | `golden_model.py`, `gen_24.py` (2:4 pruning + golden vectors), `cnn_24.py` (CNN training, integer model, board / web export), `check_stagec.py` |
| `scripts/` | `regress.py` (regression), Vivado flows (`synth_nn24.tcl`, `power_nn24.tcl`, `signoff_nn24.tcl`, `power_stagec.tcl`), board tools (`board_up.py`, `program_board.tcl`, `board_ping.py`, `board_frame.py`), `export_dash.py`, offline tests |
| `dashboard/` | Browser dashboard: bit-exact integer CNN in JavaScript, Web Serial link to the board, hardware results |
| `docs/` | `STAGE_C_PLAN.md` (whole-CNN design choice) |
| `results/evidence/` | Committed copies of the logs and reports every number above comes from |
| `vivado_out/` | Phase-4 MAC-array power/timing/utilization reports |

## How to run

Requirements: Windows with PowerShell, Vivado 2026.1 (xsim), Python 3 with `python/requirements.txt`, and a Digilent
Basys 3 for the board demo. Run everything from the repository root.

```powershell
python -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r python/requirements.txt
```

**Regression** (xsim; finds Vivado via `XILINX_VIVADO`, `--vivado <dir>`, or `D:\vivado\2026.1\Vivado`):

```powershell
python scripts/regress.py              # full run
python scripts/regress.py --quick      # sparsity sweep only at 50 %
python scripts/regress.py --list       # list tests
python scripts/regress.py -k nn        # only tests whose name contains "nn"
```

**Board demo.** Bitstreams are not committed. Build one from the committed ROMs in `board/mem/`, then program the
board over JTAG (SRAM only, never the flash) and ping it:

```powershell
vivado -mode batch -nojournal -log board/build_board_stagec.log -source board/build_board_stagec.tcl   # whole CNN -> board/out/stagec/basys3_stagec.bit
python scripts/board_up.py                    # program + ping, ends with BOARD READY (version 04, 20 classes)
python scripts/board_frame.py --port COMn     # COMn = the port board_up.py pinged; sends the 20 stored images as pixel frames, compares with golden scores
```

`board_up.py` finds the board's FTDI USB-UART by itself (`--port COMn` overrides it). Connect only one board, and
close the dashboard and any Vivado Hardware Manager first. For the FC-layer demo, build with
`board/build_board.tcl` and run `python scripts/board_up.py --bit board/out/basys3_demo.bit`.

**Dashboard.** Open `dashboard/index.html` in a browser with Web Serial, such as Chrome or Edge (the board demo
was run in Brave, opened straight from `file://` with no web server). Without a board it runs in simulation mode with the same bit-exact integer model. With the board
connected, the Demo page sends your drawing to the FPGA. `dashboard/selftest.html` checks that the JavaScript model's
scores and predictions are bit-exact with the Python model (`python/cnn_24.py --web`).
