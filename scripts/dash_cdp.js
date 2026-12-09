// Minimal Chrome DevTools Protocol driver for headless Edge (Node 24: global fetch + WebSocket). Used by dash_pages.js and dash_holo_shots.js.
"use strict";
const cp = require("child_process"), fs = require("fs"), path = require("path"), os = require("os");
const EDGE = "C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe";
const sleep = (ms) => new Promise(r => setTimeout(r, ms));

async function launch({ w = 1280, h = 800, flags = [] } = {}) {
  const port = 9300 + Math.floor(Math.random() * 500);
  const prof = path.join(os.tmpdir(), "dash-cdp-prof-" + port);
  const proc = cp.spawn(EDGE, ["--headless=new", "--hide-scrollbars", "--allow-file-access-from-files", "--no-first-run",
    "--remote-debugging-port=" + port, "--user-data-dir=" + prof, `--window-size=${w},${h}`, ...flags, "about:blank"], { stdio: "ignore" });
  let tab;
  for (let i = 0; i < 100 && !tab; i++) {
    await sleep(100);
    try { tab = (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find(t => t.type === "page"); } catch (e) {}
  }
  if (!tab) throw new Error("no CDP");
  const ws = new WebSocket(tab.webSocketDebuggerUrl);
  await new Promise((res, rej) => { ws.onopen = res; ws.onerror = rej; });
  let id = 0; const pend = new Map(); const logs = [];
  ws.onmessage = (ev) => {
    const m = JSON.parse(ev.data);
    if (m.id && pend.has(m.id)) { const p = pend.get(m.id); pend.delete(m.id); m.error ? p.rej(new Error(JSON.stringify(m.error))) : p.res(m.result); }
    else if (m.method === "Runtime.consoleAPICalled") logs.push({ type: m.params.type, text: m.params.args.map(a => a.value !== undefined ? a.value : a.description).join(" ") });
    else if (m.method === "Runtime.exceptionThrown") logs.push({ type: "exception", text: (m.params.exceptionDetails.exception || {}).description || m.params.exceptionDetails.text });
    else if (m.method === "Log.entryAdded") logs.push({ type: "log-" + m.params.entry.level, text: m.params.entry.text + " " + (m.params.entry.url || "") });
  };
  const send = (method, params = {}) => new Promise((res, rej) => { const i = ++id; pend.set(i, { res, rej }); ws.send(JSON.stringify({ id: i, method, params })); });
  await send("Runtime.enable"); await send("Log.enable"); await send("Page.enable");
  await send("Emulation.setDeviceMetricsOverride", { width: w, height: h, deviceScaleFactor: 1, mobile: false });
  const api = {
    send, logs, sleep,
    async go(url, wait = 500) { await send("Page.navigate", { url }); await sleep(wait); },
    async eval(expr) { if (process.env.DBG) console.log("eval", expr.slice(0, 90)); const r = await send("Runtime.evaluate", { expression: expr, awaitPromise: true, returnByValue: true });
      if (r.exceptionDetails) throw new Error("eval: " + (r.exceptionDetails.exception || {}).description); return r.result.value; },
    async shot(file) { const r = await send("Page.captureScreenshot", { format: "png" }); fs.writeFileSync(file, Buffer.from(r.data, "base64")); },
    async key(key, code) { for (const type of ["keyDown", "keyUp"]) await send("Input.dispatchKeyEvent", { type, key, code: code || key, windowsVirtualKeyCode: key === "Escape" ? 27 : key.toUpperCase().charCodeAt(0) }); },
    async click(x, y) { for (const type of ["mousePressed", "mouseReleased"]) await send("Input.dispatchMouseEvent", { type, x, y, button: "left", clickCount: 1 }); },
    async drag(pts) { await send("Input.dispatchMouseEvent", { type: "mouseMoved", x: pts[0][0], y: pts[0][1] });
      await send("Input.dispatchMouseEvent", { type: "mousePressed", x: pts[0][0], y: pts[0][1], button: "left", buttons: 1, clickCount: 1 });
      for (const [x, y] of pts.slice(1)) await send("Input.dispatchMouseEvent", { type: "mouseMoved", x, y, button: "left", buttons: 1 });
      const l = pts[pts.length - 1]; await send("Input.dispatchMouseEvent", { type: "mouseReleased", x: l[0], y: l[1], button: "left", buttons: 0, clickCount: 1 }); },
    async close() { try { await send("Browser.close"); } catch (e) {} ws.close(); await sleep(300); try { proc.kill(); } catch (e) {}
      try { fs.rmSync(prof, { recursive: true, force: true }); } catch (e) {} }
  };
  return api;
}
module.exports = { launch, sleep };
