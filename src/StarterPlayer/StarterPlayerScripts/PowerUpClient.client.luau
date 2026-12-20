-- Turbo Tides: power-up races on this player's device: the mystery bubbles over the road, the slot that shows
-- what you got, the button that uses it, and everything that then flies, floats, rolls or splashes. The
-- server (PowerUps) decides what happens; this draws it, from the same numbers (PowerUpRules).
-- Use: E / X / a tap on the slot. Holding the brake throws a water balloon backward.
local ContextActionService = game:GetService("ContextActionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local TT = ReplicatedStorage:WaitForChild("TurboTides")
local Rules = require(TT:WaitForChild("PowerUpRules"))
local RaceConfig = require(TT:WaitForChild("RaceConfig"))
local UiKit = require(TT:WaitForChild("UiKit"))
local Hud = require(TT:WaitForChild("Hud"))
local Minimap = require(TT:WaitForChild("Minimap"))
local Mixer = require(TT:WaitForChild("Mixer"))
local SoundBank = require(TT:WaitForChild("SoundBank"))
local itemEvent = TT:WaitForChild("Remotes"):WaitForChild("PowerUp")
local models = TT:WaitForChild("PowerUpModels")

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local track = RaceConfig.Active
local SMOKE, SPARK = "rbxasset://textures/particles/smoke_main.dds", "rbxasset://textures/particles/sparkles_main.dds"
local GLOW = UiKit.Images.SoftGlow.id

local stage = nil -- everything on show during a power-up race
local folder = nil

local function myCar()
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	return seat and seat.Name == "DriverSeat" and seat.Parent or nil
end
local function racing() -- am I in this race?
	local car = myCar()
	return car and car:FindFirstChild("NameTag") ~= nil
end
local function near(at, reach)
	return (camera.CFrame.Position - at).Magnitude < reach
end

-- ───────────── bursts ─────────────
local function keys(...)
	local k = {}
	for i, p in ipairs({ ... }) do
		k[i] = NumberSequenceKeypoint.new(p[1], p[2])
	end
	return NumberSequence.new(k)
end
-- a puff of particles at a place (or on an attachment), all at once
local function burst(place, count, props)
	local a = place
	if typeof(place) == "Vector3" then
		a = Instance.new("Attachment")
		a.Name = "TT_Burst"
		a.Parent = workspace.Terrain
		a.WorldPosition = place
		Debris:AddItem(a, 3)
	end
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	e.EmissionDirection = Enum.NormalId.Top
	for k, v in pairs(props) do
		e[k] = v
	end
	e.Parent = a
	e:Emit(count)
	Debris:AddItem(e, 3)
end
local function water(at, strength)
	burst(at, math.floor(46 * strength), {
		Texture = GLOW,
		Color = ColorSequence.new(Color3.fromRGB(226, 252, 255), Color3.fromRGB(64, 196, 236)),
		Size = keys({ 0, 2.2 * strength }, { 1, 0.5 }),
		Transparency = keys({ 0, 0.05 }, { 0.7, 0.2 }, { 1, 1 }),
		Lifetime = NumberRange.new(0.5, 1.1),
		Speed = NumberRange.new(22 * strength, 54 * strength),
		SpreadAngle = Vector2.new(62, 62),
		Acceleration = Vector3.new(0, -105, 0),
		LightInfluence = 0.3,
	})
	burst(at, math.floor(12 * strength), {
		Texture = SMOKE,
		Color = ColorSequence.new(Color3.fromRGB(206, 244, 255)),
		Size = keys({ 0, 3 * strength }, { 1, 11 * strength }),
		Transparency = keys({ 0, 0.35 }, { 1, 1 }),
		Lifetime = NumberRange.new(0.4, 0.8),
		Speed = NumberRange.new(8, 20),
		SpreadAngle = Vector2.new(80, 80),
	})
	-- a ring running outward on the ground
	local ring = Instance.new("Part")
	ring.Shape = Enum.PartType.Cylinder
	ring.Anchored, ring.CanCollide, ring.CanQuery, ring.CanTouch, ring.CastShadow = true, false, false, false, false
	ring.Material, ring.Color, ring.Transparency = Enum.Material.SmoothPlastic, Color3.fromRGB(170, 236, 250), 0.35
	ring.Size = Vector3.new(0.25, 4, 4)
	ring.CFrame = CFrame.new(at - Vector3.new(0, 1.2, 0)) * CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = folder
	TweenService:Create(ring, TweenInfo.new(0.55, Enum.EasingStyle.Quad), { Size = Vector3.new(0.1, 27 * strength, 27 * strength), Transparency = 1 }):Play()
	Debris:AddItem(ring, 0.7)
end
local function sparkle(at, color, count)
	burst(at, count or 22, {
		Texture = SPARK,
		Color = ColorSequence.new(color),
		Size = keys({ 0, 1.5 }, { 1, 0.2 }),
		Lifetime = NumberRange.new(0.35, 0.7),
		Speed = NumberRange.new(12, 28),
		SpreadAngle = Vector2.new(180, 180),
		LightEmission = 0.9,
		LightInfluence = 0,
		Brightness = 2,
	})
end

local function ball(size, color, transparency, material)
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Ball
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material, p.Color, p.Transparency = material or Enum.Material.Glass, color, transparency
	p.Size = Vector3.one * size
	p.Parent = folder
	return p
end

-- a soap bubble: a picture that always faces you, as wide as a ball of that size would be
local function soap(part, size, tint)
	local board = Instance.new("BillboardGui")
	board.Size = UDim2.fromScale(size, size)
	board.LightInfluence = 0
	board.Brightness = 1.15
	board.MaxDistance = 620
	board.Adornee = part
	board.ResetOnSpawn = false
	local skin = UiKit.image(board, "Bubble", { Name = "Skin", Size = UDim2.fromScale(1, 1), ImageColor3 = tint })
	board.Parent = part
	return board, skin
end

-- ───────────── mystery bubbles ─────────────
local TINTS = { Color3.fromRGB(110, 236, 248), Color3.fromRGB(255, 150, 205), Color3.fromRGB(255, 222, 110), Color3.fromRGB(176, 150, 255) }
local function makeBox(i, at)
	local tint = TINTS[(i - 1) % #TINTS + 1]
	local core = ball(0.5, tint, 1, Enum.Material.SmoothPlastic)
	local board = soap(core, Rules.BOX * 2.1, tint)
	local mark = UiKit.text(board, { text = "?", color = UiKit.White, outline = 0.13, outlineColor = tint:Lerp(UiKit.Deep, 0.75), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.7, 0.7) })
	mark.TextScaled = true
	return { at = at, core = core, board = board, mark = mark, tint = tint, grow = 1, hiddenUntil = 0 }
end
local function popBox(b, back)
	if b.hiddenUntil > os.clock() then
		b.hiddenUntil = math.max(b.hiddenUntil, os.clock() + back)
		return
	end
	b.hiddenUntil = os.clock() + back
	b.grow = 0
	if near(b.at, 420) then
		sparkle(b.at, b.tint, 26)
		burst(b.at, 10, { Texture = GLOW, Color = ColorSequence.new(b.tint:Lerp(UiKit.White, 0.5)), Size = keys({ 0, 3 }, { 1, 0 }), Lifetime = NumberRange.new(0.25, 0.45), Speed = NumberRange.new(14, 22), SpreadAngle = Vector2.new(180, 180), LightEmission = 0.6 })
		Mixer.shot(SoundBank.BubblePop, b.at, 1, 0.9 + math.random() * 0.25, 260)
	end
end
local function showBoxes(dt, now)
	for i, b in ipairs(stage.boxes) do
		local there = now > b.hiddenUntil
		b.grow += ((if there then 1 else 0) - b.grow) * (1 - math.exp(-(if there then 7 else 40) * dt))
		local seen = b.grow > 0.03 and near(b.at, 620)
		if b.seen ~= seen then
			b.seen = seen
			b.board.Enabled = seen
		end
		if seen then
			b.core.Position = b.at + Vector3.new(0, 0.45 * math.sin(now * 2.2 + i * 1.3), 0)
			-- it wobbles like a real one
			local wide = Rules.BOX * 2.1 * b.grow
			b.board.Size = UDim2.fromScale(wide * (1 + 0.035 * math.sin(now * 4.3 + i)), wide * (1 + 0.035 * math.sin(now * 4.3 + i + 2)))
			b.mark.Rotation = 9 * math.sin(now * 1.7 + i)
		end
	end
end

-- ───────────── the slot ─────────────
local gui = UiKit.screen("TT_PowerUps", 7)
local dock = UiKit.dock(gui, "Slot", Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -12), UDim2.fromOffset(330, 124), 0.66, 1.6)
local slot = UiKit.frame(dock, { Name = "Box", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 1), Size = UDim2.fromOffset(112, 112), BackgroundTransparency = 0.2, BackgroundColor3 = UiKit.Navy })
UiKit.round(slot, 28)
local slotRim = UiKit.edge(slot, UiKit.White, 5)
local slotPop = Instance.new("UIScale")
slotPop.Parent = slot
local window = Instance.new("ViewportFrame")
window.BackgroundTransparency = 1
window.Size = UDim2.fromScale(1, 1)
window.Ambient, window.LightColor, window.LightDirection = Color3.fromRGB(235, 235, 240), Color3.fromRGB(255, 252, 246), Vector3.new(1, -1.2, 2)
window.Parent = slot
local eye = Instance.new("Camera")
eye.FieldOfView = 30
eye.CFrame = CFrame.lookAt(Vector3.new(0, 1.4, -14), Vector3.zero)
eye.Parent = window
window.CurrentCamera = eye
local badge = UiKit.image(slot, "Bubble", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.86, 0.86), ImageColor3 = Color3.fromRGB(120, 238, 250), Visible = false }) -- the shield
local count = UiKit.text(slot, { Name = "Count", size = 32, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -6, 1, -2), Size = UDim2.fromOffset(52, 34), TextXAlignment = Enum.TextXAlignment.Right, Visible = false, ZIndex = 5 })
local key = UiKit.key(dock, "E", { Name = "Key", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 60, 1, -104), Size = UDim2.fromOffset(36, 34), ZIndex = 6, Visible = false })
UiKit.onInput(function()
	local how = UiKit.input()
	key:FindFirstChildOfClass("TextLabel").Text = if how == "pad" then "X" else "E"
	-- on a touch screen the slot is the button, next to the thumb
	dock.AnchorPoint = if how == "touch" then Vector2.new(1, 1) else Vector2.new(0.5, 1)
	dock.Position = if how == "touch" then UDim2.new(1, -38, 1, -8) else UDim2.new(0.5, 0, 1, -12)
end)
gui.Enabled = false

