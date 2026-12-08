// scripts/test_dashboard_v4.js -- offline tests of the dashboard's Stage C (v4) board path. No board access.
//   node scripts/test_dashboard_v4.js        (project root; needs python on PATH or PYTHON=<exe> for test 1)
// 1. frame   : dashboard/js/board.js buildPixelFrame(image k of board/mem/sc_pix.mem) == scripts/board_frame.py
//              --build-only k, byte for byte, for every stored image
// 2. q0      : page rule floor((254p+255)/510) (cnn.js:10) == board rule ((254p+255)*32897)>>24 (stagec_top.v:93-97), p=0..255
// 3. model   : the page's cnn.js scores on the stored pixels == board/mem/scores.mem (what the board sends), so the
//              page's bit-exact check can say "match" on a correct board
// 4. fake board: 171-byte v4 replies built from board/mem/scores.mem + expect.mem + cycles 68973/61376 as the RTL lays
//              them out (basys3_stagec.v:197-213) -> parsePixelReply accepts all 20 with exact values; a status-01
//              reply and a corrupted-checksum reply are rejected
// 5. selftest: GKCNN.selfTest(GK_MODEL, GK_SELFTEST) must be 64/64 (same call as dashboard/selftest.html)
// 7. wording : demo.js reveal ("Same answer." only when pred_d == pred_s; "The simulation read" for sim results) and
//              hardware.js labels (computed 25.6 % as a Vivado estimate, board verification tagged, no stale Stage-B note)
// 6. browser path with a mocked Web Serial port (fake board): connect() by version (3, 4, 5), classifyPixels() on all 20
//    stored images through the real expect()/marker/checksum code, a dropped-byte reply, and protocol mismatches
// 11. how step 01: "How it works" step 01 says "784 pixels" and none of the v3 phrases ("comes in Phase 3", "in this
//     browser", "400 numbers over USB"); HOW_JS=<path> checks another how.js
"use strict";
const fs = require("fs"), path = require("path"), vm = require("vm"), cp = require("child_process");
const ROOT = path.resolve(__dirname, "..");
const P = (...a) => path.join(ROOT, ...a);
const codec = require(P("dashboard", "js", "board.js"));
const CNN = require(P("dashboard", "js", "cnn.js"));
const NCLS = 20, CYC_D = 68973, CYC_S = 61376;         // results/evidence/stagec_step6_sim.log:117

const mem = (f) => fs.readFileSync(P("board", "mem", f), "utf8").split(/\r?\n/).map(s => s.trim()).filter(s => s && !s.startsWith("//"));
const pix = mem("sc_pix.mem").map(h => parseInt(h, 16));
const scores = mem("scores.mem").map(h => parseInt(h, 16) | 0);
const expect = mem("expect.mem").map(h => [parseInt(h.slice(0, 2), 16), parseInt(h.slice(2, 4), 16), parseInt(h.slice(4, 6), 16)]);
const NIMG = pix.length / 784;
const img = (k) => pix.slice(k * 784, (k + 1) * 784);
const gold = (k) => scores.slice(k * 2 * NCLS, (k + 1) * 2 * NCLS);
const hex = (b) => Array.from(b, x => x.toString(16).padStart(2, "0")).join(" ");
let fails = 0;
const report = (name, ok, detail) => { if (!ok) fails++; console.log(`${ok ? "PASS" : "FAIL"}  ${name}: ${detail}`); };

// ---- 1. frame vs scripts/board_frame.py
{
  const py = process.env.PYTHON || "python";
  let same = 0, first = null;
  for (let k = 0; k < NIMG; k++) {
    const out = cp.execFileSync(py, [P("scripts", "board_frame.py"), "--build-only", String(k)], { encoding: "utf8" });
    const lines = out.trim().split(/\r?\n/);
    const ref = lines[1].trim();
    const page = hex(codec.buildPixelFrame(img(k)));
    if (page === ref) same++; else if (first === null) first = k;
    if (k === 0) console.log(`      image 0: page frame ${page.split(" ").length} bytes, chk ${page.slice(-2)} | board_frame.py: ${lines[0]}`);
  }
  report("frame", same === NIMG, `${same}/${NIMG} images byte-identical to board_frame.py --build-only${first === null ? "" : ", first diff image " + first}`);
}

