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

Baseline: every comparison below is 2:4 vs this project's own dense design, built with the same scripts and run on the same inputs. Both sides of each comparison use the same FPGA part, `xc7a35tcpg236-1` (Artix-7, the Basys 3's device), and the same clock (DESIGN):
- **FC layer:** implemented and SDF-simulated at 6.0 ns (166.667 MHz), with power reported at 100 MHz ([`synth_nn24.tcl:14,17`](scripts/synth_nn24.tcl#L14-L17), [`signoff_nn24.tcl:13-14,19,24`](scripts/signoff_nn24.tcl#L13-L24)).
- **Whole CNN:** implemented and SDF-simulated at 10 ns (100 MHz) ([`power_stagec.tcl:24-25`](scripts/power_stagec.tcl#L24-L25), [`:108-109`](scripts/power_stagec.tcl#L108-L109)).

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

## Related work

The papers below use other devices, networks and power methods, so their numbers are not a benchmark for this
project's results. The table compares approaches. Each paper's result is against its own baseline, as reported by its
authors.

| Work | Platform | Approach | Reported result (vs its own baseline) | How power was obtained | Logic cost |
|---|---|---|---|---|---|
| Gohel et al. 2026 [[1]](#ref1) | Xilinx ZCU102, 100 MHz | Clock gating + sparsity-aware MAC suppression (zero activations) | Total on-chip power −23.85% (clock gating + memory split); −41.82% with MAC suppression at 50% activation sparsity | Vivado, vectorless (stated by the authors); no post-route timing analysis | LUTs +131.08% (44,392 → 102,580) for the sparsity-aware design |
| Gundrapally et al. 2025 [[2]](#ref2) | Xilinx ZCU104, 50 MHz, Tiny-YOLOv4 | Enhanced clock gating + operand isolation (no zero skipping described) | Total on-chip power −29.4% (5.044 → 3.561 W); dynamic −33.9% | Vivado power report; switching activity not stated | – |
| Lu et al. 2019 [[3]](#ref3) | Xilinx ZCU102, 200 MHz, ImageNet CNNs | Pruned weights; zero weights skipped with a sparse (COO) format and lookup tables | 2.4×–12.9× faster than dense FPGA accelerators, at 23.6 W | – | 92% of logic vs 45% of DSPs; the authors state performance is bounded by logic |
| Xie et al. 2023 [[4]](#ref4) | Xilinx ZCU102 / VCU118, 200 MHz, ImageNet CNNs | Layer-wise N:M structured weight sparsity (M = 16) | Throughput and throughput per watt vs other FPGA accelerators; 15.0 W on ZCU102 | – | 84% of logic on ZCU102 |
| Chen et al. 2017, Eyeriss [[5]](#ref5) | 65 nm custom chip | Zero-activation data gating (saves power, not cycles) | PE power −45%; AlexNet conv layers at 34.7 frames/s, 278 mW | Measured on the chip | – |
| This work | Artix-7 (Basys 3) | 2:4 structured weight sparsity: half the multiplies skipped in the pruned layers (conv2, FC) | FC-layer energy per inference −30.3% (VIVADO REPORT, [`signoff.log:994`](results/evidence/signoff.log#L994)); whole CNN −25.6% from sparsity (COMPUTED, [`stagec_step7_dashboard.md:128`](results/evidence/stagec_step7_dashboard.md?plain=1#L128)); clock-enable gating saved nothing (VIVADO REPORT, [`power_cnn.log:2806-2810`](results/evidence/power_cnn.log#L2806-L2810)) | Vivado, switching activity from post-route SDF simulation (glitch-aware) | LUTs 88 vs 91 (VIVADO REPORT, [`s24base_util.rpt:35`](results/evidence/s24base_util.rpt#L35), [`pbase_util.rpt:35`](results/evidence/pbase_util.rpt#L35)) |

### What is different here

- **Skipping work, not gating it.** In Vivado's power model, clock-enable gating saved nothing for this design
  (+2.3% to +3.1% energy per job, VIVADO REPORT, [`power_cnn.log:2806-2810`](results/evidence/power_cnn.log#L2806-L2810)),
  while 2:4 skipping saved energy. [[1]](#ref1) and [[2]](#ref2) report gating savings from Vivado estimates with
  vectorless or unstated switching activity; [[5]](#ref5)'s 45% is on a custom chip.
- **A small, fixed index.** 2:4 stores one 2-bit index per kept weight, and the 2:4 design used fewer LUTs than the
  dense one (88 vs 91, VIVADO REPORT, [`s24base_util.rpt:35`](results/evidence/s24base_util.rpt#L35),
  [`pbase_util.rpt:35`](results/evidence/pbase_util.rpt#L35)). The unstructured sparsity in [[3]](#ref3) ended
  logic-bound, and the zero-activation suppression in [[1]](#ref1) added 131.08% LUTs.
- **The whole network on a small board.** [[4]](#ref4) applies N:M sparsity on large FPGAs and reports throughput.
  Here the whole 20-class CNN runs on a Basys 3, bit-exact with the integer model (MEASURED ON THE BOARD,
  [`bringup_step18_uart_frames_rerun.log`](results/evidence/bringup_step18_uart_frames_rerun.log), line 26). Energy
  is a Vivado estimate from simulated switching activity; the board has no power sensor.

### References

<a id="ref1"></a>[1] D. Gohel, A. Gundrapally, and K. Choi, "RTL-Level Power Optimization of CNN Accelerators via Clock Gating and Sparsity-Aware MAC Suppression on FPGA," *Electronics*, vol. 15, no. 11, art. 2492, 2026, doi: [10.3390/electronics15112492](https://doi.org/10.3390/electronics15112492).

<a id="ref2"></a>[2] A. Gundrapally, Y. A. Shah, S. M. Vemuri, and K. Choi, "Hardware Accelerator Design by Using RT-Level Power Optimization Techniques on FPGA for Future AI Mobile Applications," *Electronics*, vol. 14, no. 16, art. 3317, 2025, doi: [10.3390/electronics14163317](https://doi.org/10.3390/electronics14163317).

<a id="ref3"></a>[3] L. Lu, J. Xie, R. Huang, J. Zhang, W. Lin, and Y. Liang, "An Efficient Hardware Accelerator for Sparse Convolutional Neural Networks on FPGAs," in *Proc. IEEE 27th Annu. Int. Symp. Field-Programmable Custom Computing Machines (FCCM)*, 2019, pp. 17–25, doi: [10.1109/FCCM.2019.00013](https://doi.org/10.1109/FCCM.2019.00013).

<a id="ref4"></a>[4] X. Xie, M. Zhu, S. Lu, and Z. Wang, "Efficient Layer-Wise N:M Sparse CNN Accelerator with Flexible SPEC: Sparse Processing Element Clusters," *Micromachines*, vol. 14, no. 3, art. 528, 2023, doi: [10.3390/mi14030528](https://doi.org/10.3390/mi14030528).

<a id="ref5"></a>[5] Y.-H. Chen, T. Krishna, J. S. Emer, and V. Sze, "Eyeriss: An Energy-Efficient Reconfigurable Accelerator for Deep Convolutional Neural Networks," *IEEE J. Solid-State Circuits*, vol. 52, no. 1, pp. 127–138, Jan. 2017, doi: [10.1109/JSSC.2016.2616357](https://doi.org/10.1109/JSSC.2016.2616357).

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
