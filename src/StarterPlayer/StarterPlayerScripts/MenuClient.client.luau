-- Turbo Tides: the menus: the title screen, with the camera gliding round the start while vehicles race by;
-- the garage, with your vehicle on the turntable by the sea; and the race picker, where you choose plain
-- racing or power-ups and the time of day, which the world behind it shows right away.
-- TT_Menu on the player says which is open ("title", "garage", "race", or nothing while playing); anyone may
-- set it. While one is open the race screen, the map and the dashboard step aside, and the character stands
-- still. What you pick goes to the server (RaceEvent "choose"), which remembers it.
local ContentProvider = game:GetService("ContentProvider")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")

local TT = ReplicatedStorage:WaitForChild("TurboTides")
local UiKit = require(TT:WaitForChild("UiKit"))
local Stats = require(TT:WaitForChild("VehicleStats"))
local Builder = require(TT:WaitForChild("VehicleBuilder"))
local Visuals = require(TT:WaitForChild("VehicleVisuals"))
local Parade = require(TT:WaitForChild("Parade"))
local RaceConfig = require(TT:WaitForChild("RaceConfig"))
local Sky = require(TT:WaitForChild("Sky"))
local Mixer = require(TT:WaitForChild("Mixer"))
local SoundBank = require(TT:WaitForChild("SoundBank"))
local NextRace = require(TT:WaitForChild("NextRace"))
local raceEvent = TT:WaitForChild("Remotes"):WaitForChild("RaceEvent")

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
player:SetAttribute("TT_Menu", "title")

local line = Vector3.new(RaceConfig.Active.progress.road[1][1], RaceConfig.Active.progress.road[1][2], RaceConfig.Active.progress.road[1][3])

-- what is picked; the saved picks arrive with the player (TT_Loaded)
local pick = { class = "Bubble", paint = "Signature", mode = "race", clock = "Day" }
local function readPicks()
	pick.class = player:GetAttribute("TT_Class") or pick.class
	pick.paint = player:GetAttribute("TT_Paint") or pick.paint
	pick.mode = player:GetAttribute("TT_Mode") or pick.mode
	pick.clock = player:GetAttribute("TT_Clock") or pick.clock
end

local ICON = { Bubble = "VehicleBubble", Riptide = "VehicleRiptide", Breaker = "VehicleBreaker", Swell = "VehicleSwell", DuneHopper = "VehicleDuneHopper", Sandcastle = "VehicleSandcastle", BigWave = "VehicleBigWave" }
local EDGE = {
	Bubble = "Easy to drive, no weak spot",
	Riptide = "The fastest on the road",
	Breaker = "Quickest launch, longest drifts",
	Swell = "Turns the tightest of all",
	DuneHopper = "Flies through the sand shortcut",
	Sandcastle = "Nothing can push it around",
	BigWave = "Rolls over anything, jumps farthest",
}

-- ───────────── the camera ─────────────
local view = nil -- a function: seconds since it began -> camera CFrame, field of view
local viewAt = 0
local function look(f)
	view, viewAt = f, os.clock()
end
RunService:BindToRenderStep("TT_MenuCamera", Enum.RenderPriority.Camera.Value + 5, function()
	if view then
		camera.CameraType = Enum.CameraType.Scriptable
		local cf, fov = view(os.clock() - viewAt)
		camera.CFrame, camera.FieldOfView = cf, fov or 60
	end
end)

local function ease(t)
	return t * t * (3 - 2 * t)
end
-- the title's shots: from, to, what it looks at first and last, seconds
local SHOTS = {
	{ line + Vector3.new(-150, 7, 12), line + Vector3.new(-58, 10, 16), line + Vector3.new(40, 8, -6), line + Vector3.new(120, 8, -8), 11 },
	{ line + Vector3.new(210, 30, 96), line + Vector3.new(80, 19, 74), line + Vector3.new(40, 4, 0), line + Vector3.new(-60, 4, -4), 11 },
	{ line + Vector3.new(150, 5, 21), line + Vector3.new(96, 4.5, 20), line + Vector3.new(0, 7, -8), line + Vector3.new(-70, 6, -10), 10 },
	{ line + Vector3.new(-330, 46, 150), line + Vector3.new(-250, 34, 120), line + Vector3.new(-60, 6, 10), line + Vector3.new(60, 6, 0), 11 },
}
local function titleView(t)
	local total = 0
	for _, s in ipairs(SHOTS) do
		total += s[5]
	end
	t %= total
	for _, s in ipairs(SHOTS) do
		if t < s[5] then
			local k = t / s[5]
			return CFrame.lookAt(s[1]:Lerp(s[2], k), s[3]:Lerp(s[4], k)), 58
		end
		t -= s[5]
	end
	return camera.CFrame, 58
