-- Coral Coast start/finish: the arch over the line, the striped grandstand with its crowd, fans on
-- the beach opposite, barriers, confetti cannons, fireworks, celebration sounds, the podium, and the
-- paddock behind the stand, where players arrive, with its two start pads. Positions follow the track's start
-- line; RaceConfig works out the pads, the grid and the parked cars from the same line.
-- The result is workspace.Race, where the game's RaceClient and Crowd modules look for it.
local home = game:GetService("ReplicatedStorage").TurboTides
local copy = home.RaceConfig:Clone()
copy.Name = "RaceConfigForBuild"
copy.Parent = home
local okConfig, RaceConfig = pcall(require, copy)
copy:Destroy()
assert(okConfig, RaceConfig)
local track = RaceConfig.CoralCoast
local T = game:GetService("ServerStorage"):FindFirstChild("PropTemplates")

local old = workspace:FindFirstChild("Race")
if old then
	old:Destroy()
end
local race = Instance.new("Model")
race.Name = "Race"
race.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
local function folder(name)
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = race
	return f
end

local rng = Random.new(1215)
local function pick(list)
	return list[rng:NextInteger(1, #list)]
end
-- the finish line's frame: -Z along the race direction, +X to the sea side, ground at y0
local line, along0 = pos(Road, 1), dir(Road, 1)
local y0 = ground(line.X, line.Z - 60)
local F = CFrame.lookAt(Vector3.new(line.X, y0, line.Z), Vector3.new(line.X, y0, line.Z) + along0)
local HALF = W / 2

local function words(p, face, text, color, pps)
	local g = Instance.new("SurfaceGui")
	g.Face = face
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = pps or 30
	g.LightInfluence = 0.4
	local l = Instance.new("TextLabel")
	l.Size = UDim2.fromScale(1, 1)
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBlack
	l.TextScaled = true
	l.TextColor3 = color
	l.Text = text
	l.Parent = g
	g.Parent = p
end

-- ───────────── finish arch ─────────────
local arch = folder("FinishArch")
for _, side in ipairs({ -1, 1 }) do
	local x = side * (HALF + 5)
	part(arch, "Pillar", Vector3.new(4, 26, 4), F * CFrame.new(x, 13, 0), C.white)
	for k = 0, 3 do
		part(arch, "Band", Vector3.new(4.3, 1.4, 4.3), F * CFrame.new(x, 3 + k * 6, 0), C.coral)
	end
end
local banner = part(arch, "Banner", Vector3.new(W + 14, 6, 1.6), F * CFrame.new(0, 23, 0) * CFrame.Angles(0, math.pi, 0), C.teal)
words(banner, Enum.NormalId.Front, "FINISH", C.white) -- faces cars coming up the straight
words(banner, Enum.NormalId.Back, "TURBO TIDES", C.white)
for i = 0, 31 do
	for j = 0, 1 do
		part(arch, "Check", Vector3.new(2, 1, 1.7), F * CFrame.new(-31 + i * 2, 19.5 - j, 0), if (i + j) % 2 == 0 then rgb(25, 25, 25) else C.white, FLAT)
	end
end

-- ───────────── the crowd ─────────────
local crowd = folder("Crowd")
local SHIRTS = { C.coral, C.yellow, C.teal, C.blue, rgb(240, 120, 180), rgb(120, 205, 80), rgb(255, 150, 50), rgb(150, 100, 220), C.white, C.red }
local PANTS = { rgb(40, 50, 90), rgb(30, 30, 35), rgb(190, 170, 120), rgb(110, 110, 120), rgb(70, 110, 170) }
local SKIN = { rgb(255, 204, 153), rgb(234, 184, 146), rgb(204, 142, 105), rgb(160, 95, 60), rgb(124, 72, 45), rgb(245, 205, 48) }
local SIGNS = { "YOU'RE THE BEST!", "GO GO GO!", "#1", "TURBO TIDES!", "WOOHOO!", "VROOM!", "CHAMPION!", "SO FAST!", "LET'S GO!", "WINNER!", "BEACH SPEED!", "HONK HONK!", "SURF'S UP!", "FASTER!" }
local SIGN_COLORS = { C.yellow, C.white, rgb(255, 170, 200), rgb(150, 230, 235) }
local fans = 0
local function fan(at, face, signChance)
	fans += 1
	local root = CFrame.lookAt(at, at + face)
	local m = Instance.new("Model")
	m.Name = "Fan"
	m:SetAttribute("Phase", rng:NextNumber(0, 2 * math.pi))
	local skin = pick(SKIN)
	part(m, "Body", Vector3.new(1.9, 2, 1), root, pick(SHIRTS), FLAT)
	part(m, "Legs", Vector3.new(1.8, 1.4, 0.95), root * CFrame.new(0, -1.7, 0), pick(PANTS), FLAT)
	local head = part(m, "Head", Vector3.new(1.2, 1.2, 1.2), root * CFrame.new(0, 1.62, 0), skin, FLAT)
	local face1 = Instance.new("Decal")
	face1.Texture = "rbxasset://textures/face.png"
	face1.Face = Enum.NormalId.Front
	face1.Parent = head
	local holds = rng:NextNumber() < (signChance or 0.18)
	for _, side in ipairs({ -1, 1 }) do
		local cf = root * CFrame.new(side * 1.25, 1.0, 0) * CFrame.Angles(0, 0, side * (if holds then 2.75 else 0.12)) * CFrame.new(0, -0.85, 0)
		part(m, if side < 0 then "ArmL" else "ArmR", Vector3.new(0.6, 1.7, 0.6), cf, skin, FLAT)
	end
	if rng:NextNumber() < 0.35 then
		local cap = pick(SHIRTS)
		part(m, "Cap", Vector3.new(1.3, 0.4, 1.3), root * CFrame.new(0, 2.38, 0), cap, FLAT)
		part(m, "Brim", Vector3.new(1.3, 0.15, 0.7), root * CFrame.new(0, 2.25, -0.95), cap, FLAT)
	end
	if holds then
		m:SetAttribute("Sign", true)
		local board = part(m, "Sign", Vector3.new(4.4, 2.3, 0.2), root * CFrame.new(0, 3.75, -0.45), pick(SIGN_COLORS), FLAT)
		words(board, Enum.NormalId.Front, pick(SIGNS), if rng:NextNumber() < 0.5 then C.coral else C.navy, 25)
	end
	m.Parent = crowd
end

-- ───────────── grandstand on the infield side: red and yellow rows under a striped roof ─────────────
local stands = folder("Stands")
local Z0, Z1, ROWS = 62, -228, 4 -- from behind the line to past where finishers stop
local front = HALF + 12
local toTrack = F:VectorToWorldSpace(Vector3.xAxis)
for r = 0, ROWS - 1 do
	local x, h = -(front + 2 + 4 * r), 1.3 + 1.5 * r
	for s = 0, 2 do
		local a, b = Z0 + (Z1 - Z0) * s / 3, Z0 + (Z1 - Z0) * (s + 1) / 3
		part(stands, "Row", Vector3.new(4, h, math.abs(b - a)), F * CFrame.new(x, h / 2, (a + b) / 2), if s == 1 then C.yellow else rgb(236, 88, 74))
	end
	for z = Z0 - 3, Z1 + 3, -5 do
		local p = (F * CFrame.new(x + rng:NextNumber(-0.4, 0.4), h + 2.4, z + rng:NextNumber(-0.6, 0.6))).Position
		fan(p, toTrack)
	end
end
local deep = front + 4 * ROWS
part(stands, "BackWall", Vector3.new(1.5, 20, math.abs(Z1 - Z0)), F * CFrame.new(-(deep + 0.8), 10, (Z0 + Z1) / 2), C.white)
local stripe = math.abs(Z1 - Z0) / 22
for i = 0, 21 do
	part(stands, "Roof", Vector3.new(deep - front + 8, 0.9, stripe), F * CFrame.new(-(front + deep + 2) / 2, 20.4, Z0 - stripe * (i + 0.5)), if i % 2 == 0 then C.teal else C.white)
end
for k = 0, 5 do
	part(stands, "Post", Vector3.new(1, 20, 1), F * CFrame.new(-(front - 1.5), 10, Z0 - 2 - k * (math.abs(Z1 - Z0) - 4) / 5), C.white)
end
local roofSign = part(stands, "RoofSign", Vector3.new(130, 3.4, 0.5), CFrame.lookAt((F * CFrame.new(-(front - 3), 18.4, (Z0 + Z1) / 2)).Position, (F * CFrame.new(0, 18.4, (Z0 + Z1) / 2)).Position), C.navy)
words(roofSign, Enum.NormalId.Front, "WELCOME TO TURBO TIDES!", C.yellow, 20)
-- flower boxes at both ends, as in the art
for _, z in ipairs({ Z0 + 7, Z1 - 7 }) do
	local box = part(stands, "FlowerBox", Vector3.new(18, 3, 10), F * CFrame.new(-(front + 9), 1.5, z), rgb(206, 206, 204))
	if T and T:FindFirstChild("Bush") then
		for _, o in ipairs({ -5, 1, 6 }) do
			local b = T.Bush:Clone()
			b.Size *= 0.8
			b.PivotOffset = CFrame.new(0, -b.Size.Y / 2, 0)
			b.CanCollide = false
			b:PivotTo(box.CFrame * CFrame.new(o, 1.3, rng:NextNumber(-1, 1)) * CFrame.Angles(0, rng:NextNumber(0, 6), 0))
			b.Parent = stands
		end
	end
end

-- ───────────── beachgoers opposite, behind a barrier ─────────────
for _ = 1, 62 do
	local x, z = HALF + rng:NextNumber(14, 48), rng:NextNumber(Z1 + 30, Z0 - 20)
	local p = (F * CFrame.new(x, 0, z)).Position
	fan(Vector3.new(p.X, ground(p.X, p.Z) + 2.4, p.Z), -toTrack, 0.28)
end
if T then
	for i, z in ipairs({ 20, -50, -115, -180 }) do
		local p = (F * CFrame.new(HALF + 58, 0, z)).Position
		local u = (T:FindFirstChild(if i % 2 == 0 then "UmbrellaTeal" else "Umbrella") or T.Umbrella):Clone()
		u.Size *= 1.15
		u.PivotOffset = CFrame.new(0, -u.Size.Y / 2, 0)
		u.CanCollide = false
		u:PivotTo(CFrame.new(p.X, ground(p.X, p.Z) - 0.3, p.Z))
		u.Parent = stands
	end
end
local function barrier(side, offset, z0, z1)
	for i = 0, math.floor(math.abs(z1 - z0) / 8) - 1 do
		part(stands, "Barrier", Vector3.new(1.4, 3.2, 8), F * CFrame.new(side * offset, 1.6, z0 - 8 * i - 4), if i % 2 == 0 then C.red else C.white)
	end
end
barrier(-1, HALF + 8, Z0, Z1)
barrier(1, HALF + 8, Z0, Z1)

-- ───────────── confetti cannons and fireworks ─────────────
local cannons = folder("Cannons")
local CONFETTI = { C.coral, C.yellow, C.teal, rgb(240, 120, 180), rgb(120, 205, 80), C.white }
local function cannon(x, y, z, aim)
	local w = F:VectorToWorldSpace(aim.Unit)
	local side = w:Cross(Vector3.zAxis)
	if side.Magnitude < 0.1 then
		side = w:Cross(Vector3.xAxis)
	end
	local cf = CFrame.fromMatrix((F * CFrame.new(x, y, z)).Position, side.Unit, w)
	local c = part(cannons, "Cannon", Vector3.new(1.4, 2.4, 1.4), cf, C.navy, { CanCollide = false, CanQuery = false })
	part(cannons, "Rim", Vector3.new(1.7, 0.4, 1.7), cf * CFrame.new(0, 1.2, 0), C.yellow, FLAT)
	for _, color in ipairs(CONFETTI) do
		local e = Instance.new("ParticleEmitter")
		e.Name = "Confetti"
		e.Texture = "rbxasset://textures/particles/SquareParticle.png"
		e.Color = ColorSequence.new(color)
		e.Size = NumberSequence.new(0.5)
		e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.85, 0), NumberSequenceKeypoint.new(1, 1) })
		e.Lifetime = NumberRange.new(3.5, 5.5)
		e.Speed = NumberRange.new(50, 80)
		e.SpreadAngle = Vector2.new(24, 24)
		e.Acceleration = Vector3.new(0, -24, 0)
		e.Drag = 0.9
		e.Rotation = NumberRange.new(0, 360)
		e.RotSpeed = NumberRange.new(-400, 400)
		e.EmissionDirection = Enum.NormalId.Top
		e.LightInfluence = 0.5
		e.Rate = 0
		e.Parent = c
	end
