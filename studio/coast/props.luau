-- Coral Coast scenery: palms, bushes, rocks, beach umbrellas and loungers, huts, lifeguard towers,
-- the lighthouse, tire stacks, corner signs, the shortcut's flags and signs, and sailboats.
-- The tree, rock and building models were generated from the Astra prop art and live in
-- ServerStorage.PropTemplates, each pivoted at its foot with its front facing -Z.
local T = game:GetService("ServerStorage").PropTemplates
local rng = Random.new(77)
local scenery = container("Scenery")
local function group(name)
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = scenery
	return m
end

-- ───────────── where things may go ─────────────
local function roadDistance(x, z)
	local best = 1e9
	for i = 1, N, 2 do
		local p = CC.Road[i]
		local d = (p[1] - x) ^ 2 + (p[3] - z) ^ 2
		if d < best then
			best = d
		end
	end
	return math.sqrt(best)
end
local function sandDistance(x, z)
	local best = 1e9
	for i = 1, #CC.Sand, 2 do
		local p = CC.Sand[i]
		best = math.min(best, (p[1] - x) ^ 2 + (p[3] - z) ^ 2)
	end
	return math.sqrt(best)
end
local line = pos(Road, 1)
local function reserved(x, z)
	-- the paddock and stand behind the start straight, and the beach crowd opposite it
	if x > line.X - 190 and x < line.X + 290 and z > line.Z - 245 and z < line.Z - 25 then
		return true
	end
	return x > line.X - 130 and x < line.X + 215 and z > line.Z + 25 and z < line.Z + 82
end
local placed = {}
local function free(x, z, gap)
	for _, q in ipairs(placed) do
		if (q[1] - x) ^ 2 + (q[2] - z) ^ 2 < (q[3] + gap) ^ 2 then
			return false
		end
	end
	return true
end
-- the top surface at a spot, only if it is bare terrain
local function bare(x, z)
	local hit = workspace:Raycast(Vector3.new(x, 160, z), Vector3.new(0, -220, 0))
	return hit and hit.Instance == workspace.Terrain and hit.Material ~= Enum.Material.Water and hit.Position.Y or nil
end

local function put(parent, name, x, y, z, scale, yaw, props)
	local p = T[name]:Clone()
	p.Size *= scale
	if p:GetAttribute("UpAlongZ") then
		p.PivotOffset = CFrame.fromMatrix(Vector3.new(0, 0, p.Size.Z / 2), Vector3.xAxis, -Vector3.zAxis, Vector3.yAxis)
	else
		p.PivotOffset = CFrame.new(0, -p.Size.Y / 2, 0)
	end
	if props then
		for k, v in pairs(props) do
			p[k] = v
		end
	end
	p:PivotTo(CFrame.new(x, y, z) * CFrame.Angles(0, yaw, 0))
	p.Parent = parent
	return p
end

-- the yaw that points a prop's front (its -Z) at the nearest piece of road
local function faceRoad(x, z)
	local best, tx, tz = 1e9, x, z - 1
	for i = 1, N, 2 do
		local p = CC.Road[i]
		local d = (p[1] - x) ^ 2 + (p[3] - z) ^ 2
		if d < best then
			best, tx, tz = d, p[1], p[3]
		end
	end
	return math.atan2(-(tx - x), -(tz - z))
end

