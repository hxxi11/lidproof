import * as THREE from 'three';
import { RoundedBoxGeometry } from 'three/addons/geometries/RoundedBoxGeometry.js';
import { RoomEnvironment } from 'three/addons/environments/RoomEnvironment.js';

const $ = id => document.getElementById(id);
const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x));
const mix = (a, b, t) => a + (b - a) * t;
const ramp = (t, a, b) => clamp((t - a) / (b - a));
const smooth = x => x * x * (3 - 2 * x);
const pop = x => { x = clamp(x); return x === 0 ? 0 : 1 + 2.7 * (x - 1) ** 3 + 1.7 * (x - 1) ** 2; };
const INK = '#16121f';

const renderer = new THREE.WebGLRenderer({ canvas: $('c'), antialias: true, preserveDrawingBuffer: true });
renderer.setSize(1080, 1920, false);
renderer.shadowMap.enabled = true;
renderer.shadowMap.type = THREE.PCFSoftShadowMap;
renderer.toneMapping = THREE.NoToneMapping;
const scene = new THREE.Scene();
scene.environment = new THREE.PMREMGenerator(renderer).fromScene(new RoomEnvironment(), .04).texture;
const camera = new THREE.PerspectiveCamera(39.5, 1080 / 1920, .1, 100);
camera.setViewOffset(1080, 1920, 0, -130, 1080, 1920); // leaves room for text above
const sun = new THREE.DirectionalLight(0xffffff, 2.2);
sun.position.set(-3, 7, 4); sun.castShadow = true;
sun.shadow.mapSize.set(2048, 2048); sun.shadow.radius = 6; sun.shadow.normalBias = .02;
Object.assign(sun.shadow.camera, { left: -4, right: 4, top: 4, bottom: -4 });
scene.add(sun);
const floor = new THREE.Mesh(new THREE.PlaneGeometry(60, 60), new THREE.ShadowMaterial({ opacity: .28 }));
floor.rotation.x = -Math.PI / 2; floor.receiveShadow = true; scene.add(floor);

const mat = (color, o = {}) => new THREE.MeshStandardMaterial({ color, roughness: .55, metalness: 0, ...o });
const box = (w, h, d, r, m) => { const x = new THREE.Mesh(new RoundedBoxGeometry(w, h, d, 5, r), m); x.castShadow = x.receiveShadow = true; return x; };
const put = (parent, m, x, y, z) => { m.position.set(x, y, z); parent.add(m); return m; };

// ---------- laptop ----------
const W = 3.2, D = 2.2;
const laptop = new THREE.Group(); scene.add(laptop);
const metal = mat('#c9ccd6', { roughness: .32, metalness: .55 });
const lidMetal = metal.clone(); lidMetal.transparent = true;
put(laptop, box(W, .14, D, .065, metal), 0, .07, 0);
const keyMat = mat('#24212e', { roughness: .8 });
const keys = [];
for (let r = 0; r < 5; r++) for (let c = 0; c < 13; c++) {
  if (r === 4 && c > 3 && c < 9) { if (c === 6) keys.push(put(laptop, box(1.02, .05, .17, .02, keyMat), 0, .15, .18)); continue; }
  keys.push(put(laptop, box(.18, .05, .17, .02, keyMat), (c - 6) * .212, .15, -.66 + r * .21));
}
put(laptop, box(1.05, .012, .62, .005, mat('#b3b7c4', { roughness: .4, metalness: .4 })), 0, .143, .68);
const hinge = new THREE.Group(); hinge.position.set(0, .15, -D / 2 + .03); laptop.add(hinge);
const lidShell = put(hinge, box(W, .08, D, .038, lidMetal), 0, .045, D / 2);
const screenCanvas = Object.assign(document.createElement('canvas'), { width: 1200, height: 800 });
const s2 = screenCanvas.getContext('2d');
const screenTex = new THREE.CanvasTexture(screenCanvas); screenTex.colorSpace = THREE.SRGBColorSpace; screenTex.anisotropy = 8;
const screenMat = new THREE.MeshBasicMaterial({ map: screenTex, transparent: true });
const screenMesh = new THREE.Mesh(new THREE.PlaneGeometry(W - .16, D - .16), screenMat);
screenMesh.rotation.x = Math.PI / 2; screenMesh.position.set(0, .003, D / 2); hinge.add(screenMesh);
const lid = open => { hinge.rotation.x = -open * 1.92; };

