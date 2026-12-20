// Turbo Tides: Coral Coast track designer. Turns centreline points traced from the track map art
// (art/raw/RACER_round1/track_map.png) into a smooth 3D path in world studs, reports lap length
// and corner radii, draws the result over the art for checking, and writes the path as a Luau
// module the game and the Studio build scripts share.
//   node tools/track_design.mjs            (writes src/ReplicatedStorage/TurboTides/CoralCoast.luau)
// Map pixels -> world: x = (px - 768) * S, z = (py - 512) * S. Image up is world -Z.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { readPNG, writePNG } from './png.mjs';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
export const S = 1.585; // studs per map pixel; sets the lap length (about 6,500 studs)
export const CX = 768, CZ = 512;
export const ROAD_W = 50, SAND_W = 36, STEP = 6;

// [px, py, height (studs), section] in driving order (counterclockwise), starting at the finish
// line; a section tag applies from that point until the next tag
const ROAD = [
  [632, 788, 5.5, 'straight'], [760, 788, 5.5], [890, 788, 5.5], [985, 790, 5.5],
  [1045, 802, 6.2], [1094, 825, 8.5, 'pier'], [1156, 850, 10], [1237, 858, 10], [1312, 853, 10],
  [1375, 831, 10], [1419, 791, 10], [1438, 745, 10], [1437, 700, 10], [1412, 656, 10],
  [1375, 619, 10], [1341, 584, 10.5, 'headland'], [1321, 548, 12], [1315, 506, 14, 'tunnel'],
  [1313, 440, 19], [1318, 378, 24], [1311, 318, 28.5, 'lighthouse'], [1302, 288, 30],
  [1308, 262, 31.5], [1338, 243, 33], [1382, 226, 34.5], [1416, 195, 36], [1428, 158, 37],
  [1422, 124, 37],
  [1400, 100, 37], [1362, 90, 36.5], [1306, 91, 36], [1250, 95, 36], [1210, 114, 36.5],
  [1181, 144, 37.5, 'ridge'], [1150, 175, 39], [1107, 205, 42.5], [1036, 214, 46], [982, 219, 43],
  [926, 238, 36], [862, 248, 33], [795, 234, 36], [740, 198, 43], [700, 163, 47], [662, 140, 47.5],
  [625, 133, 45], [590, 148, 40], [560, 178, 35.5], [535, 213, 32], [497, 233, 29, 'town'],
  [447, 224, 27.5], [403, 194, 27], [358, 178, 27], [322, 198, 27], [305, 240, 27], [267, 262, 27],
  [226, 249, 27], [184, 234, 27], [145, 256, 26], [122, 301, 23.5], [112, 347, 20.5, 'dune'],
  [114, 390, 18], [117, 432, 15.5], [124, 490, 12.5], [134, 546, 9], [124, 602, 7], [112, 655, 6],
  [118, 711, 5.5, 'last'], [152, 757, 5.5], [208, 780, 5.5], [282, 787, 5.5], [420, 788, 5.5],
];

// the sand shortcut: leaves the road at the tunnel's far mouth, runs down through a gap in the
// rocks and over the dunes, and joins the road just before the jump
const SAND = [
  [1311, 318, 28.5], [1292, 294, 29.5], [1262, 284, 29], [1228, 288, 27.5], [1195, 305, 25.5], [1163, 352, 20],
  [1152, 408, 15], [1130, 455, 12], [1090, 480, 11], [1030, 498, 14.5], [965, 535, 9.5],
  [897, 560, 14], [830, 555, 10], [763, 530, 14.5], [713, 495, 10.5], [668, 460, 15],
  [620, 443, 10.5], [572, 446, 15.5], [513, 476, 10.5], [455, 508, 14.5], [397, 520, 11],
  [345, 498, 15], [300, 464, 13.5], [248, 420, 15.5], [200, 390, 17], [155, 376, 18],
  [124, 388, 18], [114, 402, 17.2],
];

// ───────────── path maths ─────────────
const toWorld = ([px, py, y]) => ({ x: (px - CX) * S, y, z: (py - CZ) * S });
const dist2 = (a, b) => Math.hypot(a.x - b.x, a.z - b.z);

