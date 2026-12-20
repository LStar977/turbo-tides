// Playtest (game must be running): photographs each vehicle with its driver.
//   node tools/playtest/closeups.mjs <outDir> Swell:side:front DuneHopper:side Sandcastle:front
// node closeups.mjs <outDir> Class[:view] ...   seats the player in each and photographs rider and vehicle
import fs from 'node:fs'; import path from 'node:path'; import { connect } from '../mcp.mjs';
const [out, ...jobs] = process.argv.slice(2); fs.mkdirSync(out, { recursive: true });
const st = await connect(); const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const snap = async (file) => { const r = await st.call('screen_capture', { capture_id: 'ScreenCapture_2' + Math.floor(Math.random() * 900) }); for (const x of r.content || []) if (x.type === 'image') fs.writeFileSync(path.join(out, file), Buffer.from(x.data, 'base64')); };
const VIEWS = { front: [-0.75, 0.35, -1.15], side: [-1.3, 0.2, 0.02], back: [0.55, 0.5, 1.25], rider: [-0.5, 0.45, -0.75] };
for (const job of jobs) {
  const [cls, ...views] = job.split(':');
  const seat = await st.luau(`
local plr = game.Players:GetPlayers()[1]
local hum = plr.Character:FindFirstChildOfClass("Humanoid")
local car for _, m in ipairs(workspace.Vehicles:GetChildren()) do if m:GetAttribute("Class") == "${cls}" then car = m end end
if hum.SeatPart ~= car.DriverSeat then
	if hum.SeatPart then local w = hum.SeatPart:FindFirstChild("SeatWeld") if w then w:Destroy() end hum.Sit = false task.wait(2) end
	plr.Character:PivotTo(car.DriverSeat.CFrame * CFrame.new(0, 2.5, 0)) task.wait(0.4) car.DriverSeat:Sit(hum) task.wait(1.5)
end
return tostring(car.DriverSeat.Occupant ~= nil)`, 'Server');
  if (seat !== 'true') { console.log(cls, 'seating failed', seat); continue; }
  for (const v of views.length ? views : ['front', 'side']) {
    const k = VIEWS[v];
    console.log(cls, v, await st.luau(`
local plr = game.Players.LocalPlayer
local car = plr.Character:FindFirstChildOfClass("Humanoid").SeatPart.Parent
plr:SetAttribute("TT_CamOverride", true)
local len = car.Chassis.Size.Z
local cam = workspace.CurrentCamera
cam.CameraType = Enum.CameraType.Scriptable
local cf = car.Chassis.CFrame
local reach = math.max(len, 11)
cam.FieldOfView = 55
cam.CFrame = CFrame.lookAt((cf * CFrame.new(${k[0]} * reach, ${k[1]} * reach, ${k[2]} * reach)).Position, (cf * CFrame.new(0, ${v === 'rider' ? 2.2 : 0.8}, 0)).Position)
return ("speed %.1f at %s"):format(car.Chassis.AssemblyLinearVelocity.Magnitude, tostring(cf.Position))`, 'Client'));
    await sleep(700); await snap(`${cls}_${v}.png`);
  }
}
await st.luau('game.Players.LocalPlayer:SetAttribute("TT_CamOverride", nil) return "ok"', 'Client');
st.close(); process.exit(0);
