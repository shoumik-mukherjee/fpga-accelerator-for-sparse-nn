# Basys 3 layout, read from the 12 photos (2026-12-09)

The photos come from the zip `WhatsApp Unknown 2026-12-09 at 13.51.09.zip`, extracted to `build/board_photos/` (git-ignored,
not committed). Below they are numbered 0..11 by file name ("13.50.12" = 0, "13.50.13 (1)" = 1, "13.50.13" = 2, ...,
"13.50.19" = 11).
- Top-down: 0, 1, 2 and 4. They show the board rotated by 180° (the text reads upside down).
- Upright from the front: 10 (switch edge toward the camera). The other photos are oblique views from each side: 3, 5, 6, 7, 8, 9, 11.

These are pixel measurements on photos, not datasheet values. Perspective error is a few % of the board size.

## Orientation and coordinates
- Upright view as in photo 10: the 16 switches run along the **front** edge (toward the viewer). VGA, USB host,
  micro-USB (PROG) and the power switch are on the **back** edge.
- u = fraction of the board width from the left edge (0) to the right edge (1).
- v = fraction of the board depth from the back edge (0) to the front edge (1).
- Measurements were taken on photo 0 (board edges x 155..1225 px, y 258..905 px) and checked on photos 2 and 4, then
  turned by 180°: u = (1225 - x) / 1070, v = (905 - y) / 647.

## Board outline
- A plain rectangle, no cut-outs. Four mounting screws, one in each corner, about 0.03 W / 0.05 D in from the edges
  (photos 0 and 2).
- Proportions W : D ≈ **1.7 : 1**.
  - Photo 2 (almost straight down): board 1130 px wide, about 655 px deep, 1.73; screw rectangle 1085 x 605 px, 1.79.
  - Photo 0: 1070 x 647 px, 1.65.
  - The value is UNSURE to about ±0.1 (perspective, and the front edge is hidden under the overhanging VGA connector).
- The board sits on an acrylic base with four standoffs. This is the user's stand, not part of the board, so it is
  not modelled.

## Parts (u, v = centre unless a range is given; "faces" = where the part's opening or top points)
| Part | u | v | Size (fraction of W x D) | Faces | Notes |
|---|---|---|---|---|---|
| FPGA (IC7, Artix-7, square BGA) | 0.495 | 0.44 | 0.093 x 0.155 (square) | up | Just left of and behind the board centre (photos 0, 2, 4) |
| 7-segment display, 4 digits | 0.126..0.40 | 0.59..0.73 | 0.27 x 0.14 | up | Left half, just behind the LED row; white housing |
| 16 LEDs LD0..LD15 | LD15 0.11 .. LD0 0.855, even pitch | 0.77 | tiny | up | One row behind the switches; LD0 on the **right** |
| 16 slide switches SW0..SW15 | SW15 0.056 .. SW0 0.92, even pitch | 0.81..0.99 | each about 0.05 x 0.18 | up, slider toward the front edge | SW0 on the right; the bodies almost touch |
| 5 push buttons (plus shape) | BTNC 0.743 | 0.603 | each about 0.05 x 0.08 | up | U 0.50, D 0.70 (v); L 0.668, R 0.818 (u) |
| Pmod JA | right-angle 2x6, housing −0.03..0.04, pins to 0.09 | 0.20..0.425 | 0.06 x 0.23 | out of the **left** edge | Housing overhangs the left edge; pins bend inward |
| Pmod JXADC | left edge, as JA | 0.49..0.73 | 0.06 x 0.24 | left | Label "JXADC" |
| Pmod JB | right edge, housing 0.96..1.04, pins from 0.91 | 0.155..0.39 | 0.06 x 0.23 | out of the **right** edge | |
| Pmod JC | right edge | 0.49..0.73 | 0.06 x 0.24 | right | |
| VGA (DE-15, female) | 0.346..0.626 (centre 0.486) | 0..0.26, overhangs the back edge by about 0.06 | 0.28 x 0.26 | **back** (out of the back edge) | Tall black housing with two screw posts |
| USB host (type A, J2) | 0.687..0.804 | 0..0.22, overhangs by about 0.05 | 0.12 x 0.22 | back | Metal shell |
| micro-USB PROG/UART (J4) | 0.262 | 0.03..0.10 | 0.05 x 0.07 | back | The cable to the PC goes here |
| Power switch (SW16, slide) | 0.152 | 0.04..0.22 | 0.04 x 0.19 | up, slider moves along v | Black, next to JP2 |
| JP2 power-select jumper (blue) | 0.084 | 0.13 | 0.03 x 0.07 | up | 3 pins + blue jumper cap |
| External power header J6 ("EXT", "5V only") | 0.164 | 0.29 | 0.03 x 0.04 | up | 2 pins. UNSURE which part is the header and which is the label |
| Power jack (barrel) | — | — | — | — | **Not present**: this board has no barrel jack (no photo shows one). Power comes from USB or the EXT header |
| JP1 mode jumper (blue) | 0.844 | 0.10 | 0.03 x 0.07 | up | 3 pins + cap, next to PROG |
| PROG button (red cap) | 0.893 | 0.09 | 0.04 x 0.06 | up | Back-right corner |
| DONE LED LD19 | 0.916 | 0.14 | tiny | up | |
| Reset button | — | — | — | — | No separate reset button is visible. PROG (above) is the only other button. UNSURE if "reset" means PROG |
| IC1 FTDI USB-UART chip | 0.257 | 0.29 | 0.07 x 0.12 | up | Behind the 7-seg, near the micro-USB |
| IC2 USB-host controller chip | 0.734 | 0.35 | 0.08 x 0.14 | up | Left of the USB host port |
| LD16 BUSY, LD17/LD18 RX/TX | about 0.70 / 0.30 | about 0.08 | tiny | up | Too small for the hologram; not modelled |
| Logos and text (BASYS 3, XILINX, DIGILENT, Linear) | — | — | — | — | Left out, as before |

## UNSURE
- The exact W : D ratio (1.65..1.79 across photos, 1.7 used).
- How far the Pmod housings overhang the side edges (about 0.03..0.04 W; photos 0 and 4 differ).
- The J6 EXT header position: small, and the label and the pins are hard to tell apart.
- The VGA and USB-A overhang past the back edge (the edge is hidden under them in the top-down photos).
- Heights above the board: estimated from the oblique photos 3, 5 and 11. VGA is the tallest (about 0.13 W), then
  USB-A, then the Pmod housings and switches.
