-- Turbo Tides: builds a stand-in vehicle from parts. An invisible physics chassis carries a
-- blocky body, a driver seat and four wheels. Nothing here moves the car: the DriveController
-- on the driver's device applies the forces and turns the wheels.
-- Car space: forward is -Z, up is +Y. At rest the chassis centre rides 2.6 studs above the road.
local Stats = require(script.Parent.VehicleStats)

local Builder = {}

Builder.RIDE_HEIGHT = 2.6 -- chassis centre above the road at rest

local function newPart(props)
	local p = Instance.new("Part")
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	local parent = props.Parent
	props.Parent = nil
	for k, v in pairs(props) do
		p[k] = v
	end
	p.Parent = parent
	return p
end

local function weldTo(base, p)
	local w = Instance.new("WeldConstraint")
	w.Part0 = base
	w.Part1 = p
	w.Parent = p
end

-- className: a key of VehicleStats; paintName: a key of Stats.Paints; cf: where the chassis centre goes
function Builder.build(className, paintName, cf)
	local s = Stats[className]
	assert(s, "no stats for " .. tostring(className))
	local paint = Stats.Paints[paintName] or Stats.Paints.Blue
	local model = Instance.new("Model")
	model.Name = className
	model:SetAttribute("Class", className)
	model:SetAttribute("Paint", paintName)

	local chassis = newPart({
		Name = "Chassis",
		Size = s.chassisSize,
		Transparency = 1,
		CanCollide = true,
		Anchored = true,
		CustomPhysicalProperties = PhysicalProperties.new(s.chassisDensity, 0, 0, 100, 1),
		CFrame = cf,
		Parent = model,
	})
	model.PrimaryPart = chassis

	local function body(name, size, offset, color, material, transparency)
		local p = newPart({
			Name = name,
			Size = size,
			Color = color,
			Material = material or Enum.Material.SmoothPlastic,
			Transparency = transparency or 0,
			CanCollide = false,
			CanQuery = false,
			Massless = true,
			Anchored = false,
			CFrame = cf * offset,
			Parent = model,
		})
		weldTo(chassis, p)
		return p
	end

	-- the Bubble: a short rounded hatchback, here in blocks
	local black = Color3.fromRGB(38, 38, 42)
	body("Body", Vector3.new(6.4, 2.2, 12.4), CFrame.new(0, 0.1, 0), paint)
	body("Hood", Vector3.new(6.0, 0.5, 3.6), CFrame.new(0, 1.45, -4.2), paint)
	body("Trunk", Vector3.new(6.0, 0.5, 1.8), CFrame.new(0, 1.45, 5.2), paint)
	body("Windows", Vector3.new(5.8, 2.9, 6.0), CFrame.new(0, 2.65, 0.9), Color3.fromRGB(70, 96, 128), Enum.Material.Glass, 0.45)
	body("Roof", Vector3.new(6.0, 0.4, 5.2), CFrame.new(0, 4.3, 1.0), paint)
	body("BumperFront", Vector3.new(6.6, 0.8, 0.6), CFrame.new(0, -0.6, -6.3), black)
	body("BumperRear", Vector3.new(6.6, 0.8, 0.6), CFrame.new(0, -0.6, 6.3), black)
	for _, x in ipairs({ -2.2, 2.2 }) do
		body("Headlight", Vector3.new(1.4, 0.9, 0.2), CFrame.new(x, 0.5, -6.25), Color3.fromRGB(255, 240, 200), Enum.Material.Neon)
		body("Taillight", Vector3.new(1.2, 0.7, 0.2), CFrame.new(x, 0.5, 6.25), Color3.fromRGB(230, 50, 50), Enum.Material.Neon)
	end

	-- driver seat: a VehicleSeat only for its controls (throttle and steering from keyboard,
	-- gamepad or touch); it has no motors to drive
	local seat = Instance.new("VehicleSeat")
	seat.Name = "DriverSeat"
	seat.Size = Vector3.new(2, 0.6, 2)
	seat.Transparency = 1
	seat.CanCollide = false
	seat.Massless = true
	seat.MaxSpeed = 0
	seat.Torque = 0
	seat.TurnSpeed = 0
	seat.HeadsUpDisplay = false
	seat.CFrame = cf * CFrame.new(0, -0.5, 1.4)
	seat.Parent = model
	weldTo(chassis, seat)

	-- suspension mounts at the wheel positions, level with the chassis centre
	local wheelDrop = Builder.RIDE_HEIGHT - s.wheelRadius -- wheel centre below the chassis centre at rest
	for _, corner in ipairs({ "FL", "FR", "RL", "RR" }) do
		local x = (corner:sub(2, 2) == "L" and -1 or 1) * s.track / 2
		local z = (corner:sub(1, 1) == "F" and -1 or 1) * s.wheelbase / 2
		local mount = Instance.new("Attachment")
		mount.Name = "Mount" .. corner
		mount.Position = Vector3.new(x, 0, z)
		mount.Parent = chassis

		-- the wheel turns around its X axis (a Cylinder's axis); the driver's device moves it
		local wheel = newPart({
			Name = "Wheel" .. corner,
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(1.4, s.wheelRadius * 2, s.wheelRadius * 2),
			Color = Color3.fromRGB(32, 32, 36),
			CanCollide = false,
			CanQuery = false,
			Massless = true,
			Anchored = false,
			CFrame = cf * CFrame.new(x, -wheelDrop, z),
			Parent = model,
		})
		local hub = newPart({
			Name = "Hub",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(1.46, 1.5, 1.5),
			Color = Color3.fromRGB(235, 235, 240),
			CanCollide = false,
			CanQuery = false,
			Massless = true,
			Anchored = false,
			CFrame = wheel.CFrame,
			Parent = wheel,
		})
		weldTo(wheel, hub)
		local w = Instance.new("Weld")
		w.Name = "WheelWeld"
		w.Part0 = chassis
		w.Part1 = wheel
		w.C0 = CFrame.new(x, -wheelDrop, z)
		w.Parent = wheel
	end

	-- a keeps-it-upright attachment for the driver's stabiliser (its X axis points up)
	local upright = Instance.new("Attachment")
	upright.Name = "Upright"
	upright.Axis = Vector3.new(0, 1, 0)
	upright.SecondaryAxis = Vector3.new(1, 0, 0)
	upright.Parent = chassis

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Drive"
	prompt.ObjectText = s.displayName
	prompt.HoldDuration = 0
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.RequiresLineOfSight = false
	prompt.MaxActivationDistance = 14
	prompt.Parent = chassis

	return model
end

return Builder
