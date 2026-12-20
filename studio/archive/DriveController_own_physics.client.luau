-- Turbo Tides: drives the vehicle the local player sits in. Arcade physics on the driver's
-- device, which owns the car's physics, so steering responds instantly:
-- - four raycast springs at the wheels hold the car up (a motorcycle has four too, close together,
--   and leans by tilting what you see)
-- - tire forces cancel sideways sliding, up to a friction limit; in a drift the car slides round
--   the turn at a set rate, and letting go of a long enough drift gives a short boost
-- - a tank turns by its tracks, even standing still
-- - the engine pushes along the car, fading out toward top speed; sand lowers top speed
-- - a stabiliser keeps the car level with the ground, and upright in the air
-- Controls: throttle and steering come from the VehicleSeat (keyboard, gamepad or touch);
-- drift = Space / A, back on your wheels (in a race: back on the track) = R / Y, get out = F / B,
-- horn = H / up on the D-pad. Driving into the sea puts you back too.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TT = ReplicatedStorage:WaitForChild("TurboTides")
local Stats = require(TT:WaitForChild("VehicleStats"))
local PathDriver = require(TT:WaitForChild("PathDriver"))
local VehicleFx = require(TT:WaitForChild("VehicleFx"))
local Visuals = require(TT:WaitForChild("VehicleVisuals"))
local VehicleAudio = require(TT:WaitForChild("VehicleAudio"))
local Mixer = require(TT:WaitForChild("Mixer"))
local SoundBank = require(TT:WaitForChild("SoundBank"))
local exitEvent = TT:WaitForChild("Remotes"):WaitForChild("ExitVehicle")
local hornEvent = TT:WaitForChild("Remotes"):WaitForChild("Horn")

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local CORNERS = { "FL", "FR", "RL", "RR" }

local active = nil -- the current drive session, or nil when on foot

local function clamp(x, a, b)
	return math.max(a, math.min(b, x))
end
local function lerp(a, b, t)
	return a + (b - a) * t
end

-- ───────────── HUD (a plain readout for tuning; the real HUD comes with the art pass) ─────────────
local function makeHud()
	local gui = Instance.new("ScreenGui")
	gui.Name = "TT_DriveHud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	local speed = Instance.new("TextLabel")
	speed.Name = "Speed"
	speed.AnchorPoint = Vector2.new(1, 1)
	speed.Position = UDim2.new(1, -24, 1, -24)
	speed.Size = UDim2.fromOffset(220, 64)
	speed.BackgroundTransparency = 1
	speed.Font = Enum.Font.GothamBlack
	speed.TextScaled = true
	speed.TextXAlignment = Enum.TextXAlignment.Right
	speed.TextColor3 = Color3.fromRGB(255, 255, 255)
	speed.TextStrokeTransparency = 0.4
	speed.Text = "0 km/h"
	speed.Parent = gui
	local drift = speed:Clone()
	drift.Name = "Drift"
	drift.Position = UDim2.new(1, -24, 1, -88)
	drift.Size = UDim2.fromOffset(220, 32)
	drift.Font = Enum.Font.GothamBold
	drift.TextColor3 = Color3.fromRGB(255, 210, 63)
	drift.Text = ""
	drift.Parent = gui
	local hint = speed:Clone()
	hint.Name = "Hint"
	hint.AnchorPoint = Vector2.new(0, 1)
	hint.Position = UDim2.new(0, 24, 1, -24)
	hint.Size = UDim2.new(1, -310, 0, 24) -- stops short of the speed readout; the text shrinks to fit
	hint.Font = Enum.Font.GothamBold
	hint.TextXAlignment = Enum.TextXAlignment.Left
	hint.TextStrokeTransparency = 0.5
	local UIS = game:GetService("UserInputService")
	if UIS.KeyboardEnabled then
		hint.Text = "W/S drive    A/D steer    Space drift    H horn    R reset    F get out    M music"
	elseif UIS.GamepadEnabled then
		hint.Text = "RT/LT drive    A drift    D-pad up horn    Y reset    B get out"
	else
		hint.Visible = false -- touch screens get on-screen buttons instead
	end
	hint.Parent = gui
	gui.Parent = player:WaitForChild("PlayerGui")
	return gui
end

