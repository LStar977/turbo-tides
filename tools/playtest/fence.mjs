// Playtest (game must be running): drives vehicles into the cliff fence at 15, 30 and 45 degrees.
//   node tools/playtest/fence.mjs 440 Bubble Riptide Swell BigWave
// drive into the cliff fence at an angle with the throttle held; how much speed is left along it?
import { connect } from '../mcp.mjs';
const st = await connect(), sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const [at, ...classes] = process.argv.slice(2);
for (const cls of classes) {
  const seat = await st.luau(`
local plr = game.Players:GetPlayers()[1]
local hum = plr.Character:FindFirstChildOfClass("Humanoid")
local car for _, m in ipairs(workspace.Vehicles:GetChildren()) do if m:GetAttribute("Class") == "${cls}" then car = m end end
if hum.SeatPart ~= car.DriverSeat then
	if hum.SeatPart then local w = hum.SeatPart:FindFirstChild("SeatWeld") if w then w:Destroy() end hum.Sit = false task.wait(1.6) end
	plr.Character:PivotTo(car.DriverSeat.CFrame * CFrame.new(0, 2.5, 0)) car.DriverSeat:Sit(hum) task.wait(1.2)
end return tostring(car.DriverSeat.Occupant ~= nil)`, 'Server');
  if (seat !== 'true') { console.log(cls, 'not seated'); continue; }
  for (const deg of [15, 30, 45]) {
    const run = st.luau(`
local ch = game.Players.LocalPlayer.Character:FindFirstChildOfClass("Humanoid").SeatPart.Parent.Chassis
local CC = require(game.ReplicatedStorage.TurboTides.CoralCoast)
local p, q = CC.Road[${at}], CC.Road[${at} + 1]
local dir = (Vector3.new(q[1], 0, q[3]) - Vector3.new(p[1], 0, p[3])).Unit
local right = dir:Cross(Vector3.yAxis)
local pos = Vector3.new(p[1], p[2] + ch.Parent:GetAttribute("RideHeight") + 0.2, p[3]) + right * 8
local aim = (CFrame.fromAxisAngle(Vector3.yAxis, -math.rad(${deg}))) * dir
task.wait(0.15)
ch.CFrame = CFrame.lookAt(pos, pos + aim)
ch.AssemblyAngularVelocity = Vector3.zero
ch.AssemblyLinearVelocity = aim * 100
local rows, t0 = {}, os.clock()
while os.clock() - t0 < 1.8 do
	local v = ch.AssemblyLinearVelocity
	rows[#rows + 1] = ("%.0f"):format(Vector3.new(v.X, 0, v.Z).Magnitude)
	task.wait(0.15)
end
return table.concat(rows, " ")`, 'Client');
    await st.call('user_keyboard_input', { datamodel_type: 'Client', actions: [{ action: 'keyDown', key_code: 'W' }, { action: 'wait', wait_time_ms: 1900 }, { action: 'keyUp', key_code: 'W' }] });
    console.log(`${cls} at ${deg}°: ${await run}`);
    await sleep(300);
  }
}
st.close(); process.exit(0);
