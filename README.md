# Low-Power FPGA Accelerator for Sparse NN Inference (2:4 Structured Sparsity)

## Summary

This project is a low-power FPGA accelerator for sparse neural-network inference. It uses **2:4 structured
sparsity**: in every group of 4 weights, 2 are kept and stored with a 2-bit position index, so the core streams half
the weights and skips half the multiplies. The 2:4 core (`rtl_nn/accel24_top.v`) is compared against this project's own
dense always-on core (`rtl_nn/accel_top.v`), which uses the same PE array and controller. The **whole 20-class CNN**
(MNIST digits plus 10 Quick, Draw! doodles, "mix20") fits on a small FPGA board, from 28×28 pixels to class scores, for
both models side by side. You **draw in the browser dashboard and send the drawing to the board over USB**. Phase 3 ran on
a Digilent **Basys 3** with scores bit-exact with the integer model (`python/cnn_24.py`). The main board is now the
**EDGE Artix 7** (Invent Logics, `xc7a50tftg256-1`); that design is **not yet tested on the board**.

**Status (branch `phase5-edge`, 2026-12-28).** Phase 5 overlaps the jobs inside the cores and uses new weights, so the
same network needs fewer cycles than Phase 4. The bitstream for the EDGE board is built and meets timing, but has **not run on the board
yet** ([`docs/BOARD_TEST_EDGE.md`](docs/BOARD_TEST_EDGE.md)); its figures are simulation results and Vivado reports.
Everything measured on a board so far was measured on the **Basys 3** with the Phase 3 bitstream. Phase 4 has not run on a board either.

## Results

Baseline: every comparison is 2:4 vs this project's own dense design, built with the same scripts, on the same FPGA
part and the same inputs. The part is `xc7a35tcpg236-1` (Basys 3) unless a row says EDGE (`xc7a50tftg256-1`); energy figures of the two chips must not be mixed. The whole CNN is implemented and simulated at 10 ns (100 MHz); the FC
layer alone at 6.0 ns (166.667 MHz), with its power reported at 100 MHz.

Every number carries exactly one label:

- **MEASURED ON THE BOARD**: seen on the Basys 3 (Phase 3). There is no EDGE board result yet.
- **VIVADO REPORT**: read from a Vivado report or log (power, energy, utilization, timing).
- **SIMULATION**: from an xsim run; the accuracy rows use the bit-exact Python integer model (`python/cnn_24.py`, not xsim).
- **COMPUTED**: arithmetic on the above, with the formula given.

Evidence files are committed copies of the original logs and reports in [`results/evidence/`](results/evidence/).

