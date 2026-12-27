// scripts/test_demo_fakeboard.js -- Demo page + hologram + fake board, in headless Edge from file:// (no board, no serial port).
//   node scripts/test_demo_fakeboard.js            (project root; EDGE=<msedge.exe> to override the browser path)
// Drives dashboard/index.html over the Chrome DevTools Protocol (Node 24: global fetch + WebSocket). Cases:
//   no parameter: fakeboard.js does nothing (no banner, navigator.serial untouched), simulation mode, no hologram
//   ?fakeboard=4: ping -> board forms; drawing -> replay -> answer held until the end, labelled FAKE BOARD (never measured);
//                 Skip button, Esc and a click on the hologram jump to the answer; no reply / bad reply -> replay stops at
//                 once, no answer; different answers; USB drop mid-replay -> dissolves, no answer; leave mid-replay and come
//                 back; 10 drawings in a row; the banner cannot be removed
//   ?fakeboard=3: board forms, no whole-CNN replay, result as before (fc layer on the FPGA)
//   reduced motion: the same v4 flow with prefers-reduced-motion
"use strict";
const cp = require("child_process"), fs = require("fs"), path = require("path"), os = require("os");
const EDGE = process.env.EDGE || "C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe";
const URL0 = "file:///" + path.resolve(__dirname, "..", "dashboard", "index.html").replace(/\\/g, "/");
const sleep = (ms) => new Promise(r => setTimeout(r, ms));
const SLOW = Number(process.env.SLOW || 1);
let fails = 0, passes = 0;
const report = (name, ok, info) => { ok ? passes++ : fails++; console.log(`${ok ? "PASS" : "FAIL"}  ${name}: ${info}`); };