// ---- 2. q0 rule
{
  let bad = 0;
  for (let p = 0; p <= 255; p++) {
    const page = CNN.quantInput(new Array(784).fill(p))[0];
    const hw = Number((BigInt(254 * p + 255) * 32897n) >> 24n) & 0x7F;      // stagec_top.v:94-97 (q0_w = {0, qm[30:24]})
    const py = Math.floor((254 * p + 255) / 510);                            // python/cnn_24.py:271
    if (page !== hw || page !== py) bad++;
  }
  report("q0", bad === 0, `page == board == python for ${256 - bad}/256 pixel values`);
}

// ---- model data used by tests 3 and 5
const sandbox = { window: {} };
vm.createContext(sandbox);
for (const f of ["model.js", "selftest.js"]) vm.runInContext(fs.readFileSync(P("dashboard", "data", f), "utf8"), sandbox);
const MODEL = sandbox.window.GK_MODEL, ST = sandbox.window.GK_SELFTEST;

// ---- 3. page model vs board golden scores
{
  let ok = 0, first = null;
  for (let k = 0; k < NIMG; k++) {
    const r = CNN.classify(MODEL, img(k)), g = gold(k);
    const same = r.scoresDense.every((v, i) => v === g[i]) && r.scoresSparse.every((v, i) => v === g[NCLS + i]) &&
                 r.predDense === expect[k][1] && r.predSparse === expect[k][2];
    if (same) ok++; else if (first === null) first = k;
  }
  report("model", ok === NIMG, `cnn.js on sc_pix.mem == scores.mem + expect.mem for ${ok}/${NIMG} images (40 scores + 2 preds each)${first === null ? "" : ", first diff " + first}`);
}

// ---- 4. fake board
function reply(status, k) {                               // basys3_stagec.v:197-213 byte layout
  const r = new Uint8Array(10 + 8 * NCLS + 1);
  r[0] = 0x5A; r[1] = status;
  if (status === 0) {
    r[2] = expect[k][1]; r[3] = expect[k][2];
    r[4] = CYC_D >> 16; r[5] = (CYC_D >> 8) & 0xFF; r[6] = CYC_D & 0xFF;
    r[7] = CYC_S >> 16; r[8] = (CYC_S >> 8) & 0xFF; r[9] = CYC_S & 0xFF;
    gold(k).forEach((v, n) => { const u = v >>> 0; r[10 + 4 * n] = u >>> 24; r[11 + 4 * n] = (u >>> 16) & 0xFF; r[12 + 4 * n] = (u >>> 8) & 0xFF; r[13 + 4 * n] = u & 0xFF; });
  }
  let s = 0; for (let i = 1; i < r.length - 1; i++) s = (s + r[i]) & 0xFF;
  r[r.length - 1] = s;
  return r;
}
{
  let acc = 0, first = null;
  for (let k = 0; k < NIMG; k++) {
    try {
      const d = codec.parsePixelReply(Array.from(reply(0, k)), NCLS), g = gold(k);
      const exact = d.predDense === expect[k][1] && d.predSparse === expect[k][2] && d.cyclesDense === CYC_D && d.cyclesSparse === CYC_S &&
                    d.scoresDense.every((v, i) => v === g[i]) && d.scoresSparse.every((v, i) => v === g[NCLS + i]);
      if (exact) acc++; else if (first === null) first = k + " (values)";
    } catch (e) { if (first === null) first = k + " (" + e.message + ")"; }
  }
  report("fake-board accept", acc === NIMG, `${acc}/${NIMG} good replies accepted with exact preds, cycles ${CYC_D}/${CYC_S} and 40 scores${first === null ? "" : ", first problem " + first}`);
  const neg = Math.min(...scores);
  console.log(`      (golden scores include negatives, min ${neg}: signed decoding exercised)`);

  const rej = (name, r, want) => {
    let got = "accepted";
    try { codec.parsePixelReply(Array.from(r), NCLS); } catch (e) { got = e.message; }
    report("fake-board reject " + name, got === want, `parser -> "${got}" (want "${want}")`);
  };
  const st1 = reply(1, 0);
  console.log(`      status-01 reply: ${hex(st1.slice(0, 4))} ... ${hex(st1.slice(-2))} (${st1.length} B)`);
  rej("status 01", st1, "board-checksum");
  const bad = reply(0, 7); bad[50] ^= 0x01;
  rej("corrupted checksum", bad, "checksum");
}