end
cannon(-(HALF + 3), 2, -4, Vector3.new(0.6, 1, -0.4))
cannon(HALF + 3, 2, -4, Vector3.new(-0.6, 1, -0.4))
for _, z in ipairs({ -60, -130 }) do
	cannon(-(HALF + 10), 2.6, z, Vector3.new(0.5, 1, 0))
	cannon(HALF + 10, 2.6, z, Vector3.new(-0.5, 1, 0))
end
cannon(-(front - 4), 19.6, -40, Vector3.new(0.8, 0.45, 0))
cannon(-(front - 4), 19.6, -110, Vector3.new(0.8, 0.45, 0))
local fireworks = folder("Fireworks")
for _, o in ipairs({ { -62, 46, -30 }, { -68, 56, -90 }, { -62, 48, -150 }, { 110, 44, -40 }, { 125, 56, -100 }, { 112, 46, -160 } }) do
	local spot = part(fireworks, "Spot", Vector3.new(1, 1, 1), F * CFrame.new(o[1], o[2], o[3]), C.white, { Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false })
	local e = Instance.new("ParticleEmitter")
	e.Name = "Burst"
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.LightEmission = 1
	e.LightInfluence = 0
	e.Brightness = 8
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 4), NumberSequenceKeypoint.new(1, 0.6) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.7, 0.15), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new(1.3, 2.1)
	e.Speed = NumberRange.new(40, 60)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Drag = 1.5
	e.Acceleration = Vector3.new(0, -12, 0)
	e.Rate = 0
	e.Parent = spot
