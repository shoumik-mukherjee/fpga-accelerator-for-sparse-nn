// Dashboard page pass in headless Edge: every page / tab / step at one size; screenshots + layout checks + console errors.
// Usage (PowerShell): $env:W=1280; $env:H=800; node scripts/dash_pages.js   ($env:RED=1 for reduced motion, $env:DIR for the shot folder,
//   $env:SLOW=2 doubles every wait on a busy machine)
// Prints {"tag", "problems": []}; exit code 1 if any problem.
const { launch } = require("./dash_cdp.js");
const path = require("path");
const U = "file:///" + path.resolve(__dirname, "..", "dashboard", "index.html").replace(/\\/g, "/");
const FL = ["--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist"];
const W = Number(process.env.W || 1280), H = Number(process.env.H || 800), RED = !!process.env.RED, TAG = process.env.TAG || `${W}x${H}${RED ? "r" : ""}`;
const DIR = process.env.DIR || path.resolve(__dirname, "..", "build", "dash_pages");
const fs = require("fs"); fs.mkdirSync(DIR, { recursive: true });
const problems = [];
// layout checks: horizontal overflow, elements wider than the viewport, text clipped by its box, content under the top bar
const CHECK = `(() => { const out = [], vw = innerWidth;
  if (document.documentElement.scrollWidth > vw + 1) out.push('page scrolls sideways: ' + document.documentElement.scrollWidth + ' > ' + vw);
  const bad = document.querySelector('main').innerText.match(/.{0,30}(\\bNaN\\b|undefined).{0,30}/); if (bad) out.push('bad value on the page: ' + bad[0]);
  // the board is the EDGE Artix 7; "Basys" only in a sentence about the measured results of Phase 3
  document.querySelector('main').innerText.split(/[.\\n]/).filter(x => /basys/i.test(x) && !/Phase 3/.test(x)).forEach(x => out.push('old board name: ' + x.trim().slice(0, 80)));
  const bar = document.querySelector('#bar').getBoundingClientRect();
  for (const e of document.querySelectorAll('main *')) {
    const cs = getComputedStyle(e); if (cs.visibility === 'hidden' || cs.display === 'none' || +cs.opacity === 0) continue;
    const r = e.getBoundingClientRect(); if (!r.width || !r.height) continue;
    if (e.closest('.holo, .fabric, .pp-stage, svg, canvas, .tview:not([open]), .sweep')) continue;
    let clip = false; for (let a = e.parentElement; a && a !== document.body; a = a.parentElement) { const o = getComputedStyle(a).overflowX; if (o === 'auto' || o === 'scroll' || o === 'hidden') { clip = true; break; } }
    if (r.right > vw + 2 && !clip) out.push('beyond right edge: ' + (e.id || e.className || e.tagName) + ' ' + Math.round(r.right));
    if ((cs.overflow === 'hidden' || cs.overflowX === 'hidden' || cs.textOverflow === 'ellipsis') && e.scrollWidth > e.clientWidth + 2 && e.children.length === 0 && e.textContent.trim())
      out.push('text clipped: ' + (e.id || e.className || e.tagName) + ' "' + e.textContent.trim().slice(0, 40) + '"');
  }
  return out.slice(0, 8); })()`;
