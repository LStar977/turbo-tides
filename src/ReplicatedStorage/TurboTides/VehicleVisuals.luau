-- Turbo Tides: what you see of a moving vehicle: wheels that roll, steer and follow the springs,
-- handlebars and a turret that turn, a motorcycle that leans with its rider, and brake lights.
-- Each device animates every vehicle near it. The driver's device knows the exact numbers
-- (DriveController calls update); for everybody else's vehicles they are worked out from how the
-- vehicle moves (VehicleView calls watch).
local Visuals = {}
Visuals.__index = Visuals

local CORNERS = { "FL", "FR", "RL", "RR" }
local Sky = require(script.Parent:WaitForChild("Sky"))
local LIGHTS_ON, LIGHTS_DARK, LIGHTS_BRAKE = 0.5, 1.8, 5 -- taillight glow by day, after dark, and while braking

local function clamp(x, a, b)
	return math.max(a, math.min(b, x))
end
local function lerp(a, b, t)
	return a + (b - a) * t
end

function Visuals.new(model, s)
	local chassis = model.PrimaryPart
	local self = setmetatable({
		model = model,
		chassis = chassis,
		s = s,
		pieces = {},
		lights = {},
		glow = LIGHTS_ON,
		ride = model:GetAttribute("RideHeight") or 2.5,
		radius = model:GetAttribute("WheelRadius") or s.wheelRadius,
		wheelbase = model:GetAttribute("Wheelbase") or s.wheelbase,
		spin = 0,
		lean = 0,
		steer = 0,
		comp = {},
		sandShare = 0,
	}, Visuals)
	-- every piece you see: its weld, where it sits at rest, and the wheel corners it follows
	for _, part in ipairs(model:GetChildren()) do
		local weld = part:IsA("BasePart") and part:FindFirstChildOfClass("Weld")
		if weld and weld.Part0 == chassis then
			local rest = part:GetAttribute("Rest") or weld.C0
			local corners = part:GetAttribute("Corners") -- "FL", "FR", ... or "FL,FR" for a bike's front wheel
			table.insert(self.pieces, {
				weld = weld,
				rest = rest,
				rot = rest.Rotation,
				corners = corners and string.split(corners, ",") or nil,
				steers = part:GetAttribute("Steers") == true,
				pivot = part:GetAttribute("Pivot"), -- handlebars and the turret turn about this point
			})
			local skin = part:FindFirstChildOfClass("SurfaceAppearance")
			if skin and skin.EmissiveStrength > 0 and part:GetAttribute("Lights") then
				table.insert(self.lights, skin)
			end
		end
	end
	for _, corner in ipairs(CORNERS) do
		self.comp[corner] = 0
	end
	return self
end

-- the middle of what you see, from the physics box's centre: what tricks turn about
function Visuals.middle(model)
	local tall = model:GetExtentsSize().Y
	return Vector3.new(0, math.clamp(tall / 2 - (model:GetAttribute("RideHeight") or 2.5), 0.2, 4), 0)
end

-- m: speed (along the vehicle), steer (angle of the front wheels, right is above zero), comp
-- (how far each corner's spring is pressed), grounded, yaw (turning speed), braking, twist (how the
-- whole body is turned by a trick or a hit: Tricks.body). Afterwards, turn is how the body stands: for
-- whatever else goes with it (VehicleLights)
function Visuals:update(dt, m)
	local s = self.s
	self.spin = (self.spin + m.speed / self.radius * dt) % (2 * math.pi)
	-- a motorcycle and its rider lean into the turn about the line where the tires touch the ground
	local lean = CFrame.identity
	if s.lean then
		local want = clamp(math.atan2(m.yaw * math.abs(m.speed), workspace.Gravity * 0.42), -s.lean, s.lean)
		self.lean = lerp(self.lean, if m.grounded then want else self.lean * 0.6, 1 - math.exp(-9 * dt))
		lean = CFrame.new(0, -self.ride, 0) * CFrame.Angles(0, 0, self.lean) * CFrame.new(0, self.ride, 0)
	end
	if m.twist then
		lean = m.twist * lean
	end
	self.turn = lean
	for _, piece in ipairs(self.pieces) do
		local at = piece.rest.Position
		local cf
		if piece.corners then
			local squash = 0
			for _, corner in ipairs(piece.corners) do
				squash += m.comp[corner]
			end
			local drop = s.suspensionRest - squash / #piece.corners
			local steer = if piece.steers then CFrame.Angles(0, -m.steer, 0) else CFrame.identity
			cf = CFrame.new(at.X, -drop, at.Z) * steer * CFrame.Angles(-self.spin, 0, 0) * piece.rot
		elseif piece.steers and piece.pivot then
			cf = CFrame.new(piece.pivot) * CFrame.Angles(0, -m.steer * 0.8, 0) * CFrame.new(-piece.pivot) * piece.rest
		else
			cf = piece.rest
		end
		piece.weld.C0 = lean * cf
	end
	local glow = lerp(self.glow, if m.braking then LIGHTS_BRAKE elseif Sky.now == "Day" then LIGHTS_ON else LIGHTS_DARK, 1 - math.exp(-18 * dt))
	if math.abs(glow - self.glow) > 0.005 then
		self.glow = glow
		for _, skin in ipairs(self.lights) do
			skin.EmissiveStrength = glow
		end
	end
