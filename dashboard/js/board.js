// dashboard/js/board.js -- USB-serial link to the EDGE Artix 7 board (Web Serial API: Chrome or Edge).
// 115200 8N1, checksum = sum of the bytes after the marker (excluding the checksum byte), mod 256.
// The ping reply's version byte selects the protocol:
//   ping     : A5 00 -> 5A 00 'G' 'K' <ver> <NCLS> <chk>                                          (7 bytes)
//   v3 = Stage A/B, board/rtl/basys3_top.v (basys3_demo.bit):
//     classify : A5 01 <400 B dense FC in> <400 B 2:4 FC in> <chk>
//             -> 5A <st> <pd> <ps> <cd:2> <cs:2> <NCLS x 4> <NCLS x 4> <chk>                   (8 + 8*NCLS + 1 bytes)
//   v4 = Stage C whole CNN, board/rtl/edge_phase5.v (the older whole-CNN bitstreams answer the same version 4 and
//        differ only in cycle counts and weights, see olderBitstream() in demo.js), l.16-23:
//     classify : A5 02 <784 raw pixels 0..255, row-major 28 x 28> <chk>
//             -> 5A <st> <pd> <ps> <cd:3> <cs:3> <NCLS x 4> <NCLS x 4> <chk>                   (10 + 8*NCLS + 1 bytes)
//   Scores are signed 32-bit big-endian. Status 00 ok, 01 bad checksum (nothing run), 02 unsupported command.
//   Any other version: the page refuses to use the board (connect fails with "bad-version").
// Exposed as window.GKBOARD in the browser; the pure frame/reply codec is also module.exports in Node (tests).
(function (root) {
  "use strict";
  const STAGES = { 3: "Stage A/B (v3)", 4: "Stage C whole CNN (v4)" };

  // ---------------------------------------------------------------- pure codec (no I/O; tested in Node)
  const v4ReplyLen = (ncls) => 10 + 8 * ncls + 1;

  // 784 raw pixels 0..255 -> A5 02 <784 px> <chk>
  function buildPixelFrame(pix) {
    if (!pix || pix.length !== 784) throw new Error("need 784 pixels");
    const f = new Uint8Array(787);
    f[0] = 0xA5; f[1] = 0x02;
    let sum = 0x02;
    for (let i = 0; i < 784; i++) {
      const v = pix[i];
      if (!Number.isInteger(v) || v < 0 || v > 255) throw new Error("pixel " + i + " not an integer 0..255");
      f[2 + i] = v; sum = (sum + v) & 0xFF;
    }
    f[786] = sum;
    return f;
  }

  // 171-byte (NCLS=20) v4 reply -> decoded result; throws on any problem, never returns a partial answer
  function parsePixelReply(r, ncls) {
    const len = v4ReplyLen(ncls);
    if (!r || r.length !== len) throw new Error("length");
    if (r[0] !== 0x5A) throw new Error("marker");
    let sum = 0; for (let i = 1; i < len - 1; i++) sum = (sum + r[i]) & 0xFF;
    if (sum !== r[len - 1]) throw new Error("checksum");
    if (r[1] === 0x01) throw new Error("board-checksum");          // board saw a corrupted frame, did not run
    if (r[1] !== 0x00) throw new Error("board-status-" + r[1]);
    const u24 = (i) => (r[i] << 16) | (r[i + 1] << 8) | r[i + 2];
    const s32 = (i) => ((r[i] << 24) | (r[i + 1] << 16) | (r[i + 2] << 8) | r[i + 3]) | 0;   // signed
    const sd = [], ss = [];
    for (let n = 0; n < ncls; n++) { sd.push(s32(10 + 4 * n)); ss.push(s32(10 + 4 * (ncls + n))); }
    return { predDense: r[2], predSparse: r[3], cyclesDense: u24(4), cyclesSparse: u24(7),
             scoresDense: sd, scoresSparse: ss };
  }

  const codec = { STAGES, v4ReplyLen, buildPixelFrame, parsePixelReply };
  if (typeof module !== "undefined" && module.exports) { module.exports = codec; return; }

  // ---------------------------------------------------------------- browser link
  const listeners = new Set();
  let port = null, reader = null, writer = null, rx = [], waiter = null, info = null;

  const supported = () => typeof navigator !== "undefined" && "serial" in navigator;
  const state = () => ({ connected: !!port && !!info, supported: supported(), info });
  const emit = () => listeners.forEach(f => f(state()));

  function onBytes(chunk) {
    for (const b of chunk) rx.push(b);
    if (waiter) waiter.check();
  }
  // wait for a reply that starts with 5A and is `len` bytes long
  function expect(len, ms) {
    return new Promise((resolve, reject) => {
      const t = setTimeout(() => { waiter = null; reject(new Error("timeout")); }, ms);
      waiter = {
        check() {
          while (rx.length && rx[0] !== 0x5A) rx.shift();          // resynchronise on the marker
          if (rx.length >= len) {
            clearTimeout(t); waiter = null;
            const r = rx.splice(0, len);
            let sum = 0; for (let i = 1; i < len - 1; i++) sum = (sum + r[i]) & 0xFF;
            if (sum !== r[len - 1]) reject(new Error("checksum")); else resolve(r);
          }
        }
      };
      waiter.check();
    });
  }
  async function send(bytes) { await writer.write(new Uint8Array(bytes)); }

  async function readLoop() {
    try {
      while (port && port.readable) {
        reader = port.readable.getReader();
        try {
          for (;;) { const { value, done } = await reader.read(); if (done) break; if (value) onBytes(value); }
        } finally { reader.releaseLock(); reader = null; }
      }
    } catch (e) { /* port closed or unplugged */ }
  }

  async function ping() {
    rx = [];
    await send([0xA5, 0x00]);
    const r = await expect(7, 800);
    if (r[2] !== 0x47 || r[3] !== 0x4B) throw new Error("not-board");
    return { version: r[4], classes: r[5], protocol: STAGES[r[4]] ? r[4] : null, stage: STAGES[r[4]] || null };
  }

  // Open a port chosen by the user and check that a supported design is running on it.
  async function connect() {
    if (!supported()) throw new Error("unsupported");
    const p = await navigator.serial.requestPort({ filters: [{ usbVendorId: 0x0403 }] });   // FTDI (the board's USB chip U10)
    await p.open({ baudRate: 115200, dataBits: 8, stopBits: 1, parity: "none", bufferSize: 4096 });
    port = p; writer = p.writable.getWriter(); rx = [];
    readLoop();
    let got;
    try {
      got = await ping();
    } catch (e) {
      await disconnect();
      throw new Error(e.message === "timeout" ? "no-answer" : e.message);
    }
    if (!got.protocol) {                                       // unknown design version: never classify on it
      await disconnect();
      const err = new Error("bad-version"); err.version = got.version; throw err;
    }
    info = got;
    emit();
    return info;
  }

  async function disconnect() {
    const p = port; port = null; info = null;
    try { if (reader) await reader.cancel(); } catch (e) {}
    try { if (writer) { writer.releaseLock(); writer = null; } } catch (e) {}
    try { if (p) await p.close(); } catch (e) {}
    emit();
  }

  // v3 (Stage A/B): send both FC-input vectors (400 values 0..127 each); returns the board's answer.
  async function classify(fcDense, fcSparse, ncls) {
    if (!port || !info) throw new Error("not-connected");
    if (info.protocol !== 3) throw new Error("wrong-protocol");
    const frame = [0xA5, 0x01];
    let sum = 0x01;
    for (const v of fcDense)  { frame.push(v & 0x7F); sum = (sum + (v & 0x7F)) & 0xFF; }
    for (const v of fcSparse) { frame.push(v & 0x7F); sum = (sum + (v & 0x7F)) & 0xFF; }
    frame.push(sum);
    rx = [];
    const t0 = performance.now();
    await send(frame);
    const len = 8 + 8 * ncls + 1;
    const r = await expect(len, 2000);
    const dv = new DataView(new Uint8Array(r).buffer);
    if (r[1] !== 0) throw new Error("board-checksum");
    const sd = [], ss = [];
    for (let n = 0; n < ncls; n++) { sd.push(dv.getInt32(8 + 4 * n)); ss.push(dv.getInt32(8 + 4 * (ncls + n))); }
    return { predDense: r[2], predSparse: r[3], cyclesDense: dv.getUint16(4), cyclesSparse: dv.getUint16(6),
             scoresDense: sd, scoresSparse: ss, roundTripMs: performance.now() - t0 };
  }

  // v4 (Stage C): send the 784 raw pixels; the board runs the whole CNN of both models.
  async function classifyPixels(pix, ncls) {
    if (!port || !info) throw new Error("not-connected");
    if (info.protocol !== 4) throw new Error("wrong-protocol");
    const frame = buildPixelFrame(pix);
    rx = [];
    const t0 = performance.now();
    await send(frame);
    const r = await expect(v4ReplyLen(ncls), 2000);
    const res = parsePixelReply(r, ncls);
    res.roundTripMs = performance.now() - t0;
    return res;
  }

  if (supported()) navigator.serial.addEventListener("disconnect", (e) => { if (e.target === port) disconnect(); });
  root.GKBOARD = { supported, state, connect, disconnect, classify, classifyPixels, codec,
                   onChange: (f) => { listeners.add(f); f(state()); return () => listeners.delete(f); } };
})(typeof window !== "undefined" ? window : globalThis);
