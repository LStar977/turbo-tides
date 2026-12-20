-- Turbo Tides: the race on this player's screen (start lights, lap counter, timer, places, finish banner,
-- results) and the party at the finish line: the crowd goes wild, confetti cannons and fireworks
-- go off, and whoever finished gets a victory camera circling their car.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local TT = ReplicatedStorage:WaitForChild("TurboTides")
local RaceConfig = require(TT:WaitForChild("RaceConfig"))
local Crowd = require(TT:WaitForChild("Crowd"))
local RaceGuide = require(TT:WaitForChild("RaceGuide"))
local Mixer = require(TT:WaitForChild("Mixer"))
local SoundBank = require(TT:WaitForChild("SoundBank"))
local UiKit = require(TT:WaitForChild("UiKit"))
local Minimap = require(TT:WaitForChild("Minimap"))
local raceEvent = TT:WaitForChild("Remotes"):WaitForChild("RaceEvent")

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
Crowd.start()
Minimap.start()

local WHITE, GOLD = UiKit.White, UiKit.Sun
local fmt, ordinal, placeColor = UiKit.clock, UiKit.ordinal, UiKit.placeColor

-- ───────────── screen ─────────────
local gui = UiKit.screen("TT_RaceHud", 5)
UiKit.onMenu(function()
	gui.Enabled = not UiKit.inMenu()
end)

-- big words in the middle
local words = UiKit.dock(gui, "Words", Vector2.new(0.5, 0), UDim2.fromScale(0.5, 0.16), UDim2.fromOffset(1000, 210), 0.6, 1.9)
local big = UiKit.text(words, { Name = "Big", size = 118, Size = UDim2.new(1, 0, 0, 130), outline = 0.09 })
local sub = UiKit.text(words, { Name = "Sub", size = 34, color = GOLD, Position = UDim2.fromOffset(0, 128), Size = UDim2.new(1, 0, 0, 40) })
local bigPop = Instance.new("UIScale")
bigPop.Parent = big
UiKit.fade(big, 1)

-- top middle: lap and time
local top = UiKit.dock(gui, "Top", Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 12), UDim2.fromOffset(420, 96), 0.66, 1.6)
local lapChip = UiKit.chip(top, "IconCheckeredFlag", { Name = "LapChip", Position = UDim2.fromOffset(10, 4), Size = UDim2.fromOffset(176, 44), Visible = false })
local lapText = UiKit.text(lapChip, { Name = "Lap", size = 30, Position = UDim2.fromOffset(38, 0), Size = UDim2.new(1, -48, 1, 0) })
local timeChip = UiKit.chip(top, "IconStopwatch", { Name = "TimeChip", Position = UDim2.fromOffset(222, 4), Size = UDim2.fromOffset(176, 44), Visible = false })
local timeText = UiKit.text(timeChip, { Name = "Time", size = 30, Position = UDim2.fromOffset(38, 0), Size = UDim2.new(1, -48, 1, 0) })
local info = UiKit.text(top, { Name = "Info", size = 27, color = GOLD, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 58), Size = UDim2.fromOffset(1000, 34) })
local function chips(lap, time)
	lapText.Text, timeText.Text = lap or "", time or ""
	lapChip.Visible, timeChip.Visible = lap ~= nil, time ~= nil
end

-- the start lights
local lights = UiKit.dock(gui, "StartLights", Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, -440), UDim2.fromOffset(124, 240), 0.7, 1.7)
UiKit.image(lights, "StartLights", { Size = UDim2.fromScale(1, 1), ScaleType = Enum.ScaleType.Stretch })
local lamps = {}
for i, y in ipairs({ 0.229, 0.503, 0.776 }) do
	local off = UiKit.frame(lights, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, y), Size = UDim2.fromOffset(60, 60), BackgroundTransparency = 0.22, BackgroundColor3 = Color3.fromRGB(26, 32, 48) })
	UiKit.round(off, UDim.new(0.5, 0))
	lamps[i] = off
