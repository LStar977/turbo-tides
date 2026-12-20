// Finds the steady stretches of a recording, for loops.
// node analyze.mjs <wav> ...   loudness, pitch and brightness over time, and the steadiest stretches
import fs from 'node:fs'; import path from 'node:path';
for (const f of process.argv.slice(2)) {
  const [id, start, speed] = path.basename(f, '.wav').split('@').map(Number), b = fs.readFileSync(f), d = new Int16Array(b.buffer.slice(b.byteOffset + 44, b.byteOffset + b.length - ((b.length - 44) % 2))), SR = 22050;
  const x = Float32Array.from(d, (v) => v / 32768); let peak = 0; for (let i = 2200; i < x.length - 1100; i++) peak = Math.max(peak, Math.abs(x[i])); const g = peak > 0 ? 0.9 / peak : 1;
  const N = 4096, hop = Math.round(SR * 0.125), rows = [];
  for (let i = 0; i + N < x.length; i += hop) {
    let e = 0, zc = 0; for (let k = 0; k < N; k++) { const v = x[i + k] * g; e += v * v; if (k && (x[i + k] >= 0) !== (x[i + k - 1] >= 0)) zc++; }
    const rms = Math.sqrt(e / N);
    // pitch by autocorrelation, 25 to 500 Hz as recorded
    let best = 0, lag = 0; for (let L = Math.floor(SR / 500); L < SR / 25; L++) { let s = 0, e1 = 0, e2 = 0; for (let k = 0; k < N - L; k += 2) { const p = x[i + k], q = x[i + k + L]; s += p * q; e1 += p * p; e2 += q * q; } const r = s / Math.sqrt(e1 * e2 + 1e-12); if (r > best + 0.02) { best = r; lag = L; } }
    rows.push({ t: start + (i / SR) * speed, db: 20 * Math.log10(rms + 1e-6), f: lag ? SR / lag / speed : 0, r: best, z: (zc / N) * SR / 2 / speed });
  }
  console.log(`\n### ${id} from ${start}s at speed ${speed}: ${rows.length} frames, peak ${(20 * Math.log10(peak)).toFixed(0)} dB`);
  let line = ''; const step = Math.max(1, Math.round(rows.length / 40)); for (let i = 0; i < rows.length; i += step) line += `${rows[i].t.toFixed(1)}:${rows[i].db.toFixed(0)}dB/${rows[i].f.toFixed(0)}Hz/${rows[i].r.toFixed(1)}/${(rows[i].z / 1000).toFixed(1)}k  `; console.log(line);
  // steadiest windows of about 2 s: little change in loudness and brightness
  const n = Math.max(6, Math.round(2 / (0.125 * speed))), wins = []; for (let i = 0; i + n <= rows.length; i++) { const w = rows.slice(i, i + n), m = (k) => w.reduce((a, r) => a + r[k], 0) / n, sd = (k) => Math.sqrt(w.reduce((a, r) => a + (r[k] - m(k)) ** 2, 0) / n); if (m('db') < -34) continue; wins.push({ a: w[0].t, b: w[n - 1].t, db: m('db'), f: m('f'), z: m('z'), score: sd('db') + (sd('z') / (m('z') + 50)) * 12 }); }
  wins.sort((p, q) => p.score - q.score); const keep = []; for (const w of wins) { if (keep.every((k) => Math.abs(k.a - w.a) > 1.6)) keep.push(w); if (keep.length === 5) break; }
  console.log('steady: ' + keep.map((w) => `${w.a.toFixed(1)}-${w.b.toFixed(1)}s (${w.db.toFixed(0)}dB, ~${w.f.toFixed(0)}Hz, ${(w.z / 1000).toFixed(1)}k, wobble ${w.score.toFixed(1)})`).join('  '));
}
