// The Turbo Tides trailer's soundtrack, made from nothing but maths: an original 128 BPM beach-house tune and
// the trailer's sound effects (beeps, whooshes, splashes, engines passing, a cheering crowd), all synthesized
// here, so it is free to use anywhere.     node trailer/music.mjs [out.wav]
// Bars are 1.875 s. 1-4 intro, 5-12 first drop, 13-16 garage, 17-18 build, 19-26 second drop, 27-29 logo.
import fs from 'node:fs'; import { fileURLToPath } from 'node:url';
export const BPM = 128, BEAT = 60 / BPM, BAR = 4 * BEAT, SR = 48000, BARS = 29.4, LEN = Math.ceil(BARS * BAR * SR);
const at = (bar, step = 0) => Math.round(((bar - 1) * BAR + step * BEAT / 4) * SR); // step: sixteenths
const hz = (n) => 440 * 2 ** ((n - 69) / 12), NOTE = { C: 0, D: 2, E: 4, F: 5, G: 7, A: 9, B: 11 };
const N = (s) => { const m = s.match(/^([A-G])(#?)(\d)$/); return NOTE[m[1]] + (m[2] ? 1 : 0) + 12 * (+m[3] + 1); };
let seed = 11; const rnd = () => { seed = (seed * 16807) % 2147483647; return seed / 2147483647; }, noise = () => rnd() * 2 - 1;
const stereo = () => [new Float32Array(LEN), new Float32Array(LEN)], clamp = (x, a, b) => Math.max(a, Math.min(b, x));
// buses: everything that ducks under the kick, everything that doesn't, and what goes to the echo and the hall
const duck = stereo(), dry = stereo(), drums = stereo(), echo = stereo(), hall = stereo();
const put = (bus, i, l, r = l) => { if (i >= 0 && i < LEN) { bus[0][i] += l; bus[1][i] += r; } };

// ───────────── building blocks ─────────────
class Saw { constructor(f, p = rnd()) { this.p = p; this.d = f / SR; } next(d = this.d) { this.p += d; if (this.p >= 1) this.p -= 1; let v = 2 * this.p - 1; if (this.p < d) { const t = this.p / d; v -= t + t - t * t - 1; } else if (this.p > 1 - d) { const t = (this.p - 1) / d; v -= t * t + t + t + 1; } return v; } }
class SVF { constructor() { this.a = 0; this.b = 0; } run(x, f, q, mode = 0) { const g = Math.tan(Math.PI * clamp(f, 20, SR * 0.45) / SR), k = 1 / q, a1 = 1 / (1 + g * (g + k)), a2 = g * a1, a3 = g * a2, v3 = x - this.b, v1 = a1 * this.a + a2 * v3, v2 = this.b + a2 * this.a + a3 * v3; this.a = 2 * v1 - this.a; this.b = 2 * v2 - this.b; return mode === 0 ? v2 : mode === 1 ? v1 : x - k * v1 - v2; } } // low, band, high
const env = (t, a, d, s, r, len) => t < 0 ? 0 : t < a ? t / a : t < len ? s + (1 - s) * Math.exp(-(t - a) / d) : (s + (1 - s) * Math.exp(-(len - a) / d)) * Math.exp(-(t - len) / r);

// ───────────── drums ─────────────
const kicks = [];
function kick(i, v = 1) { kicks.push(i); let p = 0; const n = 0.34 * SR; for (let k = 0; k < n; k++) { const t = k / SR, f = 47 + 125 * Math.exp(-t * 34) + 260 * Math.exp(-t * 190); p += f / SR; const b = Math.sin(2 * Math.PI * p) * Math.exp(-t * 8.5) * Math.min(1, (n - k) / 900), c = noise() * Math.exp(-t * 420) * 0.25; const x = Math.tanh((b * 1.7 + c) * 1.25) * 0.86 * v; put(drums, i + k, x); } }
function clap(i, v = 1) { const a = new SVF(), b = new SVF(), c = new SVF(); for (let k = 0; k < 0.34 * SR; k++) { const t = k / SR; let e = 0; for (const o of [0, 0.011, 0.023]) if (t >= o) e = Math.max(e, Math.exp(-(t - o) * 130)); e = Math.max(e, t > 0.03 ? 0.75 * Math.exp(-(t - 0.03) * 17) : 0); const w = noise(), x = (a.run(w, 1500, 1.1, 1) * 1.5 + c.run(w, 5200, 0.8, 2) * 0.28) * e * 0.62 * v, y = (b.run(noise(), 1750, 1.1, 1) * 1.5) * e * 0.34 * v; put(drums, i + k, x + y * 0.5, x - y * 0.5); put(hall, i + k, (x + y) * 0.16, (x - y) * 0.16); } }
function snare(i, v = 1, tone = 190) { const a = new SVF(); for (let k = 0; k < 0.2 * SR; k++) { const t = k / SR, x = (a.run(noise(), 2600, 0.8, 2) * 0.55 * Math.exp(-t * 24) + Math.sin(2 * Math.PI * tone * t * (1 + 0.5 * Math.exp(-t * 60))) * 0.5 * Math.exp(-t * 30)) * v; put(drums, i + k, x * 0.9, x * 0.9); put(hall, i + k, x * 0.12); } }
function hat(i, v = 1, long = 0.045, pan = 0) { const a = new SVF(); for (let k = 0; k < long * 6 * SR; k++) { const t = k / SR, x = a.run(noise(), 8200, 0.9, 2) * Math.exp(-t / long) * 0.46 * v; put(drums, i + k, x * (1 - pan), x * (1 + pan)); } }
function crash(i, v = 1) { const a = new SVF(), b = new SVF(); for (let k = 0; k < 2.6 * SR; k++) { const t = k / SR, e = Math.exp(-t * 1.7) * v * 0.24, l = a.run(noise(), 4800 - 900 * t, 0.7, 2) * e, r = b.run(noise(), 5000 - 900 * t, 0.7, 2) * e; put(dry, i + k, l, r); put(hall, i + k, l * 0.2, r * 0.2); } }
function boom(i, v = 1) { let p = 0; for (let k = 0; k < 2.4 * SR; k++) { const t = k / SR; p += (33 + 62 * Math.exp(-t * 3.2)) / SR; const x = Math.tanh(Math.sin(2 * Math.PI * p) * 1.6) * Math.exp(-t * 1.9) * 0.62 * v; put(dry, i + k, x); } }
function tom(i, f, v = 1, pan = 0) { let p = 0; for (let k = 0; k < 0.3 * SR; k++) { const t = k / SR; p += f * (1 + 0.7 * Math.exp(-t * 28)) / SR; const x = Math.sin(2 * Math.PI * p) * Math.exp(-t * 11) * 0.5 * v; put(drums, i + k, x * (1 - pan), x * (1 + pan)); put(hall, i + k, x * 0.08); } }

// ───────────── chords, bass, melody ─────────────
// a wall of detuned saws; cut(t): the filter's edge at each moment
function supersaw(i, secs, notes, v, cut, opts = {}) {
  const V = 7, spread = opts.spread || 0.0085, osc = notes.flatMap((n) => Array.from({ length: V }, (_, k) => { const x = k / (V - 1) * 2 - 1; return { s: new Saw(hz(n) * (1 + x * spread * (0.8 + 0.4 * rnd()))), l: Math.cos((x * 0.8 + 1) * Math.PI / 4), r: Math.sin((x * 0.8 + 1) * Math.PI / 4), g: k === 3 ? 1 : 0.62 }; }));
  const fl = new SVF(), fr = new SVF(), hl = new SVF(), hr = new SVF(), g = v / Math.sqrt(notes.length * V) * 0.62, rel = opts.release || 0.09, n = Math.round((secs + rel * 5) * SR), q = opts.q || 0.9;
  for (let k = 0; k < n && i + k < LEN; k++) { const t = k / SR, e = env(t, opts.attack || 0.004, opts.decay || 0.5, opts.sustain ?? 0.75, rel, secs); if (e < 1e-4 && t > secs) break; let l = 0, r = 0; for (const o of osc) { const s = o.s.next() * o.g; l += s * o.l; r += s * o.r; } const c = cut(t); l = hl.run(fl.run(l, c, q), 140, 0.7, 2) * e * g; r = hr.run(fr.run(r, c, q), 140, 0.7, 2) * e * g; put(duck, i + k, l, r); if (opts.hall) put(hall, i + k, l * opts.hall, r * opts.hall); if (opts.echo) put(echo, i + k, l * opts.echo, r * opts.echo); }
}
function bass(i, secs, n, v = 1, cut = 520) { const a = new Saw(hz(n), 0), b = new Saw(hz(n) * 1.006, 0.3), f = new SVF(); let p = 0; for (let k = 0; k < (secs + 0.06) * SR; k++) { const t = k / SR, e = env(t, 0.003, 0.18, 0.7, 0.018, secs), x = f.run((a.next() + b.next()) * 0.4, cut * (0.6 + 1.5 * Math.exp(-t * 15)), 1.4); p += hz(n) / SR; put(duck, i + k, Math.tanh((x * 1.1 + Math.sin(2 * Math.PI * p) * 0.75) * 1.25) * e * 0.5 * v); } }
// a tropical pluck: half marimba, half steel drum
function pluck(i, n, v = 1, opts = {}) { const f = hz(n), pan = opts.pan || 0, len = opts.len || 0.62; let p = 0, q = 0, w = 0; for (let k = 0; k < len * 2 * SR; k++) { const t = k / SR; p += f / SR; q += f * 3.98 / SR; w += f * 1.004 / SR; const m = Math.sin(2 * Math.PI * q) * 1.5 * Math.exp(-t * 26) * (opts.bright || 1), e = Math.exp(-t / (len * 0.36)) * Math.min(1, t * 900), x = (Math.sin(2 * Math.PI * p + m) * 0.7 + Math.sin(4 * Math.PI * w + m * 0.5) * 0.28 * Math.exp(-t * 6) + noise() * 0.12 * Math.exp(-t * 300)) * e * 0.34 * v; put(dry, i + k, x * (1 - pan), x * (1 + pan)); put(echo, i + k, x * 0.42); put(hall, i + k, x * 0.3); } }
// the lead on the drops: bright, with a little glide into each note
function lead(i, secs, n, v = 1, from = n) { const o = [-0.006, 0, 0.0065].map(() => new Saw(1)), det = [-0.006, 0, 0.0065], f = new SVF(), g = new SVF(); let p = 0; for (let k = 0; k < (secs + 0.16) * SR; k++) { const t = k / SR, vib = 1 + 0.0042 * Math.sin(2 * Math.PI * 5.6 * t) * Math.min(1, t * 5), fr = hz(from + (n - from) * Math.min(1, t / 0.035)) * vib, e = env(t, 0.006, 0.3, 0.62, 0.05, secs); let x = 0; o.forEach((s, j) => { x += s.next(fr * (1 + det[j]) / SR); }); p += fr / SR; const sq = Math.sign(Math.sin(2 * Math.PI * p)) * 0.35; const y = g.run(f.run((x / 3 + sq) * 0.9, 2300 + 3800 * Math.exp(-t * 7), 1.1), 260, 0.7, 2) * e * 0.3 * v; put(duck, i + k, y * 0.95, y); put(echo, i + k, y * 0.34); put(hall, i + k, y * 0.22); } }

const CHORDS = [['D3', 'A3', 'D4', 'F#4', 'A4'], ['E3', 'B3', 'E4', 'G#4', 'B4'], ['F#3', 'C#4', 'F#4', 'A4', 'C#5'], ['A3', 'E4', 'A4', 'C#5', 'E5']].map((c) => c.map(N)), ROOTS = ['D2', 'E2', 'F#2', 'A1'].map(N);
const HOOK = [ // [sixteenth, length, note], a bar a line
  [[0, 3, 'A4'], [3, 3, 'D5'], [6, 2, 'F#5'], [8, 3, 'E5'], [11, 3, 'D5'], [14, 2, 'F#5']],
  [[0, 3, 'E5'], [3, 3, 'B4'], [6, 2, 'E5'], [8, 3, 'G#5'], [11, 3, 'F#5'], [14, 2, 'E5']],
  [[0, 3, 'F#5'], [3, 3, 'C#5'], [6, 2, 'F#5'], [8, 3, 'A5'], [11, 3, 'G#5'], [14, 2, 'F#5']],
  [[0, 3, 'E5'], [3, 3, 'C#5'], [6, 2, 'E5'], [8, 6, 'A5']],
  [[0, 3, 'A4'], [3, 3, 'D5'], [6, 2, 'F#5'], [8, 3, 'A5'], [11, 3, 'F#5'], [14, 2, 'D5']],
  [[0, 3, 'E5'], [3, 3, 'G#5'], [6, 2, 'B5'], [8, 3, 'G#5'], [11, 3, 'E5'], [14, 2, 'G#5']],
  [[0, 3, 'A5'], [3, 3, 'F#5'], [6, 2, 'C#5'], [8, 3, 'F#5'], [11, 3, 'A5'], [14, 2, 'B5']],
  [[0, 3, 'C#6'], [3, 3, 'A5'], [6, 2, 'E5'], [8, 2, 'F#5'], [10, 2, 'G#5'], [12, 4, 'A5']],
];

// ── intro: the sea, soft chords opening up, the tune on plucks
for (let b = 1; b <= 3; b++) supersaw(at(b), BAR * 0.99, CHORDS[(b - 1) % 4], 0.36, (t) => 260 + 260 * (b - 1 + t / BAR) ** 1.6, { attack: 0.35, release: 0.4, sustain: 1, hall: 0.35 });
for (let b = 1; b <= 3; b++) for (const [s, , n] of HOOK[b - 1]) if (b > 1 || s % 6 === 0) pluck(at(b, s), N(n), 0.75 + 0.1 * b, { pan: (s % 4 - 1.5) * 0.12 });
for (let b = 2; b <= 3; b++) for (let s = 0; s < 16; s += 2) hat(at(b, s), 0.18 + 0.12 * (s % 4 === 2) + 0.1 * (b - 2), 0.03, s % 4 ? 0.3 : -0.3);
for (const s of [0, 8]) kick(at(3, s), 0.55); bass(at(3), BAR * 0.95, ROOTS[2], 0.4, 240);
// bar 4: the start lights, three beeps alone; GO lands on bar 5

// ── the two drops
const STAB = [[0, 2.4], [3, 2.4], [6, 1.6], [8, 2.4], [11, 2.4], [14, 1.6]];
function drop(from, bars, big) {
  for (let k = 0; k < bars; k++) {
    const b = from + k, c = CHORDS[k % 4], root = ROOTS[k % 4], lastBar = k === bars - 1, half = k === bars / 2 - 1;
    for (let q = 0; q < 4; q++) if (!(lastBar && q === 3)) kick(at(b, q * 4));
    if (!lastBar) { clap(at(b, 4)); clap(at(b, 12)); } else { clap(at(b, 4)); for (const [s, v] of [[10, 0.5], [12, 0.7], [13, 0.75], [14, 0.85], [15, 1]]) snare(at(b, s), v * 0.7, 200 + s * 6); }
    for (let s = 0; s < 16; s++) hat(at(b, s), (s % 4 === 2 ? 0.75 : s % 2 ? 0.22 : 0.3) * (big ? 1.1 : 1), s % 4 === 2 ? 0.085 : 0.028, s % 2 ? 0.35 : -0.2);
    for (const s of [2, 6, 10, 14]) bass(at(b, s), BEAT * 0.46, root + (s === 14 && k % 2 ? 12 : 0), 1, 560); if (big) for (const s of [3, 11]) bass(at(b, s), BEAT * 0.22, root + 12, 0.5, 900);
    for (const [s, l] of STAB) supersaw(at(b, s), l * BEAT / 4, big ? [...c, c[2] + 12] : c, big ? 0.98 : 0.86, (t) => (big ? 8200 : 5600) * (0.55 + 0.9 * Math.exp(-t * 9)), { decay: 0.16, sustain: 0.55, release: 0.05, hall: 0.12, echo: 0.05 });
    let prev = null; for (const [s, l, n] of HOOK[k % 8]) { const m = N(n); lead(at(b, s), l * BEAT / 4 * 0.9, m, big ? 0.95 : 0.8, prev ?? m); if (big) pluck(at(b, s), m + 12, 0.5, { pan: 0.2, bright: 1.4 }); else pluck(at(b, s), m, 0.5); prev = m; }
    if (half) for (const [s, f] of [[12, 210], [13, 180], [14, 150], [15, 120]]) tom(at(b, s), f, 0.8, (s - 13.5) * 0.25);
  }
}
drop(5, 8, false); drop(19, 8, true);

// ── the garage: half time, plucks and claps, a chord for every vehicle
for (let k = 0; k < 4; k++) {
  const b = 13 + k, c = CHORDS[k % 4]; kick(at(b), 0.9); kick(at(b, 7), 0.5); kick(at(b, 10), 0.6); clap(at(b, 8), 0.8); clap(at(b, 15), 0.25);
  for (let s = 0; s < 16; s += 2) hat(at(b, s), s % 4 ? 0.34 : 0.2, 0.03, s % 4 ? 0.3 : -0.3);
  for (const s of [0, 8]) supersaw(at(b, s), BEAT * 1.7, c, 0.55, (t) => 1100 + 500 * k + 900 * Math.exp(-t * 6), { attack: 0.01, decay: 0.5, sustain: 0.5, release: 0.2, hall: 0.25 });
  for (const s of [0, 7, 10]) bass(at(b, s), BEAT * (s ? 0.6 : 1.4), ROOTS[k % 4], 0.8, 380);
  for (const [s, , n] of HOOK[4 + k]) pluck(at(b, s), N(n), 0.95, { pan: (s % 3 - 1) * 0.22 });
  for (const s of [2, 5, 10, 13]) pluck(at(b, s), c[(s + k) % 5] + 12, 0.4, { pan: s % 2 ? 0.4 : -0.4, len: 0.4 });
}
// ── the build: a roll that doubles, everything rising
for (let k = 0; k < 2; k++) { const b = 17 + k, c = CHORDS[k ? 1 : 0]; for (let s = 0; s < 16; s += k ? (s >= 8 ? 1 : 1) : 2) if (!(k && s >= 14)) snare(at(b, s), (0.22 + 0.5 * (k * 16 + s) / 32) * (s % 4 ? 0.8 : 1), 180 + 5 * (k * 16 + s)); if (!k) for (const s of [0, 4, 8, 12]) kick(at(b, s), 0.8); supersaw(at(b), BAR * (k ? 0.86 : 0.99), [...c, c[2] + 12], 0.75, (t) => 700 + 2900 * ((k + t / BAR) / 2) ** 2, { attack: 0.02, sustain: 1, release: 0.05, hall: 0.2 }); for (const [s, , n] of HOOK[6 + k]) if (!(k && s > 11)) pluck(at(b, s), N(n) + 12 * k, 0.8); }
// ── the end: one last chord on the logo, the tune's goodbye, and the sea
kick(at(27), 1); clap(at(27), 0.9); supersaw(at(27), BAR * 1.5, [...CHORDS[3], N('A2'), N('C#6')], 1, (t) => 600 + 5200 * Math.exp(-t * 1.1), { decay: 1.4, sustain: 0.3, release: 0.7, hall: 0.4 }); bass(at(27), BAR * 1.1, ROOTS[3], 0.9, 420);
for (const [s, n] of [[0, 'A5'], [3, 'E5'], [6, 'C#5'], [8, 'E5'], [11, 'A5'], [14, 'B5'], [16, 'C#6'], [22, 'E6']]) pluck(at(27, s), N(n), 0.9, { pan: (s % 5 - 2) * 0.15, len: s > 14 ? 1.2 : 0.7 });

// ───────────── sound effects ─────────────
function beep(i, f, secs, v) { for (let k = 0; k < secs * SR; k++) { const t = k / SR, e = Math.min(1, t * 400) * Math.min(1, (secs - t) * 60), x = (Math.sin(2 * Math.PI * f * t) + 0.35 * Math.sin(4 * Math.PI * f * t) + 0.15 * Math.sin(6 * Math.PI * f * t)) * e * v * 0.3; put(dry, i + k, x); put(hall, i + k, x * 0.18); } }
// noise swept through a band: up then down (a pass), or only up (a riser)
function sweep(i, secs, f0, f1, f2, v, { pan0 = -0.6, pan1 = 0.6, q = 1.2, rise = false } = {}) { const a = new SVF(), b = new SVF(); for (let k = 0; k < secs * SR; k++) { const u = k / (secs * SR), f = u < 0.5 ? f0 * (f1 / f0) ** (u * 2) : f1 * (f2 / f1) ** (u * 2 - 1), e = rise ? u ** 2.2 * Math.min(1, (1 - u) * 60) : Math.sin(Math.PI * u) ** 1.6, w = noise(), x = (a.run(w, f, q, 1) * 1.6 + b.run(w, f * 1.9, 1, 1) * 0.5) * e * v, p = pan0 + (pan1 - pan0) * u; put(dry, i + k, x * (1 - p) * 0.7, x * (1 + p) * 0.7); put(hall, i + k, x * 0.16); } }
// an engine going by: revs high while it comes, drops as it leaves
function pass(i, secs, f, v, dir = 1) { const a = new Saw(f), b = new Saw(f * 0.503), g = new SVF(); let l = 0; for (let k = 0; k < secs * SR; k++) { const u = k / (secs * SR), x0 = (u - 0.45) * 7, near = 1 / (1 + x0 * x0), shift = 1 - 0.17 * Math.tanh(x0 * 1.2), fr = f * shift * (1 + 0.01 * Math.sin(k / SR * 70)), w = a.next(fr / SR) * 0.6 + b.next(fr * 0.503 / SR) * 0.7 + noise() * 0.28, x = Math.tanh(g.run(w, 700 + 2600 * near, 1.1) * 1.6) * near ** 0.8 * v * Math.min(1, k / 2000) * Math.min(1, (secs * SR - k) / 4000), p = clamp(x0 * 0.28, -0.85, 0.85) * dir; put(dry, i + k, x * (1 - p) * 0.5, x * (1 + p) * 0.5); put(hall, i + k, x * 0.05); } }
function splash(i, v = 1, deep = 0) { const a = new SVF(), b = new SVF(), c = new SVF(); for (let k = 0; k < (0.9 + deep) * SR; k++) { const t = k / SR, e = (Math.exp(-t * (5.5 - 2.5 * deep)) + 0.8 * Math.exp(-t * 34)) * Math.min(1, t * 700), bub = 0.6 + 0.4 * Math.sin(k * 0.011 + 7 * Math.sin(k * 0.0017)), l = (a.run(noise(), 1250 + 2600 * Math.exp(-t * 11), 0.8, 1) + c.run(noise(), 330 - 120 * deep, 1.2, 1) * (0.5 + deep)) * e * bub * v * 0.95, r = (b.run(noise(), 1500 + 2900 * Math.exp(-t * 10), 0.8, 1)) * e * bub * v * 0.95; put(dry, i + k, l * 0.8 + r * 0.2, r * 0.8 + l * 0.2); put(hall, i + k, (l + r) * 0.14); } }
function pop(i, v = 1, f = 520) { let p = 0; for (let k = 0; k < 0.09 * SR; k++) { const t = k / SR; p += f * (1 + 5 * t * 9) / SR; const x = Math.sin(2 * Math.PI * p) * Math.exp(-t * 55) * v * 0.5; put(dry, i + k, x); put(hall, i + k, x * 0.2); } }
// a crowd: lots of filtered noise that breathes, and voices whooping over it
function crowd(i, secs, v, whoops = 14) { const f = [[520, 0.9], [950, 0.7], [1650, 0.45], [2700, 0.22]].map(([c, g]) => ({ c, g, l: new SVF(), r: new SVF() })); for (let k = 0; k < secs * SR; k++) { const t = k / SR, e = Math.min(1, t * 3.5) * Math.min(1, (secs - t) * 0.9) * v, w = 0.75 + 0.25 * Math.sin(t * 8 + 2 * Math.sin(t * 3.1)); let l = 0, r = 0; for (const o of f) { l += o.l.run(noise(), o.c * (1 + 0.05 * Math.sin(t * 5)), 2.2, 1) * o.g; r += o.r.run(noise(), o.c * (1 + 0.05 * Math.cos(t * 4.4)), 2.2, 1) * o.g; } put(dry, i + k, l * e * w * 0.3, r * e * w * 0.3); } for (let n = 0; n < whoops; n++) { const s = i + Math.round(rnd() * Math.max(0.1, secs - 1.1) * SR), f0 = 380 + rnd() * 420, up = 1.35 + rnd() * 0.7, len = 0.3 + rnd() * 0.4, pan = rnd() * 1.6 - 0.8, g = new SVF(), saw = new Saw(f0), vv = v * (0.05 + rnd() * 0.06); for (let k = 0; k < len * SR; k++) { const u = k / (len * SR), fr = f0 * (1 + (up - 1) * Math.sin(Math.PI * Math.min(1, u * 1.25))), x = g.run(saw.next(fr / SR), fr * 2.2, 2.5, 1) * Math.sin(Math.PI * u) ** 0.7 * vv; put(dry, s + k, x * (1 - pan), x * (1 + pan)); put(hall, s + k, x * 0.5); } } }
function sea(from, to, v) { const a = new SVF(), b = new SVF(), i0 = Math.round(from * SR), n = Math.round((to - from) * SR); for (let k = 0; k < n; k++) { const t = k / SR, w = 0.5 + 0.5 * Math.sin(2 * Math.PI * t / 5.2 - 1.2), w2 = 0.5 + 0.5 * Math.sin(2 * Math.PI * t / 6.9 + 1), e = Math.min(1, t / 0.8) * Math.min(1, (to - from - t) / 1.2) * v; put(dry, i0 + k, a.run(noise(), 420 + 1300 * w ** 2, 0.6, 1) * (0.2 + 0.8 * w ** 2) * e * 0.4, b.run(noise(), 420 + 1300 * w2 ** 2, 0.6, 1) * (0.2 + 0.8 * w2 ** 2) * e * 0.4); } }
// an engine blipping its throttle: up fast, then falling back (hold: keeps climbing instead)
function rev(i, secs, f, v, { up = 1.5, pan = 0, hold = false } = {}) { const a = new Saw(f), b = new Saw(f * 0.5), g = new SVF(), h = new SVF(); for (let k = 0; k < secs * SR; k++) { const t = k / SR, u = t / secs, r = hold ? u ** 1.3 : Math.min(1, t / 0.11) * Math.exp(-Math.max(0, t - 0.11) * 5.5), fr = f * (1 + up * r) * (1 + 0.012 * Math.sin(t * 190)), throb = 0.7 + 0.3 * Math.sin(2 * Math.PI * fr * 0.25 * t), w = a.next(fr / SR) * 0.6 + b.next(fr * 0.5 / SR) * 0.8 + noise() * (0.12 + 0.3 * r), x = Math.tanh(h.run(g.run(w, 500 + 2600 * r, 1.3), 55, 0.7, 2) * 1.8) * throb * (0.25 + 0.75 * r) * v * Math.min(1, t * 60) * Math.min(1, (secs - t) * 18); put(dry, i + k, x * (1 - pan) * 0.6, x * (1 + pan) * 0.6); put(hall, i + k, x * 0.07); } }
// tires sliding: two narrow, wavering bands of noise
function screech(i, secs, f, v, pan0 = -0.4, pan1 = 0.4) { const a = new SVF(), b = new SVF(), c = new SVF(); let w = 0; for (let k = 0; k < secs * SR; k++) { const t = k / SR, u = t / secs; w += (noise() - w) * 0.0009; const fr = f * (1 + 0.05 * Math.sin(t * 41) + 1.4 * w) * (1 - 0.1 * u), n = noise(), e = Math.min(1, t * 22) * Math.min(1, (secs - t) * 7) * (0.8 + 0.2 * Math.sin(t * 160)), x = Math.tanh((a.run(n, fr, 16, 1) * 0.9 + b.run(n, fr * 1.51, 14, 1) * 0.45 + c.run(n, 3800, 1, 1) * 0.1) * 1.6) * e * v, p = pan0 + (pan1 - pan0) * u; put(dry, i + k, x * (1 - p) * 0.6, x * (1 + p) * 0.6); put(hall, i + k, x * 0.1); } }
// a firework: a thump far away, then crackles
function firework(i, v, pan = 0) { const a = new SVF(), b = new SVF(); for (let k = 0; k < 0.7 * SR; k++) { const t = k / SR, x = a.run(noise(), 60 + 260 * Math.exp(-t * 14), 0.9) * Math.exp(-t * 6.5) * Math.min(1, t * 500) * 1.9 * v; put(dry, i + k, x * (1 - pan * 0.6), x * (1 + pan * 0.6)); put(hall, i + k, x * 0.35); } for (let n = 0; n < 46; n++) { const s = i + Math.round((0.1 + 0.9 * rnd() ** 1.4) * SR), g = v * 0.16 * (0.3 + 0.7 * rnd()), p = pan + (rnd() - 0.5) * 0.8; for (let k = 0; k < 0.012 * SR; k++) { const x = b.run(noise(), 4200, 0.9, 1) * Math.exp(-k / SR * 420) * g; put(dry, s + k, x * (1 - p), x * (1 + p)); put(hall, s + k, x * 0.4); } } }
rev(at(4), 0.46, 74, 0.8, { pan: -0.3 }); rev(at(4, 4), 0.46, 98, 0.75, { pan: 0.35 }); rev(at(4, 8), 0.46, 66, 0.85, { pan: -0.15 }); rev(at(4, 11), BEAT * 1.3, 78, 0.95, { up: 2.1, hold: true, pan: 0.1 });
screech(at(9, 1), 0.82, 1040, 0.52); screech(at(9, 8), 0.85, 1240, 0.55, 0.5, -0.4); sweep(at(8, 8), BEAT * 1.4, 260, 1500, 420, 0.5, { q: 0.8 });
sweep(at(11, 8), BEAT * 1.8, 220, 1900, 500, 0.55, { q: 0.8, pan0: 0, pan1: 0 }); sweep(at(12, 0), BEAT * 1.5, 420, 2400, 700, 0.42, { pan0: 0.5, pan1: -0.5 }); sweep(at(12, 8), BEAT * 1.7, 180, 1300, 380, 0.55, { q: 0.8, pan0: -0.4, pan1: 0.4 });
sweep(at(25), BEAT * 2.4, 2600, 1500, 320, 0.5, { q: 0.7, pan0: 0, pan1: 0 });
for (const [s, v, p] of [[0.02, 0.55, -0.5], [0.35, 0.4, 0.5], [0.7, 0.45, -0.3], [0.94, 0.5, 0.6], [1.3, 0.4, -0.6], [1.64, 0.42, 0.3], [1.9, 0.5, -0.2], [2.3, 0.42, 0.6], [2.7, 0.4, -0.5], [3.1, 0.38, 0.2], [3.6, 0.34, -0.4], [4.1, 0.3, 0.5]]) firework(at(27) + Math.round(s * SR), v, p);
sea(0, 3 * BAR + 0.5, 0.75); sea(26 * BAR, BARS * BAR, 0.8);
for (const s of [0, 4, 8]) beep(at(4, s), 660, 0.17, 1); beep(at(5), 1320, 0.42, 0.75); // 3, 2, 1, GO
crowd(at(4), BAR * 1.6, 0.5, 8); sweep(at(4, 8), BEAT * 2, 300, 1500, 7000, 0.5, { rise: true, pan0: 0, pan1: 0 });
crash(at(5)); boom(at(5), 0.8); pass(at(5), 1.5, 150, 0.5, 1); pass(at(5, 5), 1.4, 118, 0.42, -1); pass(at(6), 1.3, 176, 0.34, 1);
crash(at(9), 0.7); sweep(at(8, 10), BEAT * 1.5, 400, 3000, 900, 0.5); sweep(at(10, 12), BEAT * 1.6, 500, 3600, 800, 0.5, { pan0: 0.6, pan1: -0.6 });
crash(at(13), 0.8); boom(at(13), 0.6); for (let k = 0; k < 8; k++) { sweep(at(13, k * 8 - 2), BEAT * 0.9, 900, 4200, 1400, 0.3, { pan0: k % 2 ? 0.5 : -0.5, pan1: k % 2 ? -0.5 : 0.5 }); pop(at(13, k * 8), 0.5, 380 + 40 * k); }
sweep(at(17), BAR * 2 - 0.12, 250, 1500, 9500, 0.75, { rise: true, pan0: 0, pan1: 0, q: 0.9 }); { const s = new Saw(110), g = new SVF(); for (let k = 0; k < (BAR * 2 - 0.15) * SR; k++) { const u = k / (BAR * 2 * SR), x = g.run(s.next(hz(57 + 24 * u) / SR), 900 + 4000 * u, 1, 0) * u ** 2 * 0.1; put(dry, at(17) + k, x); put(hall, at(17) + k, x * 0.5); } }
crash(at(19)); boom(at(19), 1); crash(at(23), 0.8); crash(at(27), 1.1); boom(at(27), 1.1); sweep(at(26, 8), BEAT * 2, 300, 1800, 8000, 0.5, { rise: true, pan0: 0, pan1: 0 });
export const FX = { splash, pop, sweep, pass, crowd, at };
crowd(at(26), BAR * 1.9, 0.75, 22);
// what happens in the second half, on the beat it happens (the film is cut to these)
for (const [b, s, v] of [[19, 12, 0.95], [20, 4, 0.9], [20, 12, 0.8]]) { sweep(at(b, s - 3), BEAT * 0.75, 700, 2600, 900, 0.35); splash(at(b, s), v); }
pop(at(19, 4), 0.7, 420); pop(at(21, 6), 0.8, 300); pop(at(21, 10), 0.9, 620); splash(at(22, 8), 0.5);
sweep(at(22, 10), BAR * 0.9, 120, 700, 300, 1.1, { q: 0.7, pan0: 0, pan1: 0 }); splash(at(23, 4), 1.2, 0.8); splash(at(23, 10), 0.8, 0.5);
pass(at(24), 1.4, 160, 0.4, -1); pass(at(25), 1.4, 130, 0.4, 1); splash(at(27), 0.9, 0.9);

// ───────────── mixing ─────────────
// echo: three sixteenths, left and right by turns
{ const d = Math.round(BEAT * 0.75 * SR), fb = 0.44, l = new Float32Array(LEN), r = new Float32Array(LEN), fl = new SVF(), fr = new SVF(); for (let i = 0; i < LEN; i++) { const a = i >= d ? r[i - d] : 0, b = i >= d ? l[i - d] : 0; l[i] = fl.run((echo[0][i] + echo[1][i]) * 0.5 + a * fb, 3600, 0.7); r[i] = fr.run(b * (fb + 0.3), 3600, 0.7); duck[0][i] += l[i] * 0.62; duck[1][i] += r[i] * 0.62; hall[0][i] += l[i] * 0.14; hall[1][i] += r[i] * 0.14; } }
// hall: the sound through two seconds of fading noise (by FFT, a block at a time)
function fft(re, im, inv) { const n = re.length; for (let i = 1, j = 0; i < n; i++) { let b = n >> 1; for (; j & b; b >>= 1) j ^= b; j ^= b; if (i < j) { let t = re[i]; re[i] = re[j]; re[j] = t; t = im[i]; im[i] = im[j]; im[j] = t; } } for (let len = 2; len <= n; len <<= 1) { const a = 2 * Math.PI / len * (inv ? -1 : 1), wr = Math.cos(a), wi = Math.sin(a), h = len >> 1; for (let i = 0; i < n; i += len) { let cr = 1, ci = 0; for (let k = 0; k < h; k++) { const u = i + k, v = u + h, xr = re[v] * cr - im[v] * ci, xi = re[v] * ci + im[v] * cr; re[v] = re[u] - xr; im[v] = im[u] - xi; re[u] += xr; im[u] += xi; const t = cr * wr - ci * wi; ci = cr * wi + ci * wr; cr = t; } } } if (inv) for (let i = 0; i < n; i++) { re[i] /= n; im[i] /= n; } }
{ const size = 1 << 18, irLen = Math.round(2.1 * SR), block = size - irLen; for (const ch of [0, 1]) { const hr = new Float64Array(size), hi = new Float64Array(size), lp = new SVF(), hp = new SVF(); for (let i = 0; i < irLen; i++) { const t = i / SR; hr[i] = t < 0.012 ? 0 : hp.run(lp.run(noise(), 6800 * Math.exp(-t * 1.1) + 900, 0.7), 260, 0.7, 2) * Math.exp(-t * 2.9) * 0.055; } fft(hr, hi); const src = hall[ch]; for (let o = 0; o < LEN; o += block) { const re = new Float64Array(size), im = new Float64Array(size); for (let i = 0; i < block && o + i < LEN; i++) re[i] = src[o + i]; fft(re, im); for (let i = 0; i < size; i++) { const a = re[i] * hr[i] - im[i] * hi[i]; im[i] = re[i] * hi[i] + im[i] * hr[i]; re[i] = a; } fft(re, im, true); for (let i = 0; i < size && o + i < LEN; i++) dry[ch][o + i] += re[i] * 1.5; } } }
// everything tonal ducks under each kick: the pumping of house music
const pump = new Float32Array(LEN).fill(1); for (const i of kicks) for (let k = 0; k < 0.36 * SR && i + k < LEN; k++) { const t = k / SR, g = t < 0.012 ? 1 - 0.78 * (t / 0.012) : 1 - 0.78 * Math.exp(-(((t - 0.012) / 0.12) ** 1.5)); if (g < pump[i + k]) pump[i + k] = g; }
const out = stereo(); for (const ch of [0, 1]) { const low = new SVF(), sa = 1 - Math.exp(-2 * Math.PI * 3000 / SR); let soft = 0; for (let i = 0; i < LEN; i++) { const x = duck[ch][i] * pump[i] * 0.9 + dry[ch][i] * 0.8 + drums[ch][i] * 0.92; const y = low.run(x, 28, 0.7, 2); soft += sa * (y - soft); out[ch][i] = y + (y - soft) * 0.85; } } // (and a lift for everything above 3 kHz)
// the master: gentle squeeze, a limiter that looks ahead, fades at the ends
{ let e = 0; const g = new Float32Array(LEN); for (let i = 0; i < LEN; i++) { const p = Math.max(Math.abs(out[0][i]), Math.abs(out[1][i])); e = p > e ? e + (p - e) * 0.02 : e + (p - e) * 0.00012; g[i] = e > 0.5 ? (0.5 / e) ** 0.32 : 1; } const drive = 0.98, look = 240; let peak = 0, gain = 1; const win = new Float32Array(LEN); for (let i = 0; i < LEN; i++) { for (const ch of [0, 1]) out[ch][i] = Math.tanh(out[ch][i] * g[i] * drive) * 0.985; win[i] = Math.max(Math.abs(out[0][i]), Math.abs(out[1][i])); } for (let i = 0; i < LEN; i++) { let m = 0; for (let k = 0; k < look; k += 8) m = Math.max(m, win[Math.min(LEN - 1, i + k)]); const want = m > 0.89 ? 0.89 / m : 1; gain = want < gain ? gain + (want - gain) * 0.03 : gain + (want - gain) * 0.0004; const f = Math.min(1, i / (0.05 * SR)) * Math.min(1, (LEN - i) / (1.6 * SR)); for (const ch of [0, 1]) { out[ch][i] = clamp(out[ch][i] * gain, -0.96, 0.96) * f; peak = Math.max(peak, Math.abs(out[ch][i])); } } console.log('peak', peak.toFixed(3)); }
const file = process.argv[2] || fileURLToPath(new URL('./out/soundtrack.wav', import.meta.url)); fs.mkdirSync(file.replace(/[^/]+$/, ''), { recursive: true });
const b = Buffer.alloc(44 + LEN * 4); b.write('RIFF', 0); b.writeUInt32LE(36 + LEN * 4, 4); b.write('WAVEfmt ', 8); b.writeUInt32LE(16, 16); b.writeUInt16LE(1, 20); b.writeUInt16LE(2, 22); b.writeUInt32LE(SR, 24); b.writeUInt32LE(SR * 4, 28); b.writeUInt16LE(4, 32); b.writeUInt16LE(16, 34); b.write('data', 36); b.writeUInt32LE(LEN * 4, 40);
for (let i = 0; i < LEN; i++) { b.writeInt16LE(Math.round(out[0][i] * 32767), 44 + i * 4); b.writeInt16LE(Math.round(out[1][i] * 32767), 46 + i * 4); } fs.writeFileSync(file, b); console.log('wrote', file.split('/').slice(-2).join('/'), (LEN / SR).toFixed(2) + ' s');
