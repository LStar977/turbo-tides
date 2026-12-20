// Cuts Turbo Tides' Round 1 art into game-ready files:   node tools/cut_sheets.mjs
//   art/raw/RACER_round1/*.png (as Astra made them)  ->  art/game/{ui,banners,props,vehicles,store}/
// - every piece on a sheet becomes its own transparent PNG, trimmed with a small margin, named in
//   the order the prompt pack lists the pieces (reading order: rows top to bottom, left to right)
// - interiors are made fully opaque: Astra leaves them at alpha 254, so overlapping pieces would
//   show through each other a little
// - the store art is cropped to Roblox's 16:9 thumbnail shape (the centre 1536 x 864)
// - art/game/manifest.json lists every file with the sheet and box it came from
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { readPNG, writePNG } from './png.mjs';

const here = (p) => fileURLToPath(new URL(p, import.meta.url));
const RAW = here('../art/raw/RACER_round1/'), OUT = here('../art/game/');

const SHEETS = {
  ui_kit: { dir: 'ui', names: ['speedometer_dial', 'speedometer_needle', 'start_lights', 'medal_gold', 'medal_silver', 'medal_bronze', 'icon_checkered_flag', 'icon_stopwatch', 'icon_lap', 'button_yellow', 'button_turquoise', 'panel'] },
  ui_vehicle_icons: { dir: 'ui', names: ['vehicle_bubble', 'vehicle_riptide', 'vehicle_breaker', 'vehicle_swell', 'vehicle_dune_hopper', 'vehicle_sandcastle', 'vehicle_big_wave'] },
  banners: { dir: 'banners', names: ['banner_coconut', 'banner_wave', 'banner_sun', 'banner_ice_cream', 'banner_surfboards', 'banner_trophy'] },
  props_beach: { dir: 'props', names: ['palm_tall', 'palm_short', 'tropical_bushes', 'lighthouse', 'umbrella_coral', 'umbrella_turquoise', 'lifeguard_tower', 'beach_hut', 'surfboard_rack', 'boardwalk', 'rocks', 'sandcastle', 'beach_ball'] },
  props_race: { dir: 'props', names: ['start_gantry', 'checkpoint_arch', 'tire_stack', 'curb_straight', 'curb_curved', 'traffic_cone', 'corner_sign', 'grandstand', 'checkered_flagpole', 'podium'] },
  logo: { dir: 'ui', names: ['logo'], whole: true },
};
for (const v of ['car_compact', 'car_sport', 'car_muscle', 'motorcycle', 'atv', 'tank', 'monster_truck'])
  SHEETS[v] = { dir: 'vehicles', names: ['hero', 'side', 'front', 'back', 'top'].map((n) => `${v}_${n}`) };
const STORE = ['key_art', 'thumb_lineup', 'thumb_action'];   // cropped to 16:9; icon.png is copied as it is

const solid = (a) => Math.max(0, Math.min(255, Math.round((a - 4) * 255 / 242)));

/** connected pieces of the sheet's alpha (counting only pixels more than half opaque, so faint
 *  glows don't bridge neighbours), as boxes with pixel counts */
function pieces(I) {
  const { w, h, d } = I, lab = new Int32Array(w * h).fill(-1), stack = new Int32Array(w * h), out = [];
  I.lab = lab;
  for (let i = 0; i < w * h; i++) {
    if (d[i * 4 + 3] <= 128 || lab[i] >= 0) continue;
    const b = { x0: w, y0: h, x1: -1, y1: -1, n: 0, ids: [out.length] };
    let sp = 0; stack[sp++] = i; lab[i] = out.length;
    while (sp) {
      const j = stack[--sp], x = j % w, y = (j - x) / w;
      b.n++; if (x < b.x0) b.x0 = x; if (x > b.x1) b.x1 = x; if (y < b.y0) b.y0 = y; if (y > b.y1) b.y1 = y;
      for (let dy = -1; dy <= 1; dy++) for (let dx = -1; dx <= 1; dx++) {
        const xx = x + dx, yy = y + dy;
        if (xx < 0 || yy < 0 || xx >= w || yy >= h) continue;
        const k = yy * w + xx;
        if (d[k * 4 + 3] > 128 && lab[k] < 0) { lab[k] = out.length; stack[sp++] = k; }
      }
    }
    out.push(b);
  }
  return out;
}
const gap = (a, b) => Math.max(0, Math.max(a.x0, b.x0) - Math.min(a.x1, b.x1), Math.max(a.y0, b.y0) - Math.min(a.y1, b.y1));
const join = (a, b) => ({ x0: Math.min(a.x0, b.x0), y0: Math.min(a.y0, b.y0), x1: Math.max(a.x1, b.x1), y1: Math.max(a.y1, b.y1), n: a.n + b.n, ids: [...a.ids, ...b.ids] });

