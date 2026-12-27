// scripts/test_collect.js -- checks collect.html in headless Edge, from file:// (all drawings here are made by this script, not by people)
//   node scripts/test_collect.js [folder]      (project root; keeps the exported FAKE file in [folder] if given)
// 1. Pixels: the same pen strokes, sent as real mouse input, go into the dashboard's Demo page (OK, read it) and into collect.html (Save and
//    next). The 784 values the dashboard classified and the 784 values collect.html stored must be equal. Several window sizes and scalings.
// 2. Page: order, Clear, Skip, Undo last, empty pad, reload, 100 drawings, export; no model, no prediction, no network access.
"use strict";
const fs = require("fs"), path = require("path"), os = require("os"), { execSync } = require("child_process");
const { launch, sleep } = require("./dash_cdp.js");
const ROOT = path.resolve(__dirname, ".."), url = (f) => "file:///" + path.join(ROOT, f).replace(/\\/g, "/");
let finished = false;
process.on("exit", () => { if (!finished) { console.log("FAIL  the test stopped before its end"); process.exitCode = 1; } });   // never end silently
const end = () => { finished = true; console.log(bad ? `${bad} FAILED` : "ALL PASS"); process.exit(bad ? 1 : 0); };
const shut = (b) => Promise.race([b.close(), sleep(8000)]);      // the browser may close before it answers
let bad = 0; const check = (ok, what) => { if (!ok) bad++; console.log((ok ? "PASS  " : "FAIL  ") + what); };
const arc = (x, y, r, a = 0, b = 2 * Math.PI, n = 24) => Array.from({ length: n + 1 }, (_, i) => [x + r * Math.cos(a + (b - a) * i / n), y + r * Math.sin(a + (b - a) * i / n)]);
// strokes in fractions of the pad
const SHAPES = {
  "zero": [arc(.5, .5, .33)], "one, thin box": [[[.5, .12], [.5, .9]]], "seven": [[[.2, .2], [.8, .2], [.4, .85]]], "one dot": [[[.5, .5], [.5, .5]]],
  "small, off centre": [arc(.25, .3, .08), [[.2, .45], [.33, .47]]], "wide": [[[.05, .5], [.95, .56]]],
  "smiley": [arc(.5, .5, .4), [[.37, .4], [.37, .41]], [[.63, .4], [.63, .41]], arc(.5, .5, .22, .4, 2.7)],
  "at the edges": [[[.01, .01], [.99, .99]], [[.99, .02], [.02, .97]]],
  "scribble": [Array.from({ length: 60 }, (_, i) => [.5 + .38 * Math.sin(i * 1.7), .5 + .36 * Math.cos(i * 2.3)])] };
const stroke = async (b, strokes) => {
  const r = JSON.parse(await b.eval(`JSON.stringify((r=>({x:r.left,y:r.top,w:r.width,h:r.height}))(document.querySelector("#pad").getBoundingClientRect()))`));
  for (const s of strokes) await b.drag(s.map(([x, y]) => [r.x + x * r.w, r.y + y * r.h]));
  return r;
};
// the dashboard fades its page in: wait until the pad exists and stands still
const padReady = async (b) => {
  for (let i = 0, old = ""; i < 60; i++) {
    const r = await b.eval(`(p=>p?JSON.stringify(p.getBoundingClientRect()):"")(document.querySelector("#pad"))`);
    if (r && r === old) return; old = r; await sleep(250);
  }
  throw new Error("the dashboard's pad did not appear: " + await b.eval("location.href + ' ' + document.body.innerText.slice(0, 200)"));
};
// open a page and wait until `ready` (a JavaScript condition) holds; no fixed waiting times
const open = async (b, address, ready) => {
  await b.go("about:blank", 50); await b.go(address, 50);
  for (let i = 0; i < 120; i++) { try { if (await b.eval(`document.readyState==="complete"&&!!(${ready})`)) return; } catch (e) {} await sleep(100); }
  throw new Error("not ready: " + address);
};
const COLLECT = url("collect.html"), NAME = `document.querySelector("#c-name")`;
const click = (b, id) => b.eval(`document.querySelector("${id}").click()`);
const state = async (b) => JSON.parse(await b.eval(`JSON.stringify(Object.keys(localStorage).filter(k=>k.startsWith("gkcollect")).map(k=>JSON.parse(localStorage[k])))`));
const nameAndStart = (b, n) => b.eval(`document.querySelector("#c-name").value=${JSON.stringify(n)};document.querySelector("#c-start").click()`);

