-- temporary: one simulated player in the start pad test. The plan:
--   first race: 1 walks from the title screen onto the RACE pad. 2 walks on, off again, and back on. 3 takes a
--   vehicle from the garage menu and drives it on. 4 presses START! in the menu. All four must be in one race.
--   second race: 1 presses RACE AGAIN, 2 walks onto the POWER-UPS pad, 4 gets out after the finish and
--   walks onto a pad while the race is still on; 3 stays away, so the others wait out the countdown.
--   during it: 3 stands on a pad, for the third race; 1 leaves the game in the middle of the race.
local say = game.ReplicatedStorage:WaitForChild("TT_Test", 20)
if not say then return end
local plr = game.Players.LocalPlayer
task.spawn(function() -- silent
	local rack = game:GetService("SoundService"):WaitForChild("TT_Sound", 30)
	local master = rack and rack:WaitForChild("Master", 10)
	if master then master.Volume = 0 end
end)
game:GetService("LogService").MessageOut:Connect(function(m, kind)
	if kind == Enum.MessageType.MessageError then say:FireServer("CLIENT ERROR: " .. m:sub(1, 400)) end
end)
local TT = game.ReplicatedStorage.TurboTides
local race = TT:WaitForChild("Remotes"):WaitForChild("RaceEvent")
local RaceConfig, NextRace = require(TT.RaceConfig), require(TT:WaitForChild("NextRace"))
local track = RaceConfig.Active
local grids, results, racing, finished, outs = 0, 0, false, 0, 0
race.OnClientEvent:Connect(function(msg)
	if msg.type == "results" then
		results += 1 racing = false
		local t = {}
		for i, r in ipairs(msg.list) do t[i] = ("%s %s %s"):format(tostring(r.place), r.name, r.dnf and "dnf" or ("%.1f"):format(r.time)) end
		if plr:GetAttribute("TestNumber") == 2 then say:FireServer("RESULTS " .. table.concat(t, " / ")) end
		say:FireServer("results board, may race again: " .. tostring(msg.again))
	elseif msg.type == "grid" then
		grids += 1
		task.delay(1.2, function() say:FireServer(("on the grid: %s race, clock %s, seated %s"):format(msg.mode, msg.clock, tostring(plr.Character.Humanoid.SeatPart ~= nil))) end)
	elseif msg.type == "go" then racing = true say:FireServer("GO")
	elseif msg.type == "finish" then finished += 1 racing = false say:FireServer(("finish: place %d, %.1f s"):format(msg.place, msg.time))
	elseif msg.type == "out" then outs += 1 racing = false say:FireServer("out: " .. tostring(msg.reason))
	elseif msg.type == "back" then say:FireServer("put back: " .. tostring(msg.why)) end
end)
local function screen() -- what this player sees about the next race
	local gui = plr.PlayerGui:FindFirstChild("TT_NextRace")
	if not gui then return "no card" end
	local card, tip = gui.Card, gui.Tip
	return (card.Visible and ("card '%s' dial '%s' total '%s' %s"):format(card.Panel.Title.Text, card.Panel.Dial.Number.Text, card.Panel.Total.Text, card.Leave.Visible and "[LEAVE]" or "'" .. card.Hint.Text .. "'") or "no card") .. (tip.Visible and (", tip '%s'"):format(tip:FindFirstChild("Text", true).Text) or "")
end
local function onFoot() local h = plr.Character and plr.Character:FindFirstChildOfClass("Humanoid") return h and h.Health > 0 and h or nil end
local function walk(to, limit)
	local h = onFoot()
	local t = os.clock()
	while h and os.clock() - t < (limit or 12) do
		h:MoveTo(to)
		local at = h.RootPart.Position
		if Vector2.new(at.X - to.X, at.Z - to.Z).Magnitude < 3 then return true end
		task.wait(0.2)
	end
	return false