-- ───────────── actions ─────────────
local function onDrift(_, state)
	if active then
		active.driftHeld = state == Enum.UserInputState.Begin
	end
	return Enum.ContextActionResult.Sink
end

local lastHonk = 0
local function onHorn(_, state)
	if active and state == Enum.UserInputState.Begin and os.clock() - lastHonk > 0.35 then
		lastHonk = os.clock()
		active.audio:honk()
		hornEvent:FireServer() -- so everybody else hears it
	end
	return Enum.ContextActionResult.Sink
end

-- stand the car up and stop it: in a race where it was last on the track, otherwise at a given
-- spot or where it is, facing the same way
local function respawn(se, spot)
	local chassis = se.chassis
	if chassis.Position.Y < 0 then
		Mixer.shot(SoundBank.Splash, chassis.Position, 1, 1)
	end
	Mixer.ui(SoundBank.Reset)
	local at = se.model:GetAttribute("TT_Respawn") or spot
	if not at then
		local look = chassis.CFrame.LookVector
		local flat = Vector3.new(look.X, 0, look.Z)
		local pos = chassis.Position + Vector3.new(0, 4, 0)
		at = CFrame.lookAt(pos, pos + (if flat.Magnitude > 0.1 then flat.Unit else Vector3.new(0, 0, -1)))
	end
	chassis.CFrame = at
	chassis.AssemblyLinearVelocity = Vector3.zero
	chassis.AssemblyAngularVelocity = Vector3.zero
	se.driftDir, se.driftTime, se.boostTime, se.flipTime = 0, 0, 0, 0
	se.auto = nil
end

local function onUpright(_, state)
	if active and state == Enum.UserInputState.Begin then
		respawn(active)
	end
	return Enum.ContextActionResult.Sink
end

local function onExit(_, state)
	-- the car brakes to a stop first; the physics step lets the driver out once it has
	if active and state == Enum.UserInputState.Begin then
		active.exiting = true
	end
	return Enum.ContextActionResult.Sink
end

-- ───────────── start and stop ─────────────
local function stopDriving()
	local se = active
	if not se then
		return
	end
	active = nil
	for _, vf in pairs(se.forces) do
		vf:Destroy()
	end
	se.fx:destroy()
	se.audio:destroy()
	se.align:Destroy()
	se.hud:Destroy()
	ContextActionService:UnbindAction("TT_Drift")
	ContextActionService:UnbindAction("TT_Upright")
	ContextActionService:UnbindAction("TT_Exit")
	ContextActionService:UnbindAction("TT_Horn")
	-- after getting out on purpose, stand beside the driver's door, still (this device owns the
	-- character, so it decides where the character ends up)
	local root = se.humanoid and se.humanoid.RootPart
	if se.exitSent and root and player.Character and se.seat.Parent then
		local seatCF = se.seat.CFrame
		local side = (se.model:GetAttribute("Width") or 6.4) / 2 + 2.4
		local pos = (seatCF * CFrame.new(-side, 1.5, 0)).Position
		local ahead = Vector3.new(seatCF.LookVector.X, 0, seatCF.LookVector.Z)
		player.Character:PivotTo(if ahead.Magnitude > 0.1 then CFrame.lookAt(pos, pos + ahead) else CFrame.new(pos))
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
	end
	if se.humanoid then
		se.humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
		camera.CameraSubject = se.humanoid
	end
	camera.CameraType = Enum.CameraType.Custom
	camera.FieldOfView = 70
end

