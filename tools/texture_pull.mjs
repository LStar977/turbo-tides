// Copies the textures of the generated vehicle models out of Studio as PNGs, for paint_texture.mjs.
//   node tools/texture_pull.mjs <outDir>        (reads VehicleRaw from the workspace or ServerStorage)
import { pickStudio } from './pick_studio.mjs';
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { writePNG } from './png.mjs';
const out = process.argv[2]; fs.mkdirSync(out, { recursive: true });
const srv = spawn('/Applications/RobloxStudio.app/Contents/MacOS/StudioMCP', [], { stdio: ['pipe', 'pipe', 'ignore'] });
let buf = '', next = 1; const waiting = new Map();
srv.stdout.on('data', (d) => { buf += d; for (let i; (i = buf.indexOf('\n')) >= 0;) { const l = buf.slice(0, i).trim(); buf = buf.slice(i + 1); if (!l) continue; try { const m = JSON.parse(l); if (m.id && waiting.has(m.id)) { waiting.get(m.id)(m); waiting.delete(m.id); } } catch { /* skip */ } } });
const rpc = (method, params) => new Promise((res) => { const id = next++; waiting.set(id, res); srv.stdin.write(JSON.stringify({ jsonrpc: '2.0', id, method, params }) + '\n'); });
await rpc('initialize', { protocolVersion: '2025-06-18', capabilities: {}, clientInfo: { name: 'claude-code-cli', version: '1.0' } });
srv.stdin.write(JSON.stringify({ jsonrpc: '2.0', method: 'notifications/initialized' }) + '\n');
let studio = null;
for (let t = 0; t < 30 && !studio; t++) { const r = await rpc('tools/call', { name: 'list_roblox_studios', arguments: {} }); studio = pickStudio(r.result?.content?.[0]?.text); if (!studio) await new Promise((r) => setTimeout(r, 1000)); }
const luau = async (code) => { const r = await rpc('tools/call', { name: 'execute_luau', arguments: { code, datamodel_type: 'Edit', studio_id: studio } }); const t = (r.result?.content || []).map((c) => c.text || '').join('\n'); if (r.error || r.result?.isError) throw new Error(r.error ? JSON.stringify(r.error) : t); return t; };
const list = (await luau(`
local out = {}
for _, m in ipairs((workspace:FindFirstChild("VehicleRaw") or game:GetService("ServerStorage").VehicleRaw):GetChildren()) do
	for _, p in ipairs(m:GetDescendants()) do
		if p:IsA("MeshPart") and p.TextureID ~= "" then out[#out + 1] = m.Name .. "|" .. p.Name:gsub("_geom", ""):gsub(" ", "_") .. "|" .. p.TextureID end
	end
end
return table.concat(out, "\\n")`)).split('\n').filter(Boolean).map((l) => l.split('|'));
console.log(list.length, 'textures');
const CHUNK = 72000; // bytes per reply: Studio cuts replies off at about 100,000 characters
for (const [model, part, id] of list) {
  const t0 = Date.now();
  const head = await luau(`
local AS = game:GetService("AssetService")
local ok, img = pcall(function() return AS:CreateEditableImageAsync(Content.fromUri("${id}")) end)
if not ok then return "ERR " .. tostring(img) end
local size = img.Size
shared.TTPixels = img:ReadPixelsBuffer(Vector2.zero, size)
img:Destroy()
return ("%d %d %d"):format(size.X, size.Y, buffer.len(shared.TTPixels))`);
  if (head.startsWith('ERR')) { console.log(model, part, head); continue; }
  const [w, h, len] = head.split(' ').map(Number), px = Buffer.alloc(len);
  for (let o = 0; o < len; o += CHUNK) {
    const n = Math.min(CHUNK, len - o);
    const b64 = await luau(`
local ES = game:GetService("EncodingService")
local part = buffer.create(${n})
buffer.copy(part, 0, shared.TTPixels, ${o}, ${n})
return buffer.tostring(ES:Base64Encode(part))`);
    const got = Buffer.from(b64, 'base64'); if (got.length !== n) throw new Error(`short piece at ${o}: ${got.length} of ${n}`);
    got.copy(px, o);
  }
  writePNG(path.join(out, `${model}__${part}.png`), { w, h, d: new Uint8Array(px) });
  console.log(`${model} ${part}: ${w}x${h} in ${((Date.now() - t0) / 1000).toFixed(1)} s`);
}
await luau('shared.TTPixels = nil return "ok"');
srv.kill(); process.exit(0);