end
-- which lamp is lit (nil: the lights go back up)
local function light(which)
	for i, off in ipairs(lamps) do
		off.Visible = i ~= which
	end
	UiKit.tween(lights, if which then 0.35 else 0.5, { Position = if which then UDim2.new(0.5, 0, 0, 14) else UDim2.new(0.5, 0, 0, -440) }, Enum.EasingStyle.Back, if which then Enum.EasingDirection.Out else Enum.EasingDirection.In)
end

local popToken = 0
local function pop(text, color, seconds, low) -- low: under the start lights
	words.Position = UDim2.fromScale(0.5, if low then 0.4 else 0.16)
	popToken += 1
	local token = popToken
	big.Text = text
	big.TextColor3 = color
	UiKit.fade(big, 0)
	bigPop.Scale = 1.5
	UiKit.tween(bigPop, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
	task.delay(seconds, function()
		if popToken == token then
			UiKit.fade(big, 1, 0.25)
		end
	end)
end

-- ───────────── positions ─────────────
workspace:WaitForChild("Vehicles")
local board = UiKit.dock(gui, "Positions", Vector2.new(0, 0), UDim2.fromOffset(20, 14), UDim2.fromOffset(240, 320), 0.62, 1.6) -- top left: your place, and the running order under it
board.Visible = false
local function underTopbar() -- below Roblox's own buttons
	board.Position = UDim2.fromOffset(20, math.max(14, UiKit.topbar() + 8))
end
game:GetService("GuiService"):GetPropertyChangedSignal("TopbarInset"):Connect(underTopbar)
underTopbar()
local placeText = UiKit.text(board, { Name = "Place", size = 84, Size = UDim2.fromOffset(160, 80), TextXAlignment = Enum.TextXAlignment.Left, outline = 0.08 })
local fieldText = UiKit.text(board, { Name = "Of", size = 34, Position = UDim2.fromOffset(154, 36), Size = UDim2.fromOffset(70, 36), TextXAlignment = Enum.TextXAlignment.Left })
local placeScale = Instance.new("UIScale")
placeScale.Parent = placeText
local orderList = UiKit.frame(board, { Name = "Order", Position = UDim2.fromOffset(0, 86), Size = UDim2.fromOffset(220, 220) })
local rows = {}
for i = 1, 8 do
	local row = UiKit.text(orderList, { Name = "Row" .. i, size = 17, outline = 0, Position = UDim2.fromOffset(0, (i - 1) * 26), Size = UDim2.fromOffset(186, 24), TextXAlignment = Enum.TextXAlignment.Left, Visible = false })
	row.BackgroundColor3 = UiKit.Navy
	row.BackgroundTransparency = 0.4
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 10)
	pad.Parent = row
	UiKit.round(row, 8)
	-- the color of their vehicle: the same dot as on the map
	local dot = UiKit.frame(row, { Name = "Paint", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -9, 0.5, 0), Size = UDim2.fromOffset(11, 11), BackgroundTransparency = 0 })
	UiKit.round(dot, UDim.new(0.5, 0))
	UiKit.edge(dot, UiKit.White, 1.5)
	rows[i] = { label = row, dot = dot }
end

-- names over everybody else's vehicles, with the place each is in
local function tagOf(model)
	local tag = model:FindFirstChild("NameTag")
	return tag, tag and tag:FindFirstChild("Label")
end
local function tagRivals(names)
	local place, paint = {}, {}
	for i, name in ipairs(names) do
		place[name] = i
	end
	for _, model in ipairs(workspace.Vehicles:GetChildren()) do
		local tag, label = tagOf(model)
		local name = tag and tag:GetAttribute("Racer")
		local at = label and place[name]
		if at then
			label.Text = ("%d  %s"):format(at, name)
			label.TextColor3 = placeColor(at)
			paint[at] = model:GetAttribute("PaintColor")
		end
	end
	for i, row in ipairs(rows) do
		row.dot.BackgroundColor3 = paint[i] or UiKit.Sun
	end
end

