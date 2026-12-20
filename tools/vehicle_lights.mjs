// Taillights for the vehicles: draws them into a body's color map at their real place on the model
// (the rear surface read by tools/mesh_pull.mjs), makes the lenses glossy, and returns a glow map
// (white where a light shines) for SurfaceAppearance.EmissiveMaskContent.
// Shapes are in studs, seen from behind: x from the middle (drawn on both sides), y up from the
// physics centre.
//   node tools/vehicle_lights.mjs <rearDir> <paintDir> <outDir>    back views with a grid, to place shapes
import fs from 'node:fs'; import path from 'node:path'; import { fileURLToPath } from 'node:url';
import { readPNG, writePNG } from './png.mjs';
const clamp = (x, a, b) => Math.max(a, Math.min(b, x));
const mix = (a, b, t) => a + (b - a) * t;

export function loadRear(dir, cls) {
  const b = fs.readFileSync(path.join(dir, cls + '.rear.bin')), info = JSON.parse(fs.readFileSync(path.join(dir, cls + '.rear.json')));
  return { ...info, data: new Float32Array(b.buffer.slice(b.byteOffset, b.byteOffset + b.length)) };
}

// visit every texel a set of triangles covers: fn(px, py, x, y, z, normalZ)
function eachTexel(rear, W, H, fn) {
  const d = rear.data;
  for (let f = 0; f < d.length / 15; f++) {
    const o = f * 15, P = [0, 1, 2].map((k) => ({ x: d[o + k * 5], y: d[o + k * 5 + 1], z: d[o + k * 5 + 2], u: d[o + k * 5 + 3] * W, v: d[o + k * 5 + 4] * H }));
    const [a, b, c] = P, den = (b.v - c.v) * (a.u - c.u) + (c.u - b.u) * (a.v - c.v); if (Math.abs(den) < 1e-9) continue;
    const e1 = [b.x - a.x, b.y - a.y, b.z - a.z], e2 = [c.x - a.x, c.y - a.y, c.z - a.z];
    const n = [e1[1] * e2[2] - e1[2] * e2[1], e1[2] * e2[0] - e1[0] * e2[2], e1[0] * e2[1] - e1[1] * e2[0]], nl = Math.hypot(...n) || 1;
    const u0 = Math.floor(Math.min(a.u, b.u, c.u) - 1), u1 = Math.ceil(Math.max(a.u, b.u, c.u) + 1), v0 = Math.floor(Math.min(a.v, b.v, c.v) - 1), v1 = Math.ceil(Math.max(a.v, b.v, c.v) + 1);
    for (let py = Math.max(0, v0); py <= Math.min(H - 1, v1); py++) for (let px = Math.max(0, u0); px <= Math.min(W - 1, u1); px++) {
      const X = px + 0.5, Y = py + 0.5;
      const i = ((b.v - c.v) * (X - c.u) + (c.u - b.u) * (Y - c.v)) / den, j = ((c.v - a.v) * (X - c.u) + (a.u - c.u) * (Y - c.v)) / den, k = 1 - i - j;
      const slack = -1.2 / Math.max(4, Math.hypot(b.u - a.u, b.v - a.v), Math.hypot(c.u - a.u, c.v - a.v)); // a texel past the edge, so seams don't show
      if (i < slack || j < slack || k < slack) continue;
      fn(px, py, i * a.x + j * b.x + k * c.x, i * a.y + j * b.y + k * c.y, i * a.z + j * b.z + k * c.z, n[2] / nl);
    }
  }
}

// signed distances, in studs: a rounded box, and a polygon with rounded corners
const box = (x, y, cx, cy, w, h, r) => { const qx = Math.abs(x - cx) - w / 2 + r, qy = Math.abs(y - cy) - h / 2 + r; return Math.hypot(Math.max(qx, 0), Math.max(qy, 0)) + Math.min(Math.max(qx, qy), 0) - r; };
function poly(x, y, pts, r) { // pts are the corners before rounding outward by r
  let d = Infinity, inside = false;
  for (let i = 0, j = pts.length - 1; i < pts.length; j = i++) {
    const [ax, ay] = pts[i], [bx, by] = pts[j], ex = bx - ax, ey = by - ay, t = clamp(((x - ax) * ex + (y - ay) * ey) / (ex * ex + ey * ey), 0, 1);
    d = Math.min(d, Math.hypot(x - ax - ex * t, y - ay - ey * t));
    if ((ay > y) !== (by > y) && x < ((bx - ax) * (y - ay)) / (by - ay) + ax) inside = !inside;
  }
  return (inside ? -d : d) - r;
}

