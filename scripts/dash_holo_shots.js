// Screenshots of the hologram replay stages from the stand-alone prototype (dashboard/holo_demo.html, frozen at time t).
// No board and no fake board: these are illustrations of the replay, not hardware results.
// Usage: node scripts/dash_holo_shots.js [outDir]   (env W, H; default 1920x1080, out build/dash_holo)
"use strict";
const path = require("path"), fs = require("fs");
const { launch } = require("./dash_cdp.js");
const U = "file:///" + path.resolve(__dirname, "..", "dashboard", "holo_demo.html").replace(/\\/g, "/");
const W = Number(process.env.W || 1920), H = Number(process.env.H || 1080);
const OUT = process.argv[2] || path.resolve(__dirname, "..", "build", "dash_holo");
const STAGES = [["idle", "?state=idle"], ["pixels", "?t=1.0"], ["zoom", "?t=2.0"], ["conv1_dense", "?t=2.6"], ["conv1_s24", "?t=3.1"],
                ["conv2_fc", "?t=4.2"], ["s24_finish", "?t=5.6"], ["answer", "?t=6.5"]];
(async () => {
  fs.mkdirSync(OUT, { recursive: true });
  const b = await launch({ w: W, h: H, flags: ["--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist"] });
  for (const [n, q] of STAGES) { await b.go(U + q, 3500); await b.shot(path.join(OUT, `holo_${n}.png`)); }
  const errs = b.logs.filter(l => /error|exception/.test(l.type));
  await b.close();
  console.log(`${STAGES.length} shots -> ${OUT}; console errors: ${errs.length}`); errs.forEach(e => console.log("  " + e.text));
  process.exit(errs.length ? 1 : 0);
})().catch(e => { console.log("THREW", e.message); process.exit(1); });
