// Playtest (game must be running): walks up to each vehicle, presses E, and reports whether it stays put.
//   node tools/playtest/board.mjs Bubble Riptide Breaker Swell DuneHopper Sandcastle BigWave
// real boarding test: stand beside each vehicle, press E, watch it for 2 s, press F to get out
import { connect } from '../mcp.mjs';
const jobs = process.argv.slice(2); const st = await connect(); const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const key = (k, ms = 90) => st.call('user_keyboard_input', { datamodel_type: 'Client', actions: [{ action: 'keyDown', key_code: k }, { action: 'wait', wait_time_ms: ms }, { action: 'keyUp', key_code: k }] });
for (const cls of jobs) {
  const a = await st.luau(`
local plr = game.Players.LocalPlayer
local hum = plr.Character:FindFirstChildOfClass("Humanoid")
if hum.SeatPart then return "still seated in " .. hum.SeatPart.Parent.Name end
local car for _, m in ipairs(workspace.Vehicles:GetChildren()) do if m:GetAttribute("Class") == "${cls}" then car = m end end
local ch = car.PrimaryPart
local w = (car:GetAttribute("Width") or 7) / 2 + 3
plr.Character:PivotTo(CFrame.lookAt((ch.CFrame * CFrame.new(-w, 1.5, 0)).Position, ch.Position))
plr.Character.HumanoidRootPart.AssemblyLinearVelocity = Vector3.zero
shared.TTBoard = { start = ch.Position, rows = {} }
task.spawn(function()
	local t0, log = os.clock(), shared.TTBoard
	while os.clock() - t0 < 6 do
		log.rows[#log.rows + 1] = { os.clock() - t0, ch.AssemblyLinearVelocity.Magnitude, (ch.Position - log.start).Magnitude, hum.SeatPart ~= nil }
		task.wait()
	end
end)
return "ready"`, 'Client');
  if (a !== 'ready') { console.log(cls, a); continue; }
  await sleep(700); await key('E'); await sleep(3200);
  console.log(cls + ': ' + await st.luau(`
local log = shared.TTBoard
local top, far, seated = 0, 0, nil
for _, r in ipairs(log.rows) do top = math.max(top, r[2]) far = math.max(far, r[3]) if r[4] and not seated then seated = r[1] end end
return ("seated after %s s, top speed %.1f, moved %.1f studs"):format(seated and ("%.2f"):format(seated) or "never", top, far)`, 'Client'));
  await key('F'); await sleep(2500);
}
st.close(); process.exit(0);