const CODE = ['● Reading src/billing/invoice.ts', '  const total = lines.reduce(sum)', '● Edit src/billing/tax.ts', '  + export function taxFor(region) {',
  '  +   return RATES[region] ?? 0', '  + }', '● Running npm test', '  ✓ invoice totals (12 ms)', '  ✓ tax by region (8 ms)', '● Edit src/billing/index.ts', '  - import legacy from "./old"', '  + import { taxFor } from "./tax"'];
function drawScreen(t, files, state) {
  s2.fillStyle = state === 'off' ? '#08070c' : '#14111d'; s2.fillRect(0, 0, 1200, 800);
  screenTex.needsUpdate = true;
  if (state === 'off') return;
  s2.font = '700 40px "JetBrains Mono"'; s2.textBaseline = 'top';
  const n = Math.floor(t * 9), first = Math.max(0, n - 9);
  for (let i = first; i <= n; i++) {
    let line = CODE[i % CODE.length];
    if (i === n) line = line.slice(0, Math.floor((t * 9 % 1) * line.length));
    s2.fillStyle = line.startsWith('●') ? '#4ff0df' : line.includes('+') ? '#a5f28a' : line.includes('✓') ? '#a5f28a' : line.includes('  -') ? '#ff8f7d' : '#d9d4ea';
    s2.fillText(line, 50, 36 + (i - first) * 56);
  }
  s2.fillStyle = '#322c45'; s2.fillRect(0, 640, 1200, 160);
  s2.fillStyle = '#fff'; s2.fillText(`Refactoring ${files}/56 files`, 50, 662);
  s2.fillStyle = '#574e73'; s2.fillRect(50, 734, 1100, 28);
  s2.fillStyle = state === 'stuck' ? '#ff5a43' : '#4ff0df'; s2.fillRect(50, 734, 1100 * files / 56, 28);
  if (state === 'stuck') {
    s2.fillStyle = '#ff5a43'; s2.fillRect(130, 230, 940, 230);
    s2.fillStyle = '#fff'; s2.font = '400 96px "Archivo Black"'; s2.textAlign = 'center';
    s2.fillText('ASLEEP', 600, 262); s2.font = '700 44px "JetBrains Mono"'; s2.fillText('session stopped at 73%', 600, 380); s2.textAlign = 'left';
  }
}

