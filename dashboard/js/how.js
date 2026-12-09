// dashboard/js/how.js -- "How it works": six short chapters, each animates once as it scrolls into view.
// Numbers come from data/hw.js (Vivado) when present; nothing is invented. Exposed as window.GKHOW.
(function (root) {
  "use strict";
  const $ = (s, r = document) => r.querySelector(s);
  const G = root.gsap;
  const reduce = root.matchMedia("(prefers-reduced-motion: reduce)").matches;
  const sgn = (x, d) => (x < 0 ? "−" : "+") + Math.abs(x).toFixed(d);
  const int = (n) => Math.round(n).toLocaleString("en-US");
  const esc = (s) => String(s).replace(/&/g, "&amp;").replace(/"/g, "&quot;").replace(/</g, "&lt;");
  // evidence badges, same classes as the Hardware page
  const LABEL = { board: "measured on the board", vivado: "Vivado report", sim: "simulation", computed: "computed", design: "design" };
  const tag = (kind, src) => `<span class="mtag ${kind}"${src ? ` title="${esc(src)}"` : ""}>${LABEL[kind]}</span>`;
  // measured on the Basys 3 (Stage C bitstream): time until each model finishes, both models sharing the board
  const ONBOARD = { d: 68973, s: 61376, src: "results/evidence/bringup_step18_uart_frames_rerun.log (UTF-16), 7-seg 0689 / 0613 us: results/evidence/bringup_step16_stagec_hw.md" };
  let CYC = null;                                   // one model alone (simulation), from data/hw.js

  // a hand-drawn "7" on a 14 x 14 grid, for the first chapter
  const SEVEN = ["..............", "..............", "...#########..", "...##########.", "..........###.", ".........###..",
                 "........###...", ".......###....", "......###.....", ".....###......", ".....##.......", "....###.......",
                 "....##........", ".............."];

  function numbers() {
    const hw = root.GK_HW || {}, n = {};
    const sc = hw.stagec, pp = hw.pipeline;
    if (pp && pp.patch && pp.net && pp.beats && pp.classes) {
      // multiply-adds per drawing, from the layer shapes (COMPUTED): output positions x channels x patch length
      const c1 = pp.patch.c1_out * pp.patch.c1_out * pp.patch.c1_ch * pp.beats.conv1;
      const c2 = pp.patch.c2_used * pp.patch.c2_used * pp.net.c2_ch * pp.beats.conv2_dense;
      const fc = pp.net.fc_in * pp.classes.names.length;
      n.mac = { conv1: c1, conv2: c2, fc, total: c1 + c2 + fc,
                src: `${pp.patch.c1_src} (26×26), ${pp.patch.c2_src} (10×10 used), ${pp.net.src}, ${pp.net.fc_src}; docs/STAGE_C_PLAN.md:24-36` };
      n.mac.cut = 100 * (c2 + fc) / 2 / n.mac.total;      // 2:4 halves conv2 and fc
    }
    if (sc && sc.latency) {
      n.lat = sc.latency; n.pruned = sc.pruned_cycles;
      CYC = { dense: sc.latency.dense.cycles, sparse: sc.latency.s24.cycles };
    }
    if (sc && sc.energy && sc.energy.computed && sc.energy.computed.ratio) n.en = sc.energy;
    if (hw.gating) n.gate = hw.gating;
    if (hw.accuracy) n.acc = hw.accuracy;
    return n;
  }

  // ---------------------------------------------------------------- chapter art
  const art = {
    input() {
      const cells = SEVEN.join("").split("").map(c => `<i class="${c === "#" ? "ink" : ""}"></i>`).join("");
      const strip = Array.from({ length: 40 }, (_, i) => `<i style="--a:${(0.15 + 0.85 * Math.abs(Math.sin(i * 1.7))).toFixed(2)}"></i>`).join("");
      // 20 score bars, one (the answer) highlighted; heights are only a picture
      const sc = Array.from({ length: 20 }, (_, i) => `<i class="${i === 7 ? "top" : ""}" style="--a:${(i === 7 ? 1 : 0.12 + 0.5 * Math.abs(Math.sin(i * 2.3))).toFixed(2)}"></i>`).join("");
      return `<div class="flow-wrap"><div class="flow">
        <div class="flow-step"><div class="px14">${cells}</div><span>28 × 28 pixels</span></div>
        <div class="flow-link"><div class="flow-arrow" aria-hidden="true"></div><span>784 pixels<br>over USB</span></div>
        <div class="flow-fpga">
          <span class="flow-fpga-tag">${root.GKICONS.icon("chip", "flow-chip")}FPGA</span>
          <div class="flow-in">
            <div class="flow-step"><div class="maps"><i></i><i></i><i></i></div><span>two filter<br>layers</span></div>
            <div class="flow-arrow" aria-hidden="true"></div>
            <div class="flow-step"><div class="strip">${strip}</div><span>400<br>numbers</span></div>
            <div class="flow-arrow" aria-hidden="true"></div>
            <div class="flow-step"><div class="scores">${sc}</div><span>20<br>scores</span></div>
          </div>
        </div>
      </div></div>`;
    },
    matrix(n) {
      if (!n.mac) return `<p class="grp-cap">Run <code>python scripts/export_dash.py</code> to show the layer sizes here.</p>`;
      const m = n.mac, mx = Math.max(m.conv1, m.conv2, m.fc);
      const rows = [["conv1", "8 filters, 3×3", m.conv1], ["conv2", "16 filters, 3×3×8", m.conv2], ["fc", "400 → 20 scores", m.fc]];
      return `<div class="mac">
        <p class="mac-big"><b data-to="${m.total}">0</b><span>multiply-adds per drawing, dense network ${tag("computed", m.src)}</span></p>
        ${rows.map(([k, d, v]) => `<div class="mac-row"><span>${k}<small>${d}</small></span>
          <div class="mac-track"><i class="mac-bar ${k === "conv2" ? "big" : ""}" style="--w:${(100 * v / mx).toFixed(1)}%"></i></div><b>${int(v)}</b></div>`).join("")}
      </div>`;
    },
    prune() {
      const w = [12, -3, 1, -27, 5, 31, -2, 0, -1, 18, -22, 4, 9, 2, -30, -6];
      const keep = [0, 3, 4, 5, 9, 10, 12, 14];
      return `<div class="grp-row">${[0, 1, 2, 3].map(g => `<div class="grp">${w.slice(4 * g, 4 * g + 4).map((v, i) =>
        `<span class="wt ${keep.includes(4 * g + i) ? "keep" : "drop"}"><b>${v}</b><em>0</em></span>`).join("")}</div>`).join("")}</div>
        <p class="grp-cap">In every group of four, the two smallest weights become zero. A short retrain lets the network adjust.</p>`;
    },
    skip() {
      return `<div class="sk">
        <div class="sk-col"><span class="sk-h">Inputs</span>${[0, 1, 2, 3].map(i => `<span class="sk-a" data-i="${i}">a${i}</span>`).join("")}</div>
        <svg class="sk-wires" viewBox="0 0 90 214" preserveAspectRatio="none" aria-hidden="true">
          <path d="M0 51 C45 51 45 51 90 51"/><path d="M0 198 C45 198 45 100 90 100"/></svg>
        <div class="sk-col"><span class="sk-h">Kept weights + tag</span>
          <span class="sk-w"><b>12</b><code>00</code></span><span class="sk-w"><b>−27</b><code>11</code></span></div>
        <div class="sk-col sk-mul"><span class="sk-h">Multipliers</span><span class="sk-m">×</span><span class="sk-m">×</span>
          <span class="sk-m off">×</span><span class="sk-m off">×</span></div>
      </div>
      <p class="grp-cap">The 2-bit tag says which of the four inputs each kept weight belongs to, so the hardware fetches only those two.</p>`;
    },
    race(n) {
      if (!CYC) return `<p class="grp-cap">Run <code>python scripts/export_dash.py</code> to show the cycle counts here.</p>`;
      const d = 100 * (CYC.sparse / CYC.dense - 1), b = 100 * (ONBOARD.s / ONBOARD.d - 1);
      return `<div class="race2">
        <div class="r2-row"><span>Dense</span><div class="r2-track"><i class="r2 std"></i></div><b data-to="${CYC.dense}">0</b></div>
        <div class="r2-row"><span>2:4</span><div class="r2-track"><i class="r2 ours" style="--w:${(100 * CYC.sparse / CYC.dense).toFixed(1)}%"></i></div><b data-to="${CYC.sparse}">0</b></div>
        <p class="r2-cap">${int(CYC.dense)} → ${int(CYC.sparse)} clock cycles for the whole CNN, one model alone: <b>${sgn(d, 1)}%</b> ${tag("sim", n.lat.dense.src)}</p>
        <p class="r2-cap small">On the board both models share the chip: ${int(ONBOARD.d)} and ${int(ONBOARD.s)} cycles until each finishes (${sgn(b, 1)}%) ${tag("board", ONBOARD.src)}</p>
      </div>`;
    },
    energy(n) {
      if (!n.en) return `<p class="grp-cap">Run <code>python scripts/export_dash.py</code> to show the Vivado energy estimate here.</p>`;
      const a = n.en.computed.ratio, t = n.en.total;
      return `<div class="eq how-eq">
        <div class="eq-t"><span>Power</span><b>×${a.power_x.toFixed(3)}</b><small>draws less</small></div>
        <div class="eq-op" aria-hidden="true">×</div>
        <div class="eq-t"><span>Time</span><b>×${a.time_x.toFixed(3)}</b><small>finishes sooner</small></div>
        <div class="eq-op" aria-hidden="true">=</div>
        <div class="eq-t gold"><span>Energy</span><b>×${a.energy_x.toFixed(3)}</b><small>${sgn(t.d_pct, 1)}% per drawing</small></div>
      </div>
      <p class="grp-cap">Whole CNN, one model alone, both builds with a real clock buffer: ${a.p_dense_mw.toFixed(1)} → ${a.p_s24_mw.toFixed(1)} mW average dynamic power,
        ${int(a.cycles.dense)} → ${int(a.cycles.s24)} cycles ${tag("computed", a.how + "; " + t.src + "; " + n.en.layers.map(r => r.dense.src + ", " + r.s24.src).join(", "))}</p>`;
    }
  };

  function chapters(n) {
    const acc = n.acc ? ` On the 20 classes the 2:4 network scores ${n.acc.mix20.s24.toFixed(2)}%, against ${n.acc.mix20.dense.toFixed(2)}% for the full network ${tag("computed", "python/cnn_24.py integer model; " + ((n.acc.src || {}).mix20 || ""))}.` : "";
    const g = n.gate;
    const gate = g
      ? `<aside class="how-aside"><b>What we tried and dropped</b> (an earlier test of the fc cores alone). Switching off idle multipliers with clock enables sounded good,
         but it added ${g.lut_pct.toFixed(0)}% more logic ${tag("vivado", g.lut_src)} and used ${g.energy_min_pct.toFixed(1)}–${g.energy_max_pct.toFixed(1)}% more energy (same weights, <code>${g.energy_doc}</code>) ${tag("computed", g.energy_src)}.
         Not doing the work at all, as 2:4 does, is what saves energy.</aside>` : "";
    const m = n.mac;
    const pr = n.pruned, prPct = pr ? 100 * (pr.s24 / pr.dense - 1) : null;
    return [
      ["input", "From your drawing to 400 numbers",
       `Your drawing is shrunk to 28 × 28 pixels, like the training images. Those 784 pixels go to the board over the USB cable,
        and the FPGA does the rest. Two small filter layers, each followed by pooling, turn them into 400 numbers. A last layer
        then scores all 20 possible answers.`],
      ["matrix", "Every drawing takes a lot of multiply-adds",
       m ? `The dense network does ${int(m.total)} multiply-adds on the chip for every drawing. Most of them are in the second filter layer, conv2.`
         : `The network does many multiply-adds for every drawing, most of them in the second filter layer, conv2.`],
      ["prune", "Half the weights can be zero",
       `We train the network so that in every group of four weights, two are exactly zero. This pattern is called 2:4 sparsity.
        We use it in conv2 and fc; the first layer, conv1, stays dense.${acc}`],
      ["skip", "So the hardware skips them",
       `Our core stores only the two weights that are left, each with a 2-bit tag. It never fetches, multiplies or adds the zeros,
        so every lane does twice the useful work per clock cycle.`],
      ["race", "Fewer clock cycles",
       `The first layer is not pruned and takes the same time in both designs.${pr ? ` On the pruned layers, conv2 and fc, 2:4 needs
        ${(-prPct).toFixed(1)}% fewer cycles (${int(pr.dense)} → ${int(pr.s24)} ${tag("computed", pr.how + "; " + pr.src)}).` : ""}`],
      ["energy", "Less energy for every drawing",
       `Energy is power times time. The 2:4 design draws less power while it runs and also finishes sooner, so each drawing
        costs less energy. Computed from Vivado's power estimate after place and route, with real wire delays and a real clock
        buffer in both designs; the board has no power sensor.`, gate]
    ];
  }

  // ---------------------------------------------------------------- per-chapter animation, played once on scroll
  const play = {
    input(el) {
      const tl = G.timeline();
      // arrows grow along their direction (they point down when the card is too narrow for one row)
      const down = (a) => a.offsetHeight > a.offsetWidth;
      tl.from(el.querySelectorAll(".px14 i.ink"), { scale: 0, duration: .3, stagger: { each: .012, from: "start" } })
        .from(el.querySelectorAll(".flow-arrow"), { scaleX: (i, a) => down(a) ? 1 : 0, scaleY: (i, a) => down(a) ? 0 : 1,
              transformOrigin: (i, a) => down(a) ? "top" : "left", duration: .4, stagger: .35 }, .3)
        .from(el.querySelectorAll(".maps i"), { x: -20, autoAlpha: 0, duration: .4, stagger: .1 }, .5)
        .from(el.querySelectorAll(".strip i"), { scaleY: 0, transformOrigin: "bottom", duration: .25, stagger: .015 }, .9)
        .from(el.querySelectorAll(".scores i"), { scaleY: 0, transformOrigin: "bottom", duration: .3, stagger: .03 }, 1.5)
        .to(el.querySelector(".flow-fpga"), { borderColor: "#d6ab47", duration: .4 }, 1.9)
        .to(el.querySelector(".flow-fpga-tag"), { color: "#d6ab47", duration: .4 }, 1.9);
      return tl;
    },
    matrix(el) {
      const b = el.querySelector(".mac-big b"), tl = G.timeline();
      if (!b) return tl;
      const o = { v: 0 }, to = Number(b.dataset.to);
      tl.from(el.querySelectorAll(".mac-bar"), { scaleX: 0, transformOrigin: "left", duration: .9, stagger: .2, ease: "power3.out" })
        .to(o, { v: to, duration: 1.4, ease: "power2.out", onUpdate: () => { b.textContent = int(o.v); } }, 0);
      return tl;
    },
    prune(el) {
      const tl = G.timeline();
      tl.from(el.querySelectorAll(".wt"), { y: 20, autoAlpha: 0, duration: .35, stagger: .04 })
        .add(() => el.querySelectorAll(".wt.drop").forEach(w => w.classList.add("zero")), "+=.4")
        .add(() => el.querySelectorAll(".wt.keep").forEach(w => w.classList.add("lit")), "+=.5");
      return tl;
    },
    skip(el) {
      const tl = G.timeline();
      tl.from(el.querySelectorAll(".sk-a, .sk-w, .sk-m"), { autoAlpha: 0, x: -14, duration: .35, stagger: .05 })
        .add(() => { el.querySelector('.sk-a[data-i="0"]').classList.add("sel"); el.querySelector('.sk-a[data-i="3"]').classList.add("sel"); })
        .fromTo(el.querySelectorAll(".sk-wires path"), { strokeDashoffset: 200 }, { strokeDashoffset: 0, duration: .8, stagger: .15 });
      return tl;
    },
    race(el) {
      const tl = G.timeline();
      if (!CYC) return tl;
      const nums = el.querySelectorAll(".r2-row b");
      const bars = el.querySelectorAll(".r2");
      const D = 2.2;
      nums.forEach((b, i) => {
        const o = { v: 0 }, to = Number(b.dataset.to), d = D * to / CYC.dense;
        tl.to(o, { v: to, duration: d, ease: "none", onUpdate: () => { b.textContent = int(o.v); } }, 0)
          .fromTo(bars[i], { scaleX: 0 }, { scaleX: 1, transformOrigin: "left", duration: d, ease: "none" }, 0);
      });
      tl.add(() => el.querySelectorAll(".r2-row")[1].classList.add("won"), D * CYC.sparse / CYC.dense);
      return tl;
    },
    energy(el) {
      return G.timeline().from(el.querySelectorAll(".eq-t, .eq-op, .how-aside, .ch-art .grp-cap"), { y: 24, autoAlpha: 0, duration: .5, stagger: .12 });
    }
  };

  // ---------------------------------------------------------------- page
  let io = null, onScroll = null;
  const page = {
    render() {
      const n = numbers();
      const ch = chapters(n);
      return `
      <section class="page how" aria-labelledby="how-title">
        <div class="how-rail" aria-hidden="true"><span class="how-fill" id="how-fill"></span>
          ${ch.map((c, i) => `<i style="top:${(100 * i / (ch.length - 1)).toFixed(1)}%"></i>`).join("")}</div>
        <header class="how-head">
          <p class="kicker">How it works · six steps, about two minutes</p>
          <h1 class="hw-title" id="how-title">Half the multiplies where it counts.<br><span>Almost the same accuracy.</span></h1>
          ${n.mac && n.acc ? `<p class="how-lead how-note">&minus;${n.mac.cut.toFixed(1)}% multiplies on the chip for the whole CNN ${tag("computed", "conv2 and fc halved: (" + int(n.mac.conv2) + " + " + int(n.mac.fc) + ") / 2 / " + int(n.mac.total))}; accuracy ${n.acc.mix20.dense.toFixed(2)}% &rarr; ${n.acc.mix20.s24.toFixed(2)}% ${tag("computed", (n.acc.src || {}).mix20 || "")}</p>` : ""}
          <p class="how-lead">Scroll down. Each step animates as it comes into view.</p>
          <div class="how-scroll" aria-hidden="true"><i></i></div>
        </header>
        ${ch.map(([k, title, body, extra], i) => `
        <article class="ch ${i % 2 ? "flip" : ""}" data-k="${k}" aria-labelledby="ch-${k}">
          <div class="ch-copy">
            <p class="ch-num">${String(i + 1).padStart(2, "0")}</p>
            <h2 class="ch-h" id="ch-${k}">${title}</h2>
            <p class="ch-body">${body}</p>
            ${extra || ""}
          </div>
          <div class="ch-art">${art[k](n)}</div>
        </article>`).join("")}
        <footer class="how-end">
          <h2 class="ch-h">Now try it yourself.</h2>
          <div class="how-cta">
            <a class="btn" href="#/demo">Draw something<span class="pulse"></span></a>
            <a class="btn btn-ghost" href="#/hardware">See the numbers<span class="pulse"></span></a>
          </div>
        </footer>
      </section>`;
    },
    enter() {
      const arts = document.querySelectorAll(".ch");
      if (!G || reduce || !("IntersectionObserver" in root)) { arts.forEach(a => finish(a)); }
      else {
        arts.forEach(a => { a.dataset.state = "wait"; });
        io = new IntersectionObserver((es) => es.forEach(e => {
          if (!e.isIntersecting || e.target.dataset.state !== "wait") return;
          const a = e.target; a.dataset.state = "done"; io.unobserve(a);
          G.from(a.querySelectorAll(".ch-copy > *"), { y: 30, autoAlpha: 0, duration: .6, stagger: .08, ease: "power3.out" });
          const tl = play[a.dataset.k] && play[a.dataset.k](a);
          if (tl) tl.delay(.25);
        }), { threshold: .35 });
        arts.forEach(a => io.observe(a));
        G.from(".how-head > *", { y: 30, autoAlpha: 0, duration: .7, stagger: .1, ease: "power3.out" });
      }
      const fill = $("#how-fill");
      onScroll = () => {
        const max = document.documentElement.scrollHeight - innerHeight;
        if (fill) fill.style.height = (max > 0 ? 100 * scrollY / max : 0).toFixed(1) + "%";
      };
      addEventListener("scroll", onScroll, { passive: true }); onScroll();
      return true;     // this page animates itself
    },
    leave() { if (io) io.disconnect(); io = null; if (onScroll) removeEventListener("scroll", onScroll); onScroll = null; }
  };

  // final state without animation (reduced motion, or no IntersectionObserver)
  function finish(a) {
    a.querySelectorAll(".wt.drop").forEach(w => w.classList.add("zero"));
    a.querySelectorAll(".wt.keep").forEach(w => w.classList.add("lit"));
    a.querySelectorAll(".sk-a[data-i='0'], .sk-a[data-i='3']").forEach(s => s.classList.add("sel"));
    a.querySelectorAll("[data-to]").forEach(b => { b.textContent = int(Number(b.dataset.to)); });
    a.querySelectorAll(".r2-row").forEach((r, i) => i === 1 && r.classList.add("won"));
  }

  root.GKHOW = page;
})(window);
