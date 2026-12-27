// dashboard/js/holo.js -- the hologram: used by the Demo page (dashboard/js/demo.js) and the prototype page holo_demo.html.
// Raw WebGL 1, classic script, works from file://. Two parts:
//   window.GKHOLO.create(container, opts) -> { connect, disconnect, send, result, fail, skip, clearResult, on, pause, destroy }
//       the hologram itself: a Basys 3 made of dots above a round projector, and the 6.5 s upload replay.
//       opts: reduce (reduced motion), keys (default true: Esc skips, F shows the frame rate), freezeT, freezeAngle,
//             cam ({eye, at}: replaces the idle camera; screenshots only, e.g. holo_demo.html?state=idle&cam=top).
//       result(data): data = { predDense, predSparse, cyclesDense, cyclesSparse, badge: "board" | "fake" }; the 2:4 core's
//       finish time in the replay comes from data's cycle counts (2:4 vs dense), so a real reply drives the replay.
//   window.GKHOLO.demoPage()  -> wires holo_demo.html: drawing pad, fake board (no serial port), buttons.
// Timeline of one upload (seconds): 0-1.5 pixel data (the real 6,272 bits of the 784 pixel bytes) streams into the
// USB port; 1.5-2.3 zoom into the FPGA, which opens to show two cores; 2.3-3.3 conv1 + pool on the dense core only
// (it runs conv1 for both models, rtl_nn/stagec_top.v:2-3); 3.3-5.3 conv2 + pool, then fc, on both cores at once;
// the 2:4 core finishes at 4.37 s, the dense core at 5.3 s; 5.3-6.5 zoom out and the answer rises.
//   4.37 = 3.3 + 2.0 * (26386 - 17638) / (33984 - 17638)   COMPUTED from the SIMULATION cycle counts
//   conv1 dense 8819 + conv1 2:4 8819 = 17638, done 33984 / 26386 (results/evidence/phase5/ov_top.log, TOP_LAYER_CYCLES and
//   TOP_CYCLES). Stages are not to scale (conv1 is shown shorter than it is). The weights drawn are those of data/model.js.
(function (root) {
  "use strict";

  // ------------------------------------------------------------------ constants
  const T_BITS = 1.5, T_ZOOM = 2.3, T_C1 = 3.3, T_END_D = 5.3, T_OUT = 5.9, T_ALL = 6.5;
  const CYC = { c1: 17638, d: 33984, s: 26386 };
  // the 2:4 core's finish time in the replay, from the cycle counts of the reply (both models sharing the board)
  const endS = (cd, cs) => (cd > CYC.c1 && cs > 0) ? T_C1 + (T_END_D - T_C1) * clamp((cs - CYC.c1) / (cd - CYC.c1), 0.25, 1) : T_C1 + (T_END_D - T_C1) * (CYC.s - CYC.c1) / (CYC.d - CYC.c1);
  const NOTE0 = "Slowed-down replay, stages not to scale.";
  const FC_SHOW = 0.35;                       // fc shown for 0.35 s on each core (not to scale)
  const LAUNCH = 1.0, FLY = 0.45;             // bits launch over 0..1.0 s, each flies 0.45 s -> last lands at 1.45 s
  const COL = {
    bg: [0.035, 0.125, 0.105], mint: [0.55, 0.85, 0.74], silk: [0.93, 0.95, 0.93],
    gold: [0.84, 0.67, 0.28], goldHi: [0.95, 0.81, 0.45], blue: [0.29, 0.55, 0.78], blueHi: [0.52, 0.74, 0.95]
  };
  const BOARD_Y = 5.0;                        // board height above the projector
  const clamp = (x, a, b) => Math.max(a, Math.min(b, x));
  const sm = (a, b, x) => { const t = clamp((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t); };
  const ease = (t) => { t = clamp(t, 0, 1); return t < .5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2; };
  const lerp = (a, b, t) => a + (b - a) * t;
  const lerp3 = (a, b, t) => [lerp(a[0], b[0], t), lerp(a[1], b[1], t), lerp(a[2], b[2], t)];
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
    ry(t, tx, ty, tz) { const c = Math.cos(t), s = Math.sin(t);
      return new Float32Array([c, 0, -s, 0, 0, 1, 0, 0, s, 0, c, 0, tx, ty, tz, 1]); },
    tr(x, y, z, sx = 1, sy = 1, sz = 1) { return new Float32Array([sx, 0, 0, 0, 0, sy, 0, 0, 0, 0, sz, 0, x, y, z, 1]); },
    xf(m, p) { return [m[0] * p[0] + m[4] * p[1] + m[8] * p[2] + m[12], m[1] * p[0] + m[5] * p[1] + m[9] * p[2] + m[13],
                       m[2] * p[0] + m[6] * p[1] + m[10] * p[2] + m[14]]; }
  };

  // ------------------------------------------------------------------ the Basys 3, in dots and lines
  // Board-local units: x right, z toward the viewer (front edge = switches), y up. 14 x 8.2 units (W : D = 1.7 : 1).
  // Positions are fractions (u across from the left edge, v from the back edge to the front edge) read from photos
  // of the real board: results/evidence/basys3_layout.md. Logos and text are left out.
  const B = { W: 14, D: 8.2 };
  const UV = (u, v) => [(u - 0.5) * B.W, (v - 0.5) * B.D];
  B.fpga = UV(0.495, 0.44);                   // IC7, Artix-7
  B.usb = UV(0.262, 0.03);                    // micro-USB PROG/UART (J4), back edge: the pixel data goes in here
  function buildBoard() {
    const r = rng(7), pts = [], lines = [];
    // group: 0 board, 1 FPGA lid (lifts when the FPGA opens)
    const dot = (x, y, z, c, a, g = 0) => pts.push([x, y, z, c[0], c[1], c[2], a, g]);
    const line = (a, b, c, al, g = 0) => lines.push([a, b, c, al, g]);
    const rectLines = (x0, z0, x1, z1, y, c, a, g) => { line([x0, y, z0], [x1, y, z0], c, a, g); line([x1, y, z0], [x1, y, z1], c, a, g);
      line([x1, y, z1], [x0, y, z1], c, a, g); line([x0, y, z1], [x0, y, z0], c, a, g); };
    const box = (x0, z0, x1, z1, y0, y1, c, a, g = 0) => { rectLines(x0, z0, x1, z1, y1, c, a, g); rectLines(x0, z0, x1, z1, y0, c, a * .5, g);
      for (const [x, z] of [[x0, z0], [x1, z0], [x1, z1], [x0, z1]]) line([x, y0, z], [x, y1, z], c, a * .7, g); };
    const fill = (x0, z0, x1, z1, y, step, c, a, g = 0, jit = .25) => {
      for (let x = x0 + step / 2; x < x1; x += step) for (let z = z0 + step / 2; z < z1; z += step)
        dot(x + (r() - .5) * step * jit, y, z + (r() - .5) * step * jit, c, a * (.75 + .25 * r()), g); };
    const edgeDots = (x0, z0, x1, z1, y, step, c, a, g = 0) => {
      for (let x = x0; x <= x1 + 1e-6; x += step) { dot(x, y, z0, c, a, g); dot(x, y, z1, c, a, g); }
      for (let z = z0 + step; z < z1 - 1e-6; z += step) { dot(x0, y, z, c, a, g); dot(x1, y, z, c, a, g); } };
    const ring = (x, y, z, rad, n, c, a) => { for (let k = 0; k < n; k++) { const t = k / n * 6.2832; dot(x + rad * Math.cos(t), y, z + rad * Math.sin(t), c, a); } };
    const hw = B.W / 2, hd = B.D / 2;
    // PCB: dim field of dots, bright rim, four mounting holes (corner screws)
    fill(-hw, -hd, hw, hd, 0, 0.135, COL.mint, 0.16);
    edgeDots(-hw, -hd, hw, hd, 0, 0.08, COL.mint, 0.55);
    box(-hw, -hd, hw, hd, -0.12, 0, COL.mint, 0.55);
    for (const [x, z] of [[-hw + .42, -hd + .4], [hw - .42, -hd + .4], [-hw + .42, hd - .4], [hw - .42, hd - .4]]) ring(x, 0.01, z, .2, 18, COL.mint, .6);
    // FPGA (IC7, Artix-7): square package just behind the centre, lid = group 1 (drawn a little larger than the real 0.093 W)
    { const [cx, cz] = B.fpga, s = 0.8;
      box(cx - s, cz - s, cx + s, cz + s, 0, 0.32, COL.silk, 0.85, 0);
      fill(cx - s, cz - s, cx + s, cz + s, 0.34, 0.06, COL.silk, 0.55, 1, 0.1);
      edgeDots(cx - s, cz - s, cx + s, cz + s, 0.34, 0.05, COL.silk, 0.95, 1);
      rectLines(cx - s, cz - s, cx + s, cz + s, 0.34, COL.silk, 0.9, 1);
      for (let k = 0; k < 4; k++) { const sz = s * (0.25 + 0.17 * k); rectLines(cx - sz, cz - sz, cx + sz, cz + sz, 0.345, COL.silk, 0.22, 1); }
    }
    // two smaller chips: IC1 (FTDI USB-UART, behind the display) and IC2 (USB host controller, left of the USB-A port)
    for (const [u, v, s] of [[0.257, 0.29, 0.45], [0.734, 0.35, 0.5]]) { const [x, z] = UV(u, v);
      box(x - s, z - s, x + s, z + s, 0, 0.12, COL.silk, 0.45); fill(x - s, z - s, x + s, z + s, 0.13, 0.11, COL.silk, 0.35, 0, 0.1); }
    // 4-digit 7-segment display: left half, just behind the LED row (u 0.126..0.40, v 0.59..0.73)
    { const [xa, za] = UV(0.126, 0.59), [xb, zb] = UV(0.40, 0.73), dw = (xb - xa - .3) / 4, x0 = xa + .2, z0 = za + .13, h = zb - za - .26;
      box(xa, za, xb, zb, 0, 0.18, COL.silk, 0.55);
      for (let d = 0; d < 4; d++) {
        const ax = x0 + d * dw + .12, bx = ax + dw * .58, t = z0 + .02, m = z0 + h / 2, b = z0 + h - .02;
        const seg = (p, q) => { for (let k = 0; k <= 7; k++) dot(lerp(p[0], q[0], k / 7), 0.2, lerp(p[1], q[1], k / 7), COL.silk, 0.85); };
        seg([ax, t], [bx, t]); seg([ax, m], [bx, m]); seg([ax, b], [bx, b]);
        seg([ax, t], [ax, m]); seg([bx, t], [bx, m]); seg([ax, m], [ax, b]); seg([bx, m], [bx, b]);
        dot(bx + .13, 0.2, b, COL.silk, .85);
      }
    }
    // 16 LEDs in a row (v 0.77, LD15 at u 0.11 .. LD0 at u 0.855) and 16 slide switches on the front edge
    // (SW15 at u 0.056 .. SW0 at u 0.92, v 0.81..0.99, sliders at the front)
    { const [, zl] = UV(0, 0.77), [, zs0] = UV(0, 0.81), [, zs1] = UV(0, 0.99);
      for (let i = 0; i < 16; i++) {
        const xl = UV(0.11 + i * (0.855 - 0.11) / 15, 0)[0], xs = UV(0.056 + i * (0.92 - 0.056) / 15, 0)[0];
        ring(xl, 0.06, zl, .07, 7, COL.silk, .75); dot(xl, 0.07, zl, COL.silk, 1);
        box(xs - .3, zs0, xs + .3, zs1, 0, 0.3, COL.silk, 0.5);
        fill(xs - .14, zs1 - .62, xs + .14, zs1 - .1, 0.34, 0.065, COL.silk, 0.85, 0, 0);
      }
    }
    // 5 push buttons in a plus, right of centre: C (0.743, 0.603), U/D at v 0.50/0.70, L/R at u 0.668/0.818
    for (const [u, v] of [[0.743, 0.603], [0.743, 0.50], [0.743, 0.70], [0.668, 0.603], [0.818, 0.603]]) {
      const [x, z] = UV(u, v);
      box(x - .3, z - .3, x + .3, z + .3, 0, 0.14, COL.silk, 0.5);
      ring(x, 0.2, z, .17, 14, COL.silk, .85);
    }
    // Pmod headers (right-angle 2 x 6 sockets): JA, JXADC on the left edge, JB, JC on the right edge; the black housing
    // hangs over the edge and its 12 holes face outward, the pins bend inward onto the board
    for (const [side, v0, v1] of [[-1, 0.20, 0.425], [-1, 0.49, 0.73], [1, 0.155, 0.39], [1, 0.49, 0.73]]) {
      const zc = UV(0, (v0 + v1) / 2)[1], hz = 0.95, xo = side * (hw + 0.35), xi = side * (hw - 0.3);
      box(Math.min(xo, xi), zc - hz, Math.max(xo, xi), zc + hz, 0, 0.6, COL.silk, 0.55);
      for (let i = 0; i < 6; i++) for (let j = 0; j < 2; j++) dot(xo, 0.17 + j * .26, zc - .75 + i * .3, COL.silk, .95);
      for (let i = 0; i < 6; i++) for (let k = 0; k < 4; k++) dot(xi - side * (0.12 + k * .14), 0.06, zc - .75 + i * .3, COL.silk, .7);
    }
    // VGA (DE-15) on the back edge, centre u 0.486: tall housing, the 15-pin face looks out of the back edge
    { const [xa, za] = UV(0.346, 0.26), [xb] = UV(0.626, 0), x = (xa + xb) / 2, zf = -hd - 0.45, y0 = 0.12, y1 = 0.95;
      box(xa + .35, zf, xb - .35, za, 0, 1.05, COL.silk, 0.6);
      for (const sx of [xa + .2, xb - .2]) box(sx - .15, zf + .05, sx + .15, zf + .4, 0, 0.75, COL.silk, 0.5);   // screw posts
      line([x - .75, y1, zf], [x + .75, y1, zf], COL.silk, .7); line([x + .75, y1, zf], [x + .55, y0, zf], COL.silk, .7);
      line([x + .55, y0, zf], [x - .55, y0, zf], COL.silk, .7); line([x - .55, y0, zf], [x - .75, y1, zf], COL.silk, .7);
      for (let row = 0; row < 3; row++) for (let i = 0; i < 5; i++) dot(x - .5 + i * .25 + row * .06, y1 - .18 - row * .26, zf - .01, COL.silk, .9);
    }
    // USB host (type A, J2) on the back edge, u 0.687..0.804, opening to the back
    { const [xa, za] = UV(0.687, 0.22), [xb] = UV(0.804, 0), zf = -hd - 0.35;
      box(xa, zf, xb, za, 0, 0.75, COL.silk, 0.6); fill(xa + .15, zf + .1, xb - .15, za - .1, 0.77, 0.12, COL.silk, 0.45, 0, 0);
      rectLines(xa + .25, zf - .01, xb - .25, zf - .01, 0.35, COL.silk, 0.6, 0); }
    // PROG/UART micro-USB (J4) on the back edge, u 0.262 (the pixel data goes in here)
    { const [x, z] = B.usb;
      box(x - .38, -hd - .08, x + .38, z + .45, 0, 0.3, COL.silk, 0.85);
      fill(x - .28, -hd, x + .28, z + .4, 0.32, 0.07, COL.silk, 0.8, 0, 0);
    }
    // power switch (u 0.152, v 0.04..0.22) with JP2 (u 0.084) next to it; JP1 + red PROG button + DONE LED in the
    // back-right corner; EXT power header J6 (UNSURE position, u 0.164 v 0.29)
    { const [xa, za] = UV(0.135, 0.04), [xb, zb] = UV(0.17, 0.22);
      box(xa, za, xb, zb, 0, 0.5, COL.silk, 0.55); fill(xa + .05, za + .1, xb - .05, za + .7, 0.52, 0.08, COL.silk, 0.7, 0, 0); }
    for (const [u, v] of [[0.084, 0.13], [0.844, 0.10]]) { const [x, z] = UV(u, v);            // 3-pin jumpers with caps
      box(x - .18, z - .3, x + .18, z + .3, 0, 0.45, COL.silk, 0.5); for (let k = 0; k < 3; k++) dot(x, 0.47, z - .2 + k * .2, COL.silk, .9); }
    { const [x, z] = UV(0.893, 0.09); box(x - .25, z - .25, x + .25, z + .25, 0, 0.14, COL.silk, 0.5); ring(x, 0.2, z, .12, 12, COL.silk, .85); }
    { const [x, z] = UV(0.916, 0.14); dot(x, 0.07, z, COL.silk, 1); }
    { const [x, z] = UV(0.164, 0.29); for (let k = 0; k < 2; k++) { dot(x - .1 + k * .2, 0.3, z, COL.silk, .9); line([x - .1 + k * .2, 0, z], [x - .1 + k * .2, 0.3, z], COL.silk, .5); } }
    // shuffle so any prefix is an even subset (used when the dot count is reduced)
    for (let i = pts.length - 1; i > 0; i--) { const j = Math.floor(r() * (i + 1)); const t = pts[i]; pts[i] = pts[j]; pts[j] = t; }
    return { pts, lines };
  }

  // ------------------------------------------------------------------ shaders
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
  a *= mix(1.0 - uDim * 0.75, 1.0 - uOpen * 0.9, lid);
  vCol = vec4(aCol.rgb, a);
  gl_PointSize = max(1.0, uSize * uPx / c.w);
}`;
  const FS_DOT = `
precision mediump float; varying vec4 vCol;
void main() { vec2 q = gl_PointCoord - 0.5; float d = dot(q, q) * 4.0; if (d > 1.0) discard; float g = 1.0 - d;
  gl_FragColor = vec4(vCol.rgb, vCol.a * g * g); }`;
  const VS_LINE = `
attribute vec3 aPos; attribute vec4 aCol; attribute float aGrp;
uniform mat4 uVP, uM; uniform float uA, uOpen, uDim;
varying vec4 vCol;
void main() { vec3 p = aPos; float lid = step(0.5, aGrp); p.y += lid * uOpen * 1.4;
  gl_Position = uVP * uM * vec4(p, 1.0);
  vCol = vec4(aCol.rgb, aCol.a * uA * mix(1.0 - uDim * 0.8, 1.0 - uOpen * 0.9, lid)); }`;
  const FS_FLAT = `precision mediump float; varying vec4 vCol; void main() { gl_FragColor = vCol; }`;
  // generic world-space dots (projector, scan ring, pixel panel, cores): aInfo drives per-kind behaviour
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
  if (uRed > 0.5) { a = smoothstep(0.0, 0.25, uT) * (1.0 - smoothstep(1.1, 1.5, uT)); }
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
  // interleaved float buffer + attribute layout [[name, size], ...]
  function vbuf(gl, data, layout, usage) {
    const b = gl.createBuffer(); gl.bindBuffer(gl.ARRAY_BUFFER, b); gl.bufferData(gl.ARRAY_BUFFER, data, usage || gl.STATIC_DRAW);
    const stride = layout.reduce((s, l) => s + l[1], 0);
    return { b, layout, stride, n: data.length / stride };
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

  // ------------------------------------------------------------------ hologram
  function create(container, opts = {}) {
    const reduce = !!opts.reduce;
    const freeze = (typeof opts.freezeT === "number") ? opts.freezeT : null;
    const el = (tag, cls, html) => { const e = document.createElement(tag); if (cls) e.className = cls; if (html != null) e.innerHTML = html; container.appendChild(e); return e; };
    const canvas = el("canvas", "holo-gl");
    const keys = opts.keys !== false;
    canvas.setAttribute("aria-label", "Hologram of the Basys 3 board");
    const ui = {
      stages: el("ol", "holo-stages", ["conv1", "pool", "conv2", "pool", "fc"].map(s =>
        `<li><span class="sd" title="dense core"></span><span class="ss" title="2:4 core"></span>${s}</li>`).join("")),
      legend: el("p", "holo-legend", `<span class="sd"></span>dense core <span class="ss"></span>2:4 core`),
      lblD: el("div", "holo-core d", `<b>Dense core</b><span></span><i><em></em></i>`),
      lblS: el("div", "holo-core s", `<b>2:4 core</b><span></span><i><em></em></i>`),
      bits: el("div", "holo-bits", "pixel data: 784 bytes over USB"),
      res: el("div", "holo-result", ""),
      note: el("p", "holo-note", NOTE0),
      msg: el("div", "holo-msg", ""),
      fps: el("div", "holo-fps", "")
    };
    ui.stageLis = ui.stages.querySelectorAll("li");
    const listeners = {};
    const emit = (k, v) => (listeners[k] || []).forEach(f => f(v));
    const show = (e, on) => { const v = on ? "1" : "0"; if (e.dataset.on !== v) { e.dataset.on = v; } };
    const setText = (e, s) => { if (e._t !== s) { e._t = s; e.textContent = s; } };
    const setHTML = (e, s) => { if (e._h !== s) { e._h = s; e.innerHTML = s; } };

    // transparent canvas: the page background (colour and diagonal pattern) shows through, no seam; the edges fade out in CSS
    let gl = null;
    try { gl = canvas.getContext("webgl", { antialias: true, alpha: true, premultipliedAlpha: true, preserveDrawingBuffer: false }); } catch (e) { gl = null; }
    if (!gl) {
      setHTML(ui.msg, `<b>WebGL is not available in this browser.</b><br>The hologram needs WebGL. Try Chrome, Edge or Brave with hardware acceleration on.`);
      show(ui.msg, true); ui.msg.classList.add("err");
      const noop = () => false;
      return { ok: false, connect: noop, disconnect: noop, send: noop, result: noop, fail: noop, skip: noop, clearResult: noop, pause: noop,
               destroy() { container.innerHTML = ""; }, on(k, f) { (listeners[k] = listeners[k] || []).push(f); }, state: () => "nogl" };
    }

    // ---------- geometry
    const P = {
      board: program(gl, VS_BOARD, FS_DOT), line: program(gl, VS_LINE, FS_FLAT), pts: program(gl, VS_PTS, FS_DOT),
      sq: program(gl, VS_PTS, FS_SQ), bits: program(gl, VS_BITS, FS_BITS), cone: program(gl, VS_CONE, FS_CONE)
    };
    const bd = buildBoard(), r = rng(11);
    const bData = new Float32Array(bd.pts.length * 12);
    bd.pts.forEach((p, i) => { bData.set([p[0], p[1], p[2], p[3], p[4], p[5], p[6], r(), r(), r(), r(), p[7]], i * 12); });
    const boardVB = vbuf(gl, bData, [["aPos", 3], ["aCol", 4], ["aSeed", 4], ["aGrp", 1]]);
    const lData = new Float32Array(bd.lines.length * 16);
    bd.lines.forEach((l, i) => { const [a, b, c, al, g] = l; lData.set([...a, ...c, al, g, ...b, ...c, al, g], i * 16); });
    const lineVB = vbuf(gl, lData, [["aPos", 3], ["aCol", 4], ["aGrp", 1]]);

    // projector: concentric rings on the floor + bright rim; scan ring (unit circle, scaled per frame)
    const pj = [];
    for (let rad = 0.45; rad <= 5.0; rad += 0.38) { const n = Math.round(rad * 34);
      for (let k = 0; k < n; k++) { const t = k / n * 6.2832; pj.push(rad * Math.cos(t), 0, rad * Math.sin(t), ...COL.mint, rad > 4.6 ? .9 : .28, 0, 0); } }
    for (let k = 0; k < 320; k++) { const t = k / 320 * 6.2832; pj.push(5.35 * Math.cos(t), 0.02, 5.35 * Math.sin(t), ...COL.mint, 1, 0, 0); }
    const projVB = vbuf(gl, new Float32Array(pj), [["aPos", 3], ["aCol", 4], ["aInfo", 2]]);
    const sr = [];
    for (let k = 0; k < 240; k++) { const t = k / 240 * 6.2832; sr.push(Math.cos(t), 0, Math.sin(t), ...COL.mint, 0.9, 0, 0); }
    const scanVB = vbuf(gl, new Float32Array(sr), [["aPos", 3], ["aCol", 4], ["aInfo", 2]]);
    // light cone: triangle strip from the projector rim up and out, fading
    const cn = [], N = 64;
    for (let k = 0; k <= N; k++) { const t = k / N * 6.2832;
      cn.push(5.2 * Math.cos(t), 0.02, 5.2 * Math.sin(t), 0.11, 8.6 * Math.cos(t), 9.5, 8.6 * Math.sin(t), 0); }
    const coneVB = vbuf(gl, new Float32Array(cn), [["aPos", 3], ["aA", 1]]);
    const cn2 = [];
    for (let k = 0; k <= N; k++) { const t = k / N * 6.2832;
      cn2.push(2.4 * Math.cos(t), 0.02, 2.4 * Math.sin(t), 0.07, 5.0 * Math.cos(t), 6.5, 5.0 * Math.sin(t), 0); }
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
      coreVB[k] = vbuf(gl, new Float32Array(a), [["aPos", 3], ["aCol", 4], ["aInfo", 2]]);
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
      c1VB[k] = vbuf(gl, new Float32Array(a), [["aPos", 3], ["aCol", 4], ["aInfo", 2]]);
    }
    const T_C1M = (T_ZOOM + T_C1) / 2;                       // conv1 of the dense model, then of the 2:4 model
    const coreFrame = (() => { const a = [], c = [0.55, 0.85, 0.74], x = CW / 2 + .12, y = CH / 2 + .12, al = .5;
      const L = (p, q) => a.push(...p, ...c, al, 0, ...q, ...c, al, 0);
      L([-x, -y, 0], [x, -y, 0]); L([x, -y, 0], [x, y, 0]); L([x, y, 0], [-x, y, 0]); L([-x, y, 0], [-x, -y, 0]);
      return vbuf(gl, new Float32Array(a), [["aPos", 3], ["aCol", 4], ["aGrp", 1]]); })();

    // pixel panel (28 x 28) and bits (6,272): buffers allocated once, refilled per upload
    const panelData = new Float32Array(784 * 9), bitData = new Float32Array(6272 * 8);
    const panelVB = vbuf(gl, panelData, [["aPos", 3], ["aCol", 4], ["aInfo", 2]], gl.DYNAMIC_DRAW);
    const bitVB = vbuf(gl, bitData, [["aFrom", 3], ["aCtrl", 3], ["aInfo", 2]], gl.DYNAMIC_DRAW);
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
    if (document.fonts && document.fonts.load) document.fonts.load('800 56px "Shoulders"').then(atlas, () => {});

    // ---------- scene layout (world units)
    const CAM0 = opts.cam || { eye: [0, 13.5, 24.5], at: [0, 4.6, 0] };
    const FPGA_W = [B.fpga[0], BOARD_Y + 0.34, B.fpga[1]];
    const CORE_Y = FPGA_W[1] + 1.55;
    const CORE_D = [FPGA_W[0] - CW / 2 - 0.3, CORE_Y, FPGA_W[2] + 0.9], CORE_S = [FPGA_W[0] + CW / 2 + 0.3, CORE_Y, FPGA_W[2] + 0.9];
    const CAM1 = { eye: [FPGA_W[0], CORE_Y + 1.8, FPGA_W[2] + 12.0], at: [FPGA_W[0], CORE_Y - 0.25, FPGA_W[2]] };
    const PANEL_C = [-4.6, 10.6, 0.5], PANEL_S = 3.0 / 28;      // the drawing, floating up-left of the board
    const USB_W = [B.usb[0], BOARD_Y + 0.25, B.usb[1] + 0.1];

    // ---------- state
    let dbgZoom = 0;
    let state = "off";            // off | forming | idle | upload | result | failed | lost
    let tForm0 = -1e9, tDis0 = -1e9, angle = 0, lastNow = performance.now();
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
      gl.bindBuffer(gl.ARRAY_BUFFER, panelVB.b); gl.bufferSubData(gl.ARRAY_BUFFER, 0, panelData);
      // bits: pixel p, bit b (MSB first) = (pix[p] >> (7 - b)) & 1, launched in transmission order
      const rr = rng(5);
      for (let p = 0; p < 784; p++) {
        const x = p % 28, y = (p / 28) | 0;
        for (let b = 0; b < 8; b++) {
          const i = p * 8 + b, bit = (pix[p] >> (7 - b)) & 1;
          const fx = PANEL_C[0] + (x - 13.5) * PANEL_S + (rr() - .5) * PANEL_S, fy = PANEL_C[1] + (13.5 - y) * PANEL_S + (rr() - .5) * PANEL_S;
          const fz = PANEL_C[2] + (rr() - .5) * 0.2;
          const lane = (i % 5) - 2;                                   // five curved streams
          const cx = lerp(fx, USB_W[0], 0.5) + lane * 0.55 + (rr() - .5) * 0.4;
          const cy = lerp(fy, USB_W[1], 0.3) + (rr() - .5) * 0.5;
          const cz = lerp(fz, USB_W[2], 0.5) + 1.6 + lane * 0.45;
          bitData.set([fx, fy, fz, cx, cy, cz, i / 6272 * LAUNCH, bit], i * 8);
        }
      }
      gl.bindBuffer(gl.ARRAY_BUFFER, bitVB.b); gl.bufferSubData(gl.ARRAY_BUFFER, 0, bitData);
    }

    // ---------- API
    const api = {
      ok: true,
      on(k, f) { (listeners[k] = listeners[k] || []).push(f); },
      state: () => state,
      connect(o = {}) {
        if (state !== "off" && state !== "lost") return false;
        tForm0 = o.instant ? -1e9 : performance.now(); tDis0 = -1e9; angle = o.angle || 0; up = null;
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
        const a0 = Math.atan2(Math.sin(angle), Math.cos(angle));      // unwind to -pi..pi, then ease to 0
        up = { t0: performance.now(), shift: 0, data: null, skip: false, holdT: null, failT: null, a0, tFail0: 0, endS: T_END_S };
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
      clearResult() { if (state === "result" || state === "failed") { up = null; show(ui.msg, false); setState("idle"); } },
      // stop drawing while hidden (another page, another tab, or the reveal covers it); the replay clock keeps running
      pause(on) { paused = !!on; if (!paused && !raf && !dead) { lastNow = performance.now(); raf = requestAnimationFrame(frame); } },
      destroy() {
        dead = true; if (raf) cancelAnimationFrame(raf); raf = 0;
        removeEventListener("keydown", onKey); document.removeEventListener("visibilitychange", onVis);
        const lose = gl.getExtension("WEBGL_lose_context"); if (lose) lose.loseContext();
        container.innerHTML = ""; listeners.state = []; listeners.done = [];
      }
    };
    let paused = false, dead = false;
    const esc = (s) => String(s).replace(/[&<>"]/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]));

    // upload clock: real time since send, shifted while holding for the reply; frozen for screenshots
    function upTime(now) {
      if (!up) return 0;
      if (up.failT !== null) return up.failT;                       // stopped by fail()
      if (freeze !== null) return freeze;
      let t = (now - up.t0) / 1000 - up.shift;
      return t;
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
    let VP = null;
    function proj(p) { const x = VP[0] * p[0] + VP[4] * p[1] + VP[8] * p[2] + VP[12], y = VP[1] * p[0] + VP[5] * p[1] + VP[9] * p[2] + VP[13],
      w = VP[3] * p[0] + VP[7] * p[1] + VP[11] * p[2] + VP[15]; return [(x / w * .5 + .5) * W, (1 - (y / w * .5 + .5)) * H]; }
    const place = (e, xy, dx = 0, dy = 0) => { e.style.transform = `translate(${Math.round(xy[0] + dx)}px, ${Math.round(xy[1] + dy)}px)`; };

    function frame(now) {
      const dt = Math.min(0.1, (now - lastNow) / 1000); lastNow = now;
      resize();
      gl.viewport(0, 0, canvas.width, canvas.height);
      if (paused || dead || document.hidden) { raf = 0; return; }       // nothing drawn while hidden; pause(false) or visibility restarts
      gl.clearColor(0, 0, 0, 0); gl.clear(gl.COLOR_BUFFER_BIT);
      // additive light on a transparent canvas: colour adds up, alpha accumulates (premultiplied output)
      gl.enable(gl.BLEND); gl.blendFuncSeparate(gl.SRC_ALPHA, gl.ONE, gl.ONE, gl.ONE_MINUS_SRC_ALPHA); gl.disable(gl.DEPTH_TEST);
      const gt = freeze !== null ? 3.0 : now / 1000;

      // ----- upload timeline
      let t = 0, zoom = 0, open = 0, dim = 0, coreA = 0, bitsA = 0, panelA = 0, resA = 0;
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
        const failK = state === "failed" ? clamp((now - up.tFail0) / 400, 0, 1) : (state === "lost" ? 1 : 0);
        const ff = 1 - failK;
        if (reduce) { zoom = (t >= T_BITS + .4 && t < T_END_D + .3) ? 1 : 0; }
        else zoom = ease((t - T_BITS) / (T_ZOOM - T_BITS)) * (1 - ease((t - T_END_D) / (T_OUT - T_END_D)));
        if (state === "failed") zoom *= ff;
        open = sm(T_BITS + 0.35, T_ZOOM, t) * (1 - sm(T_END_D + 0.1, T_OUT, t)) * ff;
        if (reduce) open = zoom;
        dim = open;
        coreA = sm(T_BITS + 0.5, T_ZOOM, t) * (1 - sm(T_END_D, T_END_D + 0.3, t)) * ff;
        if (reduce) coreA = zoom;
        bitsA = ff; panelA = (1 - sm(1.1, 1.5, t)) * ff;
        resA = state === "failed" ? 0 : sm(5.6, T_ALL - 0.15, t);
        if (state === "upload" || state === "result") angle = up.a0 * (1 - ease(Math.min(1, t / 0.6)));
      } else if ((state === "idle" || state === "forming") && !reduce && freeze === null) angle += dt * 0.13;
      if ((freeze !== null || opts.cam) && !up && opts.freezeAngle != null) angle = opts.freezeAngle;
      // reduced motion: cut between views, with a short fade around the cut
      let cutFade = 1;
      if (reduce && up) { const d = Math.min(Math.abs(t - (T_BITS + .4)), Math.abs(t - (T_END_D + .3))); cutFade = sm(0, 0.25, d); }

      dbgZoom = zoom;
      const aspect = W / Math.max(1, H);
      // close-up distance: the two cores fill about 65% of the width on any window shape, a little right of centre
      // (the stage list sits on the left)
      const dz = clamp(4.9 / (Math.tan(FOV / 2) * aspect), 8.5, 14), sx = -0.055 * dz * Math.tan(FOV / 2) * aspect * 2;
      const eye1 = [CAM1.eye[0] + sx, CAM1.eye[1] - (12 - dz) * 0.15, CAM1.at[2] + dz], at1 = [CAM1.at[0] + sx, CAM1.at[1], CAM1.at[2]];
      const eye = lerp3(CAM0.eye, eye1, zoom), at = lerp3(CAM0.at, at1, zoom);
      VP = M4.mul(M4.persp(FOV, aspect, 0.1, 100), M4.look(eye, at, [0, 1, 0]));
      const px = canvas.height / (2 * Math.tan(FOV / 2));

      // ----- formation / dissolve
      const formT = state === "off" ? 0 : (now - tForm0) / 1000;
      const formP = state === "off" ? 0 : (reduce ? sm(0, 0.5, formT) : clamp(formT / 2.0, 0, 1));
      if (state === "forming" && formT >= (reduce ? 0.5 : 2.0)) setState("idle");
      const dis = state === "lost" ? (reduce ? sm(0, .5, (now - tDis0) / 1000) : ease((now - tDis0) / 1200)) : 0;
      if (state === "lost" && dis >= 1) { up = null; setState("off"); }
      const boardOn = state !== "off";
      const holoA = boardOn ? (state === "lost" ? 1 - dis : (reduce ? formP : sm(0, 0.6, formP))) : 0;

      // ----- projector base, cone, scan ring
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
        const h = 0.3 + ph * 8.4, rad = lerp(5.1, 8.5, h / 9.5);
        gl.uniformMatrix4fv(P.pts.u.uM, false, M4.tr(0, h, 0, rad, 1, rad)); gl.uniform1f(P.pts.u.uSize, 0.06);
        gl.uniform1f(P.pts.u.uA, holoA * 0.55 * Math.sin(ph * Math.PI) * cutFade * (1 - dim * 0.7));
        bind(gl, P.pts, scanVB); gl.drawArrays(gl.POINTS, 0, scanVB.n);
      }

      // ----- the board
      if (boardOn) {
        const M = M4.ry(angle, 0, BOARD_Y, 0);
        gl.useProgram(P.line.p); gl.uniformMatrix4fv(P.line.u.uVP, false, VP); gl.uniformMatrix4fv(P.line.u.uM, false, M);
        gl.uniform1f(P.line.u.uA, (reduce ? formP : sm(0.65, 1, formP)) * (1 - dis) * cutFade);
        gl.uniform1f(P.line.u.uOpen, open); gl.uniform1f(P.line.u.uDim, dim);
        bind(gl, P.line, lineVB); gl.drawArrays(gl.LINES, 0, lineVB.n);
        gl.useProgram(P.board.p); const u = P.board.u;
        gl.uniformMatrix4fv(u.uVP, false, VP); gl.uniformMatrix4fv(u.uM, false, M);
        gl.uniform1f(u.uForm, state === "lost" ? 2 : (reduce ? formP : formT)); gl.uniform1f(u.uDis, dis); gl.uniform1f(u.uOpen, open);
        gl.uniform1f(u.uPx, px); gl.uniform1f(u.uSize, 0.075); gl.uniform1f(u.uRed, reduce ? 1 : 0); gl.uniform1f(u.uFade, cutFade); gl.uniform1f(u.uDim, dim);
        bind(gl, P.board, boardVB); gl.drawArrays(gl.POINTS, 0, Math.floor(boardVB.n * LEVELS[level]));
      }

      // ----- upload: pixel panel, bits, cores
      let pD = 0, pS = 0, c1 = 0, fcD = 0, fcS = 0;
      if (up && (state === "upload" || state === "failed" || state === "result")) {
        if (panelA > 0.01 && t < 1.6) {
          gl.useProgram(P.sq.p); const u = P.sq.u;
          gl.uniformMatrix4fv(u.uVP, false, VP); gl.uniformMatrix4fv(u.uM, false, ident); gl.uniform1f(u.uPx, px);
          gl.uniform1f(u.uSize, PANEL_S * 0.95); gl.uniform1f(u.uA, panelA * (reduce ? 1 - sm(0.2, 0.7, t) : 1)); gl.uniform1f(u.uMode, 1);
          gl.uniform1f(u.uT, reduce ? 0 : t);
          bind(gl, P.sq, panelVB); gl.drawArrays(gl.POINTS, 0, 784);
        }
        if (bitsA > 0.01 && t < 1.6) {
          gl.useProgram(P.bits.p); const u = P.bits.u;
          gl.activeTexture(gl.TEXTURE0); gl.bindTexture(gl.TEXTURE_2D, tex); gl.uniform1i(u.uTex, 0);
          gl.uniformMatrix4fv(u.uVP, false, VP); gl.uniform3fv(u.uTo, M4.xf(M4.ry(angle, 0, BOARD_Y, 0), [B.usb[0], 0.25, B.usb[1] + 0.1]));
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
          const rise = reduce ? 0 : (1 - sm(T_BITS + 0.5, T_ZOOM, t)) * -1.2;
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
          gl.useProgram(P.line.p); gl.uniformMatrix4fv(P.line.u.uVP, false, VP); gl.uniform1f(P.line.u.uOpen, 0); gl.uniform1f(P.line.u.uDim, 0);
          for (const [c, k] of [[CORE_D, "d"], [CORE_S, "s"]]) {
            gl.uniformMatrix4fv(P.line.u.uM, false, M4.tr(c[0], c[1] + rise, c[2]));
            gl.uniform1f(P.line.u.uA, coreA * cutFade * (k === "d" ? (0.6 + 0.4 * c1) : 0.8)); bind(gl, P.line, coreFrame); gl.drawArrays(gl.LINES, 0, coreFrame.n);
          }
        }
        // ----- overlay: core labels, stage list, bits label, result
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
        const live = state === "upload" || state === "result";
        show(ui.stages, live && t >= T_BITS && t < T_OUT); show(ui.legend, live && t >= T_BITS && t < T_OUT); show(ui.note, live);
        show(ui.bits, live && t < 1.25); if (t < 1.25) place(ui.bits, proj([PANEL_C[0], PANEL_C[1] + 14.5 * PANEL_S, PANEL_C[2]]));
        if (up.data && resA > 0) {
          if (!up.resHTML) up.resHTML = resultHTML(up.data);
          setHTML(ui.res, up.resHTML); show(ui.res, true);
          const from = proj([0, BOARD_Y + 0.5, 0])[1], to = H * 0.06;
          const y = reduce ? to : lerp(from, to, ease(resA));
          ui.res.style.opacity = resA.toFixed(2); ui.res.style.transform = `translate(-50%, ${Math.round(y)}px)`;
        } else show(ui.res, false);
        if (state === "upload" && t >= T_END_D - 1e-6 && !up.data && freeze === null) { setHTML(ui.msg, "Waiting for the board's reply…"); show(ui.msg, true); }
        else if (state === "upload" && up.skip && !up.data) { setHTML(ui.msg, "Waiting for the board's reply…"); show(ui.msg, true); }
        else if (state === "upload") show(ui.msg, false);
      } else {
        for (const e of [ui.lblD, ui.lblS, ui.stages, ui.legend, ui.note, ui.bits, ui.res]) show(e, false);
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
    function finishUpload() { setState("result"); emit("done", up.data); }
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

    canvas.addEventListener("click", () => api.skip());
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
    api._debug = () => ({ state, level, boardDots: boardVB.n, lines: lineVB.n, t: up ? upTime(performance.now()) : null, T_END_S: up ? up.endS : T_END_S,
                          rendering: !!raf,
                          zoom: dbgZoom, angle, hasData: !!(up && up.data) });
    return api;
  }

  // ------------------------------------------------------------------ the prototype page (holo_demo.html)
  function demoPage() {
    const $ = (s) => document.querySelector(s);
    const q = new URLSearchParams(location.search);
    const freezeT = q.has("t") ? Number(q.get("t")) : null;
    const idleShot = q.get("state") === "idle", topShot = q.get("cam") === "top";   // top: straight-down view, for the photo compare
    const reduce = root.matchMedia("(prefers-reduced-motion: reduce)").matches;
    const holo = create($("#holo"), { reduce, freezeT: freezeT !== null && isFinite(freezeT) ? freezeT : null, freezeAngle: idleShot ? (topShot ? 0 : -0.42) : null,
      cam: topShot ? { eye: [0, BOARD_Y + 25, 1.2], at: [0, BOARD_Y, 0] } : undefined });
    const status = $("#h-status");
    const say = (s, err) => { status.textContent = s; status.classList.toggle("err", !!err); };
    const btn = { connect: $("#b-connect"), upload: $("#b-upload"), clear: $("#b-clear"), skip: $("#b-skip"), drop: $("#b-drop"), norep: $("#b-norep") };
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
      const go = () => { pinging = false; connected = true; holo.connect({ instant, angle: idleShot && !topShot ? -0.42 : 0 }); say("Fake ping answered. The board appears…"); refresh(); };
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

  root.GKHOLO = { create, demoPage, buildBoard, CYC, T: { T_BITS, T_ZOOM, T_C1, T_END_S, T_END_D, T_ALL } };
})(window);
