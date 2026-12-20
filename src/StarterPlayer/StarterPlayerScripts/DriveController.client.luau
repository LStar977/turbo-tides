-- Turbo Tides: drives the vehicle the local player sits in: controls, camera, speed readout, and
-- getting in and out. The driving itself is CarPhysics, run here on the driver's own device (which
-- owns the car's physics), so steering responds instantly.
-- Controls: throttle and steering come from the VehicleSeat (keyboard, gamepad or touch);
-- drift = Space / A, back on your wheels (in a race: back on the track) = R / Y, get out = F / B,
-- horn = H / up on the D-pad. Driving into the sea puts you back too. Pressing drift in the air does a
-- trick (Tricks), and landing it gives a boost.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TT = ReplicatedStorage:WaitForChild("TurboTides")
local Stats = require(TT:WaitForChild("VehicleStats"))
local CarPhysics = require(TT:WaitForChild("CarPhysics"))
local RaceConfig = require(TT:WaitForChild("RaceConfig"))
local RivalDriver = require(TT:WaitForChild("RivalDriver"))
local RivalPilot = require(TT:WaitForChild("RivalPilot"))
local VehicleFx = require(TT:WaitForChild("VehicleFx"))
local Visuals = require(TT:WaitForChild("VehicleVisuals"))
local VehicleAudio = require(TT:WaitForChild("VehicleAudio"))
local Mixer = require(TT:WaitForChild("Mixer"))
local Tricks = require(TT:WaitForChild("Tricks"))
local Hud = require(TT:WaitForChild("Hud"))
local UiKit = require(TT:WaitForChild("UiKit"))
local VehicleLights = require(TT:WaitForChild("VehicleLights"))
local Sky = require(TT:WaitForChild("Sky"))
local SoundBank = require(TT:WaitForChild("SoundBank"))
local exitEvent = TT:WaitForChild("Remotes"):WaitForChild("ExitVehicle")
local hornEvent = TT:WaitForChild("Remotes"):WaitForChild("Horn")
local trickEvent = TT:WaitForChild("Remotes"):WaitForChild("Trick")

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

