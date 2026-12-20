// Playtest helper (game must be running): puts the player in a vehicle at a road point, drives it with real
// key presses or the autopilot, and records a video.
// node stunt.mjs <out.mp4> '<json>'   { cls, paint, at (road point), side (studs off the line), speed, cam, keys: [[ms to wait, "W", 1|0], ...], secs, auto }
import fs from 'node:fs'; import { connect } from '../mcp.mjs';
const [out, json] = process.argv.slice(2), o = { at: 392, side: 0, speed: 100, secs: 4, keys: [], cam: null, ...JSON.parse(json) };
const st = await connect(); const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const seat = await st.luau(`
local plr = game.Players:GetPlayers()[1]
local hum = plr.Character:FindFirstChildOfClass("Humanoid")
local car for _, m in ipairs(workspace.Vehicles:GetChildren()) do if m:GetAttribute("Class") == "${o.cls}" then car = m end end
if hum.SeatPart ~= car.DriverSeat then
	if hum.SeatPart then local w = hum.SeatPart:FindFirstChild("SeatWeld") if w then w:Destroy() end hum.Sit = false task.wait(1.6) end
	plr.Character:PivotTo(car.DriverSeat.CFrame * CFrame.new(0, 2.5, 0)) car.DriverSeat:Sit(hum) task.wait(1.2)
end
${o.paint ? `require(game.ReplicatedStorage.TurboTides.VehicleBuilder).paint(car, "${o.paint}")` : ''}
return tostring(car.DriverSeat.Occupant ~= nil)`, 'Server');
if (seat !== 'true') { console.log('seating failed', seat); process.exit(1); }
await sleep(300);
const CAPTION = `
do
	local old = game.Players.LocalPlayer.PlayerGui:FindFirstChild("TT_Caption") if old then old:Destroy() end
	local g = Instance.new("ScreenGui") g.Name = "TT_Caption" g.IgnoreGuiInset = true g.DisplayOrder = 50
	local function text(str, y, size, color, font)
		local l = Instance.new("TextLabel") l.BackgroundTransparency = 1 l.AnchorPoint = Vector2.new(0, 1) l.Position = UDim2.new(0.04, 0, y, 0) l.Size = UDim2.new(0.6, 0, size, 0)
		l.Font = font l.TextScaled = true l.TextXAlignment = Enum.TextXAlignment.Left l.TextColor3 = color l.Text = str
		local s = Instance.new("UIStroke") s.Thickness = 4 s.Color = Color3.fromRGB(12, 40, 92) s.Parent = l
		l.Parent = g
	end
	text("TITLE", 0.755, 0.085, Color3.new(1, 1, 1), Enum.Font.FredokaOne)
	text("SUB", 0.81, 0.045, Color3.fromRGB(255, 214, 64), Enum.Font.FredokaOne)
	g.Parent = game.Players.LocalPlayer.PlayerGui
end`;
const CAMS = {
  front: 'cf * CFrame.new(-7, 3.5, -15), cf.Position + Vector3.new(0, 1.5, 0)',
  side: 'cf * CFrame.new(-15, 4, -2), cf.Position + Vector3.new(0, 1.5, 0)',
  low: 'cf * CFrame.new(5.5, 1.6, 13), cf.Position + cf.LookVector * 3 + Vector3.new(0, 1.8, 0)',
  rear: 'cf * CFrame.new(8, 4, 17), cf.Position + Vector3.new(0, 1.2, 0)',
  ahead: 'cf * CFrame.new(5, 2.6, -17), cf.Position + Vector3.new(0, 1.6, 0)',
};
await st.luau(`
local plr = game.Players.LocalPlayer
local car = plr.Character:FindFirstChildOfClass("Humanoid").SeatPart.Parent
local ch = car.Chassis
if shared.TTCam then shared.TTCam:Disconnect() shared.TTCam = nil end
plr:SetAttribute("TT_CamOverride", nil)
plr:SetAttribute("TT_AutoDrive", ${o.auto ? `"${o.auto}"` : 'nil'})
local CC = require(game.ReplicatedStorage.TurboTides.CoralCoast)
local pts = ${o.sand ? 'CC.Sand' : 'CC.Road'}
local p, q = pts[${o.at}], pts[${o.at} % #pts + 1]
local pos, dir = Vector3.new(p[1], p[2], p[3]), (Vector3.new(q[1], q[2], q[3]) - Vector3.new(p[1], p[2], p[3])).Unit
local right = dir:Cross(Vector3.yAxis)
pos += right * ${o.side} + Vector3.new(0, car:GetAttribute("RideHeight") + 0.3, 0)
ch.CFrame = CFrame.lookAt(pos, pos + dir)
ch.AssemblyAngularVelocity = Vector3.zero
ch.AssemblyLinearVelocity = dir * ${o.speed}
${o.cam ? `
local cam = workspace.CurrentCamera
local static = ${Array.isArray(o.cam) ? `Vector3.new(${o.cam.join(', ')})` : 'nil'}
${typeof o.cam === 'object' && !Array.isArray(o.cam) ? `do
	local a, b = CC.Road[${o.cam.at}], CC.Road[${o.cam.at} % #CC.Road + 1]
	local d = (Vector3.new(b[1], 0, b[3]) - Vector3.new(a[1], 0, a[3])).Unit
	static = Vector3.new(a[1], a[2] + ${o.cam.up}, a[3]) + d:Cross(Vector3.yAxis) * ${o.cam.side}
end` : ''}
plr:SetAttribute("TT_CamOverride", true)
for _, g in ipairs(plr.PlayerGui:GetChildren()) do if g.Name == "TT_DriveHud" or g.Name == "TT_RaceHud" then g.Enabled = false end end
local smooth
shared.TTCam = game:GetService("RunService").RenderStepped:Connect(function(dt)
	if not ch.Parent then return end
	local flat = Vector3.new(ch.CFrame.LookVector.X, 0, ch.CFrame.LookVector.Z)
	local cf = CFrame.lookAt(ch.Position, ch.Position + flat)
	smooth = smooth and CFrame.new(cf.Position) * smooth.Rotation:Lerp(cf.Rotation, 1 - math.exp(-5 * dt)) or cf
	cf = smooth
	cam.CameraType = Enum.CameraType.Scriptable
	cam.FieldOfView = ${o.fov || 60}
	if static then cam.CFrame = CFrame.lookAt(static, ch.Position + Vector3.new(0, 1.5, 0)) else cam.CFrame = CFrame.lookAt((${(CAMS[o.cam] || CAMS.front).split(', cf.Position')[0]}).Position, cf.Position${(CAMS[o.cam] || CAMS.front).split(', cf.Position')[1]}) end
end)` : ''}
${o.title ? CAPTION.replace('TITLE', o.title).replace('SUB', o.sub || '') : ''}
return "placed"`, 'Client');
await st.call('video_capture', { is_start: true, datamodel_type: 'Client' });
// the recording starts late: put the car back at the start once it runs
await st.luau(`
local ch = game.Players.LocalPlayer.Character:FindFirstChildOfClass("Humanoid").SeatPart.Parent.Chassis
local CC = require(game.ReplicatedStorage.TurboTides.CoralCoast)
local car = ch.Parent
local pts = ${o.sand ? 'CC.Sand' : 'CC.Road'}
local p, q = pts[${o.at}], pts[${o.at} % #pts + 1]
local pos, dir = Vector3.new(p[1], p[2], p[3]), (Vector3.new(q[1], q[2], q[3]) - Vector3.new(p[1], p[2], p[3])).Unit
pos += dir:Cross(Vector3.yAxis) * ${o.side} + Vector3.new(0, car:GetAttribute("RideHeight") + 0.3, 0)
ch.CFrame = CFrame.lookAt(pos, pos + dir)
ch.AssemblyAngularVelocity = Vector3.zero
ch.AssemblyLinearVelocity = dir * ${o.speed}
shared.TTLog = {}
task.spawn(function()
	local t0 = os.clock()
	while os.clock() - t0 < ${o.secs} do
		local v = ch.AssemblyLinearVelocity
		local f = Vector3.new(v.X, 0, v.Z)
		local look = ch.CFrame.LookVector
		local hud = game.Players.LocalPlayer.PlayerGui:FindFirstChild("TT_DriveHud")
		table.insert(shared.TTLog, ("%.1f spd %.0f slip %.0f %s"):format(os.clock() - t0, f.Magnitude, if f.Magnitude > 5 then math.deg(math.atan2(look:Cross(f.Unit).Y, look:Dot(f.Unit))) else 0, hud and hud.Drift.Text or ""))
		task.wait(0.25)
	end
end)
return "go"`, 'Client');
if (o.keys.length) {
  const actions = []; const held = new Set();
  for (const [wait, key, down] of o.keys) { if (wait) actions.push({ action: 'wait', wait_time_ms: wait }); actions.push({ action: down ? 'keyDown' : 'keyUp', key_code: key }); if (down) held.add(key); else held.delete(key); }
  actions.push({ action: 'wait', wait_time_ms: 200 }); for (const k of held) actions.push({ action: 'keyUp', key_code: k });
  const t0 = Date.now(); await st.call('user_keyboard_input', { datamodel_type: 'Client', actions });
  await sleep(Math.max(0, o.secs * 1000 - (Date.now() - t0)));
} else await sleep(o.secs * 1000);
const c = await st.call('video_capture', { is_start: false, datamodel_type: 'Client' });
const file = (c.content || []).map((x) => x.text).join(' ').match(/"video"\s*:\s*"([^"]+)"/)?.[1];
if (file) fs.copyFileSync(file, out);
console.log(file ? 'saved ' + out.split('/').pop() : JSON.stringify(c).slice(0, 300));
console.log(await st.luau('if shared.TTCam then shared.TTCam:Disconnect() shared.TTCam = nil end local p = game.Players.LocalPlayer p:SetAttribute("TT_CamOverride", nil) p:SetAttribute("TT_AutoDrive", nil) for _, g in ipairs(p.PlayerGui:GetChildren()) do if g.Name == "TT_Caption" then g:Destroy() elseif g:IsA("ScreenGui") then g.Enabled = true end end return table.concat(shared.TTLog, "\\n")', 'Client'));
st.close(); process.exit(0);
