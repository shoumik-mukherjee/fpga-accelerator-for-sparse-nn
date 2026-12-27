// dashboard/js/pipeline.js -- Pipeline page: an animated, step-by-step illustration of the whole-CNN flow (Stage C).
// Every number comes from data/hw.js (window.GK_HW.pipeline and .stagec, written by scripts/export_dash.py) and is
// shown with its badge: design (a constant in the RTL/Python), Vivado report, simulation (xsim log) or computed (arithmetic
// on those). Nothing here is measured on the board: this design has not run on it yet. Hover a badge for its file:line.
// The energy step says "being updated" until GK_HW.stagec.energy has a "total" (shape: energy() in scripts/export_dash.py).
// No libraries: SVG + canvas + CSS 3D transforms. The whole animation is a pure function of the time t, so Play,
// Pause, Step, Restart and the speed control are exact, and prefers-reduced-motion shows still frames.
// Deep link (also used for testing): #/pipeline?step=4&p=0.5 opens step 4 at 50% and pauses. Exposed as window.GKPIPE.
(function (root) {
  "use strict";
  const reduce = root.matchMedia("(prefers-reduced-motion: reduce)").matches;
  const $ = (s, r = document) => r.querySelector(s);
  const W = 1200, H = 620, CX = 600, CY = 300;
  const BL = [755, 120], BW = 390, BH = 300;             // board position and size in the world (px); 130 x 100 mm = 390 x 300
  const TILT_X = 54, TILT_Z = -24;                       // board tilt in the overview
  const F_SW = [290, 215], F_CHIP = [212, 184];          // zoom targets on the board: switches + buttons, FPGA chip
  const S_SW = 1.9, S_CHIP = 16;
  const SW_LABEL = [3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 15, 17, 14, 16, 18];   // sw[i] is printed SW<n> (board/edge_artix7.xdc)

  const esc = (s) => String(s).replace(/&/g, "&amp;").replace(/"/g, "&quot;").replace(/</g, "&lt;");
  // evidence badges: board = seen on the board; vivado = read from a Vivado report/log (power estimates, utilization,
  // timing); sim = from an xsim run; computed = arithmetic on those; design = a constant fixed in the RTL/Python source
  const LABEL = { board: "measured on the board", vivado: "Vivado report", sim: "simulation", computed: "computed", design: "design" };
  const tag = (kind, src) => {
    if (!LABEL[kind]) throw new Error("unknown evidence badge: " + kind);
    return `<span class="mtag ${kind}"${src ? ` title="${esc(src)}"` : ""}>${LABEL[kind]}</span>`;
  };
  const int = (n) => Math.round(n).toLocaleString("en-US");
  const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x));
  const sub = (p, a, b) => clamp((p - a) / (b - a));
  const ease = (x) => (x < .5 ? 2 * x * x : 1 - Math.pow(-2 * x + 2, 2) / 2);
  const lerp = (a, b, x) => a + (b - a) * x;
  const sgnPct = (x) => (x < 0 ? "−" : "+") + Math.abs(x).toFixed(1) + "%";

  // ---------------------------------------------------------------- data (all from GK_HW)
  function facts(hw) {
    const pl = hw && hw.pipeline, sc = hw && hw.stagec;
    if (!pl || !sc) return null;
    const px = pl.image.pixels;
    const D = { pl, sc, px, n: pl.patch.in, cls: pl.classes.names };
    // checksum of the classify frame: sum of the bytes after the A5 marker, mod 256 (edge_phase5.v:16)
    D.chk = (2 + px.reduce((s, v) => s + v, 0)) % 256;
    // drawing order: the ink pixels sorted around their centre, starting at the top, counter-clockwise
    let cx = 0, cy = 0, m = 0;
    px.forEach((v, i) => { if (v) { cx += i % 28; cy += Math.floor(i / 28); m++; } });
    cx /= m || 1; cy /= m || 1;
    D.order = px.map((v, i) => i).filter(i => px[i]).map(i => {
      const x = i % 28, y = Math.floor(i / 28), a = Math.atan2(y - cy, x - cx);
      let k = (-Math.PI / 2 - a) % (2 * Math.PI); if (k < 0) k += 2 * Math.PI;
      return [k, Math.hypot(x - cx, y - cy), i];
    }).sort((a, b) => a[0] - b[0] || a[1] - b[1]).map(r => r[2]);
    // feature maps for the picture (display only), same integer formula as js/cnn.js, dense model
    const C = root.GKCNN, M = root.GK_MODEL;
    if (C && M && M.dense) {
      D.q0 = C.quantInput(px);
      D.c1 = convPre(D.q0, 1, 28, 28, M.dense.conv1, 8);            // 8 x 26 x 26
      D.p1 = pool(D.c1, 8, 26, 26);                                   // 8 x 13 x 13
      D.c2 = convPre(D.p1, 8, 13, 13, M.dense.conv2, 16);            // 16 x 11 x 11 (10 x 10 used)
      const r = C.classify(M, px);
      D.fcin = r.fcDense;
      D.agree = r.scoresDense.every((v, i) => v === pl.scores.dense[i]) && r.scoresSparse.every((v, i) => v === pl.scores.s24[i]);
    }
    // 2:4: which two of every four weights are kept (illustration; the real pattern differs per group)
    const pairs = [[0, 1], [0, 2], [0, 3], [1, 2], [1, 3], [2, 3]];
    D.keep = [];
    for (let g = 0; g < pl.beats.conv2_dense / 4; g++) { const pr = pairs[(g * 5 + 2) % 6]; for (let k = 0; k < 4; k++) D.keep.push(pr.includes(k)); }
    D.kept = D.keep.map((k, i) => (k ? i : -1)).filter(i => i >= 0);
    // the slow, readable part of steps 4-5 starts at the first 2x2 pool window whose patches touch ink
    // (the corner windows are all zero); positions before it are still counted as visited
    const n1 = pl.patch.c1_out, ink = (y, x) => { for (let ky = 0; ky < 3; ky++) for (let kx = 0; kx < 3; kx++) if (px[(y + ky) * 28 + x + kx]) return true; return false; };
    D.i0 = 0;
    for (let i = 0; i < n1 * n1; i += 4) { const [y, x] = posOf(i, n1); if (ink(y, x)) { D.i0 = i; break; } }
    return D;
  }
  function convPre(inp, cin, h, w, L, cout) {
    const oh = h - 2, ow = w - 2, half = Math.pow(2, L.S - 1), div = Math.pow(2, L.S);
    const q = new Int32Array(cout * oh * ow);
    for (let o = 0; o < cout; o++) for (let y = 0; y < oh; y++) for (let x = 0; x < ow; x++) {
      let acc = 0;
      for (let c = 0; c < cin; c++) for (let ky = 0; ky < 3; ky++) for (let kx = 0; kx < 3; kx++)
        acc += inp[c * h * w + (y + ky) * w + x + kx] * L.w[((o * cin + c) * 3 + ky) * 3 + kx];
      const v = Math.floor(((acc + L.B[o]) * L.M + half) / div);
      q[(o * oh + y) * ow + x] = v < 0 ? 0 : v > 127 ? 127 : v;
    }
    return q;
  }
  function pool(q, c, h, w) {
    const ph = h >> 1, pw = w >> 1, p = new Int32Array(c * ph * pw);
    for (let o = 0; o < c; o++) for (let y = 0; y < ph; y++) for (let x = 0; x < pw; x++) {
      const b = (o * h + 2 * y) * w + 2 * x;
      p[(o * ph + y) * pw + x] = Math.max(q[b], q[b + 1], q[b + w], q[b + w + 1]);
    }
    return p;
  }
  // output position i of an n x n conv in 2x2-pool-window order (rtl_nn/patch_gen.v:6-8)
  function posOf(i, n) {
    const nw = n >> 1, w = i >> 2, d = i & 3;
    return [2 * Math.floor(w / nw) + (d >> 1), 2 * (w % nw) + (d & 1)];
  }

  // ---------------------------------------------------------------- 7-segment digits (SVG)
  const SEGR = { a: [5, 1, 18, 5], b: [23, 5, 5, 18], c: [23, 25, 5, 18], d: [5, 42, 18, 5], e: [0, 25, 5, 18], f: [0, 5, 5, 18], g: [5, 21.5, 18, 5] };
  const DIG = { 0: "abcdef", 1: "bc", 2: "abdeg", 3: "abcdg", 4: "bcfg", 5: "acdfg", 6: "acdefg", 7: "abc", 8: "abcdefg", 9: "abcdfg", "-": "g", " ": "" };
  function segSvg(id, cls) {
    let g = "";
    for (let d = 0; d < 4; d++) {
      g += `<g transform="translate(${8 + d * 40} 6)">` + Object.keys(SEGR).map(s => { const r = SEGR[s];
        return `<rect data-s="${s}" x="${r[0]}" y="${r[1]}" width="${r[2]}" height="${r[3]}" rx="2"/>`; }).join("") +
        `<circle data-s="dp" cx="33" cy="45" r="3"/></g>`;
    }
    return `<svg class="seg7 ${cls || ""}" id="${id}" viewBox="0 0 168 60" aria-hidden="true">${g}</svg>`;
  }
  function segSet(el, str, dp) {
    if (!el) return;
    const s = (str + "").padStart(4, " ").slice(-4);
    el.querySelectorAll("g").forEach((g, d) => {
      const on = DIG[s[d]] || "";
      g.querySelectorAll("[data-s]").forEach(r => r.classList.toggle("on", r.dataset.s === "dp" ? dp === d : on.includes(r.dataset.s)));
    });
  }

  // ---------------------------------------------------------------- the world (1200 x 620 px, scaled to fit)
  // the EDGE Artix 7 from above; places = the part outlines of PARTS in js/holo.js, scaled to 390 x 300 px
  function boardHtml() {
    const leds = Array.from({ length: 16 }, (_, i) => `<i class="pb-led" data-k="${15 - i}" style="left:${(47.7 + i * 18.8).toFixed(1)}px"></i>`).join("");
    const sws = Array.from({ length: 16 }, (_, i) => `<i class="pb-sw" data-k="${15 - i}" style="left:${(43.1 + i * 19.4).toFixed(1)}px"><b></b><em>${SW_LABEL[15 - i]}</em></i>`).join("");
    const btn = (n, x, y) => `<i class="pb-btn" data-b="${n}" style="left:${x - 9}px;top:${y - 9}px"></i>`;
    const part = (x, y, w, h, cls = "") => `<i class="pb-part ${cls}" style="left:${x}px;top:${y}px;width:${w}px;height:${h}px"></i>`;
    return `<div class="pb-wrap"><div class="pb-board" id="pb-board" style="left:${BL[0]}px;top:${BL[1]}px;width:${BW}px;height:${BH}px">
        <div class="pb-pcb"></div>
        ${part(4, 1, 32, 48)}${part(93, -6, 44, 40, "metal")}${part(152, -21, 95, 69, "metal")}${part(270, -19, 43, 84, "mod")}${part(334, -20, 48, 75, "mod")}
        ${part(4, 51, 37, 17, "metal")}${part(21, 75, 40, 40)}${part(178, 106, 70, 39)}${part(282, 68, 39, 39, "round")}${part(342, 60, 48, 51, "metal")}${part(351, 118, 49, 38)}${part(367, 159, 18, 75)}
        <i class="pb-usb" id="pb-usb"></i><span class="pb-usbl">U9 USB</span>
        <span class="pb-name">EDGE ARTIX 7</span>
        <div class="pb-chip"><span>ARTIX-7</span><small>XC7A50T</small></div>
        <div class="pb-seg">${segSvg("pb-seg", "small")}</div>
        ${leds}${sws}
        ${btn("U", 310, 158)}${btn("L", 280, 186)}${btn("C", 310, 186)}${btn("R", 345, 186)}${btn("D", 310, 215)}
        <span class="pb-btnl">SW22 = run</span><span class="pb-swl" id="pb-swl">SW7 .. SW3</span>
      </div></div>`;
  }
  // the class as the display shows it: on the left two digits, the right two dark (edge_phase5.v, digits)
  const classDigits = (k) => (k >= 10 ? "1" : " ") + (k % 10) + "  ";

  function worldHtml(D) {
    const pl = D.pl;
    const lanes = (id) => Array.from({ length: pl.lanes.n }, (_, i) =>
      `<div class="pc-lane"><span>lane ${i}</span><i class="pc-mac">×+</i><b class="pc-lbar" id="${id}${i}"></b></div>`).join("");
    const maps = (id, n) => Array.from({ length: n }, (_, i) => `<canvas class="pc-map" id="${id}${i}"></canvas>`).join("");
    const scoreRows = D.cls.map((c, i) => `<div class="pc-sc" id="sc${i}"><span>${esc(c)}</span><div class="pc-scb"><i class="d"></i><i class="s"></i></div></div>`).join("");
    return `
      <div class="pp-scene" id="sc-a">
        <div class="pa-pc">
          <div class="pa-screen">
            <span class="pa-url">dashboard · Demo</span>
            <div class="pa-grid"><canvas id="pa-draw" width="28" height="28"></canvas><i class="pa-lines"></i><i class="pa-pen" id="pa-pen"></i></div>
            <span class="pa-dim">${pl.patch.in} × ${pl.patch.in} pixels, 0–255</span>
          </div>
          <div class="pa-stand"></div>
        </div>
        <div class="pa-frame" id="pa-frame">
          <div class="pa-fb hdr" id="fb-a5"><b>A5</b><small>marker</small></div>
          <div class="pa-fb hdr" id="fb-02"><b>02</b><small>classify</small></div>
          <div class="pa-fb px" id="fb-px"><i id="fb-pxbar"></i><b>${pl.frame.pixels} pixels</b><small>row-major ${pl.patch.in} × ${pl.patch.in}</small></div>
          <div class="pa-fb hdr" id="fb-chk"><b>${D.chk.toString(16).toUpperCase().padStart(2, "0")}</b><small>checksum</small></div>
        </div>
        <div class="pa-count" id="pa-count"></div>
        <svg class="pa-cable" viewBox="0 0 ${W} ${H}" aria-hidden="true"><path id="pa-path" d=""/><path id="pa-path2" d=""/><g id="pa-tok"></g></svg>
        ${boardHtml()}
        <div class="pa-note" id="pa-note"></div>
      </div>

      <div class="pp-scene" id="sc-b">
        <p class="pc-title">Inside the FPGA · xc7a50t</p>
        <div class="pc-img"><canvas id="pc-img" width="28" height="28"></canvas><i class="pc-win" id="pc-win"></i><span>input image</span></div>
        <div class="pc-patch">
          <p class="pc-h">patch_gen<small>im2col</small></p>
          <p class="pc-pos" id="pc-pos"></p>
          <div class="pc-cells" id="pc-cells">${Array.from({ length: 9 }, () => "<i></i>").join("")}</div>
          <p class="pc-ord">2 × 2 pool-window order</p>
        </div>
        <svg class="pc-wires" viewBox="0 0 ${W} ${H}" aria-hidden="true">
          <path d="M236 230 H262"/><path d="M420 230 C 436 230 436 170 452 170"/><path d="M420 230 C 436 230 436 445 452 445"/>
          <path d="M782 170 C 796 170 796 230 812 230"/><path d="M782 445 C 796 445 796 330 812 330"/>
        </svg>
        <div class="pc-core d" id="core-d"><p class="pc-ch">Dense core <small>accel_top</small><em id="st-d"></em></p>${lanes("ld")}<div class="pc-beats" id="bt-d"></div></div>
        <div class="pc-core s" id="core-s"><p class="pc-ch">2:4 core <small>accel24_top</small><em id="st-s"></em></p>${lanes("ls")}<div class="pc-beats" id="bt-s"></div></div>
        <div class="pc-out">
          <div class="pc-panel" id="out-pos"><p class="pc-h">output positions <small>${pl.patch.c1_out} × ${pl.patch.c1_out}</small></p><canvas id="pc-posmap" width="26" height="26"></canvas></div>
          <div class="pc-panel" id="out-c1"><p class="pc-h" id="c1-h"></p><div class="pc-maps c1">${maps("m1_", 8)}</div></div>
          <div class="pc-panel" id="out-c2"><p class="pc-h" id="c2-h"></p><div class="pc-maps c2">${maps("m2_", 16)}</div></div>
          <div class="pc-panel" id="out-fc">
            <p class="pc-h">fc input <small>${pl.net.c2_ch} × 5 × 5 = ${pl.net.fc_in}</small></p>
            <canvas id="pc-fcin" width="80" height="5"></canvas>
            <p class="pc-h">${D.cls.length} scores <small><i class="sw std"></i> dense <i class="sw ours"></i> 2:4</small></p>
            <div class="pc-scores">${scoreRows}</div>
            <div class="pc-disp"><span id="disp-l"></span>${segSvg("pc-seg", "big")}</div>
          </div>
        </div>
      </div>

      <div class="pp-scene" id="sc-c">
        ${!(D.sc.energy && D.sc.energy.total) ? `<div class="pe-wait"><span>Energy per drawing</span><b>being updated</b><small>The Vivado power estimate of this design is not finished yet.</small></div>`
        : `<p class="pe-title">Dynamic energy per inference, per layer</p>
        <div class="pe-leg"><span><i class="sw std"></i>Dense</span><span><i class="sw ours"></i>2:4</span><span class="pe-src">${tag("vivado", D.sc.energy.total.src)}</span></div>
        <canvas class="pe-fx" id="pe-fx" width="${W}" height="${H}"></canvas>
        ${D.sc.energy.layers.map((r, i) => `<div class="pe-row" style="top:${130 + i * 104}px"><span class="pe-n">${r.name}</span>
          <div class="pe-bar d"><i id="pe-d${i}"></i><b id="pe-dv${i}"></b></div><div class="pe-bar s"><i id="pe-s${i}"></i><b id="pe-sv${i}"></b></div></div>`).join("")}
        <div class="pe-tot" id="pe-tot"></div>
        <div class="pe-head" id="pe-head"></div>`}
      </div>`;
  }

  // ---------------------------------------------------------------- steps: duration at 1x (s), caption, draw(p)
  let D = null, T = 0, playing = false, speed = 1, raf = 0, lastTs = 0, cur = -1, k = 1, usbPt = null;
  const STEPS = [
    { id: "draw", dur: 5.5, title: "A digit is drawn" },
    { id: "uart", dur: 8, title: "Over the USB-UART cable" },
    { id: "board", dur: 6.5, title: "On the board" },
    { id: "patch", dur: 7.5, title: "patch_gen: 3 × 3 patches" },
    { id: "conv1", dur: 6.5, title: "conv1 on the dense core, then pool" },
    { id: "conv2", dur: 9, title: "conv2: dense 72 beats vs 2:4 36 beats" },
    { id: "fc", dur: 7.5, title: "pool, fc, 20 scores, the answer" },
    { id: "energy", dur: 8, title: "Energy per inference" }
  ];
  const START = []; let TOTAL = 0;
  STEPS.forEach(s => { START.push(TOTAL); TOTAL += s.dur; });

  function caption(i) {
    const pl = D.pl, sc = D.sc, en = sc.energy, f = pl.frame, br = pl.board_run, b = pl.beats, pa = pl.patch;
    const pe = sc.period, range = (r) => r[0] === r[1] ? String(r[0]) : r[0] + "–" + r[1];
    const d = (v, s) => `<b>${v}</b> ${tag("design", s)}`, sim = (v, s) => `<b>${v}</b> ${tag("sim", s)}`, cp = (v, s) => `<b>${v}</b> ${tag("computed", s)}`;
    return [
      `The Demo page turns a drawing into a ${d(pa.in + " × " + pa.in, pa.c1_src)} grid of ${d(f.pixels, f.src)} pixels, 0–255.
       Shown here: stored image 0 of the board (class “${esc(D.cls[br.label])}”, <code>${esc(pl.image.src)}</code>), so every later value is the real one.`,
      `The pixels are packed into one ${cp(f.bytes, "A5 + 02 + " + f.pixels + " pixels + checksum; " + f.src)}-byte frame: header A5, command 02,
       ${d(f.pixels, f.src)} pixels, checksum ${cp("0x" + D.chk.toString(16).toUpperCase().padStart(2, "0"), "sum of the bytes after A5, mod 256 (" + f.baud_src + ")")}.
       It crosses the USB-UART cable at ${d(int(f.baud), f.baud_src)} baud, 8N1: real time ${cp(f.ms.toFixed(1) + " ms", f.how)}.`,
      `Stand-alone, the five rightmost switches (SW3 to SW7) pick one of the ${d(pl.select.nimg, pl.select.src)} stored images and the centre
       button SW22 runs it; a drawn image arrives over UART instead. Here all five switches are down: stored image 0.`,
      `Inside the FPGA, patch_gen cuts the image into 3 × 3 patches (im2col): ${d(pa.c1_out + " × " + pa.c1_out, pa.c1_src)} output positions,
       ${d(b.conv1, b.src)} values each, visited in 2 × 2 pool-window order ${tag("design", pa.order_src)} so the pool can follow at once.
       There are two memory banks for patches: the next patch is loaded into one while the core computes from the other.`,
      `conv1 on the dense core: ${d(pl.lanes.n, pl.lanes.src)} lanes = ${pl.lanes.n} output channels at once, ${d(b.conv1, b.src)} beats per job,
       and a new job every ${sim(range(pe.conv1) + " cycles", pe.src)}: here loading the patch sets the pace. The dense core runs conv1 for
       both models, first dense, then 2:4. Then 2 × 2 max-pool: ${d(pa.c1_ch + " × " + pa.pool1 + " × " + pa.pool1, pa.c2_src)}.`,
      `conv2 on both cores, same clock. Per job the dense core streams ${d(b.conv2_dense, b.src)} beats, the 2:4 core ${d(b.conv2_s24, b.s24_src)}:
       in every group of 4 weights, 2 are zero and skipped (grey). The next job starts one clock after the last weight read, so a new one starts every
       ${sim(range(pe.conv2_dense) + " vs " + range(pe.conv2_s24) + " cycles", pe.src)}: the 2:4 core does two jobs while the dense core does one.
       ${d(pa.c2_used + " × " + pa.c2_used, pa.c2_src)} positions used, ${d(pl.net.c2_ch, pl.net.src)} channels.`,
      `Pool → ${d(pl.net.fc_in, pl.net.fc_src)} values → fc → ${d(D.cls.length, pl.classes.src)} scores per model; argmax picks the answer:
       the dense model says ${sim("“" + esc(D.cls[br.pred_d]) + "”", br.src)}, the 2:4 model ${sim("“" + esc(D.cls[br.pred_s]) + "”", br.src)}; the scores shown
       are those of the simulated design ${tag("sim", pl.scores.src_d + " and " + pl.scores.src_s + "; matched bit for bit per " + pl.scores.check_src)}.
       With switch SW16 up the display shows microseconds: ${cp(br.us_d + " / " + br.us_s + " µs", br.us_how + " of " + br.src + "; " + pl.us_src)}
       from ${sim(int(br.cyc_d) + " / " + int(br.cyc_s) + " cycles", br.src)} with both models running, which include one more conv1
       (${cp("+" + int(br.extra), "both models " + br.cyc_d + " − one model alone " + sc.latency.dense.cycles + " (" + sc.latency.dense.src + ")")}) because the dense core runs conv1 for both models.`,
      !(en && en.total) ? `The energy of this design is <b>being updated</b>. This design reads no power sensor, so the figure has to come from Vivado's power estimate.`
      : `Dynamic energy per inference (Vivado power estimate): ${en.layers.map(r => `${r.name} ${int(r.dense.nj)} vs ${int(r.s24.nj)} nJ ${tag("vivado", r.table_src)}`).join(", ")}.
       Whole CNN ${cp(sgnPct(en.total.d_pct), "2:4 / dense - 1 on the Vivado energy totals; " + en.total.src)}${en.with_static ? `;
       including static power ${cp(sgnPct(en.with_static.d_pct), en.with_static.how)}` : ""}.`
    ][i];
  }

  // ---- step drawing
  const E = {};                                  // element cache
  function px2(ctx, w, h, val, mask) {           // draw a value map (0..127 or 0..255) as gold-on-dark pixels
    const im = ctx.createImageData(w, h), mx = val.max || 127;
    for (let i = 0; i < w * h; i++) {
      const on = mask ? mask[i] : true, v = on ? val[i] / mx : 0, o = 4 * i;
      im.data[o] = on ? 12 + v * 229 : 9; im.data[o + 1] = on ? 40 + v * 167 : 30; im.data[o + 2] = on ? 33 + v * 81 : 26; im.data[o + 3] = 255;
    }
    ctx.putImageData(im, 0, 0);
  }
  function drawImage(ctx, count) {               // the digit, first `count` pixels of the drawing order
    const im = ctx.createImageData(28, 28), shown = new Uint8Array(784);
    for (let j = 0; j < count && j < D.order.length; j++) shown[D.order[j]] = 1;
    for (let i = 0; i < 784; i++) {
      const v = shown[i] ? D.px[i] / 255 : 0, o = 4 * i;
      im.data[o] = 12 + v * 229; im.data[o + 1] = 40 + v * 167; im.data[o + 2] = 33 + v * 81; im.data[o + 3] = 255;
    }
    ctx.putImageData(im, 0, 0);
  }
  function mapAt(arr, o, n, used, count, n2) {   // map o of an n x n conv, first `count` positions (pool-window order)
    const w = used, val = new Int32Array(w * w), mask = new Uint8Array(w * w);
    for (let i = 0; i < count; i++) { const [y, x] = posOf(i, used); val[y * w + x] = arr[(o * n2 + y) * n2 + x]; mask[y * w + x] = 1; }
    return [val, mask];
  }
  function camBoard(F, s, tilt, move) {
    const b = E.board; if (!b) return;
    const tx = (CX - BL[0] - F[0]) * move, ty = (CY - BL[1] - F[1]) * move;
    b.style.transformOrigin = `${F[0]}px ${F[1]}px`;
    b.style.transform = `translate(${tx}px, ${ty}px) rotateX(${TILT_X * tilt}deg) rotateZ(${TILT_Z * tilt}deg) scale(${s})`;
  }
  function scene(a, b, c) {
    E.a.style.opacity = a; E.a.style.visibility = a > 0 ? "visible" : "hidden";
    E.b.style.opacity = b; E.b.style.visibility = b > 0 ? "visible" : "hidden";
    E.c.style.opacity = c; E.c.style.visibility = c > 0 ? "visible" : "hidden";
  }
  function panels(which) { ["out-pos", "out-c1", "out-c2", "out-fc"].forEach(id => { $("#" + id).hidden = id !== which; }); }
  function lanesOn(pfx, on, phase) {
    for (let i = 0; i < D.pl.lanes.n; i++) {
      const el = $("#" + pfx + i);
      el.style.setProperty("--a", on ? (0.45 + 0.55 * Math.abs(Math.sin(phase + i * 0.7))).toFixed(2) : 0);
      el.classList.toggle("on", !!on);
    }
  }
  function beats(id, n, cur, keep) {
    const el = $("#" + id);
    if (el.childElementCount !== n || (el.dataset.k || "") !== (keep ? "k" : "")) {
      el.innerHTML = Array.from({ length: n }, (_, i) => `<i class="${keep && !keep[i] ? "zero" : ""}${i % 4 === 3 ? " g4" : ""}"></i>`).join("");
      el.dataset.k = keep ? "k" : "";
    }
    const cells = el.children;
    for (let i = 0; i < n; i++) { cells[i].classList.toggle("done", cur.done(i)); cells[i].classList.toggle("now", cur.now(i)); }
  }
  function setWindow(y, x) {
    E.win.style.opacity = 1;
    E.win.style.transform = `translate(${x * 7}px, ${y * 7}px)`;
    const cells = E.cells.children;
    for (let ky = 0; ky < 3; ky++) for (let kx = 0; kx < 3; kx++) {
      const v = D.q0 ? D.q0[(y + ky) * 28 + x + kx] : D.px[(y + ky) * 28 + x + kx];
      const c = cells[ky * 3 + kx]; c.textContent = v; c.style.setProperty("--v", (v / 127).toFixed(2));
    }
    $("#pc-pos").textContent = `(y, x) = (${y}, ${x})`;
  }

  const DRAW = {
    draw(p) {
      scene(1, 0, 0); camBoard(F_SW, 1, 1, 0);
      const n = Math.floor(ease(sub(p, .05, .85)) * D.order.length);
      drawImage(E.draw, n);
      const last = D.order[Math.max(0, n - 1)];
      E.pen.style.opacity = n > 0 && n < D.order.length ? 1 : 0;
      E.pen.style.transform = `translate(${(last % 28) * 8}px, ${Math.floor(last / 28) * 8}px)`;
      E.frame.style.opacity = 0; E.count.innerHTML = ""; cable(0, 0); segSet(E.pbseg, "", -1); boardLeds(0, 0);
      E.note.innerHTML = "";
    },
    uart(p) {
      scene(1, 0, 0); camBoard(F_SW, 1, 1, 0);
      drawImage(E.draw, D.order.length); E.pen.style.opacity = 0;
      E.frame.style.opacity = sub(p, 0, .12);
      const q = sub(p, .15, .92), nb = D.pl.frame.bytes, sent = Math.floor(q * nb);
      $("#fb-a5").classList.toggle("sent", sent >= 1); $("#fb-02").classList.toggle("sent", sent >= 2);
      $("#fb-chk").classList.toggle("sent", sent >= nb);
      $("#fb-pxbar").style.width = (100 * clamp((sent - 2) / D.pl.frame.pixels)).toFixed(1) + "%";
      E.count.innerHTML = `byte <b>${int(sent)}</b> / ${int(nb)} ${tag("computed", D.pl.frame.src)}
        <span>real time <b>${(q * D.pl.frame.ms).toFixed(1)}</b> of ${D.pl.frame.ms.toFixed(1)} ms ${tag("computed", D.pl.frame.how)}</span>`;
      cable(1, q * nb); boardLeds(sent > 0 && sent < nb ? 1 : 0, 0); segSet(E.pbseg, "", -1);
      E.note.innerHTML = "";
    },
    board(p) {
      scene(1, 0, 0);
      const z = ease(sub(p, 0, .45));
      camBoard(F_SW, lerp(1, S_SW, z), 1 - z, z);
      E.frame.style.opacity = 1 - sub(p, 0, .2); E.count.innerHTML = ""; cable(1 - sub(p, 0, .2), -1);
      const swOn = sub(p, .45, .55) > 0, press = p > .62 && p < .74;
      E.board.querySelectorAll(".pb-sw").forEach(s => s.classList.toggle("pick", swOn && Number(s.dataset.k) <= 4));
      $("#pb-swl").style.opacity = swOn ? 1 : 0;
      const bc = E.board.querySelector('[data-b="C"]'); bc.classList.toggle("press", press); bc.classList.toggle("hint", p > .55);
      boardLeds(0, p > .74 ? 1 : 0); segSet(E.pbseg, "", -1);
      E.note.innerHTML = p > .45 ? `<b>SW3 to SW7 down</b> → stored image 0 · centre button <b>SW22</b> runs it` : "";
    },
    patch(p) {
      const z = ease(sub(p, 0, .4));
      camBoard([lerp(F_SW[0], F_CHIP[0], z), lerp(F_SW[1], F_CHIP[1], z)], lerp(S_SW, S_CHIP, z), 0, 1);
      const f = sub(p, .3, .45);
      scene(1 - f, f, 0); E.note.innerHTML = ""; boardLeds(0, 1);
      panels("out-pos");
      E.coreS.classList.add("idle"); E.coreD.classList.remove("idle");
      $("#st-d").textContent = ""; $("#st-s").textContent = "";
      lanesOn("ld", 0, 0); lanesOn("ls", 0, 0);
      beats("bt-d", 0, { done: () => false, now: () => false }); beats("bt-s", 0, { done: () => false, now: () => false });
      const q = sub(p, .45, 1), n = D.pl.patch.c1_out, tot = n * n;
      const a = D.i0 + 8, i = q < .6 ? D.i0 + Math.floor(q / .6 * 8) : Math.min(tot - 1, a + Math.floor(Math.pow((q - .6) / .4, 2) * (tot - a)));
      const [y, x] = posOf(i, n); setWindow(y, x);
      const mask = new Uint8Array(tot); for (let j = 0; j <= i; j++) { const [yy, xx] = posOf(j, n); mask[yy * n + xx] = 1; }
      const val = new Int32Array(tot).fill(90); val.max = 127; px2(E.posmap, n, n, val, mask);
    },
    conv1(p) {
      scene(0, 1, 0); panels("out-c1"); boardLeds(0, 1);
      E.coreS.classList.add("idle"); E.coreD.classList.remove("idle");
      const n = D.pl.patch.c1_out, tot = n * n, nb = D.pl.beats.conv1, q = sub(p, 0, .8);
      let pos, beat;                                    // the dense model's conv1: one job per output position
      if (q < .45) { const kk = Math.floor(q / .45 * 6 * nb); pos = D.i0 + Math.floor(kk / nb); beat = kk % nb; }
      else { const a = D.i0 + 6; pos = Math.min(tot - 1, a + Math.floor(Math.pow((q - .45) / .55, 1.4) * (tot - a))); beat = Math.floor(q * 4000) % nb; }
      if (p >= .8) { pos = tot - 1; beat = nb - 1; }
      const [y, x] = posOf(pos, n); setWindow(y, x);
      const live = p < .8;
      lanesOn("ld", live, beat); lanesOn("ls", 0, 0);
      $("#st-d").textContent = live ? `conv1, dense model · beat ${beat + 1}/${nb}` : "conv1 done, the same again for 2:4";
      $("#st-s").textContent = "idle: conv1 of both models runs on the dense core";
      beats("bt-d", nb, { done: (i) => live && i < beat, now: (i) => live && i === beat }); beats("bt-s", 0, { done: () => false, now: () => false });
      const pooled = p >= .85;
      $("#c1-h").innerHTML = pooled ? `pool → ${D.pl.patch.c1_ch} × ${D.pl.patch.pool1} × ${D.pl.patch.pool1}` : `conv1 → ${D.pl.patch.c1_ch} × ${n} × ${n} <small>dense model shown</small>`;
      for (let o = 0; o < 8; o++) {
        const cv = $("#m1_" + o), ctx = cv.getContext("2d");
        if (!D.c1) continue;
        if (pooled) { cv.width = cv.height = 13; const v = D.p1.subarray(o * 169, o * 169 + 169); px2(ctx, 13, 13, v); }
        else { cv.width = cv.height = n; const [v, mk] = mapAt(D.c1, o, n, n, pos + 1, n); px2(ctx, n, n, v, mk); }
      }
    },
    conv2(p) {
      scene(0, 1, 0); panels("out-c2"); boardLeds(0, 1);
      E.coreS.classList.remove("idle"); E.coreD.classList.remove("idle");
      const b = D.pl.beats, used = D.pl.patch.c2_used, tot = used * used;
      // clock by clock: one dense job (72 beats + 1 empty) next to two 2:4 jobs (36 beats + 1 empty each); shortest job distances
      const pd = D.sc.period.conv2_dense[0], ps = D.sc.period.conv2_s24[0];
      const clk = Math.min(pd - 1, Math.floor(sub(p, 0, .6) * pd)), bd = Math.min(clk, b.conv2_dense), bs = Math.min(clk % ps, b.conv2_s24);
      const single = p < .6;
      if (single) {
        const ks = D.kept[Math.min(bs, D.kept.length - 1)];
        beats("bt-d", b.conv2_dense, { done: (i) => i < bd, now: (i) => i === bd });
        beats("bt-s", b.conv2_dense, { done: (i) => D.keep[i] && D.kept.indexOf(i) < bs, now: (i) => bs < b.conv2_s24 && i === ks }, D.keep);
        lanesOn("ld", bd < b.conv2_dense, bd); lanesOn("ls", bs < b.conv2_s24, bs);
        const st = (job, n, len) => n < len ? `conv2 job ${job} · beat ${n + 1}/${len}` : `conv2 job ${job} read · next one starts`;
        $("#st-d").textContent = st(1, bd, b.conv2_dense);
        $("#st-s").textContent = st(1 + Math.floor(clk / ps), bs, b.conv2_s24);
      } else {
        const ph = Math.floor(p * 3000);
        beats("bt-d", b.conv2_dense, { done: () => true, now: (i) => i === ph % b.conv2_dense });
        beats("bt-s", b.conv2_dense, { done: (i) => D.keep[i], now: (i) => i === D.kept[ph % b.conv2_s24] }, D.keep);
        const run = p < .92; lanesOn("ld", run, ph); lanesOn("ls", run, ph);
        $("#st-d").textContent = run ? "conv2, all positions" : "conv2 done"; $("#st-s").textContent = run ? "conv2, all positions" : "conv2 done";
      }
      const count = single ? 0 : Math.min(tot, Math.floor(sub(p, .6, .9) * tot) + 1);
      const pooled = p >= .93;
      $("#c2-h").innerHTML = pooled ? `pool → ${D.pl.net.c2_ch} × 5 × 5 = ${D.pl.net.fc_in}`
        : `conv2 → ${D.pl.net.c2_ch} × ${used} × ${used} <small>dense model shown</small>`;
      for (let o = 0; o < 16; o++) {
        const cv = $("#m2_" + o), ctx = cv.getContext("2d");
        if (!D.c2) continue;
        if (pooled && D.fcin) { cv.width = cv.height = 5; const v = Int32Array.from(D.fcin.slice(o * 25, o * 25 + 25)); px2(ctx, 5, 5, v); }
        else { cv.width = cv.height = used; const [v, mk] = mapAt(D.c2, o, 11, used, count, 11); px2(ctx, used, used, v, mk); }
      }
      // conv2 reads the pooled conv1 maps (8 x 13 x 13), not the image: the patch box shows channel 0 of its 8 x 3 x 3 patch
      const [y, x] = posOf(single ? 0 : Math.max(0, count - 1), used);
      E.win.style.opacity = 0;
      const cells = E.cells.children;
      for (let ky = 0; ky < 3; ky++) for (let kx = 0; kx < 3; kx++) {
        const v = D.p1 ? D.p1[(y + ky) * 13 + x + kx] : 0, c = cells[ky * 3 + kx];
        c.textContent = v; c.style.setProperty("--v", (v / 127).toFixed(2));
      }
      $("#pc-pos").textContent = `conv2 (y, x) = (${y}, ${x}) · ch 0 of ${D.pl.patch.c1_ch}`;
    },
    fc(p) {
      scene(0, 1, 0); panels("out-fc"); boardLeds(0, p < .6 ? 1 : 0); E.win.style.opacity = 0;
      Array.from(E.cells.children).forEach(c => { c.textContent = ""; c.style.setProperty("--v", 0); });
      $("#pc-pos").textContent = `fc reads the ${D.pl.net.fc_in} pooled values`;
      E.coreS.classList.remove("idle"); E.coreD.classList.remove("idle");
      const run = p > .1 && p < .3, ph = Math.floor(p * 2000);
      lanesOn("ld", run, ph); lanesOn("ls", run, ph);
      beats("bt-d", 0, { done: () => false, now: () => false }); beats("bt-s", 0, { done: () => false, now: () => false });
      $("#st-d").textContent = run ? `fc: ${D.pl.net.fc_in} → ${D.cls.length} scores` : p >= .3 ? "scores ready" : "";
      $("#st-s").textContent = $("#st-d").textContent;
      if (D.fcin) { const v = new Int32Array(400); for (let o = 0; o < 16; o++) for (let y = 0; y < 5; y++) for (let x = 0; x < 5; x++) v[y * 80 + o * 5 + x] = D.fcin[o * 25 + y * 5 + x];
        const mk = new Uint8Array(400).fill(p > .05 ? 1 : 0); px2(E.fcin, 80, 5, v, mk); }
      const g = ease(sub(p, .3, .6)), sd = D.pl.scores.dense, ss = D.pl.scores.s24;
      const mx = Math.max(...sd.map(Math.abs), ...ss.map(Math.abs));
      const best = D.pl.board_run.pred_d, hi = p > .62;
      D.cls.forEach((c, i) => {
        const row = $("#sc" + i), [bd, bs] = row.querySelectorAll(".pc-scb i");
        const put = (el, v) => { const w = 50 * Math.abs(v) / mx * g; el.style.width = w + "%"; el.style.left = v >= 0 ? "50%" : (50 - w) + "%"; };
        put(bd, sd[i]); put(bs, ss[i]); row.classList.toggle("best", hi && i === best);
      });
      const br = D.pl.board_run;
      if (p < .7) { segSet(E.seg, "", -1); $("#disp-l").innerHTML = "7-segment display"; }
      else if (p < .8) { segSet(E.seg, classDigits(br.pred_d), -1); $("#disp-l").innerHTML = "SW16 down: class"; }
      else if (p < .9) { segSet(E.seg, String(br.us_d).padStart(4, "0"), -1); $("#disp-l").innerHTML = "SW16 up, SW18 down: dense, µs"; }
      else { segSet(E.seg, String(br.us_s).padStart(4, "0"), 3); $("#disp-l").innerHTML = "SW16 and SW18 up: 2:4 (point lit), µs"; }
    },
    energy(p) {
      const f = sub(p, 0, .12); scene(0, 1 - f, f);
      if (!E.fx) return;                                  // no energy result yet: the scene holds only "being updated"
      const L = D.sc.energy.layers, mx = Math.max(...L.map(r => Math.max(r.dense.nj, r.s24.nj)));
      const ctx = E.fx; ctx.clearRect(0, 0, W, H);
      L.forEach((r, i) => {
        const g = ease(sub(p, .1 + i * .2, .3 + i * .2));
        const wd = 640 * r.dense.nj / mx * g, ws = 640 * r.s24.nj / mx * g;
        $("#pe-d" + i).style.width = wd + "px"; $("#pe-s" + i).style.width = ws + "px";
        $("#pe-dv" + i).innerHTML = g > 0 ? `${int(r.dense.nj * g)} nJ` : "";
        $("#pe-sv" + i).innerHTML = g > 0 ? `${int(r.s24.nj * g)} nJ` + (g >= 1 ? ` <em>${sgnPct(r.d_pct)}</em>` : "") : "";
        if (g > 0 && g < 1) particles(ctx, 130 + i * 104, wd, ws, p * 60 + i);
      });
      const tg = sub(p, .72, .8), hg = sub(p, .82, .9), en = D.sc.energy;
      E.tot.style.opacity = tg; E.head.style.opacity = hg;
      E.tot.innerHTML = `Total: dense <b>${int(en.total.dense)}</b> nJ, 2:4 <b>${int(en.total.s24)}</b> nJ ${tag("vivado", en.total.src)}`;
      E.head.innerHTML = `<b>${sgnPct(en.total.d_pct)}</b><span>dynamic energy per inference, 2:4 vs dense ${tag("computed", "2:4 / dense - 1 on the Vivado energy totals; " + en.total.src)}<br>
        <small>${en.with_static ? `including static power ${sgnPct(en.with_static.d_pct)} ${tag("computed", en.with_static.how)}` : ""}</small></span>`;
    }
  };
  // energy particles: dots flowing into the growing bars (positions are a pure function of the phase)
  function particles(ctx, top, wd, ws, ph) {
    for (let j = 0; j < 18; j++) {
      const u = ((ph * 0.6 + j / 18) % 1);
      [[top + 11, wd, "rgba(120,180,235,.95)"], [top + 41, ws, "rgba(241,207,114,.95)"]].forEach(([y, w, col]) => {
        const x = 170 + u * w, yy = y + Math.sin(j * 1.7 + ph) * 6;
        ctx.fillStyle = col; ctx.beginPath(); ctx.arc(x, yy, 2.2, 0, 7); ctx.fill();
      });
    }
  }
  function boardLeds(rx, busy) {
    if (!E.board) return;
    E.board.querySelectorAll(".pb-led").forEach(l => { const k = Number(l.dataset.k); l.classList.toggle("on", (k === 10 && !!rx) || (k === 12 && !!busy)); });
  }
  // the cable from the PC to the board's USB port; bytes travel on it as small tokens
  function cable(op, pos) {
    const pth = E.path;
    if (!usbPt) measureUsb();
    const a = [440, 300], z = usbPt || [800, 160];
    const d = `M${a[0]} ${a[1]} C ${a[0] + 130} ${a[1] + 40}, ${z[0] - 160} ${z[1] + 120}, ${z[0]} ${z[1]}`;
    pth.setAttribute("d", d); $("#pa-path2").setAttribute("d", d);
    E.cableSvg.style.opacity = op;
    const g = E.tok; g.innerHTML = "";
    if (pos < 0 || !op) return;
    const len = pth.getTotalLength(), nb = D.pl.frame.bytes;
    let html = "";
    for (let j = 0; j < 22; j++) {
      const bi = Math.floor(pos) - j * 3;
      if (bi < 0 || bi >= nb) continue;
      const u = clamp((pos - bi) / 66), pt = pth.getPointAtLength(u * len);
      const cls = bi < 2 || bi === nb - 1 ? "h" : "p";
      html += `<rect class="${cls}" x="${(pt.x - 5).toFixed(1)}" y="${(pt.y - 5).toFixed(1)}" width="10" height="10" rx="2"/>`;
    }
    g.innerHTML = html;
  }
  function measureUsb() {
    const u = $("#pb-usb"), w = E.world;
    if (!u || !w) return;
    const save = E.board.style.transform, saveO = E.board.style.transformOrigin;
    camBoard(F_SW, 1, 1, 0);
    const r = u.getBoundingClientRect(), wr = w.getBoundingClientRect();
    E.board.style.transform = save; E.board.style.transformOrigin = saveO;
    if (r.width) usbPt = [(r.left + r.width / 2 - wr.left) / k, (r.top + r.height / 2 - wr.top) / k];
  }

  // ---------------------------------------------------------------- timeline
  function stepAt(t) { let i = STEPS.length - 1; while (i > 0 && t < START[i]) i--; return i; }
  function render() {
    const i = stepAt(T);
    let p = clamp((T - START[i]) / STEPS[i].dur);
    if (reduce) p = 1;                                  // reduced motion: the finished frame of each step, no movement
    if (i !== cur) {
      cur = i;
      E.cap.innerHTML = `<p class="pp-cap-h"><b>${i + 1}</b>/${STEPS.length} · ${STEPS[i].title}</p><p>${caption(i)}</p>`;
      document.querySelectorAll(".pp-prog button").forEach((b, j) => { b.classList.toggle("on", j === i); b.classList.toggle("past", j < i); b.setAttribute("aria-current", j === i ? "step" : "false"); });
    }
    E.fill.style.width = (100 * T / TOTAL).toFixed(2) + "%";
    E.wire.forEach(w => { w.style.strokeDashoffset = reduce ? 0 : (-T * 40).toFixed(1); });
    DRAW[STEPS[i].id](p);
  }
  function loop(ts) {
    raf = 0;
    if (!playing) return;
    const dt = lastTs ? Math.min(.1, (ts - lastTs) / 1000) : 0; lastTs = ts;
    T = Math.min(TOTAL, T + dt * speed);
    if (T >= TOTAL) { setPlaying(false); }
    render();
    if (playing) raf = requestAnimationFrame(loop);
  }
  function setPlaying(on) {
    playing = on; lastTs = 0;
    const b = $("#pp-play");
    if (b) { b.textContent = on ? "Pause" : (T >= TOTAL ? "Replay" : "Play"); b.setAttribute("aria-pressed", on); }
    if (on && !raf) raf = requestAnimationFrame(loop);
  }
  function play() { if (T >= TOTAL) T = 0; setPlaying(!playing); render(); }
  function step(dir) {
    setPlaying(false);
    const i = stepAt(T);
    // forward: the start of the next step (reduced motion: its finished frame); back: the start of this or the previous step
    T = dir > 0 ? (i < STEPS.length - 1 ? START[i + 1] : TOTAL - 1e-6) : (T - START[i] > .25 ? START[i] : START[Math.max(0, i - 1)]);
    render();
  }
  function restart() { T = 0; cur = -1; render(); setPlaying(!reduce); }
  function jump(i) { setPlaying(false); T = START[i]; render(); }
  function setSpeed(s) {
    speed = s;
    document.querySelectorAll(".pp-speed button").forEach(b => b.setAttribute("aria-pressed", Number(b.dataset.s) === s));
  }
  function fit() {
    const st = $("#pp-stage"); if (!st || !E.world) return;
    k = st.clientWidth / W;
    E.world.style.transform = `scale(${k})`;
    usbPt = null; render();
  }

  // ---------------------------------------------------------------- page
  const page = {
    render() {
      const hw = root.GK_HW;
      D = facts(hw);
      if (!D) {
        return `<section class="page pp"><p class="kicker">Pipeline</p><h1 class="pp-title">No whole-CNN data loaded.</h1>
          <p class="hw-lead">This page reads <code>dashboard/data/hw.js</code>. In the project folder run <code>python scripts/export_dash.py</code>, then reload.</p></section>`;
      }
      const lat = D.sc.latency;
      return `
      <section class="page pp" aria-labelledby="pp-title">
        <div class="pp-top">
          <p class="kicker">Pipeline · the whole CNN on the FPGA design</p>
          <h1 class="pp-title" id="pp-title">From a drawing to an answer, step by step.</h1>
        </div>
        <p class="pp-banner" role="note">Illustration of the designed flow. Slowed down: one model alone takes
          <b>${lat.dense.ms.toFixed(3)} ms</b> (dense) / <b>${lat.s24.ms.toFixed(3)} ms</b> (2:4) ${tag("sim", lat.dense.src + ", " + lat.s24.src + "; cycles x 10 ns")}.
          In the board design both models share the chip. This bitstream has not run on the EDGE board yet; the live board link is on the Demo page.</p>
        <div class="pp-stage" id="pp-stage" role="img" aria-label="Animated illustration of the whole-CNN flow; the caption below describes each step">
          <div class="pp-world" id="pp-world" style="width:${W}px;height:${H}px">${worldHtml(D)}</div>
        </div>
        <div class="pp-bar">
          <div class="pp-ctl">
            <button class="btn btn-sm" id="pp-play" type="button" aria-pressed="false">Play</button>
            <button class="btn btn-ghost btn-sm" id="pp-step" type="button">Step</button>
            <button class="btn btn-ghost btn-sm" id="pp-restart" type="button">Restart</button>
            <div class="pp-speed" role="group" aria-label="Speed">${[0.5, 1, 2].map(s => `<button type="button" data-s="${s}" aria-pressed="${s === 1}">${s}×</button>`).join("")}</div>
          </div>
          <div class="pp-prog" role="group" aria-label="Steps"><i class="pp-fill" id="pp-fill"></i>
            ${STEPS.map((s, i) => `<button type="button" data-i="${i}" style="flex:${s.dur}" title="${i + 1}. ${esc(s.title)}"><span>${i + 1}</span></button>`).join("")}</div>
        </div>
        <div class="pp-cap" id="pp-cap" aria-live="polite"></div>
        <p class="hw-foot">Space plays or pauses, the arrow keys step.${reduce ? " Reduced motion is on: each step is shown as a still frame." : ""}
          Feature maps are computed in this browser from the same integer model (dense model shown); scores are those of the simulated design.
          ${D.agree ? "This browser's model gives the same 40 scores." : D.agree === false ? "Warning: this browser's model gives other scores, so data/model.js and data/hw.js come from different weights." : ""}</p>
      </section>`;
    },
    enter() {
      if (!D) return null;
      E.world = $("#pp-world"); E.a = $("#sc-a"); E.b = $("#sc-b"); E.c = $("#sc-c");
      E.board = $("#pb-board"); E.pbseg = $("#pb-seg"); E.seg = $("#pc-seg");
      E.draw = $("#pa-draw").getContext("2d"); E.pen = $("#pa-pen"); E.frame = $("#pa-frame"); E.count = $("#pa-count"); E.note = $("#pa-note");
      E.path = $("#pa-path"); E.tok = $("#pa-tok"); E.cableSvg = $(".pa-cable");
      E.win = $("#pc-win"); E.cells = $("#pc-cells"); E.posmap = $("#pc-posmap").getContext("2d"); E.fcin = $("#pc-fcin").getContext("2d");
      E.coreD = $("#core-d"); E.coreS = $("#core-s"); const fx = $("#pe-fx"); E.fx = fx ? fx.getContext("2d") : null; E.tot = $("#pe-tot"); E.head = $("#pe-head");
      E.cap = $("#pp-cap"); E.fill = $("#pp-fill"); E.wire = Array.from(document.querySelectorAll(".pc-wires path"));
      const im = $("#pc-img").getContext("2d"); drawImage(im, D.order.length);
      $("#pp-play").addEventListener("click", play);
      $("#pp-step").addEventListener("click", () => step(1));
      $("#pp-restart").addEventListener("click", restart);
      document.querySelectorAll(".pp-speed button").forEach(b => b.addEventListener("click", () => setSpeed(Number(b.dataset.s))));
      document.querySelectorAll(".pp-prog button").forEach(b => b.addEventListener("click", () => jump(Number(b.dataset.i))));
      cur = -1; T = 0; setSpeed(speed);
      // deep link: #/pipeline?step=N&p=x (1-based step, 0..1) -> paused there
      const qs = new URLSearchParams((location.hash.split("?")[1]) || "");
      const sN = Number(qs.get("step"));
      fit();
      if (sN >= 1 && sN <= STEPS.length) { T = START[sN - 1] + clamp(Number(qs.get("p") || 0), 0, .9999) * STEPS[sN - 1].dur; render(); setPlaying(false); }
      else setPlaying(!reduce);
      return null;
    },
    leave() { setPlaying(false); if (raf) cancelAnimationFrame(raf); raf = 0; cur = -1; },
    key(e) {
      if (!D) return;
      if (e.key === " ") { e.preventDefault(); play(); }
      else if (e.key === "ArrowRight") step(1);
      else if (e.key === "ArrowLeft") step(-1);
    },
    resize: fit
  };
  page.captionsHTML = () => (D ? STEPS.map((_, i) => caption(i)) : []);   // offline tests (scripts/test_dashboard_v4.js)
  root.GKPIPE = page;
})(window);