// What to draw, in order. Each has a kind and either { x, y, w, h, r } or { pts, r }; with
// `both` (the default) it appears on both sides, without it x is measured across the middle.
//   housing  dark plastic round a light      lens  a red light (glows)      amber  an orange one
//   glass    a window with a dark rim        line  a panel gap along the outline      vent  a dark opening
// `minNormal` keeps it off surfaces that don't face backward enough.
export function paintLights(rear, maps, shapes, sharp = 0.045) {
  const { color, rough, metal } = maps, { w: W, h: H } = color, glow = new Float32Array(W * H);
  const cover = (i, rgb, t, shine) => { // lay a color over a pixel that may be see-through paint
    const a = color.d[i * 4 + 3] / 255, A = a * (1 - t) + t;
    for (let c = 0; c < 3; c++) color.d[i * 4 + c] = clamp((color.d[i * 4 + c] * a * (1 - t) + rgb[c] * t) / Math.max(0.004, A), 0, 255);
    color.d[i * 4 + 3] = clamp(A * 255, 0, 255);
    for (let c = 0; c < 3; c++) { if (shine != null) rough.d[i * 4 + c] = clamp(mix(rough.d[i * 4 + c], shine, t), 0, 255); if (metal) metal.d[i * 4 + c] = clamp(metal.d[i * 4 + c] * (1 - t), 0, 255); }
  };
  const done = new Map(); // a texel can belong to two triangles at their shared edge: draw it once
  eachTexel(rear, W, H, (px, py, x, y, z, nz) => { const i = py * W + px, old = done.get(i); if (!old || nz > old[3]) done.set(i, [x, y, z, nz]); });
  for (const [i, [x, y, z, nz]] of done) for (const S of shapes) {
    if (z < (S.minZ ?? -1e9) || nz < (S.minNormal ?? 0.15)) continue;
    const X = S.both === false ? x : Math.abs(x), dist = S.pts ? poly(X, y, S.pts, S.r || 0) : box(X, y, S.x, S.y, S.w, S.h, S.r || 0);
    if (S.kind === 'line') { const t = clamp(0.5 - (Math.abs(dist) - (S.width || 0.03)) / sharp, 0, 1) * (S.strength || 0.55); if (t > 0) cover(i, [40, 44, 52], t, null); continue; }
    const t = clamp(0.5 - dist / sharp, 0, 1); if (t <= 0) continue;
    if (S.kind === 'housing') cover(i, [26, 27, 32], t, 70);
    else if (S.kind === 'vent') cover(i, [14, 15, 18].map((v) => v + 14 * clamp(1 + dist / 0.12, 0, 1)), t, 150);
    else if (S.kind === 'glass') {
      // dark at the top, lighter toward the bottom, two slanted reflections, a black rubber rim
      const ys = S.pts.map((p) => p[1]), lo = Math.min(...ys) - (S.r || 0), hi = Math.max(...ys) + (S.r || 0), k = clamp((hi - y) / (hi - lo), 0, 1), slant = x + (y - lo) * 0.55;
      const streak = Math.max(clamp(0.5 - (Math.abs(slant - (S.streak ?? -0.6)) - 0.34) / 0.1, 0, 1), clamp(0.5 - (Math.abs(slant - (S.streak ?? -0.6) - 0.75) - 0.1) / 0.08, 0, 1) * 0.8);
      let rgb = [[44, 58, 78], [96, 116, 136]].reduce((a, b) => a.map((v, c) => mix(v, b[c], Math.pow(k, 1.2)))); rgb = rgb.map((v) => mix(v, 235, streak * 0.2));
      const rim = clamp(0.5 + (dist + (S.rim ?? 0.13)) / sharp, 0, 1);
      cover(i, rgb.map((v, c) => mix(v, [20, 22, 26][c], rim)), t, mix(18, 120, rim));
    } else {
      const deep = clamp(-dist / (Math.min(S.w || 1, S.h || 1) / 2), 0, 1), edge = S.kind === 'amber' ? [176, 84, 6] : [138, 6, 12], core = S.kind === 'amber' ? [255, 176, 40] : [255, 52, 42];
      const g = S.w ? clamp(1 - Math.hypot((X - S.x + S.w * 0.16) / (S.w * 0.3), (y - S.y - S.h * 0.24) / (S.h * 0.15)), 0, 1) : 0;
      cover(i, edge.map((v, c) => mix(mix(v, core[c], Math.pow(deep, 0.55)), 255, g * 0.5)), t, 20);
      if (S.kind !== 'amber') glow[i] = Math.max(glow[i], t * mix(0.5, 1, deep));
    }
  }
  return glow;
}

