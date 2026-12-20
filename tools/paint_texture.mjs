// Turbo Tides: makes a vehicle's texture paintable. Pixels in the paint color become see-through,
// so the part's own color shows there (SurfaceAppearance AlphaMode Overlay), keeping the painted
// shading and shine; stripes, windows, lights and tires stay as they are. Also writes a roughness
// map (glossy paint and glass, dull rubber) and a metalness map (chrome).
//   import { makePaintable } from './paint_texture.mjs'
//   node tools/paint_texture.mjs in.png outPrefix --paint 18,190,200 [--white] [--metal]
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { readPNG, writePNG } from './png.mjs';

const clamp = (x, a, b) => Math.max(a, Math.min(b, x));
const smooth = (a, b, x) => { const t = clamp((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t); };
export function hsv(r, g, b) {
  const M = Math.max(r, g, b), m = Math.min(r, g, b), d = M - m;
  let h = 0; if (d) { h = M === r ? ((g - b) / d) % 6 : M === g ? (b - r) / d + 2 : (r - g) / d + 4; h *= 60; if (h < 0) h += 360; }
  return [h, M ? d / M : 0, M / 255];
}
const hueGap = (a, b) => { const d = Math.abs(a - b) % 360; return d > 180 ? 360 - d : d; };

// how much a pixel belongs to the paint, 0..1
function paintMask(r, g, b, ref, o) {
  const [h, s, v] = hsv(r, g, b);
  if (o.white) return (1 - smooth(0.05, 0.1, s)) * smooth(0.5, 0.62, v); // creamy headlights stay out
  const tol = o.tolerance || 16;
  return (1 - smooth(tol, tol + 12, hueGap(h, ref.h))) * smooth(o.minSat || 0.28, (o.minSat || 0.28) + 0.14, s) * smooth(0.08, 0.16, v);
}

export function makePaintable(img, o) {
  const { w, h } = img, n = w * h, d = new Uint8Array(img.d);
  // fix colors the generator got slightly wrong before anything else
  for (let i = 0; i < n; i++) {
    const k = i * 4, [hh, s, v] = hsv(d[k], d[k + 1], d[k + 2]);
    for (const f of o.fix || []) {
      const t = (1 - smooth(f.span, f.span + 10, hueGap(hh, f.hue))) * smooth(f.sat?.[0] ?? 0.3, (f.sat?.[0] ?? 0.3) + 0.08, s) * (1 - smooth((f.sat?.[1] ?? 2) - 0.05, f.sat?.[1] ?? 2, s));
      if (t <= 0) continue;
      const g = v * (f.gain || 1); // keep light and dark, change the color
      for (let c = 0; c < 3; c++) d[k + c] = clamp(d[k + c] * (1 - t) + f.to[c] * g * t, 0, 255);
    }
  }
  const [R, G, B] = o.paint, [rh] = hsv(R, G, B);
  const ref = { h: rh };
  const mask = new Float32Array(n); let count = 0;
  const lums = [];
  for (let i = 0; i < n; i++) {
    const r = d[i * 4], g = d[i * 4 + 1], b = d[i * 4 + 2];
    const m = o.skip && o.skip(i % w, Math.floor(i / w)) ? 0 : paintMask(r, g, b, ref, o);
    mask[i] = m; if (m > 0.8) { count++; if (i % 7 === 0) lums.push([Math.max(r, g, b), r, g, b]); }
  }
  // the paint's own color in this texture: a bright, typical painted pixel
  lums.sort((a, b) => a[0] - b[0]);
  const typical = lums.length ? lums[Math.floor(lums.length * 0.72)].slice(1) : [R, G, B];
  const tMax = Math.max(...typical), tMin = Math.min(...typical);
  const out = new Uint8Array(n * 4), rough = new Uint8Array(n * 4), metal = new Uint8Array(n * 4);
  for (let i = 0; i < n; i++) {
    const k = i * 4, r = d[k], g = d[k + 1], b = d[k + 2], m = mask[i];
    let shade, shine;
    if (o.white || tMax - tMin < 24) { shade = clamp(Math.max(r, g, b) / tMax, 0, 1); shine = clamp((Math.max(r, g, b) - tMax) / 255, 0, 1); }
    else {
      const M = Math.max(r, g, b), mn = Math.min(r, g, b);
      shade = clamp((M - mn) / (tMax - tMin), 0, 1.4);
      shine = clamp((mn - tMin * Math.min(shade, 1)) / 255, 0, 0.9);
      if (shade > 1) shade = 1;
    }
    // paint*keep + white*shine, blended into the original by the mask
    const keep = shade * (1 - shine), a = 1 - m * keep;
    const mix = (p) => a > 0.004 ? clamp((m * 255 * shine + (1 - m) * p) / a, 0, 255) : 128;
    out[k] = mix(r); out[k + 1] = mix(g); out[k + 2] = mix(b); out[k + 3] = clamp(a, 0, 1) * 255;
    const [, sat, v] = hsv(r, g, b);
    const glass = (1 - m) * smooth(0.12, 0.3, sat) * (1 - smooth(0.3, 0.5, v)) * (o.glass === false ? 0 : 1);
    const grey = (1 - m) * (1 - smooth(0.1, 0.2, sat));
    const chrome = o.metal ? grey * smooth(0.4, 0.56, v) * (1 - smooth(0.8, 0.88, v)) : 0; // grey metal, not white stripes
    const dull = grey * (1 - smooth(0.28, 0.42, v));
    const rg = clamp(0.2 * m + 0.08 * glass + 0.18 * chrome + 0.72 * dull + 0.35 * Math.max(0, 1 - m - glass - chrome - dull), 0.05, 1);
    rough[k] = rough[k + 1] = rough[k + 2] = rg * 255; rough[k + 3] = 255;
    metal[k] = metal[k + 1] = metal[k + 2] = chrome * 235; metal[k + 3] = 255;
  }
  // see-through pixels take a nearby solid color, so edges don't pick up grey fringes
  const solid = new Uint8Array(n); for (let i = 0; i < n; i++) solid[i] = out[i * 4 + 3] > 110 ? 1 : 0;
  for (let pass = 0; pass < 10; pass++) {
    const add = [];
    for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
      const i = y * w + x; if (solid[i]) continue;
      let c = 0, sr = 0, sg = 0, sb = 0;
      for (const [dx, dy] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) { const X = x + dx, Y = y + dy; if (X < 0 || Y < 0 || X >= w || Y >= h) continue; const j = Y * w + X; if (!solid[j]) continue; c++; sr += out[j * 4]; sg += out[j * 4 + 1]; sb += out[j * 4 + 2]; }
      if (c) add.push([i, sr / c, sg / c, sb / c]);
    }
    if (!add.length) break;
    for (const [i, r, g, b] of add) { out[i * 4] = r; out[i * 4 + 1] = g; out[i * 4 + 2] = b; solid[i] = 1; }
  }
  return { color: { w, h, d: out }, rough: { w, h, d: rough }, metal: { w, h, d: metal }, painted: count / n, typical };
}

