// scripts/test_dashboard_v4.js -- offline tests of the dashboard's Stage C (v4) board path. No board access.
//   node scripts/test_dashboard_v4.js        (project root; needs python on PATH or PYTHON=<exe> for test 1)
// The page describes the phase5 design; its board ROM files are in board/mem_phase5 (MEM_DIR=<folder> for another set).
// Needs dashboard/data/hw.js written by scripts/export_dash.py from results/evidence/phase5 (simulation of the CNN) and
// results/evidence/phase5_edge (EDGE Artix 7 board build).
// 14. EDGE board: no Basys 3 mention outside the listed sentences, no words of the other project whose board model is used,
//     no claim of an EDGE board result, the hologram's parts table == results/evidence/phase5_edge/addc_parts.json, the
//     path order U9 U10 U1 and back, the replay length, Replay without any call to the board
// 1. frame   : dashboard/js/board.js buildPixelFrame(image k of sc_pix.mem) == scripts/board_frame.py
//              --mem <folder> --build-only k, byte for byte, for every stored image
// 2. q0      : page rule floor((254p+255)/510) (cnn.js:10) == board rule ((254p+255)*32897)>>24 (stagec_top.v:93-97), p=0..255
// 3. model   : the page's cnn.js scores on the stored pixels == scores.mem (what the board sends), so the
//              page's bit-exact check can say "match" on a correct board
// 4. fake board: 171-byte v4 replies built from scores.mem + expect.mem + cycles 33984/26386 as the RTL lays
//              them out (basys3_stagec.v:197-213) -> parsePixelReply accepts all 20 with exact values; a status-01
//              reply and a corrupted-checksum reply are rejected
// 5. selftest: GKCNN.selfTest(GK_MODEL, GK_SELFTEST) must be 64/64 (same call as dashboard/selftest.html)
// 7. wording : demo.js reveal ("Same answer." only when pred_d == pred_s; "The simulation read" for sim results) and
//              the older-bitstream messages; hardware.js labels (not yet run on the board, energy being updated)
// 6. browser path with a mocked Web Serial port (fake board): connect() by version (3, 4, 5), classifyPixels() on all 20
//    stored images through the real expect()/marker/checksum code, a dropped-byte reply, and protocol mismatches
// 12. whole-CNN only: every page shown on screen (Guide/Welcome source, Demo render + simulation and v4 reveals, Hardware
//     title + every tab, How it works, Pipeline) has the current whole-CNN figures and none of the old FC-only / core-only
//     ones (1227, 630 cycles, 48.7%, 30.3%, 1.377, 88 vs 91, 23.0%, "No accuracy lost", basys3_demo.bit), and none of the
//     superseded unmatched-clock / clock-adjusted energy figures (43.3%, 25.6%, 18.0%, -0.5/-42.2/-46.5%, 14,563, 8,251,
//     "same clock power", "clock-adjusted", x0.886 / x0.744), and no figure of the Phase 3 / Phase 4 design (cycles, energy,
//     accuracy). No nJ or mW value anywhere until data/hw.js has an energy result. v3 reveals exempt.
// 11. how step 01: "How it works" step 01 says "784 pixels" and none of the v3 phrases ("comes in Phase 3", "in this
//     browser", "400 numbers over USB"); HOW_JS=<path> checks another how.js
"use strict";
const fs = require("fs"), path = require("path"), vm = require("vm"), cp = require("child_process");
const ROOT = path.resolve(__dirname, "..");
const P = (...a) => path.join(ROOT, ...a);
const codec = require(P("dashboard", "js", "board.js"));
const CNN = require(P("dashboard", "js", "cnn.js"));
const NCLS = 20, CYC_D = 33984, CYC_S = 26386;         // results/evidence/phase5/board_exp.log, BOARDC_RESULT
const EV = "results/evidence/phase5", EVB = "results/evidence/phase5_edge";     // the CNN | the EDGE board build
const MEM_DIR = path.resolve(ROOT, process.env.MEM_DIR || "board/mem_phase5");

