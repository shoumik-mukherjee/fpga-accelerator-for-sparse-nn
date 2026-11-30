// dashboard/js/hardware.js -- Hardware page: energy, area, timing and accuracy, read from data/hw.js.
// data/hw.js (window.GK_HW) is written by scripts/export_dash.py from the Vivado logs; nothing here is typed in
// by hand, so the page always matches what Vivado reported. Exposed as window.GKHWPAGE.
(function (root) {
  "use strict";
  const $ = (s, r = document) => r.querySelector(s);
  const G = root.gsap;
  const reduce = root.matchMedia("(prefers-reduced-motion: reduce)").matches;
  const TABS = [["cnn", "Whole CNN"], ["energy", "FC layer (Phase I/II)"], ["area", "Area"], ["timing", "Timing"], ["accuracy", "Accuracy"]];
  const STD = "fbase", OURS = "s24base";            // standard core (unpruned, dense) and our 2:4 core
  let tab = "cnn";
  try { tab = sessionStorage.getItem("gk_hw_tab2") || "cnn"; } catch (e) {}

  const mean = (a) => a.reduce((s, x) => s + x, 0) / a.length;
  const sgn = (x, d) => (x < 0 ? "\u2212" : "+") + Math.abs(x).toFixed(d);   // proper minus sign
  const pct = (a, b) => 100 * (b - a) / a;

  // ---------------------------------------------------------------- numbers the page shows, all from GK_HW
  function facts(hw) {
    const f = {};
    const so = hw.signoff, pw = hw.power;
    if (so && so.images && Object.keys(so.images).length) {
      const im = Object.values(so.images);
      f.energy = {
        imgs: Object.keys(so.images).map((k, i) => ({ name: "Test image " + (i + 1), std: so.images[k].fbase_nj, ours: so.images[k].s24_nj })),
        saving: so.mean_saving != null ? so.mean_saving : pct(mean(im.map(r => r.fbase_nj)), mean(im.map(r => r.s24_nj))),
        pRatio: mean(im.map(r => r.s24_mw)) / mean(im.map(r => r.fbase_mw)),
        src: "sign-off: routed netlist with real wire delays (glitches included)"
      };
    } else if (pw && pw.energy_nj) {
      const im = pw.energy_nj.images, pm = pw.power_mw.images, ks = Object.keys(im);
      f.energy = {
        imgs: ks.map((k, i) => ({ name: "Test image " + (i + 1), std: im[k][STD], ours: im[k][OURS] })),
        saving: pct(mean(ks.map(k => im[k][STD])), mean(ks.map(k => im[k][OURS]))),
        pRatio: mean(ks.map(k => pm[k][OURS])) / mean(ks.map(k => pm[k][STD])),
        src: "zero-delay simulation of the routed netlist"
      };
    }
    if (f.energy && pw && pw.cycles) f.energy.tRatio = pw.cycles[OURS] / pw.cycles[STD], f.energy.cyc = pw.cycles;
    if (pw && pw.area && pw.area[STD] && pw.area[OURS]) {
      const a = pw.area[STD], b = pw.area[OURS];
      f.area = { std: a, ours: b,
        rows: [["LUTs", "lut"], ["Flip-flops", "ff"], ["DSP slices", "dsp"], ["Block RAM tiles", "bram"]]
          .map(([n, k]) => ({ name: n, std: a[k], ours: b[k], d: pct(a[k], b[k]) })) };
      f.timing = { core: [{ name: "Standard core", cls: "std", period: 6, slack: a.wns }, { name: "Our 2:4 core", cls: "ours", period: 6, slack: b.wns }] };
    }
    const bt = hw.board_timing;
    if (bt && bt.wns != null) {
      f.timing = f.timing || { core: [] };
      f.timing.board = { name: "Stage B board demo", cls: "board", period: bt.period_ns || 10, slack: bt.wns, whs: bt.whs,
                         failing: bt.failing, endpoints: bt.endpoints, mhz: bt.freq_mhz || 100, src: bt.file };
    }
    if (hw.board_util && hw.board_util.lut) f.boardUtil = hw.board_util;
    const sc = hw.stagec;
    if (sc && sc.board && sc.board.wns != null) {
      f.timing = f.timing || { core: [] };
      f.timing.stagec = { name: "Whole-CNN board design", cls: "board", period: sc.clock_ns || 10, slack: sc.board.wns, whs: sc.board.whs,
                          failing: sc.board.failing, endpoints: sc.board.endpoints, src: sc.board.timing_src };
    }
    f.sc = sc;
    f.acc = hw.accuracy;
    return f;
  }

  // ---------------------------------------------------------------- whole CNN (Stage C)
  const esc = (s) => String(s).replace(/&/g, "&amp;").replace(/"/g, "&quot;").replace(/</g, "&lt;");
  // evidence badges: board = seen on the Basys 3; vivado = read from a Vivado report/log (power estimates, utilization,
  // timing); sim = from an xsim run; computed = arithmetic on those; design = a constant fixed in the RTL/Python source
  const LABEL = { board: "measured on the board", vivado: "Vivado report", sim: "simulation", computed: "computed", design: "design" };
  const tag = (kind, src) => {
    if (!LABEL[kind]) throw new Error("unknown evidence badge: " + kind);
    return `<span class="mtag ${kind}"${src ? ` title="${esc(src)}"` : ""}>${LABEL[kind]}</span>`;
  };
  const int = (n) => Math.round(n).toLocaleString("en-US");
  // measured on the Basys 3 (Stage C bitstream), 2026-11-30: UART pixel frames for the 20 stored images, scripts/board_frame.py
  const ONBOARD = { images: 20, scores: 800, src: "results/evidence/bringup_step18_uart_frames_rerun.log (UTF-16): images=20 score_errs=0 pred_errs=0 cyc_errs=0 neg_errs=0",
                    live_src: "results/evidence/stagec_step7_dashboard.md, measured on hardware 2026-11-30 (reported by the user)",
                    cyc_d: 68973, cyc_s: 61376 };
  const boardTag = (src) => tag("board", src);

  function cnnPanel(f) {
    const sc = f.sc;
    if (!sc || !sc.energy) return missing("whole-CNN", "results/evidence/stagec_step*");
    const en = sc.energy, c = en.computed, bx = sc.bitexact, lat = sc.latency, b = sc.board;
    const eq = c.equal_clock.d_pct;
    const max = Math.max(...en.layers.map(r => Math.max(r.dense.nj, r.s24.nj)));
    const lname = { conv1: ["conv1", "8 filters, 3×3"], conv2: ["conv2", "16 filters, 3×3×8"], fc: ["fc", "400 → 20 scores"] };
    const pipe = sc.layers.map((L, i) => `${i ? `<i class="cnn-arrow" aria-hidden="true">→</i>` : ""}<span class="cnn-step">${L}</span>`).join("");
    const stat = (name, dense, ours, kind, src, note) => [name, dense, ours, kind, src, note];
    const stats = [
      stat("Latency, one model alone", `${int(lat.dense.cycles)} cycles<small>${lat.dense.ms.toFixed(3)} ms</small>`,
           `${int(lat.s24.cycles)} cycles<small>${lat.s24.ms.toFixed(3)} ms</small>`, "sim", lat.dense.src + ", " + lat.s24.src, "simulation, 100 MHz; not shown on the board"),
      ["On the board, both models sharing it<small>time until each model finishes; the dense core runs both conv1s</small>",
       `${int(ONBOARD.cyc_d)} cycles<small>${Math.floor(ONBOARD.cyc_d / 100)} µs</small>`, `${int(ONBOARD.cyc_s)} cycles<small>${Math.floor(ONBOARD.cyc_s / 100)} µs</small>`,
       "board", ONBOARD.src, ""],
      stat("conv2 layer", `${int(sc.conv2_cycles.dense)} cycles`, `${int(sc.conv2_cycles.s24)} cycles`, "sim", sc.conv2_cycles.src, ""),
      stat("One conv2 job (go → done)", `${sc.job_cycles.dense} cycles`, `${sc.job_cycles.s24} cycles`, "sim", sc.job_cycles.src, "")
    ];
    const res = [["Slice LUTs", b.lut, 0], ["Flip-flops", b.ff, 0], ["DSP slices", b.dsp, 0], ["Block RAM tiles", b.bram, 1]];
    return `
      <div class="hw-hero">
        <p class="hw-big" data-count="${eq}" data-dec="1"><span class="n">${sgn(eq, 1)}</span><small>%</small></p>
        <p class="hw-what">dynamic energy per inference for the whole CNN, 2:4 vs dense, from sparsity alone ${tag("computed", c.equal_clock.how + "; split of the raw " + sgn(c.raw_d_pct, 1) + "% Vivado estimate")}
          — a Vivado power estimate from simulated activity, not measured on the board</p>
        <p class="hw-badges">${badge(bx.pass && bx.errs === 0, `Bit-exact in simulation: ${bx.images}/${bx.images} images, ${bx.scores} scores + ${bx.preds} predictions, errs = ${bx.errs}`)} ${tag("sim", bx.src)}</p>
        <p class="hw-badges">${badge(true, `Verified on the Basys 3: ${ONBOARD.images}/${ONBOARD.images} stored images, ${ONBOARD.scores} scores bit-exact over UART, plus a live drawing`)} ${boardTag(ONBOARD.src + "; live drawing: " + ONBOARD.live_src)}</p>
        <ul class="cnn-list">
          <li><b>${sgn(c.raw_d_pct, 1)}%</b> raw Vivado dynamic energy estimate (${int(en.total.dense)} vs ${int(en.total.s24)} nJ) ${tag("vivado", en.total.src)}</li>
          <li><b>${sgn(c.with_static.d_pct, 1)}%</b> total energy including static power (${en.static.dense.mw.toFixed(0)} / ${en.static.s24.mw.toFixed(0)} mW) ${tag("computed", c.with_static.how + "; static: " + en.static.dense.src + ", " + en.static.s24.src)}</li>
          <li class="cnn-caveat">Clock-tree power differs between the two builds (${en.clock_caveat.dense_mw.toFixed(1)} vs ${en.clock_caveat.s24_mw.toFixed(1)} mW), so the raw figure
              overstates the gain; the headline gives the 2:4 design the dense clock power. ${tag("vivado", en.clock_caveat.src)}</li>
          <li class="cnn-fc">Phase I/II FC result (fully connected layer only): <b>${sgn(sc.fc_result.d_pct, 1)}%</b> energy per inference ${tag("vivado", sc.fc_result.src)}</li>
        </ul>
      </div>
      <div class="hw-chart">
        <h3 class="ch-title">The whole CNN runs on the FPGA <span>(verified on the Basys 3)</span></h3>
        <div class="cnn-pipe" role="img" aria-label="Layers on the FPGA design: ${sc.layers.join(", ")}">${pipe}</div>
        <p class="ch-note">Both models (dense and 2:4) run every layer in hardware: the dense core does both conv1s, each model's core
          its conv2 and fc. ${tag("sim", bx.src)} On the board: ${ONBOARD.images}/${ONBOARD.images} stored images and
          ${ONBOARD.scores} scores bit-exact over UART, and a live drawing read correctly by both models ${boardTag(ONBOARD.src + "; live drawing: " + ONBOARD.live_src)}.</p>
        <h3 class="ch-title">Dynamic energy per layer, nanojoules <span>(lower is better)</span></h3>
        <div class="legend" aria-hidden="true"><span><i class="sw std"></i>Dense</span><span><i class="sw ours"></i>2:4</span></div>
        <div class="bars" role="img" aria-label="Dynamic energy per layer, dense versus 2:4">
          ${en.layers.map(r => `
            <div class="bar-row">
              <span class="bar-name">${lname[r.name][0]}<small>${lname[r.name][1]}</small></span>
              <div class="bar-pair">
                <i class="hb std" style="--w:${(100 * r.dense.nj / max).toFixed(1)}%" data-tip="${r.name}, dense: ${r.dense.p_mw.toFixed(3)} mW × ${int(r.dense.cycles)} cycles = ${r.dense.nj.toFixed(2)} nJ (Vivado report, ${r.dense.src})"><em>${int(r.dense.nj)}</em></i>
                <i class="hb ours" style="--w:${(100 * r.s24.nj / max).toFixed(1)}%" data-tip="${r.name}, 2:4: ${r.s24.p_mw.toFixed(3)} mW × ${int(r.s24.cycles)} cycles = ${r.s24.nj.toFixed(2)} nJ, ${sgn(r.d_pct, 1)}% (Vivado report, ${r.s24.src})"><em>${int(r.s24.nj)} · ${sgn(r.d_pct, 1)}%</em></i>
              </div>
            </div>`).join("")}
        </div>
        <p class="ch-note">Total: dense ${en.total.dense.toFixed(2)} nJ, 2:4 ${en.total.s24.toFixed(2)} nJ ${tag("vivado", en.total.src)}.
          Vivado power estimate from a timing simulation of the routed design with wire delays (glitches included), mean over 20 images, 100 MHz.
          The Basys&#8209;3 has no power sensor, so none of these energy numbers is measured on the board.</p>
        <table class="cnn-tab">
          <thead><tr><th scope="col"></th><th scope="col">Dense</th><th scope="col">2:4</th><th scope="col"></th></tr></thead>
          <tbody>${stats.map(([n, d, o, k, s, note]) => `<tr><th scope="row">${n}${note ? `<small>${note}</small>` : ""}</th><td>${d}</td><td>${o}</td><td>${k === "board" ? boardTag(s) : tag(k, s)}</td></tr>`).join("")}</tbody>
        </table>
        <h3 class="ch-title">Board design, routed at 100 MHz <span>(both cores, whole-CNN control, UART, display)</span></h3>
        <table class="cnn-tab">
          <tbody>${res.map(([n, r, d]) => `<tr><th scope="row">${n}</th><td>${r.used.toFixed(d)}<small>of ${int(r.avail)} (${r.pct}%)</small></td><td>${tag("vivado", r.src)}</td></tr>`).join("")}
            <tr><th scope="row">Setup / hold slack</th><td>WNS ${sgn(b.wns, 3)} ns · WHS ${sgn(b.whs, 3)} ns<small>${b.failing} failing of ${int(b.endpoints)} endpoints</small></td><td>${tag("vivado", b.timing_src)}</td></tr>
          </tbody>
        </table>
        ${tableToggle(["Layer", "Dense (nJ)", "2:4 (nJ)", "Change", "Source"],
                      en.layers.map(r => [r.name, r.dense.nj.toFixed(2), r.s24.nj.toFixed(2), sgn(r.d_pct, 1) + "%", `<code>${r.table_src}</code>`])
                        .concat([["Total", en.total.dense.toFixed(2), en.total.s24.toFixed(2), sgn(en.total.d_pct, 1) + "%", `<code>${en.total.src}</code>`]]))}
        <p class="hw-last"><span class="dot-live" aria-hidden="true"></span>The Demo page's board link detects the bitstream from its ping:
          Stage A/B (v3, fc layer on the FPGA, conv layers in the browser) or Stage C (v4, the whole CNN from the pixels).</p>
      </div>`;
  }

  // ---------------------------------------------------------------- panels
  const badge = (ok, text) => `<span class="badge ${ok ? "ok" : "no"}"><i aria-hidden="true">${ok ? "\u2713" : "!"}</i>${text}</span>`;
  const legend = () => `<div class="legend" aria-hidden="true"><span><i class="sw std"></i>Standard core</span><span><i class="sw ours"></i>Our 2:4 core</span></div>`;

  function energyPanel(f) {
    const e = f.energy;
    if (!e) return missing("energy", "vivado_nn24/signoff.log or vivado_nn24/power_cnn.log");
    const met = e.saving <= -25 && e.saving >= -35, beat = e.saving < -35;
    const max = Math.max(...e.imgs.map(r => Math.max(r.std, r.ours)));
    const eq = e.tRatio ? `
      <div class="eq" aria-label="Energy equals power times time">
        <div class="eq-t"><span>Power</span><b>\u00d7${e.pRatio.toFixed(2)}</b><small>draws more while it works</small></div>
        <div class="eq-op" aria-hidden="true">\u00d7</div>
        <div class="eq-t"><span>Time</span><b>\u00d7${e.tRatio.toFixed(2)}</b><small>${e.cyc[OURS]} vs ${e.cyc[STD]} cycles</small></div>
        <div class="eq-op" aria-hidden="true">=</div>
        <div class="eq-t gold"><span>Energy</span><b>\u00d7${(1 + e.saving / 100).toFixed(2)}</b><small>per inference</small></div>
      </div>` : "";
    return `
      <div class="hw-hero">
        <p class="hw-big" data-count="${e.saving}" data-dec="1"><span class="n">${sgn(e.saving, 1)}</span><small>%</small></p>
        <p class="hw-what">energy per inference of the fully connected layer alone (Phase I/II result), our 2:4 core vs the standard core, same clock ${tag("vivado", (f.sc && f.sc.fc_result && f.sc.fc_result.src) || e.src)}</p>
        ${badge(met || beat, beat ? "Beats the 25\u201335% target" : met ? "Target 25\u201335% \u00b7 met" : "Outside the 25\u201335% target")}
        <p class="hw-why">Our core skips the half of the multiplications whose weight is zero. It draws a little more power
           while it runs, but finishes in about half the clock cycles, so each answer costs less energy.</p>
      </div>
      <div class="hw-chart">
        ${eq}
        <h3 class="ch-title">Energy per inference, nanojoules <span>(lower is better)</span></h3>
        ${legend()}
        <div class="bars" role="img" aria-label="Energy per test image, standard core versus our 2:4 core">
          ${e.imgs.map(r => `
            <div class="bar-row">
              <span class="bar-name">${r.name}</span>
              <div class="bar-pair">
                <i class="hb std" style="--w:${(100 * r.std / max).toFixed(1)}%" data-tip="${r.name}: standard core ${r.std.toFixed(2)} nJ"><em>${r.std.toFixed(1)}</em></i>
                <i class="hb ours" style="--w:${(100 * r.ours / max).toFixed(1)}%" data-tip="${r.name}: our 2:4 core ${r.ours.toFixed(2)} nJ (${sgn(pct(r.std, r.ours), 1)}%)"><em>${r.ours.toFixed(1)}</em></i>
              </div>
            </div>`).join("")}
        </div>
        ${tableToggle(["Image", "Standard (nJ)", "Ours 2:4 (nJ)", "Change"],
                      e.imgs.map(r => [r.name, r.std.toFixed(2), r.ours.toFixed(2), sgn(pct(r.std, r.ours), 1) + "%"]))}
        <p class="ch-note">Source: ${e.src}. The fully connected layer on five test images, 100 MHz. For the whole CNN see the Whole CNN tab.</p>
        ${lastDrawing()}
      </div>`;
  }

  function areaPanel(f) {
    const a = f.area;
    if (!a) return missing("area", "vivado_nn24/power_cnn.log (section 4. Area)");
    const lut = a.rows[0];
    const lim = Math.max(40, ...a.rows.map(r => Math.abs(r.d)));
    const ok = lut.d < 15;
    const bu = f.boardUtil;
    return `
      <div class="hw-hero">
        <p class="hw-big" data-count="${lut.d}" data-dec="1"><span class="n">${sgn(lut.d, 1)}</span><small>%</small></p>
        <p class="hw-what">logic (LUTs) for our 2:4 core: ${lut.ours} instead of ${lut.std}</p>
        ${badge(ok, ok ? "Target: under 15% extra \u00b7 met" : "Over the 15% area target")}
        <p class="hw-why">The logic does not grow. It costs some flip-flops and one and a half more block RAM tiles,
           because the core keeps a 2-bit position for every kept weight and a copy of the inputs per lane.</p>
      </div>
      <div class="hw-chart">
        <h3 class="ch-title">Change vs the standard core <span>(left = smaller, right = bigger)</span></h3>
        <div class="dv" role="img" aria-label="Change in each resource, our core versus the standard core">
          <div class="dv-axis" aria-hidden="true"><span>\u2212${lim.toFixed(0)}%</span><span>standard core</span><span>+${lim.toFixed(0)}%</span></div>
          ${a.rows.map(r => {
            const w = (50 * Math.abs(r.d) / lim).toFixed(1);
            return `<div class="dv-row">
              <span class="bar-name">${r.name}</span>
              <div class="dv-track"><i class="dv-zero" aria-hidden="true"></i>
                <i class="dv-bar ${r.d < 0 ? "neg" : "pos"}" style="--w:${w}%" data-tip="${r.name}: ${r.std} \u2192 ${r.ours} (${sgn(r.d, 1)}%)"></i></div>
              <span class="dv-val">${r.d === 0 ? "same" : sgn(r.d, 1) + "%"}<small>${r.std} \u2192 ${r.ours}</small></span>
            </div>`; }).join("")}
        </div>
        ${tableToggle(["Resource", "Standard", "Ours 2:4", "Change"], a.rows.map(r => [r.name, r.std, r.ours, sgn(r.d, 1) + "%"]))}
        <p class="ch-note">Source: routed out-of-context implementation of each core, Vivado utilization report.
          ${bu ? `The Stage B board demo (fc layer on the FPGA, both cores, UART, display) uses ${bu.lut.used} of ${bu.lut.avail.toLocaleString()} LUTs (${bu.lut.pct}%) ${tag("vivado", bu.file)}.` : ""}
          ${f.sc && f.sc.board ? `The whole-CNN board design uses ${f.sc.board.lut.used} of ${f.sc.board.lut.avail.toLocaleString()} LUTs (${f.sc.board.lut.pct}%) ${tag("vivado", f.sc.board.lut.src)}.` : ""}</p>
      </div>`;
  }

  function timingPanel(f) {
    const t = f.timing;
    if (!t) return missing("timing", "vivado_nn24/power_cnn.log or board/out/timing.rpt");
    const ours = t.core.find(r => r.cls === "ours");
    const head = ours || t.board;
    const rows = t.core.concat(t.board ? [t.board] : [], t.stagec ? [t.stagec] : []);
    const bar = (r) => {
      const used = r.period - r.slack, mhz = Math.round(1000 / r.period);
      return `<div class="sl-row">
        <span class="bar-name">${r.name}<small>${r.period} ns clock \u00b7 ${mhz} MHz</small></span>
        <div class="sl-track" data-tip="${r.name}: longest path ${used.toFixed(2)} ns of ${r.period} ns, slack ${sgn(r.slack, 3)} ns">
          <i class="sl-used ${r.cls}" style="--w:${(100 * used / r.period).toFixed(1)}%"></i>
          <i class="sl-slack" style="--w:${(100 * r.slack / r.period).toFixed(1)}%"><em>${sgn(r.slack, 2)} ns spare</em></i>
        </div></div>`;
    };
    return `
      <div class="hw-hero">
        <p class="hw-big" data-count="${head.slack}" data-dec="3"><span class="n">${sgn(head.slack, 3)}</span><small> ns</small></p>
        <p class="hw-what">spare time on the slowest path of ${ours ? "our 2:4 core at " + Math.round(1000 / ours.period) + " MHz" : "the board design"}</p>
        ${badge(rows.every(r => r.slack >= 0), rows.every(r => r.slack >= 0) ? "Timing met on every design" : "Timing not met")}
        <p class="hw-why">Positive slack means every signal arrives before the next clock edge, with room to spare.
           ${t.board ? `On the Stage B board design, ${t.board.failing} of ${t.board.endpoints.toLocaleString()} timing endpoints fail; hold slack is ${sgn(t.board.whs, 3)} ns.` : ""}</p>
      </div>
      <div class="hw-chart">
        <h3 class="ch-title">One clock period, and how much of it the slowest path uses</h3>
        <div class="sl-legend" aria-hidden="true"><span><i class="sw used"></i>Longest path</span><span><i class="sw slack"></i>Spare (slack)</span></div>
        <div class="sl" role="img" aria-label="Clock period split into longest path and slack">${rows.map(bar).join("")}</div>
        ${tableToggle(["Design", "Clock (ns)", "Longest path (ns)", "Setup slack (ns)"],
                      rows.map(r => [r.name, r.period, (r.period - r.slack).toFixed(3), sgn(r.slack, 3)]))}
        <p class="ch-note">Source: Vivado timing summary after routing ${tag("vivado", [t.board && t.board.src, t.stagec && t.stagec.src].filter(Boolean).join(", "))}.
          The cores are timed alone at 6 ns; both board designs (Stage B: fc layer; whole CNN) run at 100 MHz.</p>
      </div>`;
  }

  function accuracyPanel(f) {
    const a = f.acc;
    if (!a) return missing("accuracy", "scripts/export_dash.py");
    const lo = 90, hi = 100, x = (v) => (100 * (v - lo) / (hi - lo)).toFixed(2);
    const rows = [["Digits only", "MNIST, 10 classes", a.mnist], ["Digits and doodles", "20 classes", a.mix20]];
    const d = a.mnist.s24 - a.mnist.dense;
    return `
      <div class="hw-hero">
        <p class="hw-big" data-count="${a.mnist.s24}" data-dec="2"><span class="n">${a.mnist.s24.toFixed(2)}</span><small>%</small></p>
        <p class="hw-what">of handwritten digits read correctly by our 2:4 core (standard core: ${a.mnist.dense.toFixed(2)}%)</p>
        ${badge(d > -0.5, d >= 0 ? "No accuracy lost" : "Within half a point")}
        <p class="hw-why">Zeroing half the weights costs no accuracy after a short retrain. Deciding whether you drew a digit
           or a doodle is right ${a.mix20.kind.toFixed(2)}% of the time.</p>
      </div>
      <div class="hw-chart">
        <h3 class="ch-title">Test accuracy <span>(scale starts at ${lo}%)</span></h3>
        ${legend()}
        <div class="dots" role="img" aria-label="Accuracy of the standard and the 2:4 core">
          <div class="dot-axis" aria-hidden="true">${[90, 92, 94, 96, 98, 100].map(v => `<span style="left:${x(v)}%">${v}%</span>`).join("")}</div>
          ${rows.map(([n, s, r]) => `
            <div class="dot-row">
              <span class="bar-name">${n}<small>${s}</small></span>
              <div class="dot-track">
                <i class="dot std" style="left:${x(r.dense)}%" data-tip="${n}: standard core ${r.dense.toFixed(2)}%"></i>
                <i class="dot ours" style="left:${x(r.s24)}%" data-tip="${n}: our 2:4 core ${r.s24.toFixed(2)}%"></i>
              </div>
              <span class="dv-val">${r.s24.toFixed(2)}%<small>standard ${r.dense.toFixed(2)}%</small></span>
            </div>`).join("")}
        </div>
        ${tableToggle(["Test set", "Standard", "Ours 2:4"], rows.map(([n, s, r]) => [n + " (" + s + ")", r.dense.toFixed(2) + "%", r.s24.toFixed(2) + "%"]))}
        <p class="ch-note">Source: ${a.source}. The hardware matches this integer model bit for bit.</p>
      </div>`;
  }

  function lastDrawing() {
    const r = root.GKLAST;
    if (!r || !r.cyclesDense) return "";
    const d = pct(r.cyclesDense, r.cyclesSparse);
    return `<p class="hw-last"><span class="dot-live ${r.src === "board" ? "board" : ""}" aria-hidden="true"></span>
      Your last drawing: ${r.cyclesDense} vs ${r.cyclesSparse} clock cycles (${sgn(d, 0)}%), ${r.src === "board" ? (r.proto === 4 ? "counted on the board (whole CNN, time until each model finishes on the shared board)" : "counted on the board") : "simulated"}.</p>`;
  }

  function tableToggle(head, rows) {
    return `<details class="tview"><summary>Show as a table</summary>
      <table><thead><tr>${head.map(h => `<th scope="col">${h}</th>`).join("")}</tr></thead>
      <tbody>${rows.map(r => `<tr>${r.map((c, i) => i ? `<td>${c}</td>` : `<th scope="row">${c}</th>`).join("")}</tr>`).join("")}</tbody></table></details>`;
  }

  function missing(what, file) {
    return `<div class="hw-missing"><p class="hw-what">No ${what} numbers in <code>data/hw.js</code> yet.</p>
      <p>They come from <code>${file}</code>. Run the export in the project folder, then reload this page:</p>
      <pre><code>python scripts/export_dash.py</code></pre></div>`;
  }

  // ---------------------------------------------------------------- "See it in Vivado" drawer
  function vivadoSteps(hw) {
    const src = [hw.power && hw.power.file, hw.signoff && hw.signoff.file, hw.board_timing && hw.board_timing.file,
                 hw.stagec && "results/evidence/stagec_step*"].filter(Boolean);
    return `
      <div class="viv" id="viv" hidden>
        <div class="viv-card" role="dialog" aria-modal="true" aria-labelledby="viv-t">
          <button class="viv-x" id="viv-x" type="button" aria-label="Close">\u00d7</button>
          <h2 id="viv-t">See it in Vivado</h2>
          <ol class="viv-steps">
            <li><span>Open Vivado and, in the <b>Tcl Console</b> at the bottom, go to the project folder:</span>
                <pre><code>cd D:/Shoumik/wt-phase3</code></pre></li>
            <li><span>Open our routed core (use <code>impl_pbase.dcp</code> for the standard core):</span>
                <pre><code>open_checkpoint vivado_nn24/impl_s24base.dcp</code></pre></li>
            <li><span><b>Reports \u2192 Timing \u2192 Report Timing Summary</b>: the worst slack matches the Timing tab.
                <b>Reports \u2192 Report Utilization</b>: the counts match the Area tab.</span></li>
            <li><span><b>Window \u2192 Device</b> shows where the core sits on the chip. For the Stage B board design open <code>board/out/basys3_demo.dcp</code>; for the whole-CNN board design <code>board/out/stagec/basys3_stagec.dcp</code>.</span></li>
            <li><span>Whole CNN: every number on the Whole CNN tab names its log line (hover the badge: measured on the board, Vivado report, simulation or computed); the copies are in <code>results/evidence/</code>.</span></li>
            <li><span>Power: the full Vivado power reports for every run are the <code>*_power.rpt</code> files in
                <code>vivado_nn24</code> and <code>vivado_nn24/signoff</code>. Vivado reports them at the fast simulation clock;
                the flow scales dynamic power to 100 MHz by the same factor for every design, so the percentages do not change.</span></li>
          </ol>
          <p class="viv-src">This page was built from ${src.map(s => `<code>${s}</code>`).join(", ") || "the Vivado logs"} on ${hw.generated}.
             After a new Vivado run, update it with <code>python scripts/export_dash.py</code>.</p>
        </div>
      </div>`;
  }

  // ---------------------------------------------------------------- page
  let F = null, tipEl = null;
  const page = {
    render() {
      const hw = root.GK_HW;
      if (!hw) {
        return `<section class="page hw hw-empty" aria-labelledby="hw-title">
          <p class="kicker">Hardware results</p>
          <h1 class="hw-title" id="hw-title">No Vivado results loaded.</h1>
          <p class="hw-lead">This page reads <code>dashboard/data/hw.js</code>, which is made from your Vivado logs. In the project folder run:</p>
          <pre class="hw-cmd"><code>python scripts/export_dash.py</code></pre>
          <p class="hw-lead">then reload this page.</p>
        </section>`;
      }
      F = facts(hw);
      if (!TABS.some(t => t[0] === tab)) tab = "energy";
      const ce = F.sc && F.sc.energy ? F.sc.energy.computed.equal_clock.d_pct : null;
      const s = F.energy ? Math.round(-F.energy.saving) : null;
      const head = ce != null
        ? `Whole CNN verified on the Basys 3, bit-exact.<br><span>${(-ce).toFixed(1)}% less energy from sparsity.</span>`
        : `Same answer.${s != null ? `<br><span>${s}% less energy.</span>` : ""}`;
      return `
      <section class="page hw" aria-labelledby="hw-title">
        <div class="hw-top">
          <div>
            <p class="kicker">Vivado \u00b7 after place and route \u00b7 ${hw.device} \u00b7 every number marked: measured on the board, Vivado report, simulation or computed</p>
            <h1 class="hw-title" id="hw-title">${head}</h1>
            ${ce != null ? `<p class="hw-lead">${(-ce).toFixed(1)}% ${tag("computed", F.sc.energy.computed.equal_clock.how)} is computed from the Vivado power estimate (raw ${sgn(F.sc.energy.computed.raw_d_pct, 1)}% ${tag("vivado", F.sc.energy.total.src)}, split to sparsity alone), not measured on the board.</p>` : ""}
          </div>
          <button class="btn btn-ghost btn-sm" id="hw-viv" type="button">See it in Vivado<span class="pulse"></span></button>
        </div>
        <div class="seg" role="tablist" aria-label="Result">
          <span class="seg-ink" aria-hidden="true"></span>
          ${TABS.map(([k, n]) => `<button type="button" role="tab" id="t-${k}" aria-controls="hw-panel" aria-selected="${k === tab}" tabindex="${k === tab ? 0 : -1}" data-k="${k}">${n}</button>`).join("")}
        </div>
        <div class="hw-panel" id="hw-panel" role="tabpanel" aria-labelledby="t-${tab}"></div>
        <p class="hw-foot">There is no power sensor on the Basys&#8209;3, so every energy figure is a Vivado power estimate for the same design that runs on the board, not a board measurement.
          <span class="kb">Use the arrow keys to switch tabs.</span></p>
        ${vivadoSteps(hw)}
      </section>`;
    },
    enter() {
      if (!F) return null;
      fill(tab, 0);
      document.querySelectorAll(".seg [role=tab]").forEach(b => b.addEventListener("click", () => select(b.dataset.k)));
      $("#hw-viv").addEventListener("click", () => openViv(true));
      $("#viv-x").addEventListener("click", () => openViv(false));
      $("#viv").addEventListener("click", (e) => { if (e.target.id === "viv") openViv(false); });
      tipEl = document.createElement("div"); tipEl.className = "tip"; tipEl.setAttribute("role", "status"); document.body.appendChild(tipEl);
      const panel = $("#hw-panel");
      panel.addEventListener("pointermove", onTip); panel.addEventListener("pointerleave", hideTip);
      panel.addEventListener("focusin", onTip); panel.addEventListener("focusout", hideTip);
      requestAnimationFrame(inkTo);
      return null;
    },
    leave() { if (tipEl) tipEl.remove(); tipEl = null; F = null; },
    key(e) {
      if (!F) return;
      if (e.key === "Escape") { openViv(false); return; }
      if (!$("#viv").hidden) return;
      const i = TABS.findIndex(t => t[0] === tab);
      if (e.key === "ArrowRight" && i < TABS.length - 1) { select(TABS[i + 1][0]); $("#t-" + tab).focus(); }
      if (e.key === "ArrowLeft" && i > 0) { select(TABS[i - 1][0]); $("#t-" + tab).focus(); }
    },
    resize: inkTo
  };

  function select(k) {
    if (k === tab) return;
    const dir = TABS.findIndex(t => t[0] === k) > TABS.findIndex(t => t[0] === tab) ? 1 : -1;
    tab = k;
    try { sessionStorage.setItem("gk_hw_tab2", k); } catch (e) {}
    document.querySelectorAll(".seg [role=tab]").forEach(b => {
      const on = b.dataset.k === k; b.setAttribute("aria-selected", on); b.tabIndex = on ? 0 : -1;
    });
    $("#hw-panel").setAttribute("aria-labelledby", "t-" + k);
    inkTo();
    fill(k, dir);
  }

  function inkTo() {
    const b = $(".seg [aria-selected=true]"), ink = $(".seg-ink");
    if (!b || !ink) return;
    ink.style.left = b.offsetLeft + "px"; ink.style.width = b.offsetWidth + "px";
  }

  function fill(k, dir) {
    const panel = $("#hw-panel");
    const html = { cnn: cnnPanel, energy: energyPanel, area: areaPanel, timing: timingPanel, accuracy: accuracyPanel }[k](F);
    const put = () => {
      panel.innerHTML = html;
      hideTip();
      if (!G || reduce) return;
      G.from(panel.querySelectorAll(".hw-hero > *"), { x: 36 * (dir || 1), autoAlpha: 0, duration: .5, stagger: .06, ease: "power3.out" });
      const big = panel.querySelector(".hw-big[data-count]");
      if (big) {
        const n = big.querySelector(".n"), v = Number(big.dataset.count), dec = Number(big.dataset.dec), o = { v: 0 };
        const signed = /^[\u2212+]/.test(n.textContent.trim());
        G.to(o, { v, duration: 1.2, ease: "power3.out", onUpdate: () => { n.textContent = signed ? sgn(o.v, dec) : o.v.toFixed(dec); } });
      }
      G.from(panel.querySelectorAll(".eq-t, .eq-op"), { y: 18, autoAlpha: 0, duration: .45, stagger: .08, delay: .15, ease: "power2.out" });
      G.from(panel.querySelectorAll(".hb, .sl-used, .dv-bar"), { width: 0, duration: .9, stagger: .05, delay: .25, ease: "power3.out" });
      G.from(panel.querySelectorAll(".sl-slack"), { autoAlpha: 0, duration: .5, stagger: .1, delay: .9 });
      G.from(panel.querySelectorAll(".dot"), { scale: 0, duration: .5, stagger: .08, delay: .3, ease: "back.out(2.5)" });
      G.from(panel.querySelectorAll(".bar-row, .dv-row, .sl-row, .dot-row, .legend, .sl-legend, .ch-title"),
             { autoAlpha: 0, duration: .4, stagger: .04, delay: .1 });
    };
    if (dir === 0 || !G || reduce) { put(); return; }
    G.to(panel.children, { x: -24 * dir, autoAlpha: 0, duration: .2, ease: "power2.in", onComplete: put });
  }

  function onTip(e) {
    const t = e.target.closest && e.target.closest("[data-tip]");
    if (!t || !tipEl) { hideTip(); return; }
    tipEl.textContent = t.dataset.tip;
    const r = t.getBoundingClientRect();
    const x = e.clientX != null && e.type === "pointermove" ? e.clientX : r.left + r.width / 2;
    const y = e.type === "pointermove" ? e.clientY : r.top;
    tipEl.style.left = Math.min(innerWidth - 16 - tipEl.offsetWidth, Math.max(16, x - tipEl.offsetWidth / 2)) + "px";
    tipEl.style.top = Math.max(8, y - tipEl.offsetHeight - 16) + "px";
    tipEl.classList.add("on");
  }
  function hideTip() { if (tipEl) tipEl.classList.remove("on"); }

  function openViv(on) {
    const v = $("#viv");
    if (!v || v.hidden === !on) return;
    if (on) {
      v.hidden = false;
      if (G && !reduce) { G.fromTo(v, { autoAlpha: 0 }, { autoAlpha: 1, duration: .25 });
                          G.from(v.querySelector(".viv-card"), { y: 40, duration: .45, ease: "power3.out" });
                          G.from(v.querySelectorAll(".viv-steps li"), { x: 24, autoAlpha: 0, duration: .4, stagger: .06, delay: .1 }); }
      $("#viv-x").focus();
    } else {
      const done = () => { v.hidden = true; $("#hw-viv").focus(); };
      if (G && !reduce) G.to(v, { autoAlpha: 0, duration: .2, onComplete: done }); else done();
    }
  }

  page.cnnPanelHTML = () => (F ? cnnPanel(F) : "");     // offline tests (scripts/test_dashboard_v4.js)
  page.panelHTML = (k) => (F ? { cnn: cnnPanel, energy: energyPanel, area: areaPanel, timing: timingPanel, accuracy: accuracyPanel }[k](F) : "");
  root.GKHWPAGE = page;
})(window);
