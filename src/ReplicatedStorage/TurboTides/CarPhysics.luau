-- Turbo Tides: how a vehicle drives. The same arcade physics for everyone: a player's own device runs
-- it for the vehicle they sit in (DriveController) and for the computer racers around them, and the
-- server for the rivals farther away (RivalPilot), so rivals speed up, slide, jump and bump exactly
-- like players do.
-- - four raycast springs at the wheels hold the car up (a motorcycle has four too, close together,
--   and leans by tilting what you see)
-- - tire forces cancel sideways sliding, up to a friction limit; in a drift the car slides round
--   the turn at a set rate, and letting go of a long enough drift gives a short boost
-- - a tank turns by its tracks, even standing still
-- - the engine pushes along the car, fading out toward top speed; sand lowers top speed
-- - a stabiliser keeps the car level with the ground, and upright in the air, where steering still bends
--   its path a little
-- - arrows on the road (parts named BoostPad) give whoever drives over them a boost
-- - a bump from another vehicle pushes the car along or aside, but hardly turns it round
-- - car:boost(seconds) gives a boost (drifts, tricks and the turbo power-up all end in one), and
--   car:hit(seconds, hop) is what a power-up does: no control for a moment, and a good deal slower
--   local car = CarPhysics.new(model, stats, { things its wheels should not stand on }, direct)
--   car:step(dt, { throttle, steer, drift, hold, pace })   before every physics step
-- direct: for the server. Pushes and steadies the vehicle itself instead of through VectorForces and
-- an AlignOrientation, whose changing values would be sent to every player sixty times a second.
-- pace (1 = as built) makes a rival a little faster or slower. Read back: speed, steer, comp (how far
-- each spring is pressed), grounded (wheels), airTime, sandShare, drifting, driftTime, boostTime,
-- flipTime, braking.
local CarPhysics = {}
CarPhysics.__index = CarPhysics

local CORNERS = { "FL", "FR", "RL", "RR" }

local PAD_BOOST = 0.3 -- seconds, renewed for as long as a wheel is on one
local PAD_PUSH, PAD_TOP = 80, 1.06 -- and a shove, studs per second every second, up to a little over its
-- top speed: what gets a tank up a ramp
local AIR_STEER = 42 -- studs per second, every second, sideways

local function clamp(x, a, b)
	return math.max(a, math.min(b, x))
end
local function lerp(a, b, t)
	return a + (b - a) * t
end

function CarPhysics.new(model, s, ignore, direct)
	local chassis = model.PrimaryPart
	local self = setmetatable({
		model = model,
		chassis = chassis,
		s = s,
		direct = direct,
		forces = {},
		mounts = {},
		comp = {},
		speed = 0,
		steer = 0,
		tankSteer = 0,
		drifting = false,
		driftDir = 0, -- 1 = sliding round a right turn, -1 = a left one, 0 = not drifting
		driftTime = 0,
		boostTime = 0,
		floating = false, -- doing a trick (Tricks): it hangs in the air a little longer
		dizzy = nil, -- seconds left without control, after a hit
		grounded = 0,
		airTime = 0,
		flipTime = 0,
		sandShare = 0,
		braking = false,
		groundUp = Vector3.yAxis,
		bumpedAt = -1,
		radius = model:GetAttribute("WheelRadius") or s.wheelRadius,
		wheelbase = model:GetAttribute("Wheelbase") or s.wheelbase,
	}, CarPhysics)
	for _, corner in ipairs(CORNERS) do
		local mount = chassis:FindFirstChild("Mount" .. corner)
		if not direct then
			local vf = Instance.new("VectorForce")
			vf.Name = "TT_Force" .. corner
			vf.Attachment0 = mount
			vf.RelativeTo = Enum.ActuatorRelativeTo.World
			vf.ApplyAtCenterOfMass = false
			vf.Force = Vector3.zero
			vf.Parent = chassis
			self.forces[corner] = vf
		end
		self.mounts[corner] = mount
		self.comp[corner] = 0
	end
	-- how fast it turns back upright; a motorcycle's nose must follow the road over a crest, or its
	-- front wheel lifts off and cannot steer
	self.steadiness = if s.kind == "bike" then 25 else 6
	if not direct then
		local align = Instance.new("AlignOrientation")
		align.Name = "TT_Stabiliser"
		align.Mode = Enum.OrientationAlignmentMode.OneAttachment
		align.AlignType = Enum.AlignType.PrimaryAxisParallel
		align.Attachment0 = chassis:FindFirstChild("Upright")
		align.PrimaryAxis = Vector3.yAxis
		align.Responsiveness = self.steadiness
		align.MaxTorque = 0
		align.Parent = chassis
		self.align = align
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.IgnoreWater = true -- wheels find the sea floor, not the surface
	params.CollisionGroup = chassis.CollisionGroup -- and don't climb over people
	self.params = params
	self.touch = chassis.Touched:Connect(function(part)
		if part.Name == "Chassis" then
			self.bumpedAt = os.clock()
		end
	end)
	return self