const mem = (f) => fs.readFileSync(path.join(MEM_DIR, f), "utf8").split(/\r?\n/).map(s => s.trim()).filter(s => s && !s.startsWith("//"));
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
    const out = cp.execFileSync(py, [P("scripts", "board_frame.py"), "--mem", MEM_DIR, "--build-only", String(k)], { encoding: "utf8" });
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
  const mm = (proto, cd, cs) => Object.assign(mk("board", proto, 14, 14, cd, cs), { verified: false });
  const cases = [
    ["v4 board, agree", mk("board", 4, 14, 14, CYC_D, CYC_S), { has: ["Same answer.", "Both models agree.", "22% sooner", "339 µs vs 263 µs", "The board read", "measured on the board", "match this page's model bit for bit"], not: ["Different answers", "Half the work", "older bitstream"] }],
    ["v4 board, differ", mk("board", 4, 3, 14, CYC_D, CYC_S), { has: ["Different answers: the 2:4 model is a slightly different model.", "The standard model read"], not: ["Same answer.", "agree."] }],
    ["v3 board, agree", mk("board", 3, 14, 14, 1227, 630), { has: ["Half the work. Same answer.", "Both cores agree."], not: ["Different answers", "sooner"] }],
    ["v3 board, differ", mk("board", 3, 3, 14, 1227, 630), { has: ["Half the work. Different answers", "The standard core read"], not: ["Same answer."] }],
    // scores differ from the page's model: the message names the bitstream that fits the cycle counts
    ["v4 mismatch, Phase 3 bitstream", mm(4, 68973, 61376), { has: ["differ from this page's model", "older bitstream of Phase 3 (Basys 3)", "earlier network", "1_Program_Board.bat", "docs/BOARD_TEST_EDGE.md"], not: ["bit for bit", "Phase 4", "experiment"] }],
    ["v4 mismatch, Phase 4 bitstream", mm(4, 43899, 36302), { has: ["differ from this page's model", "older bitstream of Phase 4 (Basys 3)", "earlier network", "1_Program_Board.bat", "docs/BOARD_TEST_EDGE.md"], not: ["bit for bit", "Phase 3", "experiment"] }],
    ["v4 mismatch, experiment bitstream", mm(4, 33984, 26386), { has: ["differ from this page's model", "older bitstream of the job-overlap experiment", "earlier network"], not: ["bit for bit", "Phase 3", "Phase 4"] }],
    ["v4 mismatch, unknown bitstream", mm(4, 50000, 40000), { has: ["differ from this page's model", "fit no design this page knows"], not: ["bit for bit", "Phase 3", "Phase 4", "experiment"] }],
    ["v3 mismatch", mm(3, 1227, 630), { has: ["differ from this page's model", "last layer of an earlier network", "Do not trust this answer."], not: ["bit for bit"] }],
    ["v3 fake board", Object.assign(mk("board", 3, 14, 14, 1227, 630), { fake: true }), { has: ["FAKE BOARD: test mode, not hardware.", "earlier network and would not match"], not: ["measured on the board"] }],
    ["sim, agree", mk("sim", null, 14, 14, 25165, 17567), { has: ["The simulation read", "Simulation: the same integer arithmetic", "Whole CNN. Same answer.", "30% fewer cycles", "one model alone", "Both models agree."], not: ["Both cores agree.", "The board read", "Read by the FPGA", "Half the work"] }],
  ];
  for (const [name, res, want] of cases) {
    const h = D.revealHTML(res).replace(/\s+/g, " ");
    const miss = want.has.filter(t => !h.includes(t)), extra = want.not.filter(t => h.includes(t));
    report("wording " + name, !miss.length && !extra.length,
           miss.length || extra.length ? `missing ${JSON.stringify(miss)} unexpected ${JSON.stringify(extra)}` : `has ${want.has.length} phrases, none of ${want.not.length} forbidden`);
  }
  const head = ctx.GKHWPAGE.render().replace(/\s+/g, " "), panel = ctx.GKHWPAGE.cnnPanelHTML().replace(/\s+/g, " ");
  const hwWant = [
    ["headline", head, ["Whole CNN, bit-exact in simulation.", "30.2% fewer clock cycles with 2:4.", "This bitstream has not run on the EDGE board yet.", "xc7a50tftg256-1 (EDGE Artix 7)", "board/out/phase5_edge/edge_phase5.dcp", "Energy figures: being updated.", "any energy figure can only be a Vivado power estimate, not a board measurement"], ["energy is measured in Vivado", "erified on the Basys 3", "erified on the EDGE", "xc7a35t", "less energy", "37.6%"]],
    ["cnn tab", panel, ["Bit-exact in simulation: 20/20 images, 800 scores", "This bitstream has not run on the EDGE board yet.", "The board results of Phase 3 were measured on a Basys&nbsp;3, with an earlier design", "One model alone", "33,984 cycles", "26,386 cycles", "<b>being updated</b>", "answers the ping with version 4"], ["erified on the Basys 3", "erified on the EDGE", "measured on the board", "still runs the Stage B bitstream", "Latency, one inference"]],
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
  // accuracy: data/model.js (what the pages show) against the exact counts of the export
  const ev = fs.readFileSync(P(...EV.split("/"), "export.log"), "utf8"), a = MODEL.accuracy;
  const cnt = ev.match(/exact counts, integer-only: dense (\d+), 2:4 (\d+) of (\d+)/) || [];
  report("tagline accuracy", cnt[1] === "18986" && cnt[2] === "18859" && cnt[3] === "20000" && a.test_images === 20000 &&
         Math.abs(a.dense - 18986 / 200) < 0.0051 && Math.abs(a.s24 - 18859 / 200) < 0.0051, `model.js ${a.dense} / ${a.s24} %, export.log ${cnt.slice(1).join(" / ")}`);
  const A = [a.dense.toFixed(2), a.s24.toFixed(2)];

  const NOTE = '&minus;35.8% multiplies on the chip for the whole CNN (computed); accuracy ${ACC("dense")} &rarr; ${ACC("s24")}';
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
  const howHas = ["Half the multiplies where it counts.<br><span>Almost the same accuracy.</span>", "&minus;35.8% multiplies on the chip for the whole CNN", `accuracy ${A[0]}% &rarr; ${A[1]}%`];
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
  for (const k of ctx.GKHWPAGE.tabs()) pages["hardware " + k] = ctx.GKHWPAGE.panelHTML(k);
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
  // this design has not run on the board, so these pages must have no board badge (the live v4 reveal has one, test 7)
  if (count.board) problems.push(`${count.board} "measured on the board" badges on pages about a design that has not run on the board`);
  report("badges rendered", !problems.length && count.sim > 0 && count.vivado > 0 && count.computed > 0,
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

// ---- 10. single-model latency (SIMULATION) is cited to the TOP_DONE lines of the two one-model runs
try {
  const ctx = { window: {} }; vm.createContext(ctx);
  vm.runInContext(fs.readFileSync(P("dashboard", "data", "hw.js"), "utf8"), ctx);
  const lat = ctx.window.GK_HW.stagec.latency;
  const cited = (src, file) => { const m = src.match(/^(.*):(\d+)$/); return m && m[1] === `${EV}/${file}` ? fs.readFileSync(P(...m[1].split("/")), "utf8").split(/\r?\n/)[m[2] - 1] || "" : ""; };
  const l1 = cited(lat.dense.src, "ov_top_mode1.log"), l2 = cited(lat.s24.src, "ov_top_mode2.log");
  const ok = lat.dense.cycles === 25165 && lat.s24.cycles === 17567 &&
             /TOP_DONE .*mode=1 min=25165 max=25165\b/.test(l1) && /TOP_DONE .*mode=2 min=17567 max=17567\b/.test(l2);
  report("latency citation", ok, `hw.js ${lat.dense.cycles}/${lat.s24.cycles} cycles cite ${lat.dense.src}, ${lat.s24.src}`);
} catch (e) { fails++; console.log("FAIL  latency citation threw: " + e.message); }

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

// ---- 12. only current whole-CNN figures on screen; old FC-only / core-only results gone (live v3 readouts exempt)
const STALE = [[/\b1,?227\b/, "1227"], [/\b630\b/, "630 (cycles)"], [/48\.7\s*%/, "48.7%"], [/30\.3\s*%/, "30.3%"], [/\b1\.377\b/, "1.377"],
               [/88 vs 91/, "88 vs 91"], [/23\.0\s*%/, "23.0%"], [/No accuracy lost/i, "No accuracy lost"], [/costs no accuracy/i, "costs no accuracy"],
               [/basys3_demo\.bit/, "basys3_demo.bit"], [/×1\.36|×0\.51|×0\.70\b/, "old FC power/time/energy ratios"], [/FC layer \(Phase I\/II\)/, "FC tab"],
               [/167 MHz|Stage B board/, "core-only timing / Stage B rows"],
               // superseded step-6p energy (unbuffered, unrouted clock; hand clock adjustment): stagec_power_matched_clock.md replaces it
               [/43\.3\s*%/, "43.3%"], [/25\.6\s*%/, "25.6%"], [/18\.0\s*%/, "18.0%"], [/[−-]0\.5\s*%/, "-0.5%"], [/42\.2\s*%/, "42.2%"],
               [/46\.5\s*%(?! fewer cycles)/, "46.5% (energy)"], [/\b14,?563\b/, "14,563"], [/\b8,?251\b|\b8,?250\.7/, "8,251"], [/same clock power/i, "same clock power"],
               [/clock[- ]adjusted/i, "clock-adjusted"], [/×0\.886|×0\.744/, "old clock-adjusted ratios"], [/equal clock power/i, "equal clock power"],
               // Phase 3 design (cycles, its shares, accuracy of its weights) and Phase 4 cycles
               [/\b68,?973\b/, "68973"], [/\b61,?376\b/, "61376"], [/\b47,?325\b/, "47325"], [/\b39,?728\b/, "39728"], [/\b43,?899\b/, "43899"], [/\b36,?302\b/, "36302"],
               [/\b31,?026\b/, "31026"], [/\b23,?429\b/, "23429"], [/\b25,?676\b|\b18,?079\b/, "Phase 3 pruned-layer cycles"], [/(?<![\d.])(16\.1|29\.6|11\.0)\s*%/, "Phase 3 cycle shares"],
               [/94\.64/, "94.64"], [/94\.45/, "94.45"],
               // superseded Phase 3 energy and the Phase 4 energy: no energy figure belongs to this design yet
               [/(?<![\d.])(23\.9|16\.9|42\.8|46\.7|7\.4)\s*%/, "Phase 3 energy share"], [/(?<![\d.])(27\.1|24\.6|46\.6|46\.3|5\.8)\s*%/, "Phase 4 energy share"],
               [/\b10,?46[56]\b|\b7,?9(70|69)\b|\b3,?981\b|\b4,?277\b|\b6,?088\b|\b3,?481\b/, "Phase 3 nJ"], [/\b10,?120\b|\b7,?37[23]\b|\b34,?320\b|\b25,?88[12]\b/, "Phase 4 nJ"],
               [/×0\.907|×0\.839|×0\.761/, "Phase 3 energy ratios"], [/1\.7\s*[–-]\s*3\.4\s*%/, "gating energy"], [/2\.3\s*[–-]\s*3\.1\s*%/, "old gating energy"]];
const UNIT = /\d\s*(nJ|mW|pJ|µJ)\b/;                          // any energy or power value, also in title / data-tip / aria-label
const staleIn = (html) => { const t = html.replace(/<[^>]*>/g, " ").replace(/&[a-z]+;/g, " "); return STALE.filter(([rx]) => rx.test(t)).map(x => x[1]); };
function wholeCnnTests() {
  // 12a. the check itself
  report("stale check self-test", staleIn("<p>1227 vs 630 cycles</p>").join() === "1227,630 (cycles)" && staleIn("<p>26,386 cycles, 30.5 of 50, −30.2%, −22.4%, 46.5% fewer cycles</p>").length === 0 &&
         staleIn("<p>−30.3%</p>").length === 1 && staleIn("<p>−25.6% same clock power, 14,563 nJ</p>").length === 3 && staleIn("<p>−46.5%</p>").length === 1 &&
         staleIn("<p>68,973 vs 61,376 cycles, 47325, 39,728</p>").length === 4 && staleIn("<p>−23.9%, 10,466 vs 7,970 nJ</p>").length === 2 &&
         staleIn("<p>−27.1%, 7,373</p>").length === 2 && UNIT.test('title="3 nJ"') && UNIT.test("20.1 mW") && !UNIT.test("being updated"),
         "flags the old FC, Phase 3 and Phase 4 figures and any nJ/mW value, ignores the phase5 ones");
  const ctx = { matchMedia: () => ({ matches: true }), sessionStorage: { getItem: () => null, setItem() {} },
                GKICONS: { icon: (n) => n }, GKCNN: CNN, GKBOARD: null };
  ctx.window = ctx; vm.createContext(ctx);
  for (const f of [["dashboard", "data", "model.js"], ["dashboard", "data", "hw.js"], ["dashboard", "js", "demo.js"], ["dashboard", "js", "hardware.js"],
                   ["dashboard", "js", "pipeline.js"], ["dashboard", "js", "how.js"]]) vm.runInContext(fs.readFileSync(P(...f), "utf8"), ctx);
  const H = ctx.GKHWPAGE, D = ctx.GKDEMO;
  const head = H.render();
  const tabs = H.tabs();
  report("hardware tabs", JSON.stringify(tabs) === '["cnn","area","timing","accuracy"]' && !/FC layer/.test(head), `tabs ${JSON.stringify(tabs)}`);
  const r0 = CNN.classify(MODEL, img(14));
  const res = (src, proto, cd, cs) => ({ pix: img(14), scoresDense: r0.scoresDense, scoresSparse: r0.scoresSparse, src, proto, verified: src === "board" ? true : null,
                                         predDense: 14, predSparse: 14, cyclesDense: cd, cyclesSparse: cs });
  const app = fs.readFileSync(P("dashboard", "js", "app.js"), "utf8").replace(/\/\/[^\n]*/g, "");
  const views = { "welcome+guide (app.js source)": app, "demo": D.render(), "demo reveal sim": D.revealHTML(res("sim", null, 25165, 17567)),
                  "demo reveal v4": D.revealHTML(res("board", 4, CYC_D, CYC_S)), "hardware title": head, "how it works": ctx.GKHOW.render(),
                  "pipeline": ctx.GKPIPE.render() };
  for (const k of tabs) views["hardware " + k] = H.panelHTML(k);
  ctx.GKPIPE.captionsHTML().forEach((h, i) => { views["pipeline step " + (i + 1)] = h; });
  const hits = Object.entries(views).map(([n, h]) => [n, staleIn(h).concat(UNIT.test(h) ? ["energy or power value"] : [],
    !n.includes("source") && /\bNaN\b|undefined/.test(h) ? ["NaN/undefined"] : [])]).filter(([, x]) => x.length);
  report("no old or energy figures", !hits.length, hits.length ? hits.map(([n, x]) => `${n}: ${x.join(", ")}`).join(" | ") : `${Object.keys(views).length} views clean of ${STALE.length} stale patterns`);
  // 12b. the current figures are there (text without tags, minus sign U+2212)
  const txt = (h) => h.replace(/<[^>]*>/g, " ").replace(/&minus;/g, "−").replace(/&rarr;/g, "→").replace(/&#8209;/g, "-").replace(/&nbsp;/g, " ").replace(/\s+/g, " ").replace(/ \)/g, ")");
  // area and timing read here directly from the Vivado reports; accuracy from data/model.js (checked in test 8)
  const rpt = (f) => fs.readFileSync(P(...EVB.split("/"), f), "utf8").split(/\r?\n/), num = (v) => Number(v).toLocaleString("en-US");
  const utilOf = (label) => { const c = (rpt("board_build_util.rpt").find(l => l.startsWith("|") && l.split("|")[1].trim() === label) || "").split("|").map(x => x.trim()); return `${num(c[2])} of ${num(c[5])}`; };
  const tr = rpt("board_build_timing.rpt"), ti = tr.findIndex(l => /WNS\(ns\)\s+TNS\(ns\)/.test(l)), tv = (tr[ti + 2] || "").trim().split(/\s+/);
  const sg = (v) => (Number(v) < 0 ? "−" : "+") + Math.abs(Number(v)).toFixed(3), a = MODEL.accuracy;
  const want = {
    "hardware cnn": ["−30.2", "−22.4%", "8,819 · same", "14,697", "7,696 · −47.6%", "1,649", "1,052 · −36.2%", "25,165 cycles", "17,567 cycles", "33,984 vs 26,386 cycles",
                     "339 µs", "263 µs", "73 cycles", "37–39 cycles", "second memory bank", "one clock after the last weight read", "conv1 is not pruned",
                     "Energy per drawing being updated", "This bitstream has not run on the EDGE board yet."],
    "hardware area": [utilOf("Slice LUTs"), utilOf("Slice Registers"), utilOf("DSPs"), utilOf("Block RAM Tile"), "both models", "Used of the xc7a50t"],
    "hardware timing": [sg(tv[0]), sg(tv[4]) + " ns", `${Number(tv[2]) + Number(tv[6])} of ${num(tv[3])}`, "100 MHz", "50 MHz clock", "MMCM"],
    "hardware accuracy": [a.s24.toFixed(2), a.dense.toFixed(2) + "%", (a.dense - a.s24).toFixed(2) + " points lower than dense", "20,000 test images", "messy, pen-like drawings"],
    "hardware title": ["30.2% fewer clock cycles with 2:4.", "25,165 vs 17,567 cycles", "has not run on the EDGE board yet", "being updated"],
    "pipeline": ["being updated", "This bitstream has not run on the EDGE board yet", "XC7A50T", "EDGE ARTIX 7", "This browser's model gives the same 40 scores."],
    "pipeline step 3": ["SW3 to SW7", "SW22"],
    "pipeline step 4": ["two memory banks", "while the core computes"],
    "pipeline step 5": ["13 cycles", "first dense, then 2:4"],
    "pipeline step 6": ["73 vs 37–39 cycles", "one clock after the last weight read", "two jobs while the dense core does one"],
    "pipeline step 7": ["SW16", "339 / 263 µs", "33,984 / 26,386 cycles", "+8,819", "simulated design"],
    "pipeline step 8": ["being updated", "no power sensor"],
    "how it works": ["Every drawing takes a lot of multiply-adds", "171,872", "48,672", "115,200", "8,000", "Most of them are in the second filter layer, conv2.",
                     "conv2 and fc", a.s24.toFixed(2) + "%", a.dense.toFixed(2) + "%", "messy, pen-like drawings", "Fewer clock cycles", "25,165 → 17,567", "−30.2%",
                     "46.5% fewer cycles", "16,346 → 8,748", "33,984 and 26,386 cycles", "−22.4%", "the next patch is loaded while the current one is computed",
                     "Energy per drawing being updated", "an earlier test of the fc cores alone", "22% more logic"],
    "welcome+guide (app.js source)": ["1_Program_Board.bat", "python scripts/board_up_edge.py", "docs/BOARD_TEST_EDGE.md", "BOARD READY (EDGE Artix 7, version 04, 20 classes)", "<b>U9</b>", "<b>SW2</b>", "window.GK_HW.stagec.both_cycles", "both models sharing the board", "mtag sim"],
  };
  const notWant = { "how it works": ["×1.36", "×0.51", "×0.70", "×0.886", "×0.744", "half the cycles", "same clock power", "less energy", "more energy", "saves energy"],
                    "hardware title": ["same design that runs on the board", "less energy"],
                    "hardware cnn": ["Phase I/II", "same design that runs on the board", "erified on the Basys 3"], "hardware area": ["under 15%", "Stage B"], "hardware accuracy": ["No accuracy lost", "costs no accuracy"],
                    "welcome+guide (app.js source)": ["mtag board", "measured on the board"] };
  for (const [n, has] of Object.entries(want)) {
    const t = n.includes("source") ? views[n] : txt(views[n]);
    const miss = has.filter(x => !t.includes(x)), extra = (notWant[n] || []).filter(x => t.includes(x));
    report("current figures " + n, !miss.length && !extra.length, miss.length || extra.length ? `missing ${JSON.stringify(miss)} unexpected ${JSON.stringify(extra)}` : `has ${has.length}, none of ${(notWant[n] || []).length} old`);
  }
  // 12c. every new figure is backed by evidence lines
  const hw = ctx.GK_HW, sc = hw.stagec, near = (a, b) => Math.abs(a - b) < 1e-9;
  const line = (f, n) => fs.readFileSync(P(...f.split("/")), "utf8").split(/\r?\n/)[n - 1] || "";
  const at = (src) => { const m = src.match(/^(.*):(\d+)$/); return m ? line(m[1], Number(m[2])) : ""; };
  const [sBoard, sTop] = sc.both_cycles.src.split(", "), [sM1, sM2] = sc.layer_cycles[0].src.split(", "), L = sc.layer_cycles;
  // the board part comes from the EDGE simulation as soon as its log is there; until then the Basys 3 top's log is cited
  const has = (f) => fs.existsSync(P(...EVB.split("/"), f));
  const backed = {
    "folder": hw.evidence === EV && hw.evidence_board === EVB && [sTop, sM1, sM2, sc.bitexact.src, sc.period.src].every(s => s.startsWith(EV + "/")) &&
              ["lut", "ff", "bram", "dsp"].every(k => sc.board[k].src.startsWith(EVB + "/board_build_util.rpt:")) && sc.board.timing_src.startsWith(EVB + "/board_build_timing.rpt:") &&
              [sBoard, hw.pipeline.board_run.src].every(s => s.startsWith(has("edge_board.log") ? EVB + "/edge_board.log:" : EV + "/board_exp.log:")) &&
              sc.board_sim.uart_src.startsWith(has("edge_board_uart.log") ? EVB + "/edge_board_uart.log:" : EV + "/board_exp_uart.log:"),
    "EDGE part": hw.device === "xc7a50tftg256-1 (EDGE Artix 7)" && rpt("board_build_util.rpt").some(l => /^\| Device\s*: xc7a50tftg256-1\s*$/.test(l)) &&
                 rpt("board_build_util.rpt").some(l => /^\| Design\s*: edge_phase5\s*$/.test(l)) && rpt("board_build_timing.rpt").some(l => /^\| Design\s*: edge_phase5\s*$/.test(l)),
    "both models": /(EDGE|BOARDC)_RESULT: images=20 errs=0 dense_cycles=33984 s24_cycles=26386/.test(at(sBoard)) && /TOP_CYCLES .*dense img0 33984 min 33984 max 33984 .*2:4 img0 26386 min 26386 max 26386/.test(at(sTop)) &&
                   sc.both_cycles.dense === CYC_D && sc.both_cycles.s24 === CYC_S,
    "layers": /conv1_dense=8819 .*conv2_dense=14697 /.test(at(sM1)) && /conv1_s24=8819 .*conv2_s24=7696\b/.test(at(sM2)) &&
              JSON.stringify(L.map(r => [r.name, r.dense, r.s24])) === '[["conv1",8819,8819],["conv2",14697,7696],["fc",1649,1052]]' &&
              L.reduce((a, r) => a + r.dense, 0) === 25165 && L.reduce((a, r) => a + r.s24, 0) === 17567,
    "pruned": sc.pruned_cycles.dense === 25165 - 8819 && sc.pruned_cycles.s24 === 17567 - 8819,
    "periods": /conv1_dense=13\.\.13 .*conv2_dense=73\.\.73 .*conv2_s24=37\.\.39 /.test(at(sc.period.src)),
    "bit-exact": /TOP_RESULT: mode=0 images=20 scores=800 preds=40 errs=0 PASS/.test(at(sc.bitexact.src)) && /(EDGE_UART|UARTC)_RESULT: frames=20 .*errs=0\b/.test(at(sc.board_sim.uart_src)),
    "area + timing": at(sc.board.lut.src).includes(String(sc.board.lut.used)) && at(sc.board.timing_src).trim().startsWith(String(tv[0])) && near(sc.board.wns, Number(tv[0])) && near(sc.board.whs, Number(tv[4])),
    "gating area": at(hw.gating.lut_src).includes("+22.0%"),
    "scores of image 0": hw.pipeline.scores.dense.concat(hw.pipeline.scores.s24).every((v, i) => v === gold(0)[i]) && hw.pipeline.image.pixels.every((v, i) => v === img(0)[i]),
  };
  const unbacked = Object.keys(backed).filter(n => !backed[n]);
  report("new figures cite evidence", !unbacked.length, unbacked.length ? "not backed: " + unbacked.join(", ") : Object.keys(backed).join(", "));
  // 12d. data/hw.js carries no energy number and no old figure (pixels and scores left out: free-running integers)
  const slim = JSON.stringify(hw, (k, v) => (k === "pixels" || k === "scores") ? undefined : v);
  const hwOld = staleIn(slim), hwKeys = ["nj", "mw", "p_mw", "power_x", "energy_min_pct", "with_static", "accuracy", "signoff", "power"].filter(k => slim.includes(`"${k}":`));
  report("hw.js without energy or old figures", JSON.stringify(sc.energy) === '{"status":"being updated"}' && !hwOld.length && !hwKeys.length && !UNIT.test(slim),
         `energy ${JSON.stringify(sc.energy)}, old ${JSON.stringify(hwOld)}, energy keys ${JSON.stringify(hwKeys)}`);
  // 12e. page scripts: old cycle counts only in the older-bitstream table of demo.js, no typed-in energy value anywhere
  const js = [];
  for (const f of fs.readdirSync(P("dashboard", "js")).filter(n => n.endsWith(".js")))
    fs.readFileSync(P("dashboard", "js", f), "utf8").split(/\r?\n/).forEach((l, i) => {
      if (/\b(68,?973|61,?376|47,?325|39,?728|43,?899|36,?302|43296)\b/.test(l) && !(f === "demo.js" && l.includes("older bitstream"))) js.push(`${f}:${i + 1} old cycle count`);
      if (UNIT.test(l)) js.push(`${f}:${i + 1} energy value`);
    });
  report("page scripts without old figures", !js.length, js.length ? js.join(" | ") : "old cycle counts only in demo.js, older-bitstream table");
  // 12f. the hologram's timeline uses the cycles of data/hw.js
  const hc = (fs.readFileSync(P("dashboard", "js", "holo.js"), "utf8").match(/const CYC = \{ c1: (\d+), d: (\d+), s: (\d+) \}/) || []).slice(1).map(Number);
  report("hologram cycles", hc[0] === 2 * L[0].dense && hc[1] === sc.both_cycles.dense && hc[2] === sc.both_cycles.s24, `holo.js ${hc.join(" / ")}`);
  // 12g. How it works step 06 "What we tried and dropped": area only, no energy figure
  const nm = txt(views["how it works"]).match(/What we tried and dropped.*?altogether\./), note = nm ? nm[0] : "";
  report("gating note (how step 06)", !!nm && note.includes("22% more logic") && !/energy/i.test(note) && (note.match(/\d+(\.\d+)?%/g) || []).length === 1, note || "note not found");
  // 12h. the way back: with an energy result in data/hw.js (made-up numbers here, shape of energy() in export_dash.py) the
  //      pages show it and "being updated" is gone
  const c2 = { matchMedia: () => ({ matches: true }), sessionStorage: { getItem: () => null, setItem() {} }, GKICONS: { icon: (n) => n }, GKCNN: CNN };
  c2.window = c2; vm.createContext(c2);
  const run2 = (f) => vm.runInContext(fs.readFileSync(P(...f), "utf8"), c2);
  run2(["dashboard", "data", "model.js"]); run2(["dashboard", "data", "hw.js"]);
  c2.GK_HW.stagec.energy = { layers: ["conv1", "conv2", "fc"].map((name, i) => ({ name, dense: { nj: 2 * (i + 1), src: "t:1" }, s24: { nj: i + 1, src: "t:2" }, d_pct: -50, table_src: "t:3" })),
                             total: { dense: 12, s24: 6, d_pct: -50, src: "t:4" }, with_static: { d_pct: -25, how: "t" }, note: "Test." };
  for (const f of ["hardware.js", "pipeline.js", "how.js"]) run2(["dashboard", "js", f]);
  const back = { title: c2.GKHWPAGE.render(), cnn: c2.GKHWPAGE.cnnPanelHTML(), how: c2.GKHOW.render(), pipe: c2.GKPIPE.render(), step8: c2.GKPIPE.captionsHTML()[7] };
  const left = Object.keys(back).filter(n => /being updated|undefined|\bNaN\b/.test(back[n]));
  const shown = txt(back.cnn).includes("12 vs 6 nJ") && txt(back.cnn).includes("−50.0%") && txt(back.how).includes("12 → 6 nJ") && txt(back.step8).includes("−50.0%") &&
                back.pipe.includes('id="pe-fx"') && !back.pipe.includes("pe-wait");
  report("energy can be put back", !left.length && shown && views["pipeline"].includes("pe-wait") && !views["pipeline"].includes('id="pe-fx"'),
         left.length ? "still waiting or undefined: " + left.join(", ") : `made-up result shown on Hardware, How it works and Pipeline: ${shown}`);
}
try { wholeCnnTests(); } catch (e) { fails++; console.log("FAIL  whole-CNN tests threw: " + e.stack); }

// ---- 13. js/fakeboard.js: nothing without ?fakeboard=; with it, the real board.js path gets bit-exact fake replies
async function fakeboardTests() {
  const mk = (search) => {
    const nav = {}; const ctx = { setTimeout, clearTimeout, setInterval: () => 0, performance, Uint8Array, DataView, URLSearchParams,
      location: { search }, navigator: nav, document: { readyState: "loading", addEventListener() {} }, addEventListener() {} };
    ctx.window = ctx; vm.createContext(ctx);
    for (const f of [["dashboard", "data", "model.js"], ["dashboard", "js", "cnn.js"], ["dashboard", "js", "fakeboard.js"], ["dashboard", "js", "board.js"]])
      vm.runInContext(fs.readFileSync(P(...f), "utf8"), ctx);
    return ctx;
  };
  const c0 = mk("");
  report("fakeboard inactive without parameter", !c0.GKFAKEBOARD && !("serial" in c0.navigator) && !c0.GKBOARD.supported(), "no GKFAKEBOARD, navigator.serial untouched");
  const c4 = mk("?fakeboard=4"), B = c4.GKBOARD;
  const inf = await B.connect();
  let good = 0;
  for (let k = 0; k < NIMG; k++) {
    const r = await B.classifyPixels(img(k), NCLS), g = gold(k);
    if (r.predDense === expect[k][1] && r.predSparse === expect[k][2] && r.cyclesDense === CYC_D && r.cyclesSparse === CYC_S &&
        r.scoresDense.every((v, i) => v === g[i]) && r.scoresSparse.every((v, i) => v === g[NCLS + i])) good++;
  }
  report("fakeboard v4 through board.js", inf.protocol === 4 && good === NIMG, `ping v${inf.protocol}, ${good}/${NIMG} stored images == scores.mem + expect.mem`);
  c4.GKFAKEBOARD.setMode("bad"); let e = "none"; try { await B.classifyPixels(img(0), NCLS); } catch (x) { e = x.message; }
  c4.GKFAKEBOARD.setMode("differ"); const d = await B.classifyPixels(img(14), NCLS);
  report("fakeboard v4 test modes", e === "checksum" && d.predDense !== d.predSparse, `bad -> "${e}", differ -> ${d.predDense} vs ${d.predSparse}`);
  await B.disconnect();
  const c3 = mk("?fakeboard=3"), B3 = c3.GKBOARD, i3 = await B3.connect();
  const r0 = CNN.classify(MODEL, img(14)), r3 = await B3.classify(r0.fcDense, r0.fcSparse, NCLS);
  report("fakeboard v3 through board.js", i3.protocol === 3 && r3.predDense === r0.predDense && r3.predSparse === r0.predSparse && r3.cyclesDense === 1227 &&
         r3.scoresSparse.every((v, i) => v === r0.scoresSparse[i]), `ping v${i3.protocol}, image 14 preds ${r3.predDense}/${r3.predSparse}, scores exact`);
}

// ---- 14. the board on the pages is the EDGE Artix 7
// the only places that may say "Basys": history of Phase 3 / 4, and the source path of the old Stage A/B protocol
const BASYS_OK = [["js/demo.js", "the older bitstream of Phase 3 (Basys 3)"], ["js/demo.js", "the older bitstream of Phase 4 (Basys 3)"],
                  ["js/hardware.js", "The board results of Phase 3 were measured on a Basys&nbsp;3, with an earlier design and earlier weights."],
                  ["js/board.js", "v3 = Stage A/B, board/rtl/basys3_top.v (basys3_demo.bit)"]];
const OLD_BOARD = /basys|xc7a35t|cpg236|micro(-|&#8209;| )?usb|digilent|board_up\.py|BOARD_TEST_PHASE\d/i, OLD_BUTTON = /\bBTN[CUDLR]\b/;
const OTHER_PROJECT = /\bburst|hamming|\binterleav|codeword|syndrome|error_mask/i;
const EDGE_CLAIM = /measured on (the|an) EDGE|\b(ran|has run|runs|verified|tested|confirmed) on (the|an) EDGE/i;
function edgeTests() {
  const files = ["index.html", "holo_demo.html", "selftest.html"];
  for (const [d, ext] of [["js", ".js"], ["css", ".css"], ["data", ".js"]]) fs.readdirSync(P("dashboard", d)).filter(n => n.endsWith(ext)).forEach(n => files.push(d + "/" + n));
  const raw = {}, text = {};
  for (const f of files) raw[f] = text[f] = fs.readFileSync(P("dashboard", ...f.split("/")), "utf8");
  const unused = BASYS_OK.filter(([f, t]) => !raw[f].includes(t)).map(x => x[1]);
  for (const [f, t] of BASYS_OK) text[f] = text[f].split(t).join("");
  const hit = (rx, src) => files.map(f => { const m = src[f].match(rx); return m ? `${f}: "${src[f].slice(Math.max(0, m.index - 30), m.index + 40).replace(/\s+/g, " ")}"` : null; }).filter(Boolean);
  const h1 = hit(OLD_BOARD, text).concat(hit(OLD_BUTTON, text)), h2 = hit(OTHER_PROJECT, raw), h3 = hit(EDGE_CLAIM, raw);
  report("no old board name", !h1.length && !unused.length, h1.length || unused.length ? `${h1.join(" | ")} unused exceptions ${JSON.stringify(unused)}` : `${files.length} files; only the ${BASYS_OK.length} listed Phase 3 / 4 and protocol v3 mentions`);
  report("no words of the other project", !h2.length, h2.join(" | ") || `${files.length} files clean`);
  report("no EDGE board result claimed", !h3.length, h3.join(" | ") || `${files.length} files clean`);
  report("board text checks self-test", OLD_BOARD.test("a Basys&#8209;3") && OLD_BOARD.test("micro&#8209;USB") && OLD_BUTTON.test("BTNC") && !OLD_BUTTON.test("pb-btnl") && OTHER_PROJECT.test("Hamming") && !OTHER_PROJECT.test("pointerleave") &&
         EDGE_CLAIM.test("measured on the EDGE board") && !EDGE_CLAIM.test("has not run on the EDGE board yet"), "catches old names, other-project words and claims");

  const ctx = {}; ctx.window = ctx; vm.createContext(ctx);
  vm.runInContext(raw["js/holo.js"], ctx);
  const H = ctx.GKHOLO, T = H.T, ref = JSON.parse(fs.readFileSync(P(...EVB.split("/"), "addc_parts.json"), "utf8"));
  const got = JSON.stringify(H.PARTS.map(p => [p.id, p.r])), diff = ref.parts.filter((p, i) => !H.PARTS[i] || JSON.stringify([H.PARTS[i].id, H.PARTS[i].r]) !== JSON.stringify(p)).map(p => p[0]);
  report("hologram parts table", got === JSON.stringify(ref.parts) && JSON.stringify(H.PX) === JSON.stringify(ref.outline), `${H.PARTS.length} parts, reference ${ref.parts.length}, different: ${diff.join(", ") || "none"}`);
  const bd = H.buildBoard(), fin = (a) => a.length > 0 && a.every(Number.isFinite);
  report("hologram board model", fin(bd.tris) && fin(bd.lines) && bd.tris.length % 36 === 0 && bd.lines.length % 18 === 0 && bd.pts.length > 1000 && bd.joints > 0 && bd.bottom.length === 12,
         `${bd.tris.length / 36} faces, ${bd.lines.length / 18} lines, ${bd.pts.length} dots, ${bd.joints} joints, underside ${bd.bottom.join(" ")}`);
  const seq = []; for (let i = 0; i <= T.T_ALL * 100; i++) { const l = H.litPart(i / 100); if (!seq.length || seq[seq.length - 1] !== l) seq.push(l); }
  const legs = (t) => H.pathAt(t, false).legs.map(l => l.from + ">" + l.to).join(" ");
  report("hologram path order", JSON.stringify(seq) === '["U9","U10","U1",null,"U1","U10","U9"]' && legs(T.T_FPGA) === "U9>U10 U10>U1" && legs(T.T_ALL) === "U1>U10 U10>U9", `${JSON.stringify(seq)}; ${legs(T.T_FPGA)}; ${legs(T.T_ALL)}`);
  const order = [0, T.T_U10, T.T_FPGA, T.T_BITS, T.T_ZOOM, T.T_C1, T.T_END_S, T.T_END_D, T.T_OUT, T.T_BACK, T.T_BACK2, T.T_ALL];
  report("hologram replay length", T.T_ALL >= 6 && T.T_ALL <= 8 && order.every((v, i) => !i || v > order[i - 1]), `${T.T_ALL} s, events ${order.map(v => v.toFixed(2)).join(" ")}`);
  report("hologram note", H.NOTE.includes("Slowed-down replay, stages not to scale.") && H.NOTE.includes("signal order, not places on the silicon"), H.NOTE);
  // Replay: neither the hologram nor the page's replay function touches the board link
  const again = (raw["js/demo.js"].match(/function playAgain\(res\) \{[\s\S]*?\n  \}/) || [""])[0];
  report("Replay without the board", again.includes("holo.replay()") && !/GKBOARD|classify|serial/.test(again) && !/GKBOARD|navigator/.test(raw["js/holo.js"]) && raw["js/demo.js"].includes('id="rv-replay"'),
         again ? "playAgain() only calls the hologram; holo.js has no board link" : "playAgain() not found");
}
try { edgeTests(); } catch (e) { fails++; console.log("FAIL  EDGE board tests threw: " + e.stack); }

browserTests().then(fakeboardTests).catch(e => { fails++; console.log("FAIL  browser tests threw: " + e.stack); }).then(() => {
  console.log(fails === 0 ? "ALL PASS" : `${fails} FAILED`);
  process.exit(fails === 0 ? 0 : 1);
});
