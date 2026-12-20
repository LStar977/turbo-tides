// Playtest (game must be running): records each vehicle from idle to top speed, to compare their loudness.
// node engines.mjs <outDir> Class ...   idle 1.5 s, full throttle on autopilot 7 s, coast 1.5 s; saves the sound of each
import fs from 'node:fs'; import path from 'node:path'; import { execFileSync } from 'node:child_process';
import { connect } from '../mcp.mjs';
const [out, ...classes] = process.argv.slice(2); fs.mkdirSync(out, { recursive: true });
const st = await connect(), sleep = (ms) => new Promise((r) => setTimeout(r, ms));
await st.luau('local r = game:GetService("SoundService").TT_Sound r.Music.Volume = 0 return "music off for the test"', 'Client');
for (const cls of classes) {
  const ok = await st.luau(`
local plr = game.Players:GetPlayers()[1]
local hum = plr.Character:FindFirstChildOfClass("Humanoid")
local car for _, m in ipairs(workspace.Vehicles:GetChildren()) do if m:GetAttribute("Class") == "${cls}" then car = m end end
if hum.SeatPart ~= car.DriverSeat then
	if hum.SeatPart then local w = hum.SeatPart:FindFirstChild("SeatWeld") if w then w:Destroy() end hum.Sit = false task.wait(1.4) end
	plr.Character:PivotTo(car.DriverSeat.CFrame * CFrame.new(0, 2.5, 0)) car.DriverSeat:Sit(hum) task.wait(1)
end return tostring(car.DriverSeat.Occupant ~= nil)`, 'Server');
  if (ok !== 'true') { console.log(cls, 'not seated'); continue; }
  const place = `
local ch = game.Players.LocalPlayer.Character:FindFirstChildOfClass("Humanoid").SeatPart.Parent.Chassis
local CC = require(game.ReplicatedStorage.TurboTides.CoralCoast)
local p, q = CC.Road[3], CC.Road[4]
local pos, dir = Vector3.new(p[1], p[2] + ch.Parent:GetAttribute("RideHeight") + 0.2, p[3]), (Vector3.new(q[1], 0, q[3]) - Vector3.new(p[1], 0, p[3])).Unit
ch.CFrame = CFrame.lookAt(pos, pos + dir) ch.AssemblyLinearVelocity = Vector3.zero ch.AssemblyAngularVelocity = Vector3.zero`;
  await st.luau(place + ' return "ok"', 'Client'); await sleep(1500);
  await st.call('video_capture', { is_start: true, datamodel_type: 'Client' }); await sleep(1500);
  await st.luau('game.Players.LocalPlayer:SetAttribute("TT_AutoDrive", "road") return "go"', 'Client'); await sleep(7000);
  await st.luau('game.Players.LocalPlayer:SetAttribute("TT_AutoDrive", nil) return "coast"', 'Client'); await sleep(1500);
  const c = await st.call('video_capture', { is_start: false, datamodel_type: 'Client' }), file = (c.content || []).map((x) => x.text).join(' ').match(/"video"\s*:\s*"([^"]+)"/)?.[1];
  if (!file) { console.log(cls, 'no recording'); continue; }
  const wav = path.join(out, cls + '.wav'); execFileSync('ffmpeg', ['-loglevel', 'error', '-y', '-i', file, '-vn', '-ac', '1', '-ar', '22050', wav]);
  const vol = execFileSync('sh', ['-c', `ffmpeg -hide_banner -i "${wav}" -ss 0.4 -af volumedetect -f null - 2>&1 | grep -E "mean_volume|max_volume" | sed 's/.*] //' | tr '\\n' ' '`]).toString();
  console.log(cls, vol);
  await st.luau(place + ' return "ok"', 'Client');
}
console.log(((await st.call('get_console_output', {})).content || []).map((c) => c.text).join('\n').split('\n').filter((l) => /error|attempt|not a valid|infinite/i.test(l)).slice(-5).join('\n') || 'no script errors');
st.close(); process.exit(0);