local function startDriving(seat)
	stopDriving()
	local model = seat.Parent
	local chassis = model and model.PrimaryPart
	local s = model and Stats[model:GetAttribute("Class") or ""]
	if not chassis or not s then
		return
	end
	local se = {
		seat = seat,
		model = model,
		chassis = chassis,
		s = s,
		forces = {},
		mounts = {},
		comp = {},
		steer = 0,
		driftHeld = false,
		drifting = false,
		driftDir = 0, -- 1 = sliding round a right turn, -1 = a left one, 0 = not drifting
		driftTime = 0,
		boostTime = 0,
		grounded = 0,
		airTime = 0,
		safeTimer = 0,
		flipTime = 0,
		groundUp = Vector3.yAxis,
	}
	for _, corner in ipairs(CORNERS) do
		local mount = chassis:FindFirstChild("Mount" .. corner)
		local vf = Instance.new("VectorForce")
		vf.Name = "TT_Force" .. corner
		vf.Attachment0 = mount
		vf.RelativeTo = Enum.ActuatorRelativeTo.World
		vf.ApplyAtCenterOfMass = false
		vf.Force = Vector3.zero
		vf.Parent = chassis
		se.forces[corner] = vf
		se.mounts[corner] = mount
		se.comp[corner] = 0
	end
	se.ride = model:GetAttribute("RideHeight") or 2.5
	se.radius = model:GetAttribute("WheelRadius") or s.wheelRadius
	se.tankSteer = 0
	se.visual = Visuals.new(model, s)
	se.fx = VehicleFx.forVehicle(model, s)
	se.audio = VehicleAudio.new(model, s, true)
	se.charge = 0
	Mixer.shot(SoundBank.BodyHit[1], chassis, 0.3, 1.3) -- a clunk as the driver gets in
	local align = Instance.new("AlignOrientation")
	align.Name = "TT_Stabiliser"
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.AlignType = Enum.AlignType.PrimaryAxisParallel
	align.Attachment0 = chassis:FindFirstChild("Upright")
	align.PrimaryAxis = Vector3.yAxis
	align.Responsiveness = 6
	align.MaxTorque = 0
	align.Parent = chassis
	se.align = align

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { model, player.Character }
	params.IgnoreWater = true -- wheels find the sea floor, not the surface
	se.params = params
	-- what the camera must stay in front of: anything solid except vehicles and people
	local view = RaycastParams.new()
	view.FilterType = Enum.RaycastFilterType.Exclude
	view.FilterDescendantsInstances = { workspace:FindFirstChild("Vehicles"), player.Character }
	view.IgnoreWater = true
	se.view = view

	-- Space drifts while driving, so jumping out of the seat is off until you get out
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
	end
	se.humanoid = humanoid
	ContextActionService:BindAction("TT_Drift", onDrift, true, Enum.KeyCode.Space, Enum.KeyCode.ButtonA)
	ContextActionService:SetTitle("TT_Drift", "Drift")
	ContextActionService:BindAction("TT_Upright", onUpright, true, Enum.KeyCode.R, Enum.KeyCode.ButtonY)
	ContextActionService:SetTitle("TT_Upright", "Reset")
	ContextActionService:BindAction("TT_Exit", onExit, true, Enum.KeyCode.F, Enum.KeyCode.ButtonB)
	ContextActionService:SetTitle("TT_Exit", "Exit")
	ContextActionService:BindAction("TT_Horn", onHorn, true, Enum.KeyCode.H, Enum.KeyCode.DPadUp)
	ContextActionService:SetTitle("TT_Horn", "Horn")

	se.hud = makeHud()
	camera.CameraType = Enum.CameraType.Scriptable
	active = se
end

-- ───────────── physics, before each physics step ─────────────
local function boostLevelFor(s, driftTime)
	local level = 0
	for i, need in ipairs(s.boostCharge) do
		if driftTime >= need then
			level = i
		end
	end
	return level
end

