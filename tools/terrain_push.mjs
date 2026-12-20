// Turbo Tides: writes the Coral Coast terrain (tools/out/coast_terrain.bin, from terrain_design.mjs)
// into Studio's edit session, piece by piece over one connection, then fills the open sea around
// the island. Run studio/coast/road.luau afterwards: it hollows out the tunnel again.
//   node tools/terrain_push.mjs            (Studio must be in edit mode, not a playtest)
import { pickStudio } from './pick_studio.mjs';
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { GRID } from './terrain_design.mjs';
import { road } from './track_design.mjs';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const bin = fs.readFileSync(path.join(root, 'tools/out/coast_terrain.bin'));
const { x0, z0, nx, nz, yMin, layers } = GRID, n = nx * nz;

// ───────────── one connection to Studio's MCP server ─────────────
const srv = spawn('/Applications/RobloxStudio.app/Contents/MacOS/StudioMCP', [], { stdio: ['pipe', 'pipe', 'ignore'] });
let buf = '', next = 1; const waiting = new Map();
srv.stdout.on('data', (d) => { buf += d; for (let i; (i = buf.indexOf('\n')) >= 0;) { const l = buf.slice(0, i).trim(); buf = buf.slice(i + 1); if (!l) continue; try { const m = JSON.parse(l); if (m.id && waiting.has(m.id)) { waiting.get(m.id)(m); waiting.delete(m.id); } } catch { /* skip */ } } });
const rpc = (method, params) => new Promise((res) => { const id = next++; waiting.set(id, res); srv.stdin.write(JSON.stringify({ jsonrpc: '2.0', id, method, params }) + '\n'); });
await rpc('initialize', { protocolVersion: '2025-06-18', capabilities: {}, clientInfo: { name: 'claude-code-cli', version: '1.0' } });
srv.stdin.write(JSON.stringify({ jsonrpc: '2.0', method: 'notifications/initialized' }) + '\n');
let studio = null;
for (let t = 0; t < 30 && !studio; t++) { const r = await rpc('tools/call', { name: 'list_roblox_studios', arguments: {} }); studio = pickStudio(r.result?.content?.[0]?.text); if (!studio) await new Promise((r) => setTimeout(r, 1000)); }
if (!studio) { console.error('Studio is not connected'); process.exit(1); }
async function luau(code) {
  const r = await rpc('tools/call', { name: 'execute_luau', arguments: { code, datamodel_type: 'Edit', studio_id: studio } });
  const text = (r.result?.content || []).map((c) => c.text || '').join('\n');
  if (r.error || r.result?.isError) throw new Error(r.error ? JSON.stringify(r.error) : text);
  return text;
}

// ───────────── the decoder that runs in Studio ─────────────
// heights are 1/16 studs above -32; terrain renders 2 studs above its fill, so fill 2 lower
const DECODE = (b64, i0, j0, w, d) => `
local ES = game:GetService("EncodingService")
local data = ES:Base64Decode(buffer.fromstring("${b64}"))
local W, D, L, Y0 = ${w}, ${d}, ${layers}, ${yMin}
local X0, Z0 = ${x0} + ${i0} * 4, ${z0} + ${j0} * 4
local mats, occ, liq = table.create(W), table.create(W), table.create(W)
for x = 1, W do
	local mx, ox, lx = table.create(L), table.create(L), table.create(L)
	for y = 1, L do mx[y], ox[y], lx[y] = table.create(D, 0), table.create(D, 0), table.create(D, 0) end
	for z = 1, D do
		local k = (z - 1) * W + (x - 1)
		local h = buffer.readu16(data, k * 2) / 16 - 32 - 2
		local m = buffer.readu8(data, W * D * 2 + k)
		for y = 1, L do
			local b = Y0 + (y - 1) * 4
			local o = math.clamp((h - b) / 4, 0, 1)
			if o > 0 then mx[y][z] = m; ox[y][z] = o end
			if b + 4 <= 0 and o < 1 then lx[y][z] = 1 end
		end
	end
	mats[x], occ[x], liq[x] = mx, ox, lx
end
workspace.Terrain:WriteVoxelChannels(Region3.new(Vector3.new(X0, Y0, Z0), Vector3.new(X0 + W * 4, Y0 + L * 4, Z0 + D * 4)), 4,
	{ SolidMaterialIndex = mats, SolidOccupancy = occ, LiquidOccupancy = liq })
return "ok"`;

const CH = 64, t0 = Date.now();
let count = 0, total = Math.ceil(nx / CH) * Math.ceil(nz / CH);
console.log(await luau(`
local T = workspace.Terrain
T:SetMaterialSlot(23, Enum.Material.Pavement, "", Color3.fromRGB(232, 212, 178)) -- town plaza stone
T:SetMaterialSlot(24, Enum.Material.Sand, "", Color3.fromRGB(196, 158, 108)) -- the shortcut's packed track (still counts as sand)
T:SetMaterialColor(Enum.Material.Sand, Color3.fromRGB(232, 196, 140))
T:SetMaterialColor(Enum.Material.Grass, Color3.fromRGB(104, 176, 74))
T:SetMaterialColor(Enum.Material.LeafyGrass, Color3.fromRGB(62, 138, 60))
T:SetMaterialColor(Enum.Material.Rock, Color3.fromRGB(142, 134, 130))
T.WaterColor = Color3.fromRGB(16, 116, 140)
T.WaterTransparency = 0.38
T.WaterReflectance = 0.3
T.WaterWaveSize = 0.25
T.WaterWaveSpeed = 9
return "materials and water set"`));
for (let j = 0; j < nz; j += CH) for (let i = 0; i < nx; i += CH) {
  const w = Math.min(CH, nx - i), d = Math.min(CH, nz - j), out = Buffer.alloc(w * d * 3);
  for (let z = 0; z < d; z++) for (let x = 0; x < w; x++) {
    const k = (j + z) * nx + (i + x), o = z * w + x;
    out.writeUInt16LE(bin.readUInt16LE(k * 2), o * 2); out[w * d * 2 + o] = bin[n * 2 + k];
  }
  await luau(DECODE(out.toString('base64'), i, j, w, d));
  if (++count % 20 === 0 || count === total) console.log(`terrain ${count}/${total} pieces, ${((Date.now() - t0) / 1000).toFixed(0)} s`);
}

// the open sea round the island, out to the haze, just below the surface
const X1 = x0 + nx * 4, Z1 = z0 + nz * 4, FAR = 4096;
console.log(await luau(`
local T = workspace.Terrain
local function sea(ax, az, bx, bz)
	-- in pieces no bigger than FillBlock allows
	for x = ax, bx - 1, 1024 do for z = az, bz - 1, 1024 do
		local w, d = math.min(1024, bx - x), math.min(1024, bz - z)
		T:FillBlock(CFrame.new(x + w / 2, -6, z + d / 2), Vector3.new(w, 12, d), Enum.Material.Water)
		task.wait()
	end end
end
sea(-${FAR}, -${FAR}, ${FAR}, ${z0})
sea(-${FAR}, ${Z1}, ${FAR}, ${FAR})
sea(-${FAR}, ${z0}, ${x0}, ${Z1})
sea(${X1}, ${z0}, ${FAR}, ${Z1})
return "open sea filled"`));

// the tunnel is hollowed out by studio/coast/road.luau, together with its stone mouths
console.log(`done in ${((Date.now() - t0) / 1000).toFixed(0)} s`);
srv.kill(); process.exit(0);