async function pixels(label, w, h, scale, flags) {
  const b = await launch({ w, h, flags });
  try {
    await b.send("Emulation.setDeviceMetricsOverride", { width: w, height: h, deviceScaleFactor: scale, mobile: false });
    const dash = {}, rect = {};
    for (const [name, s] of Object.entries(SHAPES)) {
      await open(b, url("dashboard/index.html") + "#/demo", "window.GKDEMO"); await padReady(b);
      rect[name] = await stroke(b, s); await click(b, "#d-ok"); await sleep(100);
      dash[name] = JSON.parse(await b.eval("JSON.stringify(GKDEMO.last().pix)"));
    }
    await open(b, COLLECT + "?fake=1", NAME); await nameAndStart(b, "test");
    let same = 0, worst = 0, sizes = 0; const seen = new Set();
    for (const [name, s] of Object.entries(SHAPES)) {
      const r = await stroke(b, s); sizes += r.w === rect[name].w;
      await click(b, "#c-save");
      const it = (await state(b))[0].items.at(-1).pixels, d = dash[name].map((v, i) => Math.abs(v - it[i]));
      if (it.length === 784 && dash[name].length === 784 && Math.max(...d) === 0) same++; else console.log(`      ${name}: ${d.filter(v => v).length} values differ, by up to ${Math.max(...d)}`);
      worst = Math.max(worst, ...d); seen.add(it.join());
    }
    const n = Object.keys(SHAPES).length;
    check(same === n && seen.size === n, `${label}: ${same}/${n} different test drawings give the same 784 values as the dashboard (largest difference ${worst}); pad equally big ${sizes}/${n}`);
  } finally { await shut(b); }
}