function catmull(points, closed) {
  // centripetal Catmull-Rom through the points, sampled densely
  const n = points.length, out = [], at = (i) => closed ? points[(i + n) % n] : points[Math.max(0, Math.min(n - 1, i))];
  const segs = closed ? n : n - 1;
  for (let i = 0; i < segs; i++) {
    let p0 = at(i - 1), p1 = at(i), p2 = at(i + 1), p3 = at(i + 2);
    if (!closed && i === 0) p0 = { x: 2 * p1.x - p2.x, z: 2 * p1.z - p2.z };
    if (!closed && i === segs - 1) p3 = { x: 2 * p2.x - p1.x, z: 2 * p2.z - p1.z };
    const t0 = 0, t1 = t0 + Math.sqrt(dist2(p0, p1)), t2 = t1 + Math.sqrt(dist2(p1, p2)), t3 = t2 + Math.sqrt(dist2(p2, p3));
    const steps = Math.ceil(dist2(p1, p2) / 1.5);
    for (let k = 0; k < steps; k++) {
      const t = t1 + (t2 - t1) * k / steps;
      const L = (a, b, ta, tb) => { const u = (tb - t) / (tb - ta); return { x: a.x * u + b.x * (1 - u), z: a.z * u + b.z * (1 - u) }; };
      const A1 = L(p0, p1, t0, t1), A2 = L(p1, p2, t1, t2), A3 = L(p2, p3, t2, t3);
      const B1 = L(A1, A2, t0, t2), B2 = L(A2, A3, t1, t3), C = L(B1, B2, t1, t2);
      out.push({ x: C.x, z: C.z, knot: k === 0 ? i : -1 });
    }
  }
  if (!closed) out.push({ ...points[n - 1], knot: n - 1 });
  return out;
}

// monotone cubic (PCHIP) heights along arc length, so hills never overshoot their points
function pchip(xs, ys, closedLen) {
  const n = xs.length, d = [], m = [];
  for (let i = 0; i < n - 1; i++) d.push((ys[i + 1] - ys[i]) / (xs[i + 1] - xs[i]));
  for (let i = 0; i < n; i++) {
    if (i === 0 || i === n - 1) { m.push(closedLen ? 0 : (i === 0 ? d[0] : d[n - 2])); continue; }
    if (d[i - 1] * d[i] <= 0) { m.push(0); continue; }
    const h0 = xs[i] - xs[i - 1], h1 = xs[i + 1] - xs[i], w1 = 2 * h1 + h0, w2 = h1 + 2 * h0;
    m.push((w1 + w2) / (w1 / d[i - 1] + w2 / d[i]));
  }
  return (x) => {
    let i = 0; while (i < n - 2 && x > xs[i + 1]) i++;
    const h = xs[i + 1] - xs[i], t = Math.max(0, Math.min(1, (x - xs[i]) / h)), t2 = t * t, t3 = t2 * t;
    return (2 * t3 - 3 * t2 + 1) * ys[i] + (t3 - 2 * t2 + t) * h * m[i] + (-2 * t3 + 3 * t2) * ys[i + 1] + (t3 - t2) * h * m[i + 1];
  };
}

