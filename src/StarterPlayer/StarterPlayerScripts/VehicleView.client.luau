-- Turbo Tides: animates the vehicles nobody on this device sits in (other players', and the computer
-- racers'): rolling wheels, leaning motorcycles, brake lights, their smoke, sand and boost
-- flames, the tricks they do and the hits they take, and their sounds. The one you drive yourself is DriveController's. Riders on open vehicles
-- are posed here, yourself included.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TT = ReplicatedStorage:WaitForChild("TurboTides")
local Stats = require(TT:WaitForChild("VehicleStats"))
local Visuals = require(TT:WaitForChild("VehicleVisuals"))
local VehicleFx = require(TT:WaitForChild("VehicleFx"))
local VehicleAudio = require(TT:WaitForChild("VehicleAudio"))
local Tricks = require(TT:WaitForChild("Tricks"))
local VehicleLights = require(TT:WaitForChild("VehicleLights"))
local Sky = require(TT:WaitForChild("Sky"))
local hornEvent = TT:WaitForChild("Remotes"):WaitForChild("Horn")

local player = Players.LocalPlayer
local folder = workspace:WaitForChild("Vehicles")
local RANGE = 600 -- studs from the camera; farther away nobody can tell
local EARSHOT = 430 -- and beyond this nobody can hear it

local seen = {} -- model -> { visual, fx, audio, ground, calm, ghost, body }

-- a trick, or being hit, arrives as an attribute: the name of the move and a number, so the same one
-- twice still shows ("Back:7")
local MOVES = { "Trick", "Hit" }
local function follow(model, v, dt, middle)
	for _, kind in ipairs(MOVES) do
		local tag = model:GetAttribute(kind)
		if tag ~= v.tags[kind] then
			v.tags[kind] = tag
			local name = tag and string.match(tag, "^%a+")
			if name then
				v.body:play(name)
			end
		end
	end
	return v.body:step(dt, middle)
end

-- a vehicle between the camera and the one you drive turns see-through, so it never hides your own
local function unblock(model, v, dt, eye, me)
	local chassis = model.PrimaryPart
	local inWay = false
	if me then
		local line = me - eye
		local to = chassis.Position - eye
		local along = to:Dot(line) / line:Dot(line) -- 0 at the camera, 1 at your vehicle
		local size = chassis.Size
		local clear = (to - line * along).Magnitude
		inWay = along > -0.45 and along < 0.8 and clear < size.X / 2 + size.Y / 2 + 3.5
	end
	local ghost = (v.ghost or 0) + ((if inWay then 0.82 else 0) - (v.ghost or 0)) * (1 - math.exp(-14 * dt))
	if ghost < 0.02 then
		ghost = 0
	end
	if math.abs(ghost - (v.shown or 0)) > 0.015 or (ghost == 0 and v.shown ~= 0) then
		v.shown = ghost
		for _, p in ipairs(model:GetDescendants()) do
			if p:IsA("BasePart") or p:IsA("Decal") then
				p.LocalTransparencyModifier = ghost
			end
		end
	end
	v.ghost = ghost
end

local function quiet(v)
	if v.audio then
		v.audio:destroy()
		v.audio = nil
	end
end

local function forget(model)
	local v = seen[model]
	if v then
		if v.fx then
			v.fx:destroy()
		end
		if v.lights then
			v.lights:destroy()
		end
		quiet(v)
		seen[model] = nil
	end
end
folder.ChildRemoved:Connect(forget)
Sky.changed:Connect(function(clock)
	for _, v in pairs(seen) do
		if v.lights then
			v.lights:set(clock)
		end
	end
end)

RunService.RenderStepped:Connect(function(dt)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local mine = humanoid and humanoid.SeatPart and humanoid.SeatPart.Parent
	local eye = workspace.CurrentCamera.CFrame.Position
	local me = mine and mine.PrimaryPart and not player:GetAttribute("TT_CamOverride") and mine.PrimaryPart.Position or nil
	for _, model in ipairs(folder:GetChildren()) do
		local chassis = model.PrimaryPart
		local s = Stats[model:GetAttribute("Class") or ""]
		if model == mine or not chassis or not s then
			-- not ours to animate: start fresh when it is
			if seen[model] then
				forget(model)
			end
			continue
		end
		if model:GetAttribute("Leaving") then
			-- a computer racer heading home after the race: fade away
			local v = seen[model]
			if v and (v.fade or 0) < 1 then
				v.fade = math.min(1, (v.fade or 0) + dt * 2)
				for _, p in ipairs(model:GetDescendants()) do
					if p:IsA("BasePart") or p:IsA("Decal") then
						p.LocalTransparencyModifier = v.fade
					elseif p:IsA("BillboardGui") or p:IsA("ParticleEmitter") or p:IsA("Light") then
						p.Enabled = false
					end
				end
				quiet(v)
			end
			continue
		end
		local v = seen[model]
		if not v then
			local ground = RaycastParams.new()
			ground.FilterType = Enum.RaycastFilterType.Exclude
			ground.FilterDescendantsInstances = { folder }
			ground.IgnoreWater = true
			ground.CollisionGroup = "TT_Vehicles" -- (wheels don't roll over people)
			v = { visual = Visuals.new(model, s), ground = ground, calm = 0, body = Tricks.body(), middle = Visuals.middle(model) }
			v.tags = { Trick = model:GetAttribute("Trick"), Hit = model:GetAttribute("Hit") }
			seen[model] = v
		end
		-- a parked vehicle settles for a moment, then costs nothing
		v.calm = if chassis.Anchored then v.calm + dt else 0
		local away = (chassis.Position - eye).Magnitude
		if chassis.Anchored or away > EARSHOT then
			quiet(v)
		end
		if v.calm > 1.5 or away > RANGE then
			if v.fx then
				v.fx:destroy()
				v.fx = nil
			end
			continue
		end
		local seat = model:FindFirstChild("DriverSeat")
		local throttle, boosting = model:GetAttribute("Throttle"), model:GetAttribute("Boost")
		local fast = chassis.AssemblyLinearVelocity.Magnitude
		if throttle == nil and model:GetAttribute("Rival") then
			-- driven by another player's device: tell the pedals from how its speed changes
			local gain = (fast - (v.fast or fast)) / math.max(dt, 1e-3)
			v.gain = (v.gain or 0) + (gain - (v.gain or 0)) * (1 - math.exp(-5 * dt))
			throttle = if v.gain < -25 then -1 else 1
		end
		v.fast = fast
		throttle = throttle or (seat and seat.ThrottleFloat) or 0
		if boosting == nil then
			boosting = fast > s.topSpeed * (model:GetAttribute("Pace") or 1) * 1.05
		end
		local braking = not chassis.Anchored and (throttle < -0.05 or model:GetAttribute("TT_Hold") == true)
		local twist = follow(model, v, dt, v.middle)
		local speed, touching = v.visual:watch(dt, v.ground, braking and chassis.AssemblyLinearVelocity:Dot(chassis.CFrame.LookVector) > -1, twist)
		if touching >= 2 then
			v.body:land()
		end
		if chassis.Anchored then
			if v.fx then
				v.fx:update(false, 0, false, 0, true)
			end
			if v.lights then -- nobody in it: lights out
				v.lights:destroy()
				v.lights = nil
			end
			continue
		end
		unblock(model, v, dt, eye, me)
		if not v.lights then
			v.lights = VehicleLights.new(model, s, false)
			v.lights:set(Sky.now)
		end
		v.lights:face(eye)
		v.lights:follow(v.visual.turn)
		v.fx = v.fx or VehicleFx.forVehicle(model, s)
		local velocity = chassis.AssemblyLinearVelocity
		local sideways = math.abs(velocity:Dot(chassis.CFrame.RightVector))
		local drifting = s.canDrift and touching > 1 and speed > 30 and sideways > speed * 0.3
		v.fx:update(drifting, v.visual.sandShare, boosting, speed, touching >= 2)
		if away <= EARSHOT then
			v.audio = v.audio or VehicleAudio.new(model, s, false)
			v.audio:update(dt, {
				speed = speed,
				throttle = throttle,
				drifting = drifting,
				boosting = boosting,
				sandShare = v.visual.sandShare,
				grounded = touching > 0,
			})
		end
	end
end)

hornEvent.OnClientEvent:Connect(function(model)
	local v = seen[model]
	if v and v.audio then
		v.audio:honk()
	end
end)

-- riders: hands on the bars, legs around the saddle, eyes into the corner
local riders = {} -- model -> { humanoid, joints, look }
RunService.PreSimulation:Connect(function(dt)
	for _, model in ipairs(folder:GetChildren()) do
		local s = Stats[model:GetAttribute("Class") or ""]
		local seat = s and s.pose and model:FindFirstChild("DriverSeat")
		local humanoid = seat and seat.Occupant
		local r = riders[model]
		if not humanoid or not humanoid.Parent then
			riders[model] = nil
			continue
		end
		if not r or r.humanoid ~= humanoid then
			r = { humanoid = humanoid, joints = Visuals.rider(humanoid.Parent, s.pose), look = 0 }
			riders[model] = r
		end
		local chassis = model.PrimaryPart
		local turning = if chassis then chassis.AssemblyAngularVelocity:Dot(chassis.CFrame.UpVector) else 0
		r.look += (math.clamp(turning * 0.35, -0.6, 0.6) - r.look) * (1 - math.exp(-6 * dt))
		Visuals.poseRider(r.joints, r.look)
	end
end)