async function page(keep) {
  const b = await launch({ w: 1366, h: 768 }), dl = fs.mkdtempSync(path.join(os.tmpdir(), "gk-collect-"));
  try {
    await b.send("Browser.setDownloadBehavior", { behavior: "allow", downloadPath: dl });
    await open(b, url("dashboard/index.html"), "window.GK_MODEL");
    const classes = await b.eval("GK_MODEL.classes.join()"); b.logs.length = 0;
    await open(b, COLLECT, NAME); await nameAndStart(b, "  "); check((await state(b)).length === 0, "an empty name is refused");
    check(await b.eval(`!document.querySelector(".fake-bar")`), "normal mode has no trial banner");
    await open(b, COLLECT + "?fake=1", NAME); await nameAndStart(b, "FAKE test");
    if (process.env.SHOT) await b.shot(process.env.SHOT);
    let [s] = await state(b);
    check(s.classes.join() === classes, "the 20 classes and their order equal the dashboard model's");
    const rounds = [0, 1, 2, 3, 4].map(r => s.order.slice(20 * r, 20 * r + 20));
    check(s.order.length === 100 && rounds.every(r => new Set(r).size === 20) && new Set(rounds.map(r => r.join())).size === 5, "5 rounds, each with all 20 classes once, each in another order");
    check(await b.eval("typeof GK_MODEL + typeof GKCNN") === "undefinedundefined", "the model and the network code are not loaded: no prediction is possible");
    const hidden = `["#d-ok","#d-connect","#reveal","#d-title"].every(q=>{const e=document.querySelector(q);return !e||e.getClientRects().length===0})`;
    check(await b.eval(hidden), "the dashboard's OK button, board link and answer area are not visible");
    const shown = () => b.eval(`document.querySelector("#c-word").textContent`), word = (k) => (k < 10 ? "digit " : "") + s.classes[k];
    check(await shown() === word(s.order[0]), "the page names the class to draw");
    await click(b, "#c-save"); check((await state(b))[0].items.length === 0, "saving an empty pad is refused");
    await stroke(b, SHAPES.zero); await click(b, "#c-clear"); await click(b, "#c-save"); check((await state(b))[0].items.length === 0, "Clear empties the pad");
    await stroke(b, SHAPES.seven); await click(b, "#c-save"); await click(b, "#c-skip");
    let it = (await state(b))[0].items;
    check(it.length === 2 && it[0].pixels && it[1].skipped && !it[1].pixels && it.every((d, i) => d.class === s.order[i] && d.label === s.classes[d.class]), "Save and Skip store the right class");
    check(await shown() === word(s.order[2]), "the page goes on to the next class");
    await click(b, "#c-undo"); await click(b, "#c-undo"); it = (await state(b))[0].items;
    check(it.length === 0 && await shown() === word(s.order[0]), "Undo last removes the skip and then the drawing, and asks for them again");
    await stroke(b, SHAPES.smiley); await click(b, "#c-save"); await stroke(b, SHAPES.zero); await click(b, "#c-save");
    const before = JSON.stringify(await state(b)); await open(b, COLLECT + "?fake=1", NAME);
    check(JSON.stringify(await state(b)) === before, "progress is still there after a reload");
    await nameAndStart(b, "fake TEST"); check((await state(b)).length === 1, "a name that is already used is refused");
    await b.eval(`[...document.querySelectorAll("li button")].find(x=>x.textContent==="Go on").click()`);
    check(await shown() === word(s.order[2]), "Go on continues at the same place, in the same order");
    // a second tab adds a drawing while this one shows the start page, then while this one is drawing
    const other = `(()=>{const k=Object.keys(localStorage).find(k=>k.startsWith("gkcollect-FAKE:")),s=JSON.parse(localStorage[k]),n=s.items.length;` +
                  `s.items.push({n,round:1,class:s.order[n],label:s.classes[s.order[n]],skipped:true});localStorage[k]=JSON.stringify(s);return k})()`;
    await click(b, "#c-home"); await b.eval(other);
    await b.eval(`[...document.querySelectorAll("li button")].find(x=>x.textContent==="Go on").click()`);
    check(await shown() === word(s.order[3]), "Go on uses what another tab has saved in the meantime");
    await b.eval(`window.dispatchEvent(new StorageEvent("storage",{key:${other}}))`);
    check(await b.eval(`!document.querySelector("#pad")&&!!document.querySelector("#c-name")`) && (await state(b))[0].items.length === 4, "a change in another tab stops the drawing here, nothing is overwritten");
    await b.eval(`[...document.querySelectorAll("li button")].find(x=>x.textContent==="Go on").click()`);
    await click(b, "#c-undo"); await click(b, "#c-undo"); check((await state(b))[0].items.length === 2, "back to the two drawings made here");
    const names = ["seven", "one, thin box", "wide", "one dot"];
    for (let i = 2; i < 100; i++) { if (i % 25 === 7) await click(b, "#c-skip"); else { await stroke(b, SHAPES[names[i % names.length]]); await click(b, "#c-save"); } }   // short strokes, for speed
    [s] = await state(b);
    check(s.items.length === 100 && /Finished/.test(await b.eval("document.body.textContent")), "100 drawings lead to the end page");
    await click(b, "#c-export");
    for (let i = 0; i < 300 && !(fs.readdirSync(dl).length && fs.readdirSync(dl).every(x => x.endsWith(".json"))); i++) await sleep(100);   // until the download is complete
    const f = fs.readdirSync(dl), j = f.length === 1 ? JSON.parse(fs.readFileSync(path.join(dl, f[0]), "utf8")) : {};
    delete j.exported;
    check(f.length === 1 && f[0].startsWith("FAKE_") && j.fake === true && JSON.stringify(j) === JSON.stringify(s), `Export writes one JSON file with everything (${f.join()}, ${j.items && j.items.filter(d => d.pixels).length} drawings)`);
    await open(b, COLLECT, NAME); check(!/FAKE test/.test(await b.eval("document.body.textContent")), "trial drawings do not show up in normal mode");
    check(b.logs.filter(l => /error|exception/.test(l.type)).length === 0, "no errors in the console");
    const res = await b.eval(`performance.getEntriesByType("resource").map(r=>r.name).filter(n=>!n.startsWith("file:")).join()`);
    check(res === "", "no network access" + (res && ": " + res));
    if (keep) fs.copyFileSync(path.join(dl, f[0]), path.join(keep, f[0]));
  } finally { await shut(b); fs.rmSync(dl, { recursive: true, force: true }); }
}

(async () => {
  // four independent parts, each in its own browser, at the same time
  const first = pixels("1366x768, scale 1", 1366, 768, 1, []);
  if (process.env.ONLY === "pixels") { await first; end(); }     // for the counter-test
  const parts = await Promise.allSettled([first, pixels("1920x1080, scale 1.25", 1920, 1080, 1.25, []),
                     pixels("1536x730, scale 1.25, no graphics card", 1536, 730, 1.25, ["--disable-gpu"]), page(process.argv[2])]);
  for (const r of parts) if (r.status === "rejected") check(false, r.reason.stack);      // after all browsers are closed
  const diff = execSync("git status --short -- dashboard", { cwd: ROOT }).toString() + execSync("git diff --stat d250339 -- dashboard", { cwd: ROOT }).toString();
  check(diff.trim() === "", "no dashboard file is changed");
  end();
})().catch(e => { console.error("FAIL  " + e.stack); process.exit(1); });