end

-- ───────────── the turntable ─────────────
local stage = { yaw = 0, spin = 0.35, hold = 0 }
local function garageSpot()
	local coast = workspace:FindFirstChild("CoralCoast")
	local garage = coast and coast:WaitForChild("Garage", 20)
	return garage and garage:WaitForChild("CarSpot", 5)
end
local function clearStage()
	if stage.model then
		stage.model:Destroy()
		stage.model, stage.visual = nil, nil
	end
end
-- put the picked vehicle on it; quiet: no hop or sound
local function showCar(quiet)
	local spot = garageSpot()
	if not spot then
		return
	end
	local fresh = not stage.model or stage.class ~= pick.class
	if fresh then
		clearStage()
		local model = Parade.copy(pick.class, pick.paint)
		model.Name = "TT_Showpiece"
		model.Parent = workspace
		stage.model, stage.class, stage.paint = model, pick.class, pick.paint
		stage.s = Stats[pick.class]
		stage.visual = Visuals.new(model, stage.s)
		stage.rest = Parade.rest(stage.s, model)
		stage.ride = model:GetAttribute("RideHeight") or 2.5
		stage.tall = model:GetExtentsSize().Y
		stage.drop = if quiet then 0 else 1
		stage.yaw += if quiet then 0 else 1.2
		if not quiet then
			Mixer.ui(SoundBank.UiOpen, 0.7, 1.3)
		end
	elseif stage.paint ~= pick.paint then
		stage.paint = pick.paint
		Builder.paint(stage.model, pick.paint)
		Mixer.ui(SoundBank.Spray)
		-- a puff of the new color
		local puff = Instance.new("ParticleEmitter")
		puff.Texture = "rbxasset://textures/particles/smoke_main.dds"
		puff.Color = ColorSequence.new(Stats.paintColor(pick.class, pick.paint):Lerp(Color3.new(1, 1, 1), 0.25))
		puff.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2), NumberSequenceKeypoint.new(1, 7) })
		puff.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
		puff.Lifetime = NumberRange.new(0.4, 0.8)
		puff.Speed = NumberRange.new(3, 9)
		puff.SpreadAngle = Vector2.new(180, 180)
		puff.Enabled = false
		puff.Parent = stage.model.PrimaryPart
		puff:Emit(26)
		game:GetService("Debris"):AddItem(puff, 1.2)
	end
end

local function garageView()
	local spot = garageSpot()
	if not spot then
		return camera.CFrame, 60
	end
	local way = spot:GetAttribute("Look")
	local right = Vector3.new(-way.Z, 0, way.X)
	local tall = math.clamp((stage.tall or 7) / 7, 0.9, 1.75)
	local wide = camera.ViewportSize.X / math.max(camera.ViewportSize.Y, 1)
	local back = (21 + 6 * (tall - 1)) * (if wide < 1.5 then 1.18 else 1)
	local at = spot.Position + Vector3.new(0, 2.4 * tall, 0)
	local eye = at - way * back + Vector3.new(0, 4.2 + 1.2 * tall, 0)
	local sway = math.sin(os.clock() * 0.25) * 0.7
	-- the vehicle stands a little above the middle: the buttons are below it
	return CFrame.lookAt(eye + right * sway, at - Vector3.new(0, 0.9 + 0.5 * tall, 0)), 52
end
RunService.RenderStepped:Connect(function(dt)
	local model = stage.model
	local spot = model and garageSpot()
	if not spot then
		return
	end
	-- it turns by itself, until somebody turns it
	stage.hold = math.max(0, stage.hold - dt)
	stage.spin += ((if stage.hold > 0 then 0 else 0.35) - stage.spin) * (1 - math.exp(-3 * dt))
	if not stage.dragging then
		stage.yaw += stage.spin * dt
	end
	stage.drop = (stage.drop or 0) * math.exp(-9 * dt)
	local land = math.abs(math.sin(math.min(1, (1 - stage.drop) * 1.02) * math.pi * 1.5)) * stage.drop
	model.PrimaryPart.CFrame = spot.CFrame * CFrame.Angles(0, stage.yaw, 0) + Vector3.new(0, stage.ride + 5 * stage.drop + land, 0)
	stage.visual:update(dt, { speed = 0, steer = 0, comp = stage.rest, grounded = true, yaw = 0, braking = false })
end)
UserInputService.InputBegan:Connect(function(input, taken)
	if not taken and stage.model and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
		stage.dragging = input
		stage.lastX = input.Position.X
	end
end)
UserInputService.InputChanged:Connect(function(input)
	if stage.dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input == stage.dragging) then
		stage.yaw += (input.Position.X - stage.lastX) * 0.011
		stage.lastX = input.Position.X
		stage.hold = 2.5
		stage.spin = 0
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if input == stage.dragging or input.UserInputType == Enum.UserInputType.MouseButton1 then
		stage.dragging = nil
	end
