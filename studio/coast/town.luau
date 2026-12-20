-- Coral Coast beach town: shops along the outside of the chicane (the art's coral, yellow, pink and
-- white houses with striped awnings), cafe tables and planters round the plaza. Street umbrellas
-- and palms come from props.luau.
local town = container("Town")
local tA = sectionStart("town")
local Glass = { CanCollide = false, CastShadow = false, Reflectance = 0.15 }
local NOPHYS = { CanCollide = false, CanTouch = false, CastShadow = false }

local function wedge(parent, size, cf, color)
	local p = Instance.new("WedgePart")
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.Parent = parent
	return p
end
local function sign(p, text, color)
	local g = Instance.new("SurfaceGui")
	g.Face = Enum.NormalId.Front
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = 30
	g.LightInfluence = 0.5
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

-- cf: middle of the front wall at ground level, looking out at the street (local -Z)
local function shop(cf, o)
	local m = Instance.new("Model")
	m.Name = o.name
	local w, d, h = o.w, o.d, o.floors * 11 + 2
	local trim = o.trim or rgb(250, 248, 240)
	part(m, "Walls", Vector3.new(w, h, d), cf * CFrame.new(0, h / 2, d / 2), o.wall, {})
	part(m, "Base", Vector3.new(w + 1, 1.6, d + 1), cf * CFrame.new(0, 0.8, d / 2), rgb(236, 226, 206), {})
	part(m, "Band", Vector3.new(w + 0.8, 0.9, d + 0.8), cf * CFrame.new(0, 12.2, d / 2), trim, {})
	if o.roof == "gable" then
		local rh, D = 7.5, d + 4
		local ridge = d / 2
		wedge(m, Vector3.new(w + 4, rh, D / 2), cf * CFrame.new(0, h + rh / 2, (-2 + ridge) / 2), o.roofColor)
		wedge(m, Vector3.new(w + 4, rh, D / 2), cf * CFrame.new(0, h + rh / 2, (ridge + d + 2) / 2) * CFrame.Angles(0, math.pi, 0), o.roofColor)
	else
		part(m, "Roof", Vector3.new(w + 2.4, 1.6, d + 2.4), cf * CFrame.new(0, h + 0.8, d / 2), o.roofColor, {})
		part(m, "Parapet", Vector3.new(w + 1.4, 2.4, 1.2), cf * CFrame.new(0, h + 2.8, 0), trim, {})
	end
	-- door and shop window on the ground floor, windows above
	part(m, "DoorFrame", Vector3.new(6.6, 9.6, 0.5), cf * CFrame.new(o.door, 5.6, -0.15), trim, NOPHYS)
	part(m, "Door", Vector3.new(5, 8.6, 0.6), cf * CFrame.new(o.door, 5.1, -0.35), rgb(34, 148, 160), NOPHYS)
	local shopX = if o.door > 0 then -w / 4 else w / 4
	part(m, "WindowFrame", Vector3.new(w * 0.4, 7, 0.5), cf * CFrame.new(shopX, 6, -0.15), trim, NOPHYS)
	part(m, "Glass", Vector3.new(w * 0.4 - 1.2, 5.8, 0.6), cf * CFrame.new(shopX, 6, -0.3), rgb(150, 206, 226), Glass)
	for f = 2, o.floors do
		local n = math.max(2, math.floor(w / 11))
		for k = 1, n do
			local x = -w / 2 + w * (k - 0.5) / n
			local y = (f - 1) * 11 + 7
			part(m, "WindowFrame", Vector3.new(5.2, 6.6, 0.5), cf * CFrame.new(x, y, -0.15), trim, NOPHYS)
			part(m, "Glass", Vector3.new(4, 5.4, 0.6), cf * CFrame.new(x, y, -0.3), rgb(150, 206, 226), Glass)
			part(m, "Sill", Vector3.new(6, 0.5, 1), cf * CFrame.new(x, y - 3.6, -0.5), trim, NOPHYS)
		end
	end
	-- striped awning and a name board
	local aw, n = w * 0.86, 10
	for k = 1, n do
		local x = -aw / 2 + aw * (k - 0.5) / n
		local c = if k % 2 == 0 then rgb(250, 248, 240) else o.awning
		part(m, "Awning", Vector3.new(aw / n, 0.4, 6), cf * CFrame.new(x, 11.2, -2.9) * CFrame.Angles(math.rad(-24), 0, 0), c, { CanCollide = false })
		part(m, "Valance", Vector3.new(aw / n, 1.2, 0.3), cf * CFrame.new(x, 9.4, -5.6), c, { CanCollide = false })
	end
	local board = part(m, "Sign", Vector3.new(math.min(w * 0.7, 26), 3.4, 0.5), cf * CFrame.new(0, 15.2, -0.4), o.signColor or rgb(250, 248, 240), NOPHYS)
	sign(board, o.sign, o.signText or rgb(30, 70, 100))
	m.Parent = town
	return m
end

