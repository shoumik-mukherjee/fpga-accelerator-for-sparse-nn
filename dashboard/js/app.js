// dashboard/js/app.js -- page shell: hash router, page transitions, shared button feel, pages.
// Classic script (no modules) so the dashboard also runs straight from the file system.
(function () {
  "use strict";
  const $ = (s, r = document) => r.querySelector(s);
  const main = $("#main");
  const reduce = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  const G = window.gsap;

  // ---------------------------------------------------------------- pages
  const pages = {};
  // accuracy of the network in data/model.js (Python integer model on the test images)
  const ACC = (k) => { const a = window.GK_MODEL && window.GK_MODEL.accuracy; return a ? a[k].toFixed(2) + "%" : "not loaded"; };

  pages.welcome = {
    render() {
      return `
      <section class="page welcome" aria-labelledby="w-title">
        <div class="fabric" id="fabric" aria-hidden="true"></div>
        <div class="welcome-copy">
          <h1 class="title" id="w-title">
            <span class="line"><span>Your digit,</span></span>
            <span class="line"><span>decoded in silicon.</span></span>
          </h1>
          <p class="subtitle" id="w-sub">Half the multiplies where it counts. Almost the same accuracy.
            <span class="sub-note">&minus;35.8% multiplies on the chip for the whole CNN (computed); accuracy ${ACC("dense")} &rarr; ${ACC("s24")}</span></p>
          <div class="welcome-actions" id="w-actions">
            <button class="btn" id="w-begin" type="button">Begin the demo<span class="pulse"></span></button>
            <p class="welcome-note">Draw a digit or a quick doodle and watch a Basys&#8209;3 FPGA read it, twice: once the standard way, once with half the multiplies in conv2 and fc.</p>
          </div>
        </div>
        <footer class="credits" id="w-credits">
          <span><b>Team Gatekeepers</b></span>
        </footer>
      </section>`;
    },
    enter(first) {
      buildFabric();
      $("#w-begin").addEventListener("click", () => setTimeout(() => go("guide"), 260));
      const seen = sessionStorage.getItem("gk_intro") === "1";
      if (!G || reduce || seen || !first) { settleFabric(); return null; }
      sessionStorage.setItem("gk_intro", "1");
      return introTimeline();
    }
  };

  // ---------------------------------------------------------------- guide: five steps, one at a time
  const I = (n, c) => window.GKICONS.icon(n, c);
  // SIMULATION of the board design (data/hw.js): cycles until each model finishes, both models sharing the board; null = no data
  const RACE = (window.GK_HW && window.GK_HW.stagec && window.GK_HW.stagec.both_cycles) || null;
  const DOODLES = ["house", "sun", "fish", "car", "star", "clock", "tree", "apple", "flower", "smiley face"];
  const steps = [
    { short: "Plug in", title: "Plug in the board",
      body: `Connect the Basys&#8209;3 to this laptop with its micro&#8209;USB cable, using the port labelled <b>PROG/UART</b>.
             Slide the power switch to <b>ON</b>. A red power light comes on.`,
      art: () => `<div class="art-pair">${I("usb", "art-ico")}${I("board", "art-ico")}</div>` },
    { short: "Program", title: "Load the design",
      body: `Close any Vivado Hardware Manager. Then, in a PowerShell window in the project folder, run
             <code>scripts/board_up.py</code> with the phase5 bitstream; the exact command is in <code>docs/BOARD_TEST_PHASE5.md</code>.
             It loads the whole-CNN design over the cable and checks that the board answers. Name the bitstream: without
             <code>--bit</code> the script loads an older one with other weights.
             Wait for the last line: <b>BOARD READY (version 04, 20 classes)</b>.`,
      art: () => `<div class="art-pair">${I("chip", "art-ico")}<pre class="term-demo" aria-hidden="true">&gt; python scripts/board_up.py --bit ...
...
<b>BOARD READY (version 04, 20 classes)</b></pre></div>` },
    { short: "Connect", title: "Connect this page to the board",
      body: `On the Demo page, press <b>Connect board</b> and pick the port called <b>USB Serial Port</b>. The status turns gold.
             No board with you? Skip this step: the demo runs in simulation mode with exactly the same answers.`,
      art: () => `<div class="art-pair">${I("plug", "art-ico")}<span class="chip-status"><i></i>Board connected</span></div>` },
    { short: "Draw", title: "Draw something",
      body: `Draw one digit from 0 to 9, or one of these ten doodles. Make it big and keep it in the middle, then press <b>OK</b>.`,
      art: () => `<div class="doodle-grid">${DOODLES.map(n => `<figure>${I(n)}<figcaption>${n}</figcaption></figure>`).join("")}</div>` },
    { short: "Read", title: "Read the answer",
      body: `The board reads your drawing twice: once with the standard model, once with our 2:4 model.
             They usually give the same answer, but not always: the 2:4 model is slightly different (accuracy ${ACC("s24")} vs ${ACC("dense")}).
             ${RACE ? `With both models sharing the board, the 2:4 model finishes ${Math.round(100 * (1 - RACE.s24 / RACE.dense))}% sooner.` : ""}`,
      art: () => !RACE ? I("board", "art-ico") : `<div class="race-demo">
                    <div class="race-row" aria-hidden="true"><span>Standard</span><i class="rbar dim" style="--w:100%"></i><b>${RACE.dense.toLocaleString("en-US")}</b></div>
                    <div class="race-row" aria-hidden="true"><span>Ours, 2:4</span><i class="rbar gold" style="--w:${(100 * RACE.s24 / RACE.dense).toFixed(1)}%"></i><b>${RACE.s24.toLocaleString("en-US")}</b></div>
                    <p class="race-cap">clock cycles until each model finishes, both models sharing the board
                      <span class="mtag sim" title="${RACE.src}">simulation</span></p>
                  </div>` }
  ];
  let stepIx = 0;
  pages.guide = {
    render() {
      return `
      <section class="page guide" aria-labelledby="g-title">
        <ol class="trace" id="g-trace" aria-label="Steps">
          <span class="trace-fill" id="g-fill" aria-hidden="true"></span>
          ${steps.map((st, k) => `<li><button type="button" class="via" data-k="${k}" aria-label="Step ${k + 1}: ${st.short}">
              <span class="via-dot">${k + 1}</span><span class="via-name">${st.short}</span></button></li>`).join("")}
        </ol>
        <div class="step" id="g-step" aria-live="polite"></div>
        <div class="step-nav">
          <button class="btn btn-ghost" id="g-back" type="button">Back<span class="pulse"></span></button>
          <button class="btn" id="g-next" type="button">Next step<span class="pulse"></span></button>
          <span class="step-hint">or use the arrow keys</span>
        </div>
      </section>`;
    },
    enter() {
      drawStep(stepIx, 0);
      $("#g-next").addEventListener("click", () => stepIx === steps.length - 1 ? setTimeout(() => go("demo"), 260) : drawStep(stepIx + 1, 1));
      $("#g-back").addEventListener("click", () => stepIx > 0 && drawStep(stepIx - 1, -1));
      document.querySelectorAll(".via").forEach(b => b.addEventListener("click", () => {
        const k = Number(b.dataset.k); if (k !== stepIx) drawStep(k, k > stepIx ? 1 : -1);
      }));
      return null;
    },
    key(e) {
      if (e.key === "ArrowRight" && stepIx < steps.length - 1) drawStep(stepIx + 1, 1);
      if (e.key === "ArrowLeft" && stepIx > 0) drawStep(stepIx - 1, -1);
    }
  };
  function drawStep(k, dir) {
    const box = $("#g-step");
    if (!box) return;
    const st = steps[k];
    const fill = () => {
      stepIx = k;
      box.innerHTML = `
        <div class="step-copy">
          <p class="step-count">Step ${k + 1} of ${steps.length}</p>
          <h1 class="step-title" id="g-title">${st.title}</h1>
          <p class="step-body">${st.body}</p>
        </div>
        <div class="step-art">${st.art()}</div>`;
      document.querySelectorAll(".via").forEach((b, j) => {
        b.classList.toggle("done", j < k); b.classList.toggle("now", j === k);
        if (j === k) b.setAttribute("aria-current", "step"); else b.removeAttribute("aria-current");
      });
      const pct = (k / (steps.length - 1)) * 100;
      const f = $("#g-fill");
      if (G && !reduce) G.to(f, { width: pct + "%", duration: .6, ease: "power3.inOut" }); else f.style.width = pct + "%";
      $("#g-back").disabled = k === 0;
      $("#g-next").firstChild.nodeValue = k === steps.length - 1 ? "Start drawing" : "Next step";
      if (!G || reduce) return;
      G.from(box.querySelector(".step-copy").children, { x: 40 * (dir || 1), autoAlpha: 0, duration: .55, stagger: .07, ease: "power3.out" });
      // illustrations are "drawn" stroke by stroke, like a pen plotter
      box.querySelectorAll(".step-art path, .step-art circle, .step-art rect").forEach(el => {
        const len = el.getTotalLength ? el.getTotalLength() : 200;
        G.fromTo(el, { strokeDasharray: len, strokeDashoffset: len }, { strokeDashoffset: 0, duration: 1.1, ease: "power2.inOut", delay: .15 });
      });
      G.from(box.querySelectorAll(".doodle-grid figure, .race-row, .race-cap, .chip-status, .term-demo"),
             { y: 14, autoAlpha: 0, duration: .5, stagger: .05, delay: .2, ease: "power2.out" });
      G.from(box.querySelectorAll(".race-row .rbar"), { width: 0, duration: 1.1, stagger: .25, delay: .45, ease: "power3.out" });
    };
    if (dir === 0 || !G || reduce) { fill(); return; }
    G.to(box.children, { x: -30 * dir, autoAlpha: 0, duration: .22, ease: "power2.in", onComplete: fill });
  }
  pages.demo     = window.GKDEMO;
  pages.hardware = window.GKHWPAGE;
  pages.how      = window.GKHOW;
  pages.pipeline = window.GKPIPE;

  // ---------------------------------------------------------------- welcome: FPGA fabric power-up
  // Tiles light up in a wave like a clock tree reaching every logic tile, then settle so that in every
  // group of four tiles exactly two stay lit: the 2:4 pattern the accelerator exploits.
  let keep = [];
  function buildFabric() {
    const f = $("#fabric");
    if (!f) return;
    const w = f.clientWidth || innerWidth, h = f.clientHeight || innerHeight;
    const size = innerWidth < 760 ? 34 : 52;
    const cols = Math.max(8, Math.floor(w / size) & ~3), rows = Math.max(6, Math.ceil(h / size));
    f.style.setProperty("--cols", cols);
    let html = "";
    keep = [];
    for (let r = 0; r < rows; r++) {
      for (let g = 0; g < cols / 4; g++) {
        const a = Math.floor(Math.random() * 4);
        let b = Math.floor(Math.random() * 3); if (b >= a) b++;
        for (let k = 0; k < 4; k++) keep.push(k === a || k === b);
      }
    }
    for (let i = 0; i < rows * cols; i++) html += '<i class="tile"></i>';
    f.innerHTML = html;
    f.dataset.cols = cols; f.dataset.rows = rows;
  }
  function settleFabric() {
    document.querySelectorAll("#fabric .tile").forEach((t, i) => t.classList.toggle("on", keep[i]));
  }
  function introTimeline() {
    const f = $("#fabric");
    const tiles = f.querySelectorAll(".tile");
    const grid = [Number(f.dataset.rows), Number(f.dataset.cols)];
    const tl = G.timeline({ defaults: { ease: "power3.out" } });
    G.set(".title .line > span", { yPercent: 110 });
    G.set(["#w-sub", "#w-actions", "#w-credits", "#bar"], { autoAlpha: 0, y: 16 });
    G.set(tiles, { autoAlpha: 0 });
    tl.to(tiles, { autoAlpha: 1, duration: .5, stagger: { grid, from: [grid[0] - 1, 0], amount: .9 } })
      .to(tiles, {
          backgroundColor: "rgba(214,171,71,.55)", borderColor: "rgba(241,207,114,.9)", duration: .18,
          stagger: { grid, from: [grid[0] - 1, 0], amount: 1.1 },
          onComplete: settleFabric
        }, .35)
      .to(tiles, {
          backgroundColor: (i) => keep[i] ? "rgba(214,171,71,.16)" : "rgba(0,0,0,0)",
          borderColor: (i) => keep[i] ? "rgba(214,171,71,.45)" : "rgba(166,189,180,.14)",
          duration: .5, stagger: { grid, from: [grid[0] - 1, 0], amount: 1.1 },
          clearProps: "backgroundColor,borderColor"
        }, .6)
      .to(".title .line > span", { yPercent: 0, duration: 1.1, stagger: .14, ease: "expo.out" }, 1.25)
      .to("#w-sub", { autoAlpha: 1, y: 0, duration: .8 }, 1.95)
      .to(["#w-actions", "#bar"], { autoAlpha: 1, y: 0, duration: .8, stagger: .1 }, 2.25)
      .to("#w-credits", { autoAlpha: 1, y: 0, duration: .8 }, 2.5);
    return tl;
  }

  // ---------------------------------------------------------------- router + transitions
  let current = null, busy = false, firstLoad = true;
  function route() {
    const name = (location.hash.replace(/^#\/?/, "") || "welcome").split("?")[0];
    return pages[name] ? name : "welcome";
  }
  function go(name) { if (location.hash !== "#/" + name) location.hash = "#/" + name; }

  function markTab(name) {
    const tabs = document.querySelectorAll(".tabs a");
    let active = null;
    tabs.forEach(a => {
      const on = a.dataset.page === name;
      if (on) { a.setAttribute("aria-current", "page"); active = a; } else a.removeAttribute("aria-current");
    });
    const ink = $(".tab-ink");
    if (active) { ink.style.left = active.offsetLeft + 10 + "px"; ink.style.width = active.offsetWidth - 20 + "px"; }
  }

  function show(name) {
    if (busy || name === current) return;
    busy = true;
    const page = pages[name];
    const prev = current && pages[current];
    const swap = () => {
      if (prev && prev.leave) prev.leave();
      main.innerHTML = page.render();
      document.title = (name === "welcome" ? "Sparse Silicon Demo" : name[0].toUpperCase() + name.slice(1) + " · Sparse Silicon Demo");
      markTab(name);
      const tl = page.enter(firstLoad);
      if (!tl && G && !reduce && !firstLoad) {
        G.from(main.querySelector(".page").children, { y: 28, autoAlpha: 0, duration: .7, stagger: .08, ease: "power3.out" });
      }
      if (!firstLoad) main.focus({ preventScroll: true });
      window.scrollTo(0, 0);
      current = name; firstLoad = false; busy = false;
    };
    if (!G || reduce || current === null) { swap(); return; }
    // outgoing: lift and fade while a gold scan line crosses the screen; incoming rises after it
    G.timeline()
      .to(main.querySelector(".page"), { y: -18, autoAlpha: 0, duration: .32, ease: "power2.in" })
      .fromTo("#sweep", { x: -10, autoAlpha: 1 }, { x: innerWidth + 10, duration: .55, ease: "power2.inOut" }, 0)
      .set("#sweep", { autoAlpha: 0 })
      .add(swap, .34);
  }

  // every button gets the same "signal through the pins" response
  document.addEventListener("click", (e) => {
    const b = e.target.closest(".btn");
    if (!b || !G || reduce) return;
    const p = b.querySelector(".pulse");
    if (p) G.fromTo(p, { left: "-40%" }, { left: "140%", duration: .45, ease: "power2.out", onComplete: () => G.set(p, { left: "-40%" }) });
  });

  document.addEventListener("keydown", (e) => {
    if (e.target.closest("input, textarea, [contenteditable]")) return;
    const p = pages[current]; if (p && p.key) p.key(e);
  });
  window.addEventListener("hashchange", () => show(route()));
  window.addEventListener("resize", () => {
    markTab(current);
    const p = pages[current]; if (p && p.resize) p.resize();
    if (current === "welcome") { buildFabric(); settleFabric(); }
  });
  document.fonts && document.fonts.ready.then(() => markTab(current));
  show(route());
  window.GKAPP = { go };
})();