end
-- where the crowd's cheers come from (RaceClient plays them)
part(race, "SoundSpot", Vector3.new(1, 1, 1), F * CFrame.new(0, 10, -70), C.white, { Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false })
if T and T:FindFirstChild("Podium") then
	local p = T.Podium:Clone()
	p.Size *= 1.2
	p.PivotOffset = CFrame.new(0, -p.Size.Y / 2, 0)
	local at = (F * CFrame.new(-(front + 14), 0, Z1 - 26)).Position
	p:PivotTo(CFrame.lookAt(Vector3.new(at.X, ground(at.X, at.Z) - 0.2, at.Z), Vector3.new(line.X, 0, at.Z)))
	p.Parent = stands
end

-- ───────────── the paddock: where players arrive, and a start pad for each kind of race ─────────────
-- StartPads (on each player's device) puts the sign over a pad and brings its lights and the arrows to life.
local pad = folder("RacePad")
local images = require(home.UiImages:Clone())
local flat = CFrame.Angles(0, 0, math.rad(90))
local PADFLAT = { Shape = Enum.PartType.Cylinder, CanCollide = false, CanTouch = false, CanQuery = false, CastShadow = false }
local LIE = { CanCollide = false, CanTouch = false, CanQuery = false, CastShadow = false }
-- a picture lying on the ground, the right way up for somebody looking at the pads
local function picture(parent, name, at, y, width, height, image)
	local p = part(parent, name, Vector3.new(height, 0.1, width), CFrame.new(at.X, y - 0.05, at.Z) * CFrame.Angles(0, math.pi, 0), C.white, LIE)
	p.Transparency = 1
	local g = Instance.new("SurfaceGui")
	g.Face = Enum.NormalId.Top
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = 24
	g.LightInfluence = 0.6
	local pic = Instance.new("ImageLabel")
	pic.BackgroundTransparency = 1
	pic.AnchorPoint, pic.Position = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5)
	pic.Size = UDim2.fromOffset(width * 24, height * 24)
	pic.Rotation = 0
	pic.ScaleType = Enum.ScaleType.Fit
	pic.Image = images[image].id
	pic.Parent = g
	g.Parent = p