end)

-- ───────────── pages ─────────────
local gui = UiKit.screen("TT_Menu", 20)
local pages = {}
local function page(name)
	local f = UiKit.frame(gui, { Name = name, Size = UDim2.fromScale(1, 1), Visible = false })
	pages[name] = f
	return f
end
local go -- (below): go("garage"), with the wave in between

local function send(kind, extra)
	local msg = { type = kind, class = pick.class, paint = pick.paint, mode = pick.mode, clock = pick.clock }
	for k, v in pairs(extra or {}) do
		msg[k] = v
	end
	raceEvent:FireServer(msg)
end
local chooseAt = nil
local function remember() -- a moment after the last pick, so clicking through everything sends one message
	local mine = {}
	chooseAt = mine
	task.delay(0.6, function()
		if chooseAt == mine then
			send("choose")
		end
	end)
end

-- ── the title screen
do
	local title = page("title")
	local top = UiKit.dock(title, "Logo", Vector2.new(0.5, 0), UDim2.fromScale(0.5, 0.05), UDim2.fromOffset(640, 388), 0.5, 1.9)
	local logo = UiKit.image(top, "Logo", { Size = UDim2.fromScale(1, 1) })
	RunService.RenderStepped:Connect(function()
		if title.Visible then
			local t = os.clock()
			logo.Position = UDim2.fromOffset(0, 7 * math.sin(t * 1.5))
			logo.Rotation = 1.1 * math.sin(t * 0.9)
		end
	end)
	local low = UiKit.dock(title, "Buttons", Vector2.new(0.5, 1), UDim2.fromScale(0.5, 0.95), UDim2.fromOffset(560, 210), 0.6, 1.7)
	local play = UiKit.button(low, { text = "PLAY", textSize = 58, style = "Yellow", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), Size = UDim2.fromOffset(310, 122) }, function()
		go("race")
	end)
	UiKit.button(low, { text = "GARAGE", textSize = 34, style = "Turquoise", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(0.5, -5, 1, 0), Size = UDim2.fromOffset(222, 84) }, function()
		go("garage")
	end)
	-- on foot, to the start pads in the paddock and whoever is there
	UiKit.button(low, { text = "WALK AROUND", textSize = 25, style = "Turquoise", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0.5, 5, 1, 0), Size = UDim2.fromOffset(222, 84) }, function()
		go(nil, "walk")
	end)
	NextRace.badge(low, { Name = "NextRace", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0.5, 172, 0, 62), Size = UDim2.fromOffset(386, 70) }, "Press PLAY to get in!")
	pages.titleFirst = play
	-- wins so far, once there are any
	local score = UiKit.dock(title, "Score", Vector2.new(0, 1), UDim2.new(0, 22, 1, -20), UDim2.fromOffset(210, 46), 0.6, 1.5)
	local chip = UiKit.chip(score, "MedalGold", { Size = UDim2.fromScale(1, 1), Visible = false })
	local wins = UiKit.text(chip, { size = 25, Position = UDim2.fromOffset(44, 0), Size = UDim2.new(1, -56, 1, 0), TextXAlignment = Enum.TextXAlignment.Left })
	local function count()
		local n = player:GetAttribute("TT_Wins") or 0
		chip.Visible = n > 0
		wins.Text = if n == 1 then "1 win" else n .. " wins"
	end
	player:GetAttributeChangedSignal("TT_Wins"):Connect(count)
	count()
end