-- ───────────── palms and bushes ─────────────
local palms, bushes, rocks = group("Palms"), group("Bushes"), group("Rocks")
local function palm(x, z, margin)
	if roadDistance(x, z) < W / 2 + (margin or 11) or sandDistance(x, z) < CC.SandWidth / 2 + 6 or reserved(x, z) or not free(x, z, 9) then
		return false
	end
	local y = bare(x, z)
	if not y or y < 1.5 then
		return false
	end
	local tall = rng:NextNumber() < 0.68
	local s = rng:NextNumber(0.95, 1.5)
	put(palms, if tall then "PalmTall" else "PalmShort", x, y - 0.4, z, s, rng:NextNumber(0, 6.28), { CanCollide = false, CanQuery = false })
	-- an unseen trunk to bump into
	local h = if tall then 18 * s else 8 * s
	post(palms, "Trunk", Vector3.new(x, y - 1, z), h, 2.6 * s, C.wood, { Transparency = 1, CanQuery = false, CastShadow = false })
	placed[#placed + 1] = { x, z, 8 }
	return true
end
local function bush(x, z, margin)
	if roadDistance(x, z) < W / 2 + (margin or 8) or sandDistance(x, z) < CC.SandWidth / 2 + 5 or reserved(x, z) or not free(x, z, 4) then
		return false
	end
	local y = bare(x, z)
	if not y or y < 1.5 then
		return false
	end
	-- flowers on the side drivers see
	put(bushes, "Bush", x, y - 0.5, z, rng:NextNumber(0.8, 1.4), faceRoad(x, z) + rng:NextNumber(-0.5, 0.5), { CanCollide = false, CanQuery = false })
	placed[#placed + 1] = { x, z, 5 }
	return true
end
local function boulder(x, z, s)
	if roadDistance(x, z) < W / 2 + 10 + 5 * s or sandDistance(x, z) < CC.SandWidth / 2 + 8 * s or reserved(x, z) or not free(x, z, 6) then
		return false
	end
	local y = bare(x, z)
	if not y then
		return false
	end
	put(rocks, "Rocks", x, y - 1.2 * s, z, s, rng:NextNumber(0, 6.28), {})
	placed[#placed + 1] = { x, z, 9 * s }
	return true
end
-- scatter kinds over a map rectangle until enough have landed
local function scatter(u0, v0, u1, v1, want, f)
	local tries, done = 0, 0
	while done < want and tries < want * 14 do
		tries += 1
		local x, z = fromMap(rng:NextNumber(u0, u1), rng:NextNumber(v0, v1))
		if f(x, z) then
			done += 1
		end
	end
	return done
end
local counts = {}
counts.ridge = scatter(540, 30, 1190, 215, 46, palm) + scatter(540, 60, 1190, 230, 34, bush) -- jungle above the ridge road
counts.verge = scatter(470, 235, 1180, 330, 20, palm) + scatter(470, 220, 1180, 320, 26, bush)
counts.hills = scatter(-120, -80, 560, 110, 34, palm) + scatter(560, -120, 1180, 40, 24, palm) -- backdrop
counts.townTrees = scatter(20, 130, 540, 320, 14, palm) + scatter(20, 130, 540, 330, 14, bush)
counts.head = scatter(1180, 40, 1330, 140, 5, palm) + scatter(1330, 130, 1400, 200, 6, bush)
-- clusters through the dunes and beside the infield road, as on the map
local CLUSTERS = {
	{ 205, 352 }, { 290, 338 }, { 480, 345 }, { 520, 392 }, { 770, 345 }, { 850, 415 }, { 905, 432 }, { 1030, 318 }, { 1125, 545 },
	{ 440, 610 }, { 250, 620 }, { 300, 690 }, { 395, 615 }, { 905, 620 }, { 950, 650 }, { 1010, 600 },
}
for _, c in ipairs(CLUSTERS) do
	for _ = 1, 3 do
		scatter(c[1] - 22, c[2] - 18, c[1] + 22, c[2] + 18, 1, palm)
	end
	scatter(c[1] - 28, c[2] - 20, c[1] + 28, c[2] + 20, 2, bush)
	scatter(c[1] - 34, c[2] - 22, c[1] + 34, c[2] + 22, 1, function(x, z)
		return boulder(x, z, rng:NextNumber(0.5, 0.9))
	end)
end
counts.west = scatter(-60, 290, 92, 800, 22, palm) + scatter(-40, 290, 95, 780, 14, bush)
counts.beach = scatter(130, 830, 540, 858, 6, palm) + scatter(790, 830, 990, 870, 4, palm)
-- rocks on the beach and the headland
for _, r in ipairs({ { 105, 846, 1.2 }, { 190, 874, 1.3 }, { 150, 862, 0.7 }, { 945, 893, 1.1 }, { 1000, 872, 0.8 }, { 1062, 690, 1.2 }, { 1105, 665, 0.7 }, { 1215, 590, 0.9 }, { 30, 540, 1.3 }, { 25, 760, 1.4 } }) do
	local x, z = fromMap(r[1], r[2])
	boulder(x, z, r[3])
end
counts.headRocks = scatter(1090, 300, 1280, 470, 12, function(x, z)
	return boulder(x, z, rng:NextNumber(1, 1.9))
end) + scatter(1380, 250, 1480, 520, 10, function(x, z)
	return boulder(x, z, rng:NextNumber(1, 1.8))
end) + scatter(1150, 20, 1460, 70, 6, function(x, z)
	return boulder(x, z, rng:NextNumber(0.9, 1.6))
end)

-- ───────────── lighthouse on its island, inside the hairpin ─────────────
do
	local x, z = fromMap(1360, 166)
	local y = ground(x, z)
	local lh = put(scenery, "Lighthouse", x, y - 1, z, 1.2, math.rad(205), {})
	lh.Name = "Lighthouse"
	-- the lamp glows
	local glow = part(scenery, "LighthouseLamp", Vector3.new(3, 3, 3), CFrame.new(x, y + lh.Size.Y * 0.78, z), rgb(255, 236, 170), { Shape = Enum.PartType.Ball, Material = Enum.Material.Neon, Transparency = 0.4, CanCollide = false, CanQuery = false })
	local light = Instance.new("PointLight")
	light.Range, light.Brightness, light.Color = 60, 1.5, rgb(255, 236, 170)
	light.Parent = glow
end

-- ───────────── the beach: umbrellas, loungers, huts, lifeguard towers ─────────────
local beach = group("Beach")
local function lounger(x, z, yaw, color)
	local y = ground(x, z)
	local cf = CFrame.new(x, y, z) * CFrame.Angles(0, yaw, 0)
	part(beach, "Lounger", Vector3.new(3, 0.5, 5.2), cf * CFrame.new(0, 1.3, 0.8), C.white, {})
	part(beach, "LoungerBack", Vector3.new(3, 0.5, 3.2), cf * CFrame.new(0, 2.3, -2.8) * CFrame.Angles(math.rad(-40), 0, 0), C.white, {})
	for k = 0, 3 do
		part(beach, "Stripe", Vector3.new(3.06, 0.12, 0.7), cf * CFrame.new(0, 1.58, -1.2 + k * 1.35), color, FLAT)
	end
	for _, o in ipairs({ { -1.2, 3 }, { 1.2, 3 }, { -1.2, -1 }, { 1.2, -1 } }) do
		part(beach, "Foot", Vector3.new(0.4, 1.2, 0.4), cf * CFrame.new(o[1], 0.6, o[2]), C.woodLight, { CanCollide = false })
	end
end
local shade = { "Umbrella", "UmbrellaTeal" }
local function sunspot(u, v, k)
	local x, z = fromMap(u, v)
	if reserved(x, z) or roadDistance(x, z) < W / 2 + 14 then
		return
	end
	local name = if T:FindFirstChild(shade[k % 2 + 1]) then shade[k % 2 + 1] else "Umbrella"
	local y = ground(x, z)
	if y < 0.8 then
		return
	end
	put(beach, name, x, y - 0.3, z, 1.15, rng:NextNumber(0, 6.28), { CanCollide = false, CanQuery = false })
	post(beach, "Pole", Vector3.new(x, y, z), 8, 0.7, C.white, { Transparency = 1, CanQuery = false, CastShadow = false })
	lounger(x - 4.5, z + 2, math.rad(180), if k % 2 == 0 then C.teal else C.coral)
	lounger(x + 4.5, z + 2, math.rad(180), if k % 2 == 0 then C.teal else C.coral)
	placed[#placed + 1] = { x, z, 9 }
end
local k = 0
for u = 165, 990, 46 do
	k += 1
	sunspot(u + rng:NextNumber(-8, 8), 858 + rng:NextNumber(-10, 12), k)
end
for _, h in ipairs({ { 435, 848, 0 }, { 805, 850, 0 }, { 1012, 716, 250 }, { 62, 470, 90 }, { 66, 640, 90 } }) do
	local x, z = fromMap(h[1], h[2])
	if free(x, z, 10) and not reserved(x, z) then
		put(beach, "BeachHut", x, ground(x, z) - 0.2, z, 1.1, math.rad(h[3]), {})
		placed[#placed + 1] = { x, z, 12 }
	end
end
for _, g in ipairs({ { 250, 884, 180 }, { 705, 884, 180 }, { 985, 852, 140 } }) do
	local x, z = fromMap(g[1], g[2])
	put(beach, "LifeguardTower", x, math.max(ground(x, z), 0.5) - 0.3, z, 1.25, math.rad(g[3]), {})
	placed[#placed + 1] = { x, z, 10 }
end
for _, q in ipairs({ { "SurfRack", 470, 846, 10 }, { "SurfRack", 770, 848, -12 }, { "SurfRack", 1040, 690, 60 }, { "Sandcastle", 560, 878, 0 }, { "Sandcastle", 860, 872, 40 }, { "Sandcastle", 330, 876, 80 } }) do
	if T:FindFirstChild(q[1]) then
		local x, z = fromMap(q[2], q[3])
		if free(x, z, 6) and not reserved(x, z) then
			put(beach, q[1], x, ground(x, z) - 0.2, z, 1, math.rad(q[4]), {})
			placed[#placed + 1] = { x, z, 7 }
		end
	end
end
-- umbrellas for the cafe tables in town
local town = Coast:FindFirstChild("Town")
if town then
	for n, m in ipairs(town:GetChildren()) do
		local at = m:GetAttribute("UmbrellaAt")
		if at then
			local name = if n % 2 == 0 and T:FindFirstChild("UmbrellaTeal") then "UmbrellaTeal" else "Umbrella"
			put(scenery, name, at.X, at.Y + 1.5, at.Z, 0.95, rng:NextNumber(0, 6.28), { CanCollide = false, CanQuery = false })
		end
	end
end

-- ───────────── tire stacks and corner signs on the tight bends ─────────────
local trackside = group("Trackside")
local function tires(x, y, z)
	for n = 0, 2 do
		post(trackside, "Tire", Vector3.new(x, y + n * 1.3, z), 1.25, 4, if n == 1 then C.white else rgb(44, 44, 48), { CanCollide = n == 0 })
	end
end
local function chevron(at, face)
	local y = ground(at.X, at.Z)
	local cf = CFrame.lookAt(Vector3.new(at.X, y + 5.4, at.Z), Vector3.new(at.X, y + 5.4, at.Z) + face)
	post(trackside, "SignPost", Vector3.new(at.X, y, at.Z), 4, 0.7, C.white, { CanCollide = false })
	local board = part(trackside, "CornerSign", Vector3.new(7, 4, 0.4), cf, C.red, { CanCollide = false })
	local g = Instance.new("SurfaceGui")
	g.Face = Enum.NormalId.Front
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = 25
	local l = Instance.new("TextLabel")
	l.Size = UDim2.fromScale(1, 1)
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBlack
	l.TextScaled = true
	l.TextColor3 = C.white
	l.Parent = g
	g.Parent = board
	return l
end
local lastSign = -99
for i = 1, N do
	if radius(Road, i) < 75 and i - lastSign > 5 and sectionAt(i) ~= "tunnel" then
		local turn = dir(Road, i - 3):Cross(dir(Road, i + 3)).Y -- above zero turns left
		local outside = if turn > 0 then 1 else -1
		local P, r, d = pos(Road, i), right(Road, i), dir(Road, i)
		local at = P + r * outside * (W / 2 + 10)
		if bare(at.X, at.Z) and free(at.X, at.Z, 3) then
			local l = chevron(at, -d)
			l.Text = if turn > 0 then "<<<" else ">>>"
			lastSign = i
		end
		local b = P + r * outside * (W / 2 + 6)
		if i % 4 == 0 and bare(b.X, b.Z) then
			tires(b.X, ground(b.X, b.Z), b.Z)
		end
	end
end

-- ───────────── the shortcut: flags down both sides, and a sign at each end ─────────────
local flags = group("ShortcutFlags")
for i = 6, #CC.Sand - 8, 7 do
	local P, r = pos(Sand, i), right(Sand, i)
	for _, side in ipairs({ -1, 1 }) do
		local q = P + r * side * (CC.SandWidth / 2 + 4)
		local y = ground(q.X, q.Z)
		post(flags, "Pole", Vector3.new(q.X, y - 0.5, q.Z), 7, 0.5, C.white, { CanCollide = false, CanQuery = false })
		local w = Instance.new("WedgePart")
		w.Name = "Flag"
		w.Anchored = true
		w.CanCollide = false
		w.CanQuery = false
		w.CanTouch = false
		w.Size = Vector3.new(0.2, 1.8, 3)
		w.CFrame = CFrame.new(q.X, y + 5.4, q.Z) * CFrame.Angles(0, math.atan2(-dir(Sand, i).X, -dir(Sand, i).Z) + math.rad(90), 0) * CFrame.new(0, 0, 1.6)
		w.Color = if (i // 7) % 2 == 0 then C.teal else C.coral
		w.Material = Enum.Material.SmoothPlastic
		w.Parent = flags
	end
end
local function banner(i, text, back)
	local P, d, r = pos(Sand, i), dir(Sand, i), right(Sand, i)
	local half = CC.SandWidth / 2 + 5
	local y = ground(P.X, P.Z)
	for _, side in ipairs({ -1, 1 }) do
		local q = P + r * side * half
		post(flags, "SignPost", Vector3.new(q.X, ground(q.X, q.Z) - 1, q.Z), 15, 1.4, C.wood, { Material = Enum.Material.Wood })
	end
	local c = Vector3.new(P.X, y + 12, P.Z)
	local board = part(flags, "Banner", Vector3.new(half * 2 + 2, 4, 0.6), CFrame.lookAt(c, c - d), C.yellow, { CanCollide = false })
	for _, f in ipairs(if back then { Enum.NormalId.Front, Enum.NormalId.Back } else { Enum.NormalId.Front }) do
		local g = Instance.new("SurfaceGui")
		g.Face = f
		g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		g.PixelsPerStud = 20
		local l = Instance.new("TextLabel")
		l.Size = UDim2.fromScale(1, 1)
		l.BackgroundTransparency = 1
		l.Font = Enum.Font.GothamBlack
		l.TextScaled = true
		l.TextColor3 = C.navy
		l.Text = text
		l.Parent = g
		g.Parent = board
	end
end
banner(10, "SAND SHORTCUT", false)

-- ───────────── sailboats on the bay ─────────────
local boats = group("Boats")
for n, b in ipairs({ { 1120, 985, 20 }, { 420, 1010, -35 }, { 1620, 640, 110 }, { 800, 1060, 60 } }) do
	local x, z = fromMap(b[1], b[2])
	local cf = CFrame.new(x, 0.6, z) * CFrame.Angles(0, math.rad(b[3]), 0)
	local hull = if n % 2 == 0 then C.white else C.coral
	part(boats, "Hull", Vector3.new(8, 4, 18), cf, hull, { CanCollide = false })
	local bow = Instance.new("WedgePart")
	bow.Anchored = true
	bow.CanCollide = false
	bow.Size = Vector3.new(8, 4, 7)
	bow.CFrame = cf * CFrame.new(0, 0, -12.5) * CFrame.Angles(math.pi, math.pi, 0)
	bow.Color = hull
	bow.Material = Enum.Material.SmoothPlastic
	bow.Parent = boats
	part(boats, "Deck", Vector3.new(7, 0.6, 17), cf * CFrame.new(0, 2.2, 0), C.woodLight, { CanCollide = false })
	post(boats, "Mast", (cf * CFrame.new(0, 2, -2)).Position, 22, 0.8, C.wood, { CanCollide = false })
	for q, s in ipairs({ { 8.6, 15, 0.3 }, { -6, 11, -0.4 } }) do
		local sail = Instance.new("WedgePart")
		sail.Anchored = true
		sail.CanCollide = false
		sail.Size = Vector3.new(0.3, s[2], math.abs(s[1]))
		sail.CFrame = cf * CFrame.new(0, 5 + s[2] / 2, -2 + (if q == 1 then s[1] / 2 + 0.5 else s[1] / 2 - 0.5)) * CFrame.Angles(0, if q == 1 then math.pi else 0, 0)
		sail.Color = if q == 1 then rgb(255, 255, 250) else (if n % 2 == 0 then C.teal else C.yellow)
		sail.Material = Enum.Material.Fabric
		sail.Parent = boats
	end
end

local text = {}
for key, v in pairs(counts) do
	text[#text + 1] = key .. " " .. v
end
place()
return ("scenery: %d palms, %d bushes, %d rocks; %d pieces in all (%s)"):format(#palms:GetChildren() / 2, #bushes:GetChildren(), #rocks:GetChildren(), #scenery:GetDescendants(), table.concat(text, ", "))
