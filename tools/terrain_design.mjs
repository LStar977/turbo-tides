// Turbo Tides: Coral Coast terrain designer. Computes the island's height map and surface
// materials on Roblox's 4-stud terrain grid, shaped around the track path from track_design.mjs,
// checks it against the road, draws a shaded preview, and saves it for tools/terrain_push.mjs.
//   node tools/terrain_design.mjs      (writes tools/out/coast_terrain.bin and a preview PNG)
// Coordinates: world X/Z from map pixels as in track_design; heights in studs, sea level y = 0.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { road, sand, S, CX, CZ, ROAD_W, SAND_W } from './track_design.mjs';
import { writePNG } from './png.mjs';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
export const GRID = { x0: -1744, z0: -1288, nx: 846, nz: 615, cell: 4, yMin: -20, layers: 24 };
const { x0, z0, nx, nz, cell } = GRID;

// material codes -> Roblox terrain slots (slots 2-22 are Roblox's defaults; 23 and 24 are ours)
export const SLOT = { sand: 6, grass: 2, leafy: 19, rock: 8, ground: 14, plaza: 23, track: 24 };

const smooth = (a, b, x) => { const t = Math.max(0, Math.min(1, (x - a) / (b - a))); return t * t * (3 - 2 * t); };
const lerp = (a, b, t) => a + (b - a) * t;
const box = (x, a, b, soft) => smooth(a - soft, a + soft, x) * (1 - smooth(b - soft, b + soft, x));
const gauss = (dx, dy, sx, sy) => Math.exp(-(dx * dx) / (2 * sx * sx) - (dy * dy) / (2 * sy * sy));
function hash(i, j) { const n = Math.sin(i * 127.1 + j * 311.7) * 43758.5453; return n - Math.floor(n); }
function noise(x, y) { // smooth value noise, 0..1
  const i = Math.floor(x), j = Math.floor(y), fx = x - i, fy = y - j, u = fx * fx * (3 - 2 * fx), v = fy * fy * (3 - 2 * fy);
  return lerp(lerp(hash(i, j), hash(i + 1, j), u), lerp(hash(i, j + 1), hash(i + 1, j + 1), u), v);
}

// ───────────── the island's outline, in map pixels (land inside) ─────────────
const COAST = [
  [-280, 880], [-150, 872], [0, 862], [60, 858], [160, 872], [280, 895], [400, 905], [520, 900], [640, 895], [760, 905],
  [880, 912], [965, 905], [1020, 880], [1060, 848], [1082, 805], [1102, 768], [1160, 745], [1225, 695], [1258, 645], [1272, 600], [1290, 564],
  [1340, 556], [1365, 582], [1425, 578], [1470, 540], [1500, 460], [1490, 390], [1515, 310], [1500, 230], [1510, 140], [1482, 60], [1452, 0], [1446, -80], [1400, -160], [1300, -210],
  [1100, -235], [800, -245], [500, -240], [200, -235], [-50, -230], [-200, -190], [-280, -80], [-300, 100], [-305, 300], [-310, 500], [-305, 700], [-292, 820],
];
function coastDistance(u, v) { // studs to the waterline, positive on land
  let inside = false, best = 1e9;
  for (let i = 0, j = COAST.length - 1; i < COAST.length; j = i++) {
    const [ax, ay] = COAST[j], [bx, by] = COAST[i];
    if ((ay > v) !== (by > v) && u < (bx - ax) * (v - ay) / (by - ay) + ax) inside = !inside;
    const dx = bx - ax, dy = by - ay, t = Math.max(0, Math.min(1, ((u - ax) * dx + (v - ay) * dy) / (dx * dx + dy * dy)));
    const d = Math.hypot(u - ax - dx * t, v - ay - dy * t); if (d < best) best = d;
  }
  return (inside ? best : -best) * S;
}

