// node jump.mjs <Class> <speed> [trick: none|auto] [shot prefix]  : drives off the dune jump, prints the flight
import fs from 'node:fs';
import { connect } from '../mcp.mjs';
const [cls, speed, mode = 'auto', shot] = process.argv.slice(2); const st = await connect(), sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const seated = await st.luau(`local plr = game.Players:GetPlayers()[1] local G = require(game.ServerScriptService.Garage) local car = G.carOf(plr) if car and car:GetAttribute("Class") == "${cls}" and car:GetAttribute("Owner") then return "already" end return tostring(G.bring(plr, "${cls}", "Signature"))`, 'Server');
await sleep(1500);
const code = `
local plr = game.Players.LocalPlayer
local car = plr.Character.Humanoid.SeatPart.Parent
local ch = car.PrimaryPart
plr:SetAttribute("TT_AutoPace", 1) plr:SetAttribute("TT_AutoDrive", ${mode === 'none' ? '"road"' : '"road"'})
plr:SetAttribute("TT_NoTricks", ${mode === 'none' ? 'true' : 'nil'})
local CC = require(game.ReplicatedStorage.TurboTides.CoralCoast)
local at = 846
local p, q = CC.Road[at], CC.Road[at + 1]
local pos, dir = Vector3.new(p[1], p[2], p[3]), (Vector3.new(q[1], q[2], q[3]) - Vector3.new(p[1], p[2], p[3])).Unit
pos += Vector3.new(0, car:GetAttribute("RideHeight") + 0.3, 0)
ch.CFrame = CFrame.lookAt(pos, pos + dir) ch.AssemblyAngularVelocity = Vector3.zero ch.AssemblyLinearVelocity = dir * ${speed}
local log, t0 = {}, os.clock()
local RP = require(game.ReplicatedStorage.TurboTides.RaceProgress).new(require(game.ReplicatedStorage.TurboTides.RaceConfig).Active.progress)
shared.JumpLog = log
local params = RaycastParams.new() params.FilterDescendantsInstances = { workspace.Vehicles, plr.Character } params.IgnoreWater = true
local air, best, from = nil, 0, nil
local hud = plr.PlayerGui:FindFirstChild("TT_DriveHud")
local lastT = ""
local conn conn = game:GetService("RunService").PostSimulation:Connect(function()
	local t = os.clock() - t0
	local hit = workspace:Raycast(ch.Position, Vector3.new(0, -60, 0), params)
	local high = hit and hit.Distance - car:GetAttribute("RideHeight") or 60
	local up = high > 1.4
	RP:update(ch.Position, os.clock())
	local third = math.floor(t * 4)
	if third ~= shared.JT and t < 1.4 then shared.JT = third log[#log + 1] = ("   %.2f v %.0f push %.2f up %.2f auto %s fps %.0f forces %d"):format(t, ch.AssemblyLinearVelocity.Magnitude, ch.TT_ForceRL.Force:Dot(ch.CFrame.LookVector) / ch.AssemblyMass, ch.TT_ForceRL.Force.Y / ch.AssemblyMass / 49, tostring(plr:GetAttribute("TT_AutoDrive")), 1 / math.max(workspace:GetRealPhysicsFPS() > 0 and 1 / workspace:GetRealPhysicsFPS() or 1, 1e-3), #ch:GetChildren()) end
	if up and not air then air, from, best = t, ch.Position, 0 log[#log + 1] = ("%.2f takes off at %d, %d/s, up %d"):format(t, RP.index, ch.AssemblyLinearVelocity.Magnitude, ch.AssemblyLinearVelocity.Y) end
	if up then best = math.max(best, high) end
	if not up and air then if t - air > 0.25 then log[#log + 1] = ("%.2f lands after %.2f s, %d studs, %.1f high, point %d, %.0f off the middle, %d/s"):format(t, t - air, (ch.Position - from).Magnitude, best, RP.index, RP.off, ch.AssemblyLinearVelocity.Magnitude) end air = nil end
	hud = plr.PlayerGui:FindFirstChild("TT_DriveHud")
	local words = hud and hud:FindFirstChild("Words") if words then local s = words.Title.Text .. (words.Title.TextTransparency < 0.5 and "" or " (gone)") .. " / " .. words.Under.Text .. (words.Under.TextTransparency < 0.5 and "" or " (gone)") if s ~= lastT then lastT = s log[#log + 1] = ("%.2f says: %s"):format(t, s) end end
	if t > 4.2 then conn:Disconnect() plr:SetAttribute("TT_AutoDrive", nil) end
end)
return "off"`;
const p = st.luau(code, 'Client');
if (shot) { await p; for (let i = 0; i < 7; i++) { const r = await st.call('screen_capture', { capture_id: 'ScreenCapture_8' + i }); for (const x of r.content || []) if (x.type === 'image') fs.writeFileSync(`${shot}${i}.png`, Buffer.from(x.data, 'base64')); } } else await p;
await sleep(shot ? 1500 : 4600);
console.log(`== ${cls} ${speed} (${seated})\n` + await st.luau('return table.concat(shared.JumpLog, "\\n")', 'Client')); st.close(); process.exit(0);
