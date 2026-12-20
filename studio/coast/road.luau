-- Coral Coast road: surface, edge lines, start line and grid, curbs, the pier, the tunnel cave and
-- its stone mouths, guard rails on the cliffs, and the dune jump ramp.
local Asphalt, Planks = Enum.Material.Asphalt, Enum.Material.WoodPlanks
local SLAB = 1.2

-- pieces of road between points that are nearly straight and flat: long on straights, short on curves
local function segments(from, to)
	local list, i = {}, from
	while i < to do
		local k = 1
		while k < 4 and i + k < to do
			local j = k + 1
			local turn = math.acos(math.clamp(dir(Road, i):Dot(dir(Road, i + j)), -1, 1))
			local chordY = (pos(Road, i).Y + pos(Road, i + j).Y) / 2
			local midY = (pos(Road, i + math.floor(j / 2)).Y + pos(Road, i + math.ceil(j / 2)).Y) / 2
			if turn > math.rad(5) or math.abs(chordY - midY) > 0.1 then
				break
			end
			k = j
		end
		list[#list + 1] = { i, i + k }
		i += k
	end
	return list
end
local function turnBetween(a, b)
	return math.acos(math.clamp(dir(Road, a):Dot(dir(Road, b)), -1, 1))
end

-- ───────────── surface and edge lines ─────────────
local surface, lines = container("Surface"), container("Lines")
local segs = segments(1, N + 1)
for n, s in ipairs(segs) do
	local a, b = s[1], s[2]
	local A, B = pos(Road, a), pos(Road, b)
	-- long enough to close the gap on the outside of a curve; neighbours alternate a hair in height
	local len = (B - A).Magnitude + W * math.tan(turnBetween(a, b) / 2) + 0.15
	part(surface, "Road", Vector3.new(W, SLAB, len), CFrame.lookAt((A + B) / 2, B) * CFrame.new(0, -SLAB / 2 + (n % 2) * 0.012, 0), C.asphalt, { Material = Asphalt, CastShadow = false })
	for _, side in ipairs({ -1, 1 }) do
		local off = side * (W / 2 - 0.7)
		local lift = Vector3.new(0, 0.06, 0)
		beam(lines, "Edge", A + right(Road, a) * off + lift, B + right(Road, b) * off + lift, 1, 0.12, C.white, FLAT)
	end
end
-- checkered start/finish line and the painted grid behind it
local P0, d0, r0 = pos(Road, 1), dir(Road, 1), right(Road, 1)
for row = 0, 1 do
	for col = -6, 5 do
		local c = P0 + d0 * (row * 4 - 2) + r0 * (col * 4 + 2) + Vector3.new(0, 0.08, 0)
		part(lines, "Check", Vector3.new(4, 0.16, 4), CFrame.lookAt(c, c + d0), if (row + col) % 2 == 0 then rgb(28, 28, 30) else C.white, FLAT)
	end
end
for k = 1, 8 do
	local row, col = (k - 1) // 2, (k - 1) % 2
	local P, d, r = along(Road, -(16 + row * 18 + col * 9))
	local c = P + r * (if col == 0 then -11 else 11) + Vector3.new(0, 0.06, 0)
	part(lines, "Grid", Vector3.new(8.4, 0.12, 0.6), CFrame.lookAt(c + d * 7, c + d * 8), C.white, FLAT)
	for _, side in ipairs({ -1, 1 }) do
		part(lines, "Grid", Vector3.new(0.6, 0.12, 4), CFrame.lookAt(c + r * side * 4 + d * 5, c + r * side * 4 + d * 6), C.white, FLAT)
	end
end

-- ───────────── red and white curbs on the curves ─────────────
local curbs = container("Curbs")
for i = 1, N do
	if radius(Road, i) < 210 and sectionAt(i) ~= "tunnel" and sectionAt(i + 1) ~= "tunnel" then
		for _, side in ipairs({ -1, 1 }) do
			local off = side * (W / 2 + 1.3)
			local A, B = pos(Road, i) + right(Road, i) * off, pos(Road, i + 1) + right(Road, i + 1) * off
			beam(curbs, "Curb", A, B + (B - A).Unit * 0.15, 2.6, 0.5, if i % 2 == 0 then C.red else C.white, { CanCollide = false, CastShadow = false })
		end
	end
end

-- ───────────── the pier: deck, posts, railings ─────────────
local pier = container("Pier")
local pierA, pierB = sectionStart("pier") - 1, sectionStart("headland") + 3
local catch = PhysicalProperties.new(1, 0.1, 0, 100, 1)
local SHOW = { Material = Enum.Material.Wood, CanCollide = false } -- for looks only; the wall does the stopping
local function railing(parent, i, j, side, offset, height, color, postRadius)
	-- a rail, and an unseen smooth wall flush with the posts' road side, so cars scrape along it
	-- and don't catch on the posts
	local A = pos(Road, i) + right(Road, i) * side * offset
	local B = pos(Road, j) + right(Road, j) * side * offset
	beam(parent, "Rail", A + Vector3.new(0, height, 0), B + Vector3.new(0, height, 0), 0.8, 0.8, color, SHOW)
	beam(parent, "Rail", A + Vector3.new(0, height * 0.45, 0), B + Vector3.new(0, height * 0.45, 0), 0.6, 0.6, color, SHOW)
	local inward = postRadius + 0.1 - 0.5
	local WA = A - right(Road, i) * side * inward + Vector3.new(0, 3, 0)
	local WB = B - right(Road, j) * side * inward + Vector3.new(0, 3, 0)
	beam(parent, "Wall", WA, WB, 1, 7, color, { Transparency = 1, CanQuery = false, CastShadow = false, CustomPhysicalProperties = catch })
end
for n, s in ipairs(segments(pierA, pierB)) do
	local a, b = s[1], s[2]
	local A, B = pos(Road, a), pos(Road, b)
	local tan = math.tan(turnBetween(a, b) / 2)
	local base = CFrame.lookAt((A + B) / 2, B)
	local chord = (B - A).Magnitude
	part(pier, "Deck", Vector3.new(64, 1.2, chord + 64 * tan + 0.2), base * CFrame.new(0, -SLAB - 0.62 + (n % 2) * 0.012, 0), C.woodDark, { Material = Planks })
	for _, side in ipairs({ -1, 1 }) do
		local off = side * 28.6
		local EA, EB = A + right(Road, a) * off, B + right(Road, b) * off
		beam(pier, "Boards", EA + Vector3.new(0, -0.65, 0), EB + Vector3.new(0, -0.65, 0), 7, 1.2, C.wood, { Material = Planks })
		local ea, eb = A + right(Road, a) * side * 30, B + right(Road, b) * side * 30
		beam(pier, "Girder", ea + Vector3.new(0, -3, 0), eb + Vector3.new(0, -3, 0), 1.6, 2.4, C.woodDark, { Material = Enum.Material.Wood, CanCollide = false })
	end
end
local last = nil
for i = pierA, pierB, 4 do
	local P = pos(Road, i)
	for _, side in ipairs({ -1, 1 }) do
		local q = P + right(Road, i) * side * 33
		local floor = ground(q.X, q.Z, P.Y - 4)
		post(pier, "Post", Vector3.new(q.X, floor - 1.5, q.Z), P.Y + 4 - (floor - 1.5), 3.4, C.wood, SHOW)
		post(pier, "PostCap", Vector3.new(q.X, P.Y + 4, q.Z), 0.9, 4, C.woodLight, { Material = Enum.Material.Wood, CanCollide = false })
		if last then
			railing(pier, last, i, side, 33, 3.1, C.woodLight, 1.7)
		end
	end
	last = i
end

-- ───────────── the tunnel: a cave through the headland, lit by lanterns, with stone mouths ─────────────
local tunnel = container("Tunnel")
local tA, tB = sectionStart("tunnel"), sectionStart("lighthouse")
-- hollow it out as a rounded arch: wide at road level, narrowing toward a ceiling 21 studs up
-- (terrain shows 2 studs past its fill, so each layer is cut a little large)
local LAYERS = { { -3.5, 6, 62 }, { 6, 11, 58 }, { 11, 15, 50 }, { 15, 19, 39 }, { 19, 23, 25 } }
for i = tA - 1, tB do
	local P, d = pos(Road, i), dir(Road, i)
	for _, l in ipairs(LAYERS) do
		local c = P + Vector3.new(0, (l[1] + l[2]) / 2, 0)
		workspace.Terrain:FillBlock(CFrame.lookAt(c, c + d), Vector3.new(l[3], l[2] - l[1], 9), Enum.Material.Air)
	end
end
local warm = rgb(255, 196, 122)
for i = tA + 2, tB - 2, 4 do
	local side = if ((i - tA) // 4) % 2 == 0 then 1 else -1
	local P, r = pos(Road, i), right(Road, i)
	local at = P + r * side * (W / 2 + 2) + Vector3.new(0, 9, 0)
	part(tunnel, "Bracket", Vector3.new(1.2, 2.6, 1.2), CFrame.new(at), C.woodDark, { CanCollide = false })
	local bulb = part(tunnel, "Lantern", Vector3.new(1.8, 1.8, 1.8), CFrame.new(at + Vector3.new(0, 2, 0) - r * side * 0.8), warm, { Shape = Enum.PartType.Ball, Material = Enum.Material.Neon, CanCollide = false, CastShadow = false })
	local light = Instance.new("PointLight")
	light.Color = warm
	light.Range = 60
	light.Brightness = 2.4
	light.Shadows = false
	light.Parent = bulb
end
-- round stone mouths at both ends, standing a little proud of the rock face
for _, i in ipairs({ tA, tB }) do
	local P, d, r = pos(Road, i), dir(Road, i), right(Road, i)
	P += d * (if i == tA then -5 else 5)
	local centre = P + Vector3.new(0, -1, 0)
	local K = 13
	for k = 0, K - 1 do
		local t0, t1 = math.pi * k / K, math.pi * (k + 1) / K
		local p0 = centre + r * (30 * math.cos(t0)) + Vector3.new(0, 25 * math.sin(t0), 0)
		local p1 = centre + r * (30 * math.cos(t1)) + Vector3.new(0, 25 * math.sin(t1), 0)
		local tm = (t0 + t1) / 2
		local outward = (r * (math.cos(tm) / 30) + Vector3.new(0, math.sin(tm) / 25, 0)).Unit
		local mid = (p0 + p1) / 2 + outward * 2.6
		part(tunnel, "Stone", Vector3.new(8, 5.6, (p1 - p0).Magnitude * 1.16), CFrame.fromMatrix(mid, d, outward), if k % 2 == 0 then rgb(224, 212, 190) else rgb(204, 190, 166), { Material = Enum.Material.Limestone })
	end
	for _, side in ipairs({ -1, 1 }) do
		local q = P + r * side * 32.5
		part(tunnel, "Plinth", Vector3.new(7, 10, 9), CFrame.lookAt(q + Vector3.new(0, -2, 0), q + Vector3.new(0, -2, 0) + d), rgb(204, 190, 166), { Material = Enum.Material.Limestone })
	end
end

-- ───────────── guard rails along the cliff edges ─────────────
local rails = container("GuardRails")
local function guard(from, to, side)
	local prev = nil
	for i = from, to, 2 do
		local q = pos(Road, i) + right(Road, i) * side * (W / 2 + 6)
		local y = ground(q.X, q.Z, pos(Road, i).Y + 12)
		post(rails, "Post", Vector3.new(q.X, math.min(y, pos(Road, i).Y) - 0.6, q.Z), 4.4, 1.4, C.woodLight, SHOW)
		if prev then
			railing(rails, prev, i, side, W / 2 + 6, 2.9, C.white, 0.7)
		end
		prev = i
	end
end
guard(sectionStart("lighthouse") + 12, sectionStart("ridge") - 8, 1)
guard(sectionStart("headland"), sectionStart("tunnel") - 4, 1)

-- ───────────── the dune jump: a curved yellow ramp on wooden legs ─────────────
-- a little wider than the road, and only its deck is solid, so nobody at the edge of the road runs
-- into the side of it
local ramp = container("DuneJump")
local s0, LEN, RISE, HALF = (CC.SandJoins - 1) * STEP + 36, 70, 14.2, 27
local function lift(t)
	return RISE * (t / LEN) ^ 2 + 0.25
end
for t = 0, LEN - 5, 5 do
	local p, _, rr = along(Road, s0 + t)
	local q, _, rq = along(Road, s0 + t + 5)
	local a, b = p + Vector3.new(0, lift(t), 0), q + Vector3.new(0, lift(t + 5), 0)
	part(ramp, "Deck", Vector3.new(HALF * 2, 1, (b - a).Magnitude + 0.15), CFrame.lookAt((a + b) / 2, b) * CFrame.new(0, -0.5, 0), C.yellow, {})
	for _, side in ipairs({ -1, 1 }) do
		beam(ramp, "Edge", a + rr * side * HALF + Vector3.new(0, 0.5, 0), b + rq * side * HALF + Vector3.new(0, 0.5, 0), 1.4, 1.8, rgb(236, 178, 34), { CanCollide = false })
	end
end
-- boost arrows up the ramp: an unseen plate that gives the boost (CarPhysics), and glowing chevrons
for t = 2, 52, 5 do
	local p, q = along(Road, s0 + t), along(Road, s0 + t + 5)
	local a, b = p + Vector3.new(0, lift(t), 0), q + Vector3.new(0, lift(t + 5), 0)
	part(ramp, "BoostPad", Vector3.new(36, 0.3, (b - a).Magnitude + 0.1), CFrame.lookAt((a + b) / 2, b) * CFrame.new(0, -0.07, 0), C.teal, { Transparency = 1, CanCollide = false, CanTouch = false, CastShadow = false })
end
for k, t in ipairs({ 8, 19, 30, 41, 52 }) do
	local p, q = along(Road, s0 + t), along(Road, s0 + t + 4)
	local a, b = p + Vector3.new(0, lift(t) + 0.16, 0), q + Vector3.new(0, lift(t + 4) + 0.16, 0)
	local base = CFrame.lookAt(a, b)
	for _, side in ipairs({ -1, 1 }) do
		for n = 0, 1 do
			local arm = part(ramp, "Arrow", Vector3.new(16.5 - n * 2, 0.16, 2), base * CFrame.new(side * (6.6 - n * 0.8), 0.03 * n, 2.6 + n * 2.6) * CFrame.Angles(0, -side * math.rad(27), 0), if n == 0 then C.teal else C.white, { Material = Enum.Material.Neon, CanCollide = false, CanTouch = false, CanQuery = false, CastShadow = false })
			arm:SetAttribute("Beat", k)
		end
	end
end
for _, t in ipairs({ 24, 38, 53, 67 }) do
	local p, d, r = along(Road, s0 + t)
	local top = lift(t) - 1
	local legs = {}
	for _, o in ipairs({ -25, -8.5, 8.5, 25 }) do
		local base = p + r * o
		legs[#legs + 1] = base
		part(ramp, "Leg", Vector3.new(1.8, top, 1.8), CFrame.lookAt(base + Vector3.new(0, top / 2, 0), base + Vector3.new(0, top / 2, 0) + d), C.wood, { Material = Enum.Material.Wood, CanCollide = false })
	end
	if t > 30 then
		for k = 1, 3 do
			beam(ramp, "Brace", legs[k] + Vector3.new(0, 0.8, 0), legs[k + 1] + Vector3.new(0, top - 0.8, 0), 0.9, 0.9, C.woodDark, { Material = Enum.Material.Wood, CanCollide = false })
			beam(ramp, "Brace", legs[k + 1] + Vector3.new(0, 0.8, 0), legs[k] + Vector3.new(0, top - 0.8, 0), 0.9, 0.9, C.woodDark, { Material = Enum.Material.Wood, CanCollide = false })
		end
	end
end

-- ───────────── where the sand shortcut joins the road ─────────────
-- the ground is dug away under the road, which leaves a ditch along its edge, and the road's edge
-- stands a little above the sand: strips of sand bridge both, or a low vehicle runs its nose into it
local joint = container("ShortcutJoin")
local function roadTop(x, z) -- the road's height there, or nil beside it
	local best = nil
	for _, p in ipairs(surface:GetChildren()) do
		local top, n = p.CFrame * Vector3.new(0, p.Size.Y / 2, 0), p.CFrame.UpVector
		local y = top.Y - (n.X * (x - top.X) + n.Z * (z - top.Z)) / n.Y
		local q = p.CFrame:PointToObjectSpace(Vector3.new(x, y, z))
		if math.abs(q.X) <= p.Size.X / 2 and math.abs(q.Z) <= p.Size.Z / 2 and (not best or y > best) then
			best = y
		end
	end
	return best
end
local sandEnd = #CC.Sand
local function sandAt(u, side) -- u: points along the shortcut, between them too
	local i = math.floor(u)
	local a, b = pos(Sand, i) + right(Sand, i) * side, pos(Sand, i + 1) + right(Sand, i + 1) * side
	return a:Lerp(b, u - i)
end
local sandColor = workspace.Terrain:GetMaterialColor(Enum.Material.Sand)
local strips = 0
for side = -21, 21, 6 do
	for u = sandEnd - 14, sandEnd - 1, 0.05 do
		local q = sandAt(u, side)
		if roadTop(q.X, q.Z) then
			local back = sandAt(u - 2.6, side) -- about 16 studs before the road
			local edge = sandAt(u + 0.06, side)
			local a = Vector3.new(back.X, ground(back.X, back.Z, pos(Sand, sandEnd).Y + 30) - 0.04, back.Z)
			local b = Vector3.new(edge.X, roadTop(edge.X, edge.Z) + 0.04, edge.Z)
			local strip = beam(joint, "Strip", a, b + (b - a).Unit * 0.9, 6.4, 1.6, sandColor, { Material = Enum.Material.Sand, CastShadow = false })
			strip.CFrame *= CFrame.new(0, -0.8, 0)
			strips += 1
			break
		end
	end
end
assert(strips == 8, "the shortcut does not reach the road")

place()
local counts = {}
for _, m in ipairs(Coast:GetChildren()) do
	counts[#counts + 1] = m.Name .. " " .. #m:GetChildren()
end
return ("%d road pieces; "):format(#segs) .. table.concat(counts, ", ")