end

function CarPhysics:destroy()
	self.touch:Disconnect()
	for _, vf in pairs(self.forces) do
		vf:Destroy()
	end
	if self.align then
		self.align:Destroy()
	end
end

-- forget slides and boosts (after being put somewhere else)
function CarPhysics:calm()
	self.driftDir, self.driftTime, self.boostTime, self.flipTime = 0, 0, 0, 0
	self.drifting, self.floating, self.dizzy = false, false, nil
end

function CarPhysics:boost(seconds)
	self.boostTime = math.max(self.boostTime, seconds)
end

-- a turbo soda: a long boost that starts with a kick
function CarPhysics:turbo()
	self.dizzy = nil
	self:boost(2.4)
	local chassis = self.chassis
	local look = chassis.CFrame.LookVector
	local short = self.s.topSpeed * self.s.boostMultiplier - chassis.AssemblyLinearVelocity:Dot(look)
	chassis:ApplyImpulse(look * chassis.AssemblyMass * math.clamp(short, 0, 45))
end

-- hop: how fast it is thrown upward, studs per second
function CarPhysics:hit(seconds, hop)
	self.dizzy = seconds
	self.driftDir, self.driftTime, self.boostTime = 0, 0, 0
	self.drifting = false
	if hop and hop > 0 then
		self.chassis:ApplyImpulse(Vector3.yAxis * self.chassis.AssemblyMass * hop)
	end
end

-- the share of its weight that is taken off in the air: more during a trick, so there is time for it
function CarPhysics:lift(floating)
	return (self.s.airLift or 0.36) + (if floating or self.floating then 0.26 else 0)
end

-- which boost a drift of this length has earned: 0 (none) to 3
function CarPhysics.boostLevel(s, driftTime)
	local level = 0
	for i, need in ipairs(s.boostCharge) do
		if driftTime >= need then
			level = i
		end
	end
	return level
end

