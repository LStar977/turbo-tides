// Uploads the images vehicle_textures.mjs made to the signed-in Roblox account and notes their ids. Images
// whose name already has an id are skipped: delete their line in the json to upload them again.
//   node tools/texture_upload.mjs <paintDir> tools/out/vehicle_textures.json
import { pickStudio } from './pick_studio.mjs';
import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path'; import { spawn } from 'node:child_process';
const dir = process.argv[2], outFile = process.argv[3], names = JSON.parse(fs.readFileSync(path.join(dir, 'uploads.json')));
const done = fs.existsSync(outFile) ? JSON.parse(fs.readFileSync(outFile)) : {};
const server = http.createServer((q, r) => { const f = path.join(dir, path.basename(decodeURIComponent(q.url.split('?')[0]))); if (!fs.existsSync(f)) { r.writeHead(404); return r.end(); } r.writeHead(200, { 'content-type': 'image/png' }); fs.createReadStream(f).pipe(r); });
await new Promise((r) => server.listen(8791, '127.0.0.1', r));
const srv = spawn('/Applications/RobloxStudio.app/Contents/MacOS/StudioMCP', [], { stdio: ['pipe', 'pipe', 'ignore'] });
let buf = '', next = 1; const waiting = new Map();
srv.stdout.on('data', (d) => { buf += d; for (let i; (i = buf.indexOf('\n')) >= 0;) { const l = buf.slice(0, i).trim(); buf = buf.slice(i + 1); if (!l) continue; try { const m = JSON.parse(l); if (m.id && waiting.has(m.id)) { waiting.get(m.id)(m); waiting.delete(m.id); } } catch {} } });
const rpc = (method, params) => new Promise((r) => { const id = next++; waiting.set(id, r); srv.stdin.write(JSON.stringify({ jsonrpc: '2.0', id, method, params }) + '\n'); });
await rpc('initialize', { protocolVersion: '2025-06-18', capabilities: {}, clientInfo: { name: 'claude-code-cli', version: '1.0' } });
srv.stdin.write(JSON.stringify({ jsonrpc: '2.0', method: 'notifications/initialized' }) + '\n');
let studio; for (let t = 0; t < 30 && !studio; t++) { const r = await rpc('tools/call', { name: 'list_roblox_studios', arguments: {} }); studio = pickStudio(r.result?.content?.[0]?.text); if (!studio) await new Promise((r) => setTimeout(r, 1000)); }
const todo = names.filter((n) => !done[n]);
for (let i = 0; i < todo.length; i += 6) {
  const batch = todo.slice(i, i + 6), t0 = Date.now();
  const r = await rpc('tools/call', { name: 'upload_image', arguments: { studio_id: studio, imagePaths: batch.map((n) => `http://127.0.0.1:8791/${n}.png`) } });
  const text = (r.result?.content || []).map((c) => c.text || '').join('\n') || JSON.stringify(r.error);
  for (const n of batch) { const m = text.match(new RegExp(`${n}\\.png"?\\s*[:=]\\s*"?(?:rbxassetid://)?(\\d+)`)); if (m) done[n] = 'rbxassetid://' + m[1]; }
  fs.writeFileSync(outFile, JSON.stringify(done, null, 1));
  console.log(`${Object.keys(done).length}/${names.length} uploaded (${((Date.now() - t0) / 1000).toFixed(0)} s)` + (batch.every((n) => done[n]) ? '' : '  reply: ' + text.slice(0, 400)));
  if (i === 0 && !batch.some((n) => done[n])) break;
}
server.close(); srv.kill(); process.exit(0);
