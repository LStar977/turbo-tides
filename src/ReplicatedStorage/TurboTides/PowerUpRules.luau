-- Turbo Tides: the numbers of a power-up race that the server (PowerUps) and every player's device
-- (PowerUpClient) share, so what you see is where things really are.
local PowerUpRules = {
	READY = 1.15, -- seconds the slot spins before a power-up can be used
	BOX = 2.9, -- a mystery bubble's radius
	SPLASH = 12, -- how far a water balloon's splash reaches
	STRIKE = 5, -- how near it must pass to burst on a vehicle (plus half the vehicle)
	PULL = 95, -- how fast a thrown balloon falls, studs per second every second
	TRAP = 3.4, -- a jellyfish's radius
	WAVE_SPEED = 43, -- road points a second (6 studs each)
	WAVE_LIFE = 7, -- seconds
}

PowerUpRules.Names = { balloon = "WATER BALLOON", shield = "BUBBLE SHIELD", turbo = "TURBO SODA", jelly = "JELLYFISH", wave = "TIDAL WAVE" }
PowerUpRules.Order = { "balloon", "shield", "turbo", "jelly", "wave" }

-- where the bubbles float: rows across the road, and across the sand shortcut
function PowerUpRules.boxes(track)
	local list = {}
	local function row(points, i, lanes, closed)
		local n = #points
		local function at(k)
			local p = points[if closed then (k - 1) % n + 1 else math.clamp(k, 1, n)]
			return Vector3.new(p[1], p[2], p[3])
		end
		local d = at(i + 1) - at(i - 1)
		local right = Vector3.new(-d.Z, 0, d.X).Unit
		for _, side in ipairs(lanes) do
			table.insert(list, at(i) + right * side + Vector3.new(0, 3.9, 0))
		end
	end
	for _, i in ipairs(track.power.road) do
		row(track.progress.road, i, { -18, -9, 0, 9, 18 }, true)
	end
	for _, i in ipairs(track.power.sand) do
		row(track.progress.sand, i, { -12, -4, 4, 12 }, false)
	end
	return list
end

-- a place on the road, between points too, facing along it
function PowerUpRules.wavePoint(track, f)
	local road = track.progress.road
	local n = #road
	local i = math.floor(f)
	local t = f - i
	local function at(k)
		local p = road[(k - 1) % n + 1]
		return Vector3.new(p[1], p[2], p[3])
	end
	local a, b, c = at(i), at(i + 1), at(i + 2)
	local here = a:Lerp(b, t)
	local way = (b - a):Lerp(c - b, t) * Vector3.new(1, 0, 1)
	return CFrame.lookAt(here, here + way)
end

return PowerUpRules