// ---------- the agent ----------
function makeBot(ghost) {
  const g = new THREE.Group(), o = ghost ? { transparent: true, opacity: .82, roughness: .9 } : {};
  const skin = mat(ghost ? '#ffffff' : '#12c9bb', o), dark = mat(INK, { roughness: .25, ...(ghost ? { transparent: true } : {}) });
  const body = put(g, box(.72, .62, .5, .17, skin), 0, .47, 0);
  const face = put(g, box(.56, .34, .06, .028, dark), 0, .5, .24);
  const eyeMat = new THREE.MeshBasicMaterial({ color: '#ffffff' });
  const eyes = [-.13, .13].map(x => put(g, new THREE.Mesh(new THREE.CapsuleGeometry(.036, .07, 6, 16), eyeMat), x, .51, .275));
  const crosses = [-.13, .13].map(x => { const c = new THREE.Group(); for (const a of [.78, -.78]) { const b = new THREE.Mesh(new RoundedBoxGeometry(.035, .16, .02, 2, .008), eyeMat); b.rotation.z = a; c.add(b); } return put(g, c, x, .51, .28); });
  const arms = [-1, 1].map(s => { const p = new THREE.Group(); put(p, box(.13, .13, .36, .06, skin), 0, 0, .14); return put(g, p, s * .42, .4, .04); });
  const legs = ghost ? [] : [-.17, .17].map(x => put(g, box(.15, .2, .17, .06, skin), x, .1, 0));
  const stalk = put(g, new THREE.Mesh(new THREE.CylinderGeometry(.018, .018, .16), dark), 0, .85, 0);
  const bulbMat = new THREE.MeshBasicMaterial({ color: ghost ? '#ffffff' : '#ffd23c' });
  const bulb = put(g, new THREE.Mesh(new THREE.SphereGeometry(.062, 20, 16), bulbMat), 0, .95, 0);
  const extra = new THREE.Group(); g.add(extra);
  if (ghost) {
    const halo = put(extra, new THREE.Mesh(new THREE.TorusGeometry(.24, .035, 12, 40), new THREE.MeshBasicMaterial({ color: '#ffd23c' })), 0, 1.12, 0); halo.rotation.x = 1.35;
    [-.24, 0, .24].forEach(x => put(g, new THREE.Mesh(new THREE.SphereGeometry(.13, 18, 14), skin), x, .19, 0));
  } else {
    const cap = put(extra, new THREE.Mesh(new THREE.ConeGeometry(.3, .55, 28), mat('#2b2a8c')), .06, .99, 0); cap.rotation.z = -.35;
    const band = put(extra, new THREE.Mesh(new THREE.TorusGeometry(.27, .065, 12, 32), mat('#ffd23c')), 0, .79, 0); band.rotation.x = Math.PI / 2;
    put(extra, new THREE.Mesh(new THREE.SphereGeometry(.09, 16, 12), mat('#ffd23c')), .17, 1.26, 0);
  }
  g.traverse(m => { if (m.isMesh && ghost) m.castShadow = false; });
  scene.add(g);
  return { g, body, face, eyes, crosses, arms, legs, stalk, bulb, extra,
    pose({ t = 0, typing = 0, asleep = 0, dead = false, wave = 0, blink = true }) {
      const shut = blink && t % 2.3 < .1 ? .15 : 1;
      eyes.forEach(e => { e.visible = !dead; e.scale.y = asleep ? .18 : shut; });
      crosses.forEach(c => c.visible = dead);
      arms.forEach((a, i) => { a.rotation.x = typing * .35 * Math.sin(t * 34 + i * 2.6) + .15; a.rotation.z = 0; });
      if (wave) { arms[1].rotation.x = -1.7 - .1 * wave; arms[1].rotation.z = .5 * Math.sin(t * 13); }
      if (!ghost) { extra.visible = !!asleep; stalk.visible = bulb.visible = !asleep; }
      g.scale.set(1, 1 + .025 * Math.sin(t * (asleep ? 3 : 17)) * (typing || asleep ? 1 : .4), 1);
    } };
}
const bot = makeBot(false), ghost = makeBot(true);

// ---------- props ----------
const pizza = new THREE.Group(); scene.add(pizza);
{ const cyl = (r, h, c, y) => { const m = put(pizza, new THREE.Mesh(new THREE.CylinderGeometry(r, r, h, 48), mat(c)), 0, y, 0); m.castShadow = true; return m; };
  cyl(.92, .1, '#d98a3d', .05); cyl(.8, .11, '#ffd257', .062);
  [[0, 0], [.45, .15], [-.4, .3], [.1, -.5], [-.45, -.25], [.2, .52], [.5, -.35]].forEach(([x, z]) => put(pizza, new THREE.Mesh(new THREE.CylinderGeometry(.14, .14, .03, 24), mat('#d8351f')), x, .128, z)); }
const hands = [-1, 1].map(s => { const h = new THREE.Group(), skin = mat('#8a4f33');
  put(h, box(.5, .24, .62, .11, skin), s * .12, -.1, 0); put(h, box(.2, .18, .4, .085, skin), -s * .12, .2, .05);
  const sleeve = put(h, box(.52, .5, 2.4, .2, mat('#3b46f1')), s * .3, -.24, 1.4); sleeve.rotation.y = s * .16; scene.add(h); return h; });
