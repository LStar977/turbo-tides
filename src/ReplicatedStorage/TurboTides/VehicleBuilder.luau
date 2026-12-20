-- Turbo Tides: builds a vehicle from its 3D model. An unseen physics box carries the pieces you see
-- (body, wheels, handlebars), each on its own weld so the driver's device can roll, steer and lean
-- them; a driver seat; and spring mounts at the wheels. Nothing here moves the vehicle: the
-- DriveController on the driver's device does.
-- Models come from ServerStorage.VehicleTemplates.<Class>, prepared by studio/vehicles.luau: pieces
-- placed around the physics box's centre (forward -Z, up +Y), with these attributes on the model:
--   RideHeight, WheelRadius, Wheelbase, Track, FrontZ, RearZ, Width, Box (physics box size),
--   Seat (position), SeatTurn, Tail (exhausts)
-- and on the pieces: Corners (the wheel corners a wheel follows), Steers, Pivot, Painted, Lights.
local ServerStorage = game:GetService("ServerStorage")
local Stats = require(script.Parent.VehicleStats)

local Builder = {}

local function templateOf(className)
	local all = ServerStorage:FindFirstChild("VehicleTemplates")
	return all and all:FindFirstChild(className)
end

-- how high the physics box's centre rides above the ground when standing still
function Builder.rideHeight(className)
	local t = templateOf(className)
	local s = Stats[className]
	return t and t:GetAttribute("RideHeight") or s.wheelRadius + s.suspensionRest - workspace.Gravity / (2 * math.pi * s.suspensionHz) ^ 2
end

-- put a paint on a built vehicle ("Signature" is the class's own color)
function Builder.paint(model, paint)
	local color = Stats.paintColor(model:GetAttribute("Class"), paint)
	model:SetAttribute("Paint", paint)
	model:SetAttribute("PaintColor", color)
	for _, p in ipairs(model:GetChildren()) do
		if p:IsA("BasePart") and p:GetAttribute("Painted") then
			p.Color = color
		end
	end
end

-- className: a class in VehicleStats; paint: a paint name or "Signature"; cf: where the physics
-- box's centre goes
function Builder.build(className, paint, cf)
	local s = Stats[className]
	assert(type(s) == "table" and s.displayName, "no such vehicle: " .. tostring(className))
	local template = templateOf(className)
	assert(template, "no model for " .. className .. " in ServerStorage.VehicleTemplates")

	local model = Instance.new("Model")
	model.Name = className
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent -- whole and on every device, wherever it is
	model:SetAttribute("Class", className)
	for name, value in pairs(template:GetAttributes()) do
		model:SetAttribute(name, value)
	end

	local chassis = Instance.new("Part")
	chassis.Name = "Chassis"
	local box = template:GetAttribute("Box") or s.chassisSize
	chassis.Size = box
	chassis.Transparency = 1
	chassis.Anchored = true
	chassis.CastShadow = false
	chassis.CollisionGroup = "TT_Vehicles" -- (Garage sets up who bumps into whom)
	local volume = box.X * box.Y * box.Z
	chassis.CustomPhysicalProperties = PhysicalProperties.new(math.clamp(s.mass / volume, 0.01, 100), 0, 0, 100, 1)
	chassis.CFrame = cf
	chassis.Parent = model
	model.PrimaryPart = chassis

	local function attach(part, name)
		local w = Instance.new("Weld")
		w.Name = name
		w.Part0 = chassis
		w.Part1 = part
		w.C0 = cf:ToObjectSpace(part.CFrame)
		part:SetAttribute("Rest", w.C0) -- players' devices move the pieces; this is where they belong
		w.Parent = part
		return w
	end

	for _, piece in ipairs(template:GetChildren()) do
		if piece:IsA("BasePart") then
			local p = piece:Clone()
			p.Anchored = false
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.Massless = true
			p.CFrame = cf * piece.CFrame
			p.Parent = model
			attach(p, "Mount")
		end
	end

	-- driver seat: a VehicleSeat only for its controls (keyboard, gamepad or touch)
	local seat = Instance.new("VehicleSeat")
	seat.Name = "DriverSeat"
	seat.Size = Vector3.new(1.6, 0.4, 1.6)
	seat.Transparency = 1
	seat.CanCollide = false
	seat.CanQuery = false
	seat.CanTouch = false -- nobody is pulled in by brushing past it: there is a prompt for that
	seat.Massless = true
	seat.MaxSpeed = 0
	seat.Torque = 0
	seat.TurnSpeed = 0
	seat.HeadsUpDisplay = false
	local at = template:GetAttribute("Seat") or Vector3.new(0, 0, 0.5)
	seat.CFrame = cf * CFrame.new(at) * CFrame.Angles(math.rad(template:GetAttribute("SeatTurn") or 0), 0, 0)
	seat.Parent = model
	attach(seat, "Mount")

	-- spring mounts at the four wheels, level with the physics box's centre
	local track = template:GetAttribute("Track") or s.track
	local z = { F = template:GetAttribute("FrontZ") or -s.wheelbase / 2, R = template:GetAttribute("RearZ") or s.wheelbase / 2 }
	for _, corner in ipairs({ "FL", "FR", "RL", "RR" }) do
		local mount = Instance.new("Attachment")
		mount.Name = "Mount" .. corner
		mount.Position = Vector3.new((if corner:sub(2, 2) == "L" then -1 else 1) * track / 2, 0, z[corner:sub(1, 1)])
		mount.Parent = chassis
	end
	-- the driver's stabiliser lines this up with the ground (its X axis points up)
	local upright = Instance.new("Attachment")
	upright.Name = "Upright"
	upright.Axis = Vector3.yAxis
	upright.SecondaryAxis = Vector3.xAxis
	upright.Parent = chassis

	local drive = Instance.new("ProximityPrompt")
	drive.Name = "DrivePrompt"
	drive.ActionText = "Drive"
	drive.ObjectText = s.displayName
	drive.KeyboardKeyCode = Enum.KeyCode.E
	drive.GamepadKeyCode = Enum.KeyCode.ButtonX
	drive.RequiresLineOfSight = false
	drive.MaxActivationDistance = 13
	drive.UIOffset = Vector2.new(0, -40)
	drive.Parent = chassis
	local color = drive:Clone()
	color.Name = "ColorPrompt"
	color.ActionText = "Change color"
	color.KeyboardKeyCode = Enum.KeyCode.Q
	color.GamepadKeyCode = Enum.KeyCode.ButtonY
	color.UIOffset = Vector2.new(0, 46)
	color.Parent = chassis

	Builder.paint(model, paint)
	return model
end

return Builder
