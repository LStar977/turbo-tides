-- temporary: one simulated player in the two-player test. The plan: player 1 starts a power-up race at night
-- from the menu and player 2 joins in a moment later; they race to the results. Then player 1 asks to race
-- again (a sunset race), and player 2 asks too late, so has to wait; player 1 leaves for the garage, and player
-- 2 should then get the next race without doing anything.
local say = game.ReplicatedStorage:WaitForChild("TT_Test", 20)
if not say then return end
local plr = game.Players.LocalPlayer
task.spawn(function() -- silent
	local rack = game:GetService("SoundService"):WaitForChild("TT_Sound", 30)
	local master = rack and rack:WaitForChild("Master", 10)
	if master then master.Volume = 0 end
end)
game:GetService("LogService").MessageOut:Connect(function(m, kind)
	if kind == Enum.MessageType.MessageError then say:FireServer("CLIENT ERROR: " .. m:sub(1, 300)) end
end)
local remotes = game.ReplicatedStorage.TurboTides:WaitForChild("Remotes")
local race, power = remotes:WaitForChild("RaceEvent"), remotes:WaitForChild("PowerUp")
local Sky = require(game.ReplicatedStorage.TurboTides.Sky)
local grids, results, racing = 0, 0, false
race.OnClientEvent:Connect(function(msg)
	if msg.type == "results" then
		results += 1 racing = false
		local t = {}
		for i, r in ipairs(msg.list) do t[i] = ("%s %s %s"):format(tostring(r.place), r.name, r.dnf and "dnf" or ("%.1f"):format(r.time)) end
		say:FireServer("RESULTS " .. table.concat(t, " / ") .. " again " .. tostring(msg.again))
	elseif msg.type == "standing" then
		plr:SetAttribute("TestPlace", msg.place)
	elseif msg.type == "grid" then
		grids += 1
		task.delay(2, function() say:FireServer(("on the grid: %s race, clock %s, my sky %s, menu %s"):format(msg.mode, msg.clock, Sky.now, tostring(plr:GetAttribute("TT_Menu")))) end)
	elseif msg.type ~= "gather" and msg.type ~= "count" and msg.type ~= "celebrate" then
		if msg.type == "go" then racing = true end
		say:FireServer(("%s lap %s place %s time %s %s"):format(msg.type, tostring(msg.lap), tostring(msg.place or plr:GetAttribute("TestPlace")), tostring(msg.time or msg.lapTime), tostring(msg.reason or msg.why or "")))
	end
end)
local got, hit, gave = 0, 0, 0
power.OnClientEvent:Connect(function(m)
	if m.type == "got" then
		got += 1
		task.delay(1.6, function() power:FireServer("use", false) end)
	elseif m.type == "hit" then
		if m.id == plr.UserId then hit += 1 say:FireServer(("hit by %s's %s"):format(tostring(m.by), m.kind)) elseif m.byId == plr.UserId then gave += 1 end
	end
end)
repeat task.wait(0.2) until plr:GetAttribute("TestNumber") and plr:GetAttribute("TT_Loaded") and plr:GetAttribute("TT_MenuReady")
local me = plr:GetAttribute("TestNumber")
say:FireServer(("ready as player %d, menu %s"):format(me, tostring(plr:GetAttribute("TT_Menu"))))
plr:SetAttribute("TT_AutoPace", if me == 1 then 0.88 else 0.95)
plr:SetAttribute("TT_AutoDrive", if me == 1 then "road" else "sand")
task.wait(if me == 1 then 1 else 3.5)
race:FireServer({ type = "join", class = if me == 1 then "Riptide" else "BigWave", paint = if me == 1 then "Pink" else "Yellow", mode = "power", clock = if me == 1 then "Night" else "Day" })
local t = os.clock()
repeat
	task.wait(15)
	if racing then
		local mine, others = 0, {}
		for _, m in ipairs(workspace.Vehicles:GetChildren()) do
			if m:GetAttribute("Host") == plr.UserId then mine += 1 end
			if m:GetAttribute("Owner") then others[#others + 1] = m:GetAttribute("Class") .. " " .. tostring(m:GetAttribute("Paint")) .. (m:FindFirstChild("NameTag") and " '" .. m.NameTag.Label.Text .. "'" or "") end
		end
		say:FireServer(("driving %d rivals, place %s, %d power-ups, hit %d times, hit others %d; players' cars: %s"):format(mine, tostring(plr:GetAttribute("TestPlace")), got, hit, gave, table.concat(others, ", ")))
	end
until results >= 1 or os.clock() - t > 290
if results < 1 then say:FireServer("ALL DONE (but never got results)") return end
task.wait(3)
if me == 1 then
	race:FireServer({ type = "join", mode = "race", clock = "Sunset" })
	repeat task.wait(0.2) until grids >= 2 or os.clock() - t > 320
	task.wait(14)
	say:FireServer("leaving for the garage")
	plr:SetAttribute("TT_Menu", "garage")
	task.wait(6)
	say:FireServer(("in the garage: menu %s, my sky %s, seated %s"):format(tostring(plr:GetAttribute("TT_Menu")), Sky.now, tostring(plr.Character.Humanoid.SeatPart ~= nil)))
else
	task.wait(12)
	race:FireServer({ type = "join", mode = "race", clock = "Day" })
	say:FireServer("asked for a race while one is on")
	repeat task.wait(0.2) until grids >= 2 or os.clock() - t > 340
	task.wait(6)
	say:FireServer(("ALL DONE: second grid %s, racing %s, my sky %s"):format(tostring(grids >= 2), tostring(racing), Sky.now))
end
