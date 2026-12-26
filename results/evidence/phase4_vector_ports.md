# Phase 4 design: wire delays into multi-bit BRAM / DSP inputs put back (open limit, tested on image 0)

xsim ignores the SDF wire delays into the vector ports (A, B, addresses, data) of DSP and BRAM cells. Phase 4 tested the effect only for
the whole CNN, 2:4 model (MODE 2), image 0. This note adds the dense model (MODE 1) and both FC designs, image 0 each.
Design: Phase 4 (tag `phase4-final`), **not** the job-overlap experiment. Files: `results/evidence/phase4_vector_ports/`.

**Result: no net changed its toggle count in any of the three runs. So for image 0 no Phase 4 energy figure moves,
not even by one report step.** The energy figures are means over several images; for the other images this is argued below, not simulated.

## Method
`scripts/sdf_vector_ports.py`: in a copy of the Phase 4 simulation netlist, every multi-bit DSP / BRAM port gets one transport delay per
bit, equal to its SDF wire delay (larger of rise and fall). Same SDF, stimulus and xelab options as in Phase 4. Then the activity file (SAIF)
is compared net by net with the Phase 4 run. The script reports VALID only if the simulation passes, the delays are really there (positive
control, both directions) and no net is missing.

## Results (SIMULATION, post-route with cell delays, image 0)
| Case | Ports / bits | Simulation | Pin transitions with their SDF delay | Total toggles without / with the delays | Nets with another toggle count |
|---|---|---|---|---|---|
| MODE 1 conv1 | 62 / 840 | PASS, 31026 cycles | 64824 of 64824 | 6897136 / 6897136 | 0 of 6085 |
| MODE 1 conv2 | same run | | | 8161848 / 8161848 | 0 of 6085 |
| MODE 1 fc | same run | | | 397506 / 397506 | 0 of 6085 |
| FC fbase | 20 / 424 | errs=0 | 50195 of 50195 | 119217 / 119217 | 0 of 2766 |
| FC s24base | 26 / 482 | errs=0 | 28335 of 28335 | 70754 / 70754 | 0 of 2879 |

Sources: `m1.txt`, `fbase.txt`, `s24base.txt` (last line `VECPORT_RESULT: ... VALID`). For MODE 1 the pin check covers three 2 us windows, one
per layer (541 active pins there; Phase 4 counted 692 in its sample windows over 20 images); the toggle comparison covers the whole inference.

Only other difference: in MODE 1 conv2, 6 unconnected DSP outputs (`NLW_...ACOUT_UNCONNECTED`) spend up to 922 ps more or less of the
164.93 us window at 1 (`m1.txt`). They drive nothing. Every connected net has identical T0, T1, TX, TZ, TB and TC. MODE 2 gave the same picture
(`phase4_power_gated/faults/vector_ports.txt`).

## Could an energy figure move by more than one report step?
**No, for image 0.** Vivado computes the switching power from the toggle counts and the time at 0 / 1 of the nets, and these are identical on
every connected net. One report step is 0.05 mW for the whole CNN (15.51 nJ dense, 11.71 nJ 2:4; `phase4_power_gated.md:53`) and 0.06 mW for
the FC designs (0.25 nJ fbase, 0.13 nJ s24base; COMPUTED, `phase4_sdf_fix.md:147`). Why it is so: these inputs are sampled at the clock edge, so a later arrival within
the met setup time changes neither the sampled value nor the number of changes on the net.

## Limits
- Image 0 only. The other images were not simulated this way; the reason above does not depend on the image.
- No power run was made here; the statement follows from the identical activity.
- The first fbase run stopped early (xsim front end quit with an error code and no message; `fbase_stopped_run.log`). The script marked it
  INVALID. The run was repeated unchanged in a new folder and ended normally. The cause is not known; another simulation build and Vivado were
  running at the time.
