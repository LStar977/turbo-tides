// Playtest (game must be running, player already in a vehicle): a whole race with mistakes in it (running wide,
// cutting the infield, getting lost), which must still finish.   node tools/playtest/mistakes.mjs <outDir>
// a whole race with mistakes: lap 1 runs wide past a checkpoint, lap 2 cuts across the infield, lap 3 gets lost
import fs from 'node:fs'; import path from 'node:path'; import { connect } from '../mcp.mjs';
const out = process.argv[2]; fs.mkdirSync(out, { recursive: true }); const st = await connect(), sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const snap = async (f) => { const r = await st.call('screen_capture', { capture_id: 'ScreenCapture_5' + Math.floor(10 + Math.random() * 89) }); for (const x of r.content || []) if (x.type === 'image') fs.writeFileSync(path.join(out, f + '.png'), Buffer.from(x.data, 'base64')); console.log('   [photo ' + f + ']'); };
const cl = (c) => st.luau(c, 'Client');
console.log(await cl(`
local plr = game.Players.LocalPlayer
local car = plr.Character.Humanoid.SeatPart.Parent
plr:SetAttribute("TT_AutoDrive", nil)
local pad = require(game.ReplicatedStorage.TurboTides.RaceConfig).Active.pad.center
local p = Vector3.new(pad.X, pad.Y + 3.5, pad.Z)
car.Chassis.CFrame = CFrame.lookAt(p, p + Vector3.xAxis) car.Chassis.AssemblyLinearVelocity = Vector3.zero
return car.Name .. " on the RACE pad"`));
const STATUS = `
local plr = game.Players.LocalPlayer
local hud = plr.PlayerGui.TT_RaceHud
local ch = plr.Character.Humanoid.SeatPart and plr.Character.Humanoid.SeatPart.Parent.Chassis
local CC = require(game.ReplicatedStorage.TurboTides.CoralCoast)
local i, best = 0, 1e9
if ch then for j = 1, #CC.Road, 2 do local p = CC.Road[j] local d = (p[1]-ch.Position.X)^2+(p[3]-ch.Position.Z)^2 if d < best then best = d i = j end end end
local g = hud.Guide
local res = "" for _, f in ipairs(hud:GetChildren()) do if f:IsA("Frame") and f ~= g then for _, l in ipairs(f:GetChildren()) do if l:IsA("TextLabel") then res ..= l.Text .. " / " end end end end
return table.concat({ hud.Info.Text, hud.Lap.Text, hud.Time.Text, hud.Big.Text, hud.Sub.Text, i, math.floor(math.sqrt(best)), g.Visible and (g.Title.Text .. ": " .. g.Hint.Text) or "", workspace:FindFirstChild("TT_GuideArrow") and "arrow" or "", res }, "|")`;
const put = (where, speed) => cl(`
local ch = game.Players.LocalPlayer.Character.Humanoid.SeatPart.Parent.Chassis
local CC = require(game.ReplicatedStorage.TurboTides.CoralCoast)
${where}
local hit = workspace:Raycast(pos + Vector3.new(0, 60, 0), Vector3.new(0, -200, 0), (function() local r = RaycastParams.new() r.FilterDescendantsInstances = { workspace.Vehicles, game.Players.LocalPlayer.Character } r.IgnoreWater = true return r end)())
pos = Vector3.new(pos.X, (hit and hit.Position.Y or pos.Y) + ch.Parent:GetAttribute("RideHeight") + 1, pos.Z)
ch.CFrame = CFrame.lookAt(pos, pos + dir) ch.AssemblyAngularVelocity = Vector3.zero ch.AssemblyLinearVelocity = dir * ${speed}
return "moved"`);
const road = (i, side) => `local p, q = CC.Road[${i}], CC.Road[${i} + 1] local dir = Vector3.new(q[1] - p[1], 0, q[3] - p[3]).Unit local pos = Vector3.new(p[1], p[2], p[3]) + Vector3.new(-dir.Z, 0, dir.X) * ${side}`;
let started = false, lastLap = '', lastSign = '', did = {}, t0 = Date.now();
for (;;) {
  const [info, lap, time, big, sub, idx, off, sign, arrow, res] = (await cl(STATUS)).split('|'), i = Number(idx), el = ((Date.now() - t0) / 1000).toFixed(0);
  if (!started && /^LAP/.test(lap)) { started = true; await cl('game.Players.LocalPlayer:SetAttribute("TT_AutoDrive", "road") return 1'); }
  if (lap !== lastLap && lap) { console.log(`${el}s ${lap}  clock ${time}  ${sub}`); lastLap = lap; }
  if (sign !== lastSign) { if (sign) console.log(`${el}s   SIGN: ${sign} ${arrow}  (near road ${i}, ${off} studs off)`); lastSign = sign; }
  if (lap.startsWith('LAP 1') && i > 528 && i < 560 && !did.wide) { did.wide = true; console.log(`${el}s   >> running 95 studs wide at road ${i}`); await put(road(i + 2, 95), 90); await sleep(900); await snap('wide'); }
  if (lap.startsWith('LAP 2') && i > 95 && i < 120 && !did.cut) { did.cut = true; console.log(`${el}s   >> cutting from road ${i} to the middle of the shortcut`); await put('local p, q = CC.Sand[150], CC.Sand[151] local dir = Vector3.new(q[1] - p[1], 0, q[3] - p[3]).Unit local pos = Vector3.new(p[1], p[2], p[3])', 60); await sleep(500); await snap('cut1'); await sleep(900); await snap('cut2'); }
  if (lap.startsWith('LAP 3') && i > 590 && i < 620 && !did.lost) { did.lost = Date.now(); console.log(`${el}s   >> lost: 230 studs off the road, standing still`); await cl('game.Players.LocalPlayer:SetAttribute("TT_AutoDrive", nil) return 1'); await put(road(i, 230), 0); await sleep(2500); await snap('lost'); }
  if (did.lost && did.lost !== true && Number(off) < 30) { console.log(`${el}s   >> back on the road after ${((Date.now() - did.lost) / 1000).toFixed(0)} s, driving on`); did.lost = true; await cl('game.Players.LocalPlayer:SetAttribute("TT_AutoDrive", "road") return 1'); }
  if (/PLACE/.test(big) && !did.done) { did.done = Date.now(); console.log(`${el}s FINISHED: ${big}  ${sub}`); await sleep(2500); await snap('finish'); }
  if (did.done && (res || Date.now() - did.done > 12000)) { console.log(`${el}s results: ${res}`); break; }
  if (Date.now() - t0 > 330000) { console.log('GAVE UP at', lap, 'road', i); break; }
  await sleep(220);
}
await cl('game.Players.LocalPlayer:SetAttribute("TT_AutoDrive", nil) return 1');
console.log(((await st.call('get_console_output', {})).content || []).map((c) => c.text).join('\n').split('\n').filter((l) => /error|attempt|not a valid|missing/i.test(l)).slice(-5).join('\n') || 'no script errors'); st.close(); process.exit(0);