-- ── the garage
local refreshGarage
do
	local garage = page("garage")
	local left = UiKit.dock(garage, "About", Vector2.new(0, 0), UDim2.fromOffset(28, 12), UDim2.fromOffset(350, 330), 0.58, 1.6)
	local function underTopbar()
		left.Position = UDim2.fromOffset(28, math.max(12, UiKit.topbar() + 6))
	end
	GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(underTopbar)
	underTopbar()
	local name = UiKit.text(left, { Name = "Name", size = 62, color = UiKit.Sun, Size = UDim2.fromOffset(420, 64), TextXAlignment = Enum.TextXAlignment.Left, outline = 0.09 })
	local class = UiKit.text(left, { Name = "Class", size = 29, Position = UDim2.fromOffset(2, 64), Size = UDim2.fromOffset(420, 32), TextXAlignment = Enum.TextXAlignment.Left })
	local panel = UiKit.frame(left, { Name = "Bars", Position = UDim2.fromOffset(0, 108), Size = UDim2.fromOffset(330, 150), BackgroundTransparency = 0.3, BackgroundColor3 = UiKit.Navy })
	UiKit.round(panel, 18)
	local bars = {}
	for i, b in ipairs({ { "SPEED", UiKit.Coral }, { "LAUNCH", UiKit.Sun }, { "SAND", UiKit.Sand }, { "WEIGHT", UiKit.Turquoise } }) do
		local y = 12 + (i - 1) * 33
		UiKit.text(panel, { text = b[1], size = 19, Position = UDim2.fromOffset(16, y), Size = UDim2.fromOffset(86, 26), TextXAlignment = Enum.TextXAlignment.Left, outline = 0 })
		local track = UiKit.frame(panel, { Position = UDim2.fromOffset(108, y + 5), Size = UDim2.fromOffset(204, 16), BackgroundTransparency = 0, BackgroundColor3 = UiKit.Deep })
		UiKit.round(track, UDim.new(0.5, 0))
		local fill = UiKit.frame(track, { Size = UDim2.fromScale(0.1, 1), BackgroundTransparency = 0, BackgroundColor3 = b[2] })
		UiKit.round(fill, UDim.new(0.5, 0))
		bars[i] = fill
	end
	local edge = UiKit.text(left, { Name = "Edge", size = 22, Position = UDim2.fromOffset(2, 266), Size = UDim2.fromOffset(420, 28), TextXAlignment = Enum.TextXAlignment.Left })
	local best = UiKit.text(left, { Name = "Best", size = 20, color = UiKit.Sun, Position = UDim2.fromOffset(2, 294), Size = UDim2.fromOffset(420, 26), TextXAlignment = Enum.TextXAlignment.Left })

	-- the seven, along the bottom
	local shelf = UiKit.dock(garage, "Shelf", Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -16), UDim2.fromOffset(7 * 118, 104), 0.55, 1.5)
	local cards = {}
	for i, c in ipairs(Stats.Order) do
		local b = Instance.new("ImageButton")
		b.Name = c
		b.AutoButtonColor = false
		b.AnchorPoint = Vector2.new(0.5, 1)
		b.Position = UDim2.new(0, 59 + (i - 1) * 118, 1, 0)
		b.Size = UDim2.fromOffset(108, 92)
		b.BackgroundColor3 = UiKit.Navy
		b.BackgroundTransparency = 0.3
		UiKit.round(b, 18)
		local rim = UiKit.edge(b, UiKit.White, 3)
		UiKit.image(b, ICON[c], { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.9, 0.86) })
		local grow = Instance.new("UIScale")
		grow.Parent = b
		b.Activated:Connect(function()
			if pick.class ~= c then
				pick.class = c
				Mixer.ui(SoundBank.UiClick)
				showCar()
				refreshGarage()
				remember()
			end
		end)
		b.MouseEnter:Connect(function()
			Mixer.ui(SoundBank.UiHover, 0.5)
		end)
		b.Parent = shelf
		cards[c] = { button = b, rim = rim, grow = grow }
	end
	pages.garageFirst = function()
		return cards[pick.class].button
	end

	-- paint, and what to do next, on the right
	local side = UiKit.dock(garage, "Side", Vector2.new(1, 0.5), UDim2.new(1, -26, 0.44, 0), UDim2.fromOffset(250, 440), 0.55, 1.5)
	local pots = UiKit.frame(side, { Name = "Paint", Size = UDim2.fromOffset(250, 176), BackgroundTransparency = 0.3, BackgroundColor3 = UiKit.Navy })
	UiKit.round(pots, 22)
	UiKit.text(pots, { text = "PAINT", size = 23, Size = UDim2.new(1, 0, 0, 40), outline = 0 })
	local paints = { "Signature" }
	for _, n in ipairs(Stats.PaintOrder) do
		table.insert(paints, n)
	end
	local swatches = {}
	for i, n in ipairs(paints) do
		local col, row = (i - 1) % 4, (i - 1) // 4
		local b = Instance.new("ImageButton")
		b.Name = n
		b.AutoButtonColor = false
		b.AnchorPoint = Vector2.new(0.5, 0.5)
		b.Position = UDim2.fromOffset(38 + col * 58, 72 + row * 66)
		b.Size = UDim2.fromOffset(46, 46)
		UiKit.round(b, UDim.new(0.5, 0))
		local rim = UiKit.edge(b, UiKit.White, 3)
		local grow = Instance.new("UIScale")
		grow.Parent = b
		if n == "Signature" then
			UiKit.text(b, { text = "★", size = 24, outline = 0.12 })
		end
		b.Activated:Connect(function()
			if pick.paint ~= n then
				pick.paint = n
				showCar()
				refreshGarage()
				remember()
			end
		end)
		b.Parent = pots
		swatches[n] = { button = b, rim = rim, grow = grow }
	end
	UiKit.button(side, { text = "RACE!", textSize = 44, style = "Yellow", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 196), Size = UDim2.fromOffset(250, 98) }, function()
		go("race")
	end)
	UiKit.button(side, { text = "FREE DRIVE", textSize = 27, style = "Turquoise", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 304), Size = UDim2.fromOffset(212, 78) }, function()
		go(nil, "drive")
	end)

	function refreshGarage()
		local s = Stats[pick.class]
		name.Text, class.Text, edge.Text = string.upper(s.displayName), s.class, EDGE[pick.class]
		local lap = player:GetAttribute("TT_Best_" .. pick.class)
		best.Text = if lap then "Your best lap " .. UiKit.clock(lap) else ""
		local full = {
			s.topSpeed / 165,
			3.1 / s.accelTime,
			math.clamp((s.sandFactor - 0.25) / 0.75, 0.12, 1),
			math.clamp(math.log(s.mass / 60) / math.log(1400 / 60), 0.1, 1),
		}
		for i, fill in ipairs(bars) do
			UiKit.tween(fill, 0.35, { Size = UDim2.fromScale(math.clamp(full[i], 0.08, 1), 1) }, Enum.EasingStyle.Back)
		end
		for c, card in pairs(cards) do
			local on = c == pick.class
			card.rim.Color = if on then UiKit.Sun else UiKit.White
			card.rim.Thickness = if on then 6 else 3
			card.button.BackgroundColor3 = if on then UiKit.Sea else UiKit.Navy
			card.button.BackgroundTransparency = if on then 0.05 else 0.3
			UiKit.tween(card.grow, 0.2, { Scale = if on then 1.14 else 1 }, Enum.EasingStyle.Back)
		end
		for n, w in pairs(swatches) do
			local on = n == pick.paint
			w.button.BackgroundColor3 = Stats.paintColor(pick.class, n)
			w.rim.Color = if on then UiKit.Sun else UiKit.White
			w.rim.Thickness = if on then 6 else 3
			UiKit.tween(w.grow, 0.2, { Scale = if on then 1.16 else 1 }, Enum.EasingStyle.Back)
		end
	end
