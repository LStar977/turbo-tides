-- Coral Coast build helpers, put in front of every script in studio/coast by tools/studio_build.mjs.
-- Reads the track path from ReplicatedStorage.TurboTides.CoralCoast (a fresh copy each run, so
-- edits to the path always show up).
local CC = require(game:GetService("ReplicatedStorage").TurboTides.CoralCoast:Clone())
local N = #CC.Road
local STEP = CC.RoadLength / N
local W = CC.RoadWidth

local Coast = workspace:FindFirstChild("CoralCoast")
if not Coast then
	Coast = Instance.new("Model")
	Coast.Name = "CoralCoast"
	Coast.Parent = workspace
end
-- a fresh container for what a script builds, replacing the last build of the same name; it is
-- filled out of the world and put in place at the end
local pending = {}
local function container(name)
	local m = Instance.new("Model")
	m.Name = name
	pending[#pending + 1] = m
	return m
end
local function place()
	for _, m in ipairs(pending) do
		local old = Coast:FindFirstChild(m.Name)
		if old then
			old:Destroy()
		end
		m.Parent = Coast
		task.wait()
	end
end

-- ───────────── the paths ─────────────
local Road = { list = CC.Road, closed = true, width = CC.RoadWidth }
local Sand = { list = CC.Sand, closed = false, width = CC.SandWidth }
local function pos(path, i)
	local n = #path.list
	i = if path.closed then (i - 1) % n + 1 else math.clamp(i, 1, n)
	local p = path.list[i]
	return Vector3.new(p[1], p[2], p[3])
end
local function dir(path, i)
	local d = pos(path, i + 1) - pos(path, i - 1)
	return Vector3.new(d.X, 0, d.Z).Unit
end
local function right(path, i)
	local d = dir(path, i)
	return Vector3.new(-d.Z, 0, d.X)
end
-- position, direction and right at a distance along the road, from the finish line (may be negative)
local function along(path, s)
	local f = s / STEP
	local i = math.floor(f)
	local t = f - i
	local a, b = pos(path, i + 1), pos(path, i + 2)
	local d = dir(path, i + 1):Lerp(dir(path, i + 2), t).Unit
	return a:Lerp(b, t), d, Vector3.new(-d.Z, 0, d.X)
end
local function sectionStart(name)
	for _, s in ipairs(CC.Sections) do
		if s.name == name then
			return s.from
		end
	end
	error("no section " .. name)
end
local function sectionAt(i)
	i = (i - 1) % N + 1
	local name = CC.Sections[1].name
	for _, s in ipairs(CC.Sections) do
		if i >= s.from then
			name = s.name
		end
	end
	return name
end
-- curve radius at a road point, from points three steps either side
local function radius(path, i)
	local a, b, c = pos(path, i - 3), pos(path, i), pos(path, i + 3)
	a, b, c = Vector3.new(a.X, 0, a.Z), Vector3.new(b.X, 0, b.Z), Vector3.new(c.X, 0, c.Z)
	local area = math.abs((b - a):Cross(c - a).Y) / 2
	return if area < 0.01 then 1e6 else (a - b).Magnitude * (b - c).Magnitude * (a - c).Magnitude / (4 * area)
end

-- ───────────── parts ─────────────
local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end
local C = {
	asphalt = rgb(66, 68, 74),
	white = rgb(245, 245, 242),
	red = rgb(220, 58, 52),
	wood = rgb(184, 128, 76),
	woodDark = rgb(142, 94, 54),
	woodLight = rgb(214, 164, 108),
	stone = rgb(196, 186, 172),
	stoneDark = rgb(168, 158, 146),
	teal = rgb(31, 190, 206),
	yellow = rgb(255, 208, 60),
	coral = rgb(255, 107, 91),
	palm = rgb(43, 170, 100),
	palmDark = rgb(32, 134, 80),
	blue = rgb(31, 111, 209),
	navy = rgb(30, 52, 92),
}
local function part(parent, name, size, cf, color, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	if props then
		for k, v in pairs(props) do
			p[k] = v
		end
	end
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Parent = parent
	return p
end
local DECOR = { CanCollide = false, CanTouch = false, CanQuery = false }
local FLAT = { CanCollide = false, CanTouch = false, CanQuery = false, CastShadow = false }
-- a box from point a to point b
local function beam(parent, name, a, b, w, h, color, props)
	local mid = (a + b) / 2
	local len = (b - a).Magnitude
	local up = if math.abs((b - a).Unit.Y) > 0.99 then Vector3.xAxis else Vector3.yAxis
	return part(parent, name, Vector3.new(w, h, len), CFrame.lookAt(mid, b, up), color, props)
end
-- an upright cylinder standing on point base
local function post(parent, name, base, height, diameter, color, props)
	local q = { Shape = Enum.PartType.Cylinder }
	if props then
		for k, v in pairs(props) do
			q[k] = v
		end
	end
	return part(parent, name, Vector3.new(height, diameter, diameter), CFrame.new(base + Vector3.new(0, height / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)), color, q)
end
-- ground height (terrain only; water ignored) under a point
local terrainOnly = RaycastParams.new()
terrainOnly.FilterType = Enum.RaycastFilterType.Include
terrainOnly.FilterDescendantsInstances = { workspace.Terrain }
terrainOnly.IgnoreWater = true
local function ground(x, z, from)
	local hit = workspace:Raycast(Vector3.new(x, from or 120, z), Vector3.new(0, -200, 0), terrainOnly)
	return hit and hit.Position.Y or 0, hit and hit.Material or nil
end
local function fromMap(px, py)
	return (px - 768) * 1.585, (py - 512) * 1.585
end
