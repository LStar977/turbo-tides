-- Turbo Tides: a computer racer at the wheel. It joins a RivalDriver (what to do) to a CarPhysics (what
-- the vehicle then does) for one rival's vehicle, and puts it back on the track when it gets stuck or
-- lost. Near a player it runs on that player's device (RivalHost), next to the physics of their own
-- vehicle, so bumps push both ways and nobody is a split second behind where they look to be. Far from
-- everyone it runs on the server (RaceRivals), since a device only has the map around its player.
-- Off a jump it does a trick when there is time for one (Tricks), like a player would: the more flair, the
-- more often. announce(name) is called with each, so its device can tell the others.
-- Everything about a rival is written on its vehicle by the server (RaceRivals), as attributes: Route,
-- Lane, Nerve, Flair, Seed, Wait (how late it reacts to GO), Pace (how fast it goes, 1 = as built).
--   local pilot = RivalPilot.new(model, track.progress, onServer)     once RivalPilot.ready(model)
--   pilot:step(dt, RivalPilot.traffic(folder))                before every physics step
local CarPhysics = require(script.Parent:WaitForChild("CarPhysics"))
local RivalDriver = require(script.Parent:WaitForChild("RivalDriver"))
local Stats = require(script.Parent:WaitForChild("VehicleStats"))
local Tricks = require(script.Parent:WaitForChild("Tricks"))

local RivalPilot = {}
RivalPilot.__index = RivalPilot

-- every vehicle on the move, for the drivers to look out for
function RivalPilot.traffic(folder)
	local list = {}
	for _, model in ipairs(folder:GetChildren()) do
		local chassis = model.PrimaryPart
		if chassis and not chassis.Anchored then
			table.insert(list, {
				chassis = chassis,
				pos = chassis.Position,
				vel = chassis.AssemblyLinearVelocity,
				width = model:GetAttribute("Width") or 7,
				length = chassis.Size.Z + 2,
				human = model:GetAttribute("Rival") == nil,
			})
		end
	end
	return list
end

-- has everything driving needs arrived on this device?
function RivalPilot.ready(model)
	local chassis = model.PrimaryPart
	if not chassis or not chassis:FindFirstChild("Upright") or not Stats[model:GetAttribute("Class") or ""] then
		return false
	end
	for _, corner in ipairs({ "FL", "FR", "RL", "RR" }) do
		if not chassis:FindFirstChild("Mount" .. corner) then
			return false
		end
	end
	return true
end

function RivalPilot.new(model, config, onServer, announce)
	local s = Stats[model:GetAttribute("Class")]
	local self = setmetatable({
		model = model,
		s = s,
		onServer = onServer,
		bridge = model.PrimaryPart:FindFirstChild("TT_Bridge"),
		physics = CarPhysics.new(model, s, { model }, onServer),
		driver = RivalDriver.new(config, model:GetAttribute("Route") or "road", {
			lane = model:GetAttribute("Lane") or 0,
			nerve = model:GetAttribute("Nerve") or 0.5,
			flair = model:GetAttribute("Flair") or 0.5,
			seed = model:GetAttribute("Seed") or 1,
		}),
		tricks = Tricks.new(model, s),
		announce = announce,
		rng = Random.new((model:GetAttribute("Seed") or 1) + 5),
		hit = model:GetAttribute("Hit"),
		turbo = model:GetAttribute("Turbo"),
		free = 0, -- seconds since the race let go of it
		lostFor = 0,
		stuckFor = 0,
		reached = 0,
		putBacks = 0,
	}, RivalPilot)
	self.physics.width = math.max(model:GetAttribute("Width") or 7, 4)
	self.physics.length = model.PrimaryPart.Size.Z + 2
	return self
end