/** the sheet's N items: the N largest pieces, each joined by any smaller bit within 40 px of it
 *  (a droplet, a light, a flag). Neighbouring items can sit closer than that, so only the small
 *  leftovers are ever joined, never two large pieces. */
function items(I, N) {
  const bs = pieces(I);
  bs.sort((a, b) => b.n - a.n);
  const keep = bs.slice(0, N), rest = bs.slice(N);
  for (const r of rest) {
    let best = -1, bg = 41;
    keep.forEach((k, i) => { const g = gap(k, r); if (g < bg) { bg = g; best = i; } });
    if (best >= 0) keep[best] = join(keep[best], r);
  }
  // reading order: rows (a new row starts 150 px below the last row's first centre), then left to right
  keep.sort((a, b) => (a.y0 + a.y1) - (b.y0 + b.y1));
  const rows = [];
  for (const k of keep) {
    const cy = (k.y0 + k.y1) / 2, row = rows.at(-1);
    if (row && cy - row.cy < 150) row.items.push(k); else rows.push({ cy, items: [k] });
  }
  return rows.flatMap((r) => r.items.sort((a, b) => a.x0 - b.x0));
}
/** the item's own pixels, with a small margin: anything further than 3 px from its solid pixels
 *  (a neighbour that sits close by on the sheet) is left out */
function crop(I, b, pad = 6) {
  const x0 = Math.max(0, b.x0 - pad), y0 = Math.max(0, b.y0 - pad), x1 = Math.min(I.w - 1, b.x1 + pad), y1 = Math.min(I.h - 1, b.y1 + pad);
  const w = x1 - x0 + 1, h = y1 - y0 + 1, d = new Uint8Array(w * h * 4), own = new Set(b.ids), R = 3;
  const m = new Uint8Array(w * h), mh = new Uint8Array(w * h), mv = new Uint8Array(w * h);
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) m[y * w + x] = own.has(I.lab[(y0 + y) * I.w + x0 + x]) ? 1 : 0;
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) { let v = 0; for (let k = Math.max(0, x - R); k <= Math.min(w - 1, x + R) && !v; k++) v = m[y * w + k]; mh[y * w + x] = v; }
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) { let v = 0; for (let k = Math.max(0, y - R); k <= Math.min(h - 1, y + R) && !v; k++) v = mh[k * w + x]; mv[y * w + x] = v; }
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
    const q = ((y0 + y) * I.w + x0 + x) * 4, o = (y * w + x) * 4;
    d[o] = I.d[q]; d[o + 1] = I.d[q + 1]; d[o + 2] = I.d[q + 2]; d[o + 3] = mv[y * w + x] ? solid(I.d[q + 3]) : 0;
  }
  return { w, h, d, box: [x0, y0, w, h] };
}

const manifest = [];
for (const [sheet, spec] of Object.entries(SHEETS)) {
  const I = readPNG(path.join(RAW, sheet + '.png'));
  fs.mkdirSync(path.join(OUT, spec.dir), { recursive: true });
  let found;
  if (spec.whole) {
    const all = pieces(I).reduce((a, b) => join(a, b));
    found = [all];
  } else found = items(I, spec.names.length);
  if (found.length !== spec.names.length) console.warn(`${sheet}: found ${found.length} pieces, expected ${spec.names.length}`);
  found.forEach((b, i) => {
    const name = spec.names.at(i), c = crop(I, b), file = path.join(spec.dir, name + '.png');
    writePNG(path.join(OUT, file), c);
    manifest.push({ file, sheet: sheet + '.png', box: c.box });
  });
}
fs.mkdirSync(path.join(OUT, 'store'), { recursive: true });
for (const s of STORE) {
  const I = readPNG(path.join(RAW, s + '.png')), y0 = (I.h - Math.round(I.w * 9 / 16)) >> 1, h = I.h - 2 * y0;
  const d = new Uint8Array(I.w * h * 4);
  for (let y = 0; y < h; y++) for (let x = 0; x < I.w * 4; x++) d[y * I.w * 4 + x] = I.d[(y0 + y) * I.w * 4 + x];
  for (let i = 3; i < d.length; i += 4) d[i] = 255;
  const file = path.join('store', s + '_16x9.png');
  writePNG(path.join(OUT, file), { w: I.w, h, d });
  manifest.push({ file, sheet: s + '.png', box: [0, y0, I.w, h] });
}
fs.copyFileSync(path.join(RAW, 'icon.png'), path.join(OUT, 'store', 'icon.png'));
manifest.push({ file: 'store/icon.png', sheet: 'icon.png', box: null });
fs.writeFileSync(path.join(OUT, 'manifest.json'), JSON.stringify(manifest, null, 1));
console.log(`wrote ${manifest.length} files to ${OUT}`);