-- a flower planter
local function planter(at)
	local y = ground(at.X, at.Z)
	part(town, "Planter", Vector3.new(4, 2.2, 4), CFrame.new(at.X, y + 1.1, at.Z), rgb(188, 108, 72), {})
	part(town, "Leaves", Vector3.new(4.4, 3, 4.4), CFrame.new(at.X, y + 3.2, at.Z), C.palm, { Shape = Enum.PartType.Ball, CanCollide = false })
	for k = 0, 4 do
		local a = k * 1.26
		part(town, "Flower", Vector3.new(1, 1, 1), CFrame.new(at.X + math.cos(a) * 1.6, y + 4.2 + (k % 2) * 0.4, at.Z + math.sin(a) * 1.6), if k % 2 == 0 then C.coral else C.yellow, { Shape = Enum.PartType.Ball, CanCollide = false, CastShadow = false })
	end
end

-- shops in driving order (the town runs from the ridge end to the dunes), on the right-hand side
local SHOPS = {
	{ t = 8, name = "Cafe", w = 34, d = 26, floors = 1, wall = rgb(248, 246, 238), roof = "gable", roofColor = rgb(214, 84, 62), awning = C.yellow, door = -9, sign = "CORAL CAFE", signColor = rgb(255, 226, 120) },
	{ t = 23, name = "IceCream", w = 38, d = 28, floors = 2, wall = rgb(244, 128, 108), roof = "flat", roofColor = C.teal, awning = C.red, door = 11, sign = "ICE CREAM", signColor = rgb(255, 250, 240), signText = C.coral },
	{ t = 38, name = "SurfShop", w = 40, d = 28, floors = 1, wall = rgb(250, 214, 104), roof = "gable", roofColor = rgb(214, 106, 64), awning = C.teal, door = 10, sign = "SURF SHOP", signColor = C.teal, signText = rgb(255, 255, 255) },
	{ t = 54, name = "Hotel", w = 44, d = 30, floors = 3, wall = rgb(240, 112, 96), roof = "gable", roofColor = rgb(204, 78, 58), awning = C.yellow, door = 0, sign = "SEA BREEZE HOTEL", signColor = rgb(255, 250, 240) },
	{ t = 72, name = "Juice", w = 34, d = 26, floors = 2, wall = rgb(248, 164, 178), roof = "flat", roofColor = rgb(206, 92, 74), awning = rgb(255, 150, 50), door = -9, sign = "JUICE BAR", signColor = rgb(255, 226, 120) },
	{ t = 90, name = "Gifts", w = 38, d = 28, floors = 2, wall = rgb(252, 226, 140), roof = "gable", roofColor = C.teal, awning = C.coral, door = 10, sign = "SHELLS & GIFTS", signColor = rgb(255, 255, 255) },
	{ t = 108, name = "Diner", w = 36, d = 26, floors = 1, wall = rgb(168, 222, 214), roof = "flat", roofColor = rgb(240, 112, 96), awning = C.yellow, door = -10, sign = "BEACH DINER", signColor = C.coral, signText = rgb(255, 255, 255) },
}
for _, s in ipairs(SHOPS) do
	local i = tA + s.t
	local P, r = pos(Road, i), right(Road, i)
	local front = P + r * (W / 2 + 22)
	local y = ground(front.X + r.X * s.d / 2, front.Z + r.Z * s.d / 2)
	local at = Vector3.new(front.X, y - 0.2, front.Z)
	shop(CFrame.lookAt(at, at - r), s)
	for _, o in ipairs({ -s.w / 2 + 3, s.w / 2 - 3 }) do
		planter(at - r * 8 + dir(Road, i) * o)
	end
end
-- cafe tables on the plaza, inside and outside the bends (umbrellas are added by props.luau)
local tables = {}
for _, e in ipairs({ { 15, 1, 15 }, { 30, 1, 16 }, { 46, -1, 18 }, { 60, -1, 22 }, { 80, 1, 15 }, { 98, -1, 18 }, { 18, -1, 20 } }) do
	local i = tA + e[1]
	local q = pos(Road, i) + right(Road, i) * e[2] * (W / 2 + e[3])
	local y = ground(q.X, q.Z)
	local model = Instance.new("Model")
	model.Name = "CafeTable"
	post(model, "Leg", Vector3.new(q.X, y, q.Z), 3.4, 0.8, C.white, {})
	post(model, "Top", Vector3.new(q.X, y + 3.4, q.Z), 0.4, 5, rgb(214, 164, 108), {})
	for k = 0, 2 do
		local a = k * 2.1 + 0.5
		post(model, "Stool", Vector3.new(q.X + math.cos(a) * 4.2, y, q.Z + math.sin(a) * 4.2), 2, 1.8, if k % 2 == 0 then C.coral else C.teal, {})
	end
	model:SetAttribute("UmbrellaAt", Vector3.new(q.X, y, q.Z))
	model.Parent = town
end
place()
return ("town: %d shops, %d pieces"):format(#SHOPS, #town:GetDescendants())
