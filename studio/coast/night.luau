-- Coral Coast after dark: torches along the beach, strings of bulbs on the pier and across the streets of
-- the town, lit windows and signs, paper lanterns and fireflies in the jungle, the lighthouse's beam,
-- glowing edge markers all round the road, lights on the jump, the arch and the grandstand, lanterns on
-- the sea, and a bonfire. Every one is a part tagged TT_Lamp; Sky switches them on each player's device.
-- Run it after road, town, props and race_area: it lights some of what they built.
local CollectionService = game:GetService("CollectionService")
local night = container("NightLights")
local rng = Random.new(4242)
local W2 = W / 2

-- make a part a lamp. on / off: its colors (off nil: the color it has now)
local function lamp(p, on, off, flags)
	p:SetAttribute("On", on)
	p:SetAttribute("Off", off or p.Color)
	for k, v in pairs(flags or {}) do
		p:SetAttribute(k, v)
	end
	if p:GetAttribute("Glows") == nil then
		p:SetAttribute("Glows", true)
	end
	CollectionService:AddTag(p, "TT_Lamp")
	return p
end
local function pointLight(p, color, range, brightness)
	local l = Instance.new("PointLight")
	l.Color, l.Range, l.Brightness, l.Shadows, l.Enabled = color, range, brightness, false, false
	l.Parent = p
	return l
end
local BULB = { Shape = Enum.PartType.Ball, CanCollide = false, CanTouch = false, CanQuery = false, CastShadow = false }
local DULL = rgb(206, 198, 180) -- a bulb that is off
-- (bright neon washes out to white: these look like their names once lit)
local WARM, AMBER = rgb(255, 150, 44), rgb(255, 104, 20)
local counts = { lights = 0, bulbs = 0 }
local function bulb(at, size, on, flags)
	counts.bulbs += 1
	return lamp(part(night, "Bulb", Vector3.one * size, CFrame.new(at), DULL, BULB), on, DULL, flags)
end
local FIRE = "rbxasset://textures/particles/fire_main.dds"
local images = require(game:GetService("ReplicatedStorage").TurboTides.UiImages:Clone())
local GLOW = images.SoftGlow.id
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local function flames(p, size)
	local e = Instance.new("ParticleEmitter")
	e.Texture = FIRE
	e.Color = ColorSequence.new(rgb(255, 214, 110), rgb(255, 92, 30))
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size), NumberSequenceKeypoint.new(1, size * 0.2) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(0.7, 0.4), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new(0.45, 0.8)
	e.Rate = 16
	e.Speed = NumberRange.new(size * 1.6, size * 2.6)
	e.SpreadAngle = Vector2.new(10, 10)
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-60, 60)
	e.LightEmission = 0.8
	e.LightInfluence = 0
	e.Brightness = 2.5
	e.Enabled = false
	e.Parent = p
	return e
end

-- ───────────── torches ─────────────
local function torch(at, lit)
	local y = ground(at.X, at.Z)
	local base = Vector3.new(at.X, y - 0.6, at.Z)
	post(night, "TorchPole", base, 9, 0.7, C.woodDark, { Material = Enum.Material.Wood, CanCollide = false, CanQuery = false })
	post(night, "TorchCup", base + Vector3.new(0, 8.6, 0), 1.3, 1.6, rgb(120, 78, 44), { Material = Enum.Material.Wood, CanCollide = false, CanQuery = false })
	local flame = bulb(base + Vector3.new(0, 10.4, 0), 1.15, AMBER)
	flames(flame, 2.1)
	if lit then
		counts.lights += 1
		pointLight(flame, rgb(255, 168, 84), 44, 1.7)
	end
end
-- along both sides of a stretch of road, left and right taking turns with the light
local function torches(from, to, every, offset, sides)
	local n = 0
	for i = from, to, every do
		n += 1
		for _, side in ipairs(sides) do
			torch(pos(Road, i) + right(Road, i) * side * offset, (n % 2 == 0) == (side > 0))
		end
	end