function RivalPilot:step(dt, others)
	local model, physics, driver = self.model, self.physics, self.driver
	local chassis = model.PrimaryPart
	if not chassis or chassis.Anchored then
		return
	end
	if self.bridge and self.bridge.Enabled and not self.onServer then
		self.bridge.Enabled = false -- this device has it now: no more help staying up (see RaceRivals)
	end
	local pace = model:GetAttribute("Pace") or 1
	self.free = if model:GetAttribute("TT_Hold") then 0 else self.free + dt
	local racing = self.free > (model:GetAttribute("Wait") or 0)
	local input = if racing then driver:decide(dt, physics, pace, others) else { throttle = 0, steer = 0, hold = true }
	input.pace = pace
	-- a turbo soda, or hit by a power-up?
	local turbo = model:GetAttribute("Turbo")
	if turbo ~= self.turbo then
		self.turbo = turbo
		physics:turbo()
	end
	local hit = model:GetAttribute("Hit")
	if hit ~= self.hit then
		self.hit = hit
		local move = Tricks.Moves[string.match(hit or "", "^%a+") or ""]
		if move and move.slows then
			physics:hit(move.seconds, move.hop)
			self.tricks:clear(physics)
		end
	end
	self:fly(dt)
	physics:step(dt, input)
	self.tricks:step(dt, physics)
	-- what this device needs to show it (VehicleView): pedals and boost
	local pedal = if input.hold then 0 else math.sign(input.throttle)
	if pedal ~= self.pedal then
		self.pedal = pedal
		model:SetAttribute("Throttle", pedal)
	end
	local boosting = physics.boostTime > 0
	if boosting ~= self.boosting then
		self.boosting = boosting
		model:SetAttribute("Boost", boosting)
	end
	-- upside down, in the sea, far off the road or getting nowhere: back onto the track
	if racing then
		self.lostFor = if driver.off > 70 then self.lostFor + dt else 0
		-- beside the road for long, with nobody there to see it
		self.wideFor = if driver.off > driver.route.half[driver.index or 1] + 4 then (self.wideFor or 0) + dt else 0
		if self.wideFor > 4 then
			local seen = false
			for _, o in ipairs(others) do
				seen = seen or (o.human and (o.pos - chassis.Position).Magnitude < 200)
			end
			if not seen then
				self.wideFor, self.lostFor = 0, math.huge
			end
		end
		if driver.gone > self.reached + 1 then
			self.reached, self.stuckFor = driver.gone, 0
		else
			self.stuckFor += dt
		end
		if physics.flipTime > 1.5 or chassis.Position.Y < -1.5 or self.lostFor > 2.5 or self.stuckFor > 4.5 then
			self:putBack(others)
		end
	end
end

-- in the air: time for a trick?
function RivalPilot:fly()
	local physics, tricks = self.physics, self.tricks
	if physics.airTime < 0.1 then
		self.tried = nil
		return
	end
	if tricks.move or self.tried == tricks.count then
		return -- busy, or already made up its mind about this one
	end
	self.tried = tricks.count
	local left = Tricks.airLeft(physics)
	if left < 0.78 or self.rng:NextNumber() > 0.3 + 0.65 * (self.model:GetAttribute("Flair") or 0.5) then
		return
	end
	local name = tricks:press(physics, self.rng:NextInteger(-1, 1), 1)
	if name then
		self.told = (self.told or math.floor(os.clock() * 10) % 1000) + 1
		local tag = name .. ":" .. self.told
		self.model:SetAttribute("Trick", tag)
		if self.announce then
			self.announce(self.model, tag)
		end
	end
end

function RivalPilot:putBack(others)
	local driver, chassis = self.driver, self.model.PrimaryPart
	local r = driver.route
	local i = driver.good or driver.index or 1
	local last = self.lastBack
	if last and self.free - last.at < 25 and math.abs((i - last.i + r.n / 2) % r.n - r.n / 2) < 15 then
		-- stopped twice by the same place: carry on from beyond it
		i = (i + 40 - 1) % r.n + 1
		while not r.restart[i] do
			i = i % r.n + 1
		end
	end
	-- wait for a gap, up to three seconds: not in front of anyone coming up fast
	self.gapSince = self.gapSince or self.free
	if self.free - self.gapSince < 3 then
		local spot, across = r.pos[i], r.right[i]
		local onward = Vector3.new(across.Z, 0, -across.X)
		for _, o in ipairs(others) do
			local to = spot - o.pos
			local behind = to:Dot(onward)
			if o.chassis ~= chassis and behind > -12 and behind < math.max(o.vel:Dot(onward), 0) * 1.7 + 12 and math.abs(to:Dot(across)) < 30 then
				return
			end
		end
	end
	self.gapSince = nil
	self.lastBack = { at = self.free, i = i }
	-- a little farther back if someone is in the way
	for _ = 1, 6 do
		local free = true
		for _, o in ipairs(others) do
			if o.chassis ~= chassis and (o.pos - r.pos[i]).Magnitude < 14 then
				free = false
			end
		end
		if free then
			break
		end
		i = (i - 4) % r.n + 1
	end
	local spot = driver:frame(i) + Vector3.new(0, (self.model:GetAttribute("RideHeight") or 2.5) + 0.8, 0)
	chassis.CFrame = spot
	chassis.AssemblyLinearVelocity = spot.LookVector * 45
	chassis.AssemblyAngularVelocity = Vector3.zero
	self.physics:calm()
	self.tricks:clear(self.physics)
	driver:relocate()
	self.reached, self.lostFor, self.stuckFor = driver.gone, 0, 0
	self.putBacks += 1
end

-- someone else takes over
function RivalPilot:destroy()
	self.physics:destroy()
	self.model:SetAttribute("Throttle", nil)
	self.model:SetAttribute("Boost", nil)
end

return RivalPilot