// glow for lights the model already has: its own red pixels on the rear surface
export function findRed(rear, color, where = () => true) {
  const { w: W, h: H, d } = color, glow = new Float32Array(W * H); let n = 0;
  eachTexel(rear, W, H, (px, py, x, y, z) => {
    const i = py * W + px, r = d[i * 4], g = d[i * 4 + 1], b = d[i * 4 + 2], a = d[i * 4 + 3];
    if (a > 150 && r > 110 && r > g * 1.7 && r > b * 1.7 && where(x, y, z)) { if (!glow[i]) n++; glow[i] = clamp((r - Math.max(g, b)) / 150, 0.4, 1); }
  });
  return { glow, count: n };
}

// the model's back, as you see it while driving: for placing shapes and checking them
export function backView(rear, color, paint, scale = 60, grid = true) {
  const [sx, sy] = rear.size, [cx, cy] = rear.pos, W = Math.ceil((sx + 2) * scale), H = Math.ceil((sy + 2) * scale);
  const o = new Uint8Array(W * H * 4).fill(255), depth = new Float32Array(W * H).fill(-1e9), d = rear.data;
  for (let i = 0; i < W * H; i++) { o[i * 4] = o[i * 4 + 1] = o[i * 4 + 2] = 200; }
  const sxp = (x) => (x - cx + sx / 2 + 1) * scale, syp = (y) => (cy + sy / 2 + 1 - y) * scale;
  for (let f = 0; f < d.length / 15; f++) {
    const q = f * 15, P = [0, 1, 2].map((k) => ({ X: sxp(d[q + k * 5]), Y: syp(d[q + k * 5 + 1]), z: d[q + k * 5 + 2], u: d[q + k * 5 + 3], v: d[q + k * 5 + 4] }));
    const [a, b, c] = P, den = (b.Y - c.Y) * (a.X - c.X) + (c.X - b.X) * (a.Y - c.Y); if (Math.abs(den) < 1e-9) continue;
    const e1 = [d[q + 5] - d[q], d[q + 6] - d[q + 1], d[q + 7] - d[q + 2]], e2 = [d[q + 10] - d[q], d[q + 11] - d[q + 1], d[q + 12] - d[q + 2]];
    const n = [e1[1] * e2[2] - e1[2] * e2[1], e1[2] * e2[0] - e1[0] * e2[2], e1[0] * e2[1] - e1[1] * e2[0]], nl = Math.hypot(...n) || 1, lit = 0.5 + 0.35 * Math.max(0, n[1] / nl) + 0.3 * Math.max(0, n[2] / nl);
    for (let y = Math.max(0, Math.floor(Math.min(a.Y, b.Y, c.Y))); y <= Math.min(H - 1, Math.ceil(Math.max(a.Y, b.Y, c.Y))); y++) for (let x = Math.max(0, Math.floor(Math.min(a.X, b.X, c.X))); x <= Math.min(W - 1, Math.ceil(Math.max(a.X, b.X, c.X))); x++) {
      const i = ((b.Y - c.Y) * (x + 0.5 - c.X) + (c.X - b.X) * (y + 0.5 - c.Y)) / den, j = ((c.Y - a.Y) * (x + 0.5 - c.X) + (a.X - c.X) * (y + 0.5 - c.Y)) / den, k = 1 - i - j; if (i < -0.001 || j < -0.001 || k < -0.001) continue;
      const z = i * a.z + j * b.z + k * c.z, p = y * W + x; if (z < depth[p]) continue; depth[p] = z;
      const tx = clamp(Math.floor((i * a.u + j * b.u + k * c.u) * color.w), 0, color.w - 1), ty = clamp(Math.floor((i * a.v + j * b.v + k * c.v) * color.h), 0, color.h - 1), t = (ty * color.w + tx) * 4, al = color.d[t + 3] / 255;
      for (let ch = 0; ch < 3; ch++) o[p * 4 + ch] = clamp((color.d[t + ch] * al + paint[ch] * (1 - al)) * lit * 1.1, 0, 255);
    }
  }
  if (grid) for (let gx = Math.ceil(cx - sx / 2 - 1); gx <= cx + sx / 2 + 1; gx++) { const X = Math.round(sxp(gx)); for (let y = 0; y < H; y++) if (X >= 0 && X < W && (gx === 0 || y % 4 < 2)) { const p = (y * W + X) * 4; o[p] = gx === 0 ? 255 : 90; o[p + 1] = 0; o[p + 2] = gx === 0 ? 0 : 90; } }
  if (grid) for (let gy = Math.ceil(cy - sy / 2 - 1); gy <= cy + sy / 2 + 1; gy++) { const Y = Math.round(syp(gy)); for (let x = 0; x < W; x++) if (Y >= 0 && Y < H && (gy === 0 || x % 4 < 2)) { const p = (Y * W + x) * 4; o[p] = gy === 0 ? 255 : 90; o[p + 1] = 0; o[p + 2] = gy === 0 ? 0 : 90; } }
  return { w: W, h: H, d: o };
}