| Result | Label | Evidence |
|---|---|---|
| **Phase 5, one model alone: 25,165 / 17,567 cycles** (dense / 2:4): **−30.2%** (17,567 / 25,165 − 1) | SIMULATION (cycles), COMPUTED (%) | [`phase5/ov_top_mode1.log:136`](results/evidence/phase5/ov_top_mode1.log#L136), [`phase5/ov_top_mode2.log:136`](results/evidence/phase5/ov_top_mode2.log#L136) |
| **Phase 5, EDGE board design**, both models sharing the chip: **33,984 / 26,386** cycles: **−22.4%** (26,386 / 33,984 − 1); 20/20 images correct | SIMULATION (cycles), COMPUTED (%) | [`phase5_edge/edge_board.log:156`](results/evidence/phase5_edge/edge_board.log#L156) |
| Phase 5, EDGE build at 100 MHz: WNS **+1.361 ns**, WHS **+0.036 ns** (0 failing of 6,821 endpoints) | VIVADO REPORT | [`phase5_edge/board_build_timing.rpt:141`](results/evidence/phase5_edge/board_build_timing.rpt#L141) |
| Phase 5, EDGE build: **1,828** Slice LUTs, **2,017** flip-flops, **18 / 120** DSPs, **30.5 / 75** Block RAM tiles | VIVADO REPORT | [`phase5_edge/board_build_util.rpt:35,40,106,121`](results/evidence/phase5_edge/board_build_util.rpt#L35) |
| Phase 5 whole-CNN energy, chip xc7a35t: dynamic 10,047.00 → 7,043.40 nJ, **−29.9%**; including static 29,675.70 → 20,921.33 nJ, **−29.5%** | COMPUTED from VIVADO REPORT power | [`phase5_power_gated/summary.log:780,817,820`](results/evidence/phase5_power_gated/summary.log#L780) |
| Phase 5 whole-CNN energy, chip xc7a50t (EDGE): dynamic 10,047.00 → 7,043.40 nJ, **−29.9%**; including static 29,675.70 → 20,921.33 nJ, **−29.5%**. Own run; equal to the row above because Vivado gives the same netlist and delays for both chips | COMPUTED from VIVADO REPORT power | [`phase5_edge_power_gated/summary.log:731,752,754,756`](results/evidence/phase5_edge_power_gated/summary.log#L731), [`phase5_edge_power_gated.md`](results/evidence/phase5_edge_power_gated.md) |
| Phase 5 test accuracy, integer model: mix20 dense **94.93%** → 2:4 **94.30%** (20,000 test images) | SIMULATION (Python model, not xsim) | [`phase5/export.log:21`](results/evidence/phase5/export.log#L21) |
| **Whole-CNN dynamic energy per inference (Phase 4): 10,120.01 → 7,372.97 nJ, −27.1%** (2:4 vs dense) | COMPUTED from VIVADO REPORT power | [`phase4_power_gated/summary.log:766`](results/evidence/phase4_power_gated/summary.log#L766) |
| Whole CNN including static power (Phase 4): 34,320.29 → 25,881.88 nJ, **−24.6%** (dynamic energy + Device Static power × cycles × 10 ns) | COMPUTED from VIVADO REPORT power | [`phase4_power_gated/summary.log:803,806,808`](results/evidence/phase4_power_gated/summary.log#L803-L808) |
| Per layer (Phase 4): conv1 **+5.8%**, conv2 **−46.6%**, fc **−46.3%**. conv1 is not pruned; in the 2:4 build it runs with higher clock and glitch power | COMPUTED from VIVADO REPORT power | [`phase4_power_gated/summary.log:763-765`](results/evidence/phase4_power_gated/summary.log#L763-L765) |
| FC layer alone (post-route simulation with cell delays, mean of 5 test images): 59.24 → 41.00 nJ per inference, **−30.8%** | COMPUTED from VIVADO REPORT power | [`phase4_sdf_fix/fc_all_delays/summary.log:747`](results/evidence/phase4_sdf_fix/fc_all_delays/summary.log#L747) |
| Clock-enable gating, same weights: **+1.7% to +3.4%** more energy (gated vs ungated, both cores). Gating saves nothing; skipping work (2:4) does. From zero-delay simulations, so without glitches | COMPUTED from VIVADO REPORT energies | [`fc_power_matched_clock.md:67-68`](results/evidence/fc_power_matched_clock.md?plain=1#L67-L68) |
| Phase 4, one model alone: **31,026 / 23,429** cycles (dense / 2:4): **−24.5%** (23,429 / 31,026 − 1) | SIMULATION (cycles), COMPUTED (%) | [`phase4_step1_mode1_bounds.log:76`](results/evidence/phase4_step1_mode1_bounds.log#L76), [`phase4_step1_mode2_bounds.log:76`](results/evidence/phase4_step1_mode2_bounds.log#L76) |
| Phase 4, board build, both models sharing the chip: **43,899 / 36,302** cycles (dense / 2:4): **−17.3%** (36,302 / 43,899 − 1) | SIMULATION (cycles), COMPUTED (%) | [`phase4_regress_plain.log:38`](results/evidence/phase4_regress_plain.log#L38) |
| Phase 4 board build at 100 MHz: WNS **+1.210 ns**, WHS **+0.024 ns** (0 failing of 6,791 endpoints) | VIVADO REPORT | [`phase4_stagec_build_timing.rpt:141`](results/evidence/phase4_stagec_build_timing.rpt#L141) |
| Phase 4 board build: **1,822** Slice LUTs, **1,979** flip-flops, **18 / 90** DSPs, **30.5 / 50** Block RAM tiles | VIVADO REPORT | [`phase4_stagec_build_util.rpt:35,40,106,121`](results/evidence/phase4_stagec_build_util.rpt#L35) |
| Basys 3 (Phase 3 bitstream): **20/20** images sent as pixel frames over USB-UART, all 800 scores and predictions bit-exact (`score_errs=0 pred_errs=0`) | MEASURED ON THE BOARD | [`bringup_step18_uart_frames_rerun.log`](results/evidence/bringup_step18_uart_frames_rerun.log), line 26 (UTF-16 file) |
| Basys 3 (Phase 3 bitstream): **68,973 / 61,376** cycles until each model finishes (dense / 2:4, sharing the chip): **−11.0%** (61,376 / 68,973 − 1) | MEASURED ON THE BOARD (cycles), COMPUTED (%) | [`bringup_step18_uart_frames_rerun.log`](results/evidence/bringup_step18_uart_frames_rerun.log), line 4 (UTF-16 file) |
| Phase 3, one model alone: **47,325 / 39,728** cycles (dense / 2:4): **−16.1%** (39,728 / 47,325 − 1) | SIMULATION (cycles), COMPUTED (%) | [`stagec_step6p_summary.log:345`](results/evidence/stagec_step6p_summary.log#L345) |
| Phase 3 board build at 100 MHz: WNS **+1.314 ns**, WHS **+0.036 ns** (0 failing of 6,715 endpoints) | VIVADO REPORT | [`stagec_step6_timing.rpt:141`](results/evidence/stagec_step6_timing.rpt#L141) |
| Phase 3 board build: **1,797** Slice LUTs, **1,939** flip-flops, **18 / 90** DSPs, **30.5 / 50** Block RAM tiles (both models, whole-CNN control, UART, display) | VIVADO REPORT | [`stagec_step6_util.rpt:35,40,106,121`](results/evidence/stagec_step6_util.rpt#L35) |
| Phase 3 and 4 test accuracy, integer model: mix20 dense **94.64%** → 2:4 **94.45%** (20,000 test images); MNIST dense **97.58%** → 2:4 **97.83%** | SIMULATION (Python model `cnn_24.py`, not xsim) | [`mix20_eval.log:10`](results/evidence/mix20_eval.log#L10), [`mnist_eval.log:10`](results/evidence/mnist_eval.log#L10) |
| Multiplications: **37.6%** fewer in the network (196,064 → 122,368), **35.8%** fewer actually done on the chip (171,872 → 110,272; the hardware skips the conv2 positions the pool drops) | COMPUTED (from the layer shapes) | [`stagec_step7_dashboard.md:165-167`](results/evidence/stagec_step7_dashboard.md?plain=1#L163-L167), [`docs/STAGE_C_PLAN.md`](docs/STAGE_C_PLAN.md?plain=1#L24-L36) |

Power and energy are Vivado `report_power` estimates with matched clock modelling (one BUFG in every build); no
power was measured on a board. Timing, cycles and bit-exactness are measured or simulated as labelled. The switching activity of the
whole CNN and of the FC layer comes from post-route simulation with cell delays, checked against Vivado's delay file; methods and known limits:
[`phase4_power_gated.md`](results/evidence/phase4_power_gated.md), [`phase4_sdf_fix.md`](results/evidence/phase4_sdf_fix.md).
Clock gating (zero-delay simulation): [`fc_power_matched_clock.md`](results/evidence/fc_power_matched_clock.md).

Phase 3 whole-CNN energy: superseded (simulations without cell delays), see [`phase4_sdf_fix.md`](results/evidence/phase4_sdf_fix.md).
The dashboard on this branch shows the Phase 5 design; its energy figures say "being updated".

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
  - `conv_runner.v` / `fc_runner.v` sequence the layers. Since Phase 4, `conv_runner.v` uses two activation banks: the
    next patch loads into one while the core computes from the other ([`phase4_step1.md`](results/evidence/phase4_step1.md)).
  - `stagec_top.v` connects everything.
- **Which core runs what.**
  - conv1 is dense in both models, so the dense core runs both models' conv1.
  - Each model's own core then runs its conv2 and FC: dense model on the dense core, 2:4 model on the 2:4 core.
  - conv2 positions that the final pool drops are skipped.
- **EDGE board top** ([`board/rtl/edge_phase5.v`](board/rtl/edge_phase5.v), Phase 5). Same behaviour and UART protocol as on the Basys 3; an MMCM makes 100 MHz from
  the board's 50 MHz. The cores are the overlapped versions (`rtl_nn/*_ov.v`).
- **Basys 3 board top** ([`board/rtl/basys3_stagec.v`](board/rtl/basys3_stagec.v)). It takes 28×28 pixels from a stored
  image (switches) or a USB-UART frame, then shows the class or time on the 7-segment display and returns both models'
  scores and cycle counts over UART. The board clock is 100 MHz ([`board/basys3.xdc:6`](board/basys3.xdc#L6)).
  The LEDs and switches are listed in [`led_map.md`](results/evidence/led_map.md).
- **Dashboard** ([`dashboard/`](dashboard/)). Welcome, Guide, Demo, Hardware, How it works and Pipeline pages. On the
  Demo page you draw a digit or doodle; the page sends the 784 pixels to the board and a hologram of the EDGE board replays
  the run (conv1 on the dense core, then conv2 and fc on each model's core) before both models' answers are shown.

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
| This work (Phase 4) | Artix-7 `xc7a35t` | 2:4 structured weight sparsity: half the multiplies skipped in the pruned layers (conv2, FC) | Whole-CNN dynamic energy per inference −27.1% (COMPUTED from VIVADO REPORT power, [`phase4_power_gated/summary.log:766`](results/evidence/phase4_power_gated/summary.log#L766)); FC layer −30.8% (COMPUTED from VIVADO REPORT power, [`phase4_sdf_fix/fc_all_delays/summary.log:747`](results/evidence/phase4_sdf_fix/fc_all_delays/summary.log#L747)); clock-enable gating +1.7% to +3.4% (COMPUTED, [`fc_power_matched_clock.md:67-68`](results/evidence/fc_power_matched_clock.md?plain=1#L67-L68)) | Vivado, one BUFG in every build; whole-CNN and FC switching activity from post-route simulation with cell delays, clock gating from zero-delay simulation | FC layer: LUTs 88 vs 91 (VIVADO REPORT, [`fc_power_mc/s24base_util.rpt:35`](results/evidence/fc_power_mc/s24base_util.rpt#L35), [`fc_power_mc/pbase_util.rpt:35`](results/evidence/fc_power_mc/pbase_util.rpt#L35)) |

### What is different here

- **Skipping work, not gating it.** In Vivado's power model, clock-enable gating saved nothing for this design
  (+1.7% to +3.4% energy per job on the same weights, zero-delay simulations, COMPUTED,
  [`fc_power_matched_clock.md:67-68`](results/evidence/fc_power_matched_clock.md?plain=1#L67-L68)), while 2:4 skipping saved energy. [[1]](#ref1) and [[2]](#ref2) report gating savings from Vivado estimates with
  vectorless or unstated switching activity; [[5]](#ref5)'s 45% is on a custom chip.
- **A small, fixed index.** 2:4 stores one 2-bit index per kept weight, and the 2:4 design used fewer LUTs than the
  dense one in the FC layer (88 vs 91, VIVADO REPORT, [`fc_power_mc/s24base_util.rpt:35`](results/evidence/fc_power_mc/s24base_util.rpt#L35),
  [`fc_power_mc/pbase_util.rpt:35`](results/evidence/fc_power_mc/pbase_util.rpt#L35)). The unstructured sparsity in [[3]](#ref3) ended
  logic-bound, and the zero-activation suppression in [[1]](#ref1) added 131.08% LUTs.
- **The whole network on a small board.** [[4]](#ref4) applies N:M sparsity on large FPGAs and reports throughput.
  Here the whole 20-class CNN runs on a Basys 3, bit-exact with the integer model (MEASURED ON THE BOARD, Phase 3 bitstream,
  [`bringup_step18_uart_frames_rerun.log`](results/evidence/bringup_step18_uart_frames_rerun.log), line 26). Energy
  is a Vivado estimate from simulated switching activity.

### References

<a id="ref1"></a>[1] D. Gohel, A. Gundrapally, and K. Choi, "RTL-Level Power Optimization of CNN Accelerators via Clock Gating and Sparsity-Aware MAC Suppression on FPGA," *Electronics*, vol. 15, no. 11, art. 2492, 2026, doi: [10.3390/electronics15112492](https://doi.org/10.3390/electronics15112492).

<a id="ref2"></a>[2] A. Gundrapally, Y. A. Shah, S. M. Vemuri, and K. Choi, "Hardware Accelerator Design by Using RT-Level Power Optimization Techniques on FPGA for Future AI Mobile Applications," *Electronics*, vol. 14, no. 16, art. 3317, 2025, doi: [10.3390/electronics14163317](https://doi.org/10.3390/electronics14163317).

<a id="ref3"></a>[3] L. Lu, J. Xie, R. Huang, J. Zhang, W. Lin, and Y. Liang, "An Efficient Hardware Accelerator for Sparse Convolutional Neural Networks on FPGAs," in *Proc. IEEE 27th Annu. Int. Symp. Field-Programmable Custom Computing Machines (FCCM)*, 2019, pp. 17–25, doi: [10.1109/FCCM.2019.00013](https://doi.org/10.1109/FCCM.2019.00013).

<a id="ref4"></a>[4] X. Xie, M. Zhu, S. Lu, and Z. Wang, "Efficient Layer-Wise N:M Sparse CNN Accelerator with Flexible SPEC: Sparse Processing Element Clusters," *Micromachines*, vol. 14, no. 3, art. 528, 2023, doi: [10.3390/mi14030528](https://doi.org/10.3390/mi14030528).

<a id="ref5"></a>[5] Y.-H. Chen, T. Krishna, J. S. Emer, and V. Sze, "Eyeriss: An Energy-Efficient Reconfigurable Accelerator for Deep Convolutional Neural Networks," *IEEE J. Solid-State Circuits*, vol. 52, no. 1, pp. 127–138, Jan. 2017, doi: [10.1109/JSSC.2016.2616357](https://doi.org/10.1109/JSSC.2016.2616357).

## Run the dashboard

```powershell
git clone https://github.com/shoumik-mukherjee/fpga-accelerator-for-sparse-nn.git
cd fpga-accelerator-for-sparse-nn
git checkout phase5-edge
```

Open `dashboard/index.html` straight from the folder (no web server) in **Chrome, Edge or Brave**. These have Web
Serial; Firefox and Safari can show the pages but cannot connect to the board.

- **Without a board** the Demo runs in simulation mode: the same bit-exact integer model runs in the page.
  `dashboard/selftest.html` checks the JavaScript model against the Python one.
- **`index.html?fakeboard=4`** is a test mode for the hologram and the board link without hardware. Every screen in it is
  marked "FAKE BOARD: TEST MODE, NOT HARDWARE"; its answers are not board results.
- **With the EDGE board** (not yet tested): close Vivado, double-click `1_Program_Board.bat`, wait for `BOARD READY`, then `2_Open_Dashboard.bat`. On the
  Demo page press **Connect board**, pick the port, draw and press OK. Step by step: [`docs/BOARD_TEST_EDGE.md`](docs/BOARD_TEST_EDGE.md).
  If no COM port shows but Device Manager lists *USB Serial Converter A* and *B*: Device Manager → USB Serial Converter B
  → Properties → Advanced → tick **Load VCP**, then unplug and replug the board.

## Reproduce

Toolchain, regression and board recovery are in [`CLAUDE.md`](CLAUDE.md): section 3 (toolchain: Vivado 2026.1 xsim,
Python venv) and section 4 (how to run: `python scripts/regress.py`, synthesis and gated energy flows, board
bitstream builds, `scripts/board_up_edge.py` (EDGE) and `scripts/board_up.py` (Basys 3) to program over JTAG and ping the board). Bitstreams are not committed.

## Repo map

The full map is in [`CLAUDE.md`](CLAUDE.md), section 2. In short:

| Path | Contents |
|---|---|
| `rtl_nn/` | Accelerator RTL: the 2:4 and dense cores, and the Stage C whole-CNN blocks (`stagec_top.v` and friends) |
| `tb/` | Self-checking testbenches |
| `board/` | EDGE and Basys 3 top levels, UART / 7-segment, constraints, build scripts, ROMs |
| `python/` | Golden models, 2:4 pruning, CNN training and integer model, board / web export |
| `scripts/` | `regress.py`, Vivado flows (Phase 4 energy: `power_phase4_gated.tcl` with its delay checks), board tools, dashboard export and tests |
| `dashboard/` | Browser dashboard: bit-exact integer CNN in JavaScript, Web Serial board link, hologram replay, results |
| `docs/` | `STAGE_C_PLAN.md` (whole-CNN design choice), `BOARD_TEST_EDGE.md` (EDGE board test), `BOARD_TEST_PHASE4.md`, `BOARD_TEST_PHASE5.md` (Basys 3 board tests) |
| `results/evidence/` | Committed copies of the logs and reports every number above comes from |
