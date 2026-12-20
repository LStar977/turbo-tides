// Records parts of a race against the computer racers, with a computer driver in the player's seat.
//   node tools/playtest/record_race.mjs <folder> <Class> <road|sand> <pace> <start:length> ...
// (seconds after GO, below zero for the countdown; parts up to 28 s, at least 4 s apart)
import fs from 'node:fs'; import path from 'node:path'; import { connect } from '../mcp.mjs';
const [out, cls, route, pace, ...segs] = process.argv.slice(2); fs.mkdirSync(out, { recursive: true }); const st = await connect(), sleep = (ms) => new Promise((r) => setTimeout(r, ms)), cl = (c) => st.luau(c, 'Client');
console.log(await st.luau(`
local plr = game.Players:GetPlayers()[1]
local hum = plr.Character:FindFirstChildOfClass("Humanoid")
local car for _, m in ipairs(workspace.Vehicles:GetChildren()) do if m:GetAttribute("Class") == "${cls}" and not m:GetAttribute("Rival") then car = m end end
if hum.SeatPart ~= car.DriverSeat then if hum.SeatPart then local w = hum.SeatPart:FindFirstChild("SeatWeld") if w then w:Destroy() end hum.Sit = false task.wait(1.6) end plr.Character:PivotTo(car.DriverSeat.CFrame * CFrame.new(0, 2.5, 0)) car.DriverSeat:Sit(hum) task.wait(1.2) end
return "in the ${cls}"`, 'Server'));
await cl(`local plr = game.Players.LocalPlayer plr:SetAttribute("TT_AutoDrive", nil) plr:SetAttribute("TT_AutoPace", ${pace}) plr:SetAttribute("TT_AutoFlair", 1) local car = plr.Character.Humanoid.SeatPart.Parent local pad = require(game.ReplicatedStorage.TurboTides.RaceConfig).Active.pad.center local p = Vector3.new(pad.X, pad.Y + 3.5, pad.Z) car.Chassis.CFrame = CFrame.lookAt(p, p + Vector3.xAxis) car.Chassis.AssemblyLinearVelocity = Vector3.zero return 1`);
let t = null; const t0 = Date.now();
const record = async (name, len) => { await st.call('video_capture', { is_start: true, datamodel_type: 'Client' }); const s = Date.now(); if (t === null) { while (!/^LAP/.test(await cl('return game.Players.LocalPlayer.PlayerGui.TT_RaceHud.Lap.Text'))) await sleep(60); t = Date.now(); await cl(`game.Players.LocalPlayer:SetAttribute("TT_AutoDrive", "${route}") return 1`); } await sleep(Math.max(0, len * 1000 - (Date.now() - s))); const c = await st.call('video_capture', { is_start: false, datamodel_type: 'Client' }), f = (c.content || []).map((x) => x.text).join(' ').match(/"video"\s*:\s*"([^"]+)"/)?.[1]; if (f) { fs.copyFileSync(f, path.join(out, name + '.mp4')); console.log(`saved ${name}.mp4, GO at ${((t - s) / 1000).toFixed(1)} s`); } else console.log('no video', JSON.stringify(c).slice(0, 300)); };
// wait for the countdown
while (!/^[321]$/.test(await cl('return game.Players.LocalPlayer.PlayerGui.TT_RaceHud.Big.Text'))) { if (Date.now() - t0 > 30000) { console.log('no countdown'); process.exit(1); } await sleep(80); }
for (const [k, seg] of segs.entries()) { const [from, len] = seg.split(':').map(Number); if (t !== null) while (Date.now() - t < from * 1000) await sleep(50); else if (from >= 0) { while (!/^LAP/.test(await cl('return game.Players.LocalPlayer.PlayerGui.TT_RaceHud.Lap.Text'))) await sleep(60); t = Date.now(); await cl(`game.Players.LocalPlayer:SetAttribute("TT_AutoDrive", "${route}") return 1`); while (Date.now() - t < from * 1000) await sleep(50); } await record('part' + (k + 1), len); }
console.log(await cl('return game.Players.LocalPlayer.PlayerGui.TT_RaceHud.Time.Text .. " " .. game.Players.LocalPlayer.PlayerGui.TT_RaceHud.Positions.Place.Text')); st.close(); process.exit(0);