-- in a tight pack the names would cover each other: show the nearest ones, and any others that have
-- room on the screen
local function spaceTags()
	local tags = {}
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local mine = humanoid and humanoid.SeatPart and humanoid.SeatPart.Parent
	for _, model in ipairs(workspace.Vehicles:GetChildren()) do
		local tag = tagOf(model)
		local chassis = model.PrimaryPart
		if tag and model == mine then
			tag.Enabled = false
		elseif tag and chassis then
			local at, inView = camera:WorldToViewportPoint(chassis.Position + tag.StudsOffsetWorldSpace)
			if inView and at.Z < 10 then
				tag.Enabled = false -- right at the camera
			elseif inView and at.Z < tag.MaxDistance then
				local size = math.clamp(80 / at.Z, 0.6, 1) -- smaller far away
				tag.Size = UDim2.fromOffset(150 * size, 30 * size)
				table.insert(tags, { tag = tag, x = at.X, y = at.Y, size = size, far = at.Z - (if tag.Enabled then 6 else 0) })
			else
				tag.Enabled = true
			end
		end
	end
	table.sort(tags, function(a, b)
		return a.far < b.far
	end)
	local shown = {}
	for _, t in ipairs(tags) do
		local free = #shown < 4
		for _, o in ipairs(shown) do
			if math.abs(o.x - t.x) < 70 * (o.size + t.size) and math.abs(o.y - t.y) < 14 * (o.size + t.size) then
				free = false
			end
		end
		t.tag.Enabled = free
		if free then
			table.insert(shown, t)
		end
	end
end

local placeNow, placeSaid, home = nil, 0, false
local function showStanding(place, names)
	board.Visible = not home -- at the finish the big banner takes over
	placeText.Text = ordinal(place)
	placeText.TextColor3 = placeColor(place)
	fieldText.Text = "/ " .. #names
	fieldText.Position = UDim2.fromOffset(({ [1] = 112, [2] = 134, [3] = 130 })[place] or 130, 36)
	for i, row in ipairs(rows) do
		local name, label = names[i], row.label
		label.Visible = name ~= nil
		if name then
			local me = i == place
			label.Text = ("%d   %s"):format(i, if me then "YOU" else name)
			label.BackgroundColor3 = if me then GOLD else UiKit.Navy
			label.BackgroundTransparency = if me then 0 else 0.4
			label.TextColor3 = if me then UiKit.Navy else WHITE
		end
	end
	tagRivals(names)
	if placeNow and place ~= placeNow then
		local up = place < placeNow
		placeScale.Scale = if up then 1.35 else 0.8
		TweenService:Create(placeScale, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = 1 }):Play()
		if os.clock() - placeSaid > 0.8 then
			placeSaid = os.clock()
			Mixer.ui(if up then SoundBank.Charge else SoundBank.Warn, if up then 0.7 else 0.35, if up then 1.5 else 1.1)
		end
	end
	placeNow = place
end
local function hideStanding()
	board.Visible = false
	placeNow = nil
end

local results = nil
local function closeResults()
	if results then
		results:Destroy()
		results = nil
	end
end