async function check(b, name) { const p = await b.eval(CHECK); p.forEach(x => problems.push(`${TAG} ${name}: ${x}`)); }
(async () => {
  const b = await launch({ w: W, h: H, flags: FL });
  // $env:SLOW=<factor> stretches every wait (busy machine: page transitions slower than the default waits)
  const SLOW = Number(process.env.SLOW || 1);
  if (SLOW !== 1) { const s0 = b.sleep, g0 = b.go; b.sleep = (ms) => s0(ms * SLOW); b.go = (u, w = 500) => g0(u, w * SLOW); }
  if (RED) await b.send("Emulation.setEmulatedMedia", { features: [{ name: "prefers-reduced-motion", value: "reduce" }] });
  const shot = async (n) => b.shot(`${DIR}/${TAG}_${n}.png`);
  // welcome
  await b.go(U + "#/welcome", 4500); await check(b, "welcome"); await shot("01_welcome");
  // nav links
  for (const p of ["guide", "demo", "hardware", "how", "pipeline", "welcome"]) {
    await b.eval(`document.querySelector('.tabs a[data-page="${p}"]').click()`); await b.sleep(1200);
    const h = await b.eval(`location.hash + '|' + (document.querySelector('.tabs [aria-current=page]')||{}).dataset.page`);
    if (h !== `#/${p}|${p}`) problems.push(`${TAG} nav ${p}: got ${h}`);
  }
  await b.eval(`document.querySelector('#w-begin').click()`); await b.sleep(1500);
  if (!(await b.eval(`location.hash`)).includes("guide")) problems.push(`${TAG} Begin the demo did not open the guide`);
  // guide 5 steps
  for (let i = 0; i < 5; i++) { await b.sleep(1300); await check(b, "guide " + (i + 1)); await shot(`02_guide_${i + 1}`); if (i < 4) await b.eval(`document.querySelector('#g-next').click()`); }
  await b.eval(`document.querySelector('#g-back').click()`); await b.sleep(900);
  await b.eval(`document.querySelector('#g-next').click()`); await b.sleep(900);
  await b.eval(`document.querySelector('#g-next').click()`); await b.sleep(1500);
  if (!(await b.eval(`location.hash`)).includes("demo")) problems.push(`${TAG} Start drawing did not open the demo`);
  // demo (simulation)
  await b.sleep(800); await check(b, "demo"); await shot("03_demo");
  const R = JSON.parse(await b.eval(`JSON.stringify(document.querySelector('#pad').getBoundingClientRect())`));
  const P = (x, y) => [R.left + x * R.width, R.top + y * R.height];
  await b.drag([P(.27, .22), P(.5, .22), P(.75, .22), P(.62, .5), P(.5, .8)]); await b.drag([P(.38, .5), P(.7, .5)]);
  await b.eval(`document.querySelector('#d-clear').click()`); await b.sleep(500);
  await b.drag([P(.27, .22), P(.5, .22), P(.75, .22), P(.62, .5), P(.5, .8)]); await b.drag([P(.38, .5), P(.7, .5)]);
  await b.eval(`document.querySelector('#d-ok').click()`); await b.sleep(RED ? 1500 : 6500);
  await check(b, "demo reveal"); await shot("04_demo_reveal");
  await b.eval(`scrollTo(0, 99999)`); await b.sleep(400); await shot("04_demo_reveal_bottom"); await b.eval(`scrollTo(0,0)`);
  await b.eval(`document.querySelector('#rv-power').click()`); await b.sleep(2000);
  if (!(await b.eval(`location.hash`)).includes("hardware")) problems.push(`${TAG} View hardware numbers did not open Hardware`);
  // hardware tabs + tables + drawer
  for (const k of ["cnn", "area", "timing", "accuracy"]) {
    await b.eval(`document.querySelector('#t-${k}').click()`); await b.sleep(2000);
    await b.eval(`document.querySelectorAll('details.tview').forEach(d => d.open = true)`); await b.sleep(300);
    await check(b, "hardware " + k); await shot(`05_hw_${k}`);
    await b.eval(`scrollTo(0, 700)`); await b.sleep(300); await shot(`05_hw_${k}_b`);
    await b.eval(`scrollTo(0, 99999)`); await b.sleep(300); await shot(`05_hw_${k}_c`); await b.eval(`scrollTo(0,0)`);
  }
  await b.eval(`document.querySelector('#hw-viv').click()`); await b.sleep(900); await shot("05_hw_vivado"); await b.key("Escape"); await b.sleep(500);
  // how it works
  await b.eval(`location.hash = '#/how'`); await b.sleep(1800); await shot("06_how_top");
  for (const k of ["input", "matrix", "prune", "skip", "race", "energy"]) {
    await b.eval(`document.querySelector('.ch[data-k="${k}"]').scrollIntoView({block:"center"})`); await b.sleep(RED ? 600 : 3000);
    await check(b, "how " + k); await shot(`06_how_${k}`);
  }
  await b.eval(`scrollTo(0, 99999)`); await b.sleep(800); await shot("06_how_end");
  // pipeline: play, speeds, all 8 stages via the timeline, step, restart
  await b.eval(`location.hash = '#/pipeline'`); await b.sleep(2500); await check(b, "pipeline"); await shot("07_pipe_0");
  await b.eval(`document.querySelector('#pp-play').click()`); await b.sleep(2500);
  for (const sp of await b.eval(`[...document.querySelectorAll('button[data-s]')].map(x => x.dataset.s)`)) { await b.eval(`document.querySelector('button[data-s="${sp}"]').click()`); await b.sleep(400); }
  await b.eval(`document.querySelector('button[data-s="1"]') && document.querySelector('button[data-s="1"]').click()`);
  const n = await b.eval(`document.querySelectorAll('button[data-i]').length`);
  for (let i = 0; i < n; i++) { await b.eval(`document.querySelector('button[data-i="${i}"]').click()`); await b.sleep(2200); await check(b, "pipeline stage " + (i + 1)); await shot(`07_pipe_stage${i + 1}`); }
  await b.eval(`document.querySelector('#pp-step').click()`); await b.sleep(800);
  await b.eval(`document.querySelector('#pp-restart').click()`); await b.sleep(1200); await shot("07_pipe_restart");
  if (n !== 8) problems.push(`${TAG} pipeline has ${n} stages, expected 8`);
  const errs = b.logs.filter(l => /error|exception/.test(l.type));
  errs.forEach(e => problems.push(`${TAG} console: ${e.text}`));
  await b.close();
  console.log(JSON.stringify({ tag: TAG, problems }, null, 1)); process.exit(problems.length ? 1 : 0);
})().catch(e => { console.log("THREW", TAG, e.message); process.exit(1); });
