-- Turbo Tides, test track: the finish-line party and the race pad. Builds the finish arch, two
-- grandstands packed with fans (some holding signs), barriers, confetti cannons, firework launch
-- spots, the celebration sounds and the RACE pad where races start. Each player's Crowd module
-- animates the fans, so they are plain anchored parts with no physics.
-- Run in Studio's edit session after syncing:   node tools/studio.mjs luau studio/build_race_area.luau
local RaceConfig = require(game:GetService("ReplicatedStorage").TurboTides.RaceConfig)
local oval = RaceConfig.TestOval

local old = workspace:FindFirstChild("Race")
if old then
	old:Destroy()
end
local race = Instance.new("Model")
race.Name = "Race"
-- always on every player's device, so the crowd and effects are there when the party starts
race.ModelStreamingMode = Enum.ModelStreamingMode.Persistent

local rng = Random.new(1215)
local function pick(list)
	return list[rng:NextInteger(1, #list)]
end

local WHITE = Color3.fromRGB(245, 245, 245)
local CORAL = Color3.fromRGB(255, 107, 91)
local TEAL = Color3.fromRGB(38, 186, 196)
local YELLOW = Color3.fromRGB(255, 205, 50)
local NAVY = Color3.fromRGB(30, 52, 92)
local RED = Color3.fromRGB(214, 58, 52)
local STAND = Color3.fromRGB(196, 204, 212)
local STAND2 = Color3.fromRGB(170, 182, 194)
local DECOR = { CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }

local function folder(name)
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = race
	return f
end

local function part(parent, name, size, cf, color, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if props then
		for k, v in pairs(props) do
			p[k] = v
		end
	end
	p.Parent = parent
	return p
end

local function words(p, face, text, color, pixelsPerStud)
	local g = Instance.new("SurfaceGui")
	g.Face = face
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = pixelsPerStud or 30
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

-- ───────────── finish arch over the line ─────────────
local arch = folder("FinishArch")
for _, x in ipairs({ -137, -83 }) do
	part(arch, "Pillar", Vector3.new(4, 26, 4), CFrame.new(x, 13, 0), WHITE)
	for k = 0, 3 do
		part(arch, "Band", Vector3.new(4.3, 1.4, 4.3), CFrame.new(x, 3 + k * 6, 0), CORAL)
	end
end
local banner = part(arch, "Banner", Vector3.new(58, 6, 1.6), CFrame.lookAt(Vector3.new(-110, 23, 0), Vector3.new(-110, 23, 1)), TEAL)
words(banner, Enum.NormalId.Front, "FINISH", WHITE) -- faces drivers coming up the straight
words(banner, Enum.NormalId.Back, "TURBO TIDES", WHITE)
for i = 0, 28 do
	for j = 0, 1 do
		local dark = (i + j) % 2 == 0
		part(arch, "Check", Vector3.new(2, 1, 1.7), CFrame.new(-138 + i * 2, 19.5 - j, 0), if dark then Color3.fromRGB(25, 25, 25) else WHITE)
	end
end

-- ───────────── grandstands and the crowd ─────────────
local stands = folder("Stands")
local crowd = folder("Crowd")

local SHIRTS = {
	CORAL,
	YELLOW,
	TEAL,
	Color3.fromRGB(39, 98, 222),
	Color3.fromRGB(240, 120, 180),
	Color3.fromRGB(120, 205, 80),
	Color3.fromRGB(255, 150, 50),
	Color3.fromRGB(150, 100, 220),
	WHITE,
	RED,
}
local PANTS = {
	Color3.fromRGB(40, 50, 90),
	Color3.fromRGB(30, 30, 35),
	Color3.fromRGB(190, 170, 120),
	Color3.fromRGB(110, 110, 120),
	Color3.fromRGB(70, 110, 170),
}
local SKIN = {
	Color3.fromRGB(255, 204, 153),
	Color3.fromRGB(234, 184, 146),
	Color3.fromRGB(204, 142, 105),
	Color3.fromRGB(160, 95, 60),
	Color3.fromRGB(124, 72, 45),
	Color3.fromRGB(245, 205, 48),
}
local SIGNS = {
	"YOU'RE THE BEST!",
	"GO GO GO!",
	"#1",
	"TURBO TIDES!",
	"WOOHOO!",
	"VROOM!",
	"CHAMPION!",
	"SO FAST!",
	"LET'S GO!",
	"WINNER!",
	"BEACH SPEED!",
	"HONK HONK!",
}
local SIGN_COLORS = { YELLOW, WHITE, Color3.fromRGB(255, 170, 200), Color3.fromRGB(150, 230, 235) }

local fanCount = 0
local function fan(pos, facing)
	fanCount += 1
	local root = CFrame.lookAt(pos, pos + facing)
	local m = Instance.new("Model")
	m.Name = "Fan"
	m:SetAttribute("Phase", rng:NextNumber(0, 2 * math.pi))
	local skin = pick(SKIN)
	part(m, "Body", Vector3.new(1.9, 2, 1), root, pick(SHIRTS), DECOR)
	part(m, "Legs", Vector3.new(1.8, 1.4, 0.95), root * CFrame.new(0, -1.7, 0), pick(PANTS), DECOR)
	local head = part(m, "Head", Vector3.new(1.2, 1.2, 1.2), root * CFrame.new(0, 1.62, 0), skin, DECOR)
	local face = Instance.new("Decal")
	face.Texture = "rbxasset://textures/face.png"
	face.Face = Enum.NormalId.Front
	face.Parent = head
	local holdsSign = rng:NextNumber() < 0.18
	local raise = if holdsSign then 2.75 else 0.12
	for _, side in ipairs({ -1, 1 }) do
		local cf = root * CFrame.new(side * 1.25, 1.0, 0) * CFrame.Angles(0, 0, side * raise) * CFrame.new(0, -0.85, 0)
		part(m, if side < 0 then "ArmL" else "ArmR", Vector3.new(0.6, 1.7, 0.6), cf, skin, DECOR)
	end
	if rng:NextNumber() < 0.3 then
		local capColor = pick(SHIRTS)
		part(m, "Cap", Vector3.new(1.3, 0.4, 1.3), root * CFrame.new(0, 2.38, 0), capColor, DECOR)
		part(m, "Brim", Vector3.new(1.3, 0.15, 0.7), root * CFrame.new(0, 2.25, -0.95), capColor, DECOR)
	end
	if holdsSign then
		m:SetAttribute("Sign", true)
		local board = part(m, "Sign", Vector3.new(4.4, 2.3, 0.2), root * CFrame.new(0, 3.75, -0.45), pick(SIGN_COLORS), DECOR)
		words(board, Enum.NormalId.Front, pick(SIGNS), if rng:NextNumber() < 0.5 then CORAL else NAVY, 25)
	end
	m.Parent = crowd
end

-- rows step up and away from the track; dir is +1 when the track lies toward +X of the stand
local function stand(name, rows, frontX, dir, z0, z1)
	for r = 0, rows - 1 do
		local x = frontX - dir * (2 + 4 * r)
		local h = 1.2 + 1.4 * r
		part(stands, name .. "Row", Vector3.new(4, h, z1 - z0), CFrame.new(x, h / 2, (z0 + z1) / 2), if r % 2 == 0 then STAND else STAND2)
		for z = z0 + 3, z1 - 3, 5 do
			fan(Vector3.new(x + rng:NextNumber(-0.4, 0.4), h + 2.4, z + rng:NextNumber(-0.6, 0.6)), Vector3.new(dir, 0, 0))
		end
	end
end
stand("West", 5, -141, 1, -118, 58) -- outside the straight, facing the track
stand("East", 3, -79, -1, -105, 33) -- in the infield, facing the track

-- a roof, back wall and a big sign over the main stand
part(stands, "BackWall", Vector3.new(2, 20, 176), CFrame.new(-162, 10, -30), STAND2)
for i = 0, 15 do
	part(stands, "Roof", Vector3.new(24, 0.8, 11), CFrame.new(-151, 19.6, -118 + 11 * (i + 0.5)), if i % 2 == 0 then CORAL else WHITE)
end
for _, z in ipairs({ -117, -73, -30, 13, 57 }) do
	part(stands, "Post", Vector3.new(1, 19.2, 1), CFrame.new(-140.5, 9.6, z), WHITE)
end
local roofSign = part(stands, "RoofSign", Vector3.new(120, 3.2, 0.4), CFrame.lookAt(Vector3.new(-139.6, 17.6, -30), Vector3.new(-138.6, 17.6, -30)), NAVY)
words(roofSign, Enum.NormalId.Front, "WELCOME TO TURBO TIDES!", YELLOW, 20)

-- red and white barriers between the track and the stands
local function barrier(x, z0, z1)
	for i = 0, math.floor((z1 - z0) / 8) - 1 do
		part(stands, "Barrier", Vector3.new(1.4, 3.2, 8), CFrame.new(x, 1.6, z0 + 8 * i + 4), if i % 2 == 0 then RED else WHITE)
	end
end
barrier(-138.5, -118, 58)
barrier(-81.5, -105, 33)

-- ───────────── confetti cannons ─────────────
local cannons = folder("Cannons")
local CONFETTI = { CORAL, YELLOW, TEAL, Color3.fromRGB(240, 120, 180), Color3.fromRGB(120, 205, 80), WHITE }
local function cannon(pos, aim)
	aim = aim.Unit
	local side = aim:Cross(Vector3.zAxis)
	if side.Magnitude < 0.1 then
		side = aim:Cross(Vector3.xAxis)
	end
	local cf = CFrame.fromMatrix(pos, side.Unit, aim) -- the cannon's top points along aim
	local c = part(cannons, "Cannon", Vector3.new(1.4, 2.4, 1.4), cf, NAVY, { CanCollide = false, CanQuery = false })
	part(cannons, "Rim", Vector3.new(1.7, 0.4, 1.7), cf * CFrame.new(0, 1.2, 0), YELLOW, DECOR)
	for _, color in ipairs(CONFETTI) do
		local e = Instance.new("ParticleEmitter")
		e.Name = "Confetti"
		e.Texture = "rbxasset://textures/particles/SquareParticle.png"
		e.Color = ColorSequence.new(color)
		e.Size = NumberSequence.new(0.45)
		e.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.85, 0),
			NumberSequenceKeypoint.new(1, 1),
		})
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
cannon(Vector3.new(-136, 2, 5), Vector3.new(0.6, 1, -0.3)) -- at the arch's feet
cannon(Vector3.new(-84, 2, 5), Vector3.new(-0.6, 1, -0.3))
cannon(Vector3.new(-140, 2.6, -45), Vector3.new(0.5, 1, 0.1)) -- in front of the stands
cannon(Vector3.new(-80, 2.6, -45), Vector3.new(-0.5, 1, 0.1))
cannon(Vector3.new(-140.5, 19, -70), Vector3.new(0.8, 0.45, 0)) -- on the roof, raining down
cannon(Vector3.new(-140.5, 19, 5), Vector3.new(0.8, 0.45, 0))

