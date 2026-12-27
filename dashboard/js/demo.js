// dashboard/js/demo.js -- the Demo page: drawing pad, board link, hologram replay and the animated reveal of the answer.
// Uses GKCNN (bit-exact integer CNN), GKBOARD (Web Serial), GKHOLO (js/holo.js, optional), GKICONS, gsap. Registers window.GKDEMO.
// Hologram: the 3D board forms only after a successful ping and dissolves when the board disconnects. With a v4 (Stage C)
// board the pixel frame is sent at once, the 7.5 s replay plays, and the board's answer is held until the replay ends.
// "Replay" on the finished answer plays that same upload again from memory; nothing is sent to the board.
// Timeout, bad reply or USB drop stop the replay at once and no answer is shown. A v3 board gets the hologram but no
// whole-CNN replay (that design runs only the fc layer). No WebGL or no holo.js: the page works exactly without it.
(function (root) {
  "use strict";
  const $ = (s, r = document) => r.querySelector(s);
  const G = root.gsap;
  const reduce = root.matchMedia("(prefers-reduced-motion: reduce)").matches;
  const PAD = 560;                       // drawing resolution (CSS scales it)
  const STROKE = 40;                     // pen width at PAD resolution (MNIST-like after scaling to 20 px)
  // simulation mode: whole CNN, one model alone (SIMULATION, results/evidence/phase5/ov_top_mode1.log and _mode2.log via data/hw.js)
  const SIM_CYCLES = (() => { const l = root.GK_HW && root.GK_HW.stagec && root.GK_HW.stagec.latency;
                              return l ? { dense: l.dense.cycles, sparse: l.s24.cycles } : { dense: 25165, sparse: 17567 }; })();
  // All whole-CNN bitstreams answer the ping with version 4. When the scores differ from this page's model, the cycle counts
  // (dense, 2:4) tell which bitstream is probably loaded.
  const KNOWN_V4 = [[68973, 61376, "the older bitstream of Phase 3 (Basys 3)"], [43899, 36302, "the older bitstream of Phase 4 (Basys 3)"],
                    [33984, 26386, "the older bitstream of the job-overlap experiment (same speed as the current one)"]];
  function olderBitstream(cd, cs) {
    const k = KNOWN_V4.find(e => e[0] === cd && e[1] === cs), n = (v) => v.toLocaleString("en-US");
    return (k ? `The cycle counts ${n(cd)} / ${n(cs)} fit ${k[2]}, which holds the weights of an earlier network. `
              : `Its cycle counts ${n(cd)} / ${n(cs)} fit no design this page knows; it may be an older bitstream with other weights. `) +
           "Load the current bitstream with 1_Program_Board.bat (docs/BOARD_TEST_EDGE.md) and connect again.";
  }
  const V3_NOTE = "The Stage A/B bitstream holds the last layer of an earlier network, so its answers do not fit this page's new weights.";
  let ctx = null, drawing = false, last = null, inked = false, lastResult = null, unsub = null;
  let holo = null, entering = false, replay = null, req = 0, inflight = false, revealT = 0;
  const fake = () => !!root.GKFAKEBOARD;                           // ?fakeboard=3|4 (js/fakeboard.js): test mode

  const model = () => root.GK_MODEL;
  const classes = () => model().classes || [...Array(10).keys()].map(String);
  const isDoodle = (k) => k >= 10;
  const label = (k) => classes()[k];

  // ---------------------------------------------------------------- preprocessing: drawing -> 28x28 pixels
  // Crop to the ink, scale the longest side to 20 px, centre in 28 x 28 (the training data format).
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
    // two-step downscale for clean anti-aliasing
    const mid = document.createElement("canvas"); mid.width = tw * 8; mid.height = th * 8;
    const m = mid.getContext("2d"); m.imageSmoothingQuality = "high";
    m.drawImage(canvas, x0, y0, w, h, 0, 0, mid.width, mid.height);
    const out = document.createElement("canvas"); out.width = 28; out.height = 28;
    const o = out.getContext("2d"); o.imageSmoothingQuality = "high";
    o.drawImage(mid, 0, 0, mid.width, mid.height, Math.round((28 - tw) / 2), Math.round((28 - th) / 2), tw, th);
    const px = o.getImageData(0, 0, 28, 28).data, pix = new Array(784);
    for (let i = 0; i < 784; i++) pix[i] = px[i * 4 + 3];      // ink = alpha, 0..255
    return pix;
  }

  // ---------------------------------------------------------------- page
  function render() {
    return `
    <section class="page demo" id="demo" aria-labelledby="d-title">
      <div class="draw-stage" id="draw-stage">
        <div class="pad-wrap">
          <canvas id="pad" width="${PAD}" height="${PAD}" aria-label="Drawing pad. Draw with the mouse, touchpad or a finger."></canvas>
          <p class="pad-empty" id="pad-empty">Draw here</p>
          <i class="fid f1"></i><i class="fid f2"></i><i class="fid f3"></i><i class="fid f4"></i>
        </div>
        <div class="draw-side">
          <h1 class="d-title" id="d-title">Draw a digit or a doodle</h1>
          <p class="d-help">Any digit from 0 to 9, or one of the ten doodles from the guide. Big, and in the middle.</p>
          <div class="link-row">
            <span class="status-chip" id="d-status"><i></i><span>Simulation mode</span></span>
            <button class="btn btn-ghost btn-sm" id="d-connect" type="button">Connect board<span class="pulse"></span></button>
          </div>
          <p class="d-note" id="d-note" role="status"></p>
          <div class="d-actions">
            <button class="btn btn-ghost" id="d-clear" type="button">Clear<span class="pulse"></span></button>
            <button class="btn" id="d-ok" type="button" disabled>OK, read it<span class="pulse"></span></button>
            <button class="btn btn-ghost" id="d-skip" type="button" hidden>Skip to the answer<span class="pulse"></span></button>
          </div>
        </div>
        <div class="holo d-holo" id="d-holo" hidden aria-label="Hologram of the EDGE Artix 7 board: a slowed-down replay of the run"></div>
      </div>
      <div class="reveal" id="reveal" hidden></div>
    </section>`;
  }

  function enter() {
    const pad = $("#pad");
    ctx = pad.getContext("2d");
    ctx.lineCap = "round"; ctx.lineJoin = "round"; ctx.lineWidth = STROKE; ctx.strokeStyle = "#eef2ee";
    inked = false;
    const pos = (e) => { const r = pad.getBoundingClientRect(); return [(e.clientX - r.left) * PAD / r.width, (e.clientY - r.top) * PAD / r.height]; };
    pad.addEventListener("pointerdown", (e) => {
      drawing = true; last = pos(e); pad.setPointerCapture(e.pointerId);
      ctx.beginPath(); ctx.arc(last[0], last[1], STROKE / 2, 0, Math.PI * 2); ctx.fillStyle = "#eef2ee"; ctx.fill();
      ink();
    });
    pad.addEventListener("pointermove", (e) => {
      if (!drawing) return;
      const p = pos(e);
      ctx.beginPath(); ctx.moveTo(last[0], last[1]); ctx.lineTo(p[0], p[1]); ctx.stroke();
      last = p;
    });
    const stop = () => { drawing = false; };
    pad.addEventListener("pointerup", stop); pad.addEventListener("pointercancel", stop);
    $("#d-clear").addEventListener("click", clear);
    $("#d-ok").addEventListener("click", read);
    $("#d-connect").addEventListener("click", toggleBoard);
    $("#d-skip").addEventListener("click", () => { if (holo) holo.skip(); });
    entering = true; unsub = root.GKBOARD.onChange(showLink); entering = false;
    if (!root.GKBOARD.supported()) note("This browser cannot talk to the board. Open the page in Chrome or Edge to connect; simulation mode works everywhere.");
    if (location.hash.endsWith("?again")) history.replaceState(null, "", "#/demo");
    return null;
  }
  function leave() {
    if (unsub) unsub(); unsub = null;
    req++; replay = null; clearTimeout(revealT);                 // a reply that arrives later is ignored
    dropHolo();
  }

  // ---------------------------------------------------------------- hologram (optional: page works without it)
  function startHolo(instant) {
    if (holo || !root.GKHOLO || typeof root.GKHOLO.create !== "function") return holo;
    const box = $("#d-holo"), sec = $("#demo");
    if (!box || !sec) return null;
    box.hidden = false; sec.classList.add("holo-on");
    try { holo = root.GKHOLO.create(box, { reduce, keys: false }); } catch (e) { holo = null; }
    if (!holo || !holo.ok) { if (holo) holo.destroy(); holo = null; box.hidden = true; sec.classList.remove("holo-on"); return null; }
    holo.on("done", holoDone);
    holo.on("state", (st) => { if (st === "off") dropHolo(); });        // dissolved after a disconnect
    holo.connect({ instant });
    return holo;
  }
  function dropHolo() {
    if (holo) { try { holo.destroy(); } catch (e) {} }
    holo = null; noReplay();
    const box = $("#d-holo"), sec = $("#demo");
    if (box) { box.hidden = true; box.innerHTML = ""; }
    if (sec) sec.classList.remove("holo-on");
  }
  function replayButtons(on) {
    const ok = $("#d-ok"), sk = $("#d-skip"), cl = $("#d-clear");
    if (sk) sk.hidden = !on;                                       // during the replay Skip takes the place of Clear and OK
    if (cl) { cl.disabled = on; cl.hidden = on; }
    if (ok) { ok.disabled = on || !inked; ok.hidden = on; }
  }
  function holoDone() {
    const r = replay; replay = null;
    replayButtons(false);
    if (!r || !r.res) return;
    note("");
    clearTimeout(revealT);
    revealT = setTimeout(() => { lastResult = r.res; root.GKLAST = r.res; reveal(r.res, true); }, reduce ? 300 : 1100);
  }
  function noReplay() { const b = $("#rv-replay"); if (b) b.remove(); }
  // the finished upload once more: the hologram draws it from its own copy, no byte goes to the board
  function playAgain(res) {
    const stage = $("#draw-stage"), rv = $("#reveal");
    if (replay || !holo || !stage || !rv) return;
    if (!holo.replay()) { noReplay(); return; }                    // e.g. the link dropped meanwhile
    rv.hidden = true; stage.hidden = false;
    req++; replay = { my: req, res, again: true };
    replayButtons(true);
    note("Replay of your last drawing. Nothing is sent to the board.");
    holo.pause(false);
  }
  // stop the replay at once and show no answer (timeout, bad reply, USB drop)
  function stopReplay(msg) {
    req++; replay = null;
    replayButtons(false);
    note(msg, true);
  }

  function ink() {
    if (inked) return;
    inked = true;
    $("#d-ok").disabled = false;
    if (G && !reduce) G.to("#pad-empty", { autoAlpha: 0, duration: .25 }); else $("#pad-empty").style.opacity = 0;
  }
  function clear() {
    if (replay) return;
    if (holo) holo.clearResult();
    ctx.clearRect(0, 0, PAD, PAD); inked = false;
    $("#d-ok").disabled = true;
    if (G && !reduce) G.to("#pad-empty", { autoAlpha: 1, duration: .3 }); else $("#pad-empty").style.opacity = 1;
    if (G && !reduce) G.fromTo("#pad", { opacity: .4 }, { opacity: 1, duration: .35 });
  }
  function note(t, warn) { const n = $("#d-note"); if (!n) return; n.textContent = t || ""; n.classList.toggle("warn", !!warn); }

  function showLink(s) {
    const chip = $("#d-status"), btn = $("#d-connect");
    if (!chip) return;
    chip.classList.toggle("on", s.connected);
    chip.querySelector("span").textContent = s.connected ? (fake() ? "FAKE BOARD connected: " : "Board connected: ") + s.info.stage : "Simulation mode";
    if (s.connected && !holo) startHolo(entering);                // forms only after a successful ping
    if (!s.connected && holo) {
      if (replay) stopReplay(replay.again ? "The USB link dropped, so the replay stopped. Reconnect the board, then press OK again."
                                          : "The USB link dropped during the run, so no answer is shown. Reconnect the board, then press OK again.");
      noReplay();
      holo.disconnect();                                        // dissolves, then removes itself
    }
    btn.firstChild.nodeValue = s.connected ? "Disconnect" : "Connect board";
    btn.disabled = !s.supported;
  }
  async function toggleBoard() {
    const B = root.GKBOARD;
    if (B.state().connected) {
      if (replay) stopReplay(replay.again ? "Disconnected, so the replay stopped." : "Disconnected during the run, so no answer is shown.");
      await B.disconnect(); note("Disconnected. Answers now come from the simulation, which gives exactly the same result."); return; }
    note("Choose the port called USB Serial Port in the browser's list.");
    try {
      const inf = await B.connect();
      const n = classes().length;
      if (inf.classes === n && inf.protocol === 3 && !fake()) note(`Connected to the board: ${inf.stage}. ${V3_NOTE} Load the current bitstream (1_Program_Board.bat) for a real comparison.`, true);
      else note(inf.classes === n ? `Connected to the ${fake() ? "FAKE BOARD (test mode, not hardware)" : "board"}: ${inf.stage}, ${inf.classes} classes.`
                             : `Connected (${inf.stage}), but the board was built for ${inf.classes} classes and this page expects ${n}. Rebuild the bitstream from the same training run.`, inf.classes !== n);
    } catch (e) {
      const why = { "unsupported": "This browser cannot talk to the board. Use Chrome or Edge.",
                    "no-answer": "That port did not answer like the board. Check that the design is programmed, then try the other port.",
                    "not-board": "Something answered, but it is not this design. Load the current bitstream with 1_Program_Board.bat (docs/BOARD_TEST_EDGE.md), then try again.",
                    "bad-version": `The board runs design version ${e.version}, which this page does not support (only 3 = Stage A/B and 4 = Stage C). Not connected; answers come from the simulation.`,
                    "checksum": "The board's reply was garbled. Unplug and replug the cable, then connect again." }[e.message];
      if (e.name === "NotFoundError") note("No port chosen. Press Connect board again when the board is plugged in.");
      else note(why || "Could not open the port: " + e.message, true);
    }
  }

  // ---------------------------------------------------------------- read: compute, ask the board, reveal
  async function read() {
    if (replay) return;
    const pix = toPixels($("#pad"));
    if (!pix) return;
    $("#d-ok").disabled = true;
    const r = root.GKCNN.classify(model(), pix);
    let src = "sim", hw = null, verified = null, proto = null;
    const st = root.GKBOARD.state();
    if (st.connected && st.info.protocol === 4) { readV4(pix, r); return; }
    if (st.connected) {
      try {
        proto = st.info.protocol;                     // 3: FC-input frame (Stage A/B) | 4: pixel frame (Stage C)
        if (proto === 4) hw = await root.GKBOARD.classifyPixels(pix, classes().length);
        else if (proto === 3) hw = await root.GKBOARD.classify(r.fcDense, r.fcSparse, classes().length);
        else throw new Error("wrong-protocol");
        src = "board";
        verified = hw.predDense === r.predDense && hw.predSparse === r.predSparse &&
                   hw.scoresDense.every((v, i) => v === r.scoresDense[i]) && hw.scoresSparse.every((v, i) => v === r.scoresSparse[i]);
      } catch (e) {
        hw = null; src = "sim"; verified = null; proto = null;   // never show a partial board answer
        note(e.message === "timeout" ? "The board did not answer within 2 seconds, so this answer comes from the simulation. Check the cable and press OK again."
           : e.message === "board-checksum" ? "The board received a corrupted frame and did not run it, so this answer comes from the simulation. Press OK again."
           : e.message === "wrong-protocol" ? "The connected design version is not supported here, so this answer comes from the simulation."
                                            : "The board reported a transfer error, so this answer comes from the simulation.", true);
      }
    }
    const res = {
      pix, src, verified, proto,
      predDense: hw ? hw.predDense : r.predDense, predSparse: hw ? hw.predSparse : r.predSparse,
      scoresDense: hw ? hw.scoresDense : r.scoresDense, scoresSparse: hw ? hw.scoresSparse : r.scoresSparse,
      cyclesDense: hw ? hw.cyclesDense : SIM_CYCLES.dense, cyclesSparse: hw ? hw.cyclesSparse : SIM_CYCLES.sparse,
      ms: hw ? hw.roundTripMs : null
    };
    if (src === "board" && fake()) res.fake = true;
    lastResult = res; root.GKLAST = res;
    reveal(res);
  }

  // v4 (Stage C): send the frame at once; with the hologram, play the replay and hold the board's answer until it ends.
  // Any failure: no answer at all (never a simulated one in its place).
  async function readV4(pix, r) {
    if (inflight) { note("The previous frame is still waiting for the board. Try again in a moment.", true); $("#d-ok").disabled = !inked; return; }
    const my = ++req, n = classes().length;
    const h = holo && holo.send(pix);
    replay = { my, res: null };
    replayButtons(true);
    note(h ? "Sending the pixel data to the board…" : "Sending the pixel data to the board…");
    let hw = null, err = null;
    inflight = true;
    try { hw = await root.GKBOARD.classifyPixels(pix, n); } catch (e) { err = e; }
    inflight = false;
    if (my !== req) return;                                       // page left, USB dropped or disconnected meanwhile
    if (err) {
      const msg = err.message === "timeout" ? "The board did not answer within 2 seconds, so no answer is shown. Check the cable and press OK again."
                : err.message === "board-checksum" ? "The board received a corrupted frame and did not run it, so no answer is shown. Press OK again."
                : err.message === "checksum" || err.message === "length" || err.message === "marker" ? "The board's reply was garbled, so no answer is shown. Press OK again."
                : err.message === "not-connected" ? "The board is not connected, so no answer is shown."
                : "The board reported a transfer error, so no answer is shown.";
      if (holo) holo.fail(msg);
      stopReplay(msg);
      return;
    }
    const verified = hw.predDense === r.predDense && hw.predSparse === r.predSparse &&
                     hw.scoresDense.every((v, i) => v === r.scoresDense[i]) && hw.scoresSparse.every((v, i) => v === r.scoresSparse[i]);
    const res = { pix, src: "board", verified, proto: 4, fake: fake(),
                  predDense: hw.predDense, predSparse: hw.predSparse, scoresDense: hw.scoresDense, scoresSparse: hw.scoresSparse,
                  cyclesDense: hw.cyclesDense, cyclesSparse: hw.cyclesSparse, ms: hw.roundTripMs };
    if (h && holo && holo.result({ predDense: res.predDense, predSparse: res.predSparse, cyclesDense: res.cyclesDense,
                                   cyclesSparse: res.cyclesSparse, badge: res.fake ? "fake" : "board" })) {
      replay.res = res;                                           // shown when the replay ends (or on Skip / Esc / click)
      note(res.fake ? "The FAKE BOARD answered. Watch the replay, or skip to the answer." : "The board answered. Watch the replay, or skip to the answer.");
      return;
    }
    replay = null; replayButtons(false); note("");                // no hologram: reveal as before
    lastResult = res; root.GKLAST = res;
    reveal(res);
  }

  function topK(scores, scale, k) {
    const s = scores.map(v => v * scale), mx = Math.max(...s);
    const e = s.map(v => Math.exp(v - mx)), z = e.reduce((a, b) => a + b, 0);
    return e.map((v, i) => [i, v / z]).sort((a, b) => b[1] - a[1]).slice(0, k);
  }
  const glyph = (k, cls) => isDoodle(k) ? root.GKICONS.icon(label(k), cls) : `<span class="${cls} digit">${label(k)}</span>`;

  // tagline about the two answers: never claims agreement that did not happen
  function answerLine(res) {
    return res.predDense === res.predSparse ? "Same answer."
                                            : "Different answers: the 2:4 model is a slightly different model.";
  }

  function revealHTML(res) {
    const scale = (model().score_scale || {}).s24 || 0;
    const top = scale ? topK(res.scoresSparse, scale, 4) : null;
    const k = res.predSparse, agree = res.predDense === res.predSparse;
    const pct = Math.round(100 * (1 - res.cyclesSparse / res.cyclesDense));
    const wholeCnn = res.src === "board" && res.proto === 4;     // Stage C: whole CNN, both models share the dense core for conv1
    const sim = res.src !== "board";                              // simulation: whole CNN in this browser, one model alone
    const answer = answerLine(res);                               // "Same answer." only when both predictions agree
    const fk = res.src === "board" && res.fake;
    const by = wholeCnn ? "Read by the FPGA, whole CNN from the pixels. " : "Read by the FPGA. ";
    const srcLine = fk ? "FAKE BOARD: test mode, not hardware. " + (res.verified ? "Its scores match this page's model." : "Its scores differ from this page's model (a test reply).") +
                         (wholeCnn ? "" : " A real Stage A/B bitstream holds the weights of an earlier network and would not match.")
      : res.src === "board"
      ? by + (res.verified ? "Its 40 scores match this page's model bit for bit."
                           : "Its scores differ from this page's model. " + (wholeCnn ? olderBitstream(res.cyclesDense, res.cyclesSparse) : V3_NOTE + " Do not trust this answer."))
      : "Simulation: the same integer arithmetic as the FPGA, computed in this browser.";
    return `
      <div class="rv-grid">
        <div class="rv-answer">
          <p class="rv-kicker">${fk ? "The FAKE BOARD (test mode) read" : res.src === "board" ? "The board read" : "The simulation read"}</p>
          <div class="rv-glyph" id="rv-glyph">${glyph(k, "rv-big")}</div>
          <p class="rv-name" id="rv-name">${isDoodle(k) ? label(k) : "the digit " + label(k)}</p>
          <p class="rv-agree ${agree ? "" : "warn"}">${agree ? (wholeCnn || sim ? "Both models agree." : "Both cores agree.") : `The standard ${wholeCnn || sim ? "model" : "core"} read ${isDoodle(res.predDense) ? label(res.predDense) : "the digit " + label(res.predDense)}.`}</p>
          <p class="rv-src"><span class="dot ${fk ? "fake" : res.src}"></span>${srcLine}</p>
        </div>
        <div class="rv-side">
          <div class="rv-block">
            <h2 class="rv-h">${wholeCnn ? "Clock cycles until each model finishes" : sim ? "Clock cycles for the whole CNN, one model alone" : "Clock cycles for this drawing"}</h2>
            <div class="race-row"><span>Standard</span><i class="rbar dim" style="--w:100%"></i><b data-n="${res.cyclesDense}">0</b></div>
            <div class="race-row"><span>Ours, 2:4</span><i class="rbar gold" style="--w:${(100 * res.cyclesSparse / res.cyclesDense).toFixed(1)}%"></i><b data-n="${res.cyclesSparse}">0</b></div>
            ${wholeCnn
              ? `<p class="rv-claim">Whole CNN on the chip. ${answer} <span>${pct}% sooner.</span></p>
                 <p class="rv-src"><span>Both models share the board: the standard core runs both conv1 layers first, then each model runs
                   its conv2 and FC layer on its own core. At 100 MHz: ${Math.floor(res.cyclesDense / 100)} µs vs ${Math.floor(res.cyclesSparse / 100)} µs.
                   ${fk ? `<span class="mtag fake">FAKE BOARD</span>` : `<span class="mtag board" title="cycle counts returned by the board in its reply">measured on the board</span>`}</span></p>`
              : sim ? `<p class="rv-claim">Whole CNN. ${answer} <span>${Math.round(100 * (1 - res.cyclesSparse / res.cyclesDense))}% fewer cycles.</span></p>
                 <p class="rv-src"><span>Cycle counts from the simulation of the hardware at 100 MHz, the same for every drawing.
                   <span class="mtag sim">simulation</span></span></p>`
              : `<p class="rv-claim">Half the work. ${answer} <span>${pct}% fewer cycles.</span></p>`}
          </div>
          ${top ? `<div class="rv-block">
            <h2 class="rv-h">How sure it is</h2>
            ${top.map(([i, p]) => `<div class="conf-row"><span class="conf-ico">${isDoodle(i) ? root.GKICONS.icon(label(i)) : `<b>${label(i)}</b>`}</span>
              <span class="conf-name">${isDoodle(i) ? label(i) : "digit " + label(i)}</span>
              <i class="cbar" style="--w:${(100 * p).toFixed(1)}%"></i><span class="conf-pct">${(100 * p).toFixed(p > .995 ? 1 : 0)}%</span></div>`).join("")}
          </div>` : ""}
        </div>
      </div>
      <div class="rv-actions">
        <button class="btn btn-ghost" id="rv-again" type="button">Draw another<span class="pulse"></span></button>
        <button class="btn" id="rv-power" type="button">View hardware numbers<span class="pulse"></span></button>
      </div>`;
  }

  // the signature moment: drawing -> 28x28 pixels -> two cores race -> answer lands
  function reveal(res, direct) {
    const stage = $("#draw-stage"), rv = $("#reveal");
    if (!stage || !rv) return;
    rv.innerHTML = revealHTML(res);
    if (direct && holo) $("#rv-again").insertAdjacentHTML("afterend", `<button class="btn btn-ghost" id="rv-replay" type="button">Replay<span class="pulse"></span></button>`);
    const wire = () => {
      const pb = $("#rv-replay"); if (pb) pb.addEventListener("click", () => playAgain(res));
      $("#rv-again").addEventListener("click", () => {
        rv.hidden = true; stage.hidden = false; clear(); note("");
        if (holo) { holo.clearResult(); holo.pause(false); }
        if (G && !reduce) G.from(stage.children, { y: 24, autoAlpha: 0, duration: .5, stagger: .08, ease: "power3.out" });
      });
      $("#rv-power").addEventListener("click", () => setTimeout(() => root.GKAPP.go("hardware"), 260));
    };
    const countUp = () => rv.querySelectorAll(".race-row b").forEach(b => {
      const n = Number(b.dataset.n);
      const fmt = (v) => Math.round(v).toLocaleString("en-US");
      if (!G || reduce) { b.textContent = fmt(n); return; }
      const o = { v: 0 }; G.to(o, { v: n, duration: 1.4 * n / res.cyclesDense, ease: "none", onUpdate: () => b.textContent = fmt(o.v) });
    });
    if (direct && holo) holo.pause(true);                          // the reveal covers the hologram: stop drawing it
    if (!G || reduce) { stage.hidden = true; rv.hidden = false; countUp(); wire(); return; }
    if (direct) {                                                 // after the hologram replay: the answer comes straight in
      stage.hidden = true; rv.hidden = false; wire();
      G.timeline({ defaults: { ease: "power3.out" } })
        .from("#rv-glyph", { scale: .3, autoAlpha: 0, duration: .8, ease: "back.out(1.6)" })
        .from(rv.querySelectorAll(".rv-answer > :not(#rv-glyph)"), { y: 20, autoAlpha: 0, duration: .5, stagger: .08 }, "-=.5")
        .from(rv.querySelectorAll(".rv-block"), { x: 40, autoAlpha: 0, duration: .6, stagger: .15 }, "-=.6")
        .from(rv.querySelectorAll(".rbar"), { width: 0, duration: 1.4, ease: "none", stagger: 0 }, "<")
        .add(countUp, "<")
        .from(rv.querySelectorAll(".cbar"), { width: 0, duration: .9, stagger: .08 }, "-=.6")
        .from(".rv-actions", { y: 20, autoAlpha: 0, duration: .5 }, "-=.4");
      return;
    }

    // 1. the drawing becomes the 28 x 28 grid the network actually sees (one canvas: cheap to animate)
    const wrap = stage.querySelector(".pad-wrap");
    const grid = document.createElement("canvas");
    grid.className = "pix-grid"; grid.width = 560; grid.height = 560;
    const g = grid.getContext("2d");
    for (let i = 0; i < 784; i++) {
      const x = (i % 28) * 20, y = Math.floor(i / 28) * 20, a = res.pix[i] / 255;
      g.fillStyle = "rgba(166,189,180,.07)"; g.fillRect(x + 1, y + 1, 18, 18);
      if (a > 0) { g.fillStyle = `rgba(241,207,114,${a.toFixed(3)})`; g.fillRect(x + 1, y + 1, 18, 18); }
    }
    wrap.appendChild(grid);
    const lanes = `<div class="core-lanes">${"<i></i>".repeat(8)}</div>`;
    const chip = document.createElement("div");
    chip.className = "mini-chip";
    chip.innerHTML = `<div class="core dense"><span>Standard core</span>${lanes}</div><div class="core sparse"><span>Our 2:4 core</span>${lanes}</div>`;
    stage.querySelector(".draw-side").appendChild(chip);
    const tDense = 1.6, tSparse = tDense * res.cyclesSparse / res.cyclesDense;
    const tl = G.timeline({ defaults: { ease: "power3.out" } });
    tl.to("#pad", { autoAlpha: 0, duration: .35 })
      .fromTo(grid, { clipPath: "circle(0% at 50% 50%)" }, { clipPath: "circle(75% at 50% 50%)", duration: .8, ease: "power2.inOut" }, .1)
      .to(stage.querySelectorAll(".draw-side > :not(.mini-chip)"), { autoAlpha: 0, x: 30, duration: .35, stagger: .04 }, .1)
      .fromTo(chip, { autoAlpha: 0, x: 40 }, { autoAlpha: 1, x: 0, duration: .5 }, .55)
      .to(grid, { x: "60%", scale: .18, autoAlpha: 0, duration: .7, ease: "power2.in" }, 1.0)
      .to(wrap, { autoAlpha: .3, duration: .5 }, 1.4)
      // 2. both cores run; the 2:4 core finishes in about half the cycles
      .to(chip.querySelectorAll(".dense .core-lanes i"), { backgroundColor: "rgba(166,189,180,.85)", duration: .12,
                   stagger: { each: .05, repeat: Math.round(tDense / .5), yoyo: true } }, 1.3)
      .to(chip.querySelectorAll(".sparse .core-lanes i"), { backgroundColor: "#f1cf72", duration: .12,
                   stagger: { each: .05, repeat: Math.round(tSparse / .5), yoyo: true } }, 1.3)
      .to(chip.querySelector(".sparse"), { boxShadow: "0 0 0 3px #d6ab47, 0 0 28px rgba(214,171,71,.5)", duration: .3 }, 1.3 + tSparse)
      .to(chip.querySelector(".dense"), { boxShadow: "0 0 0 3px #a6bdb4", duration: .3 }, 1.3 + tDense)
      // 3. the answer lands
      .to(stage, { autoAlpha: 0, duration: .3 }, 1.3 + tDense + .3)
      .add(() => { stage.hidden = true; G.set(stage, { autoAlpha: 1 }); rv.hidden = false; wire(); })
      .from("#rv-glyph", { scale: .3, autoAlpha: 0, duration: .9, ease: "back.out(1.6)" })
      .from(rv.querySelectorAll(".rv-answer > :not(#rv-glyph)"), { y: 20, autoAlpha: 0, duration: .5, stagger: .08 }, "-=.5")
      .from(rv.querySelectorAll(".rv-block"), { x: 40, autoAlpha: 0, duration: .6, stagger: .15 }, "-=.6")
      .from(rv.querySelectorAll(".rbar"), { width: 0, duration: 1.4, ease: "none", stagger: 0 }, "<")
      .add(countUp, "<")
      .from(rv.querySelectorAll(".cbar"), { width: 0, duration: .9, stagger: .08 }, "-=.6")
      .from(".rv-actions", { y: 20, autoAlpha: 0, duration: .5 }, "-=.4");
    // reset the drawing stage for "Draw another"
    tl.add(() => { grid.remove(); chip.remove(); G.set(["#pad", wrap], { autoAlpha: 1 });
                   G.set(stage.querySelectorAll(".draw-side > *"), { clearProps: "all" }); });
  }

  function key(e) {
    if (!$("#reveal") || !$("#reveal").hidden) return;
    if (replay) { if (e.key === "Escape" && holo) holo.skip(); return; }      // Esc during the replay: skip to the answer
    if (e.key === "Enter" && !$("#d-ok").disabled) read();
    if (e.key === "Escape" || e.key === "Backspace") clear();
  }

  root.GKDEMO = { render, enter, leave, key, last: () => lastResult, toPixels, answerLine, revealHTML };   // last two: offline tests
})(window);
