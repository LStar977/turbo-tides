-- Turbo Tides: a computer racer's body, for vehicles you can see the driver on: a blocky figure in a
-- racing suit and helmet, built in the same riding pose a player takes (VehicleStats pose). It is
-- welded to the vehicle piece by piece like the vehicle's own pieces, so it leans into turns too.
local RiderDoll = {}

local DARK, GLASS, WHITE = Color3.fromRGB(34, 36, 44), Color3.fromRGB(28, 34, 52), Color3.fromRGB(245, 246, 248)

local function turn(x, y)
	return CFrame.Angles(0, math.rad(y or 0), 0) * CFrame.Angles(math.rad(x), 0, 0)
end

-- model: a built vehicle; pose: VehicleStats pose; suit: the racer's color
function RiderDoll.add(model, pose, suit)
	local chassis = model.PrimaryPart
	local function piece(name, size, at, color, shape)
		local p = Instance.new("Part")
		p.Name = name
		p.Shape = shape or Enum.PartType.Block
		p.Size = size
		p.Color = color
		p.Material = Enum.Material.SmoothPlastic
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.CanCollide, p.CanQuery, p.CanTouch, p.Massless = false, false, false, true
		p.CFrame = chassis.CFrame * at
		local w = Instance.new("Weld")
		w.Name = "Mount"
		w.Part0, w.Part1 = chassis, p
		w.C0 = at
		p:SetAttribute("Rest", at)
		p:SetAttribute("Driver", true)
		w.Parent = p
		p.Parent = model
		return p
	end
	-- joint positions are those of a standard blocky avatar sitting in the seat
	local seat = CFrame.new(model:GetAttribute("Seat") or Vector3.zero) * CFrame.Angles(math.rad(model:GetAttribute("SeatTurn") or 0), 0, 0)
	local root = seat * CFrame.new(0, 1.7, 0)
	local hips = root * CFrame.new(0, -0.8, 0)
	local chest = root * CFrame.new(0, -0.6, 0) * turn(-(pose.waist or 0)) * CFrame.new(0, 0.8, 0)
	local head = chest * CFrame.new(0, 0.8, 0) * turn(pose.head or 0) * CFrame.new(0, 0.66, 0)
	piece("Hips", Vector3.new(1.94, 0.5, 0.96), hips, DARK)
	piece("Chest", Vector3.new(1.96, 1.6, 0.98), chest, suit)
	piece("Stripe", Vector3.new(0.5, 1.62, 1.0), chest, WHITE)
	piece("Helmet", Vector3.one * 1.72, head, suit, Enum.PartType.Ball)
	piece("Visor", Vector3.new(1.3, 0.56, 0.7), head * CFrame.new(0, 0.06, -0.58), GLASS)
	piece("HelmetStripe", Vector3.new(0.34, 1.76, 1.5), head * CFrame.new(0, 0.02, 0.14), WHITE, Enum.PartType.Block)
	for _, side in ipairs({ -1, 1 }) do
		local shoulder = chest * CFrame.new(side, 0.56, 0) * turn(pose.arm or 40, -side * (pose.armOut or 0))
		local upper = shoulder * CFrame.new(side * 0.46, -0.394, 0)
		local lower = upper * CFrame.new(0, -0.334, 0) * turn(pose.elbow or 0) * CFrame.new(0, -0.259, 0)
		piece("UpperArm", Vector3.new(0.88, 1.16, 0.88), upper, suit)
		piece("LowerArm", Vector3.new(0.84, 1.04, 0.84), lower, suit)
		piece("Glove", Vector3.new(0.92, 0.42, 0.92), lower * CFrame.new(0, -0.6, 0), WHITE)
		local hip = hips * CFrame.new(side * 0.5, -0.2, 0) * turn(pose.thigh or 88, -side * (pose.spread or 8))
		local thigh = hip * CFrame.new(0, -0.421, 0)
		local shin = thigh * CFrame.new(0, -0.401, 0) * turn(-(pose.knee or 88)) * CFrame.new(0, -0.379, 0)
		piece("Thigh", Vector3.new(0.94, 1.2, 0.94), thigh, suit)
		piece("Shin", Vector3.new(0.9, 1.18, 0.9), shin, suit)
		piece("Boot", Vector3.new(0.96, 0.42, 1.16), shin * CFrame.new(0, -0.66, -0.08), DARK)
	end
end

return RiderDoll