// The backs, after the art (art/game/vehicles/*_back.png)
export const BACKS = {
  Bubble: [
    { kind: 'glass', both: false, pts: [[-2.0, 2.5], [2.0, 2.5], [1.35, 3.95], [-1.35, 3.95]], r: 0.34 },
    { kind: 'line', both: false, pts: [[-1.35, 0.25], [1.35, 0.25], [1.5, 1.65], [-1.5, 1.65]], r: 0.3, width: 0.025 },
  ],
  Riptide: [
    { kind: 'housing', pts: [[1.35, 0.78], [1.8, 1.22], [3.85, 1.18], [3.95, 0.8], [3.75, 0.36], [1.8, 0.34]], r: 0.06 },
    { kind: 'lens', x: 2.82, y: 0.79, w: 1.72, h: 0.46, r: 0.21 },
    { kind: 'vent', pts: [[3.2, -0.18], [3.92, -0.12], [3.72, -1.0], [3.34, -1.0]], r: 0.08 },
  ],
  Breaker: [
    { kind: 'housing', x: 3.02, y: 0.86, w: 1.72, h: 0.92, r: 0.28 },
    { kind: 'lens', x: 2.64, y: 0.86, w: 0.66, h: 0.58, r: 0.13 },
    { kind: 'lens', x: 3.4, y: 0.86, w: 0.66, h: 0.58, r: 0.13 },
  ],
  DuneHopper: [
    { kind: 'housing', x: 2.1, y: 1.2, w: 1.02, h: 0.58, r: 0.25 },
    { kind: 'lens', x: 2.1, y: 1.2, w: 0.84, h: 0.42, r: 0.19 },
  ],
  BigWave: [
    { kind: 'housing', x: 2.57, y: 4.54, w: 1.26, h: 1.04, r: 0.16 },
    { kind: 'lens', x: 2.57, y: 4.54, w: 1.04, h: 0.82, r: 0.12 },
    { kind: 'line', both: false, pts: [[-1.75, 3.75], [1.75, 3.75], [1.75, 4.95], [-1.75, 4.95]], r: 0.12, width: 0.03 },
  ],
};

// a vehicle's back drawn onto its maps; returns the glow map (0..1 per texel)
export function dressBack(cls, rear, maps) {
  const glow = paintLights(rear, maps, BACKS[cls] || []);
  if (cls === 'Bubble' || cls === 'Swell') { const { glow: own } = findRed(rear, maps.color); for (let i = 0; i < own.length; i++) if (own[i] > 0) { glow[i] = Math.max(glow[i], own[i]); for (const c of [1, 2]) maps.color.d[i * 4 + c] *= 0.38; } } // these came with red lights, a bit pale to glow well
  return glow;
}

export const SIGNATURE = { Bubble: [244, 244, 246], Riptide: [20, 190, 200], Breaker: [24, 80, 220], Swell: [250, 190, 20], DuneHopper: [240, 72, 58], Sandcastle: [226, 196, 140], BigWave: [22, 163, 62] };
if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const [rearDir, paintDir, out] = process.argv.slice(2); fs.mkdirSync(out, { recursive: true });
  for (const cls of Object.keys(SIGNATURE)) {
    const rear = loadRear(rearDir, cls), color = readPNG(path.join(paintDir, cls + '_Body_Color.png')), blank = () => ({ w: color.w, h: color.h, d: new Uint8Array(color.d.length) });
    const glow = process.argv.includes('--raw') ? null : dressBack(cls, rear, { color, rough: blank(), metal: blank() });
    writePNG(path.join(out, cls + '.png'), backView(rear, color, SIGNATURE[cls], 60, process.argv.includes('--raw')));
    console.log(`${cls}: ${glow ? glow.reduce((n, g) => n + (g > 0.3 ? 1 : 0), 0) + ' glowing texels' : 'grid lines every stud'}`);
  }
}
