// Runs Coral Coast build scripts in Studio's edit session, each with the shared helpers
// (studio/coast/_lib.luau) in front.   node tools/studio_build.mjs road landmarks props race_area
import { pickStudio } from './pick_studio.mjs';
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const names = process.argv.slice(2);
if (!names.length) { console.error('usage: studio_build.mjs <script> [...]  (scripts in studio/coast)'); process.exit(2); }
const srv = spawn('/Applications/RobloxStudio.app/Contents/MacOS/StudioMCP', [], { stdio: ['pipe', 'pipe', 'ignore'] });
let buf = '', next = 1; const waiting = new Map();
srv.stdout.on('data', (d) => { buf += d; for (let i; (i = buf.indexOf('\n')) >= 0;) { const l = buf.slice(0, i).trim(); buf = buf.slice(i + 1); if (!l) continue; try { const m = JSON.parse(l); if (m.id && waiting.has(m.id)) { waiting.get(m.id)(m); waiting.delete(m.id); } } catch { /* skip */ } } });
const rpc = (method, params) => new Promise((res) => { const id = next++; waiting.set(id, res); srv.stdin.write(JSON.stringify({ jsonrpc: '2.0', id, method, params }) + '\n'); });
await rpc('initialize', { protocolVersion: '2025-06-18', capabilities: {}, clientInfo: { name: 'claude-code-cli', version: '1.0' } });
srv.stdin.write(JSON.stringify({ jsonrpc: '2.0', method: 'notifications/initialized' }) + '\n');
let studio = null;
for (let t = 0; t < 30 && !studio; t++) { const r = await rpc('tools/call', { name: 'list_roblox_studios', arguments: {} }); studio = pickStudio(r.result?.content?.[0]?.text); if (!studio) await new Promise((r) => setTimeout(r, 1000)); }
if (!studio) { console.error('Studio is not connected'); process.exit(1); }
const lib = fs.readFileSync(path.join(root, 'studio/coast/_lib.luau'), 'utf8');
let failed = false;
for (const n of names) {
  const code = lib + '\n' + fs.readFileSync(path.join(root, 'studio/coast', n + '.luau'), 'utf8');
  const t0 = Date.now();
  const r = await rpc('tools/call', { name: 'execute_luau', arguments: { code, datamodel_type: 'Edit', studio_id: studio } });
  const text = (r.result?.content || []).map((c) => c.text || '').join('\n');
  const bad = r.error || r.result?.isError || /error|attempt to/i.test(text.slice(0, 200));
  console.log(`[${n}] ${((Date.now() - t0) / 1000).toFixed(1)} s: ${r.error ? JSON.stringify(r.error) : text}`);
  if (bad) failed = true;
}
srv.kill(); process.exit(failed ? 1 : 0);