end
torches(58, 112, 12, 37, { -1, 1 }) -- the far half of the straight
torches(4, 52, 12, 40, { 1 }) -- behind the beachgoers' barrier
torches(sectionStart("headland") + 2, sectionStart("tunnel") - 3, 10, 34, { -1 })
torches(sectionStart("dune") + 4, sectionStart("dune") + 16, 12, 34, { -1, 1 })
torches(sectionStart("dune") + 38, N - 24, 13, 35, { -1, 1 })
-- round the paddock, where players arrive and gather on the start pads (RaceConfig's plaza)
for i, q in ipairs({ { -60, -26 }, { -60, 26 }, { -26, -47 }, { -26, 47 }, { 27, -21 }, { 27, 21 } }) do
	torch(pos(Road, 1) + Vector3.new(65 + q[1], 0, -160 + q[2]), i % 2 == 1 or i > 4)
end

-- ───────────── strings of bulbs ─────────────
local function string_(a, b, sag, gap, colors, size)
	local long = (b - a).Magnitude
	local n = math.max(2, math.floor(long / gap))
	local last = a
	for k = 1, n do
		local t = k / n
		local q = a:Lerp(b, t) - Vector3.new(0, sag * 4 * t * (1 - t), 0)
		beam(night, "Cord", last, q, 0.12, 0.12, rgb(40, 40, 48), FLAT)
		if k < n then
			bulb(q - Vector3.new(0, 0.35, 0), size or 0.8, colors[(k - 1) % #colors + 1])
		end
		last = q
	end
end
-- the pier: a pole with a lantern every 48 studs, bulbs swinging between them
do
	local A, B = sectionStart("pier") + 3, sectionStart("headland") - 2
	local before = {}
	local n = 0
	for i = A, B, 8 do
		n += 1
		for _, side in ipairs({ -1, 1 }) do
			local q = pos(Road, i) + right(Road, i) * side * 33
			local top = q + Vector3.new(0, 13.5, 0)
			post(night, "LampPole", q + Vector3.new(0, 3, 0), 11, 0.6, C.woodLight, { Material = Enum.Material.Wood, CanCollide = false, CanQuery = false })
			local lantern = bulb(top + Vector3.new(0, 0.7, 0), 1.9, WARM)
			if (n % 2 == 0) == (side > 0) then
				counts.lights += 1
				pointLight(lantern, rgb(255, 196, 120), 50, 1.5)
			end
			if before[side] then
				string_(before[side], top, 3.4, 7.5, { WARM, rgb(255, 176, 84) }, 0.75)
			end
			before[side] = top
		end
	end
end

-- ───────────── the town ─────────────
local town = Coast:FindFirstChild("Town")
local tA = sectionStart("town")
local PARTY = { rgb(255, 176, 20), rgb(255, 62, 46), rgb(0, 176, 200), rgb(255, 60, 150), rgb(60, 200, 60) }
if town then
	for _, shop in ipairs(town:GetChildren()) do
		if shop:IsA("Model") and shop:FindFirstChild("Sign") then
			for _, p in ipairs(shop:GetChildren()) do
				if p.Name == "Glass" then
					lamp(p, rgb(255, 162, 62), rgb(150, 206, 226))
				elseif p.Name == "Sign" then
					lamp(p, p.Color, p.Color, { Glows = false })
				end
			end
			-- light spilling from the shop window onto the plaza
			local sign = shop.Sign
			local spill = part(night, "Spill", Vector3.one, sign.CFrame * CFrame.new(0, -9, -8), C.white, { Transparency = 1, CanCollide = false, CanTouch = false, CanQuery = false, CastShadow = false })
			lamp(spill, C.white, C.white, { Glows = false })
			counts.lights += 1
			pointLight(spill, rgb(255, 196, 118), 40, 1.5)
		end
	end
end
for _, t in ipairs({ 10, 26, 46, 63, 81, 99, 117 }) do
	local i = tA + t
	local ends = {}
	for _, side in ipairs({ -1, 1 }) do
		local q = pos(Road, i) + right(Road, i) * side * (W2 + 9)
		local base = Vector3.new(q.X, ground(q.X, q.Z) - 0.5, q.Z)
		post(night, "StreetPole", base, 19, 0.9, C.white, { CanCollide = false, CanQuery = false })
		ends[side] = Vector3.new(base.X, pos(Road, i).Y + 18.4, base.Z)
		bulb(ends[side] + Vector3.new(0, 0.9, 0), 1.7, WARM)
	end
	string_(ends[-1], ends[1], 3.2, 5.6, PARTY, 1.05)
	counts.lights += 1
	pointLight(bulb(ends[-1]:Lerp(ends[1], 0.5) - Vector3.new(0, 3.9, 0), 1.4, PARTY[1]), rgb(255, 206, 140), 46, 1.2)
end

-- ───────────── the jungle ridge: paper lanterns and fireflies ─────────────
do
	local n = 0
	local from, to = sectionStart("ridge") + 8, tA - 8
	for i = from, to, 13 do
		n += 1
		local side = if n % 2 == 0 then 1 else -1
		local q = pos(Road, i) + right(Road, i) * side * (W2 + 9)
		local y = ground(q.X, q.Z)
		post(night, "LanternPole", Vector3.new(q.X, y - 0.6, q.Z), 12, 0.6, C.woodDark, { Material = Enum.Material.Wood, CanCollide = false, CanQuery = false })
		local inward = -right(Road, i) * side
		local tip = Vector3.new(q.X, y + 11, q.Z) + inward * 4
		beam(night, "LanternArm", Vector3.new(q.X, y + 11, q.Z), tip, 0.4, 0.4, C.woodDark, { Material = Enum.Material.Wood, CanCollide = false, CanQuery = false })
		local color = ({ PARTY[2], PARTY[1], PARTY[3], PARTY[4] })[(n - 1) % 4 + 1]
		local l = part(night, "PaperLantern", Vector3.new(2.6, 3, 2.6), CFrame.new(tip - Vector3.new(0, 2, 0)), color:Lerp(C.white, 0.4), BULB)
		l.Shape = Enum.PartType.Ball
		l.Size = Vector3.one * 2.8
		lamp(l, color, color:Lerp(C.white, 0.45))
		counts.lights += 1
		pointLight(l, color:Lerp(rgb(255, 214, 150), 0.45), 44, 1.7)
	end
	for i = from, to, 22 do
		for _, side in ipairs({ -1, 1 }) do
			local q = pos(Road, i) + right(Road, i) * side * (W2 + 34)
			local box = part(night, "Fireflies", Vector3.new(44, 12, 60), CFrame.lookAt(Vector3.new(q.X, ground(q.X, q.Z) + 8, q.Z), Vector3.new(q.X, ground(q.X, q.Z) + 8, q.Z) + dir(Road, i)), C.white, { Transparency = 1, CanCollide = false, CanTouch = false, CanQuery = false, CastShadow = false })
			local e = Instance.new("ParticleEmitter")
			e.Texture = GLOW
			e.Color = ColorSequence.new(rgb(206, 255, 120))
			e.Size = NumberSequence.new(1.3)
			e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.1), NumberSequenceKeypoint.new(0.45, 0.7), NumberSequenceKeypoint.new(0.7, 0.1), NumberSequenceKeypoint.new(1, 1) })
			e.Lifetime = NumberRange.new(3, 6)
			e.Rate = 7
			e.Speed = NumberRange.new(0.6, 2.4)
			e.SpreadAngle = Vector2.new(180, 180)
			e.LightEmission, e.LightInfluence, e.Brightness = 1, 0, 4
			e.Enabled = false
			e.Parent = box
			lamp(box, C.white, C.white, { NightOnly = true, Glows = false })
		end
	end