async function launch({ w = 1280, h = 800, reduce = false } = {}) {
  const port = 9800 + Math.floor(Math.random() * 150);
  const prof = fs.mkdtempSync(path.join(os.tmpdir(), "gk-edge-"));
  const proc = cp.spawn(EDGE, ["--headless=new", "--hide-scrollbars", "--allow-file-access-from-files", "--no-first-run",
    "--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist",
    "--remote-debugging-port=" + port, "--user-data-dir=" + prof, `--window-size=${w},${h}`, "about:blank"], { stdio: "ignore" });
  let tab;
  for (let i = 0; i < 150 && !tab; i++) { await sleep(100); try { tab = (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find(t => t.type === "page"); } catch (e) {} }
  if (!tab) throw new Error("no CDP");
  const ws = new WebSocket(tab.webSocketDebuggerUrl);
  await new Promise((res, rej) => { ws.onopen = res; ws.onerror = rej; });
  let id = 0; const pend = new Map(), logs = [];
  ws.onmessage = (ev) => {
    const m = JSON.parse(ev.data);
    if (m.id && pend.has(m.id)) { const p = pend.get(m.id); pend.delete(m.id); m.error ? p.rej(new Error(JSON.stringify(m.error))) : p.res(m.result); }
    else if (m.method === "Runtime.exceptionThrown") logs.push("exception: " + ((m.params.exceptionDetails.exception || {}).description || m.params.exceptionDetails.text));
    else if (m.method === "Runtime.consoleAPICalled" && m.params.type === "error") logs.push("console.error: " + m.params.args.map(a => a.value || a.description).join(" "));
    else if (m.method === "Log.entryAdded" && m.params.entry.level === "error") logs.push("log: " + m.params.entry.text);
  };
  const send = (method, params = {}) => new Promise((res, rej) => { const i = ++id; pend.set(i, { res, rej }); ws.send(JSON.stringify({ id: i, method, params })); });
  await send("Runtime.enable"); await send("Log.enable"); await send("Page.enable");
  await send("Emulation.setDeviceMetricsOverride", { width: w, height: h, deviceScaleFactor: 1, mobile: false });
  if (reduce) await send("Emulation.setEmulatedMedia", { features: [{ name: "prefers-reduced-motion", value: "reduce" }] });
  const b = {
    logs,
    async go(url, wait = 2500) { await send("Page.navigate", { url }); await sleep(wait * SLOW); },   // $env:SLOW stretches page loads on a busy machine
    async eval(expr) { const r = await send("Runtime.evaluate", { expression: expr, awaitPromise: true, returnByValue: true });
      if (r.exceptionDetails) throw new Error("eval: " + (r.exceptionDetails.exception || {}).description); return r.result.value; },
    async key(key) { for (const type of ["keyDown", "keyUp"]) await send("Input.dispatchKeyEvent", { type, key, code: key, windowsVirtualKeyCode: key === "Escape" ? 27 : 13 }); },
    async click(x, y) { for (const type of ["mousePressed", "mouseReleased"]) await send("Input.dispatchMouseEvent", { type, x, y, button: "left", buttons: type === "mousePressed" ? 1 : 0, clickCount: 1 }); },
    async drag(pts) {
      await send("Input.dispatchMouseEvent", { type: "mouseMoved", x: pts[0][0], y: pts[0][1] });
      await send("Input.dispatchMouseEvent", { type: "mousePressed", x: pts[0][0], y: pts[0][1], button: "left", buttons: 1, clickCount: 1 });
      for (const [x, y] of pts.slice(1)) await send("Input.dispatchMouseEvent", { type: "mouseMoved", x, y, button: "left", buttons: 1 });
      const l = pts[pts.length - 1]; await send("Input.dispatchMouseEvent", { type: "mouseReleased", x: l[0], y: l[1], button: "left", buttons: 0, clickCount: 1 }); },
    async close() { try { await send("Browser.close"); } catch (e) {} try { ws.close(); } catch (e) {} await sleep(400); try { proc.kill(); } catch (e) {}
      try { fs.rmSync(prof, { recursive: true, force: true }); } catch (e) {} }
  };
  return b;
}

// page helpers
const S = `(() => { const q = (s) => document.querySelector(s), h = q('#d-holo');
  return { chip: (q('#d-status') || {}).textContent || '', note: (q('#d-note') || {}).textContent || '', holo: !!h && !h.hidden,
           hstate: h ? h.dataset.state || '' : '', reveal: !!q('#reveal') && !q('#reveal').hidden, rvText: q('#reveal') ? q('#reveal').textContent.replace(/\\s+/g, ' ') : '',
           skip: !!q('#d-skip') && !q('#d-skip').hidden, holoText: h ? h.textContent.replace(/\\s+/g, ' ') : '', banner: !!q('#fb-banner') }; })()`;
async function state(b) { return b.eval(S); }
async function draw(b, k = 0) {
  if (!(await b.eval(`!!document.querySelector('#pad') && document.querySelector('#reveal').hidden`))) {
    await b.eval(`(document.querySelector('#rv-again') || {click(){}}).click()`); await sleep(900);
  }
  const R = JSON.parse(await b.eval(`JSON.stringify(document.querySelector('#pad').getBoundingClientRect())`));
  const P = (x, y) => [R.left + x * R.width, R.top + y * R.height];
  if (k % 2 === 0) { await b.drag([P(.27, .22), P(.5, .22), P(.75, .22), P(.62, .5), P(.5, .8)]); await b.drag([P(.38, .5), P(.7, .5)]); }   // a 7
  else await b.drag([P(.5, .15), P(.5, .5), P(.5, .85)]);                                                                                   // a 1
  await sleep(200);
}
async function connect(b) { await b.eval(`document.querySelector('#d-connect').click()`); await sleep(2800); }
async function ok(b) { await b.eval(`document.querySelector('#d-ok').click()`); }
async function settled(b, cond, ms) { const s = await until(b, cond, ms); await sleep(2600); return state(b); }   // reveal animation done
async function until(b, cond, ms) { const t0 = Date.now(); let s; while (Date.now() - t0 < ms) { s = await state(b); if (cond(s)) return s; await sleep(150); } return s; }
const noMeasured = (s) => !/measured on the board/i.test(s.rvText + s.holoText);

async function main() {
  // ---- 1. no parameter: fakeboard.js does nothing
  let b = await launch();
  await b.go(URL0 + "#/demo");
  const n0 = await b.eval(`JSON.stringify({ fb: !!window.GKFAKEBOARD, banner: !!document.querySelector('#fb-banner'), fbOn: document.documentElement.classList.contains('fb-on'),
                                            serialNative: !('serial' in navigator) || !Object.getOwnPropertyDescriptor(navigator, 'serial') })`);
  const N0 = JSON.parse(n0);
  report("no parameter: fake board inactive", !N0.fb && !N0.banner && !N0.fbOn && N0.serialNative, n0);
  await draw(b); await ok(b);
  let s = await settled(b, x => x.reveal, 8000);
  report("no parameter: simulation mode, no hologram", s.reveal && !s.holo && /The simulation read/.test(s.rvText) && /25165|25,165/.test(s.rvText), `reveal ${s.reveal}, holo ${s.holo}`);
  report("no parameter: no console errors", !b.logs.length, b.logs.join(" | ") || "none");
  await b.close();

  // ---- 2. fake v4
  b = await launch();
  await b.go(URL0 + "?fakeboard=4#/demo");
  s = await state(b);
  report("v4: banner, no hologram before the ping", s.banner && !s.holo && /FAKE BOARD: TEST MODE, NOT HARDWARE/.test(await b.eval(`document.querySelector('#fb-banner').innerText`)), `banner ${s.banner}, holo ${s.holo}`);
  await b.eval(`document.querySelector('#fb-banner').remove()`); await sleep(700);
  report("v4: banner cannot be removed", (await state(b)).banner, "removed from the DOM, put back");
  await connect(b);
  s = await state(b);
  report("v4: board forms after the ping", s.holo && (s.hstate === "idle" || s.hstate === "forming") && /FAKE BOARD connected/.test(s.chip), `hologram ${s.hstate}, chip "${s.chip}"`);
  // normal replay: answer held until the end
  await draw(b, 0); await ok(b); await sleep(1500);
  s = await state(b);
  const heldOK = s.hstate === "upload" && !s.reveal && s.skip;
  s = await settled(b, x => x.reveal, 12000);
  report("v4: replay, answer held, then the reveal", heldOK && s.reveal && /The FAKE BOARD \(test mode\) read/.test(s.rvText) && /FAKE BOARD/.test(s.rvText) && noMeasured(s) &&
         /339 µs vs 263 µs/.test(s.rvText) && /22% sooner/.test(s.rvText),
         `held during replay ${heldOK}; reveal "${s.rvText.replace(/\s+/g, " ").slice(0, 80)}"`);
  // skip: button, Esc, click on the hologram
  for (const how of ["button", "Esc", "click"]) {
    await draw(b, 1); await ok(b); await sleep(700);
    if (how === "button") await b.eval(`document.querySelector('#d-skip').click()`);
    else if (how === "Esc") await b.key("Escape");
    else { const r = JSON.parse(await b.eval(`JSON.stringify(document.querySelector('#d-holo canvas').getBoundingClientRect())`)); await b.click(r.left + r.width / 2, r.top + r.height / 2); }
    const t0 = Date.now(); s = await until(b, x => x.reveal, 5000);
    report("v4: skip by " + how, s.reveal && Date.now() - t0 < 3500, `reveal after ${((Date.now() - t0) / 1000).toFixed(1)} s (full replay 6.5 s)`);
  }
  // no reply
  await draw(b, 0); await b.eval(`GKFAKEBOARD.setMode('none')`); await ok(b);
  s = await until(b, x => x.hstate === "failed", 4000);
  await sleep(1500); const s2 = await state(b);
  report("v4: no reply -> replay stops, no answer", s.hstate === "failed" && !s2.reveal && /did not answer within 2 seconds/.test(s2.note) && /no answer is shown/.test(s2.note), `hologram ${s.hstate}, reveal ${s2.reveal}, note "${s2.note}"`);
  // bad reply
  await draw(b, 1); await b.eval(`GKFAKEBOARD.setMode('bad')`); await ok(b);
  s = await until(b, x => x.hstate === "failed", 3000); await sleep(1200); const s3 = await state(b);
  report("v4: bad reply -> replay stops at once, no answer", s.hstate === "failed" && !s3.reveal && /garbled/.test(s3.note), `hologram ${s.hstate}, note "${s3.note}"`);
  // different answers
  await draw(b, 0); await b.eval(`GKFAKEBOARD.setMode('differ')`); await ok(b);
  s = await until(b, x => x.hstate === "result", 9000);
  const hd = s.holoText; s = await settled(b, x => x.reveal, 4000);
  report("v4: different answers", /Different answers/.test(hd) && !/Same answer/.test(hd) && /Different answers/.test(s.rvText) && !/Same answer/.test(s.rvText),
         `hologram "${(hd.match(/Same answer|Different answers/) || [""])[0]}", reveal "${(s.rvText.match(/Same answer\.|Different answers[^.]*\./) || [""])[0]}"`);
  // USB drop mid-replay
  await draw(b, 1); await ok(b); await sleep(1800);
  await b.eval(`GKFAKEBOARD.drop()`);
  s = await until(b, x => !x.holo, 4000); await sleep(1500); const s4 = await state(b);
  report("v4: USB drop mid-replay -> dissolves, no answer", !s.holo && !s4.reveal && /USB link dropped/.test(s4.note) && /Simulation mode/.test(s4.chip), `hologram gone ${!s.holo}, reveal ${s4.reveal}, note "${s4.note}"`);
  // leave mid-replay, come back
  await connect(b); await draw(b, 0); await ok(b); await sleep(1200);
  await b.eval(`location.hash = '#/hardware'`); await sleep(9000);
  const away = await b.eval(`JSON.stringify({ page: location.hash, canvases: document.querySelectorAll('.holo-gl').length })`);
  await b.eval(`location.hash = '#/demo'`); await sleep(2500);
  s = await state(b);
  report("v4: leave mid-replay and come back", JSON.parse(away).canvases === 0 && s.holo && s.hstate === "idle" && !s.reveal, `away ${away}; back: hologram ${s.hstate}, reveal ${s.reveal}`);
  // 10 drawings in a row
  let good = 0;
  for (let k = 0; k < 10; k++) { await draw(b, k); await ok(b); await sleep(400); await b.eval(`document.querySelector('#d-skip').click()`); s = await until(b, x => x.reveal, 6000); if (s.reveal && noMeasured(s) && /FAKE BOARD/.test(s.rvText)) good++; }
  report("v4: 10 drawings in a row", good === 10, `${good}/10 reveals, all labelled FAKE BOARD`);
  report("v4: no console errors", !b.logs.length, b.logs.join(" | ") || "none");
  await b.close();

  // ---- 3. fake v3
  b = await launch();
  await b.go(URL0 + "?fakeboard=3#/demo");
  await connect(b);
  s = await state(b);
  const formed = s.holo && /Stage A\/B/.test(s.chip);
  await draw(b, 0); await ok(b); await sleep(600);
  const s5 = await state(b);
  s = await settled(b, x => x.reveal, 8000);
  report("v3: board forms, no whole-CNN replay, result as before", formed && s5.hstate === "idle" && s.reveal && /Half the work/.test(s.rvText) && /FAKE BOARD/.test(s.rvText) && noMeasured(s) &&
         /earlier network and would not match/.test(s.rvText),
         `formed ${formed}, hologram during read "${s5.hstate}", reveal ${s.reveal}`);
  report("v3: no console errors", !b.logs.length, b.logs.join(" | ") || "none");
  await b.close();

  // ---- 4. reduced motion, v4
  b = await launch({ reduce: true });
  await b.go(URL0 + "?fakeboard=4#/demo");
  await connect(b); await draw(b, 0); await ok(b);
  s = await until(b, x => x.reveal, 12000);
  report("reduced motion: v4 flow", s.reveal && noMeasured(s), `reveal ${s.reveal}`);
  report("reduced motion: no console errors", !b.logs.length, b.logs.join(" | ") || "none");
  await b.close();
}
main().catch(e => { fails++; console.log("FAIL  threw: " + e.stack); }).then(() => {
  console.log(fails ? `${fails} FAILED, ${passes} passed` : `ALL PASS (${passes})`);
  process.exit(fails ? 1 : 0);
});
