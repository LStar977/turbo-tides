-- Coral Coast's garage: a round wooden deck at the water's edge with a turntable on it, where the menu shows
-- your vehicle (MenuClient puts a copy there on your own device). The camera looks out to sea, toward where
-- the sun sets and the moon rises. Palms, surfboards and a hut stand round it, and bulbs and torches
-- light it after dark. Run it after props: it clears a little scenery out of the way.
local CollectionService = game:GetService("CollectionService")
local T = game:GetService("ServerStorage").PropTemplates
local garage = container("Garage")
garage.ModelStreamingMode = Enum.ModelStreamingMode.Persistent -- the menu needs it wherever you are
local X, Z, TOP, R = -640, 622, 5.2, 21
local centre = Vector3.new(X, TOP, Z)
-- the camera's side, and the way it looks: between south and the sunset
local LOOK = Vector3.new(0.6, 0, 0.8).Unit
local SIDE = Vector3.new(-LOOK.Z, 0, LOOK.X) -- to the right, seen from the camera

-- room for it
local scenery = Coast:FindFirstChild("Scenery")
if scenery then
	for _, p in ipairs(scenery:GetDescendants()) do
		if p:IsA("BasePart") and Vector2.new(p.Position.X - X, p.Position.Z - Z).Magnitude < R + 13 then
			p:Destroy()
		end
	end
end
local function lamp(p, on, off, flags)
	p:SetAttribute("On", on)
	p:SetAttribute("Off", off or p.Color)
	p:SetAttribute("Glows", true)
	for k, v in pairs(flags or {}) do
		p:SetAttribute(k, v)
	end
	CollectionService:AddTag(p, "TT_Lamp")
	return p
end
local flat = CFrame.Angles(0, 0, math.rad(90))
local function disc(name, y, radius, thick, color, props)
	local q = { Shape = Enum.PartType.Cylinder }
	for k, v in pairs(props or {}) do
		q[k] = v
	end
	return part(garage, name, Vector3.new(thick, radius * 2, radius * 2), CFrame.new(X, y - thick / 2, Z) * flat, color, q)
end

-- ───────────── the deck: planks inside a round rim, on posts ─────────────
for k = -10, 10 do
	local off = k * 2
	local half = math.sqrt(math.max(0, (R - 0.6) ^ 2 - off ^ 2))
	if half > 1 then
		local c = centre + SIDE * off
		part(garage, "Plank", Vector3.new(1.92, 0.8, half * 2), CFrame.lookAt(c, c + LOOK) * CFrame.new(0, -0.4, 0), if k % 2 == 0 then C.wood else C.woodLight, { Material = Enum.Material.WoodPlanks })
	end
end
disc("Underside", TOP - 0.75, R - 0.5, 0.5, C.woodDark, { Material = Enum.Material.Wood })
for k = 0, 35 do
	local a0, a1 = math.rad(k * 10), math.rad((k + 1) * 10)
	local p0 = centre + Vector3.new(math.cos(a0) * R, -0.3, math.sin(a0) * R)
	local p1 = centre + Vector3.new(math.cos(a1) * R, -0.3, math.sin(a1) * R)
	beam(garage, "Rim", p0, p1 + (p1 - p0).Unit * 0.2, 1.1, 1.3, C.woodDark, { Material = Enum.Material.Wood })
	if k % 3 == 0 then
		local floor = math.min(ground(p0.X, p0.Z), TOP - 2)
		post(garage, "Post", Vector3.new(p0.X, floor - 2, p0.Z), TOP + 0.6 - (floor - 2), 1.7, C.wood, { Material = Enum.Material.Wood })
	end
end
-- steps down to the beach on the land side
for k = 1, 5 do
	local c = centre - LOOK * (R + k * 1.5) - Vector3.new(0, k * 0.85 - 0.35, 0)
	part(garage, "Step", Vector3.new(11, 0.6, 1.7), CFrame.lookAt(c, c + LOOK), C.woodLight, { Material = Enum.Material.WoodPlanks })
end

-- ───────────── the turntable ─────────────
disc("Base", TOP + 0.45, 12.6, 0.5, C.white, {})
lamp(disc("Ring", TOP + 0.52, 12.1, 0.5, C.teal, {}), rgb(0, 190, 214), C.teal)
disc("Table", TOP + 0.7, 11.2, 0.6, rgb(52, 60, 80), {})
for k = 0, 11 do
	local a = math.rad(k * 30)
	local c = Vector3.new(X + math.cos(a) * 10.3, TOP + 0.72, Z + math.sin(a) * 10.3)
	part(garage, "Tick", Vector3.new(0.5, 0.08, 1.3), CFrame.lookAt(c, Vector3.new(X, c.Y, Z)), C.yellow, FLAT)