end

-- ── the race picker
local refreshRace
do
	local race = page("race")
	local CARD = 196
	local row = UiKit.dock(race, "Picks", Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -18), UDim2.fromOffset(1120, 206), 0.5, 1.5)
	local back = UiKit.frame(row, { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 0.28, BackgroundColor3 = UiKit.Navy })
	UiKit.round(back, 28)
	-- friends are waiting: START! gets you into their race, whatever is picked here
	NextRace.badge(row, { Name = "NextRace", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -4, 0, -16), Size = UDim2.fromOffset(420, 72) }, "Press START! to get in!")
	local cards = { mode = {}, clock = {} }
	local function heading(text, x, w)
		UiKit.text(row, { text = text, size = 24, color = UiKit.Sun, Position = UDim2.fromOffset(x, 8), Size = UDim2.fromOffset(w, 30) })
	end
	local function card(kind, value, x, w, label)
		local b = Instance.new("ImageButton")
		b.Name = value
		b.AutoButtonColor = false
		b.Position = UDim2.fromOffset(x, 44)
		b.Size = UDim2.fromOffset(w, 146)
		b.BackgroundColor3 = UiKit.Sea
		b.ClipsDescendants = true
		UiKit.round(b, 20)
		local rim = UiKit.edge(b, UiKit.White, 3)
		UiKit.text(b, { Name = "Label", text = label, size = 25, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, -8), Size = UDim2.new(1, 0, 0, 30), ZIndex = 5 })
		b.Activated:Connect(function()
			if pick[kind] ~= value then
				pick[kind] = value
				Mixer.ui(SoundBank.UiClick)
				refreshRace()
				remember()
			end
		end)
		b.MouseEnter:Connect(function()
			Mixer.ui(SoundBank.UiHover, 0.5)
		end)
		b.Parent = row
		cards[kind][value] = { button = b, rim = rim }
		return b
	end
	local function shade(f, top_, bottom)
		f.BackgroundColor3 = Color3.new(1, 1, 1)
		local g = Instance.new("UIGradient")
		g.Rotation = 90
		g.Color = ColorSequence.new(top_, bottom)
		g.Parent = f
	end
	heading("KIND OF RACE", 18, 2 * CARD + 12)
	local plain = card("mode", "race", 18, CARD, "RACE")
	shade(plain, Color3.fromRGB(255, 170, 60), Color3.fromRGB(240, 92, 70))
	UiKit.image(plain, "IconCheckeredFlag", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 4, 0, 10), Size = UDim2.fromOffset(96, 92) })
	local power = card("mode", "power", 18 + CARD + 12, CARD, "POWER-UPS")
	shade(power, Color3.fromRGB(150, 90, 235), Color3.fromRGB(230, 80, 180))
	pages.powerCard = power
	pages.raceFirst = plain
	-- the things you can pick up, turning slowly
	local shelf = Instance.new("ViewportFrame")
	shelf.BackgroundTransparency = 1
	shelf.Size = UDim2.new(1, 0, 1, -30)
	shelf.Ambient, shelf.LightColor, shelf.LightDirection = Color3.fromRGB(235, 235, 240), Color3.fromRGB(255, 252, 246), Vector3.new(1, -1.2, 2)
	shelf.Parent = power
	local eye = Instance.new("Camera")
	eye.FieldOfView = 30
	eye.CFrame = CFrame.lookAt(Vector3.new(0, 1.2, -20), Vector3.new(0, 0, 0))
	eye.Parent = shelf
	shelf.CurrentCamera = eye
	local things = {}
	task.spawn(function()
		local models = TT:WaitForChild("PowerUpModels", 20)
		for i, n in ipairs({ "TurboSoda", "WaterBalloon", "Jellyfish" }) do
			local m = models and models:WaitForChild(n, 5)
			if m then
				local c = m:Clone()
				c.Size *= 5.4 / c.Size.Y
				c.Parent = shelf
				table.insert(things, { part = c, at = Vector3.new((2 - i) * 5.2, 0, 0) })
			end
		end
	end)
	RunService.RenderStepped:Connect(function()
		if race.Visible then
			local t = os.clock()
			for i, thing in ipairs(things) do
				thing.part.CFrame = CFrame.new(thing.at + Vector3.new(0, 0.5 * math.sin(t * 2 + i * 2), 0)) * CFrame.Angles(0.1, t * 0.9 + i, 0.14 * math.sin(t * 1.4 + i))
			end
		end
	end)

	local x = 18 + 2 * (CARD + 12) + 14
	heading("TIME OF DAY", x, 3 * 134 + 24)
	local function disc(parent, size, at, color, z)
		local d = UiKit.frame(parent, { AnchorPoint = Vector2.new(0.5, 0.5), Position = at, Size = UDim2.fromOffset(size, size), BackgroundTransparency = 0, BackgroundColor3 = color, ZIndex = z or 2 })
		UiKit.round(d, UDim.new(0.5, 0))
		return d
	end
	local day = card("clock", "Day", x, 134, "SUNNY")
	shade(day, Color3.fromRGB(40, 140, 240), Color3.fromRGB(150, 225, 250))
	disc(day, 62, UDim2.new(0.5, 0, 0, 56), UiKit.Sun)
	for k = 0, 7 do
		local a = k * math.pi / 4
		local ray = UiKit.frame(day, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 44 * math.cos(a), 0, 56 + 44 * math.sin(a)), Size = UDim2.fromOffset(15, 6), Rotation = k * 45, BackgroundTransparency = 0, BackgroundColor3 = UiKit.Sun, ZIndex = 2 })
		UiKit.round(ray, UDim.new(0.5, 0))
	end
	local sunset = card("clock", "Sunset", x + 146, 134, "SUNSET")
	sunset.BackgroundColor3 = Color3.new(1, 1, 1)
	local dusk = Instance.new("UIGradient") -- sky down to the horizon, then the sea
	dusk.Rotation = 90
	dusk.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(112, 66, 190)),
		ColorSequenceKeypoint.new(0.62, Color3.fromRGB(255, 146, 84)),
		ColorSequenceKeypoint.new(0.63, Color3.fromRGB(140, 62, 128)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(96, 46, 116)),
	})
	dusk.Parent = sunset
	local half = disc(sunset, 78, UDim2.new(0.5, 0, 0.625, 0), Color3.fromRGB(255, 226, 120)) -- only its upper half shows
	local cut = Instance.new("UIGradient")
	cut.Rotation = 90
	cut.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(0.501, 1), NumberSequenceKeypoint.new(1, 1) })
	cut.Parent = half
	for k, w in ipairs({ 58, 40, 22 }) do
		local glint = UiKit.frame(sunset, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.625, 1 + k * 6), Size = UDim2.fromOffset(w, 3), BackgroundTransparency = 0.15, BackgroundColor3 = Color3.fromRGB(255, 206, 130), ZIndex = 4 })
		UiKit.round(glint, UDim.new(0.5, 0))
	end
	local night = card("clock", "Night", x + 292, 134, "NIGHT")
	shade(night, Color3.fromRGB(12, 18, 64), Color3.fromRGB(38, 70, 150))
	disc(night, 60, UDim2.new(0.5, 0, 0, 56), Color3.fromRGB(236, 240, 255))
	for _, c in ipairs({ { -10, 46, 12 }, { 12, 62, 16 }, { -2, 70, 8 } }) do
		disc(night, c[3], UDim2.new(0.5, c[1], 0, c[2]), Color3.fromRGB(200, 208, 234), 3)
	end
	for k = 1, 9 do
		disc(night, 2 + k % 3, UDim2.fromOffset((k * 41) % 128, 10 + (k * 29) % 84), Color3.new(1, 1, 1), 1)
	end

	local start = UiKit.button(row, { text = "START!", textSize = 48, style = "Yellow", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 14), Size = UDim2.fromOffset(222, 112) }, function()
		go(nil, "join")
	end)
	start.SliceScale = 0.61
	UiKit.button(row, { text = "GARAGE", textSize = 26, style = "Turquoise", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -24, 1, -10), Size = UDim2.fromOffset(200, 66) }, function()
		go("garage")
	end)

	function refreshRace()
		for kind, list in pairs(cards) do
			for value, c in pairs(list) do
				local on = pick[kind] == value
				c.rim.Color = if on then UiKit.Sun else UiKit.White
				c.rim.Thickness = if on then 8 else 2.5
			end
		end
		Sky.preview(pick.clock)
	end