end

-- ───────────── the lighthouse: two beams sweeping round ─────────────
local scenery = Coast:FindFirstChild("Scenery")
local old = scenery and scenery:FindFirstChild("LighthouseLamp")
if old then
	local c = part(night, "Beacon", Vector3.new(2, 2, 2), CFrame.new(old.Position), WARM, { Transparency = 1, CanCollide = false, CanTouch = false, CanQuery = false, CastShadow = false })
	c:SetAttribute("Turns", 0.55) -- radians a second (Sky's client script turns it)
	for _, way in ipairs({ -1, 1 }) do
		local a, b = Instance.new("Attachment"), Instance.new("Attachment")
		a.Position, b.Position = Vector3.new(0, 0, way * 2), Vector3.new(0, -26, way * 520)
		a.Parent, b.Parent = c, c
		local ray = Instance.new("Beam")
		ray.Attachment0, ray.Attachment1 = a, b
		ray.Texture, ray.TextureMode, ray.TextureLength = images.SoftBeam.id, Enum.TextureMode.Stretch, 1
		ray.Width0, ray.Width1 = 7, 120
		ray.FaceCamera = true
		ray.Color = ColorSequence.new(rgb(255, 240, 196))
		ray.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(0.35, 0.68), NumberSequenceKeypoint.new(1, 1) })
		ray.LightEmission, ray.LightInfluence, ray.Brightness = 1, 0, 1.6
		ray.Segments = 1
		ray.Enabled = false
		ray.Parent = c
	end
	lamp(c, WARM, WARM, { Glows = false })
	lamp(old, rgb(255, 240, 190), rgb(255, 236, 170), { Glows = false })