end
-- a round plate whose top is this high above the ground
local function plate(parent, name, at, y, top, radius, color, material)
	local p = part(parent, name, Vector3.new(0.4, radius * 2, radius * 2), CFrame.new(at.X, y + top - 0.2, at.Z) * flat, color, PADFLAT)
	p.Material = material or Enum.Material.SmoothPlastic
	return p
end
local KINDS = {
	{ kind = "race", at = track.pad.center, color = rgb(255, 196, 30), check = rgb(24, 26, 34), icon = "IconCheckeredFlag" },
	{ kind = "power", at = track.powerPad.center, color = rgb(160, 80, 246), check = rgb(226, 86, 190), icon = "Bubble" },
}
local R = track.pad.radius
local arrows = Instance.new("Model")
arrows.Name = "Arrows"
for _, k in ipairs(KINDS) do
	local at = k.at
	local y = ground(at.X, at.Z)
	local m = Instance.new("Model")
	m.Name = "StartPad"
	m:SetAttribute("Kind", k.kind)
	-- a checkered rim, the colored floor, and a light for each of the eight racers
	plate(m, "Rim", at, y, 0.16, R + 1.7, C.white)
	for i = 0, 35 do
		local a = math.rad(i * 10)
		if i % 2 == 0 then
			local c = Vector3.new(at.X + math.cos(a) * (R + 0.45), y + 0.14, at.Z + math.sin(a) * (R + 0.45))
			part(m, "Check", Vector3.new(3, 0.12, 2.2), CFrame.lookAt(c, Vector3.new(at.X, c.Y, at.Z)), k.check, LIE)
		end
	end
	plate(m, "Floor", at, y, 0.26, R - 0.7, k.color)
	for i = 1, 8 do
		local a = math.rad(i * 45 - 22.5)
		plate(m, "Pip" .. i, Vector3.new(at.X - math.cos(a) * (R - 3.4), 0, at.Z - math.sin(a) * (R - 3.4)), y, 0.36, 1.7, rgb(28, 40, 70))
	end
	picture(m, "Mark", at, y + 0.33, 15, 15, k.icon) -- what kind it is
	-- a soft column of light, and where the sign floats
	local foot = part(m, "Light", Vector3.one, CFrame.new(at.X, y + 0.5, at.Z), C.white, LIE)
	foot.Transparency = 1
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a1.Position = Vector3.new(0, 22, 0)
	a0.Parent, a1.Parent = foot, foot
	local glow = Instance.new("Beam")
	glow.Name = "Glow"
	glow.Attachment0, glow.Attachment1 = a0, a1
	glow.Texture, glow.TextureMode, glow.TextureLength = images.SoftBeam.id, Enum.TextureMode.Stretch, 1
	glow.Width0, glow.Width1 = R * 2.1, R * 2.1
	glow.FaceCamera = true
	glow.Segments = 1
	glow.Color = ColorSequence.new(k.color)
	glow.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(0.5, 0.78), NumberSequenceKeypoint.new(1, 1) })
	glow.LightEmission, glow.LightInfluence, glow.Brightness = 0.5, 0, 1.4
	glow.Parent = foot
	local spot = part(m, "SignSpot", Vector3.one, CFrame.new(at.X, y + 15.6, at.Z), C.white, LIE)
	spot.Transparency = 1
	m.Parent = pad
	-- arrows on the sand, from where players arrive to the pad
	local from, to = track.spawn, at
	local way = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	local first, last = 15, way.Magnitude - R - 5
	way = way.Unit
	for n = 0, 5 do
		local c = from + way * (first + (last - first) * n / 5)
		local cy = ground(c.X, c.Z) + 0.12
		local cf = CFrame.lookAt(Vector3.new(c.X, cy, c.Z), Vector3.new(c.X, cy, c.Z) + way)
		for _, side in ipairs({ -1, 1 }) do
			local a = part(arrows, "Arrow", Vector3.new(1.3, 0.1, 4.4), cf * CFrame.new(side * 1.35, 0, 0) * CFrame.Angles(0, side * math.rad(42), 0), k.color, LIE)
			a.Material = Enum.Material.Neon
			a:SetAttribute("Beat", n + 1)
			a:SetAttribute("Kind", k.kind)
		end
	end
