-- Turbo Tides: tricks in the air. Press drift while flying and the vehicle flips or spins; finish the
-- trick before the wheels touch down and the landing gives a boost, a bigger one for two or three in a row.
-- Land halfway through and it is only a wobble. The turning is for show: the physics box underneath
-- stays level (CarPhysics), so no landing ever goes wrong for real.
--   local tricks = Tricks.new(model, stats)
--   tricks:press(car, steer, throttle)      -> true when a trick starts (nil: too low, or already busy)
--   local event, count = tricks:step(dt, car)    "done" (a trick finished), "land" (boost given), "bail"
--   local body = Tricks.body()              what the vehicle's pieces do (see below)
-- Which trick: steer for a spin that way, brake for a backflip, otherwise the vehicle's own special.
-- Doing the same one twice in one jump turns into a barrel roll or a flip, so combos look varied.
-- A Body plays any of these, and being hit by a power-up, on the pieces you see: the driver's device,
-- and everyone else's (VehicleView), each runs its own.
local Tricks = {}
Tricks.__index = Tricks

-- axis the body turns about, full turns (right-handed), seconds
local MOVES = {
	SpinL = { title = "360 SPIN!", axis = Vector3.yAxis, turns = 1, seconds = 0.56 },
	SpinR = { title = "360 SPIN!", axis = Vector3.yAxis, turns = -1, seconds = 0.56 },
	RollL = { title = "BARREL ROLL!", axis = Vector3.zAxis, turns = 1, seconds = 0.6 },
	RollR = { title = "BARREL ROLL!", axis = Vector3.zAxis, turns = -1, seconds = 0.6 },
	Front = { title = "FRONT FLIP!", axis = Vector3.xAxis, turns = -1, seconds = 0.66 },
	Back = { title = "BACKFLIP!", axis = Vector3.xAxis, turns = 1, seconds = 0.66 },
	-- what a power-up does to whoever it hits
	Dizzy = { axis = Vector3.yAxis, turns = 2, seconds = 1.15, slows = true, hop = 12 },
	Tumble = { axis = Vector3.xAxis, turns = 1, seconds = 0.95, slows = true, hop = 48 },
}
Tricks.Moves = MOVES

-- each vehicle's own special, when the driver isn't steering or braking
local SPECIAL = {
	Bubble = "Front",
	Riptide = "RollR",
	Breaker = "RollL",
	Swell = "Back",
	DuneHopper = "Back",
	Sandcastle = "SpinR",
	BigWave = "Back",
}

local BOOST = { 0.8, 1.3, 1.8 } -- seconds of boost for one, two, three or more tricks
local ENOUGH = 0.84 -- share of a trick that counts when the ground comes a moment early

function Tricks.new(model, s)
	return setmetatable({
		model = model,
		s = s,
		special = SPECIAL[model:GetAttribute("Class")] or "Front",
		move = nil, -- the one under way
		at = 0, -- seconds into it
		count = 0, -- finished this jump
		used = {}, -- moves done this jump
	}, Tricks)
end

-- seconds until the wheels would touch down if it did a trick now, from how high it is and how fast it
-- rises or falls
function Tricks.airLeft(car)
	local chassis = car.chassis
	local pos = chassis.Position
	local hit = workspace:Raycast(pos, Vector3.new(0, -120, 0), car.params)
	local ride = car.model:GetAttribute("RideHeight") or 2.5
	local high = if hit then math.max(0, hit.Distance - ride) else 60
	local g = workspace.Gravity * (1 - car:lift(true))
	local up = chassis.AssemblyLinearVelocity.Y
	return (up + math.sqrt(math.max(0, up * up + 2 * g * high))) / g
end

