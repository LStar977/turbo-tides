-- Turbo Tides: effects on a moving vehicle: tire smoke in the paint color and skid marks while
-- drifting, sand spraying up and tire tracks on the beach, and flames from the exhausts during a
-- boost. Everything is made on this device and removed when the driver gets out.
local VehicleFx = {}
VehicleFx.__index = VehicleFx

local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local FIRE = "rbxasset://textures/particles/fire_main.dds"
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"

local function seq(...)
	local k = {}
	for i, p in ipairs({ ... }) do
		k[i] = NumberSequenceKeypoint.new(p[1], p[2])
	end
	return NumberSequence.new(k)
end

local function emitter(parent, props)
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	for k, v in pairs(props) do
		e[k] = v
	end
	e.Parent = parent
	return e
end

-- a flat ribbon left on the ground behind a wheel
local function ribbon(chassis, parts, pos, width, color, alpha, seconds)
	local ends = {}
	for i, x in ipairs({ -width / 2, width / 2 }) do
		local a = Instance.new("Attachment")
		a.Name = "FxMark"
		a.Position = pos + Vector3.new(x, 0, 0)
		a.Parent = chassis
		ends[i] = a
		table.insert(parts, a)
	end
	local t = Instance.new("Trail")
	t.Attachment0, t.Attachment1 = ends[1], ends[2]
	t.FaceCamera = false
	t.Color = ColorSequence.new(color)
	t.Transparency = seq({ 0, alpha }, { 0.6, alpha + (1 - alpha) * 0.35 }, { 1, 1 })
	t.Lifetime = seconds
	t.MinLength = 1
	t.LightInfluence = 1
	t.Enabled = false
	t.Parent = chassis
	table.insert(parts, t)
	return t
end

-- spots: where each wheel meets the ground (pos, rear, width), in chassis space; back: the
-- exhausts, in chassis space
function VehicleFx.attach(chassis, paint, spots, back, scale)
	local self = setmetatable({ parts = {}, smoke = {}, sand = {}, flame = {}, skid = {}, track = {} }, VehicleFx)
	local function at(name, pos, dir)
		local a = Instance.new("Attachment")
		a.Name = name
		a.CFrame = CFrame.lookAt(pos, pos + dir)
		a.Parent = chassis
		table.insert(self.parts, a)
		return a
	end
	local tint = paint:Lerp(Color3.new(1, 1, 1), 0.45) -- soft, so dark paints still make light smoke
	for i, spot in ipairs(spots) do
		local a = at("Fx" .. i, spot.pos, Vector3.new(0, 0.35, 1))
		if spot.rear then
			table.insert(self.smoke, emitter(a, {
				Texture = SMOKE,
				Color = ColorSequence.new(tint, Color3.new(1, 1, 1)),
				Size = seq({ 0, 1.6 * scale }, { 0.4, 4.2 * scale }, { 1, 7 * scale }),
				Transparency = seq({ 0, 0.25 }, { 0.5, 0.55 }, { 1, 1 }),
				Lifetime = NumberRange.new(0.55, 1),
				Rate = 85,
				Speed = NumberRange.new(4, 10),
				VelocityInheritance = 0.72, -- carried along, so it billows round the car and then falls behind
				Drag = 1.6,
				SpreadAngle = Vector2.new(30, 30),
				Rotation = NumberRange.new(0, 360),
				RotSpeed = NumberRange.new(-90, 90),
				Acceleration = Vector3.new(0, 6, 0),
				LightInfluence = 0.7,
				EmissionDirection = Enum.NormalId.Front,
			}))
			local flat = Vector3.new(spot.pos.X, spot.pos.Y - 0.2, spot.pos.Z)
			table.insert(self.skid, ribbon(chassis, self.parts, flat, spot.width or 1, Color3.fromRGB(24, 24, 28), 0.3, 3.5))
			table.insert(self.track, ribbon(chassis, self.parts, flat + Vector3.new(0, 0.25, 0), spot.width or 1, Color3.fromRGB(150, 112, 66), 0.45, 4)) -- higher: sand is uneven
		end
		table.insert(self.sand, emitter(a, {
			Texture = SMOKE,
			Color = ColorSequence.new(Color3.fromRGB(236, 205, 150), Color3.fromRGB(244, 222, 178)),
			Size = seq({ 0, 0.9 * scale }, { 1, 4.6 * scale }),
			Transparency = seq({ 0, 0.2 }, { 0.6, 0.55 }, { 1, 1 }),
			Lifetime = NumberRange.new(0.45, 0.85),
			Rate = 30,
			Speed = NumberRange.new(10, 20),
			VelocityInheritance = 0.6, -- carried along a little, so it fans out behind the wheels
			SpreadAngle = Vector2.new(18, 18),
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-120, 120),
			Acceleration = Vector3.new(0, -28, 0),
			LightInfluence = 0.8,
			EmissionDirection = Enum.NormalId.Front,
		}))
	end
	for i, pos in ipairs(back) do
		local a = at("FxBoost" .. i, pos, Vector3.new(0, 0, 1))
		-- a jet that stays on the exhaust: white-blue at the pipe, then orange
		table.insert(self.flame, emitter(a, {
			Texture = FIRE,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(150, 215, 255)),
				ColorSequenceKeypoint.new(0.25, Color3.fromRGB(255, 190, 70)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 70, 20)),
			}),
			Size = seq({ 0, 0.9 * scale }, { 0.3, 1.9 * scale }, { 1, 0.3 }),
			Transparency = seq({ 0, 0 }, { 0.7, 0.2 }, { 1, 1 }),
			Lifetime = NumberRange.new(0.16, 0.26),
			Rate = 130,
			Speed = NumberRange.new(20, 30),
			LockedToPart = true,
			SpreadAngle = Vector2.new(5, 5),
			Rotation = NumberRange.new(0, 360),
			LightEmission = 0.7,
			LightInfluence = 0,
			Brightness = 4,
			EmissionDirection = Enum.NormalId.Front,
		}))
		table.insert(self.flame, emitter(a, {
			Texture = SPARK,
			Color = ColorSequence.new(Color3.fromRGB(255, 230, 140)),
			Size = seq({ 0, 0.7 * scale }, { 1, 0.1 }),
			Lifetime = NumberRange.new(0.25, 0.45),
			Rate = 40,
			Speed = NumberRange.new(14, 30),
			SpreadAngle = Vector2.new(16, 16),
			LightEmission = 1,
			LightInfluence = 0,
			EmissionDirection = Enum.NormalId.Front,
		}))
	end
	return self