function CarPhysics:step(dt, input)
	local chassis, s = self.chassis, self.s
	local cf = chassis.CFrame
	local up, look, right = cf.UpVector, cf.LookVector, cf.RightVector
	local mass = chassis.AssemblyMass
	local mWheel = mass / 4
	local omega = 2 * math.pi * s.suspensionHz
	local k = mWheel * omega * omega
	local c = 2 * s.suspensionDamping * math.sqrt(k * mWheel)
	if self.direct then
		c = math.min(c, 0.35 * mWheel / dt) -- when the server stutters, one long step must not overdo it
	end
	local rayLen = s.suspensionRest + self.radius
	local vel = chassis.AssemblyLinearVelocity
	local speed = vel:Dot(look) -- along the car; below zero when reversing
	self.speed = speed
	local vFlat = vel - up * vel:Dot(up) -- along the ground, in any direction
	local flatSpeed = vFlat.Magnitude
	local topSpeed = s.topSpeed * (input.pace or 1)
	local throttle, steerIn, slide = input.throttle, input.steer, input.drift
	if self.dizzy then
		self.dizzy = if self.dizzy > dt then self.dizzy - dt else nil
		throttle = if speed > topSpeed * 0.38 then -0.85 else 0.2
		steerIn, slide = steerIn * 0.12, false
	end
	-- held by the race (on the grid, and while the crowd celebrates a finish): brake to a stop
	local holding = input.hold
	if holding then
		throttle = if speed > 2 then -1 elseif speed < -2 then 1 else 0
		steerIn = 0
	end
	self.braking = holding or (throttle < -0.05 and speed > 2)

	-- which wheels touch the ground, and whether it is sand
	local grounded, sandWheels, onPad = 0, 0, false
	local normalSum = Vector3.zero
	local hits = {}
	for _, corner in ipairs(CORNERS) do
		local result = workspace:Raycast(self.mounts[corner].WorldPosition, -up * rayLen, self.params)
		hits[corner] = result
		if result then
			grounded += 1
			normalSum += result.Normal
			if result.Material == Enum.Material.Sand then
				sandWheels += 1
			elseif result.Instance.Name == "BoostPad" and not holding then
				onPad = true
			end
		end
	end
	if onPad then
		self:boost(PAD_BOOST)
		if speed < topSpeed * PAD_TOP then
			chassis:ApplyImpulse(look * mass * PAD_PUSH * dt)
		end
	end
	self.grounded = grounded
	self.airTime = if grounded > 0 then 0 else self.airTime + dt
	-- how long it has lain (or slid along) on its side or roof
	self.flipTime = if up.Y < 0.25 then self.flipTime + dt else 0

	-- steering: the front wheels turn as far as this speed's turn rate allows, and follow the
	-- input smoothly
	local v = math.max(math.abs(speed), 1)
	local rate = lerp(s.turnRate, s.turnRateTop, clamp(v / topSpeed, 0, 1))
	local lock = math.min(s.steerLock, math.atan(self.wheelbase * rate / v))
	self.steer = lerp(self.steer, steerIn * lock, 1 - math.exp(-s.steerRate * dt))

	-- drift: press drift while steering at speed and the car slides round the turn by itself;
	-- steering into the slide tightens it and steering out of it widens it. Letting go gives a
	-- boost that grows with how long the slide lasted.
	if self.driftDir == 0 then
		if s.canDrift and slide and math.abs(steerIn) > 0.3 and speed > topSpeed * s.driftMinSpeed and grounded >= 2 then
			self.driftDir = if steerIn > 0 then 1 else -1
			self.driftTime = 0
		end
	elseif not slide or throttle < -0.05 or flatSpeed < topSpeed * s.driftMinSpeed * 0.8 or self.airTime > 0.6 then
		local level = CarPhysics.boostLevel(s, self.driftTime)
		if level > 0 then
			self:boost(s.boostLevels[level])
		end
		self.driftDir = 0
		self.driftTime = 0
	else
		self.driftTime += dt
	end
	local drifting = self.driftDir ~= 0
	self.drifting = drifting
	if self.boostTime > 0 then
		self.boostTime -= dt
	end
	local boosting = self.boostTime > 0
	local top = topSpeed * (if boosting then s.boostMultiplier else 1)
	local a0 = top * 1.83 / s.accelTime -- push at a standstill, fading to nothing at top speed
	if boosting then
		a0 *= 1.6
	end
	-- sand lowers top speed by the vehicle's sand factor
	local topHere = top * lerp(1, s.sandFactor, sandWheels / 4)

	-- a tank turns by its tracks: hold a turn rate, at a standstill too. Its tracks grip relative to
	-- that turn (below), so they push it round instead of holding it straight
	local trackTurn = nil
	if s.kind == "tank" and grounded > 0 then
		self.tankSteer = lerp(self.tankSteer, steerIn, 1 - math.exp(-s.steerRate * dt))
		local target = -self.tankSteer * lerp(s.turnRate, s.turnRateTop, clamp(math.abs(speed) / topSpeed, 0, 1))
		trackTurn = up * target
		local current = chassis.AssemblyAngularVelocity:Dot(up)
		local inertia = mass * (chassis.Size.X ^ 2 + chassis.Size.Z ^ 2) / 12
		chassis:ApplyAngularImpulse(up * (target - current) * inertia * (1 - math.exp(-7 * dt)))
	end

	-- the slide: turn the car at the drift's turn rate, and bend its path toward where the nose
	-- points (the slower the path bends, the wider the slide angle)
	local slidePush = Vector3.zero
	if drifting and grounded > 0 then
		local along = steerIn * self.driftDir -- 1 = steering into the slide, -1 = out of it
		local turnRate = if along >= 0
			then lerp(s.driftTurn, s.driftTurnTight, along)
			else lerp(s.driftTurn, s.driftTurnWide, -along)
		local target = -self.driftDir * turnRate -- turning right is clockwise seen from above
		local current = chassis.AssemblyAngularVelocity:Dot(up)
		local inertia = mass * (chassis.Size.X ^ 2 + chassis.Size.Z ^ 2) / 12
		chassis:ApplyAngularImpulse(up * (target - current) * inertia * (1 - math.exp(-s.driftResponse * dt)))
		local nose = look - up * look:Dot(up)
		if flatSpeed > 5 and nose.Magnitude > 0.1 then
			local dir = vFlat / flatSpeed
			nose = nose.Unit
			slidePush = (nose - dir * nose:Dot(dir)) * mass * flatSpeed * s.driftGrip - dir * mass * s.driftDrag
		end
	end

	-- in the air: steering pushes it sideways, and its nose follows its path
	if grounded == 0 and self.airTime > 0.04 and not holding then
		local across = Vector3.new(right.X, 0, right.Z)
		if across.Magnitude > 0.2 then
			chassis:ApplyImpulse(across.Unit * steerIn * AIR_STEER * mass * dt)
		end
		local target = -steerIn * AIR_STEER / math.max(flatSpeed, 45)
		local current = chassis.AssemblyAngularVelocity:Dot(up)
		local inertia = mass * (chassis.Size.X ^ 2 + chassis.Size.Z ^ 2) / 12
		chassis:ApplyAngularImpulse(up * (target - current) * inertia * (1 - math.exp(-5 * dt)))
	end

	-- just bumped by someone: take out most of the spin it gave, beyond what the wheels ask for
	if not drifting and not trackTurn and grounded > 0 and os.clock() - self.bumpedAt < 0.7 then
		local asked = -math.tan(self.steer) * speed / self.wheelbase
		local extra = chassis.AssemblyAngularVelocity:Dot(up) - asked
		if math.abs(extra) > 0.25 then
			local inertia = mass * (chassis.Size.X ^ 2 + chassis.Size.Z ^ 2) / 12
			chassis:ApplyAngularImpulse(up * (math.sign(extra) * 0.25 - extra) * inertia * (1 - math.exp(-28 * dt)))
		end
	end

	for _, corner in ipairs(CORNERS) do
		local result = hits[corner]
		local force = Vector3.zero
		if result then
			local origin = self.mounts[corner].WorldPosition
			local dist = (origin - result.Position):Dot(up)
			local compression = clamp(rayLen - dist, 0, s.suspensionRest)
			self.comp[corner] = compression
			local pv = chassis:GetVelocityAtPosition(origin)
			local load = math.max(0, k * compression - c * pv:Dot(up))
			local limit = s.mu * load

			local fwd, side = look, right
			local front = corner:sub(1, 1) == "F"
			if front and not drifting and s.kind ~= "tank" then
				local turn = CFrame.fromAxisAngle(up, -self.steer)
				fwd = turn * look
				side = turn * right
			end

			-- along the car: engine, brakes, reverse, rolling resistance
			local fLong
			if throttle > 0.05 then
				local vNow = if drifting then flatSpeed else math.max(speed, 0)
				fLong = mWheel * a0 * throttle * math.max(0, 1 - (vNow / topHere) ^ 2)
				if vNow > topHere then
					fLong = -mWheel * 40 * math.min(1, (vNow - topHere) / 10)
				end
			elseif throttle < -0.05 then
				if speed > 3 then
					fLong = mWheel * s.brakeDecel * (if holding then 1.8 else 1) * throttle
				else
					local vBack = math.max(-speed, 0)
					fLong = mWheel * a0 * 0.6 * throttle * math.max(0, 1 - (vBack / s.reverseSpeed) ^ 2)
				end
			else
				fLong = -math.sign(speed) * mWheel * s.rollDecel * math.min(1, math.abs(speed) / 4)
				if math.abs(speed) > topHere then
					fLong -= math.sign(speed) * mWheel * 30
				end
			end
			fLong = clamp(fLong, -limit * 1.2, limit * 1.2)

			-- sideways: grip cancels sliding quickly, up to the friction limit; in a drift the
			-- slide's push takes its place
			local sideways
			if drifting then
				sideways = slidePush / grounded
			else
				-- some cars have a looser tail at lower speeds (steady when fast), and some skate on sand
				local tail = if front then 1 else lerp(s.rearGrip, 1, clamp(math.abs(speed) / (topSpeed * 0.55), 0, 1))
				local grip = s.grip * tail * lerp(1, s.sandGrip, sandWheels / 4)
				local sliding = pv:Dot(side)
				if trackTurn then
					sliding -= trackTurn:Cross(origin - chassis.Position):Dot(side)
				end
				sideways = side * clamp(-sliding * mWheel * grip, -limit, limit)
			end

			force = up * load + sideways + fwd * fLong
		else
			self.comp[corner] = 0
			if grounded == 0 and self.airTime > 0.04 then
				-- a little lift off the ground, so jumps hang longer
				force = Vector3.yAxis * mWheel * workspace.Gravity * self:lift()
			end
		end
		if self.direct then
			-- (a motorcycle's springs push along its middle line: its balance is steady()'s work alone)
			local at = self.mounts[corner].WorldPosition
			if s.kind == "bike" then
				at -= right * self.mounts[corner].Position.X
			end
			chassis:ApplyImpulseAtPosition(force * dt, at)
		else
			self.forces[corner].Force = force
		end
	end

	-- keep the car level with the ground it drives on, and upright in the air
	local torque
	if grounded > 0 then
		self.groundUp = normalSum.Unit
		torque = mass * (if s.suspensionHz < 2 then 26 else 60) -- soft springs may sway
		if s.kind == "bike" then
			-- a motorcycle keeps its balance on slopes and uneven shoulders: it follows the ground
			-- uphill and down, but never tips sideways (the lean you see is added on top)
			local side = Vector3.new(-look.Z, 0, look.X)
			if side.Magnitude > 0.1 then
				side = side.Unit
				self.groundUp = (self.groundUp - side * self.groundUp:Dot(side)).Unit
			end
			torque = mass * 900
		end
	else
		self.groundUp = self.groundUp:Lerp(Vector3.yAxis, 1 - math.exp(-3 * dt))
		torque = mass * 220
	end
	if self.align then
		self.align.MaxTorque = torque
		self.align.PrimaryAxis = self.groundUp
	else
		self:steady(torque, dt)
	end
	self.sandShare = sandWheels / 4
end

-- the stabiliser's work, done by hand: turn toward the ground's up, no harder than torque
function CarPhysics:steady(torque, dt)
	local chassis = self.chassis
	local cf, size = chassis.CFrame, chassis.Size
	local mass, most = chassis.AssemblyMass, torque * dt
	-- the turn that would put it right: as an axis, as long as the angle (over the side when it lies
	-- flat on its roof)
	local lean = cf.UpVector:Cross(self.groundUp)
	local angle = math.atan2(lean.Magnitude, cf.UpVector:Dot(self.groundUp))
	lean = if lean.Magnitude > 0.01 then lean.Unit * angle elseif angle > 1 then cf.LookVector * angle else Vector3.zero
	local spin = chassis.AssemblyAngularVelocity
	local push = Vector3.zero
	for axis, long in pairs({ [cf.RightVector] = size.Z, [cf.LookVector] = size.X }) do
		local inertia = mass * (long ^ 2 + size.Y ^ 2) / 12
		-- (half of it each step: all at once makes a light vehicle shake itself over)
		push += axis * clamp((lean:Dot(axis) * self.steadiness - spin:Dot(axis)) * inertia * 0.5, -most, most)
	end
	chassis:ApplyAngularImpulse(push)
end

return CarPhysics