local function choose(self, steer, throttle)
	local name
	if steer > 0.3 then
		name = "SpinR"
	elseif steer < -0.3 then
		name = "SpinL"
	elseif throttle < -0.05 then
		name = if self.special == "Back" then "Front" else "Back"
	else
		name = self.special
	end
	-- the second of the same kind in one jump becomes another
	local other = { SpinR = "RollR", SpinL = "RollL", RollR = "Front", RollL = "Back", Front = "RollR", Back = "RollL" }
	for _ = 1, 3 do
		if not self.used[name] then
			break
		end
		name = other[name]
	end
	return name
end

function Tricks:press(car, steer, throttle)
	if self.move or car.grounded > 0 or car.dizzy then
		return nil
	end
	if Tricks.airLeft(car) < 0.3 then
		return nil -- too low to try
	end
	local name = choose(self, steer, throttle)
	self.move, self.at = name, 0
	self.used[name] = true
	car.floating = true -- tricks hang in the air a little longer
	return name
end

function Tricks:step(dt, car)
	local down = car.grounded >= 2
	local move = self.move and MOVES[self.move]
	if move then
		self.at += dt
		local finished = self.at >= move.seconds
		if finished or (down and self.at >= move.seconds * ENOUGH) then
			self.move = nil
			car.floating = false
			self.count += 1
			if not down then
				return "done", self.count, move.title
			end
		elseif down then
			self.move = nil
			self:clear(car)
			return "bail", 0
		end
	end
	if down and self.count > 0 then
		local count = self.count
		self:clear(car)
		car:boost(BOOST[math.min(count, #BOOST)])
		return "land", count, move and move.title
	end
	if down and next(self.used) then
		self:clear(car)
	end
	return nil
end

function Tricks:clear(car)
	self.move, self.count, self.used = nil, 0, {}
	car.floating = false
end

-- ───────────── the pieces you see ─────────────
local Body = {}
Body.__index = Body

function Tricks.body()
	return setmetatable({ move = nil, at = 0, settle = nil, cf = CFrame.identity, wobble = 0 }, Body)
end

function Body:play(name)
	if MOVES[name] then
		self.move, self.at, self.settle = MOVES[name], 0, nil
	end
end

-- the ground came too soon: swing the rest of the way round (or back), and wobble
function Body:land()
	if self.move and not self.move.slows and self.at < self.move.seconds * ENOUGH then
		local share = self.at / self.move.seconds
		self.settle = { move = self.move, from = self:angle(share), to = if share > 0.5 then 1 else 0, t = 0 }
		self.move = nil
		self.wobble = 1
	end
end

-- how much of the turn is done at a share of the time: starts and ends softly
function Body:angle(share)
	share = math.clamp(share, 0, 1)
	return share + 0.11 * -math.sin(2 * math.pi * share)
end

-- middle: the point it turns about, from the physics box's centre
function Body:step(dt, middle)
	local turn = nil
	if self.move then
		self.at += dt
		local share = self.at / self.move.seconds
		if share >= 1 then
			self.move = nil
		else
			local k = if self.move.slows then 1 - (1 - share) ^ 2.2 else self:angle(share) -- a hit spins fast, then slower
			turn = CFrame.fromAxisAngle(self.move.axis, k * self.move.turns * 2 * math.pi)
		end
	elseif self.settle then
		local s = self.settle
		s.t += dt
		local k = math.min(1, s.t / 0.16)
		if k >= 1 then
			self.settle = nil
		else
			turn = CFrame.fromAxisAngle(s.move.axis, (s.from + (s.to - s.from) * k) * s.move.turns * 2 * math.pi)
		end
	end
	if self.wobble > 0.01 then
		self.wobble *= math.exp(-5 * dt)
		self.clock = (self.clock or 0) + dt
		local shake = CFrame.Angles(0.06 * self.wobble * math.sin(self.clock * 31), 0, 0.16 * self.wobble * math.sin(self.clock * 23))
		turn = if turn then turn * shake else shake
	end
	if turn then
		self.cf = CFrame.new(middle) * turn * CFrame.new(-middle)
	else
		self.cf = CFrame.identity
	end
	return self.cf
end

return Tricks