-- ───────────── fireworks, in the sky behind each stand ─────────────
local fireworks = folder("Fireworks")
for _, p in
	ipairs({
		Vector3.new(-180, 46, -65),
		Vector3.new(-186, 56, -20),
		Vector3.new(-180, 48, 25),
		Vector3.new(-48, 50, -75),
		Vector3.new(-42, 60, -30),
		Vector3.new(-50, 48, 15),
	})
do
	local spot = part(fireworks, "Spot", Vector3.new(1, 1, 1), CFrame.new(p), WHITE, {
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
	})
	local e = Instance.new("ParticleEmitter")
	e.Name = "Burst"
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.LightEmission = 1
	e.LightInfluence = 0
	e.Brightness = 8
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 4), NumberSequenceKeypoint.new(1, 0.6) })
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.7, 0.15),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Lifetime = NumberRange.new(1.3, 2.1)
	e.Speed = NumberRange.new(40, 60)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Drag = 1.5
	e.Acceleration = Vector3.new(0, -12, 0)
	e.Rate = 0
	e.Parent = spot
end

-- ───────────── celebration sounds, at the finish line ─────────────
local soundSpot = part(race, "SoundSpot", Vector3.new(1, 1, 1), CFrame.new(-110, 10, -20), WHITE, {
	Transparency = 1,
	CanCollide = false,
	CanQuery = false,
	CanTouch = false,
})
local function sound(name, id, volume)
	local s = Instance.new("Sound")
	s.Name = name
	s.SoundId = id
	s.Volume = volume
	s:SetAttribute("BaseVolume", volume)
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance = 70
	s.RollOffMaxDistance = 900
	s.Parent = soundSpot