local function physicsStep(dt)
	local se = active
	if not se or not se.chassis.Parent then
		return
	end
	local chassis, s, seat = se.chassis, se.s, se.seat
	local cf = chassis.CFrame
	local up, look, right = cf.UpVector, cf.LookVector, cf.RightVector
	local mass = chassis.AssemblyMass
	local mWheel = mass / 4
	local omega = 2 * math.pi * s.suspensionHz
	local k = mWheel * omega * omega
	local c = 2 * s.suspensionDamping * math.sqrt(k * mWheel)
	local rayLen = s.suspensionRest + se.radius
	local vel = chassis.AssemblyLinearVelocity
	local speed = vel:Dot(look) -- along the car; below zero when reversing
	local vFlat = vel - up * vel:Dot(up) -- along the ground, in any direction
	local flatSpeed = vFlat.Magnitude
	local throttle = seat.ThrottleFloat
	local steerIn = seat.SteerFloat
	-- test autopilot: follows the road or the sand shortcut (see PathDriver)
	local route = player:GetAttribute("TT_AutoDrive")
	if route then
		se.auto = se.auto or {}
		throttle, steerIn = PathDriver.drive(se.auto, route, chassis.Position, look, speed, s)
	end
	if se.exiting then
		throttle = if speed > 4 then -1 elseif speed < -4 then 1 else 0
		steerIn = 0
		if math.abs(speed) <= 4 and not se.exitSent then
			se.exitSent = true
			exitEvent:FireServer()
		end
	end
	-- held by the race (on the grid, and while the crowd celebrates a finish): brake to a stop
	local holding = se.model:GetAttribute("TT_Hold") == true
	if holding then
		throttle = if speed > 2 then -1 elseif speed < -2 then 1 else 0
		steerIn = 0
	end

	se.braking = holding or (throttle < -0.05 and speed > 2)
	se.throttle = throttle

	-- which wheels touch the ground, and whether it is sand
	local grounded, sandWheels = 0, 0
	local normalSum = Vector3.zero
	local hits = {}
	for _, corner in ipairs(CORNERS) do
		local result = workspace:Raycast(se.mounts[corner].WorldPosition, -up * rayLen, se.params)
		hits[corner] = result
		if result then
			grounded += 1
			normalSum += result.Normal
			if result.Material == Enum.Material.Sand then
				sandWheels += 1
			end
		end
	end
	se.grounded = grounded
	se.airTime = grounded > 0 and 0 or se.airTime + dt

	-- remember the last spot on solid ground, and go back there after falling off the world
	se.safeTimer += dt
	if grounded >= 3 and se.safeTimer > 0.5 and chassis.Position.Y > 2 then
		se.safeTimer = 0
		local flat = Vector3.new(look.X, 0, look.Z)
		if flat.Magnitude > 0.1 then
			se.lastSafe = CFrame.lookAt(chassis.Position, chassis.Position + flat.Unit)
		end
	end
	-- in the sea (sea level is 0), or off the world: back to the road
	if chassis.Position.Y < -1.5 and se.lastSafe then
		respawn(se, se.lastSafe + Vector3.new(0, 3, 0))
		return
	end
	-- upside down or on its side for two seconds: back on its wheels
	se.flipTime = if up.Y < 0.25 and flatSpeed < 12 then se.flipTime + dt else 0
	if se.flipTime > 2 then
		respawn(se)
		return
	end

	-- steering: the front wheels turn as far as this speed's turn rate allows, and follow the
	-- input smoothly
	local v = math.max(math.abs(speed), 1)
	local rate = lerp(s.turnRate, s.turnRateTop, clamp(v / s.topSpeed, 0, 1))
	local lock = math.min(s.steerLock, math.atan((se.model:GetAttribute("Wheelbase") or s.wheelbase) * rate / v))
	se.steer = lerp(se.steer, steerIn * lock, 1 - math.exp(-s.steerRate * dt))

	-- drift: press drift while steering at speed and the car slides round the turn by itself;
	-- steering into the slide tightens it and steering out of it widens it. Letting go gives a
	-- boost that grows with how long the slide lasted.
	if se.driftDir == 0 then
		if s.canDrift and se.driftHeld and math.abs(steerIn) > 0.3 and speed > s.topSpeed * s.driftMinSpeed and grounded >= 2 then
			se.driftDir = steerIn > 0 and 1 or -1
			se.driftTime = 0
		end
	elseif not se.driftHeld or throttle < -0.05 or flatSpeed < s.topSpeed * s.driftMinSpeed * 0.8 or se.airTime > 0.6 then
		local level = boostLevelFor(s, se.driftTime)
		if level > 0 then
			se.boostTime = s.boostLevels[level]
		end
		se.driftDir = 0
		se.driftTime = 0
	else
		se.driftTime += dt
	end
	local drifting = se.driftDir ~= 0
	se.drifting = drifting
	if se.boostTime > 0 then
		se.boostTime -= dt
	end
	local boosting = se.boostTime > 0
	local top = s.topSpeed * (boosting and s.boostMultiplier or 1)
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
		se.tankSteer = lerp(se.tankSteer, steerIn, 1 - math.exp(-s.steerRate * dt))
		local target = -se.tankSteer * lerp(s.turnRate, s.turnRateTop, clamp(math.abs(speed) / s.topSpeed, 0, 1))
		trackTurn = up * target
		local current = chassis.AssemblyAngularVelocity:Dot(up)
		local inertia = mass * (chassis.Size.X ^ 2 + chassis.Size.Z ^ 2) / 12
		chassis:ApplyAngularImpulse(up * (target - current) * inertia * (1 - math.exp(-7 * dt)))
	end

	-- the slide: turn the car at the drift's turn rate, and bend its path toward where the nose
	-- points (the slower the path bends, the wider the slide angle)
	local slidePush = Vector3.zero
	if drifting and grounded > 0 then
		local along = steerIn * se.driftDir -- 1 = steering into the slide, -1 = out of it
		local turnRate = if along >= 0
			then lerp(s.driftTurn, s.driftTurnTight, along)
			else lerp(s.driftTurn, s.driftTurnWide, -along)
		local target = -se.driftDir * turnRate -- turning right is clockwise seen from above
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

	for _, corner in ipairs(CORNERS) do
		local result = hits[corner]
		local force = Vector3.zero
		if result then
			local origin = se.mounts[corner].WorldPosition
			local dist = (origin - result.Position):Dot(up)
			local compression = clamp(rayLen - dist, 0, s.suspensionRest)
			se.comp[corner] = compression
			local pv = chassis:GetVelocityAtPosition(origin)
			local load = math.max(0, k * compression - c * pv:Dot(up))
			local limit = s.mu * load

			local fwd, side = look, right
			local front = corner:sub(1, 1) == "F"
			if front and not drifting and s.kind ~= "tank" then
				local turn = CFrame.fromAxisAngle(up, -se.steer)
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
				local tail = if front then 1 else lerp(s.rearGrip, 1, clamp(math.abs(speed) / (s.topSpeed * 0.55), 0, 1))
				local grip = s.grip * tail * lerp(1, s.sandGrip, sandWheels / 4)
				local sliding = pv:Dot(side)
				if trackTurn then
					sliding -= trackTurn:Cross(origin - chassis.Position):Dot(side)
				end
				sideways = side * clamp(-sliding * mWheel * grip, -limit, limit)
			end

			force = up * load + sideways + fwd * fLong
		else
			se.comp[corner] = 0
			if grounded == 0 and se.airTime > 0.04 then
				-- a little lift off the ground, so jumps hang longer
				force = Vector3.yAxis * mWheel * workspace.Gravity * (s.airLift or 0.36)
			end
		end
		se.forces[corner].Force = force
	end

	-- keep the car level with the ground it drives on, and upright in the air
	if grounded > 0 then
		se.groundUp = normalSum.Unit
		se.align.MaxTorque = mass * (if s.suspensionHz < 2 then 26 else 60) -- soft springs may sway
		if s.kind == "bike" then
			-- a motorcycle keeps its balance on slopes and uneven shoulders: it follows the ground
			-- uphill and down, but never tips sideways (the lean you see is added on top)
			local side = Vector3.new(-look.Z, 0, look.X)
			if side.Magnitude > 0.1 then
				side = side.Unit
				se.groundUp = (se.groundUp - side * se.groundUp:Dot(side)).Unit
			end
			se.align.MaxTorque = mass * 900
		end
	else
		se.groundUp = se.groundUp:Lerp(Vector3.yAxis, 1 - math.exp(-3 * dt))
		se.align.MaxTorque = mass * 220
	end
	se.align.PrimaryAxis = se.groundUp
	se.sandShare = sandWheels / 4
