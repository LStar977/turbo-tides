-- temporary: one simulated player in the full pad test: they walk onto the pad one after another, stand there,
-- and the last one finds it full.
local say = game.ReplicatedStorage:WaitForChild("TT_Test", 20)
if not say then return end
local plr = game.Players.LocalPlayer
task.spawn(function() local rack = game:GetService("SoundService"):WaitForChild("TT_Sound", 30) local master = rack and rack:WaitForChild("Master", 10) if master then master.Volume = 0 end end)
game:GetService("LogService").MessageOut:Connect(function(m, kind) if kind == Enum.MessageType.MessageError then say:FireServer("CLIENT ERROR: " .. m:sub(1, 400)) end end)
local TT = game.ReplicatedStorage.TurboTides
local race = TT:WaitForChild("Remotes"):WaitForChild("RaceEvent")
local NextRace, track = require(TT:WaitForChild("NextRace")), require(TT.RaceConfig).Active
local grids, results, going = 0, 0, false
race.OnClientEvent:Connect(function(msg)
	if msg.type == "grid" then grids += 1 say:FireServer("on the grid of a race")
	elseif msg.type == "go" then going = true
	elseif msg.type == "results" then results += 1 local t = {} for i, r in ipairs(msg.list) do t[i] = r.name end if plr:GetAttribute("TestNumber") == 1 then say:FireServer("RESULTS " .. table.concat(t, " / ")) end end
end)
local function until_(f, limit) local t = os.clock() repeat task.wait(0.1) until f() or os.clock() - t > limit return f() end
until_(function() return plr:GetAttribute("TestNumber") and plr:GetAttribute("TT_Loaded") and plr:GetAttribute("TT_MenuReady") end, 220)
local me = plr:GetAttribute("TestNumber")
local function card() local c = plr.PlayerGui.TT_NextRace.Card return c.Visible and ("card '%s' '%s' '%s'"):format(c.Panel.Title.Text, c.Panel.Total.Text, c.Hint.Text) or "no card" end
plr:SetAttribute("TT_AutoPace", 1) plr:SetAttribute("TT_AutoDrive", "road")
plr:SetAttribute("TT_Menu", nil)
task.wait(6 + me * 1.5)
local at = track.pad.center + Vector3.new(({ -6, 6, 0, 0 })[me] or 0, 4, ({ 0, 0, -6, 6 })[me] or 0)
plr.Character.HumanoidRootPart.CFrame = CFrame.new(at)
task.wait(1.2)
say:FireServer(("on the pad, place in line %s: %s"):format(tostring(NextRace.place()), card()))
until_(function() return NextRace.race ~= nil end, 30)
task.wait(4)
say:FireServer(("a race is on; in it: %s, place in line for the next: %s, %s"):format(tostring(grids >= 1), tostring(NextRace.place()), card()))
if grids == 0 then
	local seen = until_(function() return grids >= 1 end, 250)
	until_(function() return going end, 12)
	task.wait(3)
	say:FireServer("ALL DONE: got into the race after it: " .. tostring(seen) .. ", racing " .. tostring(going))
end