end
sound("Cheer", RaceConfig.Sounds.cheer, 1.6)
sound("Fireworks", RaceConfig.Sounds.fireworks, 1)

-- ───────────── the RACE pad ─────────────
local pad = folder("RacePad")
local c, d = oval.pad.center, oval.pad.radius * 2
local flat = CFrame.Angles(0, 0, math.rad(90)) -- stands a cylinder on its end
part(pad, "Ring", Vector3.new(0.3, d + 2, d + 2), CFrame.new(c.X, 0.2, c.Z) * flat, WHITE, {
	Shape = Enum.PartType.Cylinder,
	Material = Enum.Material.Neon,
	CanCollide = false,
	CanQuery = false,
})
part(pad, "Disc", Vector3.new(0.35, d, d), CFrame.new(c.X, 0.25, c.Z) * flat, YELLOW, {
	Shape = Enum.PartType.Cylinder,
	Material = Enum.Material.Neon,
	Transparency = 0.25,
	CanCollide = false,
	CanQuery = false,
})
local labelPost = part(pad, "Label", Vector3.new(1, 1, 1), CFrame.new(c.X, 10, c.Z), WHITE, {
	Transparency = 1,
	CanCollide = false,
	CanQuery = false,
	CanTouch = false,
})
local bb = Instance.new("BillboardGui")
bb.Size = UDim2.fromScale(18, 7)
bb.LightInfluence = 0
bb.MaxDistance = 500
local title = Instance.new("TextLabel")
title.BackgroundTransparency = 1
title.Size = UDim2.fromScale(1, 0.62)
title.Font = Enum.Font.GothamBlack
title.TextScaled = true
title.TextColor3 = YELLOW
title.TextStrokeTransparency = 0.2
title.Text = "RACE"
title.Parent = bb
local hint = title:Clone()
hint.Position = UDim2.fromScale(0, 0.62)
hint.Size = UDim2.fromScale(1, 0.38)
hint.Font = Enum.Font.GothamBold
hint.TextColor3 = WHITE
hint.Text = "drive in here to start"
hint.Parent = bb
bb.Parent = labelPost

race.Parent = workspace
return ("built the race area: %d fans, streaming %s"):format(fanCount, tostring(workspace.StreamingEnabled))