end
local function until_(f, limit) local t = os.clock() repeat task.wait(0.1) until f() or os.clock() - t > limit return f() end
until_(function() return plr:GetAttribute("TestNumber") and plr:GetAttribute("TT_Loaded") and plr:GetAttribute("TT_MenuReady") end, 220)
local me, RACE, POWER = plr:GetAttribute("TestNumber"), track.pad.center, track.powerPad.center
say:FireServer(("ready as player %d, menu %s, %d vehicles in view"):format(me, tostring(plr:GetAttribute("TT_Menu")), #workspace.Vehicles:GetChildren()))
plr:SetAttribute("TT_AutoPace", ({ 1, 0.97, 0.94, 1.02 })[me] or 1)
plr:SetAttribute("TT_AutoDrive", if me == 3 then "sand" else "road")
task.wait(2)
-- ── the first race
if me == 1 then
	race:FireServer({ type = "choose", class = "Riptide", paint = "Pink" })
	task.wait(0.5) plr:SetAttribute("TT_Menu", nil) task.wait(0.5)
	say:FireServer("on foot: " .. screen())
	say:FireServer("walked onto the RACE pad: " .. tostring(walk(RACE + Vector3.new(-4, 0, 3))))
	task.wait(1) say:FireServer("sees " .. screen())
elseif me == 2 then
	race:FireServer({ type = "choose", class = "Swell", paint = "Green" })
	task.wait(0.5) plr:SetAttribute("TT_Menu", nil) task.wait(0.8)
	walk(RACE + Vector3.new(4, 0, -4)) task.wait(0.8)
	say:FireServer("on the pad, place in line " .. tostring(NextRace.place()) .. ": " .. screen())
	walk(RACE + Vector3.new(-26, 0, 0)) task.wait(0.6)
	say:FireServer("stepped off, place in line " .. tostring(NextRace.place()) .. ": " .. screen())
	walk(RACE + Vector3.new(4, 0, 4)) task.wait(0.6)
	say:FireServer("back on, place in line " .. tostring(NextRace.place()))
elseif me == 3 then
	plr:SetAttribute("TT_AutoDrive", nil)
	race:FireServer({ type = "drive", class = "DuneHopper", paint = "Blue" })
	until_(function() local h = onFoot() return h and h.SeatPart and plr.PlayerGui:FindFirstChild("TT_DriveHud") end, 10)
	task.wait(4)
	local car = onFoot().SeatPart and onFoot().SeatPart.Parent
	if car then
		local p = RACE + Vector3.new(6, 3.5, 6)
		car.Chassis.CFrame = CFrame.lookAt(p, p + Vector3.xAxis) car.Chassis.AssemblyLinearVelocity = Vector3.zero
	end
	task.wait(1) say:FireServer("drove onto the pad, place in line " .. tostring(NextRace.place()) .. ": " .. screen())
	until_(function() return grids >= 1 end, 60)
	plr:SetAttribute("TT_AutoDrive", "sand") -- (not before: it would drive off the pad)
else
	task.wait(8)
	say:FireServer("in the menu, badge: " .. plr.PlayerGui.TT_Menu.title.Buttons.NextRace.Line.Text .. " / " .. plr.PlayerGui.TT_Menu.title.Buttons.NextRace.Count.Text)
	race:FireServer({ type = "join", class = "BigWave", paint = "Yellow", mode = "power", clock = "Night" })
	task.wait(2) say:FireServer("pressed START!, place in line " .. tostring(NextRace.place()) .. ": " .. screen())
end
until_(function() return grids >= 1 end, 60)
task.wait(1.5)
if me == 1 then say:FireServer("CARS on the grid") end
until_(function() return finished >= 1 or results >= 1 or outs >= 1 end, 330)
-- ── the second race
if me == 4 then
	task.wait(8)
	say:FireServer("CARS after the finish; results so far " .. results)
	TT.Remotes.ExitVehicle:FireServer()
	until_(function() return onFoot() and not onFoot().SeatPart end, 5)
	task.wait(0.5)
	onFoot().RootPart.CFrame = CFrame.new(RACE + Vector3.new(-30, 4, 0)) task.wait(0.5)
	walk(RACE + Vector3.new(0, 0, 5)) task.wait(0.8)
	say:FireServer("on the pad while a race may be on, place in line " .. tostring(NextRace.place()) .. ": " .. screen())
end
until_(function() return results >= 1 end, 200)
if me == 1 then
	task.wait(3)
	race:FireServer({ type = "join" })
	task.wait(1.5) say:FireServer("pressed RACE AGAIN, place in line " .. tostring(NextRace.place()) .. ": " .. screen())
elseif me == 2 then
	task.wait(1)
	plr:SetAttribute("TT_Menu", "garage") task.wait(3) plr:SetAttribute("TT_Menu", nil) task.wait(0.6)
	walk(POWER) task.wait(0.8)
	say:FireServer("on the other pad, place in line " .. tostring(NextRace.place()) .. ": " .. screen())
elseif me == 3 then
	plr:SetAttribute("TT_Menu", "garage")
end
until_(function() return grids >= 2 end, if me == 3 then 45 else 60)
if me == 3 then
	task.wait(14)
	say:FireServer("stayed out: grids " .. grids .. ", racing " .. tostring(racing) .. ", menu " .. tostring(plr:GetAttribute("TT_Menu")))
	plr:SetAttribute("TT_Menu", nil) task.wait(0.6)
	say:FireServer("on foot during a race: " .. screen())
	walk(POWER) task.wait(1)
	say:FireServer("waiting for the third race, place in line " .. tostring(NextRace.place()) .. ": " .. screen())
	until_(function() return grids >= 2 end, 300)
	task.wait(2)
	say:FireServer("CARS of the third race")
	until_(function() return racing end, 12)
	task.wait(4)
	say:FireServer("ALL DONE: third race, racing " .. tostring(racing))
elseif me == 1 then
	until_(function() return racing end, 15)
	task.wait(16)
	say:FireServer("KICK ME")
else
	until_(function() return results >= 2 end, 330)
end
