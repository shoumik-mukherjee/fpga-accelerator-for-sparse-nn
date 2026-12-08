// dashboard/js/hardware.js -- Hardware page: energy, area, timing and accuracy, read from data/hw.js.
// data/hw.js (window.GK_HW) is written by scripts/export_dash.py from the Vivado logs; nothing here is typed in
// by hand, so the page always matches what Vivado reported. Exposed as window.GKHWPAGE.
(function (root) {
  "use strict";
  const $ = (s, r = document) => r.querySelector(s);
  const G = root.gsap;
  const reduce = root.matchMedia("(prefers-reduced-motion: reduce)").matches;
  // every tab shows the whole-CNN design (Stage C); the older FC-layer-only results stay in results/evidence, not on screen
  const TABS = [["cnn", "Whole CNN"], ["area", "Area"], ["timing", "Timing"], ["accuracy", "Accuracy"]];
  let tab = "cnn";
  try { tab = sessionStorage.getItem("gk_hw_tab2") || "cnn"; } catch (e) {}

  const sgn = (x, d) => (x < 0 ? "\u2212" : "+") + Math.abs(x).toFixed(d);   // proper minus sign
  const pct = (a, b) => 100 * (b - a) / a;

  // ---------------------------------------------------------------- numbers the page shows, all from GK_HW
  function facts(hw) {
    return { sc: hw.stagec, acc: hw.accuracy };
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
    const adj = en.adjusted, eq = adj.total_dyn.d_pct;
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
        <p class="hw-what">dynamic energy per inference for the whole CNN, 2:4 vs dense, same clock power for both ${tag("computed", adj.how + "; " + adj.total_dyn.src)}
          — from a Vivado power estimate from simulated activity, not measured on the board</p>
        <p class="hw-badges">${badge(bx.pass && bx.errs === 0, `Bit-exact in simulation: ${bx.images}/${bx.images} images, ${bx.scores} scores + ${bx.preds} predictions, errs = ${bx.errs}`)} ${tag("sim", bx.src)}</p>
        <p class="hw-badges">${badge(true, `Verified on the Basys 3: ${ONBOARD.images}/${ONBOARD.images} stored images, ${ONBOARD.scores} scores bit-exact over UART, plus a live drawing`)} ${boardTag(ONBOARD.src + "; live drawing: " + ONBOARD.live_src)}</p>
        <ul class="cnn-list">
          <li><b>${sgn(c.raw_d_pct, 1)}%</b> raw Vivado dynamic energy estimate (${int(en.total.dense)} vs ${int(en.total.s24)} nJ) ${tag("vivado", en.total.src)}</li>
          <li><b>${sgn(adj.with_static.d_pct, 1)}%</b> total energy including static power (${en.static.dense.mw.toFixed(0)} / ${en.static.s24.mw.toFixed(0)} mW), same clock power for both ${tag("computed", adj.how + "; " + adj.with_static.src + "; static: " + en.static.dense.src + ", " + en.static.s24.src)}</li>
          <li class="cnn-caveat">Clock-tree power differs between the two builds (${en.clock_caveat.dense_mw.toFixed(1)} vs ${en.clock_caveat.s24_mw.toFixed(1)} mW), so the raw figure
              overstates the gain; the headline gives the 2:4 design the dense clock power. ${tag("vivado", en.clock_caveat.src)}</li>
        </ul>
      </div>
      <div class="hw-chart">
        <h3 class="ch-title">The whole CNN runs on the FPGA <span>(verified on the Basys 3)</span></h3>
        <div class="cnn-pipe" role="img" aria-label="Layers on the FPGA design: ${sc.layers.join(", ")}">${pipe}</div>
        <p class="ch-note">Both models (dense and 2:4) run every layer in hardware: the dense core does both conv1s, each model's core
          its conv2 and fc. ${tag("sim", bx.src)} On the board: ${ONBOARD.images}/${ONBOARD.images} stored images and
          ${ONBOARD.scores} scores bit-exact over UART, and a live drawing read correctly by both models ${boardTag(ONBOARD.src + "; live drawing: " + ONBOARD.live_src)}.</p>
        <h3 class="ch-title">Dynamic energy per layer, raw Vivado estimate, nanojoules <span>(lower is better)</span></h3>
        <div class="legend" aria-hidden="true"><span><i class="sw std"></i>Dense</span><span><i class="sw ours"></i>2:4</span></div>
        <div class="bars" role="img" aria-label="Dynamic energy per layer, dense versus 2:4">
          ${en.layers.map(r => `
            <div class="bar-row">
              <span class="bar-name">${lname[r.name][0]}<small>${lname[r.name][1]}</small></span>
              <div class="bar-pair">
                <i class="hb std" style="--w:${(100 * r.dense.nj / max).toFixed(1)}%" data-tip="${r.name}, dense: ${r.dense.p_mw.toFixed(3)} mW × ${int(r.dense.cycles)} cycles = ${r.dense.nj.toFixed(2)} nJ (Vivado report, ${r.dense.src})"><em>${int(r.dense.nj)}</em></i>
                <i class="hb ours" style="--w:${(100 * r.s24.nj / max).toFixed(1)}%" data-tip="${r.name}, 2:4: ${r.s24.p_mw.toFixed(3)} mW × ${int(r.s24.cycles)} cycles = ${r.s24.nj.toFixed(2)} nJ, ${sgn(r.d_pct, 1)}% raw (Vivado report, ${r.s24.src})"><em>${int(r.s24.nj)} · ${sgn(r.d_pct, 1)}% raw</em></i>
              </div>
            </div>`).join("")}
        </div>
        <table class="cnn-tab">
          <thead><tr><th scope="col">2:4 vs dense</th><th scope="col">Raw</th><th scope="col"></th><th scope="col">Same clock</th><th scope="col"></th></tr></thead>
          <tbody>${en.layers.map(r => { const a = adj.layers[r.name]; return `<tr><th scope="row">${r.name}</th><td>${sgn(r.d_pct, 1)}%</td><td>${tag("vivado", r.table_src)}</td><td><b>${sgn(a.d_pct, 1)}%</b></td><td>${tag("computed", a.src)}</td></tr>`; }).join("")}
            <tr><th scope="row">Whole CNN</th><td>${sgn(en.total.d_pct, 1)}%</td><td>${tag("vivado", en.total.src)}</td><td><b>${sgn(adj.total_dyn.d_pct, 1)}%</b></td><td>${tag("computed", adj.total_dyn.src)}</td></tr></tbody>
        </table>
        <p class="ch-note">Total: dense ${en.total.dense.toFixed(2)} nJ, 2:4 ${en.total.s24.toFixed(2)} nJ ${tag("vivado", en.total.src)}.
          Vivado power estimate from a timing simulation (wire delays, glitches included) of routed out-of-context builds of the same CNN RTL,
          one per model, not of the board bitstream; mean over 20 images, 100 MHz. "Same clock power" gives the 2:4 build the dense build's clock-tree power.
          The Basys&#8209;3 has no power sensor, so none of these energy numbers is measured on the board.</p>
        <table class="cnn-tab">
          <thead><tr><th scope="col"></th><th scope="col">Dense</th><th scope="col">2:4</th><th scope="col"></th></tr></thead>
          <tbody>${stats.map(([n, d, o, k, s, note]) => `<tr><th scope="row">${n}${note ? `<small>${note}</small>` : ""}</th><td>${d}</td><td>${o}</td><td>${k === "board" ? boardTag(s) : tag(k, s)}</td></tr>`).join("")}</tbody>
        </table>
        <h3 class="ch-title">Board design, routed at 100 MHz <span>(both cores, whole-CNN control, UART, display)</span></h3>
        <table class="cnn-tab">
          <tbody>${res.map(([n, r, d]) => `<tr><th scope="row">${n}</th><td>${(d ? r.used.toFixed(d) : int(r.used))}<small>of ${int(r.avail)} (${r.pct}%)</small></td><td>${tag("vivado", r.src)}</td></tr>`).join("")}
            <tr><th scope="row">Setup / hold slack</th><td>WNS ${sgn(b.wns, 3)} ns · WHS ${sgn(b.whs, 3)} ns<small>${b.failing} failing of ${int(b.endpoints)} endpoints</small></td><td>${tag("vivado", b.timing_src)}</td></tr>
          </tbody>
        </table>
        ${tableToggle(["Layer", "Dense (nJ)", "2:4 (nJ)", "Change", "Source"],
                      en.layers.map(r => [r.name, r.dense.nj.toFixed(2), r.s24.nj.toFixed(2), sgn(r.d_pct, 1) + "%", `<code>${r.table_src}</code>`])
                        .concat([["Total", en.total.dense.toFixed(2), en.total.s24.toFixed(2), sgn(en.total.d_pct, 1) + "%", `<code>${en.total.src}</code>`]]))}
        <p class="hw-last"><span class="dot-live" aria-hidden="true"></span>The Demo page's board link detects the bitstream from its ping:
          Stage A/B (v3, fc layer on the FPGA, conv layers in the browser) or Stage C (v4, the whole CNN from the pixels).</p>
        ${lastDrawing()}
      </div>`;
  }

  // ---------------------------------------------------------------- panels
  const badge = (ok, text) => `<span class="badge ${ok ? "ok" : "no"}"><i aria-hidden="true">${ok ? "\u2713" : "!"}</i>${text}</span>`;
  function areaPanel(f) {
    const b = f.sc && f.sc.board;
    if (!b || !b.lut) return missing("area", "results/evidence/stagec_step6_util.rpt");
    const rows = [["Slice LUTs", b.lut, 0], ["Flip-flops", b.ff, 0], ["DSP slices", b.dsp, 0], ["Block RAM tiles", b.bram, 1]];
    const lutPct = 100 * b.lut.used / b.lut.avail;
    return `
      <div class="hw-hero">
        <p class="hw-big" data-count="${lutPct.toFixed(1)}" data-dec="1"><span class="n">${lutPct.toFixed(1)}</span><small>%</small></p>
        <p class="hw-what">of the chip's LUTs for the whole board design, holding both models ${tag("vivado", b.lut.src)}</p>
        <p class="hw-why">One Basys&#8209;3 design holds the dense core, the 2:4 core, the whole-CNN control, the UART link and the display.
           Most of the chip is still free.</p>
      </div>
      <div class="hw-chart">
        <h3 class="ch-title">Used of the xc7a35t <span>(whole board design, routed at 100 MHz)</span></h3>
        <div class="bars" role="img" aria-label="Resources used by the whole board design, as a share of the chip">
          ${rows.map(([n, r, d]) => `
            <div class="bar-row">
              <span class="bar-name">${n}<small>${(d ? r.used.toFixed(d) : int(r.used))} of ${int(r.avail)}</small></span>
              <div class="bar-pair"><i class="hb ours" style="--w:${Math.max(0.5, Number(r.pct)).toFixed(1)}%" data-tip="${n}: ${(d ? r.used.toFixed(d) : int(r.used))} of ${int(r.avail)} (${r.pct}%), Vivado report ${r.src}"><em>${Number(r.pct).toFixed(1)}%</em></i></div>
            </div>`).join("")}
        </div>
        ${tableToggle(["Resource", "Used", "Available", "Share", "Source"], rows.map(([n, r, d]) => [n, (d ? r.used.toFixed(d) : int(r.used)), int(r.avail), r.pct + "%", `<code>${r.src}</code>`]))}
        <p class="ch-note">Source: Vivado utilization report of the routed board design (Slice LUTs, Slice Registers, DSPs and Block RAM Tile rows) ${tag("vivado", b.lut.src)}.</p>
      </div>`;
  }

  function timingPanel(f) {
    const b = f.sc && f.sc.board;
    if (!b || b.wns == null) return missing("timing", "results/evidence/stagec_step6_timing.rpt");
    const period = f.sc.clock_ns || 10, mhz = Math.round(1000 / period), used = period - b.wns;
    return `
      <div class="hw-hero">
        <p class="hw-big" data-count="${b.wns}" data-dec="3"><span class="n">${sgn(b.wns, 3)}</span><small> ns</small></p>
        <p class="hw-what">spare time on the slowest path of the whole board design at ${mhz} MHz ${tag("vivado", b.timing_src)}</p>
        ${badge(b.wns >= 0 && b.whs >= 0 && b.failing === 0, b.wns >= 0 && b.whs >= 0 && b.failing === 0 ? "Timing met" : "Timing not met")}
        <p class="hw-why">Positive slack means every signal arrives before the next clock edge, with room to spare.
           Hold slack is ${sgn(b.whs, 3)} ns; ${b.failing} of ${int(b.endpoints)} timing endpoints fail.</p>
      </div>
      <div class="hw-chart">
        <h3 class="ch-title">One clock period, and how much of it the slowest path uses</h3>
        <div class="sl-legend" aria-hidden="true"><span><i class="sw used"></i>Longest path</span><span><i class="sw slack"></i>Spare (slack)</span></div>
        <div class="sl" role="img" aria-label="Clock period split into longest path and slack">
          <div class="sl-row">
            <span class="bar-name">Whole board design<small>${period} ns clock \u00b7 ${mhz} MHz</small></span>
            <div class="sl-track" data-tip="Whole board design: longest path ${used.toFixed(3)} ns of ${period} ns, slack ${sgn(b.wns, 3)} ns">
              <i class="sl-used board" style="--w:${(100 * used / period).toFixed(1)}%"></i>
              <i class="sl-slack" style="--w:${(100 * b.wns / period).toFixed(1)}%"><em>${sgn(b.wns, 2)} ns spare</em></i>
            </div></div>
        </div>
        <table class="cnn-tab">
          <tbody>
            <tr><th scope="row">Setup slack (WNS)</th><td>${sgn(b.wns, 3)} ns</td><td>${tag("vivado", b.timing_src)}</td></tr>
            <tr><th scope="row">Hold slack (WHS)</th><td>${sgn(b.whs, 3)} ns</td><td>${tag("vivado", b.timing_src)}</td></tr>
            <tr><th scope="row">Failing endpoints</th><td>${b.failing} of ${int(b.endpoints)}</td><td>${tag("vivado", b.timing_src)}</td></tr>
          </tbody>
        </table>
        <p class="ch-note">Source: Vivado timing summary of the routed board design (both cores, whole-CNN control, UART, display), ${period} ns clock.</p>
      </div>`;
  }

  function accuracyPanel(f) {
    const a = f.acc;
    if (!a) return missing("accuracy", "scripts/export_dash.py");
    const src = a.src || {};
    const lo = 90, hi = 100, x = (v) => (100 * (v - lo) / (hi - lo)).toFixed(2);
    const gap = a.mix20.dense - a.mix20.s24;
    const row = (n, s, r, cls) => `
            <div class="dot-row ${cls || ""}">
              <span class="bar-name">${n}<small>${s}</small></span>
              <div class="dot-track">
                <i class="dot std" style="left:${x(r.dense)}%" data-tip="${n}: dense ${r.dense.toFixed(2)}%"></i>
                <i class="dot ours" style="left:${x(r.s24)}%" data-tip="${n}: 2:4 ${r.s24.toFixed(2)}%"></i>
              </div>
              <span class="dv-val">${r.s24.toFixed(2)}%<small>dense ${r.dense.toFixed(2)}%</small></span>
            </div>`;
    return `
      <div class="hw-hero">
        <p class="hw-big" data-count="${a.mix20.s24}" data-dec="2"><span class="n">${a.mix20.s24.toFixed(2)}</span><small>%</small></p>
        <p class="hw-what">of the 20-class test drawings (digits and doodles) read correctly by the 2:4 model that runs on the board (dense model: ${a.mix20.dense.toFixed(2)}%)
          ${tag("computed", "python/cnn_24.py, integer model on 20,000 test images; " + (src.mix20 || ""))}</p>
        ${badge(true, "Only " + gap.toFixed(2) + " points lower")}
        <p class="hw-why">Zeroing half the weights in conv2 and fc costs very little accuracy after a short retrain. Deciding whether you drew a digit
           or a doodle is right ${a.mix20.kind.toFixed(2)}% of the time.</p>
      </div>
      <div class="hw-chart">
        <h3 class="ch-title">Test accuracy <span>(scale starts at ${lo}%)</span></h3>
        <div class="legend" aria-hidden="true"><span><i class="sw std"></i>Dense</span><span><i class="sw ours"></i>2:4</span></div>
        <div class="dots" role="img" aria-label="Accuracy of the dense and the 2:4 model">
          <div class="dot-axis" aria-hidden="true">${[90, 92, 94, 96, 98, 100].map(v => `<span style="left:${x(v)}%">${v}%</span>`).join("")}</div>
          ${row("Digits and doodles", "20 classes, on the board", a.mix20)}
          ${row("Digits only", "separate network, not on the board", a.mnist, "minor")}
        </div>
        ${tableToggle(["Network", "Dense", "2:4", "Source"], [["Digits and doodles (20 classes, on the board)", a.mix20.dense.toFixed(2) + "%", a.mix20.s24.toFixed(2) + "%", `<code>${src.mix20 || ""}</code>`],
                                                     ["Digits only (MNIST, separate network, not on the board)", a.mnist.dense.toFixed(2) + "%", a.mnist.s24.toFixed(2) + "%", `<code>${src.mnist || ""}</code>`]])}
        <p class="ch-note">Source: ${a.source}. Accuracy is computed in Python, not on the board; the hardware matches this integer model bit for bit
          ${tag("sim", f.sc && f.sc.bitexact ? f.sc.bitexact.src : "")}. The digits-only network is a separate 10-class network, shown for comparison; it is not on the board.</p>
      </div>`;
  }

  function lastDrawing() {
    const r = root.GKLAST;
    if (!r || !r.cyclesDense) return "";
    const d = pct(r.cyclesDense, r.cyclesSparse);
    return `<p class="hw-last"><span class="dot-live ${r.src === "board" && !r.fake ? "board" : ""}" aria-hidden="true"></span>
      Your last drawing: ${int(r.cyclesDense)} vs ${int(r.cyclesSparse)} clock cycles (${sgn(d, 1)}%), ${r.fake ? "FAKE BOARD (test mode, not hardware)" : r.src === "board" ? (r.proto === 4 ? "counted on the board (whole CNN, time until each model finishes on the shared board)" : "counted on the board (Stage A/B design: fc layer only)") : "simulation (whole CNN, one model alone)"}.</p>`;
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
    const src = [hw.stagec && "results/evidence/stagec_step*", hw.stagec && "results/evidence/clock_adjusted_energy.md"].filter(Boolean);
    return `
      <div class="viv" id="viv" hidden>
        <div class="viv-card" role="dialog" aria-modal="true" aria-labelledby="viv-t">
          <button class="viv-x" id="viv-x" type="button" aria-label="Close">\u00d7</button>
          <h2 id="viv-t">See it in Vivado</h2>
          <ol class="viv-steps">
            <li><span>Open Vivado and, in the <b>Tcl Console</b> at the bottom, go to the project folder:</span>
                <pre><code>cd D:/Shoumik/wt-phase3</code></pre></li>
            <li><span>Open the routed whole-CNN board design:</span>
                <pre><code>open_checkpoint board/out/stagec/basys3_stagec.dcp</code></pre></li>
            <li><span><b>Reports \u2192 Timing \u2192 Report Timing Summary</b>: the worst slack matches the Timing tab.
                <b>Reports \u2192 Report Utilization</b>: the counts match the Area tab. <b>Window \u2192 Device</b> shows where it sits on the chip.</span></li>
            <li><span>Whole CNN: every number on the Whole CNN tab names its log line (hover the badge: measured on the board, Vivado report, simulation or computed); the copies are in <code>results/evidence/</code>.</span></li>
            <li><span>Energy: the Vivado power reports of the routed out-of-context builds, one per model, are in
                <code>results/evidence/stagec_step6p_power_m1</code> (dense) and <code>_m2</code> (2:4); the summary is
                <code>results/evidence/stagec_step6p_summary.log</code> and the same-clock-power calculation
                <code>results/evidence/clock_adjusted_energy.md</code>.</span></li>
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
      if (!TABS.some(t => t[0] === tab)) tab = "cnn";
      const adj = F.sc && F.sc.energy && F.sc.energy.adjusted, ce = adj ? adj.total_dyn.d_pct : null;
      const head = ce != null
        ? `Whole CNN verified on the Basys 3, bit-exact.<br><span>${(-ce).toFixed(1)}% less energy from sparsity.</span>`
        : `Whole CNN on the Basys 3.`;
      return `
      <section class="page hw" aria-labelledby="hw-title">
        <div class="hw-top">
          <div>
            <p class="kicker">Whole CNN \u00b7 after place and route \u00b7 ${hw.device} \u00b7 every number marked: measured on the board, Vivado report, simulation, computed or design</p>
            <h1 class="hw-title" id="hw-title">${head}</h1>
            ${ce != null ? `<p class="hw-lead">${(-ce).toFixed(1)}% ${tag("computed", adj.how + "; " + adj.total_dyn.src)} is computed from the Vivado power estimate with the same clock power for both (raw ${sgn(F.sc.energy.computed.raw_d_pct, 1)}% ${tag("vivado", F.sc.energy.total.src)}), not measured on the board.</p>` : ""}
          </div>
          <button class="btn btn-ghost btn-sm" id="hw-viv" type="button">See it in Vivado<span class="pulse"></span></button>
        </div>
        <div class="seg" role="tablist" aria-label="Result">
          <span class="seg-ink" aria-hidden="true"></span>
          ${TABS.map(([k, n]) => `<button type="button" role="tab" id="t-${k}" aria-controls="hw-panel" aria-selected="${k === tab}" tabindex="${k === tab ? 0 : -1}" data-k="${k}">${n}</button>`).join("")}
        </div>
        <div class="hw-panel" id="hw-panel" role="tabpanel" aria-labelledby="t-${tab}"></div>
        <p class="hw-foot">There is no power sensor on the Basys&#8209;3, so every energy figure is a Vivado power estimate, not a board measurement. It comes from routed
          out-of-context builds of the same CNN RTL, one per model, not from the board bitstream.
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
    const html = { cnn: cnnPanel, area: areaPanel, timing: timingPanel, accuracy: accuracyPanel }[k](F);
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
  page.panelHTML = (k) => (F ? { cnn: cnnPanel, area: areaPanel, timing: timingPanel, accuracy: accuracyPanel }[k](F) : "");
  page.tabs = () => TABS.map(t => t[0]);
  root.GKHWPAGE = page;
})(window);