end

-- ───────────── moving between them ─────────────
local function controls(on) -- walking and driving, switched off while a menu is open
	if on then
		ContextActionService:UnbindAction("TT_Still")
	else
		ContextActionService:BindActionAtPriority("TT_Still", function()
			return Enum.ContextActionResult.Sink
		end, false, Enum.ContextActionPriority.High.Value, Enum.PlayerActions.CharacterForward, Enum.PlayerActions.CharacterBackward, Enum.PlayerActions.CharacterLeft, Enum.PlayerActions.CharacterRight, Enum.PlayerActions.CharacterJump, Enum.KeyCode.Space)
	end
	local touch = player:WaitForChild("PlayerGui"):FindFirstChild("TouchGui")
	if touch then
		touch.Enabled = on
	end
end
player:WaitForChild("PlayerGui").ChildAdded:Connect(function(child)
	if child.Name == "TouchGui" then
		child.Enabled = not UiKit.inMenu()
	end
end)

local shown = nil
local function show(name)
	shown = name
	for key, f in pairs(pages) do
		if typeof(f) == "Instance" and f:IsA("Frame") and f.Parent == gui then
			f.Visible = key == name
		end
	end
	gui.Enabled = name ~= nil
	player:SetAttribute("TT_CamOverride", if name then true else nil)
	if name == "title" then
		clearStage()
		look(titleView)
		Parade.start({
			{ class = "Riptide", paint = "Signature", from = 958, to = 138, at = 700, side = 7, speed = 152 },
			{ class = "Breaker", paint = "Red", from = 958, to = 138, at = 640, side = -8, speed = 152 },
			{ class = "Swell", paint = "Signature", from = 958, to = 138, at = 560, side = 1, speed = 152 },
			{ class = "BigWave", paint = "Signature", from = 958, to = 138, at = 130, side = -7, speed = 138 },
			{ class = "Bubble", paint = "Pink", from = 958, to = 138, at = 70, side = 8, speed = 138 },
			{ class = "DuneHopper", paint = "Signature", from = 958, to = 138, at = 0, side = -1, speed = 138 },
		})
	elseif name then
		Parade.stop()
		if name == "garage" then
			Sky.preview(pick.clock)
			refreshGarage()
		else
			refreshRace()
		end
		showCar(true)
		look(garageView)
	else
		Parade.stop()
		clearStage()
		view = nil
		Sky.preview(nil)
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if not (humanoid and humanoid.SeatPart) then -- (in a vehicle, DriveController has the camera)
			local root = humanoid and humanoid.RootPart
			if root then -- look where they face: at the start pads
				local ahead = root.CFrame.LookVector
				camera.CFrame = CFrame.lookAt(root.Position - ahead * 12 + Vector3.new(0, 5.5, 0), root.Position + ahead * 6 + Vector3.new(0, 1.5, 0))
			end
			camera.CameraType = Enum.CameraType.Custom
			camera.FieldOfView = 70
		end
	end
	if name and UiKit.input() == "pad" then
		local first = pages[name .. "First"]
		GuiService.SelectedObject = if type(first) == "function" then first() else first
	else
		GuiService.SelectedObject = nil
	end