end

-- effects for a vehicle, at its wheels and exhausts
function VehicleFx.forVehicle(model, s)
	local chassis = model.PrimaryPart
	local ride = model:GetAttribute("RideHeight") or 2.5
	local spots = {}
	for _, part in ipairs(model:GetChildren()) do
		local corners, rest = part:GetAttribute("Corners"), part:GetAttribute("Rest")
		if corners and rest then
			-- a mark as wide as the tire
			local wide = math.min(part.Size.X, part.Size.Z) * 0.8
			table.insert(spots, { pos = Vector3.new(rest.X, -ride + 0.3, rest.Z), rear = corners:sub(1, 1) == "R", width = wide })
		end
	end
	if #spots == 0 then -- tracks: spray from the four corners
		for _, corner in ipairs({ "FL", "FR", "RL", "RR" }) do
			local at = chassis:FindFirstChild("Mount" .. corner).Position
			table.insert(spots, { pos = Vector3.new(at.X, -ride + 0.3, at.Z), rear = corner:sub(1, 1) == "R", width = 1.7 })
		end
	end
	local back = {}
	local tail = model:GetAttribute("Tail") or Vector3.new(1, -0.3, chassis.Size.Z / 2 + 0.6)
	for _, x in ipairs({ -1.3, 1.3 }) do
		table.insert(back, Vector3.new(x * tail.X, tail.Y, tail.Z))
	end
	local scale = if s.kind == "bike" then 0.75 elseif s.mass > 500 then 1.35 else 1
	return VehicleFx.attach(chassis, model:GetAttribute("PaintColor") or Color3.new(1, 1, 1), spots, back, scale)
end

-- switch effects on and off for how the car is moving. onSand: share of wheels on sand; touching:
-- whether the wheels are on the ground at all
function VehicleFx:update(drifting, onSand, boosting, speed, touching)
	local fast = math.clamp(math.abs(speed) / 60, 0, 1)
	for _, e in ipairs(self.smoke) do
		e.Enabled = drifting
	end
	local sand = onSand > 0 and math.abs(speed) > 12
	for _, e in ipairs(self.sand) do
		e.Enabled = sand
		e.Rate = 14 + 56 * fast * onSand
	end
	for _, e in ipairs(self.flame) do
		e.Enabled = boosting
	end
	for _, t in ipairs(self.skid) do
		t.Enabled = drifting and touching and onSand < 0.5
	end
	for _, t in ipairs(self.track) do
		t.Enabled = touching and onSand >= 0.5 and math.abs(speed) > 3
	end
end

function VehicleFx:destroy()
	for _, a in ipairs(self.parts) do
		a:Destroy()
	end
end

return VehicleFx