// ───────────── the land before the road is cut into it ─────────────
function natural(x, z, u, v, d) {
  const headland = 1 - smooth(210, 330, Math.hypot(u - 1395, (v - 245) * 0.9) + 90 * (noise(u / 70 + 11, v / 70) - 0.5) + 30 * (noise(u / 22, v / 22 + 4) - 0.5));
  // the jungle's southern edge: just below the ridge road, dipping toward the headland, wobbly
  const edge = 318 + 22 * smooth(560, 80, u) + 30 * smooth(960, 1180, u) + 70 * (noise(u / 90, 3.3) - 0.5) + 30 * (noise(u / 30, 7.7) - 0.5);
  const north = smooth(edge + 45, edge - 45, v);
  let h = 9.5;
  h = lerp(h, 40, north);
  const town = box(u, 40, 540, 40) * box(v, 110, 335, 35);
  h = lerp(h, 26.2, town);
  const west = smooth(285, 205, u);
  h = lerp(h, lerp(26, 5.8, smooth(325, 590, v)), west * smooth(250, 330, v));
  const south = smooth(655, 725, v);
  h = lerp(h, 5.8, south);
  h = lerp(h, 36.5, headland);
  const dune = (1 - north) * (1 - south) * (1 - west) * (1 - headland);
  const w1 = Math.sin(x * 0.021 + 1.4 * Math.sin(z * 0.012)) * Math.cos(z * 0.018 + 0.9 * Math.sin(x * 0.009));
  const w2 = 1 - Math.abs(Math.sin(x * 0.013 + z * 0.021 + 0.6 * Math.sin(z * 0.02)));
  h += dune * (3.5 * w1 + 3 * w2 - 1.5 + 0.8 * (noise(x / 30, z / 30) - 0.5));
  const jungle = north * (1 - town) * (1 - 0.8 * headland);
  h += jungle * (4.5 * Math.sin(x * 0.011 + 0.5 * Math.sin(z * 0.01)) * Math.cos(z * 0.014) + 5 * (noise(x / 55, z / 55) - 0.5));
  h += north * 24 * gauss(u - 865, v - 100, 60, 42); // the big green hill by the ridge
  h += north * smooth(60, -60, v) * 16; // higher hills along the back of the island
  const paddock = box(u, 470, 880, 25) * box(v, 640, 772, 20); // flat ground behind the start straight
  h = lerp(h, 5.8, paddock);
  // down to the beach or over the cliff into the sea
  const W = lerp(70, 16, headland);
  if (d >= 0) h = lerp(-0.4, h, smooth(0, W, d));
  else h = Math.max(lerp(-13, -18, headland), -0.4 + d * lerp(0.1, 0.7, headland));
  // lumpy rocks over the headland, except round the lighthouse
  const rocky = headland * smooth(55, 75, Math.hypot(u - 1362, v - 165)) * smooth(0, 12, d);
  return { h, headland, north, town, dune, rocky };
}
// sea stacks and shore rocks, from the art: [u, v, radius (studs), top (studs)]
const STACKS = [[1472, 82, 20, 11], [1500, 60, 14, 7], [1466, 368, 18, 9], [1492, 494, 16, 8], [1018, 924, 13, 5], [942, 942, 11, 4], [1430, 610, 12, 6], [1546, 250, 16, 8]];

// ───────────── nearest point on a path (road or shortcut) ─────────────
const HASH = 64;
function index(samples, closed, reach) {
  const map = new Map();
  samples.forEach((p, i) => {
    const r = Math.ceil(reach / HASH), ci = Math.floor(p.x / HASH), cj = Math.floor(p.z / HASH);
    for (let a = -r; a <= r; a++) for (let b = -r; b <= r; b++) { const k = `${ci + a},${cj + b}`; if (!map.has(k)) map.set(k, []); map.get(k).push(i); }
  });
  const n = samples.length;
  return (x, z) => {
    const list = map.get(`${Math.floor(x / HASH)},${Math.floor(z / HASH)}`);
    if (!list) return null;
    let bi = -1, bd = reach;
    for (const i of list) { const d = Math.hypot(samples[i].x - x, samples[i].z - z); if (d < bd) { bd = d; bi = i; } }
    if (bi < 0) return null;
    // refine along the two neighbouring segments
    let out = { d: bd, y: samples[bi].y, i: bi };
    for (const j of [bi - 1, bi]) {
      const a = samples[closed ? (j + n) % n : j], b = samples[closed ? (j + 1) % n : j + 1]; if (!a || !b) continue;
      const dx = b.x - a.x, dz = b.z - a.z, t = Math.max(0, Math.min(1, ((x - a.x) * dx + (z - a.z) * dz) / (dx * dx + dz * dz)));
      const d = Math.hypot(a.x + dx * t - x, a.z + dz * t - z); if (d < out.d) out = { d, y: lerp(a.y, b.y, t), i: bi };
    }
    return out;
  };
}
const BLEND = 64;
const townRoad = road.samples.filter((p) => p.section === 'town'), nearTown = index(townRoad, false, 110);
const nearRoad = index(road.samples, true, ROAD_W / 2 + BLEND + 10), nearSand = index(sand.samples, false, SAND_W / 2 + 50);
// how much each stretch of road shapes the land: 1 on land, 0 over the pier (fading over ~36 studs)
const N = road.samples.length, land = road.samples.map((p) => p.section === 'pier' ? 0 : 1), landW = land.map((_, i) => { let s = 0; for (let k = -6; k <= 6; k++) s += land[(i + k + N) % N]; return s / 13; });