end
arrows.Parent = pad

-- players arrive on a round mat, side by side, looking at the pads
for _, old in ipairs(workspace:GetChildren()) do
	if old:IsA("SpawnLocation") then
		old:Destroy()
	end
end
local s = track.spawn
local sy = ground(s.X, s.Z)
plate(pad, "SpawnRing", s, sy, 0.16, 12.2, C.white)
plate(pad, "SpawnMat", s, sy, 0.24, 11, C.teal)
picture(pad, "SpawnLogo", s + Vector3.new(1, 0, 0), sy + 0.3, 19, 11.5, "Logo")
for k, spot in ipairs(track.spawns) do
	local l = Instance.new("SpawnLocation")
	l.Name = "Spawn" .. k
	l.Anchored, l.CanCollide, l.CanQuery, l.CanTouch, l.CastShadow = true, false, false, false, false
	l.Neutral, l.Duration, l.Transparency = true, 0, 1
	l.Size = Vector3.new(4, 1, 4)
	l.CFrame = spot + Vector3.new(0, sy + 0.2 - spot.Y, 0)
	l.Parent = pad
end

-- greenery round it, clear of the vehicles
local green = folder("Paddock")
local function plant(name, x, z, scale, yaw)
	local t = T and T:FindFirstChild(name)
	if not t then
		return
	end
	local at = (track.pad.center + track.powerPad.center) / 2 + Vector3.new(x, 0, z)
	local p = t:Clone()
	p.Size *= scale
	if p:GetAttribute("UpAlongZ") then
		p.PivotOffset = CFrame.fromMatrix(Vector3.new(0, 0, p.Size.Z / 2), Vector3.xAxis, -Vector3.zAxis, Vector3.yAxis)
	else
		p.PivotOffset = CFrame.new(0, -p.Size.Y / 2, 0)
	end
	p.CanCollide, p.CanQuery = false, false
	p:PivotTo(CFrame.new(at.X, ground(at.X, at.Z) - 0.3, at.Z) * CFrame.Angles(0, yaw, 0))
	p.Parent = green
end
for _, q in ipairs({
	{ "PalmTall", 30, -44, 1.35, 0.4 }, { "PalmShort", 37, -33, 1.2, 2 }, { "Bush", 27, -35, 1.3, 1.6 }, { "Bush", 34, -24, 1, 1.4 },
	{ "PalmTall", 34, 2, 1.2, 1.3 }, { "Bush", 29, -5, 1.2, 1.8 }, { "Bush", 30, 8, 1, 1.2 },
	{ "PalmTall", 31, 42, 1.3, 3 }, { "PalmShort", 38, 30, 1.1, 4 }, { "Bush", 28, 33, 1.3, 1.5 }, { "Bush", 35, 20, 1, 1.7 },
	{ "PalmTall", 2, -59, 1.2, 5 }, { "Bush", 9, -50, 1.2, 3 }, { "PalmShort", -13, -56, 1, 1 }, { "Bush", -5, -49, 1, 2.8 },
}) do
	plant(q[1], q[2], q[3], q[4], q[5])
end

race.Parent = workspace
place()
return ("race area: %d fans, %d pieces"):format(fans, #race:GetDescendants())
