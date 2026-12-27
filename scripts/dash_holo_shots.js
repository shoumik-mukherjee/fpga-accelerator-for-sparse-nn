// Screenshots of the hologram replay stages from the stand-alone prototype (dashboard/holo_demo.html, frozen at time t).
// No board and no fake board: these are illustrations of the replay, not hardware results.
// Usage: $env:DIR="<folder>"; node scripts/dash_holo_shots.js   (or the folder as argument; env W, H; default 1920x1080, build/dash_holo)
"use strict";
const path = require("path"), fs = require("fs");
const { launch } = require("./dash_cdp.js");
const U = "file:///" + path.resolve(__dirname, "..", "dashboard", "holo_demo.html").replace(/\\/g, "/");
const W = Number(process.env.W || 1920), H = Number(process.env.H || 1080);
const OUT = process.env.DIR || process.argv[2] || path.resolve(__dirname, "..", "build", "dash_holo");
// times: the timeline at the top of dashboard/js/holo.js
const STAGES = [["01_idle", "?state=idle"], ["02_underside", "?state=idle&view=under"], ["03_U9_usb_port", "?t=0.5"], ["04_U10_usb_chip", "?t=1.3"],
                ["05_U1_zoom", "?t=2.05"], ["06_open", "?t=2.52"], ["07_conv1", "?t=2.75"], ["08_pool", "?t=3.2"], ["09_conv2", "?t=3.8"],
                ["10_fc", "?t=5.1"], ["11_answer", "?t=7.5"], ["12_back", "?t=6.35"]];
(async () => {
  fs.mkdirSync(OUT, { recursive: true });
  const b = await launch({ w: W, h: H, flags: ["--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist"] });
  for (const [n, q] of STAGES) { await b.go(U + q, 3500); await b.shot(path.join(OUT, `holo_${n}.png`)); }
  const errs = b.logs.filter(l => /error|exception/.test(l.type));
  await b.close();
  console.log(`${STAGES.length} shots -> ${OUT}; console errors: ${errs.length}`); errs.forEach(e => console.log("  " + e.text));
  process.exit(errs.length ? 1 : 0);
})().catch(e => { console.log("THREW", e.message); process.exit(1); });
