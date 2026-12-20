// Turns the pulled vehicle textures (tools/texture_pull.mjs) into paintable color maps plus
// roughness and metalness maps, one set per body piece and one per wheel kind, ready to upload.
// With <rearDir> (tools/mesh_pull.mjs) the backs get their windows, lights and vents, plus a glow map.
//   node tools/vehicle_textures.mjs <pulledDir> <outDir> [rearDir]
import fs from 'node:fs';
import path from 'node:path';
import { readPNG, writePNG } from './png.mjs';
import { makePaintable, preview } from './paint_texture.mjs';
import { dressBack, loadRear } from './vehicle_lights.mjs';
const [dir, out, rearDir] = process.argv.slice(2); fs.mkdirSync(out, { recursive: true });
const STRIPES = [{ hue: 206, span: 18, to: [20, 196, 206], gain: 1.12 }]; // the tank's stripes: turquoise, as drawn
const GOLD = [{ hue: 37, span: 14, sat: [0.4, 1.1], to: [255, 206, 36], gain: 1.12 }]; // the truck's yellow, as drawn
const SETS = [
  ['Bubble_Body', 'Bubble__car_body', { paint: [238, 240, 242], white: true }],
  ['Riptide_Body', 'Riptide__car_body', { paint: [100, 195, 190], tolerance: 18, minSat: 0.24 }],
  ['Breaker_Body', 'Breaker__car_body', { paint: [48, 90, 214], tolerance: 16, metal: true }],
  ['Swell_Body', 'Swell__motorcycle_body', { paint: [225, 190, 95], tolerance: 24, minSat: 0.1, metal: true, skip: (x, y) => Math.hypot(x - 870, y - 942) < 70 /* the headlight */ }],
  ['DuneHopper_Body', 'DuneHopper__atv_body', { paint: [255, 90, 85], tolerance: 16, minSat: 0.32, metal: true, fix: [{ hue: 350, span: 25, sat: [0.06, 0.3], to: [205, 208, 214] }] }],
  ['DuneHopper_Bars', 'DuneHopper__handlebars', { paint: [255, 90, 85], tolerance: 16, minSat: 0.32, metal: true }],
  ['Sandcastle_Body', 'Sandcastle__tank_hull_with_tracks', { paint: [205, 170, 110], tolerance: 16, minSat: 0.26, fix: STRIPES }],
  ['Sandcastle_Turret', 'Sandcastle__turret_with_cannon', { paint: [205, 170, 110], tolerance: 16, minSat: 0.26, fix: STRIPES }],
  ['BigWave_Body', 'BigWave__truck_body', { paint: [76, 185, 110], tolerance: 22, minSat: 0.26, fix: GOLD }],
  // wheels keep their own colors: a paint no pixel matches
  ['Bubble_Wheel', 'Bubble__front_left_wheel', { none: true }],
  ['Riptide_Wheel', 'Riptide__front_left_wheel', { none: true, metal: true }],
  ['Breaker_Wheel', 'Breaker__front_left_wheel', { none: true, metal: true }],
  ['Breaker_WheelRear', 'Breaker__rear_left_wheel', { none: true, metal: true }],
  ['Swell_Wheel', 'Swell__front_wheel', { none: true }],
  ['Swell_WheelRear', 'Swell__rear_wheel', { none: true }],
  ['DuneHopper_Wheel', 'DuneHopper__front_left_wheel', { none: true, metal: true }],
  ['BigWave_Wheel', 'BigWave__front_left_wheel', { none: true, fix: GOLD }],
];
// half size at a time, averaging
function shrink(img, size) {
  let { w, h, d } = img;
  while (w > size) {
    const W = w / 2, H = h / 2, o = new Uint8Array(W * H * 4);
    for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) for (let c = 0; c < 4; c++) {
      const a = (y * 2 * w + x * 2) * 4 + c; o[(y * W + x) * 4 + c] = (d[a] + d[a + 4] + d[a + w * 4] + d[a + w * 4 + 4] + 2) >> 2;
    }
    w = W; h = H; d = o;
  }
  return { w, h, d };
}
const uploads = [];
for (const [name, file, o] of SETS) {
  const img = readPNG(path.join(dir, file + '.png'));
  const opts = o.none ? { ...o, paint: [0, 255, 0], tolerance: -40, minSat: 2 } : o;
  const r = makePaintable(img, opts);
  const cls = name.endsWith('_Body') && name.slice(0, -5);
  if (cls && rearDir) {
    const glow = dressBack(cls, loadRear(rearDir, cls), { color: r.color, rough: r.rough, metal: o.metal ? r.metal : null });
    if (glow.some((g) => g > 0)) r.glow = { w: r.color.w, h: r.color.h, d: Uint8Array.from({ length: glow.length * 4 }, (_, i) => (i % 4 === 3 ? 255 : glow[i >> 2] * 255)) };
  }
  const save = (kind, img, size) => { writePNG(path.join(out, `${name}_${kind}.png`), shrink(img, size)); uploads.push(`${name}_${kind}`); };
  save('Color', r.color, o.none ? 512 : 1024);
  save('Rough', r.rough, 256); // smooth maps stay sharp enough small, and phones need the memory
  if (o.metal) save('Metal', r.metal, 256);
  if (r.glow) save('Glow', r.glow, 512);
  if (!o.none) { writePNG(path.join(out, `_${name}_red.png`), preview(r.color, [222, 44, 44])); writePNG(path.join(out, `_${name}_blue.png`), preview(r.color, [39, 98, 222])); }
  console.log(`${name}: ${o.none ? 'own colors' : `painted ${(r.painted * 100).toFixed(0)}%, paint read as ${r.typical.map(Math.round).join(',')}`}`);
}
fs.writeFileSync(path.join(out, 'uploads.json'), JSON.stringify(uploads));
console.log(uploads.length, 'images to upload');