const stripes = new THREE.Group(); scene.add(stripes);
for (let i = 0; i < 14; i++) { const m = new THREE.Mesh(new THREE.PlaneGeometry(9, .5), new THREE.MeshBasicMaterial({ color: '#ff86bd' })); m.rotation.x = -Math.PI / 2; m.position.set(0, -1.2, -i * 1.6); stripes.add(m); }
const battery = new THREE.Group(); scene.add(battery);
put(battery, box(1.3, .7, .4, .14, mat('#ffffff')), 0, 0, 0); put(battery, box(.14, .3, .24, .05, mat('#ffffff')), .72, 0, 0);
put(battery, box(1.1, .5, .1, .05, mat(INK)), 0, 0, .18); put(battery, box(.24, .4, .1, .04, new THREE.MeshBasicMaterial({ color: '#ff4b33' })), -.4, 0, .21);
const thermo = new THREE.Group(); scene.add(thermo);
put(thermo, box(.36, 1.3, .3, .15, mat('#ffffff')), 0, .25, 0); put(thermo, new THREE.Mesh(new THREE.SphereGeometry(.34, 28, 20), mat('#ffffff')), 0, -.45, 0);
put(thermo, box(.15, 1.05, .1, .05, new THREE.MeshBasicMaterial({ color: '#ff4b33' })), 0, .22, .13); put(thermo, new THREE.Mesh(new THREE.SphereGeometry(.24, 28, 20), new THREE.MeshBasicMaterial({ color: '#ff4b33' })), 0, -.45, .15);
const zTex = (() => { const c = Object.assign(document.createElement('canvas'), { width: 128, height: 128 }); return { c, tex: new THREE.CanvasTexture(c) }; })();
const zs = [0, 1, 2].map(() => { const s = new THREE.Sprite(new THREE.SpriteMaterial({ map: zTex.tex, transparent: true, depthTest: false })); scene.add(s); return s; });
const bits = Array.from({ length: 46 }, (_, i) => { const m = new THREE.Mesh(new RoundedBoxGeometry(.09, .09, .09, 2, .02), new THREE.MeshBasicMaterial({ color: ['#4ff0df', '#ffd23c', '#ffffff'][i % 3] })); scene.add(m); return m; });
const glow = new THREE.PointLight('#4ff0df', 0, 8); scene.add(glow);

// ---------- captions ----------
let TL, chunks = [];
function setTimeline(tl) {
  TL = Object.fromEntries(tl.lines.map(l => [l.id, l])); TL.duration = tl.duration; chunks = [];
  for (const l of tl.lines) {
    let words = l.words;
    if (!words) { const p = l.text.split(' '), len = p.map(w => w.length + 2 + (/[.?,]$/.test(w) ? 4 : 0)), sum = len.reduce((a, b) => a + b); let t = l.start; words = p.map((w, i) => { const s = t; t += (l.end - l.start) * len[i] / sum; return { w, s, e: t }; }); }
    l.words = words; let cur = [];
    const flush = () => { if (cur.length) chunks.push({ id: l.id, words: cur }); cur = []; };
    for (const w of words) { if ([...cur, w].map(x => x.w).join(' ').length > 14) flush(); cur.push(w); if (/[.?,]$/.test(w.w)) flush(); }
    flush();
  }
  chunks.forEach((c, i) => { c.s = c.words[0].s; const next = chunks[i + 1]; c.e = Math.min(c.words.at(-1).e + .35, next ? next.words[0].s : 1e9); });
}
/** Start time of the nth word matching a prefix in a line. */
const at = (id, prefix, n = 0) => TL[id].words.filter(w => w.w.toLowerCase().startsWith(prefix))[n].s;
function cues() {
  return { slam: .42, pain: TL.pain.start - .25, sleep: at('pain', 'mac') - .1, pizza: TL.pizza.start - .22, pz: at('pizza', 'pizza'), fix: TL.fix.start - .22, shut: at('fix', 'lid', 1),
    safe: TL.safe.start - .22, done: at('safe', 'done'), nap: at('safe', 'goes'), low: at('safe', 'battery'), hot: at('safe', 'hot'), cta: TL.cta.start - .22, final: TL.duration - .42, end: TL.duration };
}
function captions(t) {
  const c = chunks.find(c => t >= c.s && t < c.e), el = $('cap');
  if (!c || c.id === 'hook') { el.innerHTML = ''; return; }
  el.innerHTML = c.words.map(w => `<span style="color:${t >= w.s && t < w.e + .02 ? '#ffd23c' : '#fff'}">${w.w}</span>`).join(' ');
  el.style.transform = `scale(${mix(.82, 1, pop((t - c.s) / .16))})`;
}
const show = (el, k, extra = '') => { el.style.visibility = k > 0 ? 'visible' : 'hidden'; el.style.transform = `scale(${k}) ${extra}`; };

