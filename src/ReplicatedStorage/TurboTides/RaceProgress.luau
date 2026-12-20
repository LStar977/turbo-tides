-- Turbo Tides: how far round the track a racer is, worked out from where their vehicle is. Every
-- point of the road, and of the sand shortcut, has a distance along the lap. A racer's progress is
-- the furthest point they have reached without cutting too much out, so running wide or taking the
-- inside of a bend over the grass still counts, and cutting across the infield does not.
-- The server counts laps with it; each player's screen uses it to point the way back.
--   local p = RaceProgress.new(track.progress)
--   p:update(position, os.clock())   as often as you like; a few times a second is enough
--   p.at        distance since the start, in road points (p.lap of them to a lap)
--   p.fine      the same, measured between points too: for telling who is just in front
--   p.off       studs from the middle of the nearest road or shortcut
--   p.cutSince  when they jumped too far ahead (nil when all is well); it counts again once they
--               are back where they left off
--   p.awaySince when they got too far from the track for it to count (nil when near it)
--   p:spot()    where to put them back: the last place they were properly on the track
local RaceProgress = {}
RaceProgress.__index = RaceProgress

local paths = {} -- each track's points, worked out once

local function pathOf(config)
	if paths[config] then
		return paths[config]
	end
	local road, sand = config.road, config.sand or {}
	local n = #road
	local p = { n = n, total = n + #sand, at = {}, pos = {}, half = {} }
	for i, q in ipairs(road) do
		p.pos[i] = Vector3.new(q[1], q[2], q[3])
		p.at[i] = i - 1
		p.half[i] = config.roadHalf
	end
	-- the shortcut covers the same part of the lap as the road it replaces
	for k, q in ipairs(sand) do
		p.pos[n + k] = Vector3.new(q[1], q[2], q[3])
		p.at[n + k] = config.leaves - 1 + (k - 1) * (config.joins - config.leaves) / (#sand - 1)
		p.half[n + k] = config.sandHalf
	end
	paths[config] = p
	return p
end

function RaceProgress.new(config)
	local path = pathOf(config)
	local self = setmetatable({ config = config, path = path, lap = path.n }, RaceProgress)
	self:reset()
	return self
end

-- on the grid, about to start
function RaceProgress:reset()
	self.at, self.fine = 0, 0
	self.off = 0
	self.index = nil
	self.spotIndex = nil
	self.cutSince = nil
	self.awaySince = nil
end

-- the nearest point of the track: close to the last one if the vehicle still is, otherwise anywhere
function RaceProgress:locate(pos)
	local p = self.path
	local x, z = pos.X, pos.Z
	local best, found = math.huge, nil
	local function try(i)
		local q = p.pos[i]
		local d = (q.X - x) ^ 2 + (q.Z - z) ^ 2
		if d < best then
			best, found = d, i
		end
	end
	local function around(i, reach)
		if i <= p.n then
			for k = i - reach, i + reach do
				try((k - 1) % p.n + 1)
			end
		else
			for k = math.max(p.n + 1, i - reach), math.min(p.total, i + reach) do
				try(k)
			end
		end
	end
	if self.index then
		around(self.index, 40)
	end
	if best > 80 ^ 2 then
		for i = 1, p.total, 6 do
			try(i)
		end
		around(found, 6)
	end
	self.index, self.off = found, math.sqrt(best)
	return found
end

-- how far ahead of a racer's progress a point of the lap is (below zero: behind it)
function RaceProgress:ahead(at)
	local gap = (at - self.at) % self.lap
	return if gap > self.lap / 2 then gap - self.lap else gap
end

function RaceProgress:update(pos, now)
	local c, p = self.config, self.path
	local i = self:locate(pos)
	if self.off > c.reach then
		self.awaySince = self.awaySince or now
		self.cutSince = nil
		return
	end
	self.awaySince = nil
	local gap = self:ahead(p.at[i])
	if gap > 0 then
		-- far ahead all at once: part of the lap was cut out. Joining the shortcut partway is fine,
		-- though: anyone past the split could have driven it from its start.
		local joins = i > p.n and self.at % self.lap >= c.leaves - 12
		if gap > c.skip and not joins then
			self.cutSince = self.cutSince or now
			return
		end
		-- a lap ends on the road, under the arch (or as soon as they are back on it)
		local crosses = math.floor((self.at + gap) / self.lap) > math.floor(self.at / self.lap)
		if not (crosses and self.off > c.lineReach) then
			self.at += gap
		end
	end
	self.cutSince = nil
	self.fine = self.at
	if self:ahead(p.at[i]) == 0 then
		local here = self:frame(i)
		self.fine += math.clamp((pos - here.Position):Dot(here.LookVector) / c.step, -0.5, 0.5)
	end
	-- remember the last good place, except around the jump, where a standing start is no use
	local on = self.off <= p.half[i] + 6
	if on and gap > -20 and not (i >= c.noSpot[1] and i <= c.noSpot[2]) then
		self.spotIndex = i
	end
end

-- a point of the track, facing along it
function RaceProgress:frame(i)
	local p = self.path
	local a, b
	if i <= p.n then
		a, b = p.pos[i], p.pos[i % p.n + 1]
	else
		a, b = p.pos[i], p.pos[math.min(i + 1, p.total)]
		if a == b then
			a, b = p.pos[i - 1], p.pos[i]
		end
	end
	local flat = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
	return CFrame.lookAt(p.pos[i], p.pos[i] + flat)
end

function RaceProgress:spot()
	return self.spotIndex and self:frame(self.spotIndex)
end

-- the nearest place to rejoin that still counts: from where they left off to a little ahead
function RaceProgress:rejoin(pos)
	local p = self.path
	local from = math.floor(self.at % self.lap)
	local best, found = math.huge, nil
	for k = 0, math.floor(self.config.skip * 0.7), 2 do
		local i = (from + k) % p.n + 1
		local q = p.pos[i]
		local d = (q.X - pos.X) ^ 2 + (q.Z - pos.Z) ^ 2
		if d < best then
			best, found = d, i
		end
	end
	return self:frame(found)
end

return RaceProgress
