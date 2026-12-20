// Prepares the menu and HUD images for Roblox from the cut art (art/game/ui) and the track map:
//   node tools/ui_images.mjs            (writes tools/out/ui/*.png and its uploads.json)
// Then upload them and write src/ReplicatedStorage/TurboTides/UiImages.luau with their ids:
//   node tools/texture_upload.mjs tools/out/ui tools/out/ui_images.json && node tools/ui_images.mjs --module
// - every image gets its edge colors spread into its transparent pixels, so nothing dark shows at the edges
// - the speedometer's needle is turned to point straight up, with its hub at the middle of the picture
// - the minimap is the track map, calmed down, with the real road drawn over it from CoralCoast.luau
import fs from 'node:fs'; import path from 'node:path'; import { fileURLToPath } from 'node:url';
import { readPNG, writePNG } from './png.mjs';
const here = (p) => fileURLToPath(new URL(p, import.meta.url));
const OUT = here('./out/ui/'), IDS = here('./out/ui_images.json'), UI = here('../art/game/ui/');
const PLAIN = ['button_yellow', 'button_turquoise', 'panel', 'speedometer_dial', 'start_lights', 'medal_gold', 'medal_silver', 'medal_bronze', 'icon_checkered_flag', 'icon_stopwatch', 'icon_lap', 'vehicle_bubble', 'vehicle_riptide', 'vehicle_breaker', 'vehicle_swell', 'vehicle_dune_hopper', 'vehicle_sandcastle', 'vehicle_big_wave'];
const camel = (s) => s.split('_').map((w) => w[0].toUpperCase() + w.slice(1)).join('');

if (process.argv.includes('--module')) {
  const ids = JSON.parse(fs.readFileSync(IDS)), names = Object.keys(ids).sort();
  const size = Object.fromEntries(names.map((n) => { const f = path.join(OUT, n + '.png'); return [n, fs.existsSync(f) ? readPNG(f) : null]; }));
  const lines = names.map((n) => `\t${n} = { id = "${ids[n]}", size = Vector2.new(${size[n].w}, ${size[n].h}) },`);
  fs.writeFileSync(here('../src/ReplicatedStorage/TurboTides/UiImages.luau'), `-- Turbo Tides: the menu and HUD pictures, made from the Astra art by tools/ui_images.mjs, which also\n-- writes this file. size: pixels, for their proportions.\nreturn {\n${lines.join('\n')}\n}\n`);
  console.log(`wrote UiImages.luau with ${names.length} images`); process.exit(0);
}

const blank = (w, h) => ({ w, h, d: new Uint8Array(w * h * 4) });
// the picture at another size, averaging the pixels each new one covers (colors weighted by how solid they are)
function resize(I, w, h) {
  const O = blank(w, h), sx = I.w / w, sy = I.h / h;
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
    let r = 0, g = 0, b = 0, a = 0, n = 0;
    const x0 = x * sx, x1 = (x + 1) * sx, y0 = y * sy, y1 = (y + 1) * sy;
    for (let j = Math.floor(y0); j < Math.min(I.h, Math.ceil(y1)); j++) for (let i = Math.floor(x0); i < Math.min(I.w, Math.ceil(x1)); i++) {
      const c = (Math.min(i + 1, x1) - Math.max(i, x0)) * (Math.min(j + 1, y1) - Math.max(j, y0)), o = (j * I.w + i) * 4, al = I.d[o + 3] / 255;
      r += I.d[o] * al * c; g += I.d[o + 1] * al * c; b += I.d[o + 2] * al * c; a += al * c; n += c;
    }
    const o = (y * w + x) * 4; if (a > 0) { O.d[o] = r / a; O.d[o + 1] = g / a; O.d[o + 2] = b / a; } O.d[o + 3] = Math.round(255 * a / n);
  }
  return O;
}
function sample(I, x, y) { // between pixels
  const x0 = Math.floor(x), y0 = Math.floor(y), fx = x - x0, fy = y - y0; let r = 0, g = 0, b = 0, a = 0;
  for (const [i, j, c] of [[0, 0, (1 - fx) * (1 - fy)], [1, 0, fx * (1 - fy)], [0, 1, (1 - fx) * fy], [1, 1, fx * fy]]) {
    const X = x0 + i, Y = y0 + j; if (X < 0 || Y < 0 || X >= I.w || Y >= I.h) continue;
    const o = (Y * I.w + X) * 4, al = I.d[o + 3] / 255 * c; r += I.d[o] * al; g += I.d[o + 1] * al; b += I.d[o + 2] * al; a += al;
  }
  return a > 0 ? [r / a, g / a, b / a, a * 255] : [0, 0, 0, 0];
}
// spread the colors of the solid pixels outward into the see-through ones
function bleed(I, reach = 12) {
  const { w, h, d } = I; let edge = [], has = new Uint8Array(w * h);
  for (let i = 0; i < w * h; i++) if (d[i * 4 + 3] > 8) { has[i] = 1; edge.push(i); }
  for (let step = 0; step < reach; step++) {
    const next = [];
    for (const i of edge) { const x = i % w, y = (i - x) / w; for (const [a, b] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) { const X = x + a, Y = y + b, k = Y * w + X; if (X < 0 || Y < 0 || X >= w || Y >= h || has[k]) continue; has[k] = 1; for (let c = 0; c < 3; c++) d[k * 4 + c] = d[i * 4 + c]; next.push(k); } }
    edge = next;
  }
  for (let i = 0; i < w * h; i++) if (!has[i]) { d[i * 4] = d[i * 4 + 1] = d[i * 4 + 2] = 255; }
  return I;
}

