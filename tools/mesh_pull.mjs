// Reads the rear-facing surface of each vehicle body out of Studio (positions around the physics
// centre, in studs, and where each corner sits on the texture), so tools/vehicle_lights.mjs can
// paint taillights exactly where they belong.   node tools/mesh_pull.mjs <outDir>
import fs from 'node:fs'; import path from 'node:path'; import { connect } from './mcp.mjs';
const out = process.argv[2]; fs.mkdirSync(out, { recursive: true });
const studio = await connect();
const classes = (await studio.luau('local o = {} for _, m in ipairs(game:GetService("ServerStorage").VehicleTemplates:GetChildren()) do o[#o + 1] = m.Name end return table.concat(o, ",")')).split(',');
for (const cls of classes) {
  const head = await studio.luau(`
local p = game:GetService("ServerStorage").VehicleTemplates.${cls}.Body
local em = game:GetService("AssetService"):CreateEditableMeshAsync(p.MeshContent, { FixedSize = true })
local lo, hi = Vector3.one * 1e9, Vector3.one * -1e9
for _, v in ipairs(em:GetVertices()) do local q = em:GetPosition(v) lo = lo:Min(q) hi = hi:Max(q) end
local mid, scale = (lo + hi) / 2, p.Size / (hi - lo)
local function at(v) return p.CFrame * ((em:GetPosition(v) - mid) * scale) end
local faces = em:GetFaces()
local rows, n = {}, 0
for i, f in ipairs(faces) do
	local vs, us = em:GetFaceVertices(f), em:GetFaceUVs(f)
	local a, b, c = at(vs[1]), at(vs[2]), at(vs[3])
	local normal = (b - a):Cross(c - a)
	if normal.Magnitude > 1e-7 and normal.Unit.Z > 0.1 and (a.Z + b.Z + c.Z) / 3 > p.Position.Z + p.Size.Z * 0.1 then
		n += 1
		rows[n] = { a, b, c, em:GetUV(us[1]), em:GetUV(us[2]), em:GetUV(us[3]) }
	end
	if i % 2000 == 0 then task.wait() end
end
local buf = buffer.create(n * 60)
for i, r in ipairs(rows) do
	local o = (i - 1) * 60
	for k = 1, 3 do
		local q, uv = r[k], r[k + 3]
		buffer.writef32(buf, o + (k - 1) * 20, q.X) buffer.writef32(buf, o + (k - 1) * 20 + 4, q.Y) buffer.writef32(buf, o + (k - 1) * 20 + 8, q.Z)
		buffer.writef32(buf, o + (k - 1) * 20 + 12, uv.X) buffer.writef32(buf, o + (k - 1) * 20 + 16, uv.Y)
	end
end
em:Destroy()
shared.TTBuf = buf
return ("%d %d %d %.3f %.3f %.3f %.3f %.3f %.3f"):format(#faces, n, buffer.len(buf), p.Size.X, p.Size.Y, p.Size.Z, p.Position.X, p.Position.Y, p.Position.Z)`);
  const [faces, n, len, sx, sy, sz, px, py, pz] = head.split(' ').map(Number);
  const data = await studio.fetchBuffer(len);
  fs.writeFileSync(path.join(out, cls + '.rear.bin'), data);
  fs.writeFileSync(path.join(out, cls + '.rear.json'), JSON.stringify({ size: [sx, sy, sz], pos: [px, py, pz], faces: n }));
  console.log(`${cls}: ${n} of ${faces} faces look backward; body ${sx} x ${sy} x ${sz} at ${px}, ${py}, ${pz}`);
}
await studio.luau('shared.TTBuf = nil return "ok"');
studio.close(); process.exit(0);