end

-- the same for a vehicle this device does not drive. ground: RaycastParams for what wheels stand on
function Visuals:watch(dt, ground, braking, twist)
	local chassis, s = self.chassis, self.s
	local cf = chassis.CFrame
	local up = cf.UpVector
	local speed = chassis.AssemblyLinearVelocity:Dot(cf.LookVector)
	-- how fast it turns, smoothed: what arrives over the network comes in small steps
	self.yaw = lerp(self.yaw or 0, chassis.AssemblyAngularVelocity:Dot(up), 1 - math.exp(-6 * dt))
	local yaw = self.yaw
	-- steering, from how sharply it turns
	local want = 0
	if s.kind == "tank" then
		want = clamp(-yaw / s.turnRate, -1, 1) * 0.6
	elseif math.abs(speed) > 4 then
		want = clamp(math.atan(-yaw * self.wheelbase / speed), -s.steerLock, s.steerLock)
	end
	self.steer = lerp(self.steer, want, 1 - math.exp(-9 * dt))
	-- springs, from where the ground is under each wheel
	local reach = s.suspensionRest + self.radius
	local touching, sand = 0, 0
	for _, corner in ipairs(CORNERS) do
		local mount = chassis:FindFirstChild("Mount" .. corner)
		local hit = mount and workspace:Raycast(mount.WorldPosition, -up * reach, ground)
		if hit then
			touching += 1
			if hit.Material == Enum.Material.Sand then
				sand += 1
			end
		end
		self.comp[corner] = if hit then clamp(reach - hit.Distance, 0, s.suspensionRest) else 0
	end
	-- no ground found, yet it isn't falling: the road there just isn't loaded on this device
	if touching == 0 and math.abs(chassis.AssemblyLinearVelocity.Y) < 4 then
		touching = 4
		for _, corner in ipairs(CORNERS) do
			self.comp[corner] = s.suspensionRest - (self.ride - self.radius)
		end
	end
	self.sandShare = sand / 4
	self:update(dt, { speed = speed, steer = self.steer, comp = self.comp, grounded = touching > 0, yaw = yaw, braking = braking, twist = twist })
	return speed, touching
end

-- ───────────── riders on open vehicles ─────────────
-- Players' avatars come with all kinds of animation packs, so a riding pose sets every joint
-- outright, after the avatar's own animation ran (PreSimulation). Newer avatars have
-- AnimationConstraints at the joints, older ones Motor6Ds; six-part avatars keep theirs in the torso.
-- Angles in degrees, from standing straight with the arms down:
--   thigh (90 = level), spread (knees apart), knee (bend), arm (90 = straight ahead), armOut,
--   elbow (bend), waist (bend forward), head (look up)
local function turnBy(x, y)
	return CFrame.Angles(0, math.rad(y), 0) * CFrame.Angles(math.rad(x), 0, 0)
end

function Visuals.rider(character, pose)
	local joints = {}
	local function set(names, turn, isHead)
		for _, name in ipairs(names) do
			local part = character:FindFirstChild(name[1])
			local joint = part and part:FindFirstChild(name[2])
			local frame = nil
			if joint and joint:IsA("AnimationConstraint") and joint.Attachment0 then
				frame = joint.Attachment0.CFrame.Rotation
			elseif joint and joint:IsA("Motor6D") then
				frame = joint.C0.Rotation
			end
			if frame then
				table.insert(joints, { joint = joint, frame = frame, turn = turn, isHead = isHead })
			end
		end
	end
	local thigh, spread, arm, out = pose.thigh or 88, pose.spread or 8, pose.arm or 40, pose.armOut or 0
	set({ { "RightUpperLeg", "RightHip" }, { "Torso", "Right Hip" } }, turnBy(thigh, -spread))
	set({ { "LeftUpperLeg", "LeftHip" }, { "Torso", "Left Hip" } }, turnBy(thigh, spread))
	set({ { "RightLowerLeg", "RightKnee" }, { "LeftLowerLeg", "LeftKnee" } }, turnBy(-(pose.knee or 88), 0))
	set({ { "RightFoot", "RightAnkle" }, { "LeftFoot", "LeftAnkle" } }, turnBy(pose.foot or 0, 0))
	set({ { "RightUpperArm", "RightShoulder" }, { "Torso", "Right Shoulder" } }, turnBy(arm, -out))
	set({ { "LeftUpperArm", "LeftShoulder" }, { "Torso", "Left Shoulder" } }, turnBy(arm, out))
	set({ { "RightLowerArm", "RightElbow" }, { "LeftLowerArm", "LeftElbow" } }, turnBy(pose.elbow or 0, 0))
	set({ { "UpperTorso", "Waist" } }, turnBy(-(pose.waist or 0), 0))
	set({ { "Head", "Neck" }, { "Torso", "Neck" } }, turnBy(pose.head or 0, 0), true)
	return joints
end

-- look: how far the head turns, in radians (into the corner)
function Visuals.poseRider(joints, look)
	for _, j in ipairs(joints) do
		local turn = if j.isHead then CFrame.Angles(0, look, 0) * j.turn else j.turn
		j.joint.Transform = j.frame:Inverse() * turn * j.frame
	end
end

return Visuals
