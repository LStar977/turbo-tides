-- Turbo Tides: race settings for each track, and where its sounds come from. Laps are counted by how far
-- along the track's path a racer gets (RaceProgress). RaceConfig.Active is the track races run on.
local CoralCoastPath = require(script.Parent:WaitForChild("CoralCoast"))

local RaceConfig = {}

-- how players gather for a race (Lobby), in seconds
RaceConfig.Start = {
	places = 8, -- the most players in one race
	wait = 20, -- for friends, once the first one is in
	late = 8, -- the least that is left whenever somebody new gets in
	soon = 3, -- once there is nobody left to wait for
}

local function common(t)
	t.laps = 3
	t.finishHold = 7 -- seconds a finisher's car is held while the crowd celebrates
	t.endAfterWinner = 45 -- seconds after the winner finishes before the race ends for everyone
	return t
end

-- ───────────── Coral Coast ─────────────
do
	local C = CoralCoastPath
	local n, W = #C.Road, C.RoadWidth
	local step = C.RoadLength / n
	local function point(list, i, closed)
		i = if closed then (i - 1) % #list + 1 else math.clamp(i, 1, #list)
		local p = list[i]
		return Vector3.new(p[1], p[2], p[3])
	end
	local function heading(list, i, closed)
		local d = point(list, i + 1, closed) - point(list, i - 1, closed)
		return Vector3.new(d.X, 0, d.Z).Unit
	end
	-- a spot along the road measured from the line (negative is behind it)
	local function along(s)
		local f = s / step
		local i = math.floor(f)
		local t = f - i
		local d = heading(C.Road, i + 1, true):Lerp(heading(C.Road, i + 2, true), t).Unit
		return point(C.Road, i + 1, true):Lerp(point(C.Road, i + 2, true), t), d, Vector3.new(-d.Z, 0, d.X)
	end

	local line, fwd = point(C.Road, 1, true), heading(C.Road, 1, true)
	local plaza = line + Vector3.new(65, 0, -160) -- behind the grandstand, between the two start pads
	local coast = common({
		name = "Coral Coast",
		-- how laps are counted; distances are studs, except leaves, joins, skip and noSpot: road points
		-- (6 studs apart)
		progress = {
			road = C.Road,
			sand = C.Sand,
			step = step, -- studs between points
			leaves = C.SandLeaves,
			joins = C.SandJoins,
			roadHalf = W / 2,
			sandHalf = C.SandWidth / 2,
			reach = 110, -- how far from the middle of the road driving still counts
			skip = 150, -- the most of a lap (14%) anyone can cut out at once and still have it count
			lineReach = 50, -- how close to the finish arch a lap has to end
			noSpot = { C.SandJoins - 6, C.SandJoins + 30 }, -- the jump: nobody is put back here
		},
		-- rows of mystery bubbles in power-up races, by point (PowerUpRules)
		power = { road = { 72, 206, 332, 458, 578, 676, 796, 992 }, sand = { 96, 236 } },
		grid = {},
		-- the paddock behind the grandstand: a start pad for each kind of race, side by side; where players
		-- arrive on foot, a short walk in front of them; where vehicles picked in the menu are brought; and
		-- the seven that stand there for anyone to take
		pad = { center = plaza + Vector3.new(0, 0, -21), radius = 16 },
		powerPad = { center = plaza + Vector3.new(0, 0, 21) },
		spawn = plaza + Vector3.new(-62, 0, 0),
		spawns = {},
		slots = {},
		parking = {},
	})
	for k = 1, 8 do
		local row, col = (k - 1) // 2, (k - 1) % 2
		local p, d, r = along(-(16 + row * 18 + col * 9))
		local q = p + r * (if col == 0 then -11 else 11) -- at road level; RaceClient adds the vehicle's height
		coast.grid[k] = CFrame.lookAt(q, q + d)
	end
	-- the seven vehicles side by side, to the right of the pads as you arrive
	for k = 1, 7 do
		local p = plaza + Vector3.new(-80 + (k - 1) * 17, 0, 70)
		coast.parking[k] = CFrame.lookAt(p, p - Vector3.zAxis)
	end
	-- behind where players arrive, facing the signs over the pads
	for k = 1, 8 do
		local p = plaza + Vector3.new(-104, 0, 49 - (k - 1) * 14)
		coast.slots[k] = CFrame.lookAt(p, p + Vector3.xAxis)
	end
	for k = 1, 8 do
		local p = coast.spawn + Vector3.new(if k > 4 then -4 else 3, 0, ((k - 1) % 4 - 1.5) * 5)
		coast.spawns[k] = CFrame.lookAt(p, p + Vector3.xAxis)
	end
	-- where the place's sounds come from (AmbientSound); the shore points are where the ground dips
	-- under the sea
	local function beside(i, side)
		local p, d = point(C.Road, i, true), heading(C.Road, i, true)
		return p + Vector3.new(-d.Z, 0, d.X) * side
	end
	local function shore(...)
		local out = {}
		for k, p in ipairs({ ... }) do
			out[k] = Vector3.new(p[1], 1, p[2])
		end
		return out
	end
	local tunnelFrom, tunnelTo
	for k, s in ipairs(C.Sections) do
		if s.name == "tunnel" then
			tunnelFrom, tunnelTo = s.from, C.Sections[k + 1].from
		end
	end
	local tunnel = {}
	for i = tunnelFrom, tunnelTo, 4 do
		table.insert(tunnel, point(C.Road, i, true) + Vector3.new(0, 6, 0))
	end
	coast.sounds = {
		surf = shore({ -216, 601 }, { 73, 625 }, { 338, 605 }, { 560, 430 }, { 774, 569 }, { 1047, 456 }, { 997, 175 }, { 1150, -55 }, { 1183, -319 }, { 1166, -631 }, { -1169, 548 }, { -884, 580 }, { -647, 614 }),
		gulls = shore({ 73, 625 }, { 774, 569 }, { 1166, -631 }, { -647, 614 }),
		jungle = { beside(530, 45), beside(580, -45), beside(630, 45), beside(680, -45) },
		crowd = { Vector3.new(-230, 10, 396), Vector3.new(-125, 10, 396), Vector3.new(-25, 10, 396), Vector3.new(-190, 10, 502), Vector3.new(-70, 10, 502) }, -- the two stands
		tunnel = tunnel,
	}
	RaceConfig.CoralCoast = coast
end

RaceConfig.Active = RaceConfig.CoralCoast

return RaceConfig
