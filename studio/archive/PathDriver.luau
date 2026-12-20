-- Turbo Tides: steers a car along a track's centreline, by aiming at a point ahead and easing off
-- for tight bends. Used by the test autopilot (the "TT_AutoDrive" attribute on a player: "road" or
-- "sand"), and meant for the AI racers later.
local Coast = require(script.Parent:WaitForChild("CoralCoast"))

local PathDriver = {}

local function list(points)
	local out = {}
	for i, p in ipairs(points) do
		out[i] = Vector3.new(p[1], p[2], p[3])
	end
	return out
end
local road, sand = list(Coast.Road), list(Coast.Sand)
local routes = { road = road }
do
	-- the shortcut route: road, then sand, then road again
	local r = {}
	for i = 1, Coast.SandLeaves - 1 do
		table.insert(r, road[i])
	end
	for _, p in ipairs(sand) do
		table.insert(r, p)
	end
	for i = Coast.SandJoins + 1, #road do
		table.insert(r, road[i])
	end
	routes.sand = r
end

-- state: a table kept between calls (remembers where on the route the car is)
-- returns throttle (-1..1) and steer (-1..1)
function PathDriver.drive(state, route, pos, look, speed, stats)
	local pts = routes[route] or road
	local n = #pts
	if state.route ~= route then
		state.route, state.i = route, nil -- each route numbers its points its own way
	end
	-- look near the last known point; after a teleport or a long detour, look everywhere
	if state.i then
		local q = pts[state.i]
		if (q.X - pos.X) ^ 2 + (q.Z - pos.Z) ^ 2 > 90 ^ 2 then
			state.i = nil
		end
	end
	local best, bi = math.huge, state.i or 1
	local span = if state.i then 30 else n
	for k = -5, span do
		local i = ((state.i or 1) + k - 1) % n + 1
		local d = (pts[i].X - pos.X) ^ 2 + (pts[i].Z - pos.Z) ^ 2
		if d < best then
			best, bi = d, i
		end
	end
	state.i = bi
	state.off = math.sqrt(best)
	local function ahead(studs)
		return pts[(bi + math.floor(studs / 6) - 1) % n + 1]
	end
	local reach = math.clamp(math.abs(speed) * 0.5, 20, 60)
	local to = ahead(reach) - pos
	local flat = Vector3.new(to.X, 0, to.Z)
	local nose = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 1 or nose.Magnitude < 0.1 then
		return 0.5, 0
	end
	flat, nose = flat.Unit, nose.Unit
	local angle = math.atan2(-nose:Cross(flat).Y, nose:Dot(flat)) -- above zero: the target is to the right
	-- turn rate needed to reach the point, as a share of the most this car can do at this speed
	local v = math.max(math.abs(speed), 8)
	local most = stats.turnRate + (stats.turnRateTop - stats.turnRate) * math.clamp(v / stats.topSpeed, 0, 1)
	local steer = math.clamp(2 * v * math.sin(angle) / reach / most, -1, 1)
	-- slow for the tightest bend within the next second and a half: the fastest this vehicle can go
	-- round a bend is where its turn rate just keeps up, with a little in hand
	local limit = math.huge
	local w0, w1 = stats.turnRate * 0.86, stats.turnRateTop * 0.86
	local function cornerSpeed(r)
		return r * w0 / (1 + r * (w0 - w1) / stats.topSpeed)
	end
	for s = 12, v * 1.5 + 18, 12 do
		local a, b, c = ahead(s - 12), ahead(s), ahead(s + 12)
		local ab, bc, ac = (b - a) * Vector3.new(1, 0, 1), (c - b) * Vector3.new(1, 0, 1), (c - a) * Vector3.new(1, 0, 1)
		local area = math.abs(ab:Cross(ac).Y) / 2
		if area > 0.5 then
			local r = ab.Magnitude * bc.Magnitude * ac.Magnitude / (4 * area)
			limit = math.min(limit, math.sqrt(math.max(s - 12, 0) * stats.brakeDecel * 1.4 + cornerSpeed(r) ^ 2))
		end
	end
	local throttle = if speed > limit + 6 then -0.7 elseif speed > limit then 0 else 1
	-- nose against a wall: back away, turning the nose toward the road, then go again
	local now = os.clock()
	if math.abs(speed) > 6 or not state.slowSince then
		state.slowSince = now
	end
	if state.backUntil and now < state.backUntil then
		return -1, -math.sign(steer)
	elseif now - state.slowSince > 1.6 then
		state.backUntil, state.slowSince = now + 1.1, nil
	end
	return throttle, steer
end

return PathDriver