end

local busy = false
-- name: the page to open, nil for the game; ask: what to tell the server on the way out ("join", "drive", "walk")
function go(name, ask)
	if busy then
		return
	end
	busy = true
	if name == nil and ask then
		send(ask)
	end
	task.spawn(function()
		UiKit.wipe(function()
			player:SetAttribute("TT_Menu", name)
			show(name)
			controls(name == nil)
			if ask and ask ~= "walk" then
				-- the vehicle and the driver arrive behind the wave
				local t0 = os.clock()
				while os.clock() - t0 < 6 do
					local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
					if humanoid and humanoid.SeatPart and player.PlayerGui:FindFirstChild("TT_DriveHud") then
						break
					end
					task.wait()
				end
			end
		end)
		busy = false
	end)
end

-- someone else opened or closed a menu (the results board, the menu button, a test)
player:GetAttributeChangedSignal("TT_Menu"):Connect(function()
	local want = player:GetAttribute("TT_Menu")
	if busy or want == shown then
		return
	end
	if want and not shown then
		raceEvent:FireServer({ type = "menu" })
	end
	readPicks()
	if want then
		go(want)
	else
		raceEvent:FireServer({ type = "walk" }) -- (the server needs to know: standing on a start pad counts now)
		show(nil)
		controls(true)
	end
end)
-- the server has put the player in a vehicle: whatever was open makes way
raceEvent.OnClientEvent:Connect(function(msg)
	if msg.type == "seated" and shown and not busy then
		player:SetAttribute("TT_Menu", nil)
	end
end)