fs.mkdirSync(OUT, { recursive: true });
const made = [];
const save = (name, I) => { writePNG(path.join(OUT, name + '.png'), I); made.push(name); console.log(name, `${I.w}x${I.h}`); };
for (const n of PLAIN) save(camel(n), bleed(readPNG(path.join(UI, n + '.png'))));
{ const L = readPNG(path.join(UI, 'logo.png')); save('Logo', bleed(resize(L, 1024, Math.round(L.h * 1024 / L.w)))); }

// the needle: find its hub (the white cap) and its tip (the farthest solid pixel from the hub)
{
  const I = readPNG(path.join(UI, 'speedometer_needle.png')); let sx = 0, sy = 0, n = 0;
  for (let y = 0; y < I.h; y++) for (let x = 0; x < I.w; x++) { const o = (y * I.w + x) * 4; if (I.d[o + 3] > 200 && Math.min(I.d[o], I.d[o + 1], I.d[o + 2]) > 205 && x < I.w / 2 && y > I.h / 2) { sx += x; sy += y; n++; } }
  const hx = sx / n, hy = sy / n; let far = 0, tip = null;
  for (let y = 0; y < I.h; y++) for (let x = 0; x < I.w; x++) if (I.d[(y * I.w + x) * 4 + 3] > 128) { const q = Math.hypot(x - hx, y - hy); if (q > far) { far = q; tip = [x, y]; } }
  const turn = Math.atan2(tip[0] - hx, -(tip[1] - hy)), S = 512, c = Math.cos(turn), s = Math.sin(turn), O = blank(S, S);
  for (let y = 0; y < S; y++) for (let x = 0; x < S; x++) { const u = x - S / 2 + 0.5, v = y - S / 2 + 0.5, q = sample(I, hx + u * c - v * s, hy + u * s + v * c), o = (y * S + x) * 4; for (let k = 0; k < 4; k++) O.d[o + k] = q[k]; }
  console.log(`needle: hub at ${hx.toFixed(0)},${hy.toFixed(0)}, ${far.toFixed(0)} px long, turned ${(turn * 180 / Math.PI).toFixed(1)} degrees`);
  save('SpeedometerNeedle', bleed(O));
}