function build(points, closed) {
  const w = points.map(toWorld), dense = catmull(w, closed);
  if (closed) dense.push({ ...dense[0], knot: -1 });
  // arc length along the dense samples, and at each control point
  let s = 0; const arc = [0], knots = [];
  for (let i = 1; i < dense.length; i++) { s += dist2(dense[i - 1], dense[i]); arc.push(s); }
  dense.forEach((p, i) => { if (p.knot >= 0) knots[p.knot] = arc[i]; });
  const L = s;
  let xs = knots.slice(), ys = w.map((p) => p.y);
  if (closed) { xs.push(L); ys.push(ys[0]); }
  const height = pchip(xs, ys, closed);
  // resample evenly
  const N = Math.round(L / STEP), step = L / N, samples = [];
  let j = 0;
  for (let i = 0; i < (closed ? N : N + 1); i++) {
    const target = Math.min(i * step, L - 1e-6);
    while (arc[j + 1] < target) j++;
    const f = (target - arc[j]) / (arc[j + 1] - arc[j] || 1), a = dense[j], b = dense[j + 1];
    samples.push({ s: target, x: a.x + (b.x - a.x) * f, z: a.z + (b.z - a.z) * f, y: height(target) });
  }
  // smooth the heights a little so crests and dips are rounded
  for (let pass = 0; pass < 3; pass++) {
    const ys2 = samples.map((p, i) => {
      const g = (k) => closed ? samples[(i + k + samples.length) % samples.length].y : samples[Math.max(0, Math.min(samples.length - 1, i + k))].y;
      return (g(-3) + 2 * g(-2) + 3 * g(-1) + 4 * g(0) + 3 * g(1) + 2 * g(2) + g(3)) / 16;
    });
    samples.forEach((p, i) => { p.y = ys2[i]; });
  }
  // tangents and curve radius
  const M = samples.length, at = (i) => closed ? samples[(i + M) % M] : samples[Math.max(0, Math.min(M - 1, i))];
  samples.forEach((p, i) => {
    const a = at(i - 1), b = at(i + 1), l = Math.hypot(b.x - a.x, b.z - a.z) || 1;
    p.tx = (b.x - a.x) / l; p.tz = (b.z - a.z) / l;
    const q = at(i - 3), r = at(i + 3), A = dist2(q, p), B = dist2(p, r), C = dist2(q, r);
    const area = Math.abs((p.x - q.x) * (r.z - q.z) - (r.x - q.x) * (p.z - q.z)) / 2;
    p.radius = area < 1e-3 ? Infinity : A * B * C / (4 * area);
  });
  return { L, samples, knots, height };
}

export const road = build(ROAD, true), sand = build(SAND, false);
// sections by arc length
const tags = []; let cur = null;
ROAD.forEach((p, i) => { if (p[3]) { cur = p[3]; tags.push({ name: cur, s: road.knots[i] }); } });
road.samples.forEach((p) => { p.section = [...tags].reverse().find((t) => p.s >= t.s - 1e-6).name; });
// section lengths
const lengths = tags.map((t, i) => [t.name, (i + 1 < tags.length ? tags[i + 1].s : road.L) - t.s]);