// flat preview: the paintable texture over a color, for checking by eye
export function preview(color, rgb) {
  const { w, h, d } = color, o = new Uint8Array(w * h * 4);
  for (let i = 0; i < w * h; i++) { const a = d[i * 4 + 3] / 255; for (let c = 0; c < 3; c++) o[i * 4 + c] = d[i * 4 + c] * a + rgb[c] * (1 - a); o[i * 4 + 3] = 255; }
  return { w, h, d: o };
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const [file, prefix, ...flags] = process.argv.slice(2), get = (n) => { const i = flags.indexOf(n); return i < 0 ? null : flags[i + 1]; };
  const o = { paint: (get('--paint') || '200,200,200').split(',').map(Number), white: flags.includes('--white'), metal: flags.includes('--metal'), minSat: get('--sat') ? Number(get('--sat')) : undefined, tolerance: get('--tol') ? Number(get('--tol')) : undefined };
  const r = makePaintable(readPNG(file), o);
  writePNG(prefix + '_color.png', r.color); writePNG(prefix + '_rough.png', r.rough); if (o.metal) writePNG(prefix + '_metal.png', r.metal);
  for (const [name, rgb] of [['red', [222, 44, 44]], ['blue', [39, 98, 222]]]) writePNG(`${prefix}_preview_${name}.png`, preview(r.color, rgb));
  console.log(`painted ${(r.painted * 100).toFixed(1)}% of the texture, typical paint ${r.typical.join(',')}`);
}
