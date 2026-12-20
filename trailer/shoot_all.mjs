// Films everything that is still missing, and can be interrupted at any time:
//   node trailer/shoot_all.mjs [fps=30]
// Put a file named PAUSE in this folder to get Studio back (within about ten seconds it is in Edit mode again, and
// FILMING is gone); take PAUSE away and the filming goes on where it stopped. It also waits while somebody plays.
import fs from 'node:fs'; import { fileURLToPath } from 'node:url'; import { spawnSync } from 'node:child_process'; import { SHOTS } from './shots.mjs';
const here = (p) => fileURLToPath(new URL(p, import.meta.url)), fps = process.argv[2] || '30', sleep = (ms) => new Promise((r) => setTimeout(r, ms)), count = (s) => Math.round((s.at + s.len) * fps) - Math.round(s.at * fps), FILMING = here('./FILMING');
const missing = () => SHOTS.filter((s) => { const d = here(`./frames/${fps}/${s.name}`); return !fs.existsSync(d) || fs.readdirSync(d).length < count(s); }); let trouble = 0; const began = Date.now();
while (missing().length) {
  if (fs.existsSync(here('./PAUSE'))) { await sleep(3000); continue; }
  fs.writeFileSync(FILMING, new Date().toISOString()); const before = missing().length, r = spawnSync('node', [here('./film.mjs'), 'shoot', fps, ...missing().map((s) => s.name), '--keep'], { encoding: 'utf8', maxBuffer: 1 << 26 }); fs.rmSync(FILMING, { force: true });
  console.log(new Date().toLocaleTimeString(), (r.stdout || '').trim().split('\n').slice(-60).join('\n'), (r.stderr || '').trim().slice(-600)); console.log(`${missing().length} of ${SHOTS.length} shots still to film`);
  if (r.status === 2) { await sleep(20000); continue; } // somebody is playing
  if (missing().length === before && !fs.existsSync(here('./PAUSE'))) { if (++trouble >= 3) { console.log('no progress three times: giving up'); process.exit(1); } await sleep(15000); } else trouble = 0;
}
console.log(`everything is filmed, after ${((Date.now() - began) / 60000).toFixed(0)} minutes`);