-- everybody's place and time, and what to do next
local function showResults(list, again)
	closeResults()
	local dock = UiKit.dock(gui, "Results", Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.52), UDim2.fromOffset(560, 150 + 38 * #list), 0.5, 1.5)
	local panel = UiKit.panel(dock, { Name = "Panel", Position = UDim2.fromOffset(0, 20), Size = UDim2.new(1, 0, 1, -76) })
	local ribbon = UiKit.frame(dock, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, -10), Size = UDim2.fromOffset(330, 58), BackgroundTransparency = 0, BackgroundColor3 = UiKit.Coral, ZIndex = 3 })
	UiKit.round(ribbon, UDim.new(0.5, 0))
	UiKit.edge(ribbon, WHITE, 5)
	UiKit.text(ribbon, { text = "RACE RESULTS", size = 36 })
	for i, row in ipairs(list) do
		local me = row.id == player.UserId
		local line = UiKit.frame(panel, { Name = "Line" .. i, Position = UDim2.fromOffset(22, 40 + 38 * (i - 1)), Size = UDim2.new(1, -44, 0, 35), BackgroundTransparency = if me then 0 elseif i % 2 == 0 then 1 else 0.82, BackgroundColor3 = if me then GOLD else UiKit.Sea })
		UiKit.round(line, 10)
		local function cell(x, w, text, align)
			UiKit.text(line, { text = text, size = 23, color = UiKit.Navy, outline = 0, Position = UDim2.fromOffset(x, 0), Size = UDim2.new(0, w, 1, 0), TextXAlignment = align })
		end
		local medal = if row.place == 1 then "MedalGold" elseif row.place == 2 then "MedalSilver" elseif row.place == 3 then "MedalBronze" else nil
		if medal then
			UiKit.image(line, medal, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, 30, 0.5, 1), Size = UDim2.fromOffset(34, 40), ZIndex = 2 })
		else
			cell(12, 60, if row.place then ordinal(row.place) else "-", Enum.TextXAlignment.Left)
		end
		cell(72, 260, if me then "YOU" else row.name, Enum.TextXAlignment.Left)
		cell(330, 170, if row.dnf then "not finished" else fmt(row.time), Enum.TextXAlignment.Right)
	end
	if again then
		UiKit.button(dock, { text = "RACE AGAIN", style = "Yellow", textSize = 31, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(0.5, -6, 1, 22), Size = UDim2.fromOffset(236, 84), ZIndex = 4 }, function()
			closeResults()
			raceEvent:FireServer({ type = "join" })
		end)
		UiKit.button(dock, { text = "GARAGE", style = "Turquoise", textSize = 31, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0.5, 6, 1, 22), Size = UDim2.fromOffset(236, 84), ZIndex = 4 }, function()
			closeResults()
			player:SetAttribute("TT_Menu", "garage")
		end)
		if UiKit.input() == "pad" then
			game:GetService("GuiService").SelectedObject = dock:FindFirstChild("RACE AGAIN")
		end
	end
	dock.Position = UDim2.fromScale(0.5, 0.62)
	UiKit.tween(dock, 0.4, { Position = UDim2.fromScale(0.5, 0.52) }, Enum.EasingStyle.Back)
	results = dock
	task.delay(if again then 30 else 7, function()
		if results == dock then
			closeResults()
		end
	end)
end

-- ───────────── sound ─────────────
local function raceArea()
	return workspace:FindFirstChild("Race")
end

-- a sound from the stands, fading out after some seconds
local function fromStands(spec, seconds, volume)
	local area = raceArea()
	local spot = area and area:FindFirstChild("SoundSpot")
	local p = spot and Mixer.shot(spec, spot, volume or 1, 1, 900)
	if p then
		task.delay(seconds, function()
			if p.Parent then
				TweenService:Create(p, TweenInfo.new(1.8), { Volume = 0 }):Play()
			end
		end)
	end
end

-- a little tune of bells, rising
local function bells(...)
	for i, speed in ipairs({ ... }) do
		task.delay((i - 1) * 0.13, Mixer.ui, SoundBank.Chime, 1, speed)
	end
end

-- ───────────── the party ─────────────
local FIREWORK_COLORS = {
	Color3.fromRGB(255, 90, 90),
	Color3.fromRGB(255, 210, 63),
	Color3.fromRGB(80, 220, 255),
	Color3.fromRGB(140, 255, 120),
	Color3.fromRGB(255, 120, 220),
	Color3.fromRGB(255, 255, 255),
}

local function confetti(amount)
	local area = raceArea()
	local cannons = area and area:FindFirstChild("Cannons")
	if not cannons then
		return
	end
	for _, e in ipairs(cannons:GetDescendants()) do
		if e:IsA("ParticleEmitter") then
			e:Emit(amount)
		end
	end
end

