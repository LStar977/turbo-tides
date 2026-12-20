-- Turbo Tides: how a computer racer decides what to do with the wheel, the pedals and the drift
-- button. It follows the racing line (RaceLine), brakes for the bends ahead, slides through the long
-- ones for a boost, and moves over to pass anyone slower. What comes out is the same input a player
-- gives; CarPhysics does the rest. RivalPilot puts one in each computer racer's vehicle, and the test
-- autopilot (DriveController) borrows one for the player's.
--   local driver = RivalDriver.new(track.progress, "road" or "sand", traits)
--   local input = driver:decide(dt, car, pace, others)      -> { throttle, steer, drift }
-- traits: lane (studs they like to keep off the line), nerve (0..1: how fast they take bends), flair
-- (0..1: how often they drift), seed. others: { chassis, pos, vel, width, length } of every vehicle on
-- the track (car needs its width and length too). Read back: index (where on its route), off (studs from the middle of it), gone (points
-- covered so far), good (the last place it was properly on the road), blockedBy.
local RaceLine = require(script.Parent:WaitForChild("RaceLine"))

local RivalDriver = {}
RivalDriver.__index = RivalDriver

local STEP = 6 -- studs between the points of a route
local FLAT = Vector3.new(1, 0, 1)

local routes = {}
-- a route's points, the way across the road at each, the racing line, and how it bends
local function routeOf(name, config)
	if routes[name] then
		return routes[name]
	end
	local list, half, restart = {}, {}, {}
	local function add(points, from, to, width)
		for i = from, to do
			table.insert(list, points[i])
			table.insert(half, width)
			-- nobody is put back around the jump, where a standing start is no use
			table.insert(restart, points ~= config.road or i < config.noSpot[1] or i > config.noSpot[2])
		end
	end
	if name == "sand" then
		add(config.road, 1, config.leaves - 1, config.roadHalf)
		add(config.sand, 1, #config.sand, config.sandHalf)
		add(config.road, config.joins + 1, #config.road, config.roadHalf)
	else
		add(config.road, 1, #config.road, config.roadHalf)
	end
	local offsets = if name == "sand" then RaceLine.Sand else RaceLine.Road
	local n = #list
	assert(#offsets == n, "RaceLine does not fit the " .. name .. " route: run tools/racing_line.mjs")
	local r = { n = n, pos = {}, right = {}, line = offsets, half = half, room = {}, restart = restart, bend = {}, crest = {}, curve = {}, curves = {} }
	for i, p in ipairs(list) do
		r.pos[i] = Vector3.new(p[1], p[2], p[3])
		-- how far from the middle it may aim; over the jump, well inside the ramp
		r.room[i] = if restart[i] then half[i] - 4 else 13
	end
	local function wrap(i)
		return (i - 1) % n + 1
	end
	for i = 1, n do
		local d = (r.pos[wrap(i + 1)] - r.pos[wrap(i - 1)]) * FLAT
		r.right[i] = Vector3.new(-d.Z, 0, d.X).Unit
	end
	-- how sharply the racing line turns at each point: above zero to the right, 1 / radius
	local function onLine(i)
		i = wrap(i)
		return (r.pos[i] + r.right[i] * offsets[i]) * FLAT
	end
	for i = 1, n do
		local a, b, c = onLine(i - 3), onLine(i), onLine(i + 3)
		local ab, bc = b - a, c - b
		local turn = math.atan2(-ab:Cross(bc).Y, ab:Dot(bc))
		r.bend[i] = turn / ((ab.Magnitude + bc.Magnitude) / 2)
		-- where the road falls away over a crest, tires carry less and grip less
		local up, down = r.pos[i].Y - r.pos[wrap(i - 5)].Y, r.pos[wrap(i + 5)].Y - r.pos[i].Y
		r.crest[i] = math.max(0, (up - down) / (5 * STEP) ^ 2)
	end
	-- the curves: stretches that keep turning one way
	local open = nil
	for i = 1, n do
		local way = if math.abs(r.bend[i]) > 1 / 300 then math.sign(r.bend[i]) else 0
		if open and way ~= open.way then
			open.to = i - 1
			open = nil
		end
		if way ~= 0 and not open then
			open = { way = way, from = i, to = i, tightest = 0 }
			table.insert(r.curves, open)
		end
		if open then
			open.tightest = math.max(open.tightest, math.abs(r.bend[i]))
			r.curve[i] = #r.curves
		else
			r.curve[i] = 0
		end
	end
	if open then
		open.to = n
	end
	for k, c in ipairs(r.curves) do
		local long = (c.to - c.from) * STEP
		local radius = 1 / c.tightest
		-- long and even enough to slide through, with room after it to use the boost; never across
		-- the jump
		c.slide = long > 110 and radius > 70 and radius < 250
		for skip = 1, 2 do
			local after = r.curves[(k + skip - 1) % #r.curves + 1]
			local gap = ((after.from - c.to) % n) * STEP
			if gap < 170 and 1 / after.tightest < 130 then
				c.slide = false
			end
		end
		for i = c.from, c.to do
			if half[i] < config.roadHalf then
				c.slide = false -- not on the shortcut's sand
			end
			if (r.pos[i] - Vector3.new(config.road[config.joins + 10][1], r.pos[i].Y, config.road[config.joins + 10][3])).Magnitude < 190 then
				c.slide = false
			end
		end
	end
	routes[name] = r
	return r
end

function RivalDriver.new(config, name, traits)
	local self = setmetatable({
		config = config,
		route = routeOf(name, config),
		traits = traits,
		rng = Random.new(traits.seed or 1),
		index = nil,
		gone = 0,
		shift = 0, -- how far off the racing line it is aiming, now
		plans = {}, -- curve number -> whether to slide through it this time
		clock = 0,
		slowFor = 0,
		backFor = 0,
	}, RivalDriver)
	return self
end

function RivalDriver:locate(pos)
	local r = self.route
	local best, found = math.huge, nil
	local function try(i)
		i = (i - 1) % r.n + 1
		local q = r.pos[i]
		local d = (q.X - pos.X) ^ 2 + (q.Z - pos.Z) ^ 2
		if d < best then
			best, found = d, i
		end
	end
	if self.index then
		for k = -8, 26 do
			try(self.index + k)
		end
	end
	if best > 90 ^ 2 then
		for i = 1, r.n do
			try(i)
		end
	end
	if self.index then
		self.gone += (found - self.index + r.n / 2) % r.n - r.n / 2
	end
	self.index = found
	self.off = math.sqrt(best)
	if self.off < r.half[found] and r.restart[found] then
		self.good = found
	end
	return found
end

-- a point of its route, facing along it
function RivalDriver:frame(i)
	local r = self.route
	local right = r.right[i]
	return CFrame.lookAt(r.pos[i], r.pos[i] + Vector3.new(right.Z, 0, -right.X))
end

-- after being put somewhere else
function RivalDriver:relocate()
	self.index = nil
	self.slowFor, self.backFor, self.sliding = 0, 0, nil
end

function RivalDriver:planFor(curve)
	if curve == 0 then
		return false
	end
	local plan = self.plans[curve]
	if plan == nil then
		plan = self.route.curves[curve].slide and self.rng:NextNumber() < self.traits.flair
		self.plans[curve] = plan
	end
	return plan
end

function RivalDriver:decide(dt, car, pace, others)
	self.clock += dt
	local r, s, t = self.route, car.s, self.traits
	local chassis = car.chassis
	local pos, vel = chassis.Position, chassis.AssemblyLinearVelocity
	local nose = chassis.CFrame.LookVector * FLAT
	if nose.Magnitude < 0.1 then
		return { throttle = 0.5, steer = 0 }
	end
	nose = nose.Unit
	local speed = car.speed
	local v = math.max(math.abs(speed), 8)
	local top = s.topSpeed * pace
	local i = self:locate(pos)
	local right = r.right[i]
	local ahead = Vector3.new(right.Z, 0, -right.X)
	local side = (pos - r.pos[i]):Dot(right)
	local half = r.room[i]
	local function at(studs)
		return (i + math.floor(studs / STEP) - 1) % r.n + 1
	end

	-- ── who is in the way?
	local cap = math.huge
	local passTo, blockedBy = nil, nil
	local from, upto = -math.huge, math.huge -- how far across it may go without squeezing anyone beside it
	for _, o in ipairs(others) do
		if o.chassis ~= chassis then
			local to = o.pos - pos
			local far = to:Dot(ahead)
			local closing = speed - o.vel:Dot(ahead)
			if far > 7 and far < 12 + v * (if closing > 45 then 1.4 else 0.75) and math.abs(to.Y) < 12 then
				local across = to:Dot(right)
				-- the faster it comes up on them, the more room it gives: most of all for a car that has
				-- stopped (a finisher being cheered, say)
				local room = (o.width + car.width) / 2 + 1.4 + math.clamp((closing - 15) / 20, 0, 4)
				if closing > 1 and math.abs(across) < room and far / closing < 2.4 then
					-- coming up behind: go round on the side with space, the nearer one first
					local theirs = side + across
					local choices = { theirs - room - 1, theirs + room + 1 }
					if math.abs(choices[2] - side) < math.abs(choices[1] - side) then
						choices[1], choices[2] = choices[2], choices[1]
					end
					for _, c in ipairs(choices) do
						if math.abs(c) <= half and not passTo then
							local free = true
							for _, q in ipairs(others) do
								if q ~= o and q.chassis ~= chassis then
									local d = q.pos - pos
									local f, a = d:Dot(ahead), side + d:Dot(right)
									if f > -8 and f < far + 10 and math.abs(a - c) < (q.width + car.width) / 2 then
										free = false
									end
								end
							end
							if free then
								passTo = c
							end
						end
					end
					if not passTo and far < 8 + closing * 0.7 + 10 then
						cap = math.min(cap, o.vel:Dot(ahead) + 4) -- boxed in: wait behind
						blockedBy = o
					end
				end
			end
			-- side by side, even just overlapping: their part of the road is theirs
			local across = to:Dot(right)
			local room = (o.width + car.width) / 2 + 1.2 + math.clamp((closing - 30) / 30, 0, 2)
			local long = (o.length + car.length) / 2 + 3
			if far > -long and far < long + math.max(closing, 0) * 0.35 and math.abs(across) < room + 12 and math.abs(to.Y) < 12 then
				if across < 0 then
					from = math.max(from, side + across + room)
				else
					upto = math.min(upto, side + across - room)
				end
			end
		end
	end
	self.blockedBy = blockedBy
	if passTo then
		self.passTo, self.passUntil = math.clamp(passTo, -half, half), self.clock + 0.55
	elseif self.passUntil and self.clock > self.passUntil then
		self.passTo = nil
	end

	-- ── where to aim: a point down the road, on the racing line or beside it
	local reach = math.clamp(v * (if self.sliding then 0.5 else 0.42), 18, 64)
	-- well off the line: come back to it gently, not straight across the road
	reach += 1.1 * math.clamp(math.abs(side - r.line[i] - self.shift) - 6, 0, 45)
	local j = at(reach)
	local own = t.lane + 1.6 * math.sin(self.clock * 0.35 + t.seed)
	local want = if self.passTo then self.passTo - r.line[j] else own
	local rate = if self.passTo then 26 else 9
	self.shift += math.clamp(want - self.shift, -rate * dt, rate * dt)
	local aimSide = r.line[j] + self.shift
	aimSide = if from > upto then (from + upto) / 2 else math.clamp(aimSide, from, upto)
	aimSide = math.clamp(aimSide, -r.room[j], r.room[j])
	self.aimSide = aimSide
	local aim = (r.pos[j] + r.right[j] * aimSide - pos) * FLAT
	if aim.Magnitude < 1 then
		return { throttle = 0.6, steer = 0 }
	end
	local away = aim.Magnitude
	aim = aim.Unit

	-- ── the pedals: the fastest it can go now and still make every bend ahead
	local courage = 0.74 + 0.08 * t.nerve
	local slideTurn = math.min(s.driftTurnTight * 0.72, s.driftGrip * 0.46) -- how fast a slide can really turn
	local w0, w1 = s.turnRate * courage, s.turnRateTop * courage
	local limit = math.huge
	local calm = s.canDrift and car.boostTime <= 0 and speed < top * 1.04 -- no slides while a boost carries it: it would run wide
	local brake = s.brakeDecel * 1.25
	for d = 6, v * 1.7 + 20, 12 do
		local q = at(d)
		local b = math.abs(r.bend[q])
		if b > 1 / 600 then
			local radius = 1 / b
			local corner = radius * w0 / (1 + radius * (w0 - w1) / top)
			corner *= math.sqrt(math.clamp(1 - 2.5 * r.crest[q] * corner * corner / workspace.Gravity, 0.55, 1))
			if calm and self:planFor(r.curve[q]) then
				corner = math.max(corner, radius * slideTurn)
			end
			limit = math.min(limit, math.sqrt(math.max(d - 12, 0) * brake + corner * corner))
		end
	end
	limit = math.min(limit, cap)
	local throttle = if speed > limit + 7 then -1 elseif speed > limit then 0 else 1

	-- ── sliding: start where a planned curve starts, steer by where the car is really heading, and
	-- let go when the curve opens up
	local flat = vel * FLAT
	local drift, steer = false, nil
	local here = r.curve[at(v * 0.34)] -- a slide takes a moment to bite: begin a little before the curve
	if self.sliding then
		local c = self.sliding
		local next1, next2 = r.bend[at(v * 0.3)], r.bend[at(v * 0.55)]
		local turning = (next1 + next2) / 2 * c.way * v -- how fast the road keeps turning its way
		local long = self.clock - c.since
		if turning < s.driftTurnWide * 0.95 or speed > limit + 14 or long > s.boostCharge[3] + 0.5 or car.grounded < 2 or math.abs(side) > r.half[i] + 2 or (long > 0.35 and car.driftDir == 0) then
			self.sliding = nil
		end
	elseif here ~= 0 and calm and car.grounded >= 3 and speed > top * 0.5 and not self.passTo and self:planFor(here) then
		local c = r.curves[here]
		local need = math.abs(r.bend[at(v * 0.55)]) * v
		local left = (c.to - i) * STEP / v -- seconds of curve to go
		-- a gentle bend is quicker driven than slid: a slide would turn too much for it
		if need > s.driftTurnWide + (s.driftTurn - s.driftTurnWide) * 0.5 and left > 0.75 and speed < limit + 8 then
			self.sliding = { way = c.way, since = self.clock }
		end
	end
	if self.sliding then
		drift = true
		local way = self.sliding.way
		if car.driftDir == 0 then
			steer = way -- into the turn, to begin the slide
		elseif flat.Magnitude > 5 then
			local heading = flat.Unit
			local angle = math.atan2(-heading:Cross(aim).Y, heading:Dot(aim))
			local turn = 2 * flat.Magnitude * math.sin(angle) / away * way -- how fast its path should turn
			-- the path only follows the nose by the angle of the slide: aim the nose for that angle
			local slip = math.atan2(-heading:Cross(nose).Y, heading:Dot(nose)) * way
			local wanted = math.asin(math.clamp(turn / s.driftGrip, -0.2, 0.8))
			local spin = turn + 3.2 * (wanted - slip)
			local x = if spin >= s.driftTurn
				then (spin - s.driftTurn) / (s.driftTurnTight - s.driftTurn)
				else (spin - s.driftTurn) / (s.driftTurn - s.driftTurnWide)
			steer = math.clamp(x, -1, 1) * way
		end
		throttle = 1
	end
	if not steer then
		local angle = math.atan2(-nose:Cross(aim).Y, nose:Dot(aim)) -- above zero: to the right
		local most = s.turnRate + (s.turnRateTop - s.turnRate) * math.clamp(v / top, 0, 1)
		steer = math.clamp(2 * v * math.sin(angle) / away / most, -1, 1)
		if math.abs(angle) > 0.42 and speed > 75 then
			throttle = math.min(throttle, 0) -- pointing well off course: get the nose round first
		end
		if math.abs(angle) > 1.9 then
			steer = math.sign(angle) -- facing the wrong way: turn round
		end
	end
	-- forget the plan for curves well behind, so each lap is different
	local behind = r.curve[(i - 30 - 1) % r.n + 1]
	if behind ~= 0 and behind ~= r.curve[i] then
		self.plans[behind] = nil
	end

	-- ── nose against something: back away for a moment
	self.slowFor = if math.abs(speed) < 6 and throttle > 0 then self.slowFor + dt else math.max(0, self.slowFor - dt * 2)
	if self.backFor > 0 then
		self.backFor -= dt
		return { throttle = -1, steer = -math.sign(steer), drift = false }
	elseif self.slowFor > 1.3 then
		self.backFor, self.slowFor = 0.9, 0
	end
	return { throttle = throttle, steer = steer, drift = drift }
end

return RivalDriver
