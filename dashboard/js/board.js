// dashboard/js/board.js -- USB-serial link to the Basys-3 (Web Serial API: Chrome or Edge).
// Protocol (board/rtl/basys3_top.v), 115200 8N1, checksum = sum of the bytes after the marker, mod 256:
//   ping     : A5 00                                  -> 5A 00 'G' 'K' 03 <NCLS> <chk>          (7 bytes)
//   classify : A5 01 <400 B dense> <400 B 2:4> <chk>  -> 5A <st> <pd> <ps> <cd:2> <cs:2> <NCLS x 4> <NCLS x 4> <chk>
// Exposed as window.GKBOARD.
(function (root) {
  "use strict";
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
    return { version: r[4], classes: r[5] };
  }

  // Open a port chosen by the user and check that the right design is running on it.
  async function connect() {
    if (!supported()) throw new Error("unsupported");
    const p = await navigator.serial.requestPort({ filters: [{ usbVendorId: 0x0403 }] });   // Digilent = FTDI
    await p.open({ baudRate: 115200, dataBits: 8, stopBits: 1, parity: "none", bufferSize: 4096 });
    port = p; writer = p.writable.getWriter(); rx = [];
    readLoop();
    try {
      info = await ping();
    } catch (e) {
      await disconnect();
      throw new Error(e.message === "timeout" ? "no-answer" : e.message);
    }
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

  // Send both FC-input vectors (400 values 0..127 each); returns the board's answer.
  async function classify(fcDense, fcSparse, ncls) {
    if (!port || !info) throw new Error("not-connected");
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

  if (supported()) navigator.serial.addEventListener("disconnect", (e) => { if (e.target === port) disconnect(); });
  root.GKBOARD = { supported, state, connect, disconnect, classify, onChange: (f) => { listeners.add(f); f(state()); return () => listeners.delete(f); } };
})(window);
