// dashboard/js/fakeboard.js -- TEST MODE ONLY: a fake EDGE Artix 7 board behind a fake Web Serial port.
// index.html?fakeboard=4 (Stage C, whole CNN) or ?fakeboard=3 (Stage A/B, fc layer) replaces navigator.serial with a fake
// port, so the Demo page runs through the real dashboard/js/board.js code (ping, frames, checksums, reply parsing).
// Without the parameter this file does nothing at all. Load it before js/board.js.
// The fake answers with the page's own bit-exact model (js/cnn.js) in the board's byte layout:
//   ping 5A 00 'G' 'K' <ver> <NCLS> <chk>; v4 reply (board/rtl/edge_phase5.v:21-23), v3 reply (board.js:7).
//   Cycle counts: v4 33984 / 26386 (SIMULATION, results/evidence/phase5/board_exp.log), v3 1227 / 630 (for test mode only).
//   A real Stage A/B board (v3) holds the weights of an earlier network, so it would not give these v3 scores.
// A banner that cannot be closed says FAKE BOARD: TEST MODE, NOT HARDWARE; results are labelled FAKE BOARD.
// Test controls (banner buttons, or window.GKFAKEBOARD from a test script): next reply normal | none | bad | differ,
// and a USB drop (the port disappears, like pulling the cable).
(function (root) {
  "use strict";
  const ver = Number(new URLSearchParams(root.location ? root.location.search : "").get("fakeboard"));
  if (ver !== 3 && ver !== 4) return;                          // no parameter: do nothing

  const CYC = ver === 4 ? { d: 33984, s: 26386 } : { d: 1227, s: 630 };
  const DELAY = 90;                                             // ms: about the real UART time (787 B + 171 B at 115200)
  const ctl = { version: ver, mode: "normal", sent: 0, replies: 0, drops: 0 };
  let port = null;
  const serialListeners = {};

  const ncls = () => ((root.GK_MODEL && root.GK_MODEL.classes) || []).length || 20;
  const chk = (b) => { let s = 0; for (let i = 1; i < b.length; i++) s = (s + b[i]) & 0xFF; return s; };
  const put32 = (a, i, v) => { const u = v >>> 0; a[i] = u >>> 24; a[i + 1] = (u >>> 16) & 0xFF; a[i + 2] = (u >>> 8) & 0xFF; a[i + 3] = u & 0xFF; };

  // "differ": the 2:4 model answers its second-best class (scores swapped so the reply stays self-consistent)
  function differ(r) {
    const s = r.scoresSparse.slice(), ord = s.map((v, i) => [v, i]).sort((a, b) => b[0] - a[0]);
    const a = ord[0][1], b = ord[1][1]; [s[a], s[b]] = [s[b], s[a]];
    let pd = r.predDense, ps = b;
    if (ps === pd) { const c = ord[2][1]; [s[b], s[c]] = [s[c], s[b]]; ps = c; }
    return { predDense: pd, predSparse: ps, scoresDense: r.scoresDense, scoresSparse: s };
  }
  function reply(r, status) {
    const n = ncls(), head = ver === 4 ? 10 : 8, out = new Array(head + 8 * n + 1).fill(0);
    out[0] = 0x5A; out[1] = status;
    if (status === 0) {
      out[2] = r.predDense; out[3] = r.predSparse;
      if (ver === 4) { out[4] = CYC.d >> 16; out[5] = (CYC.d >> 8) & 0xFF; out[6] = CYC.d & 0xFF; out[7] = CYC.s >> 16; out[8] = (CYC.s >> 8) & 0xFF; out[9] = CYC.s & 0xFF; }
      else { out[4] = CYC.d >> 8; out[5] = CYC.d & 0xFF; out[6] = CYC.s >> 8; out[7] = CYC.s & 0xFF; }
      for (let k = 0; k < n; k++) { put32(out, head + 4 * k, r.scoresDense[k]); put32(out, head + 4 * (n + k), r.scoresSparse[k]); }
    }
    out[out.length - 1] = chk(out.slice(0, -1));
    return out;
  }

  function makePort() {
    let push = null, queue = [], buf = [], closed = false, timers = [];
    const deliver = (bytes) => { if (closed) return; if (push) { const p = push; push = null; p({ value: Uint8Array.from(bytes), done: false }); } else queue.push(bytes); };
    const later = (f, ms) => { const id = setTimeout(() => { timers = timers.filter(x => x !== id); f(); }, ms); timers.push(id); };
    function answer(r) {
      ctl.replies++;
      const m = ctl.mode; if (m !== "normal") ctl.mode = "normal";          // test modes apply to one reply
      if (m === "none") return;
      let bytes = reply(m === "differ" ? differ(r) : r, 0);
      if (m === "bad") bytes[bytes.length - 1] ^= 0x5A;                      // corrupted checksum
      later(() => deliver(bytes), DELAY);
    }
    function onWrite(f) {
      buf.push(...f);
      while (buf.length >= 2) {
        if (buf[0] !== 0xA5) { buf.shift(); continue; }
        if (buf[1] === 0x00) {                                               // ping
          buf.splice(0, 2);
          const b = [0x5A, 0x00, 0x47, 0x4B, ver, ncls()]; b.push(chk(b));
          later(() => deliver(b), 20); continue;
        }
        const pixFrame = buf[1] === 0x02, len = pixFrame ? 787 : 803;
        if ((pixFrame && ver === 4) || (buf[1] === 0x01 && ver === 3)) {
          if (buf.length < len) return;
          const fr = buf.splice(0, len); ctl.sent++;
          let s = 0; for (let i = 1; i < len - 1; i++) s = (s + fr[i]) & 0xFF;
          if (s !== fr[len - 1]) { later(() => deliver(reply(null, 1)), DELAY); continue; }
          const M = root.GK_MODEL, C = root.GKCNN;
          if (pixFrame) answer(C.classify(M, fr.slice(2, 786)));
          else {
            const fd = fr.slice(2, 402), fs = fr.slice(402, 802), sd = C.scores(M.dense, fd), ss = C.scores(M.s24, fs);
            answer({ predDense: C.argmax(sd), predSparse: C.argmax(ss), scoresDense: sd, scoresSparse: ss });
          }
          continue;
        }
        buf.splice(0, 2); later(() => deliver(reply(null, 2)), 20);       // unsupported command: status 02
      }
    }
    const p = {
      fake: true,
      async open() { closed = false; },
      async close() { closed = true; timers.forEach(clearTimeout); timers = []; if (push) { const q = push; push = null; q({ value: undefined, done: true }); } },
      writable: { getWriter: () => ({ write: async (b) => { if (closed) throw new Error("closed"); onWrite(Array.from(b)); }, releaseLock() {} }) },
      readable: { getReader: () => ({
        read: () => new Promise(res => { if (closed) return res({ value: undefined, done: true }); if (queue.length) return res({ value: Uint8Array.from(queue.shift()), done: false }); push = res; }),
        releaseLock() {}, cancel: async () => { if (push) { const q = push; push = null; q({ value: undefined, done: true }); } } }) },
      _drop() { closed = true; timers.forEach(clearTimeout); timers = []; }
    };
    return p;
  }

  const serial = {
    async requestPort() { port = makePort(); return port; },
    async getPorts() { return port ? [port] : []; },
    addEventListener(k, f) { (serialListeners[k] = serialListeners[k] || []).push(f); },
    removeEventListener(k, f) { serialListeners[k] = (serialListeners[k] || []).filter(x => x !== f); }
  };
  try { Object.defineProperty(root.navigator, "serial", { value: serial, configurable: true }); }
  catch (e) { try { root.navigator.serial = serial; } catch (e2) {} }

  // USB drop: the port goes away the way a pulled cable does (Web Serial fires "disconnect" on navigator.serial)
  function drop() {
    if (!port) return false;
    const p = port; ctl.drops++; p._drop();
    (serialListeners.disconnect || []).forEach(f => f({ target: p, type: "disconnect" }));
    return true;
  }
  ctl.setMode = (m) => { if (["normal", "none", "bad", "differ"].includes(m)) { ctl.mode = m; paint(); } return ctl.mode; };
  ctl.drop = drop;
  root.GKFAKEBOARD = ctl;

  // ---------------------------------------------------------------- banner (no close button; put back if removed)
  const css = `.fb-banner{position:fixed;left:0;right:0;bottom:0;z-index:2147483000;display:flex;flex-wrap:wrap;align-items:center;justify-content:center;gap:10px 18px;
    padding:8px 14px;background:repeating-linear-gradient(135deg,#7a1d12 0 18px,#5e150d 18px 36px);color:#fff;font:700 18px/1.2 system-ui,sans-serif;
    letter-spacing:.04em;box-shadow:0 -4px 18px rgba(0,0,0,.5);border-top:3px solid #ffb59f}
    .fb-banner b{font-size:19px}.fb-banner span{font:600 13px/1.2 system-ui,sans-serif;letter-spacing:0}
    .fb-banner button{font:600 12px/1 system-ui,sans-serif;padding:6px 8px;border-radius:5px;border:1px solid #ffd2c4;background:transparent;color:#fff;cursor:pointer}
    .fb-banner button[aria-pressed=true]{background:#ffd2c4;color:#5e150d}`;
  let banner = null;
  function paint() {
    if (!banner) return;
    banner.querySelectorAll("[data-m]").forEach(b => b.setAttribute("aria-pressed", String(b.dataset.m === ctl.mode)));
  }
  function mount() {
    if (!document.body) return;
    if (!document.getElementById("fb-style")) { const st = document.createElement("style"); st.id = "fb-style"; st.textContent = css; document.head.appendChild(st); }
    if (banner && document.body.contains(banner)) return;
    banner = document.createElement("div");
    banner.className = "fb-banner"; banner.id = "fb-banner"; banner.setAttribute("role", "alert");
    banner.innerHTML = `<b>FAKE BOARD: TEST MODE, NOT HARDWARE</b><span>fake v${ver}, no serial port opened. Next reply:</span>
      <button type="button" data-m="normal">normal</button><button type="button" data-m="none">no reply</button>
      <button type="button" data-m="bad">bad reply</button><button type="button" data-m="differ">different answers</button>
      <button type="button" id="fb-drop">USB drop now</button>`;
    banner.addEventListener("click", (e) => {
      const b = e.target.closest("button"); if (!b) return;
      if (b.id === "fb-drop") drop(); else ctl.setMode(b.dataset.m);
    });
    document.body.appendChild(banner); paint();
  }
  // keep it there: re-mounted if removed or hidden; its height is published as --fb-h so pages can leave room for it
  function keep() {
    if (!banner || !document.body.contains(banner) || banner.hidden || getComputedStyle(banner).display === "none" || getComputedStyle(banner).visibility === "hidden") {
      if (banner) banner.remove(); banner = null; mount(); }
    document.documentElement.style.setProperty("--fb-h", (banner ? banner.offsetHeight : 0) + "px");
  }
  const start = () => { document.documentElement.classList.add("fb-on"); mount(); keep(); setInterval(keep, 400); addEventListener("resize", keep); };
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", start); else start();
})(typeof window !== "undefined" ? window : globalThis);