end
local spot = part(garage, "CarSpot", Vector3.new(1, 1, 1), CFrame.lookAt(centre + Vector3.new(0, 0.7, 0), centre + Vector3.new(0, 0.7, 0) - LOOK), C.white, { Transparency = 1, CanCollide = false, CanTouch = false, CanQuery = false, CastShadow = false })
spot:SetAttribute("Look", LOOK)

-- ───────────── around it ─────────────
local function put(name, at, yaw, scale)
	local t = T:FindFirstChild(name)
	if not t then
		return
	end
	local p = t:Clone()
	p.Size *= scale or 1
	if p:GetAttribute("UpAlongZ") then
		p.PivotOffset = CFrame.fromMatrix(Vector3.new(0, 0, p.Size.Z / 2), Vector3.xAxis, -Vector3.zAxis, Vector3.yAxis)
	else
		p.PivotOffset = CFrame.new(0, -p.Size.Y / 2, 0)
	end
	p.CanQuery = false
	p:PivotTo(CFrame.new(at) * CFrame.Angles(0, yaw, 0))
	p.Parent = garage
	return p
end
local function beside(right_, ahead, y)
	local p = centre + SIDE * right_ + LOOK * ahead
	return Vector3.new(p.X, y or math.max(ground(p.X, p.Z), -1) - 0.3, p.Z)
end
local facing = math.atan2(LOOK.X, LOOK.Z) -- a prop's front (-Z) turned to the camera
put("PalmTall", beside(-33, 13), 0.6, 1.3)
put("PalmTall", beside(33, 15), 2.4, 1.2)
put("PalmShort", beside(38, 0), 1.2, 1)
put("Bush", beside(-24, -7), facing + 0.4, 1.3)
put("Bush", beside(27, -5), facing - 0.5, 1.2)
put("SurfRack", beside(-15.5, 8.5, TOP), facing + 0.75, 0.9)
put("UmbrellaTeal", beside(15.5, 9, TOP - 0.2), 0.4, 1.05)

-- torches at the four corners, bulbs strung between tall poles behind the turntable
local function pole(right_, ahead, height)
	local foot = beside(right_, ahead, TOP)
	post(garage, "BulbPole", foot, height, 0.8, C.white, { CanCollide = false, CanQuery = false })
	return foot + Vector3.new(0, height, 0)
end
local PARTY = { rgb(255, 176, 20), rgb(255, 62, 46), rgb(0, 176, 200), rgb(255, 60, 150), rgb(60, 200, 60) }
local poles = { pole(-19.4, -5, 15), pole(-13.5, 14.6, 16.5), pole(13.5, 14.6, 16.5), pole(19.4, -5, 15) }
for k = 1, 3 do
	local a, b = poles[k], poles[k + 1]
	local n = math.floor((b - a).Magnitude / 2.9)
	local last = a
	for i = 1, n do
		local t = i / n
		local q = a:Lerp(b, t) - Vector3.new(0, 4 * 2.6 * t * (1 - t), 0)
		beam(garage, "Cord", last, q, 0.1, 0.1, rgb(40, 40, 48), FLAT)
		if i < n then
			lamp(part(garage, "Bulb", Vector3.one * 0.75, CFrame.new(q - Vector3.new(0, 0.35, 0)), rgb(236, 228, 210), { Shape = Enum.PartType.Ball, CanCollide = false, CanTouch = false, CanQuery = false, CastShadow = false }), PARTY[i % #PARTY + 1], rgb(236, 228, 210))
		end
		last = q
	end
end
-- lights on the vehicle: on at any time of day, so it always looks its best
for _, l in ipairs({ { -16, -20, 17, 1.1, rgb(255, 244, 226) }, { 17, -15, 13, 0.6, rgb(206, 232, 255) }, { 4, 17, 14, 0.8, rgb(255, 226, 196) } }) do
	local p = centre + SIDE * l[1] + LOOK * l[2] + Vector3.new(0, l[3], 0)
	local box = part(garage, "StageLight", Vector3.one, CFrame.lookAt(p, centre + Vector3.new(0, 3, 0)), C.white, { Transparency = 1, CanCollide = false, CanTouch = false, CanQuery = false, CastShadow = false })
	local s = Instance.new("SpotLight")
	s.Face, s.Angle, s.Range, s.Brightness, s.Color, s.Shadows = Enum.NormalId.Front, 62, 46, l[4], l[5], false
	s.Parent = box
end
place()
return ("garage: %d pieces at %d, %d"):format(#garage:GetDescendants(), X, Z)