-- big words about hits and waves, under the place where trick names show
local feedDock = UiKit.dock(gui, "Feed", Vector2.new(0.5, 0), UDim2.fromScale(0.5, 0.2), UDim2.fromOffset(900, 60), 0.6, 1.7)
local feed = UiKit.text(feedDock, { size = 38 })
UiKit.fade(feed, 1)
local feedToken = nil
local function say(text, color, seconds)
	feed.Text, feed.TextColor3 = text, color or UiKit.White
	UiKit.fade(feed, 0)
	local mine = {}
	feedToken = mine
	task.delay(seconds or 1.6, function()
		if feedToken == mine then
			UiKit.fade(feed, 1, 0.3)
		end
	end)
end

-- the power-ups as little models for the slot
local shown = {}
local function showcase(kind)
	if not shown[kind] then
		local source = models:WaitForChild(({ balloon = "WaterBalloon", turbo = "TurboSoda", jelly = "Jellyfish", wave = "TidalWave" })[kind])
		local m = Instance.new("Model")
		local p = source:Clone()
		p.Size *= 5 / math.max(p.Size.X, p.Size.Y, p.Size.Z)
		p.Parent = m
		m.PrimaryPart = p
		shown[kind] = m
	end
	return shown[kind]
end
local slotShows = nil
local function display(kind)
	if slotShows then
		slotShows.Parent = nil
	end
	badge.Visible = kind == "shield"
	slotShows = if kind and kind ~= "shield" then showcase(kind) else nil
	if slotShows then
		slotShows.Parent = window
	end