// ---------- per-frame ----------
const bg = c => { scene.background = new THREE.Color(c); document.body.style.background = c; };
function cam(px, py, pz, lx, ly, lz, shake = 0, t = 0) {
  camera.position.set(px + shake * Math.sin(t * 97), py + shake * Math.cos(t * 83), pz);
  camera.up.set(0, 1, 0); camera.lookAt(lx, ly, lz);
}
function draw(t) {
  const c = cues();
  [ghost.g, pizza, stripes, battery, thermo, ...hands, ...zs, ...bits].forEach(o => o.visible = false);
  bot.g.visible = true; bot.g.position.set(0, .16, .42); bot.g.rotation.set(0, 0, 0);
  laptop.position.set(0, 0, 0); laptop.rotation.set(0, 0, 0); laptop.scale.setScalar(1);
  lidMetal.opacity = 1; lidMetal.depthWrite = true; screenMesh.visible = true; glow.intensity = 0; floor.visible = true; sun.intensity = 2.2; scene.environmentIntensity = .75;
  $('head').innerHTML = ''; show($('pill'), 0); show($('count'), 0); show($('name'), 0); show($('sub'), 0);
  document.body.style.filter = '';

  if (t < c.pain) {                                     // 1. slam
    bg('#ff4b33');
    const close = ramp(t, .1, c.slam) ** 2.4, hit = t - c.slam, shake = hit > 0 ? .16 * Math.exp(-hit * 7) : 0;
    lid(hit > 0 ? .035 * Math.abs(Math.sin(hit * 22)) * Math.exp(-hit * 9) : 1 - close);
    drawScreen(t + 12, 41, 'on');
    const push = smooth(ramp(t, 0, c.pain));
    cam(mix(.5, -.5, push), mix(3.5, 2.7, push), mix(9.8, 8.4, push), 0, .72, 0, shake, t);
    if (close > .62) bot.g.visible = false; else { bot.pose({ t, typing: 1 }); bot.g.scale.y *= 1 - close * .7; }
    const up = ramp(t, c.slam + .16, c.pain + .2);
    if (up > 0) { ghost.g.visible = true; ghost.pose({ t, dead: true, wave: 0 }); const k = pop(up * 3); ghost.g.scale.multiplyScalar(k * 1.35); ghost.g.position.set(.14 * Math.sin(t * 4.2), .15 + up * .75, .5); ghost.g.rotation.z = .13 * Math.sin(t * 3.4); }
    const words = TL.hook.words.map(w => w.w), hot = i => t >= TL.hook.words[i].s && t < TL.hook.words[i].e;
    $('head').innerHTML = '<div style="font-size:110px">' + words.map((w, i) => `<span style="color:${i === 0 ? '#ffd23c' : '#fff'};display:inline-block;transform:scale(${hot(i) ? 1.07 : 1})">${w}</span>`).join(' ') + '</div>';
  } else if (t < c.pizza) {                             // 2. stuck at 73%
    const asleep = t > c.sleep; bg(asleep ? '#2a2338' : '#ff8a5c');
    const p = smooth(ramp(t, c.pain, c.pizza)); lid(1);
    const files = Math.floor(mix(3, 41, ramp(t, c.pain, c.sleep - .15)));
    drawScreen(t * 1.3, files, asleep ? 'stuck' : 'on');
    if (asleep) { sun.intensity = .9; scene.environmentIntensity = .4; }
    const hit = t - c.sleep, min = mix(0, 40, smooth(ramp(t, c.pain, c.sleep - .15)) ** .7), mm = String(Math.floor(min)).padStart(2, '0'), ss = String(Math.floor(min * 60 % 60)).padStart(2, '0');
    show($('count'), pop(ramp(t, c.pain + .05, c.pain + .3)), 'translateY(-140px)'); $('count').innerHTML = asleep ? '<span style="color:#ff5a43">40:00</span><small>nothing is running</small>' : `${mm}:${ss}<small>agent working</small>`;
    cam(mix(-.9, .35, p), mix(2.6, 2.2, p), mix(7.9, 7.0, p), 0, .98, -.3, hit > 0 ? .1 * Math.exp(-hit * 8) : 0, t);
    bot.g.position.set(-.75, .16, .62); bot.g.rotation.y = .3; bot.g.scale.setScalar(1);
    bot.pose({ t, typing: asleep ? 0 : 1, dead: asleep }); bot.g.rotation.z = asleep ? 1.35 * pop(ramp(hit, 0, .25)) : 0; if (asleep) bot.g.position.set(-.3, .34, .7);
  } else if (t < c.fix) {                               // 3. the pizza walk
    bg('#ff9ecb'); floor.visible = false; stripes.visible = true; stripes.position.z = (t * 3.4) % 1.6 + 6;
    const step = t * 8.4, y = .12 * Math.abs(Math.sin(step / 1)), p = ramp(t, c.pizza, c.fix), isPizza = t > c.pz - .05;
    laptop.position.set(.06 * Math.sin(step), y, 0); laptop.rotation.set(.1, .05 * Math.sin(step), .045 * Math.sin(step));
    $('head').innerHTML = `<div style="font-size:100px;letter-spacing:-4px;color:#16121f;transform:scale(${pop(ramp(t, c.pizza + .1, c.pizza + .35))})">The current<br>solution</div>`;
    const pk = pop(ramp(t, c.pz - .05, c.pz + .22));
    lid(isPizza ? mix(.24, .8, pk) : .24 + .03 * Math.sin(step * 2)); drawScreen(t, 41, 'on');
    hands.forEach((h, i) => { h.visible = true; h.position.set((i ? 1 : -1) * 1.72 + laptop.position.x, y + .03, .55); });
    bot.g.visible = !isPizza; bot.pose({ t: t + .4 }); bot.g.scale.set(1, .55, 1); bot.g.position.set(laptop.position.x, y + .05, .68);
    if (isPizza) { pizza.visible = true; pizza.position.set(laptop.position.x, y + .19, .05); pizza.scale.setScalar(pk * 1.02); pizza.rotation.y = t * 1.2; }
    cam(mix(-1.3, .9, smooth(p)), mix(2.5, 3.6, pk), mix(9.4, 8.6, p), 0, .45, 0);
  } else if (t < c.safe) {                              // 4. lid shut, still working
    bg('#1b1550'); const hit = t - c.shut, closed = hit > 0;
    const close = ramp(t, c.shut - .32, c.shut) ** 2;
    lid(1 - close); drawScreen(t, 41, 'on');
    const top = smooth(ramp(t, c.shut + .1, c.shut + .75));
    cam(mix(.5, 0, top), mix(3.1, 9.6, top), mix(8.6, 1.4, top), 0, mix(.75, 0, top), mix(0, -.02, top), closed ? .13 * Math.exp(-hit * 7) : 0, t);
    lidMetal.opacity = mix(1, .1, top); lidMetal.depthWrite = top === 0; if (top > 0) screenMesh.visible = false;
    bot.pose({ t, typing: 1 });
    if (close > .6 && top < .45) bot.g.visible = false;
    if (top > 0) { bot.g.rotation.x = -Math.PI / 2; bot.g.scale.set(1.15, 1.15, .3); bot.g.position.set(0, .2, .62); glow.intensity = 4 * top; glow.position.set(0, 1.2, .2); sun.intensity = mix(2.2, 1, top); scene.environmentIntensity = mix(.75, .55, top); }
    show($('pill'), pop(ramp(t, c.fix + .2, c.fix + .5))); $('pill').querySelector('span').textContent = 'Staying awake: claude working';
    const files = Math.round(mix(41, 55, ramp(t, c.shut + .3, c.safe)));
    show($('count'), closed ? pop(ramp(hit, .25, .5)) : 0); $('count').innerHTML = `${files}/56<small>files, lid closed</small>`;
    if (closed) bits.forEach((b, i) => { const life = (hit * .75 + i * .137) % 1, a = i * 2.399, r = 1.6 + life * 1.9; if (hit * .75 + i * .137 < 1 && i % 3) return; b.position.set(Math.cos(a) * r, .3 + life * .5, Math.sin(a) * r * .8); b.visible = !(b.position.z < -1.1 && Math.abs(b.position.x) < 1.5); b.scale.setScalar(1.5 * Math.sin(life * Math.PI)); b.rotation.set(t * 3 + i, t * 2, 0); });
  } else if (t < c.cta) {                               // 5. done, sleep, safety
    const night = smooth(ramp(t, c.nap - .1, c.nap + .3)); scene.background = new THREE.Color('#1b1550').lerp(new THREE.Color('#8f7bff'), night);
    lid(0); lidMetal.opacity = .1; lidMetal.depthWrite = false; screenMesh.visible = false;
    cam(0, 9.6, 1.4, 0, 0, -.02);
    const nap = t > c.nap; bot.pose({ t, asleep: nap ? 1 : 0, wave: !nap && t > c.done ? 1 : 0, typing: t < c.done ? 1 : 0 });
    bot.g.rotation.set(-Math.PI / 2, 0, 0); bot.g.scale.set(1.15, 1.15, .3); bot.g.position.set(0, .2, .62); if (nap) { bot.g.rotation.set(-Math.PI / 2, .0, .0); bot.g.rotateZ(.22 * pop(ramp(t, c.nap, c.nap + .3))); }
    glow.position.set(0, 1.2, .2); sun.intensity = 1; scene.environmentIntensity = .55; glow.intensity = 4 * (1 - night);
    if (nap) zs.forEach((z, i) => { const life = ((t - c.nap) * .55 + i / 3) % 1; z.visible = t < c.low - .1 && (t - c.nap) * .55 + i / 3 > i / 3; z.position.set(.55 + life * .8 + .1 * Math.sin(life * 9), 1, -.5 - life * 1.5); z.scale.setScalar(.25 + life * .5); z.material.opacity = Math.sin(life * Math.PI); });
    show($('count'), t < c.low - .1 ? pop(ramp(t, c.safe - .5, c.safe - .2)) : 0); $('count').innerHTML = t < c.done ? '55/56<small>files, lid closed</small>' : '56/56<small>done. good night.</small>';
    const item = (o, from, to, x) => { if (t < from) return; o.visible = true; const k = pop(ramp(t, from, from + .25)); o.scale.setScalar(k * .95); o.position.set(x, .5, -2.25); o.rotation.set(-1.25, 0, .09 * Math.sin((t - from) * 20) * Math.exp(-(t - from) * 3)); };
    item(battery, c.low, 0, -.78); item(thermo, c.hot, 0, .88);
  } else {                                              // 6. call to action, loops into scene 1
    bg('#ffc62e'); const p = ramp(t, c.cta, c.end);
    if (t > c.final) { bg('#ff4b33'); }
    lid(pop(ramp(t, c.cta, c.cta + .3))); drawScreen(t + 3 - c.end + 9, t < c.final ? 56 : 41, 'on');
    const q = smooth(ramp(t, c.final - .5, c.end)); cam(mix(-.9, .5, q), mix(2.9, 3.5, q), mix(9.4, 9.8, q), 0, .72, 0);
    bot.pose({ t, wave: t < c.final - .3 ? 1 : 0, typing: t >= c.final - .3 ? 1 : 0 }); bot.g.position.y += .22 * Math.abs(Math.sin(t * 7)) * (1 - q);
    const n = t < c.final ? pop(ramp(t, c.cta + .1, c.cta + .35)) : 0; show($('name'), n); show($('sub'), t < c.final ? pop(ramp(t, c.cta + .45, c.cta + .7)) : 0);
  }
  captions(t);
  camera.updateMatrixWorld(); renderer.render(scene, camera);
}
/** App icon: the agent peeking out of a nearly shut laptop. */
function icon() {
  draw(cues().pizza + .1); scene.background = null; renderer.setClearColor(0, 0); document.body.style.background = 'transparent';
  stripes.visible = false; hands.forEach(h => h.visible = false); $('cap').innerHTML = ''; lid(.36); laptop.rotation.set(0, 0, 0); laptop.position.set(0, 0, 0);
  bot.pose({ t: 1 }); bot.g.scale.set(1.35, .95, 1.2); bot.g.position.set(0, .15, .6); drawScreen(4, 41, 'off');
  camera.clearViewOffset(); camera.aspect = 1; camera.updateProjectionMatrix(); renderer.setSize(824, 824, false); camera.position.set(0, 2.1, 6.6); camera.lookAt(0, .5, 0); renderer.render(scene, camera);
  document.body.innerHTML = ''; const d = document.createElement('div'); d.style.cssText = 'position:absolute;left:100px;top:100px;width:824px;height:824px;border-radius:185px;overflow:hidden;background:#ff4b33';
  renderer.domElement.style.cssText = 'position:absolute;left:0;top:0'; d.append(renderer.domElement); document.body.append(d);
}
window.ready = document.fonts.load('80px "Archivo Black"').then(() => document.fonts.load('700 40px "JetBrains Mono"')).then(() => {
  const x = zTex.c.getContext('2d'); x.font = '110px "Archivo Black"'; x.fillStyle = '#fff'; x.textAlign = 'center'; x.fillText('Z', 64, 104); zTex.tex.needsUpdate = true; });
Object.assign(window, { setTimeline, cues, draw, icon });
