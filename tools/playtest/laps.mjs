// Playtest (game must be running): times an autopilot lap for each vehicle, on the road or over the sand.
//   node tools/playtest/laps.mjs <outDir> Bubble:road BigWave:sand ...
import { pickStudio } from '../pick_studio.mjs';
import { spawn } from 'node:child_process'; import fs from 'node:fs'; import path from 'node:path';
const [out, ...jobs] = process.argv.slice(2); fs.mkdirSync(out, { recursive: true });
const srv = spawn('/Applications/RobloxStudio.app/Contents/MacOS/StudioMCP', [], { stdio: ['pipe', 'pipe', 'ignore'] });
let buf = '', next = 1; const waiting = new Map();
srv.stdout.on('data', (d) => { buf += d; for (let i; (i = buf.indexOf('\n')) >= 0;) { const l = buf.slice(0, i).trim(); buf = buf.slice(i + 1); if (!l) continue; try { const m = JSON.parse(l); if (m.id && waiting.has(m.id)) { waiting.get(m.id)(m); waiting.delete(m.id); } } catch {} } });
const rpc = (method, params) => new Promise((r) => { const id = next++; waiting.set(id, r); srv.stdin.write(JSON.stringify({ jsonrpc: '2.0', id, method, params }) + '\n'); });
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
await rpc('initialize', { protocolVersion: '2025-06-18', capabilities: {}, clientInfo: { name: 'claude-code-cli', version: '1.0' } });
srv.stdin.write(JSON.stringify({ jsonrpc: '2.0', method: 'notifications/initialized' }) + '\n');
let studio; for (let t = 0; t < 30 && !studio; t++) { const r = await rpc('tools/call', { name: 'list_roblox_studios', arguments: {} }); studio = pickStudio(r.result?.content?.[0]?.text); if (!studio) await sleep(1000); }
const call = async (name, args) => (await rpc('tools/call', { name, arguments: { studio_id: studio, ...args } })).result?.content || [];
const luau = async (code, dm) => (await call('execute_luau', { code, datamodel_type: dm })).map((c) => c.text || '').join('\n');
const snap = async (file) => { for (const x of await call('screen_capture', { capture_id: 'ScreenCapture_1' + Math.floor(Math.random() * 900) })) if (x.type === 'image') fs.writeFileSync(path.join(out, file), Buffer.from(x.data, 'base64')); };
const WATCH = (cls, route) => `
local plr = game.Players.LocalPlayer
local hum = plr.Character:FindFirstChildOfClass("Humanoid")
local car = hum.SeatPart and hum.SeatPart.Parent
if not car then return "NOT SEATED" end
local ch = car.Chassis
local CC = require(game.ReplicatedStorage.TurboTides.CoralCoast)
local road = CC.Road
local n = #road
plr:SetAttribute("TT_AutoDrive", "${route}")
local g = require(game.ReplicatedStorage.TurboTides.RaceConfig).Active.grid[1]
ch.CFrame = g + Vector3.new(0, car:GetAttribute("RideHeight") + 0.3, 0)
ch.AssemblyLinearVelocity = Vector3.zero
ch.AssemblyAngularVelocity = Vector3.zero
workspace:SetAttribute("CC_Run", "running")
task.spawn(function()
	local t0 = os.clock()
	local line = Vector3.new(road[1][1], 0, road[1][3])
	local fwd = (Vector3.new(road[2][1], 0, road[2][3]) - line).Unit
	local top, off, high, jumps, last, min = 0, 0, -9, 0, ch.Position, 999
	local i, air, beyond, hop = 1, 0, false, 0
	while os.clock() - t0 < 110 do
		task.wait(0.05)
		local p = ch.Position
		local best = 1e9
		for k = -8, 45 do local j = (i + k - 1) % n + 1 local d = (road[j][1]-p.X)^2 + (road[j][3]-p.Z)^2 if d < best then best = d i = j end end
		if best > 150^2 then for j = 1, n, 2 do local d = (road[j][1]-p.X)^2 + (road[j][3]-p.Z)^2 if d < best then best = d i = j end end end
		local v = ch.AssemblyLinearVelocity
		local sp = Vector3.new(v.X, 0, v.Z).Magnitude
		top = math.max(top, sp)
		if os.clock() - t0 > 6 then min = math.min(min, sp) end
		if "${route}" == "road" then off = math.max(off, math.sqrt(best)) end
		local over = p.Y - road[i][2] - car:GetAttribute("RideHeight")
		if math.sqrt(best) < 26 then high = math.max(high, over) end
		if (p - last).Magnitude > 40 then hop += 1 end
		last = p
		workspace:SetAttribute("CC_Where", i)
		local rel = p - line
		local s = rel:Dot(fwd)
		if i > 300 and i < 800 then beyond = true end
		if beyond and os.clock() - t0 > 25 and s > 0 and rel.Magnitude < 90 then break end -- round once and past the line
	end
	local lap = os.clock() - t0
	plr:SetAttribute("TT_AutoDrive", nil)
	workspace:SetAttribute("CC_Run", ("%s %s: lap %.1f s%s, top %.0f, slowest %.0f, max off line %.0f, highest %.1f, sent back %d"):format("${cls}", "${route}", lap, lap > 109 and " (gave up)" or "", top, min, off, high, hop))
end)
return "ok"`;
const results = [];
for (const job of jobs) {
  const [cls, route] = job.split(':');
  const seat = await luau(`
local plr = game.Players:GetPlayers()[1]
local hum = plr.Character:FindFirstChildOfClass("Humanoid")
if hum.SeatPart then local w = hum.SeatPart:FindFirstChild("SeatWeld") if w then w:Destroy() end hum.Sit = false task.wait(2) end
local car
local spots = require(game.ReplicatedStorage.TurboTides.RaceConfig).Active.parking
local order = require(game.ReplicatedStorage.TurboTides.VehicleStats).Order
for _, m in ipairs(workspace.Vehicles:GetChildren()) do
	if m:GetAttribute("Class") == "${cls}" then car = m end
	if not m.DriverSeat.Occupant then
		local k = table.find(order, m:GetAttribute("Class"))
		m.PrimaryPart.Anchored = true
		m:PivotTo(spots[k].Rotation + Vector3.new(spots[k].Position.X, 5.8 + m:GetAttribute("RideHeight"), spots[k].Position.Z))
	end
end
if not car then return "no " .. "${cls}" end
plr.Character:PivotTo(car.DriverSeat.CFrame * CFrame.new(0, 2.5, 0))
task.wait(0.4)
car.DriverSeat:Sit(hum)
task.wait(1.5)
return tostring(car.DriverSeat.Occupant ~= nil)`, 'Server');
  if (seat !== 'true') { console.log(cls, 'seating failed:', seat); continue; }
  await sleep(400);
  const w = await luau(WATCH(cls, route), 'Client'); if (w !== 'ok') { console.log(cls, w); continue; }
  let shot = false; const t0 = Date.now();
  for (;;) {
    await sleep(700);
    const [state, where] = (await luau('return tostring(workspace:GetAttribute("CC_Run")) .. "|" .. tostring(workspace:GetAttribute("CC_Where"))', 'Client')).split('|');
    if (!shot && Number(where) > 395 && Number(where) < 470) { shot = true; await snap(`${cls}_${route}.png`); }
    if (state !== 'running') { console.log(state); results.push(state); break; }
    if (Date.now() - t0 > 130000) { console.log(cls, route, 'watch timed out'); break; }
  }
}
await luau('game.Players.LocalPlayer:SetAttribute("TT_AutoDrive", nil)', 'Client');
const log = (await call('get_console_output', {})).map((c) => c.text).join('\n').split('\n').filter((l) => /error|attempt|not a valid|stack/i.test(l)).slice(-6);
console.log(log.length ? 'ERRORS:\n' + log.join('\n') : 'no script errors');
srv.kill(); process.exit(0);