// ───────────── every grid column: height and material ─────────────
const H = new Float32Array(nx * nz), M = new Uint8Array(nx * nz), zoneR = new Float32Array(nx * nz);
const TUNNEL = { halfWidth: 29, roof: 30, blend: 46 };
for (let j = 0; j < nz; j++) for (let i = 0; i < nx; i++) {
  const x = x0 + i * cell + cell / 2, z = z0 + j * cell + cell / 2, u = x / S + CX, v = z / S + CZ, d = coastDistance(u, v);
  const nat = natural(x, z, u, v, d);
  let h = nat.h, mat = SLOT.sand;
  for (const [su, sv, r, top] of STACKS) { const q = Math.hypot(u - su, v - sv) * S; if (q < r) { const k = -2 + (top + 2) * Math.sqrt(1 - (q / r) ** 2) + 1.5 * (noise(x / 6, z / 6) - 0.5); if (k > h) { h = k; mat = SLOT.rock; } } }
  const r = nearRoad(x, z), s = nearSand(x, z), hw = ROAD_W / 2;
  const lump = nat.rocky * (r ? smooth(hw + 12, hw + 34, r.d) : 1) * (s ? smooth(SAND_W / 2 + 6, SAND_W / 2 + 24, s.d) : 1);
  h += lump * 11 * Math.max(0, noise(x / 19 + 4, z / 19) - 0.42);
  zoneR[j * nx + i] = r ? r.d : 999;
  if (r) {
    const sec = road.samples[r.i].section, w = landW[r.i];
    if (sec === 'tunnel') {
      const roof = Math.max(h, r.y + TUNNEL.roof + 3 * noise(x / 12, z / 12));
      h = lerp(roof, h, smooth(TUNNEL.halfWidth + 6, TUNNEL.halfWidth + TUNNEL.blend, r.d));
    } else if (w > 0) {
      // well below the road (so distant, simplified terrain can't cover it), flush just past its edge
      const under = r.y - 4.5, flush = r.y - 0.35;
      let c = r.d <= hw - 3 ? under : r.d <= hw + 2 ? lerp(under, flush, (r.d - hw + 3) / 5) : r.d <= hw + 9 ? flush : lerp(flush, h, smooth(hw + 9, hw + BLEND, r.d));
      h = lerp(h, c, w);
    }
  }
  if (s && (!r || (r.d > hw + 2 && road.samples[r.i].section !== 'tunnel'))) {
    const sw = SAND_W / 2, c = s.d <= sw + 3 ? s.y : lerp(s.y, h, smooth(sw + 3, sw + 48, s.d));
    const k = !r ? 1 : Math.max(0, Math.min(1, (r.d - hw - 2) / 12)); // ease in from the road's edge
    h = lerp(h, c, k);
  }
  H[j * nx + i] = h;
  // surface material
  if (mat !== SLOT.rock) {
    const nearTunnel = r && road.samples[r.i].section === 'tunnel' && r.d < 60, verge = r ? r.d : 999;
    const t = nearTown(x, z);
    if (t && t.d < 62 + 34 * noise(x / 24 + 8, z / 24)) mat = SLOT.plaza;
    else if (nearTunnel) mat = r.d > 42 && noise(x / 14, z / 14) > 0.68 ? SLOT.grass : SLOT.rock; // bare rock inside: grass would hang from the ceiling
    else if (nat.headland > 0.35 && d > 0) {
      const island = Math.hypot(u - 1362, v - 165) < 60;
      mat = !island && (d < 40 || lump * noise(x / 19 + 4, z / 19) > 0.42 || (verge > 50 && noise(x / 26, z / 26 + 5) > 0.55)) ? SLOT.rock : SLOT.grass;
    } else if (nat.north > 0.45 && h > 13) mat = verge < 46 + 24 * noise(x / 22, z / 22) ? SLOT.grass : noise(x / 30 + 2, z / 30) > 0.78 ? SLOT.grass : SLOT.leafy;
  }
  // bare earth under the road: grass would grow up through it
  if (r && r.d < hw + 1.5 && landW[r.i] > 0 && road.samples[r.i].section !== 'tunnel' && (mat === SLOT.grass || mat === SLOT.leafy)) mat = SLOT.ground;
  if (s && s.d < SAND_W / 2 - 1 && mat === SLOT.sand) mat = (s.d > 3 && s.d < 9) || noise(x / 9, z / 9) > 0.6 ? SLOT.track : SLOT.sand;
  M[j * nx + i] = mat;
}
// steep slopes (except beach and dunes) become rock
for (let j = 1; j < nz - 1; j++) for (let i = 1; i < nx - 1; i++) {
  const k = j * nx + i, sx = (H[k + 1] - H[k - 1]) / (2 * cell), sz = (H[k + nx] - H[k - nx]) / (2 * cell), sl = Math.hypot(sx, sz);
  if (M[k] === SLOT.rock) continue;
  const u = (x0 + i * cell) / S + CX, v = (z0 + j * cell) / S + CZ;
  const nearHead = Math.hypot(u - 1395, (v - 245) * 0.9) < 330;
  if (sl > (M[k] === SLOT.sand || M[k] === SLOT.track ? (nearHead ? 0.6 : 1.3) : 0.75)) M[k] = SLOT.rock;
}

