// dashboard/js/how.js -- "How it works": six short chapters, each animates once as it scrolls into view.
// Numbers come from data/hw.js (Vivado) when present; nothing is invented. Exposed as window.GKHOW.
(function (root) {
  "use strict";
  const $ = (s, r = document) => r.querySelector(s);
  const G = root.gsap;
  const reduce = root.matchMedia("(prefers-reduced-motion: reduce)").matches;
  const CYC = { dense: 1227, sparse: 630 };        // board cycles for the 20-class network (board testbench)
  const sgn = (x, d) => (x < 0 ? "−" : "+") + Math.abs(x).toFixed(d);
  const mean = (a) => a.reduce((s, x) => s + x, 0) / a.length;

  // a hand-drawn "7" on a 14 x 14 grid, for the first chapter
  const SEVEN = ["..............", "..............", "...#########..", "...##########.", "..........###.", ".........###..",
                 "........###...", ".......###....", "......###.....", ".....###......", ".....##.......", "....###.......",
                 "....##........", ".............."];

  function numbers() {
    const hw = root.GK_HW || {}, n = {};
    const so = hw.signoff, pw = hw.power;
    if (so && so.images && Object.keys(so.images).length) {
      const im = Object.values(so.images);
      n.saving = so.mean_saving != null ? so.mean_saving : 100 * (mean(im.map(r => r.s24_nj)) / mean(im.map(r => r.fbase_nj)) - 1);
      n.pRatio = mean(im.map(r => r.s24_mw)) / mean(im.map(r => r.fbase_mw));
    }
    if (pw && pw.cycles) n.tRatio = pw.cycles.s24base / pw.cycles.fbase;
    if (pw && pw.area && pw.area.pgated && pw.area.pbase) n.gLut = 100 * (pw.area.pgated.lut / pw.area.pbase.lut - 1);
    if (pw && pw.energy_nj) {
      const im = Object.values(pw.energy_nj.images);
      if (im.length && im[0].pgated != null) n.gEnergy = 100 * (mean(im.map(r => r.pgated)) / mean(im.map(r => r.pbase)) - 1);
    }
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
    matrix() {
      const cells = Array.from({ length: 20 * 40 }, () => "<i></i>").join("");
      return `<div class="mtx-wrap">
        <div class="mtx-head"><span>400 inputs →</span></div>
        <div class="mtx">${cells}</div>
        <div class="mtx-side"><span>20 answers</span></div>
        <p class="mtx-count"><b data-to="8000">0</b> multiply-adds for every answer</p>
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
    race() {
      return `<div class="race2">
        <div class="r2-row"><span>Standard core</span><div class="r2-track"><i class="r2 std"></i></div><b data-to="${CYC.dense}">0</b></div>
        <div class="r2-row"><span>Our 2:4 core</span><div class="r2-track"><i class="r2 ours" style="--w:${(100 * CYC.sparse / CYC.dense).toFixed(1)}%"></i></div><b data-to="${CYC.sparse}">0</b></div>
        <p class="r2-cap">clock cycles to score all 20 answers, counted on the board design. On the 20 stored images both cores give the same answer.</p>
      </div>`;
    },
    energy(n) {
      if (n.saving == null) return `<p class="grp-cap">Run <code>python scripts/export_dash.py</code> to show the Vivado energy estimate here.</p>`;
      return `<div class="eq how-eq">
        <div class="eq-t"><span>Power</span><b>×${n.pRatio.toFixed(2)}</b><small>more memory busy at once</small></div>
        <div class="eq-op" aria-hidden="true">×</div>
        <div class="eq-t"><span>Time</span><b>×${n.tRatio ? n.tRatio.toFixed(2) : "?"}</b><small>half the cycles</small></div>
        <div class="eq-op" aria-hidden="true">=</div>
        <div class="eq-t gold"><span>Energy</span><b>×${(1 + n.saving / 100).toFixed(2)}</b><small>${sgn(n.saving, 1)}% per answer</small></div>
      </div>`;
    }
  };

  function chapters(n) {
    const acc = n.acc ? ` On handwritten digits it scores ${n.acc.mnist.s24.toFixed(2)}%, against ${n.acc.mnist.dense.toFixed(2)}% for the full network.` : "";
    const gate = (n.gLut != null && n.gEnergy != null)
      ? `<aside class="how-aside"><b>What we tried and dropped.</b> Switching off idle multipliers with clock enables sounded good,
         but on this chip it added ${n.gLut.toFixed(0)}% more logic and ${n.gEnergy >= 0 ? "used " + n.gEnergy.toFixed(1) + "% more" : "saved only " + (-n.gEnergy).toFixed(1) + "%"} energy. The 2:4 design does better by not doing the work at all.</aside>` : "";
    return [
      ["input", "From your drawing to 400 numbers",
       `Your drawing is shrunk to 28 × 28 pixels, like the training images. Those 784 pixels go to the board over the USB cable,
        and the FPGA does the rest. Two small filter layers, each followed by pooling, turn them into 400 numbers. A last layer
        then scores all 20 possible answers.`],
      ["matrix", "That last layer is a lot of multiply-adds",
       `Each of the 20 answers is a weighted sum of the 400 numbers. That is 8,000 multiplications and additions per drawing,
        and it is where the board spends its time and energy.`],
      ["prune", "Half the weights can be zero",
       `We train the network so that in every group of four weights, two are exactly zero. This pattern is called 2:4 sparsity.${acc}`],
      ["skip", "So the hardware skips them",
       `Our core stores only the two weights that are left, each with a 2-bit tag. It never fetches, multiplies or adds the zeros,
        so every lane does twice the useful work per clock cycle.`],
      ["race", "Half the clock cycles",
       `Both cores run on the same FPGA, at the same clock, side by side. The 2:4 core reaches the answer in about half the cycles.`],
      ["energy", "Less energy for every answer",
       `Energy is power times time. Our core draws a bit more power while it runs, but it finishes so much sooner that each answer
        costs less. These numbers come from Vivado, after place and route, with real wire delays.`, gate]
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
      const b = el.querySelector(".mtx-count b"), o = { v: 0 };
      const tl = G.timeline();
      tl.from(el.querySelectorAll(".mtx i"), { autoAlpha: 0, duration: .2, stagger: { grid: [20, 40], from: "start", amount: 1.2 } })
        .to(o, { v: 8000, duration: 1.4, ease: "power2.out", onUpdate: () => { b.textContent = Math.round(o.v).toLocaleString("en-IN"); } }, 0);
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
      const nums = el.querySelectorAll(".r2-row b");
      const bars = el.querySelectorAll(".r2");
      const D = 2.2;
      nums.forEach((b, i) => {
        const o = { v: 0 }, to = Number(b.dataset.to), d = D * to / CYC.dense;
        tl.to(o, { v: to, duration: d, ease: "none", onUpdate: () => { b.textContent = Math.round(o.v); } }, 0)
          .fromTo(bars[i], { scaleX: 0 }, { scaleX: 1, transformOrigin: "left", duration: d, ease: "none" }, 0);
      });
      tl.add(() => el.querySelectorAll(".r2-row")[1].classList.add("won"), D * CYC.sparse / CYC.dense);
      return tl;
    },
    energy(el) {
      return G.timeline().from(el.querySelectorAll(".eq-t, .eq-op, .how-aside"), { y: 24, autoAlpha: 0, duration: .5, stagger: .12 });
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
          <p class="how-lead how-note">&minus;35.8% multiplies on the chip for the whole CNN (computed); accuracy 94.64% &rarr; 94.45%</p>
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
    a.querySelectorAll("[data-to]").forEach(b => { b.textContent = Number(b.dataset.to).toLocaleString("en-IN"); });
    a.querySelectorAll(".r2-row").forEach((r, i) => i === 1 && r.classList.add("won"));
  }

  root.GKHOW = page;
})(window);
