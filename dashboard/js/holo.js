// dashboard/js/holo.js -- the hologram: used by the Demo page (dashboard/js/demo.js) and the prototype page holo_demo.html.
// Raw WebGL 1, classic script, works from file://. Two parts:
//   window.GKHOLO.create(container, opts) -> { connect, disconnect, send, result, fail, skip, replay, clearResult, on, pause,
//                                              view, setView, resetView, destroy }
//       the hologram itself: a 3D twin of the EDGE Artix 7 board above a round projector, and the 7.5 s upload replay.
//       opts: reduce (reduced motion), keys (default true: Esc skips, F shows the frame rate), freezeT, freezeAngle, freezeTilt,
//             cam ({eye, at}: replaces the idle camera; screenshots only, e.g. holo_demo.html?state=idle&cam=top).
//       result(data): data = { predDense, predSparse, cyclesDense, cyclesSparse, badge: "board" | "fake" }; the 2:4 core's
//       finish time in the replay comes from data's cycle counts (2:4 vs dense), so a real reply drives the replay.
//       replay(): plays the last finished upload again with its own pixels and reply; it only draws, nothing is sent.
//   window.GKHOLO.demoPage()  -> wires holo_demo.html: drawing pad, fake board (no serial port), buttons.
// Timeline of one upload (seconds), one part lit at a time along the signal path (not the copper), the camera follows:
//   0-1.0 pixel data (the real 6,272 bits of the 784 pixel bytes) flies into the USB port U9; 1.0 the USB chip U10; 1.5 the FPGA
//   U1; 1.9-2.5 zoom into the FPGA, which opens to show two cores; 2.5-3.3 conv1 + pool on the dense core only (it runs conv1
//   for both models, rtl_nn/stagec_top.v:2-3); 3.3-5.3 conv2 + pool, then fc, on both cores at once; the 2:4 core finishes at
//   4.37 s, the dense core at 5.3 s; 5.3-5.9 zoom out and the answer rises; it goes back U1 -> U10 (6.0) -> U9 (6.55); 7.5 done.
//   At 5.3 s the replay waits until the reply is there, so an answer is never shown before the board gave it.
//   4.37 = 3.3 + 2.0 * (26386 - 17638) / (33984 - 17638)   COMPUTED from the SIMULATION cycle counts
//   conv1 dense 8819 + conv1 2:4 8819 = 17638, done 33984 / 26386 (results/evidence/phase5/ov_top.log, TOP_LAYER_CYCLES and
//   TOP_CYCLES). Stages are not to scale (conv1 is shown shorter than it is). The weights drawn are those of data/model.js.
// The board: solid parts with their outlines; hidden lines are removed with the depth buffer (a depth-only pass of all faces
//   first, then the faces' tint and the outlines). Drag (mouse or touch) or the arrow keys turn it about its own centre, far
//   enough to see the underside; Home or "Reset view" goes back. It spins slowly when nobody touches it (not with reduced
//   motion, not during a replay). A press that moves is a drag; only a click without a drag skips the replay.
(function (root) {
  "use strict";

  // ------------------------------------------------------------------ constants
  const T_U10 = 1.0, T_FPGA = 1.5, T_BITS = 1.9, T_ZOOM = 2.5, T_C1 = 3.3, T_END_D = 5.3, T_OUT = 5.9, T_BACK = 6.0, T_BACK2 = 6.55, T_ALL = 7.5;
  const CYC = { c1: 17638, d: 33984, s: 26386 };
  // the 2:4 core's finish time in the replay, from the cycle counts of the reply (both models sharing the board)
  const endS = (cd, cs) => (cd > CYC.c1 && cs > 0) ? T_C1 + (T_END_D - T_C1) * clamp((cs - CYC.c1) / (cd - CYC.c1), 0.25, 1) : T_C1 + (T_END_D - T_C1) * (CYC.s - CYC.c1) / (CYC.d - CYC.c1);
  const NOTE0 = "Slowed-down replay, stages not to scale. The blocks show the signal order, not places on the silicon.";
  const FC_SHOW = 0.35;                       // fc shown for 0.35 s on each core (not to scale)
  const LAUNCH = 0.55, FLY = 0.4;             // bits launch over 0..0.55 s, each flies 0.4 s -> last lands at 0.95 s
  const COL = {
    mint: [0.55, 0.85, 0.74], silk: [0.93, 0.95, 0.93],
    gold: [0.84, 0.67, 0.28], goldHi: [0.95, 0.81, 0.45], blue: [0.29, 0.55, 0.78], blueHi: [0.52, 0.74, 0.95]
  };
  const BOARD_Y = 3.4, PJ = 0.82;             // board height above the projector; size of the projector circle and its cone
  const clamp = (x, a, b) => Math.max(a, Math.min(b, x));
  const sm = (a, b, x) => { const t = clamp((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t); };
  const ease = (t) => { t = clamp(t, 0, 1); return t < .5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2; };
  const lerp = (a, b, t) => a + (b - a) * t;
  const lerp3 = (a, b, t) => [lerp(a[0], b[0], t), lerp(a[1], b[1], t), lerp(a[2], b[2], t)];
  const wrap = (a) => Math.atan2(Math.sin(a), Math.cos(a));
  const T_END_S = endS(CYC.d, CYC.s);                                                     // 4.370 s for 33984 / 26386

  // deterministic random (same board every load)
  function rng(seed) { let s = seed >>> 0; return () => { s = (s + 0x6D2B79F5) >>> 0; let t = s; t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }; }

  // ------------------------------------------------------------------ mat4 (column-major)
  const M4 = {
    persp(fy, a, n, f) { const t = 1 / Math.tan(fy / 2), nf = 1 / (n - f);
      return new Float32Array([t / a, 0, 0, 0, 0, t, 0, 0, 0, 0, (f + n) * nf, -1, 0, 0, 2 * f * n * nf, 0]); },
    look(e, c, u) {
      let z = [e[0] - c[0], e[1] - c[1], e[2] - c[2]]; let l = Math.hypot(...z); z = z.map(v => v / l);
      let x = [u[1] * z[2] - u[2] * z[1], u[2] * z[0] - u[0] * z[2], u[0] * z[1] - u[1] * z[0]]; l = Math.hypot(...x); x = x.map(v => v / l);
      const y = [z[1] * x[2] - z[2] * x[1], z[2] * x[0] - z[0] * x[2], z[0] * x[1] - z[1] * x[0]];
      return new Float32Array([x[0], y[0], z[0], 0, x[1], y[1], z[1], 0, x[2], y[2], z[2], 0,
        -(x[0] * e[0] + x[1] * e[1] + x[2] * e[2]), -(y[0] * e[0] + y[1] * e[1] + y[2] * e[2]), -(z[0] * e[0] + z[1] * e[1] + z[2] * e[2]), 1]); },
    mul(a, b) { const o = new Float32Array(16);
      for (let c = 0; c < 4; c++) for (let r = 0; r < 4; r++) {
        o[c * 4 + r] = a[r] * b[c * 4] + a[4 + r] * b[c * 4 + 1] + a[8 + r] * b[c * 4 + 2] + a[12 + r] * b[c * 4 + 3]; }
      return o; },
    ry(t, tx, ty, tz) { const c = Math.cos(t), s = Math.sin(t); return new Float32Array([c, 0, -s, 0, 0, 1, 0, 0, s, 0, c, 0, tx, ty, tz, 1]); },
    rx(t) { const c = Math.cos(t), s = Math.sin(t); return new Float32Array([1, 0, 0, 0, 0, c, s, 0, 0, -s, c, 0, 0, 0, 0, 1]); },
    tr(x, y, z, sx = 1, sy = 1, sz = 1) { return new Float32Array([sx, 0, 0, 0, 0, sy, 0, 0, 0, 0, sz, 0, x, y, z, 1]); },
    xf(m, p) { return [m[0] * p[0] + m[4] * p[1] + m[8] * p[2] + m[12], m[1] * p[0] + m[5] * p[1] + m[9] * p[2] + m[13],
                       m[2] * p[0] + m[6] * p[1] + m[10] * p[2] + m[14]]; }
  };

  // ------------------------------------------------------------------ the EDGE Artix 7 board, as a 3D model
  // 130 x 100 mm (W : D = 1.30), here 13 x 10 units (1 unit = 10 mm), PCB 1.6 mm thick. x right, z toward the viewer
  // (front edge = slide switches), y up; the top of the PCB is y = 0, its underside y = -PCB_T.
  // TOP SIDE: every part's OUTLINE comes from the official top-view photo of the board: PARTS gives it in pixels of that photo,
  // cropped so the board outline runs from (45, 132) to (1550, 1288), i.e. 1505 x 1156 px; only the fractions of the outline
  // are used. HEIGHTS come from four edge photos (front, back, left, right), scaled by the board's own 130 x 100 mm.
  // UNDERSIDE (side: "bottom"): the parts counted on a back photo (board turned over left to right, the connector edge still
  // at the top): BK() turns a point of that photo into the same top-view pixels, mirrored, so the table has one coordinate
  // system. Solder joints are drawn under every through-hole part; the 4 brass standoffs hang under the 4 mounting holes.
  // `how` says how each part is drawn; `unsure` marks what the photos cannot settle. Logos and printed text are left out.
  // draw: false = listed but not drawn, because the photos do not give its parts' places.
  // The table is the same as in the user's other project with this board; scripts/test_dashboard_v4.js compares it with the
  // saved copy results/evidence/phase5_edge/addc_parts.json.
  const B = { W: 13, D: 10 };
  const PCB_T = 0.16;
  const PX = { x0: 45, y0: 132, w: 1505, h: 1156 };
  const UV = (u, v) => [(u - 0.5) * B.W, (v - 0.5) * B.D];
  const PU = (x) => (x - PX.x0) / PX.w, PV = (y) => (y - PX.y0) / PX.h;
  // back photo (1280 x 720, board outline x 272..1072, y 48..675; turned over left to right) -> top-view px, mirrored.
  // (x, y): the part's centre on the back photo; (w, h): its size there in px.
  const BKP = { x0: 272, y0: 48, w: 800, h: 627 };
  const BK = (x, y, w, h) => { const X = PX.x0 + (1 - (x - BKP.x0) / BKP.w) * PX.w, Y = PX.y0 + (y - BKP.y0) / BKP.h * PX.h,
    hw = w * PX.w / BKP.w / 2, hh = h * PX.h / BKP.h / 2; return [Math.round(X - hw), Math.round(Y - hh), Math.round(X + hw), Math.round(Y + hh)]; };
  const PARTS = [
    // id, name, [x0, y0, x1, y1] photo px, height (units), kind, extra
    { id: "J5", name: "Power jack", r: [60, 135, 185, 320], h: 1.1, kind: "jack", open: "back", th: 3, how: "box, round opening on the back edge" },
    { id: "U9", name: "USB Type-B port (USB PROG / UART)", r: [195, 45, 340, 240], h: 1.1, kind: "usbb", open: "back", th: 6, how: "tall box past the back edge, square opening with the tongue" },
    { id: "J9", name: "UART header (GND RX TX)", r: [360, 140, 390, 225], h: 0.85, kind: "hdr", nx: 1, nz: 3, how: "1 x 3 pins" },
    { id: "U4", name: "HDMI connector", r: [405, 110, 575, 265], h: 0.6, kind: "hdmi", open: "back", th: 4, how: "flat box, HDMI-shaped opening on the back edge" },
    { id: "P1", name: "VGA connector with side screws", r: [630, 50, 995, 315], h: 1.3, kind: "vga", open: "back", screws: [665, 960], how: "metal flange on the back edge, D-shaped shell with 15 pin holes, body, two screw posts" },
    { id: "J6", name: "BLE header (TX RX GND KEY)", r: [1035, 140, 1065, 260], h: 0.85, kind: "hdr", nx: 1, nz: 4, how: "1 x 4 pins" },
    { id: "J4", name: "BLE power jumper", r: [1040, 265, 1065, 355], h: 0.6, kind: "jumper", nx: 1, nz: 2, how: "2 pins with a cap" },
    { id: "BLE", name: "Bluetooth module with PCB antenna", r: [1085, 60, 1250, 385], h: 0.25, kind: "module", ant: 130, chip: [1125, 225, 1200, 300], how: "flat module board, its chip, meander antenna past the back edge" },
    { id: "J2", name: "Wi-Fi header (TX RX GND GPIO0)", r: [1270, 140, 1300, 260], h: 0.85, kind: "hdr", nx: 1, nz: 4, how: "1 x 4 pins" },
    { id: "J3", name: "Wi-Fi power jumper", r: [1268, 265, 1300, 355], h: 0.6, kind: "jumper", nx: 1, nz: 2, how: "2 pins with a cap" },
    { id: "WIFI", name: "Wi-Fi module ESP-12F with PCB antenna", r: [1335, 55, 1520, 345], h: 0.35, kind: "module", ant: 130, chip: [1345, 140, 1510, 320], how: "module board, metal shield can, meander antenna past the back edge" },
    { id: "SW2", name: "Power switch", r: [62, 330, 205, 395], h: 0.75, kind: "slide", th: 5, how: "metal box with the lever" },
    { id: "D2", name: "Power LED", r: [215, 358, 235, 382], h: 0.08, kind: "led", how: "small lens" },
    { id: "U12", name: "8-pin chip (SOIC)", r: [335, 340, 405, 430], h: 0.15, kind: "ic2", how: "flat box, pins on two sides" },
    { id: "U10", name: "USB chip (FTDI, USB to UART and JTAG)", r: [125, 420, 280, 575], h: 0.16, kind: "qfp", how: "flat square, pins on four sides" },
    { id: "Y1", name: "Crystal for the USB chip", r: [355, 455, 410, 590], h: 0.35, kind: "xtal", th: 2, how: "oval HC-49 can" },
    { id: "J8", name: "JTAG header (3V3 GND TCK TDO TDI TMS)", r: [62, 430, 88, 590], h: 0.3, kind: "hdr", nx: 1, nz: 6, how: "1 x 6 pads", unsure: "pins or bare pads: the photo shows round pads" },
    { id: "U6", name: "Regulator", r: [525, 410, 575, 455], h: 0.1, kind: "box", how: "small flat box" },
    { id: "U8", name: "Regulator", r: [705, 410, 755, 455], h: 0.1, kind: "box", how: "small flat box" },
    { id: "U7", name: "Regulator", r: [905, 410, 955, 455], h: 0.1, kind: "box", how: "small flat box" },
    { id: "L3", name: "Inductor (2R2)", r: [585, 425, 660, 525], h: 0.4, kind: "ind", how: "square block with its round winding" },
    { id: "L2", name: "Inductor (2R2)", r: [770, 425, 850, 525], h: 0.4, kind: "ind", how: "square block with its round winding" },
    { id: "L1", name: "Inductor (2R2)", r: [965, 425, 1040, 525], h: 0.4, kind: "ind", how: "square block with its round winding" },
    { id: "U16", name: "SDRAM", r: [730, 540, 1000, 690], h: 0.12, kind: "ic2", how: "long flat box, pins on the long sides" },
    { id: "Y2", name: "50 MHz clock", r: [1005, 575, 1090, 640], h: 0.14, kind: "box", how: "flat box", cap: true },
    { id: "J12", name: "Buzzer jumper", r: [1085, 450, 1115, 540], h: 0.6, kind: "jumper", nx: 1, nz: 3, how: "3 pins with a cap" },
    { id: "LS1", name: "Buzzer", r: [1135, 395, 1285, 545], h: 0.95, kind: "buzzer", th: 2, how: "cylinder with the sound hole" },
    { id: "U3", name: "Micro SD socket", r: [1365, 365, 1550, 560], h: 0.2, kind: "sd", open: "right", how: "low metal box", unsure: "which side the card goes in" },
    { id: "J1", name: "Audio jack", r: [1400, 585, 1590, 730], h: 0.6, kind: "audio", open: "right", th: 5, how: "box past the right edge, round opening on the right" },
    { id: "U13", name: "DAC chip (8 pins)", r: [65, 640, 130, 720], h: 0.15, kind: "ic2", how: "flat box, pins on two sides" },
    { id: "RC1", name: "Resistors and capacitors", r: [160, 615, 525, 760], h: 0.06, kind: "group", n: 30, draw: false, how: "not drawn", unsure: "count and exact places of the small parts cannot be read from the photo" },
    { id: "RC2", name: "Resistors and capacitors around the regulators", r: [495, 360, 1060, 540], h: 0.06, kind: "group", n: 26, draw: false, how: "not drawn", unsure: "count and exact places cannot be read from the photo" },
    { id: "RC3", name: "Capacitors under the FPGA", r: [790, 965, 1020, 1015], h: 0.06, kind: "group", n: 12, draw: false, how: "not drawn", unsure: "count and exact places cannot be read from the photo" },
    { id: "U15", name: "7-segment display, 4 digits", r: [175, 790, 525, 960], h: 0.8, kind: "seg7", th: 12, how: "block with four 8-shaped digits" },
    { id: "J13", name: "ADC / DAC header", r: [75, 785, 140, 960], h: 0.85, kind: "hdr", nx: 2, nz: 6, how: "2 x 6 pins" },
    { id: "U14", name: "Flash memory", r: [560, 820, 630, 935], h: 0.15, kind: "ic2", how: "flat box, pins on two sides" },
    { id: "C33", name: "Capacitor", r: [680, 890, 725, 920], h: 0.2, kind: "box", how: "small block" },
    { id: "C5", name: "Capacitor", r: [975, 900, 1025, 930], h: 0.2, kind: "box", how: "small block" },
    { id: "U1", name: "FPGA XC7A50T (FTG256)", r: [762, 740, 968, 945], h: 0.32, kind: "bga", how: "square package, its lid lifts when the chip opens" },
    { id: "D1", name: "DONE LED", r: [1090, 785, 1120, 805], h: 0.08, kind: "led", how: "small lens" },
    { id: "SW21", name: "Push button", r: [1195, 700, 1285, 785], h: 0.55, kind: "btn", th: 4, how: "square base with a round cap" },
    { id: "SW19", name: "Push button", r: [1080, 808, 1170, 893], h: 0.55, kind: "btn", th: 4, how: "square base with a round cap" },
    { id: "SW22", name: "Push button", r: [1195, 808, 1285, 893], h: 0.55, kind: "btn", th: 4, how: "square base with a round cap" },
    { id: "SW20", name: "Push button", r: [1333, 808, 1423, 893], h: 0.55, kind: "btn", th: 4, how: "square base with a round cap" },
    { id: "SW23", name: "Push button", r: [1195, 920, 1285, 1005], h: 0.55, kind: "btn", th: 4, how: "square base with a round cap" },
    { id: "J11", name: "Expansion header (2 x 10)", r: [1460, 745, 1530, 1035], h: 0.85, kind: "hdr", nx: 2, nz: 10, fem: true, how: "2 x 10 socket (black, female)" },
    { id: "LED", name: "16 LEDs", r: [210, 1043, 1370, 1068], h: 0.08, kind: "leds", n: 16, how: "16 small lenses in a row" },
    { id: "SW", name: "16 slide switches", r: [195, 1100, 1395, 1240], h: 0.9, kind: "slides", n: 16, th: 5, how: "16 metal boxes, each with its black lever on top" },
    { id: "SW1", name: "Reset button", r: [1440, 1090, 1530, 1180], h: 0.55, kind: "btn", th: 4, how: "square base with a round cap" },
    { id: "R112", name: "Light sensor (LDR)", r: [85, 1055, 135, 1105], h: 0.2, kind: "ldr", th: 2, how: "disc with its zigzag track" },
    { id: "Q6", name: "Temperature sensor", r: [95, 1140, 135, 1180], h: 0.6, kind: "to92", th: 3, how: "small half-round body on three legs" },
    { id: "J7", name: "LCD header", r: [405, 1250, 890, 1285], h: 0.85, kind: "hdr", nx: 16, nz: 1, fem: true, how: "1 x 16 socket on the front edge (black, female)", unsure: "pin count" },
    { id: "J10", name: "Header", r: [1140, 1250, 1395, 1285], h: 0.85, kind: "hdr", nx: 8, nz: 1, fem: true, how: "1 x 8 socket on the front edge (black, female)", unsure: "pin count" },
    { id: "H1", name: "Mounting hole with screw", r: [315, 282, 345, 312], h: 0.18, kind: "hole", how: "ring, screw head with washer" },
    { id: "H2", name: "Mounting hole with screw", r: [1260, 380, 1290, 410], h: 0.18, kind: "hole", how: "ring, screw head with washer" },
    { id: "H3", name: "Mounting hole with screw", r: [100, 1210, 130, 1240], h: 0.18, kind: "hole", how: "ring, screw head with washer" },
    { id: "H4", name: "Mounting hole with screw", r: [1445, 1215, 1475, 1245], h: 0.18, kind: "hole", how: "ring, screw head with washer" },
    // ---- underside (back photo): 4 brass standoffs under H1..H4 (6 mm long, 5 mm across the flats: front and side photos)
    { id: "SO1", name: "Brass standoff under H1", r: [315, 282, 345, 312], h: 0.6, kind: "standoff", side: "bottom", how: "hexagonal brass post" },
    { id: "SO2", name: "Brass standoff under H2", r: [1260, 380, 1290, 410], h: 0.6, kind: "standoff", side: "bottom", how: "hexagonal brass post" },
    { id: "SO3", name: "Brass standoff under H3", r: [100, 1210, 130, 1240], h: 0.6, kind: "standoff", side: "bottom", how: "hexagonal brass post" },
    { id: "SO4", name: "Brass standoff under H4", r: [1445, 1215, 1475, 1245], h: 0.6, kind: "standoff", side: "bottom", how: "hexagonal brass post" },
    // ---- underside small parts, counted on the back photo (centre and size in its px, see BK)
    { id: "BR1", name: "Resistor row behind the VGA (R22-R56)", r: BK(646, 178, 204, 16), h: 0.05, kind: "smdrow", n: 14, vert: true, side: "bottom", how: "14 resistors in a row" },
    { id: "BR2", name: "Resistor row above the switches", r: BK(677, 548, 626, 16), h: 0.05, kind: "smdrow", n: 32, vert: true, side: "bottom", how: "32 resistors in a row (2 per switch and LED)" },
    { id: "BC1", name: "Capacitors C41-C55 (power)", r: BK(930, 238, 170, 84), h: 0.06, kind: "smdset", side: "bottom", how: "14 capacitors at their places",
      at: [[962, 203, 14, 8], [986, 203, 14, 8], [915, 225, 14, 8], [915, 237, 14, 8], [949, 232, 8, 14], [1005, 223, 8, 14], [1006, 244, 8, 14],
           [913, 254, 14, 8], [913, 265, 14, 8], [942, 272, 14, 8], [971, 270, 14, 8], [1007, 269, 14, 8], [855, 244, 22, 10], [855, 273, 22, 10]] },
    { id: "BQ", name: "Transistors Q2-Q5 (SOT-23)", r: BK(845, 438, 110, 130), h: 0.1, kind: "smdset", sot: true, side: "bottom", how: "4 three-legged packages",
      at: [[847, 381, 16, 10], [891, 380, 16, 10], [800, 496, 16, 10], [837, 496, 16, 10]] },
    { id: "BR3", name: "Resistors near Q2-Q5 and R76-R78", r: BK(870, 438, 190, 130), h: 0.05, kind: "smdset", side: "bottom", how: "15 resistors at their places",
      at: [[831, 381, 8, 14], [876, 380, 8, 14], [815, 495, 8, 14], [852, 495, 8, 14], [864, 420, 8, 14], [911, 419, 8, 14], [925, 419, 8, 14],
           [881, 446, 8, 14], [897, 444, 8, 14], [912, 445, 8, 14], [927, 445, 8, 14], [942, 442, 8, 14], [782, 415, 16, 8], [782, 437, 16, 8], [782, 456, 16, 8]] },
    { id: "BT", name: "Tantalum capacitors C6, C30, C35", r: BK(640, 432, 200, 60), h: 0.12, kind: "smdset", side: "bottom", how: "3 large blocks",
      at: [[554, 407, 22, 26], [569, 446, 28, 18], [725, 455, 26, 18]] },
    { id: "BC2", name: "Small capacitors and resistors around the FPGA's underside", r: BK(560, 380, 380, 280), h: 0.05, kind: "smdset", side: "bottom", how: "21 small parts at their places",
      at: [[569, 420, 8, 6], [569, 429, 8, 6], [508, 409, 14, 8], [591, 497, 8, 14], [608, 499, 6, 10], [635, 409, 6, 12], [639, 440, 6, 12], [614, 362, 12, 6],
           [717, 381, 12, 6], [720, 397, 12, 6], [632, 266, 14, 8], [662, 266, 14, 8], [678, 325, 12, 6], [354, 325, 9, 16], [374, 323, 8, 14],
           [357, 372, 9, 16], [374, 372, 8, 14], [905, 638, 14, 8], [662, 316, 8, 6], [600, 455, 8, 6], [700, 430, 8, 6]],
      unsure: "the last 3 are faint on the photo" },
    { id: "BJ", name: "Solder joints and pin ends of the through-hole parts", r: [45, 132, 1550, 1288], h: 0.15, kind: "joints", side: "bottom", how: "one joint per pin, under each through-hole part" }
  ];
  // board rectangle of a part: [x0, z0, x1, z1]
  const WR = (p) => { const [a, b] = UV(PU(p.r[0]), PV(p.r[1])), [c, d] = UV(PU(p.r[2]), PV(p.r[3])); return [a, b, c, d]; };
  const PART = (id) => PARTS.find(p => p.id === id);
  const centre = (id) => { const [a, b, c, d] = WR(PART(id)); return [(a + c) / 2, (b + d) / 2]; };
  B.fpga = centre("U1");
  B.usb = centre("U9");                       // the pixel data goes in here
  B.u10 = centre("U10");

  // the model: faces (tris), their outlines (lines) and the dotted PCB (pts), all board-local.
  //   tri vertex: x y z  nx ny nz  r g b a  grp seed       line vertex: x y z  r g b a  grp seed
  //   grp 1 = the FPGA's lid (it lifts when the chip opens); seed (0..1) = when the part rises while the board forms
  function buildBoard() {
    const r = rng(7), tris = [], lines = [], pts = [];
    let seed = 0;
    const FA = 0.13;                                                     // face tint (alpha), outlines are brighter
    const tri = (a, b, c, n, col, al, g = 0) => { for (const p of [a, b, c]) tris.push(p[0], p[1], p[2], n[0], n[1], n[2], col[0], col[1], col[2], al, g, seed); };
    const quad = (a, b, c, d, n, col, al, g) => { tri(a, b, c, n, col, al, g); tri(a, c, d, n, col, al, g); };
    const line = (a, b, col, al, g = 0) => lines.push(a[0], a[1], a[2], col[0], col[1], col[2], al, g, seed, b[0], b[1], b[2], col[0], col[1], col[2], al, g, seed);
    const dot = (x, y, z, c, a, g = 0) => pts.push([x, y, z, c[0], c[1], c[2], a, g]);
    // an axis-aligned box: 6 faces, 12 outline edges
    const box = (x0, z0, x1, z1, y0, y1, c, la = .7, g = 0, fa = FA) => {
      const P = (x, y, z) => [x, y, z];
      quad(P(x0, y1, z0), P(x1, y1, z0), P(x1, y1, z1), P(x0, y1, z1), [0, 1, 0], c, fa, g);
      quad(P(x0, y0, z0), P(x1, y0, z0), P(x1, y0, z1), P(x0, y0, z1), [0, -1, 0], c, fa, g);
      quad(P(x0, y0, z1), P(x1, y0, z1), P(x1, y1, z1), P(x0, y1, z1), [0, 0, 1], c, fa, g);
      quad(P(x0, y0, z0), P(x1, y0, z0), P(x1, y1, z0), P(x0, y1, z0), [0, 0, -1], c, fa, g);
      quad(P(x1, y0, z0), P(x1, y0, z1), P(x1, y1, z1), P(x1, y1, z0), [1, 0, 0], c, fa, g);
      quad(P(x0, y0, z0), P(x0, y0, z1), P(x0, y1, z1), P(x0, y1, z0), [-1, 0, 0], c, fa, g);
      if (la <= 0) return;
      for (const y of [y0, y1]) { line([x0, y, z0], [x1, y, z0], c, la, g); line([x1, y, z0], [x1, y, z1], c, la, g); line([x1, y, z1], [x0, y, z1], c, la, g); line([x0, y, z1], [x0, y, z0], c, la, g); }
      for (const [x, z] of [[x0, z0], [x1, z0], [x1, z1], [x0, z1]]) line([x, y0, z], [x, y1, z], c, la, g);
    };
    // a vertical prism over a closed polygon (x, z): side faces, both caps, outline rims (and edges where the side turns sharply)
    const prism = (poly, y0, y1, c, la = .7, g = 0, fa = FA, sharp = false) => {
      const n = poly.length; let cx = 0, cz = 0; for (const [x, z] of poly) { cx += x / n; cz += z / n; }
      for (let i = 0; i < n; i++) { const [ax, az] = poly[i], [bx, bz] = poly[(i + 1) % n], nx = bz - az, nz = -(bx - ax), l = Math.hypot(nx, nz) || 1;
        quad([ax, y0, az], [bx, y0, bz], [bx, y1, bz], [ax, y1, az], [nx / l, 0, nz / l], c, fa, g);
        tri([cx, y1, cz], [ax, y1, az], [bx, y1, bz], [0, 1, 0], c, fa, g); tri([cx, y0, cz], [ax, y0, az], [bx, y0, bz], [0, -1, 0], c, fa, g);
        if (la > 0) { line([ax, y1, az], [bx, y1, bz], c, la, g); line([ax, y0, az], [bx, y0, bz], c, la * .6, g); if (sharp) line([ax, y0, az], [ax, y1, az], c, la * .8, g); } }
    };
    const circ = (cx, cz, rad, n, sx = 1) => { const o = []; for (let k = 0; k < n; k++) { const t = k / n * 6.2832; o.push([cx + rad * sx * Math.cos(t), cz + rad * Math.sin(t)]); } return o; };
    const cyl = (cx, cz, rad, y0, y1, c, la, g, n = 20, fa = FA) => prism(circ(cx, cz, rad, n), y0, y1, c, la, g, fa);
    const hex = (cx, cz, rad, y0, y1, c, la, g, fa = FA) => prism(circ(cx, cz, rad, 6), y0, y1, c, la, g, fa, true);
    // flat decals (outlines on a face, lifted off it by E so the depth test keeps them)
    const ringH = (cx, y, cz, rad, n, c, a) => { for (let k = 0; k < n; k++) { const t0 = k / n * 6.2832, t1 = (k + 1) / n * 6.2832;
      line([cx + rad * Math.cos(t0), y, cz + rad * Math.sin(t0)], [cx + rad * Math.cos(t1), y, cz + rad * Math.sin(t1)], c, a); } };
    const ringV = (x, y, z, rad, n, c, a, axis) => { for (let k = 0; k < n; k++) { const t0 = k / n * 6.2832, t1 = (k + 1) / n * 6.2832;
      const P = (t) => axis === "z" ? [x + rad * Math.cos(t), y + rad * Math.sin(t), z] : [x, y + rad * Math.sin(t), z + rad * Math.cos(t)];
      line(P(t0), P(t1), c, a); } };
    const C = COL.silk, M = COL.mint, G = COL.gold, hw = B.W / 2, hd = B.D / 2, YB = -PCB_T, E = 0.004;
    const joints = [];                                                   // [x, z, big] under the through-hole parts
    const grid = (x0, z0, x1, z1, nx, nz) => { const o = []; for (let i = 0; i < nx; i++) for (let j = 0; j < nz; j++) o.push([x0 + (i + .5) * (x1 - x0) / nx, z0 + (j + .5) * (z1 - z0) / nz]); return o; };
    // the PCB: a slab with its outline; a thin pattern of dots on both faces keeps the hologram's dotted look
    seed = 0;
    box(-hw, -hd, hw, hd, YB, 0, M, .6, 0, 0.07);
    for (let x = -hw + .1; x < hw; x += 0.2) for (let z = -hd + .1; z < hd; z += 0.2) {
      dot(x + (r() - .5) * .05, E, z + (r() - .5) * .05, M, .2 * (.75 + .25 * r()));
      if (r() < .5) dot(x + (r() - .5) * .05, YB - E, z + (r() - .5) * .05, M, .14);
    }
    const NP = PARTS.length;
    PARTS.forEach((p, pi) => {
      if (p.draw === false) return;
      seed = 0.1 + 0.9 * pi / NP;
      const [x0, z0, x1, z1] = WR(p), cx = (x0 + x1) / 2, cz = (z0 + z1) / 2, w = x1 - x0, d = z1 - z0, h = p.h;
      const th = (pts2, big) => pts2.forEach(q => joints.push([q[0], q[1], !!big]));
      switch (p.kind) {
        case "box": box(x0, z0, x1, z1, 0, h, C, .6); if (p.cap) ringH(cx, h + E, cz, Math.min(w, d) * .28, 14, C, .6); break;
        case "jack": box(x0, z0, x1, z1, 0, h, C, .75); ringV(cx, h * .5, z0 - E, Math.min(w, h) * .32, 20, C, .95, "z"); ringV(cx, h * .5, z0 - E, Math.min(w, h) * .1, 10, C, .9, "z");
          th([[cx - w * .3, z0 + d * .25], [cx + w * .3, z0 + d * .55], [cx, z1 - d * .12]], true); break;
        case "usbb": { box(x0, z0, x1, z1, 0, h, C, .85); const zf = z0 - E, a = cx - w * .3, b = cx + w * .3;
          line([a, h * .2, zf], [b, h * .2, zf], C, .85); line([b, h * .2, zf], [b, h * .78, zf], C, .85); line([b, h * .78, zf], [a, h * .78, zf], C, .85); line([a, h * .78, zf], [a, h * .2, zf], C, .85);
          line([cx - w * .17, h * .42, zf], [cx + w * .17, h * .42, zf], C, .9); line([cx - w * .17, h * .56, zf], [cx + w * .17, h * .56, zf], C, .9);
          th(grid(cx - w * .2, z1 - d * .35, cx + w * .2, z1 - d * .15, 4, 1)); th([[x0 + w * .08, cz], [x1 - w * .08, cz]], true); break; }
        case "hdmi": { box(x0, z0, x1, z1, 0, h, C, .7); const y1 = h * .82, y0 = h * .22, zf = z0 - E;
          line([cx - w * .38, y1, zf], [cx + w * .38, y1, zf], C, .9); line([cx + w * .38, y1, zf], [cx + w * .28, y0, zf], C, .9);
          line([cx + w * .28, y0, zf], [cx - w * .28, y0, zf], C, .9); line([cx - w * .28, y0, zf], [cx - w * .38, y1, zf], C, .9);
          th([[x0 + w * .06, z0 + d * .3], [x1 - w * .06, z0 + d * .3], [x0 + w * .06, z1 - d * .15], [x1 - w * .06, z1 - d * .15]], true); break; }
        case "vga": { const zb = PV(110) * B.D - hd, ft = 0.06;     // the flange sits on the back edge; the D-shell sticks out past it
          box(x0, zb, x1, zb + ft, 0, h, C, .85);                                         // metal flange (the full width, with the screws)
          box(x0 + w * .16, zb + ft, x1 - w * .16, z1, 0, h * .62, C, .6);                // body behind the flange
          const sx0 = UV(PU(715), 0)[0], sx1 = UV(PU(910), 0)[0], y1 = h * .8, y0 = h * .28, k = (sx1 - sx0) * .1;
          // D-shaped shell: a trapezoid prism along z, drawn as its front outline and side edges
          const D = [[sx0, y1], [sx1, y1], [sx1 - k, y0], [sx0 + k, y0]];
          for (let i = 0; i < 4; i++) { const [ax, ay] = D[i], [bx, by] = D[(i + 1) % 4], nx = -(by - ay), ny = bx - ax, nl = Math.hypot(nx, ny) || 1;
            quad([ax, ay, z0], [bx, by, z0], [bx, by, zb], [ax, ay, zb], [nx / nl, ny / nl, 0], C, FA, 0);
            line([ax, ay, z0 - E], [bx, by, z0 - E], C, .95); line([ax, ay, z0], [ax, ay, zb], C, .5); }
          quad([sx0, y1, z0], [sx1, y1, z0], [sx1 - k, y0, z0], [sx0 + k, y0, z0], [0, 0, -1], C, FA * .6, 0);
          [5, 5, 5].forEach((m, row) => { for (let i = 0; i < m; i++) dot(lerp(sx0 + (sx1 - sx0) * (.2 + row * .03), sx1 - (sx1 - sx0) * (.2 + row * .03), i / (m - 1)), y1 - (y1 - y0) * (.25 + row * .25), z0 - 2 * E, C, 1); });
          for (const px of p.screws) { const sx = UV(PU(px), 0)[0];
            hex(sx, zb - .12, .14, h * .35, h * .75, C, .8); ringH(sx, h * .75 + E, zb - .12, .06, 8, C, .9); }
          th(grid(sx0 + (sx1 - sx0) * .15, zb + .25, sx1 - (sx1 - sx0) * .15, zb + .55, 5, 3)); th([[x0 + w * .06, zb + .2], [x1 - w * .06, zb + .2]], true); break; }
        case "module": { const za = UV(0, PV(p.ant))[1];
          box(x0, z0, x1, z1, 0, .06, C, .55);
          const n = 6, ay0 = z0 + (za - z0) * .2, ay1 = za - (za - z0) * .2;          // meander antenna past the back edge (the photo's zigzag, drawn not traced)
          for (let k = 0; k < n; k++) { const xa = lerp(x0 + w * .08, x1 - w * .08, k / n), xb = lerp(x0 + w * .08, x1 - w * .08, (k + 1) / n), zz = k % 2 ? ay0 : ay1;
            line([xa, .06 + E, zz], [xb, .06 + E, zz], C, .9); line([xb, .06 + E, ay0], [xb, .06 + E, ay1], C, .9); }
          const [ca, cb] = UV(PU(p.chip[0]), PV(p.chip[1])), [cc, cd] = UV(PU(p.chip[2]), PV(p.chip[3]));
          box(ca, cb, cc, cd, .06, h, C, .8); break; }
        case "slide": box(x0, z0, x1, z1, 0, h * .6, C, .65); box(cx - w * .12, z0 + d * .2, cx + w * .18, z1 - d * .2, h * .6, h, C, .9);
          th([[cx - w * .25, cz], [cx, cz], [cx + w * .25, cz]]); th([[x0 + w * .05, cz], [x1 - w * .05, cz]], true); break;
        case "led": box(x0, z0, x1, z1, 0, h, C, .6); dot(cx, h + E, cz, C, 1); break;
        case "ic2": case "qfp": { box(x0, z0, x1, z1, 0, h, C, .75);
          const np = (len) => Math.max(4, Math.round(len / .13));             // gull-wing pins as short lines (fewer and thinner than the real ones)
          for (const side of p.kind === "qfp" ? ["n", "s", "e", "w"] : (w >= d ? ["n", "s"] : ["e", "w"])) {
            const horiz = side === "n" || side === "s", m = np(horiz ? w : d);
            for (let i = 0; i < m; i++) { const t = (i + .5) / m;
              if (horiz) { const x = lerp(x0, x1, t), z = side === "n" ? z0 : z1, o = side === "n" ? -.1 : .1; line([x, .03, z], [x, .03, z + o], C, .45); }
              else { const z = lerp(z0, z1, t), x = side === "w" ? x0 : x1, o = side === "w" ? -.1 : .1; line([x, .03, z], [x + o, .03, z], C, .45); } } }
          break; }
        case "xtal": { const rad = w / 2, o = [];
          for (let a = 0; a <= 10; a++) { const t = Math.PI * a / 10; o.push([cx + rad * Math.cos(t), z0 + rad - rad * Math.sin(t)]); }
          for (let a = 0; a <= 10; a++) { const t = Math.PI * a / 10; o.push([cx - rad * Math.cos(t), z1 - rad + rad * Math.sin(t)]); }
          prism(o, 0, h, C, .75); th([[cx, z0 + d * .3], [cx, z1 - d * .3]]); break; }
        case "ind": box(x0, z0, x1, z1, 0, h, C, .7); ringH(cx, h + E, cz, Math.min(w, d) * .36, 20, C, .9); break;
        case "jumper": case "hdr": { const nx = p.nx, nz = p.nz, cells = grid(x0, z0, x1, z1, nx, nz);
          if (p.fem) { box(x0, z0, x1, z1, 0, h, C, .75); cells.forEach(([x, z]) => dot(x, h + E, z, C, .9)); }     // black female socket: a block with holes
          else { box(x0, z0, x1, z1, 0, Math.min(h, .25), C, .55); cells.forEach(([x, z]) => line([x, .25, z], [x, h, z], C, .55)); }   // male pins on a plastic strip
          if (p.kind === "jumper") box(x0 + w * .05, z0, x1 - w * .05, z0 + d * .62, h * .45, h * 1.05, C, .85);
          th(cells); break; }
        case "buzzer": { const rad = Math.min(w, d) / 2; cyl(cx, cz, rad, 0, h, C, .85, 0, 28); ringH(cx, h + E, cz, rad * .2, 12, C, .95);
          th([[cx - rad * .4, cz], [cx + rad * .4, cz]], true); break; }
        case "sd": box(x0, z0, x1, z1, 0, h, C, .75); line([x1 + E, h * .5, z0 + d * .15], [x1 + E, h * .5, z1 - d * .15], C, .7); break;
        case "audio": box(x0, z0, x1, z1, 0, h, C, .75); ringV(x1 + E, h * .5, cz, h * .32, 18, C, .95, "x"); ringV(x1 + E, h * .5, cz, h * .12, 10, C, .9, "x");
          th([[x0 + w * .2, z0 + d * .2], [x0 + w * .2, z1 - d * .2], [cx, z0 + d * .15], [cx, z1 - d * .15], [x1 - w * .3, cz]]); break;
        case "seg7": { const dw = (w - .3) / 4, xs = x0 + .2, zs = z0 + .13, hh = d - .26, y = h + E;
          box(x0, z0, x1, z1, 0, h, C, .6);
          for (let dg = 0; dg < 4; dg++) {
            const ax = xs + dg * dw + .12, bx = ax + dw * .58, t = zs + .02, m = zs + hh / 2, b = zs + hh - .02;
            const seg = (P, Q) => line([P[0], y, P[1]], [Q[0], y, Q[1]], C, .85);
            seg([ax, t], [bx, t]); seg([ax, m], [bx, m]); seg([ax, b], [bx, b]);
            seg([ax, t], [ax, m]); seg([bx, t], [bx, m]); seg([ax, m], [ax, b]); seg([bx, m], [bx, b]); dot(bx + .08, y, b, C, .9);
          }
          th(grid(x0 + w * .1, z0 + .08, x1 - w * .1, z0 + .2, 6, 1)); th(grid(x0 + w * .1, z1 - .2, x1 - w * .1, z1 - .08, 6, 1)); break; }
        case "bga": { const s = Math.min(w, d) / 2, sub = .1;
          box(cx - s, cz - s, cx + s, cz + s, 0, sub, C, .7, 0);                               // substrate
          box(cx - s * .86, cz - s * .86, cx + s * .86, cz + s * .86, sub, h, C, .95, 1);      // lid (group 1: lifts when the chip opens)
          for (let k = 0; k < 3; k++) { const q = s * (0.3 + 0.18 * k); line([cx - q, h + E, cz - q], [cx + q, h + E, cz - q], C, .22, 1);
            line([cx + q, h + E, cz - q], [cx + q, h + E, cz + q], C, .22, 1); line([cx + q, h + E, cz + q], [cx - q, h + E, cz + q], C, .22, 1); line([cx - q, h + E, cz + q], [cx - q, h + E, cz - q], C, .22, 1); }
          break; }
        case "btn": box(x0 + w * .1, z0 + d * .1, x1 - w * .1, z1 - d * .1, 0, h * .45, C, .6); cyl(cx, cz, Math.min(w, d) * .24, h * .45, h, C, .85, 0, 18);
          th([[x0 + w * .12, z0 + d * .2], [x1 - w * .12, z0 + d * .2], [x0 + w * .12, z1 - d * .2], [x1 - w * .12, z1 - d * .2]]); break;
        case "leds": for (let i = 0; i < p.n; i++) { const x = lerp(x0, x1, (i + .5) / p.n); box(x - .06, z0, x + .06, z1, 0, h, C, .55); dot(x, h + E, cz, C, 1); } break;
        case "slides": for (let i = 0; i < p.n; i++) { const pitch = w / p.n, x = x0 + (i + .5) * pitch, bw = pitch * .38;
            box(x - bw, z0, x + bw, z1, 0, h * .55, C, .6); box(x - bw * .42, z0 + d * .12, x + bw * .42, z0 + d * .42, h * .55, h, C, .9);
            th(grid(x, z0 + d * .1, x, z1 - d * .15, 1, 5).map(q => [x, q[1]])); } break;
        case "ldr": cyl(cx, cz, w / 2, 0, h, C, .8, 0, 16); for (let k = 0; k < 4; k++) line([cx - w * .28, h + E, cz - d * .24 + k * d * .16], [cx + w * .28, h + E, cz - d * .24 + k * d * .16], C, .7);
          th([[cx - w * .25, cz + d * .45], [cx + w * .25, cz + d * .45]]); break;
        case "to92": { const o = []; for (let a = 0; a <= 10; a++) { const t = Math.PI * a / 10; o.push([cx + w / 2 * Math.cos(t), cz - d / 2 * Math.sin(t) + d * .2]); }
          prism(o, h * .35, h, C, .8); for (const k of [-1, 0, 1]) line([cx + k * w * .3, 0, cz], [cx + k * w * .3, h * .35, cz], C, .6);
          th([[cx - w * .3, cz], [cx, cz], [cx + w * .3, cz]]); break; }
        case "hole": ringH(cx, E, cz, .34, 18, M, .6); cyl(cx, cz, .3, 0, .05, C, .55, 0, 16); cyl(cx, cz, .24, .05, h, C, .8, 0, 14);   // washer 6 mm, head 4.8 mm
          line([cx - .14, h + E, cz], [cx + .14, h + E, cz], C, .8); break;
        // ---- underside (y below -PCB_T)
        case "standoff": hex(cx, cz, .29, YB - h, YB, G, .85, 0, .2); ringH(cx, YB - h - E, cz, .1, 10, G, .9); break;
        case "smdrow": for (let i = 0; i < p.n; i++) { const t = (i + .5) / p.n, x = lerp(x0, x1, t), a = p.vert ? .05 : .08, b = p.vert ? .08 : .05;
            box(x - a, cz - b, x + a, cz + b, YB - h, YB, C, .5); } break;
        case "smdset": for (const [px2, py2, pw, ph] of p.at) { const [a, b, c, e] = WR({ r: BK(px2, py2, pw, ph) });
            box(a, b, c, e, YB - h, YB, C, .55);
            if (p.sot) { const mx = (a + c) / 2; line([a + (c - a) * .2, YB - .02, b], [a + (c - a) * .2, YB - .02, b - .06], C, .6);
              line([c - (c - a) * .2, YB - .02, b], [c - (c - a) * .2, YB - .02, b - .06], C, .6); line([mx, YB - .02, e], [mx, YB - .02, e + .06], C, .6); } } break;
        case "joints": seed = 1; for (const [x, z, big] of joints) { dot(x, YB - E, z, C, big ? 1 : .85); line([x, YB, z], [x, YB - (big ? .1 : h), z], C, .55);
            if (big) ringH(x, YB - E, z, .07, 8, C, .7); } break;
      }
    });
    // shuffle so any prefix is an even subset (used when the dot count is reduced)
    for (let i = pts.length - 1; i > 0; i--) { const j = Math.floor(r() * (i + 1)); const t = pts[i]; pts[i] = pts[j]; pts[j] = t; }
    return { tris: new Float32Array(tris), lines: new Float32Array(lines), pts, joints: joints.length,
             bottom: PARTS.filter(p => p.side === "bottom" && p.draw !== false).map(p => p.id) };
  }

  // ------------------------------------------------------------------ the path on the board: U9 -> U10 -> U1 and back
  const PATH = { U9: [B.usb[0], 0.6, B.usb[1] + 0.4], U10: [B.u10[0], 0.3, B.u10[1]], U1: [B.fpga[0], 0.45, B.fpga[1]] };
  // the one part that is lit at replay time t (null while the chip is open)
  function litPart(t) {
    if (t < T_U10) return "U9";
    if (t < T_FPGA) return "U10";
    if (t < T_BITS + 0.3) return "U1";
    if (t < T_OUT - 0.1) return null;
    if (t < T_BACK + 0.15) return "U1";
    return t < T_BACK2 ? "U10" : "U9";
  }
  // the trail: two legs with their progress 0..1; in: each leg arrives as its part lights; back: the answer's way
  const LEGS_IN = [["U9", "U10", T_U10 - 0.3, T_U10], ["U10", "U1", T_FPGA - 0.3, T_FPGA]];
  const LEGS_BACK = [["U1", "U10", T_BACK, T_BACK + 0.4], ["U10", "U9", T_BACK2, T_BACK2 + 0.4]];
  function pathAt(t, cut) {
    const back = t >= T_BACK, legs = back ? LEGS_BACK : LEGS_IN;
    const prog = legs.map(([, , t0, t1]) => cut ? (t >= t0 ? 1 : 0) : clamp((t - t0) / (t1 - t0), 0, 1));
    return prog[0] <= 0 ? null : { back, legs: legs.map(([a, b], i) => ({ from: a, to: b, s: prog[i] })) };
  }
  // one caption at a time while the board is in view (inside the chip the stage list and the core labels speak)
  function captionAt(t) {
    if (t < T_U10) return "<b>USB port</b> (U9): the pixels arrive from the PC";
    if (t < T_FPGA) return "<b>USB chip</b> (U10): USB to UART";
    if (t < T_ZOOM) return "<b>FPGA</b> (U1): both models run in here";
    if (t < T_OUT - 0.1) return "";
    return "<b>Answer back</b>: FPGA &rarr; USB chip &rarr; USB port";
  }

  // ------------------------------------------------------------------ shaders
  // faces: tinted by a fixed light (both sides lit, as a hologram has no inside); while the board forms, every part rises
  // out of the PCB in its own turn (seed). Outlines use the same rise so they stay on their faces.
  const VS_MESH = `
attribute vec3 aPos; attribute vec3 aNrm; attribute vec4 aCol; attribute float aGrp; attribute float aSeed;
uniform mat4 uVP, uM; uniform float uForm, uOpen, uRed, uFade, uDim, uA;
varying vec4 vCol;
void main() {
  float p = uRed > 0.5 ? uForm : clamp((uForm - aSeed * 0.9) / 1.1, 0.0, 1.0);
  p = p * p * (3.0 - 2.0 * p);
  vec3 lp = aPos; float lid = step(0.5, aGrp);
  if (uRed < 0.5) lp.y *= p;
  lp.y += lid * uOpen * 1.4;
  gl_Position = uVP * uM * vec4(lp, 1.0);
  vec3 n = normalize(mat3(uM) * aNrm);
  float lam = 0.35 + 0.65 * abs(dot(n, normalize(vec3(0.35, 0.9, 0.45))));
  float a = aCol.a * lam * p * uFade * uA * mix(1.0 - uDim * 0.92, 1.0 - uOpen * 0.9, lid);
  vCol = vec4(aCol.rgb, a);
}`;
  const VS_EDGE = `
attribute vec3 aPos; attribute vec4 aCol; attribute float aGrp; attribute float aSeed;
uniform mat4 uVP, uM; uniform float uForm, uOpen, uRed, uFade, uDim, uA;
varying vec4 vCol;
void main() {
  float p = uRed > 0.5 ? uForm : clamp((uForm - aSeed * 0.9) / 1.1, 0.0, 1.0);
  p = p * p * (3.0 - 2.0 * p);
  vec3 lp = aPos; float lid = step(0.5, aGrp);
  if (uRed < 0.5) lp.y *= p;
  lp.y += lid * uOpen * 1.4;
  gl_Position = uVP * uM * vec4(lp, 1.0);
  vCol = vec4(aCol.rgb, aCol.a * p * uFade * uA * mix(1.0 - uDim * 0.92, 1.0 - uOpen * 0.9, lid));
}`;
  // the PCB's dots: they swirl in while the board forms and scatter when the link is lost (uDis)
  const VS_BOARD = `
attribute vec3 aPos; attribute vec4 aCol; attribute vec4 aSeed; attribute float aGrp;
uniform mat4 uVP, uM; uniform float uForm, uDis, uOpen, uPx, uSize, uRed, uFade, uDim;
varying vec4 vCol;
void main() {
  float p = clamp((uForm - aSeed.w * 0.7) / 1.3, 0.0, 1.0);
  p = p * p * (3.0 - 2.0 * p);
  float ang = aSeed.x * 6.2832 + (1.0 - p) * 5.0;
  float r = 1.5 + aSeed.y * 6.5;
  vec3 sw = vec3(cos(ang) * r, 0.2 + aSeed.z * 2.5 + (1.0 - p) * 1.5, sin(ang) * r);
  vec3 lp = aPos;
  float lid = step(0.5, aGrp);
  lp.y += lid * uOpen * 1.4;
  vec3 w = (uM * vec4(lp, 1.0)).xyz;
  w = mix(sw, w, uRed > 0.5 ? 1.0 : p);
  vec3 dir = normalize(vec3(aSeed.x - 0.5, aSeed.y * 0.8 + 0.25, aSeed.z - 0.5));
  w += dir * uDis * (2.0 + 5.0 * aSeed.y) * (1.0 - uRed);
  vec4 c = uVP * vec4(w, 1.0);
  gl_Position = c;
  float a = aCol.a * (uRed > 0.5 ? p : mix(0.35, 1.0, p)) * (1.0 - uDis) * uFade;
  a *= mix(1.0 - uDim * 0.92, 1.0 - uOpen * 0.9, lid);
  vCol = vec4(aCol.rgb, a);
  gl_PointSize = max(1.0, uSize * uPx / c.w);
}`;
  const FS_DOT = `
precision mediump float; varying vec4 vCol;
void main() { vec2 q = gl_PointCoord - 0.5; float d = dot(q, q) * 4.0; if (d > 1.0) discard; float g = 1.0 - d;
  gl_FragColor = vec4(vCol.rgb, vCol.a * g * g); }`;
  const VS_LINE = `
attribute vec3 aPos; attribute vec4 aCol;
uniform mat4 uVP, uM; uniform float uA;
varying vec4 vCol;
void main() { gl_Position = uVP * uM * vec4(aPos, 1.0); vCol = vec4(aCol.rgb, aCol.a * uA); }`;
  const FS_FLAT = `precision mediump float; varying vec4 vCol; void main() { gl_FragColor = vCol; }`;
  // generic dots (projector, scan ring, trail, pixel panel, cores): aInfo drives per-kind behaviour
  const VS_PTS = `
attribute vec3 aPos; attribute vec4 aCol; attribute vec2 aInfo;
uniform mat4 uVP, uM; uniform float uPx, uSize, uA, uMode, uT, uProg, uC1, uFc, uDone;
varying vec4 vCol;
void main() {
  vec4 c = uVP * uM * vec4(aPos, 1.0);
  gl_Position = c;
  float a = aCol.a * uA;
  vec3 col = aCol.rgb;
  if (uMode > 0.5 && uMode < 1.5) {            // pixel panel: x = ink 0..1, y = launch time of its first bit
    float gone = smoothstep(0.0, 0.18, uT - aInfo.y);
    a *= (0.10 + 0.9 * aInfo.x) * (1.0 - gone);
  } else if (uMode > 1.5) {                     // core panel: x = sweep order 0..1, y = 1 kept weight / 0 skipped
    float kept = aInfo.y;
    float done = step(aInfo.x, uProg);
    float edge = 1.0 - smoothstep(0.0, 0.035, abs(uProg - aInfo.x));
    float wave = 0.5 + 0.5 * sin(aInfo.x * 40.0 - uT * 9.0);
    float base = mix(0.06, 0.30, kept);
    float lit = kept * (0.35 + 0.65 * done + 0.8 * edge * step(uProg, 0.999));
    a *= max(base + uC1 * 0.45 * wave, lit) * mix(1.0, 0.55, uFc) + uDone * kept * 0.2;
    col = mix(col, vec3(1.0), 0.45 * edge * kept);
  }
  vCol = vec4(col, a);
  gl_PointSize = max(1.0, uSize * uPx / c.w);
}`;
  const FS_SQ = `
precision mediump float; varying vec4 vCol;
void main() { vec2 q = abs(gl_PointCoord - 0.5); float d = max(q.x, q.y); if (d > 0.42) discard;
  gl_FragColor = vec4(vCol.rgb, vCol.a); }`;
  // pixel data bits: 0 and 1 glyphs flying on curved paths into the USB port
  const VS_BITS = `
attribute vec3 aFrom; attribute vec3 aCtrl; attribute vec2 aInfo;
uniform mat4 uVP; uniform vec3 uTo; uniform float uT, uFly, uPx, uSize, uRed, uA;
varying float vBit; varying float vA;
void main() {
  float s = (uT - aInfo.x) / uFly;
  vec3 p = aFrom; float a = 0.0, sz = 1.0;
  if (uRed > 0.5) { a = smoothstep(0.0, 0.25, uT) * (1.0 - smoothstep(0.7, 1.0, uT)); }
  else if (s >= 0.0 && s <= 1.0) {
    float u = s * s * (3.0 - 2.0 * s);
    vec3 to = uTo;
    p = mix(mix(aFrom, aCtrl, u), mix(aCtrl, to, u), u);
    a = smoothstep(0.0, 0.08, s) * (1.0 - smoothstep(0.82, 1.0, s));
    sz = mix(1.0, 0.45, s);
  }
  vec4 c = uVP * vec4(p, 1.0);
  gl_Position = c;
  vBit = aInfo.y; vA = a * uA;
  gl_PointSize = (a > 0.0) ? max(2.0, uSize * sz * uPx / c.w) : 0.0;
}`;
  const FS_BITS = `
precision mediump float; uniform sampler2D uTex; varying float vBit; varying float vA;
void main() { vec2 uv = vec2((gl_PointCoord.x + vBit) * 0.5, gl_PointCoord.y);
  float g = texture2D(uTex, uv).a;
  vec3 c = mix(vec3(0.55, 0.85, 0.74), vec3(1.0, 0.97, 0.88), vBit);
  gl_FragColor = vec4(c, g * vA * mix(0.55, 1.0, vBit)); }`;
  const VS_CONE = `
attribute vec3 aPos; attribute float aA; uniform mat4 uVP; uniform float uA; varying float vA;
void main() { gl_Position = uVP * vec4(aPos, 1.0); vA = aA * uA; }`;
  const FS_CONE = `precision mediump float; varying float vA; void main() { gl_FragColor = vec4(0.55, 0.85, 0.74, vA); }`;

  function program(gl, vs, fs) {
    const mk = (t, s) => { const sh = gl.createShader(t); gl.shaderSource(sh, s); gl.compileShader(sh);
      if (!gl.getShaderParameter(sh, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(sh)); return sh; };
    const p = gl.createProgram(); gl.attachShader(p, mk(gl.VERTEX_SHADER, vs)); gl.attachShader(p, mk(gl.FRAGMENT_SHADER, fs));
    gl.linkProgram(p); if (!gl.getProgramParameter(p, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(p));
    const u = {}, a = {};
    for (let i = 0, n = gl.getProgramParameter(p, gl.ACTIVE_UNIFORMS); i < n; i++) { const k = gl.getActiveUniform(p, i).name; u[k] = gl.getUniformLocation(p, k); }
    for (let i = 0, n = gl.getProgramParameter(p, gl.ACTIVE_ATTRIBUTES); i < n; i++) { const k = gl.getActiveAttrib(p, i).name; a[k] = gl.getAttribLocation(p, k); }
    return { p, u, a };
  }
  // one float buffer for all attributes + their layout [[name, size], ...]
  function vbuf(gl, data, layout, usage) {
    const b = gl.createBuffer(); gl.bindBuffer(gl.ARRAY_BUFFER, b); gl.bufferData(gl.ARRAY_BUFFER, data, usage || gl.STATIC_DRAW);
    const stride = layout.reduce((s, l) => s + l[1], 0);
    return { b, layout, stride, n: data.length / stride, data };
  }
  function bind(gl, prog, vb) {
    gl.bindBuffer(gl.ARRAY_BUFFER, vb.b);
    let off = 0;
    for (let i = 0; i < 8; i++) gl.disableVertexAttribArray(i);
    for (const [name, size] of vb.layout) {
      const loc = prog.a[name];
      if (loc !== undefined && loc >= 0) { gl.enableVertexAttribArray(loc); gl.vertexAttribPointer(loc, size, gl.FLOAT, false, vb.stride * 4, off * 4); }
      off += size;
    }
  }
  const refill = (gl, vb) => { gl.bindBuffer(gl.ARRAY_BUFFER, vb.b); gl.bufferSubData(gl.ARRAY_BUFFER, 0, vb.data); };

  // ------------------------------------------------------------------ hologram
  function create(container, opts = {}) {
    const reduce = !!opts.reduce;
    const freeze = (typeof opts.freezeT === "number") ? opts.freezeT : null;
    const el = (tag, cls, html) => { const e = document.createElement(tag); if (cls) e.className = cls; if (html != null) e.innerHTML = html; container.appendChild(e); return e; };
    const canvas = el("canvas", "holo-gl");
    const keys = opts.keys !== false;
    // the canvas takes the drag and the arrow keys
    canvas.tabIndex = 0;
    canvas.setAttribute("role", "application");
    canvas.setAttribute("aria-roledescription", "3D view");
    canvas.setAttribute("aria-label", "Hologram of the EDGE Artix 7 board. Drag, or use the arrow keys, to turn it. Home resets the view.");
    const ui = {
      stages: el("ol", "holo-stages", ["conv1", "pool", "conv2", "pool", "fc"].map(s =>
        `<li><span class="sd" title="dense core"></span><span class="ss" title="2:4 core"></span>${s}</li>`).join("")),
      legend: el("p", "holo-legend", `<span class="sd"></span>dense core <span class="ss"></span>2:4 core`),
      lblD: el("div", "holo-core d", `<b>Dense core</b><span></span><i><em></em></i>`),
      lblS: el("div", "holo-core s", `<b>2:4 core</b><span></span><i><em></em></i>`),
      bits: el("div", "holo-bits", "pixel data: 784 bytes over USB"),
      cap: el("div", "holo-cap", ""),
      res: el("div", "holo-result", ""),
      rep: el("div", "holo-rep", "Replay"),
      view: el("button", "holo-view", "Reset view"),
      note: el("p", "holo-note", NOTE0),
      msg: el("div", "holo-msg", ""),
      fps: el("div", "holo-fps", "")
    };
    ui.view.type = "button"; ui.view.title = "Drag the board, or use the arrow keys, to turn it";
    ui.stageLis = ui.stages.querySelectorAll("li");
    const listeners = {};
    const emit = (k, v) => (listeners[k] || []).forEach(f => f(v));
    const show = (e, on) => { const v = on ? "1" : "0"; if (e.dataset.on !== v) { e.dataset.on = v; } };
    const setText = (e, s) => { if (e._t !== s) { e._t = s; e.textContent = s; } };
    const setHTML = (e, s) => { if (e._h !== s) { e._h = s; e.innerHTML = s; } };
    const esc = (s) => String(s).replace(/[&<>"]/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]));

    // transparent canvas: the page background (colour and diagonal pattern) shows through, no seam; the edges fade out in CSS
    let gl = null;
    try { gl = canvas.getContext("webgl", { antialias: true, alpha: true, premultipliedAlpha: true, preserveDrawingBuffer: false, depth: true }); } catch (e) { gl = null; }
    if (!gl) {
      setHTML(ui.msg, `<b>WebGL is not available in this browser.</b><br>The hologram needs WebGL. Try Chrome, Edge or Brave with hardware acceleration on.`);
      show(ui.msg, true); ui.msg.classList.add("err");
      const noop = () => false;
      return { ok: false, connect: noop, disconnect: noop, send: noop, result: noop, fail: noop, skip: noop, replay: noop, clearResult: noop, pause: noop,
               view: () => null, setView: noop, resetView: noop,
               destroy() { container.innerHTML = ""; }, on(k, f) { (listeners[k] = listeners[k] || []).push(f); }, state: () => "nogl" };
    }

    // ---------- geometry
    const P = {
      board: program(gl, VS_BOARD, FS_DOT), line: program(gl, VS_LINE, FS_FLAT), pts: program(gl, VS_PTS, FS_DOT),
      sq: program(gl, VS_PTS, FS_SQ), bits: program(gl, VS_BITS, FS_BITS), cone: program(gl, VS_CONE, FS_CONE),
      mesh: program(gl, VS_MESH, FS_FLAT), edge: program(gl, VS_EDGE, FS_FLAT)
    };
    const bd = buildBoard(), r = rng(11);
    const bData = new Float32Array(bd.pts.length * 12);
    bd.pts.forEach((p, i) => { bData.set([p[0], p[1], p[2], p[3], p[4], p[5], p[6], r(), r(), r(), r(), p[7]], i * 12); });
    const boardVB = vbuf(gl, bData, [["aPos", 3], ["aCol", 4], ["aSeed", 4], ["aGrp", 1]]);
    const triVB = vbuf(gl, bd.tris, [["aPos", 3], ["aNrm", 3], ["aCol", 4], ["aGrp", 1], ["aSeed", 1]]);
    const edgeVB = vbuf(gl, bd.lines, [["aPos", 3], ["aCol", 4], ["aGrp", 1], ["aSeed", 1]]);
    const PTS = [["aPos", 3], ["aCol", 4], ["aInfo", 2]], LINE = [["aPos", 3], ["aCol", 4]];

    // projector: concentric rings on the floor + bright rim; scan ring (unit circle, scaled per frame)
    const pj = [], PJR = 5.35 * PJ;
    for (let rad = 0.45 * PJ; rad <= 5.0 * PJ; rad += 0.38 * PJ) { const n = Math.round(rad * 34);
      for (let k = 0; k < n; k++) { const t = k / n * 6.2832; pj.push(rad * Math.cos(t), 0, rad * Math.sin(t), ...COL.mint, rad > 4.6 * PJ ? .9 : .28, 0, 0); } }
    for (let k = 0; k < 320; k++) { const t = k / 320 * 6.2832; pj.push(PJR * Math.cos(t), 0.02, PJR * Math.sin(t), ...COL.mint, 1, 0, 0); }
    const projVB = vbuf(gl, new Float32Array(pj), PTS);
    const sr = [];
    for (let k = 0; k < 240; k++) { const t = k / 240 * 6.2832; sr.push(Math.cos(t), 0, Math.sin(t), ...COL.mint, 0.9, 0, 0); }
    const scanVB = vbuf(gl, new Float32Array(sr), PTS);
    // light cones: triangle strips from the projector up and out, fading
    const cn = [], cn2 = [], N = 64, hy = BOARD_Y / 5.0;
    for (let k = 0; k <= N; k++) { const t = k / N * 6.2832, c = Math.cos(t) * PJ, s = Math.sin(t) * PJ;
      cn.push(5.2 * c, 0.02, 5.2 * s, 0.11, 8.6 * c, 9.5 * hy, 8.6 * s, 0);
      cn2.push(2.4 * c, 0.02, 2.4 * s, 0.07, 5.0 * c, 6.5 * hy, 5.0 * s, 0); }
    const coneVB = vbuf(gl, new Float32Array(cn), [["aPos", 3], ["aA", 1]]);
    const cone2VB = vbuf(gl, new Float32Array(cn2), [["aPos", 3], ["aA", 1]]);

    // two cores: 16 rows (conv2 output channels) x 72 weights ([in][kh][kw], groups of 4 = the 2:4 groups)
    const model = root.GK_MODEL;
    const w2 = model && model.s24 && model.s24.conv2 && model.s24.conv2.w;
    const coreVB = {};
    const CW = 2.75, CH = CW * 16 / 72 * 1.9;              // panel size in world units (rows spaced wider than columns)
    for (const k of ["d", "s"]) {
      const c = k === "d" ? COL.blueHi : COL.goldHi, a = [];
      for (let o = 0; o < 16; o++) for (let i = 0; i < 72; i++) {
        const idx = o * 72 + i;
        const kept = k === "d" ? 1 : (w2 ? (w2[idx] !== 0 ? 1 : 0) : 1);
        const x = -CW / 2 + (i + .5 + Math.floor(i / 4) * 0.35) * CW / (72 + 17 * 0.35), y = CH / 2 - (o + .5) * CH / 16;
        a.push(x, y, 0, ...c, 1, (o * 72 + i) / 1152, kept);
      }
      coreVB[k] = vbuf(gl, new Float32Array(a), PTS);
    }
    // conv1 on the dense core: the 72 real conv1 weights (8 filters x 3x3) of the model being processed, drawn as
    // eight 3x3 kernels (4 x 2) in the same panel; brightness = |weight| / largest |weight|. Dense model first, then 2:4.
    const c1VB = {}, C1S = Math.min(CW / (12 + 3 * 0.8), CH / 7);
    for (const k of ["dense", "s24"]) {
      const w1 = model && model[k] && model[k].conv1 && model[k].conv1.w;
      if (!w1 || w1.length !== 72) continue;
      const mx = Math.max(1, ...w1.map(Math.abs)), a = [];
      for (let f = 0; f < 8; f++) for (let j = 0; j < 9; j++) {
        const kx = f % 4, ky = (f / 4) | 0, cx = kx * 3.8 + (j % 3), cy = ky * 3.8 + ((j / 3) | 0);
        const x = -CW / 2 + (cx + .5) * C1S + (CW - (12 + 3 * 0.8) * C1S) / 2, y = CH / 2 - (cy + .5) * C1S;
        a.push(x, y, 0, ...COL.blueHi, 0.25 + 0.75 * Math.abs(w1[f * 9 + j]) / mx, (f * 9 + j) / 72, 1);
      }
      c1VB[k] = vbuf(gl, new Float32Array(a), PTS);
    }
    let resH = 0;                                            // last height of the answer card (the camera makes room for it)
    const T_C1M = (T_ZOOM + T_C1) / 2;                       // conv1 of the dense model, then of the 2:4 model
    const coreFrame = (() => { const a = [], c = COL.mint, x = CW / 2 + .12, y = CH / 2 + .12, al = .5;
      const L = (p, q) => a.push(...p, ...c, al, ...q, ...c, al);
      L([-x, -y, 0], [x, -y, 0]); L([x, -y, 0], [x, y, 0]); L([x, y, 0], [-x, y, 0]); L([-x, y, 0], [-x, -y, 0]);
      return vbuf(gl, new Float32Array(a), LINE); })();

    // pixel panel (28 x 28), bits (6,272), the lit part's frame and the trail: buffers allocated once, refilled
    const NTRAIL = 96, NHEAD = 14;
    const panelVB = vbuf(gl, new Float32Array(784 * 9), PTS, gl.DYNAMIC_DRAW), panelData = panelVB.data;
    const bitVB = vbuf(gl, new Float32Array(6272 * 8), [["aFrom", 3], ["aCtrl", 3], ["aInfo", 2]], gl.DYNAMIC_DRAW), bitData = bitVB.data;
    const hlVB = vbuf(gl, new Float32Array(12 * 2 * 7), LINE, gl.DYNAMIC_DRAW);
    const trailVB = vbuf(gl, new Float32Array((NTRAIL + NHEAD) * 9), PTS, gl.DYNAMIC_DRAW);
    // glyph atlas: "0" | "1"
    const tex = gl.createTexture();
    function atlas() {
      const c = document.createElement("canvas"); c.width = 128; c.height = 64; const x = c.getContext("2d");
      x.fillStyle = "#fff"; x.textAlign = "center"; x.textBaseline = "middle"; x.font = '800 56px "Shoulders", "Arial Narrow", monospace';
      x.fillText("0", 32, 34); x.fillText("1", 96, 34);
      gl.bindTexture(gl.TEXTURE_2D, tex); gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, true);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, c);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
    }
    atlas();
    if (document.fonts && document.fonts.load) document.fonts.load('800 56px "Shoulders"').then(() => { if (!dead) atlas(); }, () => {});

    // ---------- scene layout (world units)
    // the idle view: seen from 20 degrees above, looking at the board's centre P0 (the fixed point it turns about); the camera
    // moves only nearer or farther, so the turned board and the projector circle always fit the box
    const CAM_DIR = (() => { const v = [0, 0.364, 1], l = Math.hypot(...v); return v.map(x => x / l); })();
    const CAM_UP = [0, CAM_DIR[2], -CAM_DIR[1]];
    const P0 = [0, BOARD_Y, 0], PIVOT_L = [0, -PCB_T / 2, 0];           // world centre; the same point in board coordinates (mid-PCB)
    const FIT_L = []; for (const x of [-6.75, 6.75]) for (const z of [-5.95, 5.15]) for (const y of [-0.85, 1.35]) FIT_L.push([x, y, z]);
    const FIT_W = []; for (let k = 0; k < 16; k++) { const t = k / 16 * 6.2832; FIT_W.push([PJR * 1.02 * Math.cos(t), 0.02, PJR * 1.02 * Math.sin(t)]); }
    const FPGA_W = [B.fpga[0], BOARD_Y + 0.34, B.fpga[1]];
    const CORE_Y = FPGA_W[1] + 1.55;
    const CORE_D = [FPGA_W[0] - CW / 2 - 0.3, CORE_Y, FPGA_W[2] + 0.9], CORE_S = [FPGA_W[0] + CW / 2 + 0.3, CORE_Y, FPGA_W[2] + 0.9];
    const CAM1 = { eye: [FPGA_W[0], CORE_Y + 1.8, FPGA_W[2] + 12.0], at: [FPGA_W[0], CORE_Y - 0.25, FPGA_W[2]] };
    const PANEL_C = [B.usb[0] + 2.5, BOARD_Y + 3.4, B.usb[1] + 2.6], PANEL_S = 3.0 / 28;     // the drawing, floating in front of the USB port
    const USB_L = [B.usb[0], 1.1, B.usb[1] - 0.2];                      // the port's opening, board-local
    const USB_W = [USB_L[0], BOARD_Y + USB_L[1], USB_L[2]];             // the same with the board in its front view

    // ---------- state
    let dbgZoom = 0;
    let state = "off";            // off | forming | idle | upload | result | failed | lost
    let tForm0 = -1e9, tDis0 = -1e9, lastNow = performance.now();
    // the view: yaw spins the board about its vertical axis, tilt turns it about the screen's horizontal axis, both through its
    // centre. holdFrom: the last touch (or the end of a replay); spinV: the spin's speed now (rad/s, eases up to SPIN)
    const VIEW0 = { yaw: opts.freezeAngle != null ? opts.freezeAngle : -0.35, tilt: opts.freezeTilt || 0 };
    const view = { yaw: VIEW0.yaw, tilt: VIEW0.tilt, touched: false, dist: 0, room: 0 };
    const SPIN = 0.13, SPIN_HOLD = 2000, SPIN_RAMP = 1.2;
    let holdFrom = -1e9, spinV = 0;
    const touch = () => { view.touched = true; holdFrom = performance.now(); spinV = 0; if (up) up.own = true; };
    let up = null;                // current upload
    let level = 0, fpsOn = false, fpsHist = [], lowFor = 0;
    const LEVELS = [1, 0.6, 0.35];
    const setState = (s) => { state = s; container.dataset.state = s; emit("state", s); };

    function fillUpload(pix) {
      // pixel panel: one square per pixel; launch time of its first bit
      for (let p = 0; p < 784; p++) {
        const x = p % 28, y = (p / 28) | 0, v = pix[p] / 255;
        const t0 = (p * 8) / 6272 * LAUNCH;
        panelData.set([PANEL_C[0] + (x - 13.5) * PANEL_S, PANEL_C[1] + (13.5 - y) * PANEL_S, PANEL_C[2],
                       ...COL.silk, 1, v, t0], p * 9);
      }
      refill(gl, panelVB);
      // bits: pixel p, bit b (MSB first) = (pix[p] >> (7 - b)) & 1, launched in transmission order
      const rr = rng(5);
      for (let p = 0; p < 784; p++) {
        const x = p % 28, y = (p / 28) | 0;
        for (let b = 0; b < 8; b++) {
          const i = p * 8 + b, bit = (pix[p] >> (7 - b)) & 1;
          const fx = PANEL_C[0] + (x - 13.5) * PANEL_S + (rr() - .5) * PANEL_S, fy = PANEL_C[1] + (13.5 - y) * PANEL_S + (rr() - .5) * PANEL_S;
          const fz = PANEL_C[2] + (rr() - .5) * 0.2;
          const lane = (i % 5) - 2;                                   // five curved streams
          const cx = lerp(fx, USB_W[0], 0.5) + lane * 0.4 + (rr() - .5) * 0.4;
          const cy = lerp(fy, USB_W[1], 0.3) + (rr() - .5) * 0.5;
          const cz = lerp(fz, USB_W[2], 0.5) + 1.2 + lane * 0.35;
          bitData.set([fx, fy, fz, cx, cy, cz, i / 6272 * LAUNCH, bit], i * 8);
        }
      }
      refill(gl, bitVB);
    }

    // ---------- API
    const api = {
      ok: true,
      on(k, f) { (listeners[k] = listeners[k] || []).push(f); },
      state: () => state,
      connect(o = {}) {
        if (state !== "off" && state !== "lost") return false;
        tForm0 = o.instant ? -1e9 : performance.now(); tDis0 = -1e9; up = null;
        if (!view.touched) { view.yaw = o.angle != null ? o.angle : VIEW0.yaw; view.tilt = VIEW0.tilt; }
        show(ui.msg, false); ui.msg.classList.remove("err"); setState(o.instant ? "idle" : "forming");
        return true;
      },
      disconnect() {
        if (state === "off") return false;
        tDis0 = performance.now(); up = null; setState("lost");
        setHTML(ui.msg, "<b>Connection lost.</b><br>The USB link dropped."); ui.msg.classList.add("err"); show(ui.msg, true);
        return true;
      },
      send(pix) {
        if (state !== "idle" && state !== "result" && state !== "failed") return false;
        if (!pix || pix.length !== 784) return false;
        fillUpload(pix);
        // the board turns from wherever it is to the front view in the first 0.6 s (unless the user turns it meanwhile)
        setHTML(ui.res, "");                              // no answer of the last drawing stays in the page during a new replay
        up = { t0: performance.now(), shift: 0, pix, data: null, again: false, skip: false, holdT: null, failT: null,
               v0: { yaw: wrap(view.yaw), tilt: wrap(view.tilt) }, own: false, front: false, tFail0: 0, endS: T_END_S };
        setText(ui.note, NOTE0);
        show(ui.msg, false); ui.msg.classList.remove("err");
        setState("upload");
        return true;
      },
      result(data) {
        if (!up || state !== "upload" || up.failT !== null) return false;
        up.data = data; up.endS = endS(data.cyclesDense, data.cyclesSparse);
        if (data.cyclesDense > 0 && data.cyclesSparse > 0)
          setText(ui.note, `${NOTE0} On the FPGA: ${(data.cyclesDense / 1e5).toFixed(2)} ms dense, ${(data.cyclesSparse / 1e5).toFixed(2)} ms 2:4 (both sharing the board).`);
        return true;
      },
      fail(message) {
        if (!up || state !== "upload") return false;
        up.failT = upTime(performance.now()); up.tFail0 = performance.now();
        setHTML(ui.msg, `<b>No answer.</b><br>${esc(message || "The board did not reply.")}`); ui.msg.classList.add("err"); show(ui.msg, true);
        setState("failed");
        return true;
      },
      skip() { if (state !== "upload" || !up) return false; up.skip = true; return true; },
      // the finished upload once more, with its own pixels and reply; this file never talks to a board, so nothing is sent
      replay() {
        if (state !== "result" || !up || !up.data) return false;
        const { pix, data } = up;
        if (!api.send(pix)) return false;
        up.again = true;
        return api.result(data);
      },
      clearResult() { if (state === "result" || state === "failed") { up = null; show(ui.msg, false); setState("idle"); } },
      // stop drawing while hidden (another page, another tab, or the reveal covers it); the replay clock keeps running
      pause(on) { paused = !!on; if (!paused && !raf && !dead) { lastNow = performance.now(); raf = requestAnimationFrame(frame); } },
      // angles, the board's centre on the screen (CSS px), the lit part, and facing: the top face's normal toward the camera (< 0: underside)
      view() {
        const M = modelM(), c = M4.xf(M, PIVOT_L), toCam = lastEye ? [lastEye[0] - c[0], lastEye[1] - c[1], lastEye[2] - c[2]] : CAM_DIR, l = Math.hypot(...toCam);
        return { yaw: view.yaw, tilt: view.tilt, touched: view.touched, screen: VP ? proj(c) : null, box: [W, H],
                 facing: (M[4] * toCam[0] + M[5] * toCam[1] + M[6] * toCam[2]) / l };
      },
      setView(yaw, tilt) { view.yaw = +yaw || 0; view.tilt = +tilt || 0; touch(); return true; },
      resetView() { view.yaw = VIEW0.yaw; view.tilt = VIEW0.tilt; touch(); return true; },
      destroy() {
        dead = true; if (raf) cancelAnimationFrame(raf); raf = 0;
        removeEventListener("keydown", onKey); document.removeEventListener("visibilitychange", onVis);
        const lose = gl.getExtension("WEBGL_lose_context"); if (lose) lose.loseContext();
        container.innerHTML = ""; listeners.state = []; listeners.done = [];
      }
    };
    let paused = false, dead = false;

    // upload clock: real time since send, shifted while holding for the reply; frozen for screenshots
    function upTime(now) {
      if (!up) return 0;
      if (up.failT !== null) return up.failT;                       // stopped by fail()
      if (freeze !== null) return freeze;
      return (now - up.t0) / 1000 - up.shift;
    }

    // ---------- render loop
    let W = 0, H = 0, dpr = 1;
    function resize() {
      dpr = Math.min(root.devicePixelRatio || 1, 2);
      const r = canvas.getBoundingClientRect(); const w = Math.max(1, Math.round(r.width * dpr)), h = Math.max(1, Math.round(r.height * dpr));
      if (w !== canvas.width || h !== canvas.height) { canvas.width = w; canvas.height = h; }
      W = r.width; H = r.height;
    }
    const FOV = 38 * Math.PI / 180;
    let VP = null, lastEye = null;
    function proj(p) { const x = VP[0] * p[0] + VP[4] * p[1] + VP[8] * p[2] + VP[12], y = VP[1] * p[0] + VP[5] * p[1] + VP[9] * p[2] + VP[13],
      w = VP[3] * p[0] + VP[7] * p[1] + VP[11] * p[2] + VP[15]; return [(x / w * .5 + .5) * W, (1 - (y / w * .5 + .5)) * H]; }
    const place = (e, xy, dx = 0, dy = 0) => { e.style.transform = `translate(${Math.round(xy[0] + dx)}px, ${Math.round(xy[1] + dy)}px)`; };
    // board -> world: the pivot (mid-PCB) goes to P0 whatever the angles, so the board turns about its own centre
    function modelM() {
      return M4.mul(M4.tr(P0[0], P0[1], P0[2]), M4.mul(M4.rx(view.tilt), M4.mul(M4.ry(view.yaw, 0, 0, 0), M4.tr(-PIVOT_L[0], -PIVOT_L[1], -PIVOT_L[2]))));
    }
    // the camera distance that keeps the turned board and the projector circle inside the box, with the board's centre at
    // `shift` above the box's middle; margins mt (top), mb (bottom) in -1..1 units of the box height
    function fitDist(M, aspect, tf, mt, mb, shift) {
      const tH = tf * aspect, mx = 0.05;
      let D = 6;
      const need = (x, y, z) => {
        const yu = y * CAM_UP[1] + z * CAM_UP[2], zd = y * CAM_DIR[1] + z * CAM_DIR[2];
        D = Math.max(D, zd + Math.abs(x) / (tH * (1 - mx)));
        D = Math.max(D, yu > 0 ? zd + yu / (tf * Math.max(0.1, 1 - mt - shift)) : zd - yu / (tf * Math.max(0.1, 1 - mb + shift)));
      };
      for (const p of FIT_L) { const w = M4.xf(M, p); need(w[0] - P0[0], w[1] - P0[1], w[2] - P0[2]); }
      for (const w of FIT_W) need(w[0] - P0[0], w[1] - P0[1], w[2] - P0[2]);
      return D;
    }

    // drag (mouse, pen, touch) and the arrow keys turn the board; a press that does not move is a click (Skip).
    // touch-action: pan-y (css/holo.css) keeps a vertical swipe for scrolling the page on a phone
    const RAD_PX = 0.01, KEY_STEP = 15 * Math.PI / 180;
    let drag = null;
    canvas.addEventListener("pointerdown", (e) => {
      if (e.button !== 0) return;
      drag = { id: e.pointerId, x: e.clientX, y: e.clientY, x0: e.clientX, y0: e.clientY, moved: false };
      try { canvas.setPointerCapture(e.pointerId); } catch (er) {}
    });
    canvas.addEventListener("pointermove", (e) => {
      if (!drag || e.pointerId !== drag.id) return;
      const dx = e.clientX - drag.x, dy = e.clientY - drag.y; drag.x = e.clientX; drag.y = e.clientY;
      if (!drag.moved && Math.hypot(e.clientX - drag.x0, e.clientY - drag.y0) < 4) return;
      drag.moved = true;
      view.yaw = wrap(view.yaw + dx * RAD_PX); view.tilt = wrap(view.tilt + dy * RAD_PX);
      canvas.classList.add("drag"); touch();
    });
    const endDrag = (e, click) => { if (!drag || e.pointerId !== drag.id) return; const was = drag.moved; drag = null; canvas.classList.remove("drag");
      if (was) { holdFrom = performance.now(); spinV = 0; } else if (click) api.skip(); };
    canvas.addEventListener("pointerup", (e) => endDrag(e, true));
    canvas.addEventListener("pointercancel", (e) => endDrag(e, false));
    canvas.addEventListener("keydown", (e) => {
      const k = e.key; let used = true;
      if (k === "ArrowLeft") view.yaw = wrap(view.yaw - KEY_STEP); else if (k === "ArrowRight") view.yaw = wrap(view.yaw + KEY_STEP);
      else if (k === "ArrowUp") view.tilt = wrap(view.tilt - KEY_STEP); else if (k === "ArrowDown") view.tilt = wrap(view.tilt + KEY_STEP);
      else if (k === "Home") { view.yaw = VIEW0.yaw; view.tilt = VIEW0.tilt; } else used = false;
      if (used) { e.preventDefault(); touch(); }
    });
    ui.view.addEventListener("click", () => api.resetView());
    ui.view.addEventListener("keydown", (e) => { if (e.key === "Enter") e.stopPropagation(); });   // on the Demo page Enter means OK

    function frame(now) {
      const dt = Math.max(0, Math.min(0.1, (now - lastNow) / 1000)); lastNow = now;
      resize();
      gl.viewport(0, 0, canvas.width, canvas.height);
      if (paused || dead || document.hidden) { raf = 0; return; }       // nothing drawn while hidden; pause(false) or visibility restarts
      gl.clearColor(0, 0, 0, 0); gl.depthMask(true); gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
      // additive light on a transparent canvas: colour adds up, alpha accumulates (premultiplied output)
      gl.enable(gl.BLEND); gl.blendFuncSeparate(gl.SRC_ALPHA, gl.ONE, gl.ONE, gl.ONE_MINUS_SRC_ALPHA); gl.disable(gl.DEPTH_TEST);
      const gt = freeze !== null ? 3.0 : now / 1000;

      // ----- upload timeline
      let t = 0, zoom = 0, open = 0, coreA = 0, bitsA = 0, panelA = 0, resA = 0, ff = 1, room = 0;
      if (up) {
        t = upTime(now);
        if (state === "upload") {
          if (up.skip) {                                  // skip: to the end once the reply is in
            if (up.data) { up.shift = (now - up.t0) / 1000 - T_ALL; t = T_ALL; }
            else { if (up.holdT === null) up.holdT = Math.min(t, T_END_D);       // hold here until the reply
                   if (freeze === null) up.shift += t - up.holdT; t = up.holdT; }
          }
          if (t >= T_END_D && !up.data) {                  // hold at 5.3 s until the reply
            if (freeze === null) { up.shift += t - T_END_D; } t = T_END_D;
          }
          if (t >= T_ALL && freeze === null) { t = T_ALL; finishUpload(); }
        } else if (state === "failed") t = up.failT;
        else if (state === "result") t = T_ALL;
      }
      // a listener may have cleared the upload or torn the hologram down in finishUpload()
      if (dead) { raf = 0; return; }
      if (up) {
        ff = state === "failed" ? 1 - clamp((now - up.tFail0) / 400, 0, 1) : 1;
        if (reduce) { zoom = (t >= T_BITS + .4 && t < T_END_D + .3) ? 1 : 0; }
        else zoom = ease((t - T_BITS) / (T_ZOOM - T_BITS)) * (1 - ease((t - T_END_D) / (T_OUT - T_END_D)));
        zoom *= ff;
        open = reduce ? zoom : sm(T_BITS + 0.25, T_ZOOM, t) * (1 - sm(T_END_D + 0.1, T_OUT, t)) * ff;
        coreA = reduce ? zoom : sm(T_BITS + 0.35, T_ZOOM, t) * (1 - sm(T_END_D, T_END_D + 0.3, t)) * ff;
        bitsA = ff; panelA = (1 - sm(0.7, 0.95, t)) * ff;
        resA = state === "failed" || !up.data ? 0 : sm(T_OUT - 0.1, T_OUT + 0.5, t);
        room = state === "failed" || !up.data ? 0 : sm(T_END_D, T_OUT, t);
        if (!up.own && state === "upload") { const k = reduce ? 1 : ease(Math.min(1, t / 0.6)); view.yaw = up.v0.yaw * (1 - k); view.tilt = up.v0.tilt * (1 - k); }
        else if (!up.own && state === "result" && !up.front) { up.front = true; view.yaw = 0; view.tilt = 0; holdFrom = now; spinV = 0; }
      }
      // the slow spin: not during a replay or a drag, not within SPIN_HOLD of a touch; the speed eases up, so nothing jumps
      const spinOn = (state === "idle" || state === "forming" || state === "result") && !reduce && freeze === null && opts.freezeAngle == null && !drag && now - holdFrom >= SPIN_HOLD;
      spinV = spinOn ? Math.min(SPIN, spinV + SPIN * dt / SPIN_RAMP) : 0;
      if (spinV > 0) view.yaw = wrap(view.yaw + spinV * dt);
      // reduced motion: cut between views, with a short fade around the cut
      let cutFade = 1;
      if (reduce && up) { const d = Math.min(Math.abs(t - (T_BITS + .4)), Math.abs(t - (T_END_D + .3))); cutFade = sm(0, 0.25, d); }

      dbgZoom = zoom;
      const aspect = W / Math.max(1, H), tf = Math.tan(FOV / 2), M = modelM();
      // ----- camera. Idle: the board's centre stays on one screen point, the distance follows the turned board so it fits.
      // `room` (0..1) makes place for the answer card above the board, so the way back U1 -> U10 -> U9 stays in view.
      const still = reduce || freeze !== null || !view.dist;
      if (room > 0 && up && up.data) { if (!up.resHTML) up.resHTML = resultHTML(up.data); setHTML(ui.res, up.resHTML); }
      view.room = still ? room : view.room + (room - view.room) * Math.min(1, dt * 8);
      const mt = lerp(0.1, clamp(2 * ((resH = ui.res.offsetHeight || resH) + 26) / Math.max(1, H), 0.1, 0.8), view.room);
      const mb = clamp(2 * (W < 600 ? 110 : 92) / Math.max(1, H), 0.16, 0.5), shift0 = (1 - mt) - (2 - mt - mb) * 0.42;
      const Dfit = fitDist(M, aspect, tf, mt, mb, shift0);
      view.dist = still ? Dfit : view.dist + (Dfit - view.dist) * Math.min(1, dt * 8);
      // path (0 to 2.5 s): the camera follows the signal: the data at U9, then U10, then U1
      let follow = 0, F = P0;
      if (up && !reduce && t < T_END_D) {
        const wp = (id) => M4.xf(M, PATH[id]), A0 = lerp3(PANEL_C, wp("U9"), 0.5);
        const kf = [[0, A0], [T_U10 - 0.3, A0], [T_U10 + 0.05, wp("U10")], [T_FPGA - 0.3, wp("U10")], [T_FPGA + 0.1, wp("U1")]];
        F = kf[kf.length - 1][1];
        for (let i = 0; i < kf.length - 1; i++) if (t < kf[i + 1][0]) { F = lerp3(kf[i][1], kf[i + 1][1], ease((t - kf[i][0]) / (kf[i + 1][0] - kf[i][0]))); break; }
        follow = ease(t / 0.6) * ff;
      }
      const at0 = lerp3(P0, F, follow), d0 = view.dist * lerp(1, 0.72, follow);
      let eye0 = at0.map((v, i) => v + CAM_DIR[i] * d0), atI = at0, shift = shift0 * (1 - follow) * (1 - zoom);
      if (opts.cam && !up) { eye0 = opts.cam.eye; atI = opts.cam.at; shift = 0; }
      // close-up distance: the two cores fill about 65% of the width on any window shape, a little right of centre
      // (the stage list sits on the left)
      const dz = clamp(4.9 / (tf * aspect), 8.5, 14), sx = -0.055 * dz * tf * aspect * 2;
      const eye1 = [CAM1.eye[0] + sx, CAM1.eye[1] - (12 - dz) * 0.15, CAM1.at[2] + dz], at1 = [CAM1.at[0] + sx, CAM1.at[1], CAM1.at[2]];
      const eye = lerp3(eye0, eye1, zoom), at = lerp3(atI, at1, zoom);
      // the lens shift moves the picture up by `shift` without turning the camera
      const PR = M4.persp(FOV, aspect, 0.1, 100); PR[9] -= shift;
      VP = M4.mul(PR, M4.look(eye, at, [0, 1, 0])); lastEye = eye;
      const px = canvas.height / (2 * tf);

      // ----- formation / dissolve
      const formT = state === "off" ? 0 : (now - tForm0) / 1000;
      const formP = state === "off" ? 0 : (reduce ? sm(0, 0.5, formT) : clamp(formT / 2.0, 0, 1));
      if (state === "forming" && formT >= (reduce ? 0.5 : 2.0)) setState("idle");
      const dis = state === "lost" ? (reduce ? sm(0, .5, (now - tDis0) / 1000) : ease((now - tDis0) / 1200)) : 0;
      if (state === "lost" && dis >= 1) { up = null; setState("off"); if (dead) { raf = 0; return; } }
      const boardOn = state !== "off";
      const holoA = boardOn ? (state === "lost" ? 1 - dis : (reduce ? formP : sm(0, 0.6, formP))) : 0;
      show(ui.view, state === "idle" || state === "forming" || state === "result" || state === "failed");

      // ----- projector base, cone, scan ring (light, not solid: no depth test)
      const ident = M4.tr(0, 0, 0);
      gl.useProgram(P.cone.p); gl.uniformMatrix4fv(P.cone.u.uVP, false, VP);
      gl.uniform1f(P.cone.u.uA, (0.35 + 0.65 * holoA) * cutFade);
      bind(gl, P.cone, coneVB); gl.drawArrays(gl.TRIANGLE_STRIP, 0, coneVB.n);
      bind(gl, P.cone, cone2VB); gl.drawArrays(gl.TRIANGLE_STRIP, 0, cone2VB.n);
      gl.useProgram(P.pts.p); gl.uniformMatrix4fv(P.pts.u.uVP, false, VP); gl.uniform1f(P.pts.u.uPx, px);
      gl.uniform1f(P.pts.u.uMode, 0); gl.uniform1f(P.pts.u.uT, 0);
      gl.uniformMatrix4fv(P.pts.u.uM, false, ident); gl.uniform1f(P.pts.u.uSize, 0.07); gl.uniform1f(P.pts.u.uA, (0.45 + 0.55 * holoA) * cutFade);
      bind(gl, P.pts, projVB); gl.drawArrays(gl.POINTS, 0, projVB.n);
      if (holoA > 0.01) {
        const ph = reduce || freeze !== null ? 0.55 : (gt / 7.0) % 1;           // slow scan ring, 7 s per sweep
        const h = (0.3 + ph * 8.4) * hy, rad = lerp(5.1, 8.5, h / (9.5 * hy)) * PJ;
        gl.uniformMatrix4fv(P.pts.u.uM, false, M4.tr(0, h, 0, rad, 1, rad)); gl.uniform1f(P.pts.u.uSize, 0.06);
        gl.uniform1f(P.pts.u.uA, holoA * 0.55 * Math.sin(ph * Math.PI) * cutFade * (1 - open * 0.7));
        bind(gl, P.pts, scanVB); gl.drawArrays(gl.POINTS, 0, scanVB.n);
      }

      // ----- the board, hidden lines removed with the depth buffer: 1) every face into the depth buffer only (pushed back a
      // little by the polygon offset), 2) the faces' tint where they are the nearest, 3) outlines and PCB dots, depth-tested
      if (boardOn) {
        const fade = cutFade * (1 - dis);
        const setMesh = (pr, a) => { const u = pr.u; gl.useProgram(pr.p); gl.uniformMatrix4fv(u.uVP, false, VP); gl.uniformMatrix4fv(u.uM, false, M);
          gl.uniform1f(u.uForm, reduce ? formP : formT); gl.uniform1f(u.uOpen, open); gl.uniform1f(u.uRed, reduce ? 1 : 0);
          gl.uniform1f(u.uFade, fade); gl.uniform1f(u.uDim, open); gl.uniform1f(u.uA, a); };
        gl.enable(gl.DEPTH_TEST); gl.depthFunc(gl.LEQUAL);
        gl.enable(gl.POLYGON_OFFSET_FILL); gl.polygonOffset(1.0, 2.0);
        setMesh(P.mesh, 1); bind(gl, P.mesh, triVB);
        gl.colorMask(false, false, false, false); gl.depthMask(true); gl.drawArrays(gl.TRIANGLES, 0, triVB.n);
        gl.colorMask(true, true, true, true); gl.depthMask(false); gl.drawArrays(gl.TRIANGLES, 0, triVB.n);
        gl.disable(gl.POLYGON_OFFSET_FILL);
        setMesh(P.edge, reduce ? 1 : sm(0.25, 1, formP)); bind(gl, P.edge, edgeVB); gl.drawArrays(gl.LINES, 0, edgeVB.n);
        gl.useProgram(P.board.p); const u = P.board.u;
        gl.uniformMatrix4fv(u.uVP, false, VP); gl.uniformMatrix4fv(u.uM, false, M);
        gl.uniform1f(u.uForm, state === "lost" ? 2 : (reduce ? formP : formT)); gl.uniform1f(u.uDis, dis); gl.uniform1f(u.uOpen, open);
        gl.uniform1f(u.uPx, px); gl.uniform1f(u.uSize, 0.06); gl.uniform1f(u.uRed, reduce ? 1 : 0); gl.uniform1f(u.uFade, cutFade); gl.uniform1f(u.uDim, open);
        bind(gl, P.board, boardVB); gl.drawArrays(gl.POINTS, 0, Math.floor(boardVB.n * LEVELS[level]));
      }

      // ----- the lit part (one at a time) and the trail between the parts, on the board and depth-tested like it
      const onPath = up && boardOn && state !== "lost" && zoom < 0.6 && ff > 0.01, lit = onPath ? litPart(t) : null, trail = onPath ? pathAt(t, reduce) : null;
      const pathA = cutFade * ff * (1 - zoom / 0.6);
      if (lit) {
        const [x0, z0, x1, z1] = WR(PART(lit)), hh = PART(lit).h + 0.06, d = hlVB.data, g = reduce ? 0.9 : 0.65 + 0.35 * Math.sin(gt * 7);
        const e = (a, b, i) => d.set([...a, ...COL.goldHi, g, ...b, ...COL.goldHi, g], i * 14);
        const c = [[x0, z0], [x1, z0], [x1, z1], [x0, z1]];
        for (let i = 0; i < 4; i++) { const [a, b] = c[i], [p2, q2] = c[(i + 1) % 4];
          e([a, hh, b], [p2, hh, q2], i); e([a, 0.01, b], [p2, 0.01, q2], i + 4); e([a, 0.01, b], [a, hh, b], i + 8); }
        refill(gl, hlVB);
        gl.useProgram(P.line.p); gl.uniformMatrix4fv(P.line.u.uVP, false, VP); gl.uniformMatrix4fv(P.line.u.uM, false, M);
        gl.uniform1f(P.line.u.uA, pathA);
        bind(gl, P.line, hlVB); gl.drawArrays(gl.LINES, 0, 24);
      }
      if (trail) {
        // dots along each leg up to its progress, staying lit; a bright comet on the moving leg. In: gold. Back: both answers
        // go home, so the dots alternate in the colours of the two models (blue = dense, gold = 2:4)
        const d = trailVB.data, per = NTRAIL / 2, col = (n) => trail.back && !(n & 1) ? COL.blueHi : COL.goldHi;
        const at = (L, s) => { const q = lerp3(PATH[L.from], PATH[L.to], s); q[1] += 0.35 * Math.sin(Math.PI * s); return q; };
        trail.legs.forEach((L, li) => { for (let n = 0; n < per; n++) { const s = n / (per - 1);
          d.set([...at(L, s), ...col(n), s <= L.s ? 0.7 : 0, 0, 0], (li * per + n) * 9); } });
        const mv = trail.legs[1].s > 0 ? trail.legs[1] : trail.legs[0], moving = mv.s > 0 && mv.s < 1;
        for (let n = 0; n < NHEAD; n++) { const s = mv.s - n * 0.03, a = !moving || s < 0 ? 0 : 1 - n / NHEAD;
          d.set([...at(mv, clamp(s, 0, 1)), ...lerp3(col(n), COL.silk, 0.35), a, 0, 0], (NTRAIL + n) * 9); }
        refill(gl, trailVB);
        gl.useProgram(P.pts.p); gl.uniformMatrix4fv(P.pts.u.uVP, false, VP); gl.uniformMatrix4fv(P.pts.u.uM, false, M);
        gl.uniform1f(P.pts.u.uPx, px); gl.uniform1f(P.pts.u.uMode, 0); gl.uniform1f(P.pts.u.uA, pathA);
        bind(gl, P.pts, trailVB);
        gl.uniform1f(P.pts.u.uSize, 0.13); gl.drawArrays(gl.POINTS, 0, NTRAIL);
        gl.uniform1f(P.pts.u.uSize, 0.36); gl.drawArrays(gl.POINTS, NTRAIL, NHEAD);
      }
      gl.disable(gl.DEPTH_TEST); gl.depthMask(true);                  // the flying bits and the opened chip float in front of everything

      // ----- upload: pixel panel, bits, cores
      let pD = 0, pS = 0, c1 = 0, fcD = 0, fcS = 0;
      if (up && (state === "upload" || state === "failed" || state === "result")) {
        if (panelA > 0.01 && t < 1.1) {
          gl.useProgram(P.sq.p); const u = P.sq.u;
          gl.uniformMatrix4fv(u.uVP, false, VP); gl.uniformMatrix4fv(u.uM, false, ident); gl.uniform1f(u.uPx, px);
          gl.uniform1f(u.uSize, PANEL_S * 0.95); gl.uniform1f(u.uA, panelA * (reduce ? 1 - sm(0.2, 0.7, t) : 1)); gl.uniform1f(u.uMode, 1);
          gl.uniform1f(u.uT, reduce ? 0 : t);
          bind(gl, P.sq, panelVB); gl.drawArrays(gl.POINTS, 0, 784);
        }
        if (bitsA > 0.01 && t < 1.1) {
          gl.useProgram(P.bits.p); const u = P.bits.u;
          gl.activeTexture(gl.TEXTURE0); gl.bindTexture(gl.TEXTURE_2D, tex); gl.uniform1i(u.uTex, 0);
          gl.uniformMatrix4fv(u.uVP, false, VP); gl.uniform3fv(u.uTo, M4.xf(M, USB_L));
          gl.uniform1f(u.uT, t); gl.uniform1f(u.uFly, FLY); gl.uniform1f(u.uPx, px); gl.uniform1f(u.uSize, 0.2);
          gl.uniform1f(u.uRed, reduce ? 1 : 0); gl.uniform1f(u.uA, bitsA);
          bind(gl, P.bits, bitVB); gl.drawArrays(gl.POINTS, 0, 6272);
        }
        // core progress (fractions of each stage)
        c1 = (t >= T_ZOOM && t < T_C1) ? 1 : 0;
        const c1p = clamp((t - T_ZOOM) / (T_C1 - T_ZOOM), 0, 1);
        const eS = up.endS;
        pD = clamp((t - T_C1) / (T_END_D - FC_SHOW - T_C1), 0, 1); pS = clamp((t - T_C1) / (eS - FC_SHOW - T_C1), 0, 1);
        fcD = clamp((t - (T_END_D - FC_SHOW)) / FC_SHOW, 0, 1); fcS = clamp((t - (eS - FC_SHOW)) / FC_SHOW, 0, 1);
        if (coreA > 0.01) {
          const rise = reduce ? 0 : (1 - sm(T_BITS + 0.35, T_ZOOM, t)) * -1.2;
          gl.useProgram(P.sq.p); const u = P.sq.u;
          gl.uniformMatrix4fv(u.uVP, false, VP); gl.uniform1f(u.uPx, px); gl.uniform1f(u.uMode, 2); gl.uniform1f(u.uT, gt);
          gl.uniform1f(u.uSize, CW / 72 * 0.95);
          for (const [k, c, prog, fc, act] of [["d", CORE_D, pD, fcD, c1], ["s", CORE_S, pS, fcS, 0]]) {
            gl.uniformMatrix4fv(u.uM, false, M4.tr(c[0], c[1] + rise, c[2]));
            gl.uniform1f(u.uA, coreA * cutFade * (k === "s" && t < T_C1 ? 0.55 : 1)); gl.uniform1f(u.uC1, act);
            gl.uniform1f(u.uFc, fc); gl.uniform1f(u.uDone, fc >= 1 ? 1 : 0);
            const c1m = t < T_C1M ? "dense" : "s24";
            if (k === "d" && t < T_C1 && c1VB[c1m]) {               // conv1: the real conv1 weights instead of the conv2 grid
              const p1 = c1m === "dense" ? clamp((t - T_ZOOM) / (T_C1M - T_ZOOM), 0, 1) : clamp((t - T_C1M) / (T_C1 - T_C1M), 0, 1);
              gl.uniform1f(u.uProg, p1); gl.uniform1f(u.uSize, C1S * 0.8);
              bind(gl, P.sq, c1VB[c1m]); gl.drawArrays(gl.POINTS, 0, 72);
              gl.uniform1f(u.uSize, CW / 72 * 0.95);
              continue;
            }
            gl.uniform1f(u.uProg, prog);
            bind(gl, P.sq, coreVB[k]); gl.drawArrays(gl.POINTS, 0, 1152);
          }
          gl.useProgram(P.line.p); gl.uniformMatrix4fv(P.line.u.uVP, false, VP);
          for (const [c, k] of [[CORE_D, "d"], [CORE_S, "s"]]) {
            gl.uniformMatrix4fv(P.line.u.uM, false, M4.tr(c[0], c[1] + rise, c[2]));
            gl.uniform1f(P.line.u.uA, coreA * cutFade * (k === "d" ? (0.6 + 0.4 * c1) : 0.8)); bind(gl, P.line, coreFrame); gl.drawArrays(gl.LINES, 0, coreFrame.n);
          }
        }
        // ----- overlay: core labels, stage list, bits label, caption, result
        const lab = (e, c, a, status, frac) => {
          show(e, a > 0.05); e.style.opacity = a.toFixed(2);
          if (a > 0.05) { place(e, proj([c[0], c[1] + CH / 2 + 0.2, c[2]]), 0, 0); setText(e.children[1], status);
            e.children[2].firstChild.style.transform = `scaleX(${frac.toFixed(3)})`; }
        };
        const stD = t < T_ZOOM ? "" : t < T_C1 ? (t < T_C1M ? "conv1 + pool, dense model" : "conv1 + pool, 2:4 model") : fcD >= 1 ? "done" : pD >= 1 ? "fc" : "conv2 + pool";
        const stS = t < T_ZOOM ? "" : t < T_C1 ? "waiting (the dense core runs conv1)" : fcS >= 1 ? "done, first" : pS >= 1 ? "fc" : "conv2 + pool, skips zero weights";
        const frD = t < T_C1 ? c1p * 0.4 : 0.4 + 0.6 * clamp((t - T_C1) / (T_END_D - T_C1), 0, 1);
        const frS = t < T_C1 ? 0 : clamp((t - T_C1) / (eS - T_C1), 0, 1);
        lab(ui.lblD, CORE_D, coreA, stD, frD); lab(ui.lblS, CORE_S, coreA, stS, frS);
        // stage list: which core works on which stage
        const onD = [t >= T_ZOOM && t < T_C1, t >= T_ZOOM && t < T_C1, pD > 0 && pD < 1, pD > 0 && pD < 1, fcD > 0 && fcD < 1];
        const onS = [false, false, pS > 0 && pS < 1, pS > 0 && pS < 1, fcS > 0 && fcS < 1];
        ui.stageLis.forEach((li, i) => { li.classList.toggle("d", onD[i]); li.classList.toggle("s", onS[i]); });
        const live = state === "upload" || state === "result", inChip = live && t >= T_BITS + 0.3 && t < T_OUT - 0.1;
        show(ui.stages, inChip); show(ui.legend, inChip); show(ui.note, live);
        show(ui.rep, state === "upload" && up.again);
        const cap = state === "upload" && !inChip ? captionAt(t) : "";
        if (cap) setHTML(ui.cap, cap);
        show(ui.cap, !!cap);
        const bitsOn = live && t < 0.9; show(ui.bits, bitsOn);
        if (bitsOn) { const q = proj([PANEL_C[0], PANEL_C[1] + 14.5 * PANEL_S, PANEL_C[2]]), hw = ui.bits.offsetWidth / 2 + 8;    // kept inside the box
          place(ui.bits, [clamp(q[0], hw, Math.max(hw, W - hw)), Math.max(q[1], ui.bits.offsetHeight + 8)]); }
        if (up.data && resA > 0) {
          show(ui.res, true);
          const y = reduce ? 12 : lerp(proj(P0)[1], 12, ease(resA));
          ui.res.style.opacity = resA.toFixed(2); ui.res.style.transform = `translate(-50%, ${Math.round(y)}px)`;
        } else show(ui.res, false);
        if (state === "upload" && !up.data && freeze === null && (t >= T_END_D - 1e-6 || up.skip)) { setHTML(ui.msg, "Waiting for the board's reply…"); show(ui.msg, true); }
        else if (state === "upload") show(ui.msg, false);
      } else {
        for (const e of [ui.lblD, ui.lblS, ui.stages, ui.legend, ui.note, ui.bits, ui.cap, ui.rep, ui.res]) show(e, false);
      }

      // ----- fps counter + automatic dot reduction
      if (freeze === null && dt > 0) {
        fpsHist.push(dt); if (fpsHist.length > 60) fpsHist.shift();
        const fps = fpsHist.length / fpsHist.reduce((s, x) => s + x, 0);
        if (fpsHist.length >= 60 && fps < 45 && !document.hidden) { lowFor += dt; if (lowFor > 3 && level < LEVELS.length - 1) { level++; lowFor = 0; fpsHist = []; } }
        else lowFor = 0;
        if (fpsOn) setText(ui.fps, `${fps.toFixed(0)} fps · ${Math.floor(boardVB.n * LEVELS[level]).toLocaleString("en-US")} board dots (level ${level})`);
      }
      raf = requestAnimationFrame(frame);
    }
    function finishUpload() { setState("result"); emit("done", up && up.data); }
    function resultHTML(d) {
      const cls = (model && model.classes) || [];
      const name = (k) => esc(cls[k] != null ? cls[k] : String(k));
      const same = d.predDense === d.predSparse;
      const f = (n) => Number(n).toLocaleString("en-US");
      return `<div class="hr-row"><div class="hr-m d"><span>dense model</span><b>${name(d.predDense)}</b></div>
        <div class="hr-m s"><span>2:4 model</span><b>${name(d.predSparse)}</b></div></div>
        <p class="hr-same ${same ? "" : "diff"}">${same ? "Same answer" : "Different answers"}</p>
        <p class="hr-cyc"><span class="cd">${f(d.cyclesDense)}</span> / <span class="cs">${f(d.cyclesSparse)}</span> cycles until each model finishes
          ${d.badge === "board" ? `<span class="mtag board">measured on the board</span>` : `<span class="mtag fake">FAKE BOARD</span>`}</p>`;
    }

    function onKey(e) {
      if (!keys) return;
      if (e.key === "Escape") api.skip();
      if ((e.key === "f" || e.key === "F") && !e.ctrlKey && !e.metaKey && !e.altKey && !/INPUT|TEXTAREA/.test((e.target || {}).tagName || "")) {
        fpsOn = !fpsOn; show(ui.fps, fpsOn); }
    }
    addEventListener("keydown", onKey);
    function onVis() { if (!document.hidden && !paused && !raf && !dead) { lastNow = performance.now(); raf = requestAnimationFrame(frame); } }
    document.addEventListener("visibilitychange", onVis);
    let raf = requestAnimationFrame(frame);
    api._debug = () => { const t = up ? upTime(performance.now()) : null;
      return { state, level, boardDots: boardVB.n, lines: edgeVB.n / 2, tris: triVB.n / 3, bottom: bd.bottom, t, T_END_S: up ? up.endS : T_END_S,
               rendering: !!raf, zoom: dbgZoom, angle: view.yaw, tilt: view.tilt, spinV, lit: up ? litPart(t) : null,
               hasData: !!(up && up.data), again: !!(up && up.again) }; };
    return api;
  }

  // ------------------------------------------------------------------ the prototype page (holo_demo.html)
  function demoPage() {
    const $ = (s) => document.querySelector(s);
    const q = new URLSearchParams(location.search);
    const freezeT = q.has("t") ? Number(q.get("t")) : null;
    const idleShot = q.get("state") === "idle", topShot = q.get("cam") === "top";   // top: straight-down view, for the photo compare
    const underShot = q.get("view") === "under";                                      // the underside, turned toward the viewer
    const reduce = root.matchMedia("(prefers-reduced-motion: reduce)").matches;
    const holo = create($("#holo"), { reduce, freezeT: freezeT !== null && isFinite(freezeT) ? freezeT : null,
      freezeAngle: idleShot ? (topShot ? 0 : -0.42) : null, freezeTilt: idleShot && underShot ? -1.5 : 0,
      cam: topShot ? { eye: [0, BOARD_Y + 25, 1.2], at: [0, BOARD_Y, 0] } : undefined });
    const status = $("#h-status");
    const say = (s, err) => { status.textContent = s; status.classList.toggle("err", !!err); };
    const btn = { connect: $("#b-connect"), upload: $("#b-upload"), clear: $("#b-clear"), skip: $("#b-skip"), replay: $("#b-replay"), drop: $("#b-drop"), norep: $("#b-norep") };
    let connected = false, pinging = false, timers = [], noReply = false, lastPix = null, lastReply = null;
    const later = (f, ms) => { const id = setTimeout(() => { timers = timers.filter(x => x !== id); f(); }, ms); timers.push(id); };
    const clearTimers = () => { timers.forEach(clearTimeout); timers = []; };

    // drawing pad: same pen, size and preprocessing as dashboard/js/demo.js
    const PAD = 560, STROKE = 40;
    const pad = $("#pad"), ctx = pad.getContext("2d");
    ctx.lineCap = "round"; ctx.lineJoin = "round"; ctx.lineWidth = STROKE; ctx.strokeStyle = "#eef2ee";
    let drawing = false, last = null, inked = false;
    const pos = (e) => { const r = pad.getBoundingClientRect(); return [(e.clientX - r.left) * PAD / r.width, (e.clientY - r.top) * PAD / r.height]; };
    pad.addEventListener("pointerdown", (e) => {
      drawing = true; last = pos(e); pad.setPointerCapture(e.pointerId);
      ctx.beginPath(); ctx.arc(last[0], last[1], STROKE / 2, 0, Math.PI * 2); ctx.fillStyle = "#eef2ee"; ctx.fill();
      inked = true; $("#pad-empty").hidden = true; holo.clearResult();
    });
    pad.addEventListener("pointermove", (e) => {
      if (!drawing) return; const p = pos(e);
      ctx.beginPath(); ctx.moveTo(last[0], last[1]); ctx.lineTo(p[0], p[1]); ctx.stroke(); last = p;
    });
    const stop = () => { drawing = false; };
    pad.addEventListener("pointerup", stop); pad.addEventListener("pointercancel", stop);
    function strokes(list) {           // sample drawing for ?t= and ?state=idle (a "7")
      for (const s of list) { ctx.beginPath(); ctx.moveTo(s[0][0], s[0][1]); for (const p of s.slice(1)) ctx.lineTo(p[0], p[1]); ctx.stroke(); }
      inked = true; $("#pad-empty").hidden = true;
    }
    // copied from dashboard/js/demo.js toPixels(): crop to the ink, longest side to 20 px, centre in 28 x 28, ink = alpha
    function toPixels(canvas) {
      const c = canvas.getContext("2d");
      const { data } = c.getImageData(0, 0, PAD, PAD);
      let x0 = PAD, y0 = PAD, x1 = -1, y1 = -1;
      for (let y = 0; y < PAD; y++) for (let x = 0; x < PAD; x++) {
        if (data[(y * PAD + x) * 4 + 3] > 24) { if (x < x0) x0 = x; if (x > x1) x1 = x; if (y < y0) y0 = y; if (y > y1) y1 = y; }
      }
      if (x1 < 0) return null;
      const w = x1 - x0 + 1, h = y1 - y0 + 1, k = 20 / Math.max(w, h);
      const tw = Math.max(1, Math.round(w * k)), th = Math.max(1, Math.round(h * k));
      const mid = document.createElement("canvas"); mid.width = tw * 8; mid.height = th * 8;
      const m = mid.getContext("2d"); m.imageSmoothingQuality = "high";
      m.drawImage(canvas, x0, y0, w, h, 0, 0, mid.width, mid.height);
      const out = document.createElement("canvas"); out.width = 28; out.height = 28;
      const o = out.getContext("2d"); o.imageSmoothingQuality = "high";
      o.drawImage(mid, 0, 0, mid.width, mid.height, Math.round((28 - tw) / 2), Math.round((28 - th) / 2), tw, th);
      const px = o.getImageData(0, 0, 28, 28).data, pix = new Array(784);
      for (let i = 0; i < 784; i++) pix[i] = px[i * 4 + 3];
      return pix;
    }

    function refresh(s) {
      s = s || holo.state();
      btn.connect.disabled = connected || pinging || s === "nogl";
      btn.upload.disabled = !connected || !(s === "idle" || s === "result" || s === "failed");
      btn.skip.disabled = s !== "upload";
      btn.replay.disabled = !connected || s !== "result";
      btn.drop.disabled = !connected;
      btn.clear.disabled = s === "upload";
      btn.norep.setAttribute("aria-pressed", String(noReply));
    }
    holo.on("state", (s) => {
      refresh(s);
      if (s === "idle" && connected && !uploading) say("Fake board connected. Draw, then press Upload.");
    });
    let uploading = false;
    holo.on("done", (d) => {
      uploading = false;
      say(d.predDense === d.predSparse ? "Done. Both models give the same answer." : "Done. The two models give different answers.");
      refresh();
    });

    function connect(instant) {
      if (connected || pinging || !holo.ok) return;
      pinging = true; say("Pinging the fake board…"); refresh();
      const go = () => { pinging = false; connected = true; holo.connect({ instant }); say("Fake ping answered. The board appears…"); refresh(); };
      if (instant) go(); else later(go, 350);
    }
    function upload() {
      if (!connected || uploading) return;
      const pix = toPixels(pad);
      if (!pix) { say("Draw something first.", true); return; }
      if (!holo.send(pix)) return;
      uploading = true; refresh(); lastPix = pix;
      say("Sending the pixel data…");
      const r = root.GKCNN.classify(root.GK_MODEL, pix);         // what the board would compute (bit-exact cnn.js)
      const reply = { predDense: r.predDense, predSparse: r.predSparse, cyclesDense: CYC.d, cyclesSparse: CYC.s, badge: "fake" };
      let got = false; lastReply = reply;
      if (freezeT !== null) { holo.result(reply); return; }
      if (!noReply) later(() => { got = true; holo.result(reply); }, 100);
      later(() => {
        if (got) return;
        uploading = false; holo.fail("No reply from the board within 1 s.");
        say("No reply from the board within 1 s. No answer is shown.", true); refresh();
      }, 1000);
    }
    btn.connect.addEventListener("click", () => connect(false));
    btn.upload.addEventListener("click", upload);
    btn.clear.addEventListener("click", () => { ctx.clearRect(0, 0, PAD, PAD); inked = false; $("#pad-empty").hidden = false; holo.clearResult(); refresh(); });
    btn.skip.addEventListener("click", () => holo.skip());
    btn.replay.addEventListener("click", () => { if (holo.replay()) { uploading = true; say("Replay of the last upload. Nothing is sent."); refresh(); } });
    btn.drop.addEventListener("click", () => {
      if (!connected) return;
      clearTimers(); connected = false; uploading = false; holo.disconnect();
      say("Connection lost: the USB link dropped. Press Connect to try again.", true); refresh();
    });
    btn.norep.addEventListener("click", () => { noReply = !noReply; refresh();
      say(noReply ? "Fake no reply is on: the next upload gets no answer." : "Fake no reply is off."); });
    refresh();

    if (freezeT !== null || idleShot) {
      strokes([[[150, 120], [420, 120], [400, 170], [330, 280], [270, 400], [240, 460]], [[230, 290], [400, 290]]]);
      connect(true);
      if (freezeT !== null) { upload(); say(`Screenshot mode: the replay is frozen at t = ${freezeT} s. Remove ?t= from the address to use the page.`); }
    }
    root.GKHOLO.page = { holo, upload, connect, last: () => ({ pix: lastPix, reply: lastReply }) };
  }

  root.GKHOLO = { create, demoPage, buildBoard, PARTS, PX, NOTE: NOTE0, CYC, litPart, pathAt, captionAt,
                  T: { T_U10, T_FPGA, T_BITS, T_ZOOM, T_C1, T_END_S, T_END_D, T_OUT, T_BACK, T_BACK2, T_ALL } };
})(window);
