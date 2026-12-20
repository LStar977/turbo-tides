// How loud a stretch sounds (A-weighted), and the volume that brings it to a target. Recordings: SOUND_DIR.
// node level.mjs "file|from|to|target" ...   loudness as heard (A-weighted) of a stretch, and the volume that brings it to the target
import fs from 'node:fs';
const VOL = 0.06, DIR = (process.env.SOUND_DIR || 'tools/out/sound_rec') + '/';
const aw = (f) => { const f2 = f * f, r = (12194 ** 2 * f2 * f2) / ((f2 + 20.6 ** 2) * Math.sqrt((f2 + 107.7 ** 2) * (f2 + 737.9 ** 2)) * (f2 + 12194 ** 2)); return r * 1.2589; };
function fft(re, im) { const n = re.length; for (let i = 1, j = 0; i < n; i++) { let b = n >> 1; for (; j & b; b >>= 1) j ^= b; j ^= b; if (i < j) { [re[i], re[j]] = [re[j], re[i]]; [im[i], im[j]] = [im[j], im[i]]; } } for (let len = 2; len <= n; len <<= 1) { const a = -2 * Math.PI / len, wr = Math.cos(a), wi = Math.sin(a); for (let i = 0; i < n; i += len) { let cr = 1, ci = 0; for (let k = 0; k < len / 2; k++) { const p = i + k, q = p + len / 2, tr = re[q] * cr - im[q] * ci, ti = re[q] * ci + im[q] * cr; re[q] = re[p] - tr; im[q] = im[p] - ti; re[p] += tr; im[p] += ti; const t = cr * wr - ci * wi; ci = cr * wi + ci * wr; cr = t; } } } }
export function level(id, from, to) {
  const f = fs.readdirSync(DIR).find((n) => n.startsWith(id + '@')); if (!f) return null;
  const [, start, speed] = f.replace('.wav', '').split('@').map(Number), b = fs.readFileSync(DIR + f), d = new Int16Array(b.buffer.slice(b.byteOffset + 44, b.byteOffset + b.length - ((b.length - 44) % 2))), SR = 22050;
  const a = Math.max(0, Math.round(((from - start) / speed) * SR)), z = Math.min(d.length, Math.round(((to - start) / speed) * SR)), N = 4096; let pow = 0, raw = 0, n = 0, peak = 0;
  for (let i = a; i < z; i++) peak = Math.max(peak, Math.abs(d[i]) / 32768);
  for (let i = a; i + N <= z || n === 0; i += N / 2) { const re = new Float64Array(N), im = new Float64Array(N); for (let k = 0; k < N; k++) { const w = 0.5 - 0.5 * Math.cos((2 * Math.PI * k) / N); re[k] = ((d[i + k] || 0) / 32768) * w; } fft(re, im); let p = 0, r = 0; for (let k = 1; k < N / 2; k++) { const e = (re[k] ** 2 + im[k] ** 2) * 2 / (N * N * 0.375), hz = (k * SR) / N / speed; r += e; p += e * aw(hz) ** 2; } pow += p; raw += r; n++; if (i + N > z) break; }
  return { a: 10 * Math.log10(pow / n + 1e-14) - 20 * Math.log10(VOL), raw: 10 * Math.log10(raw / n + 1e-14) - 20 * Math.log10(VOL), peak: 20 * Math.log10(peak + 1e-9) - 20 * Math.log10(VOL) };
}
if (process.argv[1].endsWith('level.mjs')) for (const j of process.argv.slice(2)) { const [id, from, to, target] = j.split('|'), l = level(id, Number(from), Number(to)); console.log(l ? `${id} ${from}-${to}: heard ${l.a.toFixed(1)} dB, raw ${l.raw.toFixed(1)}, peak ${l.peak.toFixed(1)}${target ? `  -> volume ${(10 ** ((Number(target) - l.a) / 20)).toFixed(2)} for ${target}` : ''}` : id + ' not recorded'); }