end

-- ───────────── edge markers: small lights set in both edge lines, red on the outside of bends ─────────────
for i = 1, N, 5 do
	local bend = radius(Road, i)
	local left = dir(Road, i - 3):Cross(dir(Road, i + 3)).Y > 0 -- turning left
	for _, side in ipairs({ -1, 1 }) do
		local q = pos(Road, i) + right(Road, i) * side * (W2 - 0.7) + Vector3.new(0, 0.2, 0)
		local outside = bend < 210 and ((left and side > 0) or (not left and side < 0))
		local on = if outside then rgb(255, 40, 30) else rgb(110, 200, 255)
		local m = part(night, "Marker", Vector3.new(0.7, 0.3, 2.2), CFrame.lookAt(q, q + dir(Road, i)), on, { CanCollide = false, CanTouch = false, CanQuery = false, CastShadow = false, Transparency = 1 })
		lamp(m, on, on, { NightOnly = true, Hidden = true })
	end
end

-- ───────────── the jump, the arch and the grandstand ─────────────
local ramp = Coast:FindFirstChild("DuneJump")
if ramp then
	for _, p in ipairs(ramp:GetChildren()) do
		if p.Name == "Edge" then
			lamp(p, rgb(255, 140, 10), rgb(236, 178, 34))
		end
	end
end
local race = workspace:FindFirstChild("Race")
local function inRace(f)
	local ok, e = pcall(f)
	if not ok then
		warn("night: " .. tostring(e))
	end
end
inRace(function()
	for _, p in ipairs(race.FinishArch:GetChildren()) do
		if p.Name == "Band" then
			lamp(p, rgb(255, 62, 46), C.coral)
		elseif p.Name == "Banner" then
			lamp(p, p.Color, p.Color, { Glows = false })
		end
	end
	lamp(race.Stands.RoofSign, race.Stands.RoofSign.Color, race.Stands.RoofSign.Color, { Glows = false })
	-- a bright line along the front of the roof, and light on the crowd
	local line, along0 = pos(Road, 1), dir(Road, 1)
	local F = CFrame.lookAt(Vector3.new(line.X, ground(line.X, line.Z - 60), line.Z), Vector3.new(line.X, ground(line.X, line.Z - 60), line.Z) + along0)
	local front, Z0, Z1 = W2 + 12, 62, -228
	for k = 0, 9 do
		local z = Z0 + (Z1 - Z0) * (k + 0.5) / 10
		local s = part(night, "RoofLine", Vector3.new(0.5, 0.5, math.abs(Z1 - Z0) / 10 - 0.4), F * CFrame.new(-(front - 4.2), 20.4, z), C.white, FLAT)
		lamp(s, if k % 2 == 0 then PARTY[3] else PARTY[4], C.white)
		if k % 2 == 1 then
			local flood = part(night, "Flood", Vector3.new(1.6, 1.2, 1.2), F * CFrame.new(-(front - 3), 19.2, z) * CFrame.Angles(0, math.rad(90), 0) * CFrame.Angles(math.rad(-52), 0, 0), rgb(60, 64, 74), FLAT)
			lamp(flood, rgb(255, 250, 232), rgb(60, 64, 74))
			local spot = Instance.new("SpotLight")
			spot.Face, spot.Angle, spot.Range, spot.Brightness, spot.Color, spot.Shadows, spot.Enabled = Enum.NormalId.Front, 110, 58, 2, rgb(255, 238, 206), false, false
			spot.Parent = flood
			counts.lights += 1
		end
	end
	-- party lights from the roof of the stand, over the road, to poles on the beach; and light on the line
	for _, z in ipairs({ 50, 18, -62, -124, -186 }) do
		local a = (F * CFrame.new(-(front - 4.4), 20.6, z)).Position
		local q = (F * CFrame.new(W2 + 11, 0, z)).Position
		local foot = Vector3.new(q.X, ground(q.X, q.Z) - 0.5, q.Z)
		post(night, "StreetPole", foot, 22, 0.9, C.white, { CanCollide = false, CanQuery = false })
		local b = foot + Vector3.new(0, 21.4, 0)
		bulb(b + Vector3.new(0, 0.9, 0), 1.7, WARM)
		string_(a, b, 3.6, 5.6, PARTY, 1.05)
		counts.lights += 1
		pointLight(bulb(a:Lerp(b, 0.5) - Vector3.new(0, 4.2, 0), 1.4, PARTY[1]), rgb(255, 206, 150), 50, 1.3)
	end
	for _, way in ipairs({ -1, 1 }) do
		local flood = part(night, "LineLight", Vector3.new(30, 0.6, 0.6), F * CFrame.new(0, 19, way * 1.4) * CFrame.Angles(0, if way > 0 then math.pi else 0, 0) * CFrame.Angles(math.rad(-50), 0, 0), rgb(60, 64, 74), FLAT)
		lamp(flood, rgb(255, 236, 200), rgb(60, 64, 74))
		local spot = Instance.new("SpotLight")
		spot.Face, spot.Angle, spot.Range, spot.Brightness, spot.Color, spot.Shadows, spot.Enabled = Enum.NormalId.Front, 100, 58, 2.2, rgb(255, 240, 214), false, false
		spot.Parent = flood
		counts.lights += 1
	end
	-- cameras flashing in the stands
	for k = 0, 2 do
		local box = part(night, "Flashes", Vector3.new(16, 8, 90), F * CFrame.new(-(front + 9), 8, Z0 + (Z1 - Z0) * (k + 0.5) / 3), C.white, { Transparency = 1, CanCollide = false, CanTouch = false, CanQuery = false, CastShadow = false })
		local e = Instance.new("ParticleEmitter")
		e.Texture = SPARK
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.3, 1.5), NumberSequenceKeypoint.new(1, 0) })
		e.Lifetime = NumberRange.new(0.14, 0.26)
		e.Rate = 7
		e.Speed = NumberRange.new(0)
		e.LightEmission, e.LightInfluence, e.Brightness = 1, 0, 6
		e.Enabled = false
		e.Parent = box
		lamp(box, C.white, C.white, { NightOnly = true, Glows = false })
	end
