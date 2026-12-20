-- Turbo Tides, milestone M1: a test track on the baseplate for tuning the driving.
-- Run once in Studio's edit session:   node tools/studio.mjs luau studio/build_test_track.luau
-- An oval of road (two 300-stud straights joined by 110-stud-radius turns, 44 studs wide) with
-- red-and-white curbs, plus a jump ramp, a sand patch and a cone slalom in the infield.
local old = workspace:FindFirstChild("TestTrack")
if old then
	old:Destroy()
end
local track = Instance.new("Folder")
track.Name = "TestTrack"

local ASPHALT = Color3.fromRGB(62, 64, 70)
local RED, WHITE = Color3.fromRGB(214, 58, 52), Color3.fromRGB(240, 240, 240)
local R, HALF, WIDTH = 110, 150, 44

local function block(name, size, cf, color, material)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = track
	return p
end

-- straights
for _, x in ipairs({ -R, R }) do
	block("Straight", Vector3.new(WIDTH, 0.4, HALF * 2), CFrame.new(x, 0.2, 0), ASPHALT, Enum.Material.Asphalt)
end
-- the two turns, in 24 segments each, with curbs on both edges
local N = 24
for _, turn in ipairs({ { z = -HALF, from = math.pi }, { z = HALF, from = 0 } }) do
	local dTheta = math.pi / N
	for i = 0, N - 1 do
		local theta = turn.from + (i + 0.5) * dTheta
		local dir = Vector3.new(math.cos(theta), 0, math.sin(theta))
		local tangent = Vector3.new(-math.sin(theta), 0, math.cos(theta))
		local centre = Vector3.new(0, 0.2, turn.z) + dir * R
		local len = 2 * R * math.sin(dTheta / 2) * 1.08
		block("Turn", Vector3.new(WIDTH, 0.4, len), CFrame.lookAt(centre, centre + tangent), ASPHALT, Enum.Material.Asphalt)
		for _, edge in ipairs({ -1, 1 }) do
			local r = R + edge * (WIDTH / 2 + 1)
			local p = Vector3.new(0, 0.35, turn.z) + dir * r
			local l = 2 * r * math.sin(dTheta / 2) * 1.02
			block("Curb", Vector3.new(2, 0.3, l), CFrame.lookAt(p, p + tangent), i % 2 == 0 and RED or WHITE)
		end
	end
end
-- start/finish line across the left straight
for i = 0, 10 do
	for j = 0, 1 do
		block("StartLine", Vector3.new(4, 0.05, 2), CFrame.new(-R - WIDTH / 2 + 2 + i * 4, 0.43, -1 + j * 2), (i + j) % 2 == 0 and Color3.new(0.1, 0.1, 0.1) or WHITE)
	end
end

-- infield: a jump ramp (14 degrees, 30 long, rising toward -Z), a sand patch and a cone slalom
local angle = math.rad(14)
block("JumpRamp", Vector3.new(20, 1, 30), CFrame.new(55, 15 * math.sin(angle), 70) * CFrame.Angles(angle, 0, 0), Color3.fromRGB(255, 205, 50))
block("SandPatch", Vector3.new(70, 0.4, 70), CFrame.new(-50, 0.2, 75), Color3.fromRGB(244, 217, 166), Enum.Material.Sand)
for i = 0, 5 do
	local cone = block("Cone", Vector3.new(2, 3, 2), CFrame.new((i % 2 == 0) and -6 or 6, 1.5, -70 - i * 14), Color3.fromRGB(255, 107, 91))
	cone.Shape = Enum.PartType.Cylinder
	cone.Size = Vector3.new(3, 2.4, 2.4)
	cone.CFrame = CFrame.new(cone.Position) * CFrame.Angles(0, 0, math.rad(90))
end

track.Parent = workspace
return ("built TestTrack: %d parts"):format(#track:GetChildren())