-- ───────────── the menu button, while playing ─────────────
do
	local corner = UiKit.screen("TT_MenuButton", 6)
	local dock = UiKit.dock(corner, "Corner", Vector2.new(1, 0), UDim2.new(1, -16, 0, 14), UDim2.fromOffset(230, 56), 0.62, 1.5)
	local b = Instance.new("ImageButton")
	b.Name = "Menu"
	b.AutoButtonColor = false
	b.AnchorPoint = Vector2.new(1, 0)
	b.Position = UDim2.fromScale(1, 0)
	b.Size = UDim2.fromOffset(54, 54)
	b.BackgroundColor3 = UiKit.Turquoise
	UiKit.round(b, 16)
	UiKit.edge(b, UiKit.White, 3)
	local function place() -- on a touch screen the map is in this corner (Minimap): go below it
		local below = 14 + 144 * math.clamp(UiKit.fit(), 0.6, 1.6) + 16
		dock.Position = UDim2.new(1, -16, 0, if UiKit.input() == "touch" then below else 14)
	end
	UiKit.onInput(place)
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(place)
	for k = 0, 2 do
		local bar = UiKit.frame(b, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, (k - 1) * 11), Size = UDim2.fromOffset(28, 6), BackgroundTransparency = 0, BackgroundColor3 = UiKit.White })
		UiKit.round(bar, UDim.new(0.5, 0))
	end
	local sure = UiKit.text(dock, { text = "Leave the race?", size = 24, color = UiKit.Sun, Size = UDim2.new(1, -66, 1, 0), TextXAlignment = Enum.TextXAlignment.Right, Visible = false })
	b.Parent = dock
	local askedAt = -10
	local function press()
		if UiKit.inMenu() or busy then
			return
		end
		local hud = player.PlayerGui:FindFirstChild("TT_RaceHud")
		local timing = hud and hud:FindFirstChild("TimeChip", true)
		if timing and timing.Visible and os.clock() - askedAt > 3 then
			askedAt = os.clock()
			sure.Visible = true
			task.delay(3, function()
				sure.Visible = false
			end)
			return
		end
		sure.Visible = false
		Mixer.ui(SoundBank.UiClick)
		player:SetAttribute("TT_Menu", "garage")
	end
	b.Activated:Connect(press)
	ContextActionService:BindAction("TT_OpenMenu", function(_, state)
		if state == Enum.UserInputState.Begin then
			press()
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.G, Enum.KeyCode.ButtonSelect)
	UiKit.onMenu(function()
		corner.Enabled = not UiKit.inMenu()
	end)
end

-- ───────────── the first time ─────────────
pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.EmotesMenu, false)
end)
UiKit.onMenu(function()
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, not UiKit.inMenu())
	end)
end)
Sky.start()
show("title")
controls(false)
task.spawn(function()
	local list = {}
	for _, image in pairs(UiKit.Images) do
		local i = Instance.new("ImageLabel")
		i.Image = image.id
		table.insert(list, i)
	end
	ContentProvider:PreloadAsync(list)
	while not player:GetAttribute("TT_Loaded") do
		task.wait(0.1)
	end
	readPicks()
	player:SetAttribute("TT_MenuReady", true)
end)