end

local item = nil -- { kind, count, ready }
local function setCount()
	count.Visible = item ~= nil and item.count > 1 and os.clock() >= item.ready
	count.Text = "x" .. (item and item.count or 0)
	key.Visible = item ~= nil and os.clock() >= item.ready and UiKit.input() ~= "touch"
	slotRim.Color = if item and os.clock() >= item.ready then UiKit.Sun else UiKit.White
end
local function got(kind, n)
	item = { kind = kind, count = n, ready = os.clock() + Rules.READY }
	local mine = item
	Mixer.ui(SoundBank.Roulette, 0.8)
	task.spawn(function()
		-- the slot spins through them all, slower and slower
		local k = math.random(#Rules.Order)
		while item == mine and os.clock() < mine.ready do
			k = k % #Rules.Order + 1
			display(Rules.Order[k])
			slotPop.Scale = 0.94
			task.wait(0.06 + 0.09 * math.clamp(1 - (mine.ready - os.clock()) / Rules.READY, 0, 1))
		end
		if item == mine then
			display(kind)
			slotPop.Scale = 1.35
			UiKit.tween(slotPop, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
			Mixer.ui(SoundBank.ItemReady)
			setCount()
			if not mine.told then
				mine.told = true
				local n_ = Rules.Names[kind]
				say(if mine.count > 1 then n_ .. " x" .. mine.count else n_, UiKit.Sun, 1.1)
			end
		end
	end)
	setCount()
end
local function left(n)
	if item then
		item.count = n
		if n <= 0 then
			item = nil
			display(nil)
		else
			slotPop.Scale = 0.85
			UiKit.tween(slotPop, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
		end
	end
	setCount()
end
RunService.RenderStepped:Connect(function()
	local t = os.clock()
	badge.Rotation = 8 * math.sin(t * 2)
	if slotShows and gui.Enabled and slotShows.PrimaryPart then
		slotShows:PivotTo(CFrame.new(0, 0.2 * math.sin(t * 3), 0) * CFrame.Angles(0.12, math.sin(t * 1.3) * 0.7, 0.1 * math.sin(t * 2)))
	end
end)

local function useIt(_, state)
	if state == Enum.UserInputState.Begin and item and os.clock() >= item.ready then
		local car = myCar()
		local seat = car and car:FindFirstChild("DriverSeat")
		itemEvent:FireServer("use", seat ~= nil and seat.ThrottleFloat < -0.3)
	end
	return Enum.ContextActionResult.Sink
end

do
	local tap = Instance.new("TextButton")
	tap.Name = "Tap"
	tap.BackgroundTransparency = 1
	tap.Text = ""
	tap.Size = UDim2.fromScale(1, 1)
	tap.ZIndex = 9
	tap.Activated:Connect(function()
		useIt(nil, Enum.UserInputState.Begin)
	end)
	tap.Parent = slot
end

-- ───────────── things on the move ─────────────
-- waves: five pieces pushed into each other to make one wall of water, rolling along the road, with a
-- sheet of water behind it
local function makeWave(msg)
	local w = { from = msg.from, start = msg.start, id = msg.id, car = msg.car, pieces = {} }
	for k = -2, 2 do
		local p = models.TidalWave:Clone()
		p.Size = Vector3.new(23, 16, 15)
		p.Parent = folder
		local a = Instance.new("Attachment")
		a.Position = Vector3.new(0, -p.Size.Y * 0.42, -p.Size.Z * 0.45)
		a.Parent = p
		local foam = Instance.new("ParticleEmitter")
		foam.Texture = SMOKE
		foam.Color = ColorSequence.new(Color3.fromRGB(240, 254, 255))
		foam.Size = keys({ 0, 3 }, { 1, 9 })
		foam.Transparency = keys({ 0, 0.2 }, { 1, 1 })
		foam.Lifetime = NumberRange.new(0.4, 0.9)
		foam.Rate = 24
		foam.Speed = NumberRange.new(8, 22)
		foam.SpreadAngle = Vector2.new(60, 30)
		foam.Acceleration = Vector3.new(0, -14, 0)
		foam.Parent = a
		local spray = foam:Clone() -- and off the crest
		spray.Size = keys({ 0, 1.6 }, { 1, 4.5 })
		spray.Rate = 14
		spray.Speed = NumberRange.new(10, 20)
		local top = Instance.new("Attachment")
		top.Position = Vector3.new(0, p.Size.Y * 0.45, -2)
		top.Parent = p
		spray.Parent = top
		w.pieces[k + 3] = { part = p, side = k * 10.6, k = k }
	end
	w.sheets = {}
	for k = 1, 4 do
		local s = Instance.new("Part")
		s.Anchored, s.CanCollide, s.CanQuery, s.CanTouch, s.CastShadow = true, false, false, false, false
		s.Material, s.Color, s.Transparency = Enum.Material.Glass, Color3.fromRGB(70, 206, 232), 0.3 + 0.16 * k
		s.Reflectance = 0.1
		s.Parent = folder
		w.sheets[k] = s
	end
	Mixer.shot(SoundBank.Wave, w.pieces[3].part, 1, 0.85, 700)
	task.delay(2.6, function()
		if w.pieces and w.pieces[3].part.Parent then
			Mixer.shot(SoundBank.Wave, w.pieces[3].part, 1, 0.95, 700)
		end
	end)
	return w
end
local function moveWaves()
	local now = workspace:GetServerTimeNow()
	for id, w in pairs(stage.waves) do
		local t = now - w.start
		if t > Rules.WAVE_LIFE then
			for _, p in ipairs(w.pieces) do
				p.part:Destroy()
			end
			for _, s in ipairs(w.sheets) do
				s:Destroy()
			end
			stage.waves[id] = nil
			Minimap.mark("wave" .. id, nil)
			continue
		end
		local at = Rules.wavePoint(track, w.from + Rules.WAVE_SPEED * math.max(t, 0))
		-- rises out of the road, and sinks away at the end
		local up = math.clamp(t / 0.5, 0, 1) * math.clamp((Rules.WAVE_LIFE - t) / 0.6, 0, 1)
		up = up * up * (3 - 2 * up)
		for _, p in ipairs(w.pieces) do
			local tall = 16.5 * (1 + 0.05 * math.sin(t * 6 + p.k * 0.9)) * (1 - 0.05 * p.k * p.k)
			p.part.Size = Vector3.new(23, tall, 15)
			p.part.CFrame = at * CFrame.new(p.side, tall / 2 - 1.2 - (1 - up) * (tall + 1), 0.9 * p.k * p.k + 0.4 * math.sin(t * 5 + p.k)) * CFrame.Angles(math.rad(3) * math.sin(t * 7 + p.k), 0, 0)
		end
		for k, s in ipairs(w.sheets) do
			local behind = Rules.wavePoint(track, w.from + Rules.WAVE_SPEED * math.max(t, 0) - k * 3)
			s.Size = Vector3.new(54 * up, 0.5 - 0.08 * k, 19)
			s.CFrame = behind * CFrame.new(0, 0.1, 0)
		end
		Minimap.mark("wave" .. id, at.Position, UiKit.Turquoise)
		-- coming up from behind?
		local car = racing()
		if car and w.car ~= myCar() and not w.warned then
			local mine = myCar().PrimaryPart.Position
			local to = mine - at.Position
			if to.Magnitude < 420 and to:Dot(at.LookVector) > 30 then
				w.warned = true
				say("TIDAL WAVE BEHIND YOU!", UiKit.Turquoise, 1.8)
				Mixer.ui(SoundBank.Warn, 1, 0.8)
			end
		end
	end
end

local function moveBalloons(now)
	for id, b in pairs(stage.balloons) do
		local t = now - b.start
		if t > b.seconds + 0.6 then
			b.part:Destroy()
			stage.balloons[id] = nil
		else
			local at = b.from + b.speed * t + Vector3.new(0, -Rules.PULL * t * t / 2, 0)
			b.part.CFrame = CFrame.new(at) * CFrame.Angles(t * 9, t * 5, t * 7)
		end
	end
end

local function moveJellies(now)
	for _, j in pairs(stage.jellies) do
		local t = now - j.start
		local grow = math.min(1, t / 0.25)
		local squash = 1 + 0.1 * math.sin(now * 5 + j.phase)
		j.part.Size = Vector3.new(6.6 / squash, 5.4 * squash, 6.6 / squash) * (0.2 + 0.8 * grow)
		j.part.CFrame = CFrame.new(j.at + Vector3.new(0, j.part.Size.Y / 2 - 0.2, 0)) * CFrame.Angles(0, j.phase + now * 0.4, 0)
	end
end

local function shieldsUp(now)
	for _, model in ipairs(workspace.Vehicles:GetChildren()) do
		local on = model:GetAttribute("Shield") == true
		local s = stage.shields[model]
		if on and not s and model.PrimaryPart then
			local size = model:GetExtentsSize()
			s = { wide = math.max(size.X, size.Y, size.Z) * 1.22, since = now }
			s.core = ball(0.5, UiKit.White, 1, Enum.Material.SmoothPlastic)
			s.board, s.skin = soap(s.core, 1, Color3.fromRGB(120, 238, 250))
			stage.shields[model] = s
		elseif s and (not on or not model.PrimaryPart) then
			s.core:Destroy()
			stage.shields[model] = nil
			if model.PrimaryPart and near(model.PrimaryPart.Position, 400) then
				sparkle(model.PrimaryPart.Position, Color3.fromRGB(150, 240, 255), 36)
				Mixer.shot(SoundBank.BubblePop, model.PrimaryPart, 1, 0.7, 300)
			end
			s = nil
		end
		if s then
			local t = now - s.since
			local size = s.wide * (1 - math.exp(-9 * t)) * (1 + 0.02 * math.sin(now * 8))
			s.core.Position = model.PrimaryPart.Position + Vector3.new(0, s.wide * 0.07, 0)
			s.board.Size = UDim2.fromScale(size * (1 + 0.02 * math.sin(now * 5)), size * (1 + 0.02 * math.sin(now * 5 + 2)))
			-- in front of the vehicle, so it is inside; thinner round your own, to see through
			local own = model == myCar() and not player:GetAttribute("TT_CamOverride")
			s.board.StudsOffset = Vector3.new(0, 0, size * (if own then 0.22 else 0.42))
			s.skin.ImageTransparency = if own then 0.42 else 0
		end
	end
	for model, s in pairs(stage.shields) do
		if not model.Parent then
			s.core:Destroy()
			stage.shields[model] = nil
		end
	end
end

-- little stars round someone who was hit
local function dizzy(car)
	local chassis = car.PrimaryPart
	if not chassis or not near(chassis.Position, 320) then
		return
	end
	local stars = {}
	for k = 1, 5 do
		stars[k] = ball(0.75, UiKit.Sun, 0, Enum.Material.Neon)
	end
	local high = car:GetExtentsSize().Y * 0.5 + 2
	local t0 = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		if t > 1.5 or not chassis.Parent then
			conn:Disconnect()
			for _, s in ipairs(stars) do
				s:Destroy()
			end
			return
		end
		for k, s in ipairs(stars) do
			local a = t * 7 + k * 2 * math.pi / 5
			s.Position = chassis.Position + Vector3.new(math.cos(a) * 3.6, high + 0.4 * math.sin(a * 2), math.sin(a) * 3.6)
			s.Transparency = math.clamp((t - 1.1) / 0.4, 0, 1)
		end
	end)
end

-- ───────────── on and off ─────────────
local function off()
	if not stage then
		return
	end
	for id in pairs(stage.waves) do
		Minimap.mark("wave" .. id, nil)
	end
	stage.conn:Disconnect()
	stage = nil
	folder:Destroy()
	item = nil
	display(nil)
	table.clear(shown)
	gui.Enabled = false
	UiKit.fade(feed, 1)
	ContextActionService:UnbindAction("TT_UseItem")
end

local function on()
	off()
	folder = Instance.new("Folder")
	folder.Name = "TT_PowerUps"
	folder.Parent = workspace
	stage = { boxes = {}, balloons = {}, jellies = {}, waves = {}, shields = {} }
	for i, at in ipairs(Rules.boxes(track)) do
		stage.boxes[i] = makeBox(i, at)
	end
	if racing() then
		gui.Enabled = true
		item = nil
		setCount()
		ContextActionService:BindAction("TT_UseItem", useIt, false, Enum.KeyCode.E, Enum.KeyCode.ButtonX, Enum.KeyCode.ButtonR1)
	end
	stage.conn = RunService.RenderStepped:Connect(function(dt)
		local now = os.clock()
		showBoxes(dt, now)
		moveBalloons(now)
		moveJellies(now)
		moveWaves()
		shieldsUp(now)
		-- my own bubbles pop the moment I touch them, without waiting for the server to say so
		local car = not item and racing() and myCar()
		local chassis = car and car.PrimaryPart
		if chassis then
			local reach = (car:GetAttribute("Width") or 7) / 2 + Rules.BOX
			for _, b in ipairs(stage.boxes) do
				local to = b.at - chassis.Position
				if now > b.hiddenUntil and math.abs(to.X) < reach and math.abs(to.Z) < reach + 1 and math.abs(to.Y) < 8 then
					popBox(b, 0.8)
					break
				end
			end
		end
		if not racing() and gui.Enabled then
			gui.Enabled = false
			ContextActionService:UnbindAction("TT_UseItem")
		end
	end)
end

itemEvent.OnClientEvent:Connect(function(msg)
	local kind = msg.type
	if kind == "on" then
		on()
		return
	elseif kind == "off" then
		off()
		return
	elseif not stage then
		return
	end
	local mine = msg.car ~= nil and msg.car == myCar()
	local chassis = msg.car and msg.car.Parent and msg.car.PrimaryPart
	if kind == "taken" then
		popBox(stage.boxes[msg.box], msg.back)
	elseif kind == "got" then
		got(msg.kind, msg.count)
	elseif kind == "left" then
		left(msg.count)
	elseif kind == "throw" then
		local p = models.WaterBalloon:Clone()
		p.Size *= 0.82
		p.Parent = folder
		local drip = Instance.new("ParticleEmitter")
		drip.Texture = GLOW
		drip.Color = ColorSequence.new(Color3.fromRGB(150, 232, 255))
		drip.Size = keys({ 0, 1.1 }, { 1, 0.2 })
		drip.Lifetime = NumberRange.new(0.25, 0.5)
		drip.Rate = 50
		drip.Speed = NumberRange.new(1, 4)
		drip.SpreadAngle = Vector2.new(180, 180)
		drip.Acceleration = Vector3.new(0, -40, 0)
		drip.Parent = p
		stage.balloons[msg.id] = { part = p, from = msg.from, speed = msg.speed, seconds = msg.seconds, start = os.clock() }
		Mixer.shot(SoundBank.Throw, msg.from, 1, 1, 260)
	elseif kind == "landed" then
		local b = stage.balloons[msg.id]
		if b then
			b.part:Destroy()
			stage.balloons[msg.id] = nil
		end
	elseif kind == "splash" then
		if near(msg.at, 520) then
			water(msg.at, 1)
			Mixer.shot(SoundBank.Splat[math.random(#SoundBank.Splat)], msg.at, 1, 1, 380)
		end
	elseif kind == "jelly" then
		local p = models.Jellyfish:Clone()
		p.Parent = folder
		stage.jellies[msg.id] = { part = p, at = msg.at, start = os.clock(), phase = msg.id * 1.7 }
		Mixer.shot(SoundBank.BubblePop, msg.at, 0.8, 0.6, 220)
	elseif kind == "squish" then
		local j = stage.jellies[msg.id]
		if j then
			if not msg.quiet then
				burst(j.at + Vector3.new(0, 2, 0), 30, {
					Texture = GLOW,
					Color = ColorSequence.new(Color3.fromRGB(255, 120, 220), Color3.fromRGB(130, 80, 255)),
					Size = keys({ 0, 2.4 }, { 1, 0.4 }),
					Lifetime = NumberRange.new(0.4, 0.9),
					Speed = NumberRange.new(16, 38),
					SpreadAngle = Vector2.new(70, 70),
					Acceleration = Vector3.new(0, -80, 0),
				})
			end
			j.part:Destroy()
			stage.jellies[msg.id] = nil
		end
	elseif kind == "wave" then
		stage.waves[msg.id] = makeWave(msg)
		if mine then
			say("TIDAL WAVE!", UiKit.Turquoise)
		end
	elseif kind == "shield" then
		if chassis then
			Mixer.shot(SoundBank.ShieldUp, chassis, 1, 1, 260)
		end
	elseif kind == "blocked" then
		if mine then
			say("BLOCKED!", UiKit.Turquoise, 1.2)
		end
	elseif kind == "turbo" then
		if chassis then
			local a = Instance.new("Attachment")
			a.Position = Vector3.new(0, 0, chassis.Size.Z / 2)
			a.Parent = chassis
			local fizz = Instance.new("ParticleEmitter")
			fizz.Texture = GLOW
			fizz.Color = ColorSequence.new(Color3.fromRGB(255, 214, 120), Color3.fromRGB(255, 130, 60))
			fizz.Size = keys({ 0, 1.6 }, { 1, 0.3 })
			fizz.Lifetime = NumberRange.new(0.4, 0.8)
			fizz.Rate = 90
			fizz.Speed = NumberRange.new(8, 24)
			fizz.SpreadAngle = Vector2.new(50, 50)
			fizz.Acceleration = Vector3.new(0, 14, 0)
			fizz.LightEmission = 0.6
			fizz.Parent = a
			task.delay(2.2, function()
				fizz.Enabled = false
			end)
			Debris:AddItem(a, 3.2)
		end
		if mine then
			say("TURBO SODA!", UiKit.Sun, 1)
		end
	elseif kind == "hit" then
		if chassis then
			dizzy(msg.car)
			if msg.kind == "wave" and near(chassis.Position, 520) then
				water(chassis.Position, 1.3)
			end
			Mixer.shot(SoundBank.Slip, chassis, if mine then 1 else 0.6, 1, 300)
		end
		local how = ({ balloon = "SOAKED", jelly = "SLIPPED ON A JELLYFISH", wave = "WIPED OUT" })[msg.kind]
		if msg.id == player.UserId then
			if msg.kind ~= "jelly" then
				Hud.soak(1.9)
			end
			if msg.byId == player.UserId then
				say("OOPS! THAT WAS YOURS", UiKit.Coral)
			elseif msg.kind == "jelly" then
				say("JELLYFISH!", UiKit.Coral)
			else
				say(how .. " BY " .. string.upper(msg.by or "SOMEONE") .. "!", UiKit.Coral)
			end
		elseif msg.byId == player.UserId then
			say(({ balloon = "YOU SOAKED ", jelly = "YOUR JELLYFISH GOT ", wave = "YOU WIPED OUT " })[msg.kind] .. string.upper(msg.name) .. "!", UiKit.Sun)
			Mixer.ui(SoundBank.Chime, 0.8, 1.4)
		end
	end
end)