end)

-- ───────────── the sand shortcut: a small light on every other flag pole ─────────────
local flags = scenery and scenery:FindFirstChild("ShortcutFlags")
if flags then
	local n = 0
	for _, p in ipairs(flags:GetChildren()) do
		if p.Name == "Pole" then
			n += 1
			local top = p.Position + Vector3.new(0, 4, 0)
			local b = bulb(top, 1.3, if n % 4 < 2 then PARTY[3] else PARTY[2])
			if n % 8 == 3 then
				counts.lights += 1
				pointLight(b, rgb(170, 240, 240), 46, 1.3)
			end
		elseif p.Name == "Banner" then
			lamp(p, p.Color, p.Color, { Glows = false })
		end
	end
end

-- ───────────── lanterns on the sea, and a bonfire on the beach ─────────────
local afloat = 0
for _ = 1, 400 do
	local x, z = fromMap(rng:NextNumber(300, 1500), rng:NextNumber(880, 1040))
	local floor = ground(x, z)
	if floor < -2 and afloat < 46 then
		afloat += 1
		local base = part(night, "SeaLantern", Vector3.new(3, 0.5, 3), CFrame.new(x, 0.5, z) * CFrame.Angles(0, rng:NextNumber(0, 3), 0), rgb(196, 120, 92), FLAT)
		local l = part(night, "SeaLight", Vector3.new(1.7, 2.2, 1.7), base.CFrame * CFrame.new(0, 1.3, 0), rgb(250, 232, 206), FLAT)
		lamp(l, (if afloat % 3 == 0 then rgb(255, 84, 50) elseif afloat % 3 == 1 then rgb(255, 150, 40) else rgb(255, 180, 70)), rgb(250, 232, 206))
	end
end
do
	local at = Vector3.new(30, 0, 548)
	local y = ground(at.X, at.Z)
	for k = 0, 5 do
		local a = k * 1.05
		local foot = Vector3.new(at.X + math.cos(a) * 2.4, y, at.Z + math.sin(a) * 2.4)
		beam(night, "Log", foot, Vector3.new(at.X, y + 3.6, at.Z), 0.8, 0.8, C.woodDark, { Material = Enum.Material.Wood, CanCollide = false, CanQuery = false })
	end
	local fire = bulb(Vector3.new(at.X, y + 1.6, at.Z), 1.8, AMBER)
	flames(fire, 5)
	counts.lights += 1
	pointLight(fire, rgb(255, 150, 70), 60, 3)
end

place()
return ("night: %d lights, %d bulbs, %d pieces, %d lamps"):format(counts.lights, counts.bulbs, #night:GetDescendants(), #CollectionService:GetTagged("TT_Lamp"))