-- ───────────── actions ─────────────
local function onDrift(_, state)
	if active then
		active.driftHeld = state == Enum.UserInputState.Begin
		if active.driftHeld then
			active.pressedAt = os.clock() -- in the air, this asks for a trick
		end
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
	se.car:calm()
	se.tricks:clear(se.car)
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
	se.car:destroy()
	se.fx:destroy()
	se.audio:destroy()
	se.hud:destroy()
	se.lights:destroy()
	se.skyConn:Disconnect()
	se.hitConn:Disconnect()
	se.turboConn:Disconnect()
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
		driftHeld = false,
		safeTimer = 0,
		car = CarPhysics.new(model, s, { model, player.Character }),
	}
	se.tricks, se.body = Tricks.new(model, s), Tricks.body()
	se.middle = Visuals.middle(model)
	se.far = 0 -- how much farther back the camera goes to show a trick
	se.visual = Visuals.new(model, s)
	se.fx = VehicleFx.forVehicle(model, s)
	se.audio = VehicleAudio.new(model, s, true)
	se.lights = VehicleLights.new(model, s, true)
	se.lights:set(Sky.now)
	se.skyConn = Sky.changed:Connect(function(clock)
		se.lights:set(clock)
	end)
	se.charge = 0
	Mixer.shot(SoundBank.BodyHit[1], chassis, 0.3, 1.3) -- a clunk as the driver gets in
	-- what the camera must stay in front of: anything solid except vehicles and people
	local view = RaycastParams.new()
	view.FilterType = Enum.RaycastFilterType.Exclude
	view.FilterDescendantsInstances = { workspace:FindFirstChild("Vehicles"), player.Character }
	view.IgnoreWater = true
	view.CollisionGroup = chassis.CollisionGroup -- (people on foot don't count)
	se.view = view

	-- Space drifts while driving, so jumping out of the seat is off until you get out
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
	end
	se.humanoid = humanoid
	ContextActionService:BindAction("TT_Drift", onDrift, false, Enum.KeyCode.Space, Enum.KeyCode.ButtonA)
	ContextActionService:BindAction("TT_Upright", onUpright, false, Enum.KeyCode.R, Enum.KeyCode.ButtonY)
	ContextActionService:BindAction("TT_Exit", onExit, false, Enum.KeyCode.F, Enum.KeyCode.ButtonB)
	ContextActionService:BindAction("TT_Horn", onHorn, false, Enum.KeyCode.H, Enum.KeyCode.DPadUp)

	local THUMBS = { drift = onDrift, reset = onUpright, exit = onExit, horn = onHorn }
	se.hud = Hud.new(s, function(action, down)
		THUMBS[action](nil, if down then Enum.UserInputState.Begin else Enum.UserInputState.End)
	end)
	-- hit by a power-up (PowerUps on the server says so): spin, and lose control for a moment
	se.hitConn = model:GetAttributeChangedSignal("Hit"):Connect(function()
		local name = string.match(model:GetAttribute("Hit") or "", "^%a+")
		local move = name and Tricks.Moves[name]
		if move and move.slows then
			se.tricks:clear(se.car)
			se.car:hit(move.seconds, move.hop)
			se.body:play(name)
			se.shake = 1
		end
	end)
	se.turboConn = model:GetAttributeChangedSignal("Turbo"):Connect(function()
		se.car:turbo()
	end)
	camera.CameraType = Enum.CameraType.Scriptable
	active = se
end

-- ───────────── tricks ─────────────
local shownHint = 0
local PRESS = { keys = "SPACE", pad = "A", touch = "DRIFT" }

local function fly(se, dt, steer, throttle)
	local car, tricks = se.car, se.tricks
	if car.airTime > 0.04 and not tricks.move then
		local name = nil
		if se.pressedAt and os.clock() - se.pressedAt < 0.24 and car.driftDir == 0 then
			name = tricks:press(car, steer, throttle)
			if name then
				se.pressedAt = nil
			end
		elseif player:GetAttribute("TT_AutoDrive") and not player:GetAttribute("TT_NoTricks") and car.airTime > 0.1 and Tricks.airLeft(car) > 0.78 then
			name = tricks:press(car, math.random(-1, 1), throttle) -- the test autopilot shows off
		end
		if name then
			se.told = (se.told or 0) + 1
			trickEvent:FireServer(se.model, name .. ":" .. se.told)
			se.body:play(name)
			se.hud:call(Tricks.Moves[name].title, tricks.count + 1)
			Mixer.ui(SoundBank.Whoosh, 1, 1 + 0.12 * tricks.count)
			shownHint = 9 -- no need to explain it any more
		elseif shownHint < 4 and not se.hinted and car.airTime > 0.12 and car.airTime < 0.3 and Tricks.airLeft(car) > 0.5 then
			se.hinted = true
			shownHint += 1
			se.hud:note(("Press %s for a trick!"):format(PRESS[UiKit.input()]), UiKit.White, 1)
		end
	elseif car.grounded >= 2 then
		se.hinted = false
	end
end

local function afterFlight(se, dt)
	local event, count = se.tricks:step(dt, se.car)
	if event == "done" then
		Mixer.ui(SoundBank.Charge, 1, 1 + 0.16 * count)
	elseif event == "land" then
		se.boosting = true -- (this line says it already)
		se.hud:note(if count > 1 then "PERFECT LANDING! BIG BOOST" else "NICE LANDING! BOOST", UiKit.Sun, 1.1)
		Mixer.ui(SoundBank.Chime, 0.8, 1.2 + 0.12 * count)
	elseif event == "bail" then
		se.body:land()
		se.hud:call("OOPS!")
	end
end

-- ───────────── driving, before each physics step ─────────────
local function physicsStep(dt)
	local se = active
	if not se or not se.chassis.Parent or not se.model.Parent then
		return
	end
	local chassis, s, seat, car = se.chassis, se.s, se.seat, se.car
	local look = chassis.CFrame.LookVector
	local speed = chassis.AssemblyLinearVelocity:Dot(look) -- below zero when reversing
	local throttle = seat.ThrottleFloat
	local steer = seat.SteerFloat
	local drift = se.driftHeld
	-- test autopilot: a computer racer's driver at the wheel, on the "road" or the "sand" route
	local route, pace = player:GetAttribute("TT_AutoDrive"), nil
	if route then
		if not se.auto or se.autoRoute ~= route then
			se.autoRoute, se.autoOff, se.autoGone = route, 0, 0
			se.auto = RivalDriver.new(RaceConfig.Active.progress, route, { lane = 0, nerve = 0.5, flair = player:GetAttribute("TT_AutoFlair") or 0.6, seed = 7 })
			car.width, car.length = se.model:GetAttribute("Width") or 7, chassis.Size.Z + 2
		end
		pace = player:GetAttribute("TT_AutoPace") or 1
		local input = se.auto:decide(dt, car, pace, RivalPilot.traffic(se.model.Parent))
		throttle, steer, drift = input.throttle, input.steer, input.drift
		if (se.auto.gone > se.autoGone + 1 and se.auto.off < 70) or se.model:GetAttribute("TT_Hold") then
			se.autoGone, se.autoOff = se.auto.gone, 0
		else
			se.autoOff += dt
		end
		if se.autoOff > 4 then
			respawn(se) -- what a lost or stuck player does: press R
		end
	end
	if se.exiting then
		throttle = if speed > 4 then -1 elseif speed < -4 then 1 else 0
		steer = 0
		if math.abs(speed) <= 4 and not se.exitSent then
			se.exitSent = true
			exitEvent:FireServer()
		end
	end
	-- the race holds cars on the grid, and while the crowd celebrates a finish
	se.throttle = throttle
	fly(se, dt, steer, throttle)
	car:step(dt, { throttle = throttle, steer = steer, drift = drift, hold = se.model:GetAttribute("TT_Hold") == true, pace = pace })
	afterFlight(se, dt)

	-- remember the last spot on solid ground, and go back there after falling off the world
	se.safeTimer += dt
	if car.grounded >= 3 and se.safeTimer > 0.5 and chassis.Position.Y > 2 then
		se.safeTimer = 0
		local flat = Vector3.new(look.X, 0, look.Z)
		if flat.Magnitude > 0.1 then
			se.lastSafe = CFrame.lookAt(chassis.Position, chassis.Position + flat.Unit)
		end
	end
	if chassis.Position.Y < -1.5 and se.lastSafe then
		-- in the sea (sea level is 0), or off the world: back to the road
		respawn(se, se.lastSafe + Vector3.new(0, 3, 0))
	elseif car.flipTime > 2 then
		-- upside down or on its side for two seconds: back on its wheels
		respawn(se)
	end
end

-- ───────────── wheels, HUD and camera, every rendered frame ─────────────
local function renderStep(dt)
	local se = active
	if not se or not se.chassis.Parent then
		return
	end
	local chassis, s, car = se.chassis, se.s, se.car
	local cf = chassis.CFrame
	local vel = chassis.AssemblyLinearVelocity
	local speed = vel:Dot(cf.LookVector)

	se.visual:update(dt, {
		speed = speed,
		steer = if s.kind == "tank" then car.tankSteer * 0.6 else car.steer,
		comp = car.comp,
		grounded = car.grounded > 0,
		yaw = chassis.AssemblyAngularVelocity:Dot(cf.UpVector),
		braking = car.braking,
		twist = se.body:step(dt, se.middle),
	})
	se.lights:face(camera.CFrame.Position)
	se.lights:follow(se.visual.turn)
	se.fx:update(car.drifting, car.sandShare, car.boostTime > 0, speed, car.grounded >= 2)
	se.audio:update(dt, {
		speed = speed,
		throttle = se.throttle or 0,
		drifting = car.drifting,
		boosting = car.boostTime > 0,
		sandShare = car.sandShare,
		grounded = car.grounded > 0,
	})

	-- HUD
	local travel = Vector3.new(vel.X, 0, vel.Z)
	local level = if car.drifting then CarPhysics.boostLevel(s, car.driftTime) else 0
	if level > se.charge then
		Mixer.ui(SoundBank.Charge, 1, 0.84 + 0.16 * level) -- each light rings a little higher
	end
	se.charge = level
	local boosting = car.boostTime > 0
	if boosting and not se.boosting and se.tricks.count == 0 then
		se.hud:note("BOOST!", UiKit.Sun)
	end
	se.boosting = boosting
	se.hud:update(dt, { speed = travel.Magnitude, drifting = car.drifting, level = level, boosting = boosting })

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
	se.far = lerp(se.far, if se.body.move then 6 else 0, 1 - math.exp(-5 * dt))
	local height = cf.Position.Y + view.up + 1.5 * t
	se.camY = if se.camY then lerp(se.camY, height, 1 - math.exp(-10 * dt)) else height
	local pos = cf.Position - se.camDir * (view.back + 5 * t + se.far)
	local focus = cf.Position + se.camDir * 8 + Vector3.new(0, view.up * 0.45, 0)
	local eye = Vector3.new(pos.X, se.camY, pos.Z)
	-- never behind a wall: come forward to just in front of whatever is in the way
	local from = cf.Position + Vector3.new(0, 3, 0)
	local block = workspace:Raycast(from, eye - from, se.view)
	if block then
		local back = math.max(0, (block.Position - from).Magnitude - 1.2)
		eye = from + (eye - from).Unit * back
	end
	-- a jolt when something hits
	se.shake = (se.shake or 0) * math.exp(-4.5 * dt)
	if se.shake > 0.02 then
		local now = os.clock()
		eye += Vector3.new(math.sin(now * 47), math.sin(now * 61), math.sin(now * 53)) * 0.7 * se.shake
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
	-- and a look now and then that the two agree: hopping from one vehicle straight into another, the
	-- news of getting out can arrive last
	task.spawn(function()
		while character.Parent and player.Character == character do
			task.wait(0.5)
			local seat = humanoid.SeatPart
			local driving = active and active.seat
			if seat and seat.Name == "DriverSeat" and driving ~= seat then
				onSeated(true, seat)
			elseif driving and not seat then
				stopDriving()
			end
		end
	end)
end
player.CharacterAdded:Connect(onCharacter)
if player.Character then
	onCharacter(player.Character)
end