// ───────────── checks ─────────────
let poke = -1e9, pokeAt = null, gap = 1e9, gapAt = null;
const colH = (x, z) => { const i = Math.floor((x - x0) / cell), j = Math.floor((z - z0) / cell); return H[j * nx + i]; };
road.samples.forEach((p) => {
  if (p.section === 'pier' || p.section === 'tunnel') return;
  for (let t = -24; t <= 24; t += 4) { const x = p.x - p.tz * t, z = p.z + p.tx * t, over = colH(x, z) - p.y; if (over > poke) { poke = over; pokeAt = [p.section, t, x.toFixed(0), z.toFixed(0)]; } }
  for (const t of [-30, 30]) { const x = p.x - p.tz * t, z = p.z + p.tx * t, drop = colH(x, z) - p.y; if (drop < gap) { gap = drop; gapAt = [p.section, t, x.toFixed(0), z.toFixed(0)]; } }
});
const deck = road.samples.filter((p) => p.section === 'pier').map((p) => p.y - colH(p.x, p.z));
const maxH = Math.max(...Array.from({ length: 40 }, (_, k) => k).map(() => 0), ...H.reduce((a, h) => { if (h > a[0]) a[0] = h; return a; }, [-1e9]));
console.log(`grid ${nx} x ${nz} = ${(nx * nz / 1000).toFixed(0)}k columns; heights ${Math.min(...H.reduce((a, h) => { if (h < a[0]) a[0] = h; return a; }, [1e9])).toFixed(1)} to ${maxH.toFixed(1)} (grid top ${GRID.yMin + GRID.layers * cell})`);
console.log(`land above the road surface: ${poke.toFixed(2)} studs at`, pokeAt?.join(' '));
console.log(`lowest shoulder beside the road: ${gap.toFixed(2)} studs at`, gapAt?.join(' '));
console.log(`pier deck above sea/sand: ${Math.min(...deck).toFixed(1)} to ${Math.max(...deck).toFixed(1)} studs`);
const counts = {}; for (const m of M) counts[m] = (counts[m] || 0) + 1; console.log('materials:', Object.entries(SLOT).map(([n, c]) => `${n} ${((counts[c] || 0) / M.length * 100).toFixed(0)}%`).join(', '));

// ───────────── preview: shaded relief, tinted by material, with the sea and the road ─────────────
const TINT = { [SLOT.sand]: [244, 217, 166], [SLOT.grass]: [96, 178, 74], [SLOT.leafy]: [52, 140, 58], [SLOT.rock]: [150, 142, 136], [SLOT.ground]: [140, 110, 80], [SLOT.plaza]: [232, 214, 184], [SLOT.track]: [205, 165, 110] };
const img = { w: nx, h: nz, d: new Uint8Array(nx * nz * 4) };
for (let j = 0; j < nz; j++) for (let i = 0; i < nx; i++) {
  const k = j * nx + i, hx = i > 0 ? H[k] - H[k - 1] : 0, hz = j > 0 ? H[k] - H[k - nx] : 0;
  const light = Math.max(0.45, Math.min(1.25, 1 + (-hx * 0.7 - hz * 0.7) / 6));
  let c = TINT[M[k]].map((t) => t * light);
  if (H[k] < 0) { const deep = Math.min(1, -H[k] / 12); c = c.map((t, q) => lerp(t, [30, 170, 195][q], 0.45 + 0.5 * deep)); }
  if (zoneR[k] < ROAD_W / 2) c = [70, 72, 78];
  img.d.set([c[0], c[1], c[2], 255].map((t) => Math.max(0, Math.min(255, t))), k * 4);
}
const preview = process.env.PREVIEW || path.join(root, 'tools/out/coast_preview.png');
fs.mkdirSync(path.join(root, 'tools/out'), { recursive: true });
writePNG(preview, img);

// heights as 1/16 stud from -32, then material codes, for tools/terrain_push.mjs
const out = Buffer.alloc(nx * nz * 3);
for (let k = 0; k < nx * nz; k++) { out.writeUInt16LE(Math.round((Math.max(-31, H[k]) + 32) * 16), k * 2); out[nx * nz * 2 + k] = M[k]; }
fs.writeFileSync(path.join(root, 'tools/out/coast_terrain.bin'), out);
console.log('wrote tools/out/coast_terrain.bin', (out.length / 1e6).toFixed(1) + ' MB, preview', preview);
