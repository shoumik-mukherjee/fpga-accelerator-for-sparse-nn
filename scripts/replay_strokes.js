// scripts/replay_strokes.js -- replays pen strokes through the dashboard's own pad, pen and 28x28 conversion, in headless Edge.
//   node scripts/replay_strokes.js <strokes.json> <out.bin> [first] [last]     784 bytes per drawing (strokes: whole pad units 0..560)
//   node scripts/replay_strokes.js mouse <strokes.json> [count]                the replay must equal real mouse input, pixel for pixel
// The page is collect.html in trial mode, which loads the unchanged dashboard/js/demo.js. For every drawing the Demo page is opened afresh and
// its own pointerdown / pointermove / pointerup handlers get the points; then its own toPixels() is called. Nothing is drawn by this script.
// Only setPointerCapture of the pad is silenced: it refuses events that do not come from a device, and does not draw anything.
"use strict";
const fs = require("fs"), path = require("path");
const { launch, sleep } = require("./dash_cdp.js");
const PAGE = "file:///" + path.resolve(__dirname, "..", "collect.html").replace(/\\/g, "/") + "?fake=1";
const FRESH = `const app=document.querySelector("#app");const fresh=()=>{GKDEMO.leave();app.innerHTML=GKDEMO.render();GKDEMO.enter();return document.querySelector("#pad")};`;
let finished = false;
process.on("exit", () => { if (!finished) { console.log("FAIL  stopped before the end"); process.exitCode = 1; } });

async function open() {
  const b = await launch({ w: 1500, h: 940, flags: process.env.GPU ? [] : ["--disable-gpu"] });   // the graphics card rounds one value in some drawings differently from run to run
  await b.go(PAGE, 100);
  for (let i = 0; i < 100; i++) { if (await b.eval(`document.readyState==="complete"&&!!window.GKDEMO&&!!document.querySelector("#c-name")`)) break; await sleep(100); }
  await b.eval(FRESH.replace("const app", "window.app").replace("const fresh", "window.fresh") + `
    window.replay=(strokes)=>{const p=fresh();p.setPointerCapture=()=>{};const r=p.getBoundingClientRect();
      const ev=(t,x,y)=>p.dispatchEvent(new PointerEvent(t,{clientX:r.left+x,clientY:r.top+y,pointerId:1,pointerType:"mouse",isPrimary:true,bubbles:true}));
      for(const [xs,ys] of strokes){ev("pointerdown",xs[0],ys[0]);for(let i=1;i<xs.length;i++)ev("pointermove",xs[i],ys[i]);ev("pointerup",xs.at(-1),ys.at(-1));}
      return GKDEMO.toPixels(p)};
    window.many=(list)=>{let s="";for(const d of list){const q=replay(d);if(!q||q.length!==784)throw new Error("no pixels");s+=String.fromCharCode(...q)}return btoa(s)};0`);
  const size = await b.eval(`(r=>[r.width,r.height].join())(fresh().getBoundingClientRect())`);
  if (size !== "560,560") throw new Error("the pad is shown at " + size + ", needs 560,560");
  return b;
}
const shut = (b) => Promise.race([b.close(), sleep(8000)]);

async function run(file, out, first, last) {
  const all = JSON.parse(fs.readFileSync(file, "utf8")).slice(first, last), b = await open(), t0 = Date.now(), buf = [];
  try {
    for (let i = 0; i < all.length; i += 50) buf.push(Buffer.from(await b.eval(`many(${JSON.stringify(all.slice(i, i + 50).map(d => d.strokes))})`), "base64"));
  } finally { await shut(b); }
  const r = Buffer.concat(buf);
  if (r.length !== 784 * all.length) throw new Error("wrong length");
  fs.writeFileSync(out, r); console.log(`${all.length} drawings replayed in ${((Date.now() - t0) / 1000).toFixed(0)} s -> ${path.basename(out)}`);
  finished = true; process.exit(0);
}
async function mouse(file, count) {
  const all = JSON.parse(fs.readFileSync(file, "utf8")), pick = Array.from({ length: count }, (_, i) => all[Math.floor((i + .5) * all.length / count)]);
  const b = await open(); let same = 0;
  try {
    for (const d of pick) {
      const p = JSON.parse(await b.eval(`JSON.stringify(replay(${JSON.stringify(d.strokes)}))`));
      const [x0, y0] = (await b.eval(`(r=>[r.left,r.top].join())(fresh().getBoundingClientRect())`)).split(",").map(Number);
      for (const [xs, ys] of d.strokes) await b.drag(xs.map((x, i) => [x0 + x, y0 + ys[i]]));
      const m = JSON.parse(await b.eval(`JSON.stringify(GKDEMO.toPixels(document.querySelector("#pad")))`));
      const diff = p.map((v, i) => Math.abs(v - m[i]));
      if (Math.max(...diff) === 0) same++; else console.log(`      class ${d.class} id ${d.id}: ${diff.filter(v => v).length} values differ, by up to ${Math.max(...diff)}`);
    }
  } finally { await shut(b); }
  console.log(`${same === count ? "PASS" : "FAIL"}  ${same}/${count} drawings: replayed strokes give the same 784 values as real mouse input`);
  finished = true; process.exit(same === count ? 0 : 1);
}
const a = process.argv.slice(2);
(a[0] === "mouse" ? mouse(a[1], Number(a[2] || 20)) : run(a[0], a[1], Number(a[2] || 0), a[3] ? Number(a[3]) : undefined))
  .catch(e => { console.error("FAIL  " + e.stack); finished = true; process.exit(1); });