// ---- 5. selftest 64/64
{
  const r = CNN.selfTest(MODEL, ST);
  report("selftest", r.errors === 0 && r.n === 64, `${r.n - r.errors}/${r.n} images bit-exact`);
}

// ---- 6. browser path with a mocked Web Serial port
function fakeBoard(version, opts = {}) {
  let push = null, buf = [];
  const answer = (bytes) => setTimeout(() => push(Uint8Array.from(bytes)), 1);
  const onWrite = (f) => {
    buf.push(...f);
    while (buf.length >= 2) {
      if (buf[0] !== 0xA5) { buf.shift(); continue; }
      if (buf[1] === 0x00) {
        buf.splice(0, 2);
        const b = [0x5A, 0x00, 0x47, 0x4B, version, NCLS]; let s = 0; for (let i = 1; i < 6; i++) s = (s + b[i]) & 0xFF;
        answer([...b, s]); continue;
      }
      if (buf[1] === 0x02) {
        if (buf.length < 787) return;
        const fr = buf.splice(0, 787);
        let s = 0x02; for (let i = 2; i < 786; i++) s = (s + fr[i]) & 0xFF;
        if (s !== fr[786]) { answer(reply(1, 0)); continue; }
        const px = fr.slice(2, 786); let k = -1;
        for (let j = 0; j < NIMG && k < 0; j++) if (img(j).every((v, i) => v === px[i])) k = j;
        const r = Array.from(reply(0, k < 0 ? 0 : k));
        if (opts.drop) r.splice(100, 1);                    // lose one byte on the wire
        answer(r); continue;
      }
      buf = [];
    }
  };
  return {
    async open() {}, async close() {},
    writable: { getWriter: () => ({ write: async (b) => onWrite(Array.from(b)), releaseLock() {} }) },
    readable: { getReader: () => ({ read: () => new Promise(res => { push = (v) => res({ value: v, done: false }); }),
                                    releaseLock() {}, cancel: async () => {} }) },
  };
}
async function browserTests() {
  let current = null;
  const ctx = { setTimeout, clearTimeout, performance, Uint8Array, DataView,
                navigator: { serial: { requestPort: async () => current, addEventListener() {} } } };
  ctx.window = ctx;
  vm.createContext(ctx);
  vm.runInContext(fs.readFileSync(P("dashboard", "js", "board.js"), "utf8"), ctx);
  const B = ctx.GKBOARD;
  const err = async (f) => { try { await f(); return "no error"; } catch (e) { return e.message + (e.version !== undefined ? ":" + e.version : ""); } };

  current = fakeBoard(4);
  const inf = await B.connect();
  report("browser v4 connect", inf.protocol === 4 && inf.stage === "Stage C whole CNN (v4)" && B.state().connected,
         `protocol ${inf.protocol}, stage "${inf.stage}", classes ${inf.classes}`);
  let ok = 0, ms = [];
  for (let k = 0; k < NIMG; k++) {
    const r = await B.classifyPixels(img(k), NCLS), g = gold(k);
    if (r.predDense === expect[k][1] && r.predSparse === expect[k][2] && r.cyclesDense === CYC_D && r.cyclesSparse === CYC_S &&
        r.scoresDense.every((v, i) => v === g[i]) && r.scoresSparse.every((v, i) => v === g[NCLS + i])) ok++;
  }
  report("browser v4 classifyPixels", ok === NIMG, `${ok}/${NIMG} stored images through the mocked port, exact`);
  report("browser v4 rejects v3 call", (await err(() => B.classify([], [], NCLS))) === "wrong-protocol", "classify() (A5 01) refused on a v4 board");
  await B.disconnect();

  current = fakeBoard(4, { drop: true });
  await B.connect();
  const e1 = await err(() => B.classifyPixels(img(3), NCLS));
  report("browser v4 dropped byte", e1 === "checksum" || e1 === "timeout", `reply with one byte lost -> "${e1}" (no board answer returned)`);
  await B.disconnect();

  current = fakeBoard(3);
  const i3 = await B.connect();
  report("browser v3 connect", i3.protocol === 3 && i3.stage === "Stage A/B (v3)", `stage "${i3.stage}"`);
  report("browser v3 rejects pixel call", (await err(() => B.classifyPixels(img(0), NCLS))) === "wrong-protocol", "classifyPixels() refused on a v3 board");
  await B.disconnect();

  current = fakeBoard(5);
  const e5 = await err(() => B.connect());
  report("browser unknown version", e5 === "bad-version:5" && !B.state().connected, `connect -> "${e5}", connected=${B.state().connected}`);
}

