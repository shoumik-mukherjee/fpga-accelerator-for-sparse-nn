// dashboard/js/cnn.js -- the integer-only CNN of python/cnn_24.py (IntNet), bit-exact.
// All values stay far below 2^53, so plain JS numbers are exact. Works in the browser (window.GKCNN)
// and in Node (module.exports) for verification.
(function (root) {
  "use strict";

  // pixel 0..255 -> 0..127, round(p*127/255) half up
  function quantInput(pix) {
    const q = new Int32Array(784);
    for (let i = 0; i < 784; i++) q[i] = Math.floor((254 * pix[i] + 255) / 510);
    return q;
  }

  // valid 3x3 conv, then fixed-point requant + clamp 0..127, then 2x2 max-pool (floor)
  function convLayer(inp, cin, h, w, L, cout) {
    const oh = h - 2, ow = w - 2, ph = Math.floor(oh / 2), pw = Math.floor(ow / 2);
    const half = Math.pow(2, L.S - 1), div = Math.pow(2, L.S);
    const q = new Int32Array(cout * oh * ow);
    for (let o = 0; o < cout; o++) {
      for (let y = 0; y < oh; y++) {
        for (let x = 0; x < ow; x++) {
          let acc = 0;
          for (let c = 0; c < cin; c++) {
            const wb = (o * cin + c) * 9, ib = c * h * w;
            for (let ky = 0; ky < 3; ky++) {
              const row = ib + (y + ky) * w + x, wr = wb + ky * 3;
              acc += inp[row] * L.w[wr] + inp[row + 1] * L.w[wr + 1] + inp[row + 2] * L.w[wr + 2];
            }
          }
          let v = Math.floor(((acc + L.B[o]) * L.M + half) / div);
          q[(o * oh + y) * ow + x] = v < 0 ? 0 : v > 127 ? 127 : v;
        }
      }
    }
    const p = new Int32Array(cout * ph * pw);
    for (let o = 0; o < cout; o++)
      for (let y = 0; y < ph; y++)
        for (let x = 0; x < pw; x++) {
          const b = (o * oh + 2 * y) * ow + 2 * x;
          p[(o * ph + y) * pw + x] = Math.max(q[b], q[b + 1], q[b + ow], q[b + ow + 1]);
        }
    return p;
  }

  // FC input features (400 values 0..127) of one network for a 28x28 image (784 pixels 0..255)
  function features(net, pix) {
    const q0 = quantInput(pix);
    const q1 = convLayer(q0, 1, 28, 28, net.conv1, 8);     // -> 8 x 13 x 13
    return convLayer(q1, 8, 13, 13, net.conv2, 16);         // -> 16 x 5 x 5 = 400
  }

  // FC scores (acc + B) exactly as the board computes them; prediction = first maximum
  function scores(net, fcin) {
    const k = net.fc.B.length, s = new Array(k);       // number of classes (10 digits, or 20 = digits + doodles)
    for (let n = 0; n < k; n++) {
      let acc = 0;
      const wb = n * 400;
      for (let i = 0; i < 400; i++) acc += fcin[i] * net.fc.w[wb + i];
      s[n] = acc + net.fc.B[n];
    }
    return s;
  }
  function argmax(s) { let b = 0; for (let i = 1; i < s.length; i++) if (s[i] > s[b]) b = i; return b; }

  // full classification with both networks (used in simulation mode and to build the UART frame)
  function classify(model, pix) {
    const fd = features(model.dense, pix), fs = features(model.s24, pix);
    const sd = scores(model.dense, fd), ss = scores(model.s24, fs);
    return { fcDense: fd, fcSparse: fs, scoresDense: sd, scoresSparse: ss,
             predDense: argmax(sd), predSparse: argmax(ss) };
  }

  // compare against python's self-test vectors; returns {n, errors, firstError}
  function selfTest(model, st) {
    let errors = 0, firstError = null;
    for (let k = 0; k < st.n; k++) {
      const r = classify(model, st.pix[k]);
      const bad =
        r.fcDense.some((v, i) => v !== st.fc_d[k][i]) || r.fcSparse.some((v, i) => v !== st.fc_s[k][i]) ||
        r.scoresDense.some((v, i) => v !== st.sc_d[k][i]) || r.scoresSparse.some((v, i) => v !== st.sc_s[k][i]) ||
        r.predDense !== st.pred_d[k] || r.predSparse !== st.pred_s[k];
      if (bad) { errors++; if (firstError === null) firstError = k; }
    }
    return { n: st.n, errors, firstError };
  }

  const api = { quantInput, features, scores, argmax, classify, selfTest };
  if (typeof module !== "undefined" && module.exports) module.exports = api; else root.GKCNN = api;
})(typeof window !== "undefined" ? window : globalThis);
