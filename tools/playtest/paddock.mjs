// Playtest (game must be running): films the parked row, or one vehicle changing color.
// node paddock.mjs pan|paint <out.mp4>    camera glides along the parked row, or one vehicle changes color
import fs from 'node:fs'; import { connect } from '../mcp.mjs';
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
const [kind, out, cls, title, sub] = process.argv.slice(2), st = await connect(), sleep = (ms) => new Promise((r) => setTimeout(r, ms));
// the player steps aside
await st.luau(`
local plr = game.Players:GetPlayers()[1]
local hum = plr.Character:FindFirstChildOfClass("Humanoid")
if hum.SeatPart then local w = hum.SeatPart:FindFirstChild("SeatWeld") if w then w:Destroy() end hum.Sit = false task.wait(1.2) end
return "out"`, 'Server');
await st.luau(`
local plr = game.Players.LocalPlayer
plr:SetAttribute("TT_CamOverride", true)
for _, g in ipairs(plr.PlayerGui:GetChildren()) do if g:IsA("ScreenGui") then g.Enabled = false end end
local spots = require(game.ReplicatedStorage.TurboTides.RaceConfig).Active.parking
local a, b = spots[1].Position, spots[7].Position
plr.Character:PivotTo(CFrame.new(a.X - 60, a.Y + 6, a.Z - 40))
local cam = workspace.CurrentCamera
shared.TTGo = nil
shared.TTCam = game:GetService("RunService").RenderStepped:Connect(function()
	cam.CameraType = Enum.CameraType.Scriptable
	cam.FieldOfView = 55
	local t = shared.TTGo and math.clamp((os.clock() - shared.TTGo) / 5, 0, 1) or 0
	${kind === 'pan' ? `local z = a.Z - 6 + (b.Z - a.Z + 8) * t
	cam.CFrame = CFrame.lookAt(Vector3.new(a.X + 25, a.Y + 6.5, z + 9), Vector3.new(a.X, a.Y + 3.2, z))` : `local c = workspace.Vehicles["${cls}"].PrimaryPart
	local ang = math.rad(-38 + 30 * t)
	cam.CFrame = CFrame.lookAt((c.CFrame * CFrame.new(math.sin(ang) * 19, 5.5, -math.cos(ang) * 19)).Position, c.Position + Vector3.new(0, 1.2, 0))`}
end)
${title ? CAPTION.replace('TITLE', title).replace('SUB', sub || '') : ''}
return "ok"`, 'Client');
// everyone back in the paddock first (empty vehicles drive themselves home after 15 s)
for (let i = 0; i < 14; i++) { const away = await st.luau(`local n = 0 local sp = require(game.ReplicatedStorage.TurboTides.RaceConfig).Active.parking local order = require(game.ReplicatedStorage.TurboTides.VehicleStats).Order for _, m in ipairs(workspace.Vehicles:GetChildren()) do local h = sp[table.find(order, m:GetAttribute("Class"))].Position local p = m.PrimaryPart.Position if Vector3.new(p.X - h.X, 0, p.Z - h.Z).Magnitude > 3 then n += 1 end end return tostring(n)`, 'Server'); if (away === '0') break; await sleep(2000); }
await sleep(2500);
await st.call('video_capture', { is_start: true, datamodel_type: 'Client' });
await st.luau('shared.TTGo = os.clock() return "go"', 'Client');
if (kind === 'paint') { for (const p of ['Blue', 'Red', 'Yellow', 'Green', 'Pink', 'Black', 'White', 'Signature']) { await sleep(480); await st.luau(`require(game.ReplicatedStorage.TurboTides.VehicleBuilder).paint(workspace.Vehicles["${cls}"], "${p}") return "ok"`, 'Server'); } await sleep(500); } else await sleep(5200);
const c = await st.call('video_capture', { is_start: false, datamodel_type: 'Client' });
const file = (c.content || []).map((x) => x.text).join(' ').match(/"video"\s*:\s*"([^"]+)"/)?.[1]; if (file) fs.copyFileSync(file, out);
console.log(file ? 'saved ' + out.split('/').pop() : 'no video');
await st.luau('shared.TTCam:Disconnect() shared.TTCam = nil local p = game.Players.LocalPlayer p:SetAttribute("TT_CamOverride", nil) for _, g in ipairs(p.PlayerGui:GetChildren()) do if g.Name == "TT_Caption" then g:Destroy() elseif g:IsA("ScreenGui") then g.Enabled = true end end workspace.CurrentCamera.CameraType = Enum.CameraType.Custom return "ok"', 'Client');
st.close(); process.exit(0);