// ---- 7. wording (demo.js reveal, hardware.js Whole CNN tab + headline)
function wordingTests() {
  const ctx = { matchMedia: () => ({ matches: true }), sessionStorage: { getItem: () => null, setItem() {} },
                GKICONS: { icon: (n, c) => `<i class="${c || ""}">${n}</i>` }, GKBOARD: null };
  ctx.window = ctx;
  vm.createContext(ctx);
  for (const f of [["dashboard", "data", "model.js"], ["dashboard", "data", "hw.js"], ["dashboard", "js", "demo.js"], ["dashboard", "js", "hardware.js"]])
    vm.runInContext(fs.readFileSync(P(...f), "utf8"), ctx);
  const D = ctx.GKDEMO;
  const r0 = CNN.classify(MODEL, img(14));                     // a stored image (star): both models agree
  const base = { pix: img(14), scoresDense: r0.scoresDense, scoresSparse: r0.scoresSparse };
  const mk = (src, proto, pd, ps, cd, cs) => Object.assign({}, base, { src, proto, verified: src === "board" ? true : null,
                                                                       predDense: pd, predSparse: ps, cyclesDense: cd, cyclesSparse: cs });
  const cases = [
    ["v4 board, agree", mk("board", 4, 14, 14, CYC_D, CYC_S), { has: ["Same answer.", "Both models agree.", "11% sooner", "689 µs vs 613 µs", "The board read"], not: ["Different answers", "Half the work"] }],
    ["v4 board, differ", mk("board", 4, 3, 14, CYC_D, CYC_S), { has: ["Different answers: the 2:4 model is a slightly different model.", "The standard model read"], not: ["Same answer.", "agree."] }],
    ["v3 board, agree", mk("board", 3, 14, 14, 1227, 630), { has: ["Half the work. Same answer.", "Both cores agree."], not: ["Different answers", "sooner"] }],
    ["v3 board, differ", mk("board", 3, 3, 14, 1227, 630), { has: ["Half the work. Different answers", "The standard core read"], not: ["Same answer."] }],
    ["sim, agree", mk("sim", null, 14, 14, 1227, 630), { has: ["The simulation read", "Simulation: the same integer arithmetic"], not: ["The board read", "Read by the FPGA"] }],
  ];
  for (const [name, res, want] of cases) {
    const h = D.revealHTML(res).replace(/\s+/g, " ");
    const miss = want.has.filter(t => !h.includes(t)), extra = want.not.filter(t => h.includes(t));
    report("wording " + name, !miss.length && !extra.length,
           miss.length || extra.length ? `missing ${JSON.stringify(miss)} unexpected ${JSON.stringify(extra)}` : `has ${want.has.length} phrases, none of ${want.not.length} forbidden`);
  }
  const head = ctx.GKHWPAGE.render().replace(/\s+/g, " "), panel = ctx.GKHWPAGE.cnnPanelHTML().replace(/\s+/g, " ");
  const hwWant = [
    ["headline", head, ["Whole CNN verified on the Basys 3, bit-exact.", "25.6% less energy from sparsity", "is computed from the Vivado power estimate", "not measured on the board", "every energy figure is a Vivado power estimate"], ["energy is measured in Vivado", "Basys 3, same answer", "37.6%"]],
    ["cnn tab", panel, ["a Vivado power estimate from simulated activity, not measured on the board", "Bit-exact in simulation", "Verified on the Basys 3: 20/20 stored images, 800 scores bit-exact over UART", "measured on the board", "bringup_step18_uart_frames_rerun.log", "Latency, one model alone", "68,973 cycles", "61,376 cycles", "detects the bitstream"], ["still runs the Stage B bitstream", "Latency, one inference"]],
  ];
  for (const [name, h, has, not] of hwWant) {
    const miss = has.filter(t => !h.includes(t)), extra = not.filter(t => h.includes(t));
    report("hardware " + name, !miss.length && !extra.length,
           miss.length || extra.length ? `missing ${JSON.stringify(miss)} unexpected ${JSON.stringify(extra)}` : `has ${has.length} phrases, none of ${not.length} stale`);
  }
}
try { wordingTests(); } catch (e) { fails++; console.log("FAIL  wording tests threw: " + e.stack); }

