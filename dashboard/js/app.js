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
          <p class="subtitle" id="w-sub">Half the work. Same answer.</p>
          <div class="welcome-actions" id="w-actions">
            <button class="btn" id="w-begin" type="button">Begin the demo<span class="pulse"></span></button>
            <p class="welcome-note">Draw a handwritten digit and watch a Basys&#8209;3 FPGA read it, twice: once the standard way, once with half the work.</p>
          </div>
        </div>
        <footer class="credits" id="w-credits">
          <span><b>Team Gatekeepers</b>, RVCE Electronics &amp; Communication</span>
          <span>Mentor <b>Dr. Abhay Deshpande</b></span>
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

  const soon = (title, line) => ({
    render: () => `<section class="page soon"><h2>${title}</h2><p>${line}</p></section>`,
    enter() { return null; }
  });
  pages.guide    = soon("Guide", "Five steps from plugging in the board to reading its answer. This page is being built next.");
  pages.demo     = soon("Demo", "The drawing pad and the animated reveal of the board's answer. Coming after the guide.");
  pages.hardware = soon("Hardware", "Energy, power, area and timing from the Vivado sign-off.");
  pages.how      = soon("How it works", "A short visual explanation of 2:4 sparsity on the FPGA.");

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
    const swap = () => {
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
    if (p) G.fromTo(p, { left: "-40%" }, { left: "140%", duration: .45, ease: "power2.out" });
  });

  window.addEventListener("hashchange", () => show(route()));
  window.addEventListener("resize", () => {
    markTab(current);
    if (current === "welcome") { buildFabric(); settleFabric(); }
  });
  document.fonts && document.fonts.ready.then(() => markTab(current));
  show(route());
  window.GKAPP = { go };
})();