end

-- ───────────── wheels, HUD and camera, every rendered frame ─────────────
local function renderStep(dt)
	local se = active
	if not se or not se.chassis.Parent then
		return
	end
	local chassis, s = se.chassis, se.s
	local cf = chassis.CFrame
	local vel = chassis.AssemblyLinearVelocity
	local speed = vel:Dot(cf.LookVector)

	se.visual:update(dt, {
		speed = speed,
		steer = if s.kind == "tank" then se.tankSteer * 0.6 else se.steer,
		comp = se.comp,
		grounded = se.grounded > 0,
		yaw = chassis.AssemblyAngularVelocity:Dot(cf.UpVector),
		braking = se.braking,
	})
	se.fx:update(se.drifting, se.sandShare or 0, se.boostTime > 0, speed, se.grounded >= 2)
	se.audio:update(dt, {
		speed = speed,
		throttle = se.throttle or 0,
		drifting = se.drifting,
		boosting = se.boostTime > 0,
		sandShare = se.sandShare or 0,
		grounded = se.grounded > 0,
	})

	-- HUD
	local travel = Vector3.new(vel.X, 0, vel.Z)
	se.hud.Speed.Text = ("%d km/h"):format(math.floor(travel.Magnitude + 0.5))
	if se.drifting then
		local level = boostLevelFor(s, se.driftTime)
		if level > se.charge then
			Mixer.ui(SoundBank.Charge, 1, 0.84 + 0.16 * level) -- each light rings a little higher
		end
		se.charge = level
		se.hud.Drift.Text = "DRIFT " .. string.rep("●", level) .. string.rep("○", #s.boostCharge - level)
	elseif se.boostTime > 0 then
		se.hud.Drift.Text = "BOOST!"
		se.charge = 0
	else
		se.charge = 0
		se.hud.Drift.Text = ""
	end

	if player:GetAttribute("TT_CamOverride") then
		return -- the race's victory camera has the camera for now
	end

	-- chase camera: behind and above, swinging toward the direction of travel in a slide, and
	-- pulling back and widening with speed. It follows the car's position exactly (no lag that
	-- grows with speed) and smooths only its direction and height.
	local look = cf.LookVector
	local heading = Vector3.new(look.X, 0, look.Z)
	if heading.Magnitude < 0.1 then
		heading = Vector3.new(0, 0, -1)
	end
	heading = heading.Unit
	if travel.Magnitude > 10 and travel:Dot(heading) > 0 then
		heading = (heading + travel.Unit).Unit
	end
	local dir = se.camDir and se.camDir:Lerp(heading, 1 - math.exp(-6 * dt))
	se.camDir = if dir and dir.Magnitude > 0.01 then dir.Unit else heading
	local t = clamp(travel.Magnitude / s.topSpeed, 0, 1.3)
	local view = s.camera
	local height = cf.Position.Y + view.up + 1.5 * t
	se.camY = if se.camY then lerp(se.camY, height, 1 - math.exp(-10 * dt)) else height
	local pos = cf.Position - se.camDir * (view.back + 5 * t)
	local focus = cf.Position + se.camDir * 8 + Vector3.new(0, view.up * 0.45, 0)
	local eye = Vector3.new(pos.X, se.camY, pos.Z)
	-- never behind a wall: come forward to just in front of whatever is in the way
	local from = cf.Position + Vector3.new(0, 3, 0)
	local block = workspace:Raycast(from, eye - from, se.view)
	if block then
		local back = math.max(0, (block.Position - from).Magnitude - 1.2)
		eye = from + (eye - from).Unit * back
	end
	camera.CFrame = CFrame.lookAt(eye, focus)
	camera.FieldOfView = lerp(70, 85, clamp(t, 0, 1))