// ---- 8. general taglines (Welcome page app.js, How-it-works page how.js): true for the whole CNN
function taglineTests() {
  // MACs the chip runs, from docs/STAGE_C_PLAN.md section 1 (table l.24-31 + l.33-34): conv1 in full, conv2 only the
  // 10 x 10 positions the floor pool reads (both models skip the 21 pool-dropped ones), fc in full; recomputed from the shapes
  const conv1 = 26 * 26 * 8 * 9, conv2 = 10 * 10 * 16 * 72, fc = 400 * NCLS;
  const dense = conv1 + conv2 + fc, s24 = conv1 + conv2 / 2 + fc / 2, d = 100 * (1 - s24 / dense);
  const plan = fs.readFileSync(P("docs", "STAGE_C_PLAN.md"), "utf8");
  const inPlan = plan.includes("| 48,672 | 48,672 |") && plan.includes("needed conv2 MACs are 115,200 dense and 57,600 2:4") && plan.includes("| 8,000 (mix20)") ;
  report("tagline MACs", dense === 171872 && s24 === 110272 && d.toFixed(1) === "35.8" && inPlan,
         `on chip: conv1 ${conv1} + conv2 ${conv2} + fc ${fc} = ${dense} dense, ${s24} 2:4, -${d.toFixed(1)}% (plan rows agree: ${inPlan})`);
  const ev = fs.readFileSync(P("results", "evidence", "mix20_eval.log"), "utf8").split(/\r?\n/)[9] || "";
  report("tagline accuracy", ev.includes("dense 94.64%") && ev.includes("2:4 94.45%"), `mix20_eval.log:10 = "${ev.trim()}"`);

  const NOTE = "&minus;35.8% multiplies on the chip for the whole CNN (computed); accuracy 94.64% &rarr; 94.45%";
  const app = fs.readFileSync(P("dashboard", "js", "app.js"), "utf8");        // source check (app.js drives the DOM on load)
  const appHas = ["Half the multiplies where it counts. Almost the same accuracy.", NOTE, "They usually give the same answer, but not always",
                  "once with half the multiplies in conv2 and fc."];
  const appNot = ["37.6%", "Half the work. Same answer.", "Same answer, in about half the clock cycles.", "once with half the work."];
  const m1 = appHas.filter(t => !app.includes(t)), x1 = appNot.filter(t => app.includes(t));
  report("tagline welcome (app.js source)", !m1.length && !x1.length, m1.length || x1.length ? `missing ${JSON.stringify(m1)} stale ${JSON.stringify(x1)}` : `has ${appHas.length} phrases, none of ${appNot.length} stale`);

  const ctx = { matchMedia: () => ({ matches: true }), GKICONS: { icon: (n) => n } };
  ctx.window = ctx; vm.createContext(ctx);
  for (const f of [["dashboard", "data", "model.js"], ["dashboard", "data", "hw.js"], ["dashboard", "js", "how.js"]]) vm.runInContext(fs.readFileSync(P(...f), "utf8"), ctx);
  const how = ctx.GKHOW.render();
  const howHas = ["Half the multiplies where it counts.<br><span>Almost the same accuracy.</span>", NOTE, "On the 20 stored images both cores give the same answer."];
  const howNot = ["37.6%", "Half the work.<br><span>Same answer.</span>", "board design. Both cores give the same answer."];
  const m2 = howHas.filter(t => !how.includes(t)), x2 = howNot.filter(t => how.includes(t));
  report("tagline how-it-works (rendered)", !m2.length && !x2.length, m2.length || x2.length ? `missing ${JSON.stringify(m2)} stale ${JSON.stringify(x2)}` : `has ${howHas.length} phrases, none of ${howNot.length} stale`);
}
try { taglineTests(); } catch (e) { fails++; console.log("FAIL  tagline tests threw: " + e.stack); }