const direct = process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url);
if (direct) report();
function report() {
// where the sand leaves and rejoins the road
const nearest = (p) => road.samples.reduce((best, q, i) => { const d = dist2(p, q); return d < best.d ? { d, i } : best; }, { d: 1e9, i: 0 });
const leave = nearest(sand.samples[0]), join = nearest(sand.samples[sand.samples.length - 1]);
const skipped = road.samples[join.i].s - road.samples[leave.i].s;

const worst = [...road.samples].sort((a, b) => a.radius - b.radius)[0];
const slope = (arr, closed) => Math.max(...arr.map((p, i) => { const q = arr[(i + 1) % arr.length]; return !closed && i === arr.length - 1 ? 0 : Math.abs(q.y - p.y) / STEP; }));
console.log(`lap: ${road.L.toFixed(0)} studs, ${road.samples.length} samples every ${(road.L / road.samples.length).toFixed(2)}`);
console.log('sections:', lengths.map(([n, l]) => `${n} ${l.toFixed(0)}`).join(', '));
console.log(`tightest corner: radius ${worst.radius.toFixed(0)} studs in ${worst.section}; steepest road slope ${(slope(road.samples, true) * 100).toFixed(1)}%`);
const tight = (arr) => { const out = []; for (const p of [...arr].sort((a, b) => a.radius - b.radius)) { if (out.every((q) => dist2(p, q) > 120)) out.push(p); if (out.length >= 5) break; } return out.map((p) => `${p.radius.toFixed(0)}@(${(p.x / S + CX).toFixed(0)},${(p.z / S + CZ).toFixed(0)})`).join(' '); };
console.log('tightest road spots:', tight(road.samples), '| sand:', tight(sand.samples));
console.log(`shortcut: ${sand.L.toFixed(0)} studs, skips ${skipped.toFixed(0)} studs of road (${(sand.L / skipped * 100).toFixed(0)}%), slope up to ${(slope(sand.samples, false) * 100).toFixed(1)}%`);
// time balance at the planned top speeds (a rough check: steady average speeds)
const avgRoad = (top) => top * 0.86, tRoad = (top) => skipped / avgRoad(top), tSand = (top) => sand.L / (top * 0.96);
for (const [n, r, sd] of [['Bubble', 110, 60], ['Riptide', 160, 70], ['Dune Hopper', 120, 112], ['Big Wave', 115, 105]])
  console.log(`  ${n}: road ${tRoad(r).toFixed(1)} s, sand ${tSand(sd).toFixed(1)} s`);

// ───────────── preview over the art ─────────────
const art = readPNG(path.join(root, 'art/raw/RACER_round1/track_map.png'));
const img = { w: art.w, h: art.h, d: new Uint8Array(art.d) };
const px = (p) => [p.x / S + CX, p.z / S + CZ];
function disk(x, y, r, c, a) {
  for (let j = Math.floor(y - r); j <= y + r; j++) for (let i = Math.floor(x - r); i <= x + r; i++) {
    if (i < 0 || j < 0 || i >= img.w || j >= img.h || (i - x) ** 2 + (j - y) ** 2 > r * r) continue;
    const o = (j * img.w + i) * 4; for (let k = 0; k < 3; k++) img.d[o + k] = img.d[o + k] * (1 - a) + c[k] * a;
  }
}
// a thin band across the path: shows the road width at each sample
function band(p, half, c, a) {
  const [x, y] = px(p), rx = -p.tz, rz = p.tx, hw = half / S;
  for (let t = -hw; t <= hw; t += 0.5) { const X = Math.round(x + rx * t), Y = Math.round(y + rz * t); if (X < 0 || Y < 0 || X >= img.w || Y >= img.h) continue; const o = (Y * img.w + X) * 4; for (let k = 0; k < 3; k++) img.d[o + k] = img.d[o + k] * (1 - a) + c[k] * a; }
}
const C = { straight: [255, 60, 200], pier: [255, 140, 0], headland: [255, 80, 80], tunnel: [140, 60, 255], lighthouse: [255, 255, 0], ridge: [0, 255, 120], town: [0, 160, 255], dune: [255, 0, 0], last: [255, 255, 255] };
road.samples.forEach((p) => band(p, ROAD_W / 2, C[p.section], 0.45));
sand.samples.forEach((p) => band(p, SAND_W / 2, [0, 255, 255], 0.45));
[...road.samples, ...sand.samples].forEach((p) => { const [x, y] = px(p); disk(x, y, 1.4, [0, 0, 0], 1); });
const [fx, fy] = px(road.samples[0]); disk(fx, fy, 7, [255, 255, 255], 1);
const out = path.join(root, 'art/raw/RACER_round1'); // preview goes to the scratch folder, not the art
const prev = process.env.PREVIEW || path.join(out, 'track_preview.png');
writePNG(prev, img);
console.log('preview:', prev);

// ───────────── Luau module ─────────────
if (process.argv.includes('--write')) {
  const f = (v) => (Math.round(v * 100) / 100).toString();
  const list = (arr) => arr.map((p) => `{${f(p.x)},${f(p.y)},${f(p.z)}}`).join(',');
  const lua = `-- Turbo Tides: the Coral Coast circuit's centreline, generated by tools/track_design.mjs from the
-- track map art. Points are {x, y, z} in studs, evenly spaced in driving order (counterclockwise);
-- Road is a closed loop starting at the finish line, Sand is the shortcut from start to end.
-- Sections list where each stretch of road begins, by point index.
local CoralCoast = {}

CoralCoast.RoadWidth = ${ROAD_W}
CoralCoast.SandWidth = ${SAND_W}
CoralCoast.RoadLength = ${f(road.L)}
CoralCoast.SandLength = ${f(sand.L)}
CoralCoast.SandLeaves = ${leave.i + 1} -- road point where the shortcut leaves
CoralCoast.SandJoins = ${join.i + 1} -- road point where it rejoins
CoralCoast.Sections = {
${tags.map((t) => `\t{ name = "${t.name}", from = ${road.samples.findIndex((p) => p.s >= t.s - 1e-6) + 1} },`).join('\n')}
}
CoralCoast.Road = {${list(road.samples)}}
CoralCoast.Sand = {${list(sand.samples)}}

return CoralCoast
`;
  const file = path.join(root, 'src/ReplicatedStorage/TurboTides/CoralCoast.luau');
  fs.writeFileSync(file, lua);
  console.log('wrote', path.relative(root, file), (lua.length / 1024).toFixed(0) + ' KB');
}
}