end

RunService.PreSimulation:Connect(physicsStep)
RunService.RenderStepped:Connect(renderStep)

-- ───────────── getting in and out ─────────────
local function onCharacter(character)
	stopDriving()
	local humanoid = character:WaitForChild("Humanoid")
	-- on a slow connection a vehicle can still be arriving on this device when its driver sits down:
	-- wait for the parts driving needs, as long as they stay in the seat
	local function board(seat)
		local model = seat.Parent
		local deadline = os.clock() + 20
		while os.clock() < deadline and humanoid.SeatPart == seat do
			local chassis = model and model.PrimaryPart
			local ready = chassis and chassis:FindFirstChild("Upright")
			for _, corner in ipairs(CORNERS) do
				ready = ready and chassis:FindFirstChild("Mount" .. corner)
			end
			if ready then
				if not active or active.seat ~= seat then
					startDriving(seat)
				end
				return
			end
			task.wait()
		end
	end
	local function onSeated(isSeated, seatPart)
		if isSeated and seatPart and seatPart:IsA("VehicleSeat") and seatPart.Name == "DriverSeat" then
			board(seatPart)
		else
			stopDriving()
		end
	end
	humanoid.Seated:Connect(onSeated)
	humanoid.Died:Connect(stopDriving)
	if humanoid.SeatPart then
		task.spawn(onSeated, true, humanoid.SeatPart)
	end
end
player.CharacterAdded:Connect(onCharacter)
if player.Character then
	onCharacter(player.Character)
end
