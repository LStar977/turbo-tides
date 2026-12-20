import fs from 'node:fs'; const ROOT = decodeURIComponent(new URL('../../', import.meta.url).pathname);
const { connect } = await import('file://' + ROOT.replaceAll(' ', '%20') + 'tools/mcp.mjs'); const st = await connect(), sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const snap = async (n) => { const r = await st.call('screen_capture', { capture_id: 'ScreenCapture_' + Math.floor(1000 + Math.random() * 9e6) }); for (const x of r.content || []) if (x.type === 'image') fs.writeFileSync('/private/tmp/claude-501/s/044939036836/scratchpad/t/' + n + '.png', Buffer.from(x.data, 'base64')); };
const clock = process.argv[2] || 'Day';
if (process.argv[3]) await st.luau(`workspace:SetAttribute("TT_Clock", "${clock}") return 1`, 'Server');
const name = await st.luau('return game.Players:GetPlayers()[1].DisplayName', 'Server');
// bubbles first
await st.luau(`local p = game.Players.LocalPlayer p:SetAttribute("TT_CamOverride", true) local Rules = require(game.ReplicatedStorage.TurboTides.PowerUpRules) local track = require(game.ReplicatedStorage.TurboTides.RaceConfig).Active local b = Rules.boxes(track)[8] if shared.WC then shared.WC:Disconnect() end shared.WC = game:GetService("RunService").RenderStepped:Connect(function() local f = Rules.wavePoint(track, 196) workspace.CurrentCamera.CFrame = CFrame.lookAt(f.Position + Vector3.new(0, 6, 0), b) workspace.CurrentCamera.FieldOfView = 60 end) return 1`, 'Client');
await sleep(1200); await snap('wc_boxes');
await st.luau(`workspace:SetAttribute("TT_Grant", nil) task.wait() workspace:SetAttribute("TT_Grant", "${name}|wave|1") return 1`, 'Server'); await sleep(1500);
await st.luau(`game.ReplicatedStorage.TurboTides.Remotes.PowerUp:FireServer("use", false) local Rules = require(game.ReplicatedStorage.TurboTides.PowerUpRules) local track = require(game.ReplicatedStorage.TurboTides.RaceConfig).Active
shared.WC:Disconnect() local from, start
local c = game.ReplicatedStorage.TurboTides.Remotes.PowerUp.OnClientEvent:Connect(function(m) if m.type == "wave" then from, start = m.from, m.start end end)
shared.WC = game:GetService("RunService").RenderStepped:Connect(function() if from then local t = workspace:GetServerTimeNow() - start local f = Rules.wavePoint(track, from + Rules.WAVE_SPEED * t) local side = if t < 3.4 then CFrame.new(26, 11, -46) else CFrame.new(-34, 13, 34) workspace.CurrentCamera.CFrame = CFrame.lookAt((f * side).Position, f.Position + Vector3.new(0, 7, 0)) workspace.CurrentCamera.FieldOfView = 60 end end) return 1`, 'Client');
await sleep(1300); await snap('wc_wave1'); await sleep(1500); await snap('wc_wave2');
await st.luau(`shared.WC:Disconnect() game.Players.LocalPlayer:SetAttribute("TT_CamOverride", nil) return 1`, 'Client'); st.close(); process.exit(0);