// the minimap: x = (studs east / 1.585 + 768) / 1536 of the picture across, and the same down with 512 / 1024
{
  const W = 1024, A = resize(readPNG(here('../art/raw/RACER_round1/track_map.png')), W, Math.round(W * 1024 / 1536)), H = A.h, K = W / 1536 / 1.585;
  const lua = fs.readFileSync(here('../src/ReplicatedStorage/TurboTides/CoralCoast.luau'), 'utf8');
  const list = (name) => [...lua.match(new RegExp(`CoralCoast\\.${name} = \\{(\\{.*\\})\\}`))[1].matchAll(/\{([-\d.]+),([-\d.]+),([-\d.]+)\}/g)].map((m) => [(+m[1] / 1.585 + 768) * W / 1536, (+m[3] / 1.585 + 512) * W / 1536]);
  const road = list('Road'), sand = list('Sand');
  // how far each pixel is from a path, and where along it
  const near = (pts, closed, reach) => {
    const dist = new Float32Array(W * H).fill(1e9), at = new Float32Array(W * H); let run = 0;
    for (let i = 0; i < pts.length - (closed ? 0 : 1); i++) {
      const [ax, ay] = pts[i], [bx, by] = pts[(i + 1) % pts.length], lx = bx - ax, ly = by - ay, L2 = lx * lx + ly * ly, L = Math.sqrt(L2);
      for (let y = Math.max(0, Math.floor(Math.min(ay, by) - reach)); y <= Math.min(H - 1, Math.max(ay, by) + reach); y++) for (let x = Math.max(0, Math.floor(Math.min(ax, bx) - reach)); x <= Math.min(W - 1, Math.max(ax, bx) + reach); x++) {
        const t = Math.max(0, Math.min(1, ((x - ax) * lx + (y - ay) * ly) / L2)), q = Math.hypot(x - ax - lx * t, y - ay - ly * t), o = y * W + x;
        if (q < dist[o]) { dist[o] = q; at[o] = run + L * t; }
      }
      run += L;
    }
    return { dist, at, length: run };
  };
  // the scenery steps back: paler and a little bluer
  for (let i = 0; i < W * H; i++) { const o = i * 4, g = 0.3 * A.d[o] + 0.59 * A.d[o + 1] + 0.11 * A.d[o + 2]; const tone = [96, 190, 214]; for (let k = 0; k < 3; k++) { let v = A.d[o + k] * 0.72 + g * 0.28; v = v * 0.78 + tone[k] * 0.22; A.d[o + k] = Math.min(255, v * 1.04); } A.d[o + 3] = 255; }
  const paint = (o, color, a) => { if (a <= 0) return; a = Math.min(1, a); for (let k = 0; k < 3; k++) A.d[o * 4 + k] = A.d[o * 4 + k] * (1 - a) + color[k] * a; };
  const NAVY = [18, 48, 92], WHITE = [255, 255, 255], SUN = [255, 196, 66], R = near(road, true, 24), S = near(sand, false, 20);
  const half = 11.5, rim = 4.5, sHalf = 6, sRim = 3.5;
  for (let i = 0; i < W * H; i++) if (S.dist[i] < 20) { paint(i, NAVY, sHalf + sRim - S.dist[i] + 0.5); const dash = (S.at[i] % 26) / 26; paint(i, SUN, Math.min(sHalf - S.dist[i] + 0.5, (Math.min(dash, 0.64 - dash)) * 26 + 0.5)); }
  for (let i = 0; i < W * H; i++) if (R.dist[i] < 24) { paint(i, NAVY, half + rim - R.dist[i] + 0.5); paint(i, WHITE, half - R.dist[i] + 0.5); }
  // the jump: the stretch of road the yellow ramp stands on
  const joins = +lua.match(/SandJoins = (\d+)/)[1], px = K, from = R.length * (joins - 1) / road.length + 36 * px, to = from + 70 * px;
  for (let i = 0; i < W * H; i++) if (R.dist[i] < 24 && R.at[i] > from - 2 && R.at[i] < to + 2) { paint(i, NAVY, Math.min(half + rim + 2 - R.dist[i] + 0.5, R.at[i] - from + 2, to + 2 - R.at[i])); paint(i, [255, 206, 40], Math.min(half + 1 - R.dist[i] + 0.5, R.at[i] - from, to - R.at[i])); }
  // the checkered line
  const [fx, fy] = road[0];
  for (let y = Math.floor(fy - half - 5); y <= fy + half + 5; y++) for (let x = Math.floor(fx - 8); x <= fx + 8; x++) { const c = (Math.floor((x - fx + 8) / 5.6) + Math.floor((y - fy + half + 5) / 5.6)) % 2; if (Math.abs(x - fx) < 8.2 && Math.abs(y - fy) < half + 5) paint(y * W + x, c ? [20, 22, 30] : WHITE, 1); }
  save('Minimap', A);
  // how it looks at the size it has on the screen
  const small = resize(A, 300, 200); writePNG(path.join(OUT, 'preview_minimap_small.png'), small);
}
// small pieces drawn here: the minimap's arrow for yourself, speed lines for a boost, and water running down
// the screen after a water balloon hits you
let seed = 7; const rnd = () => { seed = (seed * 1103515245 + 12345) % 2147483648; return seed / 2147483648; };
{
  const S = 128, O = blank(S, S), P = [[64, 12], [108, 112], [64, 90], [20, 112]];
  const dist = (x, y) => { let q = 1e9, inside = false; for (let i = 0, j = P.length - 1; i < P.length; j = i++) { const [ax, ay] = P[j], [bx, by] = P[i], lx = bx - ax, ly = by - ay, k = Math.max(0, Math.min(1, ((x - ax) * lx + (y - ay) * ly) / (lx * lx + ly * ly))); q = Math.min(q, Math.hypot(x - ax - lx * k, y - ay - ly * k)); if ((by > y) !== (ay > y) && x < (ax - bx) * (y - by) / (ay - by) + bx) inside = !inside; } return inside ? -q : q; };
  for (let y = 0; y < S; y++) for (let x = 0; x < S; x++) { const q = dist(x + 0.5, y + 0.5), o = (y * S + x) * 4, out = Math.max(0, Math.min(1, 10.5 - q)), fill = Math.max(0, Math.min(1, 1.5 - q)), c = x < 64 ? [255, 222, 96] : [255, 196, 32]; for (let k = 0; k < 3; k++) O.d[o + k] = [16, 44, 88][k] * (1 - fill) + c[k] * fill; O.d[o + 3] = out * 255; }
  save('MapArrow', bleed(O));
}
for (const n of [1, 2]) {
  const W = 1024, H = 576, O = blank(W, H), N = 150, lines = Array.from({ length: N }, () => ({ a: rnd() * Math.PI * 2, w: 0.004 + rnd() * 0.016, from: 0.62 + rnd() * 0.3, s: 0.35 + rnd() * 0.65 }));
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    const u = (x - W / 2) / (W / 2), v = (y - H / 2) / (H / 2), r = Math.hypot(u, v), a = Math.atan2(v, u); let m = 0;
    for (const l of lines) { let da = Math.abs(a - l.a); if (da > Math.PI) da = Math.abs(da - 2 * Math.PI); if (da < l.w * 2) { const along = Math.max(0, Math.min(1, (r - l.from) / 0.45)); m = Math.max(m, along * l.s * Math.max(0, 1 - da / (l.w * (0.3 + along)))); } }
    const o = (y * W + x) * 4; O.d[o] = O.d[o + 1] = O.d[o + 2] = 255; O.d[o + 3] = Math.round(255 * Math.min(1, m));
  }
  save('SpeedLines' + n, O);
}
{
  const W = 1024, H = 576, O = blank(W, H), drops = [];
  for (let i = 0; i < 400 && drops.length < 58; i++) { const r = 9 + rnd() * rnd() * 58, x = rnd() * W, y = rnd() * H, mid = Math.hypot((x - W / 2) / (W / 2), (y - H / 2) / (H / 2)); if (mid < 0.5 && r > 22) continue; if (drops.some((q) => Math.hypot(q.x - x, q.y - y) < q.r + r + 4)) continue; drops.push({ x, y, r, tail: r > 24 ? 1.2 + rnd() * 1.3 : 1.05 }); }
  for (const { x: cx, y: cy, r, tail } of drops) for (let y = Math.max(0, Math.floor(cy - r * tail * 1.1 - 2)); y < Math.min(H, cy + r + 2); y++) for (let x = Math.max(0, Math.floor(cx - r - 2)); x < Math.min(W, cx + r + 2); x++) {
    // round below, drawn out to a point above
    const up = y < cy, v = up ? (y - cy) / (r * tail) : (y - cy) / r, half = up ? Math.sqrt(Math.max(0, 1 - Math.abs(v))) * (1 - 0.35 * Math.abs(v)) : Math.sqrt(Math.max(0, 1 - v * v)), u = (x - cx) / r / Math.max(half, 0.02), q = Math.max(Math.abs(u), Math.abs(v));
    const edge = Math.max(0, Math.min(1, (1 - Math.abs(u)) * r * half)); if (edge <= 0 || Math.abs(v) >= 1) continue;
    const rim = Math.pow(Math.min(1, Math.max(Math.abs(u), Math.abs(v))), 3), shine = Math.max(0, 1 - Math.hypot(u + 0.38, v + 0.28) / 0.34), low = Math.max(0, 1 - Math.hypot(u - 0.3, v - 0.5) / 0.5), o = (y * W + x) * 4;
    let al = (0.16 + 0.5 * rim) * edge, c = [70 + 60 * (1 - rim), 190 + 40 * (1 - rim), 226 + 20 * (1 - rim)];
    const w = Math.min(1, shine * 1.6 + low * 0.45); c = c.map((k) => k * (1 - w) + 255 * w); al = Math.max(al, w * 0.9 * edge);
    if (al * 255 > O.d[o + 3]) { for (let k = 0; k < 3; k++) O.d[o + k] = c[k]; O.d[o + 3] = Math.round(al * 255); }
  }
  save('WetScreen', bleed(O));
}
// light: a soft round glow, and the same stretched across a beam (the lighthouse's)
{
  const S = 128, O = blank(S, S); for (let y = 0; y < S; y++) for (let x = 0; x < S; x++) { const q = Math.hypot(x - 63.5, y - 63.5) / 63.5, o = (y * S + x) * 4; O.d[o] = O.d[o + 1] = O.d[o + 2] = 255; O.d[o + 3] = Math.round(255 * Math.pow(Math.max(0, 1 - q), 2.2)); } save('SoftGlow', O);
  const W = 64, H = 128, B = blank(W, H); for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) { const q = Math.abs(x - 31.5) / 31.5, o = (y * W + x) * 4; B.d[o] = B.d[o + 1] = B.d[o + 2] = 255; B.d[o + 3] = Math.round(255 * Math.pow(Math.max(0, 1 - q), 1.6)); } save('SoftBeam', B);
}
// a soap bubble: clear in the middle, bright at the rim, with a window's reflection (tinted in the game)
{
  const S = 384, O = blank(S, S), R = S / 2 - 6, cl = (v) => Math.max(0, Math.min(1, v)), smooth = (a, b, v) => { const k = cl((v - a) / (b - a)); return k * k * (3 - 2 * k); };
  for (let y = 0; y < S; y++) for (let x = 0; x < S; x++) {
    const u = (x + 0.5 - S / 2) / R, v = (y + 0.5 - S / 2) / R, r = Math.hypot(u, v), a = Math.atan2(v, u), o = (y * S + x) * 4, edge = cl((1 - r) * R + 0.5); if (edge <= 0) { O.d[o] = O.d[o + 1] = O.d[o + 2] = 255; continue; }
    let al = 0.16 + 0.1 * r + 0.62 * Math.pow(r, 6), w = 0.35 * Math.pow(r, 5); // body and rim
    al = Math.max(al, 0.9 * smooth(0.93, 0.97, r)); w = Math.max(w, 0.75 * smooth(0.92, 0.97, r));
    const arc = smooth(0.1, 0, Math.abs(r - 0.74)) * smooth(0.62, 0.35, Math.abs(a + 2.25)); // the big shine, top left
    const dot = smooth(0.15, 0.06, Math.hypot(u + 0.2, v + 0.74)), low = 0.7 * smooth(0.06, 0, Math.abs(r - 0.8)) * smooth(0.5, 0.2, Math.abs(a - 0.85));
    const shine = Math.max(arc, dot, low); al = Math.max(al, 0.95 * shine); w = Math.max(w, shine);
    const swirl = 0.5 + 0.5 * Math.sin(a * 2 + r * 5), base = [205 + 50 * swirl, 225 + 20 * (1 - swirl), 255]; // a hint of rainbow
    for (let k = 0; k < 3; k++) O.d[o + k] = base[k] * (1 - w) * 0.86 + 255 * w + (1 - w) * 20; O.d[o + 3] = Math.round(255 * al * edge);
  }
  save('Bubble', bleed(O));
}
fs.writeFileSync(path.join(OUT, 'uploads.json'), JSON.stringify(made));