local function fireworks(shots)
	local area = raceArea()
	local folder = area and area:FindFirstChild("Fireworks")
	if not folder then
		return
	end
	local spots = folder:GetChildren()
	for i = 1, shots do
		task.delay(0.25 + (i - 1) * 0.55 + math.random() * 0.2, function()
			local burst = spots[math.random(#spots)]:FindFirstChild("Burst")
			if burst then
				burst.Color = ColorSequence.new(FIREWORK_COLORS[math.random(#FIREWORK_COLORS)])
				burst:Emit(110)
			end
		end)
	end
end

local function celebrate(msg)
	local winner = msg.place == 1 and not msg.rival -- the big party is for players
	Crowd.cheer(if winner then 9 else 5, msg.name, msg.at or Vector3.zero, if winner then 20 else 8)
	fromStands(SoundBank.Cheer, if winner then 7.5 else 3.5)
	confetti(if winner then 14 else 6)
	Mixer.duck(0.25, if winner then 7 else 3)
	if winner then
		fromStands(SoundBank.Party, 7)
		Mixer.ui(SoundBank.AirHorn)
		task.delay(1.1, confetti, 10)
		task.delay(2.4, confetti, 8)
		fireworks(10)
		task.delay(0.3, fromStands, SoundBank.Fireworks, 5)
	end
end

local function myCar()
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	return seat and seat.Name == "DriverSeat" and seat.Parent or nil
end

-- circle the car for a few seconds, starting ahead of it and sweeping round past the stands
local function victoryCamera(seconds)
	local car = myCar()
	if not car or not car.PrimaryPart then
		return
	end
	player:SetAttribute("TT_CamOverride", true)
	camera.CameraType = Enum.CameraType.Scriptable
	local look = car.PrimaryPart.CFrame.LookVector
	local start = math.atan2(look.Z, look.X) + math.rad(45)
	local t0 = os.clock()
	-- stand back from tall vehicles, and aim high so they stay below the banner
	local tall = math.max(car:GetExtentsSize().Y, 6.5)
	local far = math.clamp(tall / 6.8, 1, 1.7)
	local aim = tall * 0.68 - (car:GetAttribute("RideHeight") or 2.7)
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		local c = myCar()
		if t >= seconds or not c or not c.PrimaryPart then
			conn:Disconnect()
			player:SetAttribute("TT_CamOverride", nil)
			return
		end
		local target = c.PrimaryPart.Position + Vector3.new(0, aim, 0)
		local a = start - 0.3 * t
		local r = (24 - 6 * math.min(t / 3, 1)) * far
		camera.CFrame = CFrame.lookAt(target + Vector3.new(math.cos(a) * r, 5.5 * far, math.sin(a) * r), target)
		camera.FieldOfView = 65
	end)
end

-- ───────────── messages from the race ─────────────
-- (who is in the next race, and when it starts, is on the signs and the card: StartPads)
local guide = RaceGuide.new(gui) -- "OFF TRACK", "WRONG WAY" and the arrow back
local racing, raceStartLocal = false, 0
local lined = true -- on the grid, after being called to it
local function raceIs(stage) -- for everything else on this device: nil, true (racing), "home" (across the line)
	player:SetAttribute("TT_Racing", stage)
end

raceEvent.OnClientEvent:Connect(function(msg)
	local kind = msg.type
	if kind == "standing" then
		showStanding(msg.place, msg.names)
	elseif kind == "lineup" then
		-- it is about to start: a wave covers the screen while everybody is put on the grid
		lined = false
		raceIs(true)
		closeResults()
		task.spawn(UiKit.wipe, function()
			local t0 = os.clock()
			while not lined and os.clock() - t0 < 8 do
				task.wait()
			end
			task.wait(0.4) -- and the camera turns to the road
		end)
	elseif kind == "grid" then
		lined = true
		raceIs(true)
		hideStanding()
		home = false
		closeResults()
		local car = myCar()
		if car and car.PrimaryPart then
			car.PrimaryPart.CFrame = msg.cframe
			car.PrimaryPart.AssemblyLinearVelocity = Vector3.zero
			car.PrimaryPart.AssemblyAngularVelocity = Vector3.zero
		end
		info.Text = "Get ready!"
		Mixer.music(SoundBank.raceMusic(msg.mode, msg.clock))
		chips()
	elseif kind == "count" then
		info.Text = ""
		light(if msg.n == 3 then 1 else 2)
		pop(tostring(msg.n), WHITE, 0.8, true)
		Mixer.ui(SoundBank.Beep)
	elseif kind == "go" then
		light(3)
		task.delay(0.8, light, nil)
		pop("GO!", GOLD, 0.9, true)
		Mixer.ui(SoundBank.Beep, 1.1, 1.5)
		racing, raceStartLocal = true, os.clock()
		task.delay(1.1, function() -- once the start lights are out of the way
			if racing and lapText.Text == "" then
				chips(("LAP 1/%d"):format(msg.laps), fmt(0))
			end
		end)
		local car = myCar()
		if car then
			guide:start(car, RaceConfig.Active.progress)
		end
	elseif kind == "back" then
		-- cut out too much of the track, or lost: back to the last good spot
		local car = myCar()
		if car and car.PrimaryPart then
			car.PrimaryPart.CFrame = msg.cframe
			car.PrimaryPart.AssemblyLinearVelocity = Vector3.zero
			car.PrimaryPart.AssemblyAngularVelocity = Vector3.zero
		end
		guide:sentBack(msg.why)
		Mixer.ui(SoundBank.Reset)
	elseif kind == "lap" then
		lapText.Text = ("LAP %d/%d"):format(msg.lap, msg.laps)
		fromStands(SoundBank.Cheer, 1.4, 0.45) -- the stands cheer every lap
		if msg.lap == msg.laps then
			pop("FINAL LAP!", GOLD, 1.2)
			bells(1, 1.26, 1.5, 2)
			Mixer.musicSpeed(1.07) -- and the music picks up
		else
			bells(1, 1.26, 1.5)
		end
		local text = "Lap time " .. fmt(msg.lapTime)
		sub.Text = text
		task.delay(2.5, function()
			if sub.Text == text then
				sub.Text = ""
			end
		end)
	elseif kind == "finish" then
		racing = false
		home = true
		raceIs("home")
		hideStanding()
		guide:stop()
		timeText.Text = fmt(msg.time)
		local hold = msg.hold or 7
		pop(if msg.place == 1 then "1st PLACE!" else ordinal(msg.place) .. " PLACE", GOLD, hold - 1)
		local text = ("Time %s   Best lap %s"):format(fmt(msg.time), fmt(msg.best or msg.time))
		sub.Text = text
		task.delay(hold, function()
			if sub.Text == text then
				sub.Text = ""
			end
		end)
		victoryCamera(hold)
	elseif kind == "celebrate" then
		celebrate(msg)
	elseif kind == "out" then
		racing, lined = false, true
		raceIs(nil)
		guide:stop()
		hideStanding()
		chips()
		Mixer.music(SoundBank.Music.Paddock)
		if msg.reason then
			info.Text = "You're out of the race: " .. msg.reason
			task.delay(3, function()
				info.Text = ""
			end)
		else
			info.Text = ""
		end
	elseif kind == "results" then
		racing = false
		raceIs(nil)
		guide:stop()
		chips()
		hideStanding()
		Mixer.music(SoundBank.Music.Paddock)
		showResults(msg.list, msg.again)
	end
end)

local nextTags = 0
RunService.RenderStepped:Connect(function()
	if os.clock() > nextTags then
		nextTags = os.clock() + 0.1
		spaceTags()
		-- the running order needs room: phones show just the place, and a small window makes way for
		-- the OFF TRACK sign
		local wide = camera.ViewportSize.X
		orderList.Visible = wide > 1040 or (wide > 700 and not guide.sign.Visible)
	end
	if racing then
		timeText.Text = fmt(os.clock() - raceStartLocal)
	end
end)