// ---- 9. evidence badges: "measured" only ever means the board
// allowed: board (MEASURED ON THE BOARD), vivado (VIVADO REPORT), sim (SIMULATION), computed (COMPUTED), and design (DESIGN,
// constants fixed in the RTL/Python source; Pipeline page only, kept by the user's decision 2026-11-30)
function badgeTests() {
  const LABEL = { board: "measured on the board", vivado: "Vivado report", sim: "simulation", computed: "computed", design: "design" };
  // 9a. source scan of every page script
  const jsDir = P("dashboard", "js");
  const bad = [];
  for (const f of fs.readdirSync(jsDir).filter(n => n.endsWith(".js"))) {
    const src = fs.readFileSync(path.join(jsDir, f), "utf8");
    for (const mm of src.matchAll(/tag\("([a-z]+)"/g)) if (!LABEL[mm[1]]) bad.push(`${f}: tag("${mm[1]}")`);
    if (/mtag measured/.test(src)) bad.push(`${f}: class "mtag measured"`);
    if (f !== "pipeline.js" && /tag\("design"/.test(src)) bad.push(`${f}: design badge outside the Pipeline page`);
  }
  report("badges source", !bad.length, bad.length ? JSON.stringify(bad) : "every tag() kind is board / vivado / sim / computed (design on Pipeline only); no \"mtag measured\"");

  // 9b. rendered pages
  const ctx = { matchMedia: () => ({ matches: true }), sessionStorage: { getItem: () => null, setItem() {} },
                GKICONS: { icon: (n) => n }, GKCNN: CNN };
  ctx.window = ctx; vm.createContext(ctx);
  for (const f of [["dashboard", "data", "model.js"], ["dashboard", "data", "hw.js"], ["dashboard", "js", "hardware.js"],
                   ["dashboard", "js", "pipeline.js"], ["dashboard", "js", "how.js"]]) vm.runInContext(fs.readFileSync(P(...f), "utf8"), ctx);
  const pages = { "hardware title": ctx.GKHWPAGE.render() };
  for (const k of ["cnn", "energy", "area", "timing", "accuracy"]) pages["hardware " + k] = ctx.GKHWPAGE.panelHTML(k);
  pages["pipeline"] = ctx.GKPIPE.render();
  ctx.GKPIPE.captionsHTML().forEach((h, i) => { pages["pipeline step " + (i + 1)] = h; });
  pages["how it works"] = ctx.GKHOW.render();
  const count = {}, problems = [];
  for (const [name, html] of Object.entries(pages)) {
    for (const mm of html.matchAll(/<span class="mtag ([a-z]+)"[^>]*>([^<]*)<\/span>/g)) {
      const [, kind, text] = mm;
      count[kind] = (count[kind] || 0) + 1;
      if (!LABEL[kind] || text !== LABEL[kind]) problems.push(`${name}: badge "${kind}" shows "${text}"`);
    }
    // "estimate" must not sit next to a board badge: same paragraph / list item / table row / line
    for (const block of html.split(/<\/p>|<\/li>|<\/tr>|<br\s*\/?>|<\/h[1-6]>/)) {
      if (!/class="mtag board"/.test(block)) continue;
      const text = block.replace(/<[^>]*>/g, " ");
      if (/estimat/i.test(text)) problems.push(`${name}: "estimate" next to a measured-on-the-board badge: ${text.replace(/\s+/g, " ").trim().slice(0, 120)}`);
    }
    if (/>measured<\/span>/.test(html)) problems.push(`${name}: plain "measured" badge`);
  }
  report("badges rendered", !problems.length && (count.board || 0) > 0,
         problems.length ? problems.slice(0, 4).join(" | ") : `${Object.keys(pages).length} views, badges ${JSON.stringify(count)}, no plain "measured", no "estimate" beside a board badge`);

  // 9c. the check itself catches both failure kinds
  const probe = (html) => { const p = [];
    if (/>measured<\/span>/.test(html)) p.push("plain");
    for (const b of html.split(/<\/p>/)) if (/class="mtag board"/.test(b) && /estimat/i.test(b.replace(/<[^>]*>/g, " "))) p.push("estimate");
    return p.join(","); };
  report("badges check self-test", probe('<p>x <span class="mtag measured">measured</span></p>') === "plain" &&
         probe('<p>a Vivado estimate <span class="mtag board">measured on the board</span></p>') === "estimate" &&
         probe('<p>ok <span class="mtag board">measured on the board</span></p><p>estimate</p>') === "",
         "detects a plain MEASURED badge and an estimate beside a board badge; ignores estimate in another paragraph");
}
try { badgeTests(); } catch (e) { fails++; console.log("FAIL  badge tests threw: " + e.stack); }

// ---- 10. single-model latency (SIMULATION) is cited to the step-6p summary line that holds both done cycles
{
  const ctx = { window: {} }; vm.createContext(ctx);
  vm.runInContext(fs.readFileSync(P("dashboard", "data", "hw.js"), "utf8"), ctx);
  const lat = ctx.window.GK_HW.stagec.latency, want = "results/evidence/stagec_step6p_summary.log:345";
  const line = fs.readFileSync(P("results", "evidence", "stagec_step6p_summary.log"), "utf8").split(/\r?\n/)[344] || "";
  const ok = lat.dense.src === want && lat.s24.src === want && lat.dense.cycles === 47325 && lat.s24.cycles === 39728 &&
             /MODE=1: \d+ \d+ \d+ 47325\b/.test(line) && /MODE=2: \d+ \d+ \d+ 39728\b/.test(line);
  report("latency citation", ok, `hw.js ${lat.dense.cycles}/${lat.s24.cycles} cycles cite ${lat.dense.src}, ${lat.s24.src}; line 345 done = ` +
         ((line.match(/MODE=1: \d+ \d+ \d+ (\d+)/) || [])[1]) + "/" + ((line.match(/MODE=2: \d+ \d+ \d+ (\d+)/) || [])[1]));
}

// ---- 11. How it works, step 01 describes the v4 link (784 pixels to the board, whole CNN on the FPGA), not the v3 one
//      HOW_JS=<path> checks another how.js (used once to show the check fails on the old v3 text)
function step01Tests() {
  const src = process.env.HOW_JS || P("dashboard", "js", "how.js");
  const ctx = { matchMedia: () => ({ matches: true }), GKICONS: { icon: (n) => n } };
  ctx.window = ctx; vm.createContext(ctx);
  for (const f of [P("dashboard", "data", "model.js"), P("dashboard", "data", "hw.js"), src]) vm.runInContext(fs.readFileSync(f, "utf8"), ctx);
  const html = ctx.GKHOW.render();
  const m = html.match(/<article class="ch[^"]*" data-k="input"[\s\S]*?<\/article>/);
  const step = m ? m[0].replace(/\s+/g, " ") : "";
  const banned = ["comes in Phase 3", "in this browser", "400 numbers over USB", "400 numbers<br>over USB"];
  const stale = banned.filter(t => step.includes(t));
  const ok = !!m && !stale.length && step.includes("784 pixels") && step.includes("From your drawing to 400 numbers");
  report("how step 01 (v4 link)", ok, !m ? "step 01 article not found" : stale.length ? `stale ${JSON.stringify(stale)}` :
         step.includes("784 pixels") ? `has "784 pixels", none of ${JSON.stringify(banned)}` : `missing "784 pixels"`);
}
try { step01Tests(); } catch (e) { fails++; console.log("FAIL  step 01 tests threw: " + e.stack); }

browserTests().catch(e => { fails++; console.log("FAIL  browser tests threw: " + e.stack); }).then(() => {
  console.log(fails === 0 ? "ALL PASS" : `${fails} FAILED`);
  process.exit(fails === 0 ? 0 : 1);
});
