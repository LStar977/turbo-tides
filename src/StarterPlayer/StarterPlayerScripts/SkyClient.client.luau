-- Turbo Tides: keeps this device's sky at the time of day the race picked (Sky), turns the lighthouse's beam,
-- and makes the boost arrows on the jump run upward.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local TT = ReplicatedStorage:WaitForChild("TurboTides")
local Sky = require(TT:WaitForChild("Sky"))
Sky.start()

local TEAL, WHITE, DIM = Color3.fromRGB(31, 190, 206), Color3.new(1, 1, 1), Color3.fromRGB(20, 120, 150)
RunService.RenderStepped:Connect(function()
	local coast = workspace:FindFirstChild("CoralCoast")
	local now = os.clock()
	local lights = coast and coast:FindFirstChild("NightLights")
	local beacon = lights and lights:FindFirstChild("Beacon")
	if beacon and Sky.now ~= "Day" then
		beacon.CFrame = CFrame.new(beacon.Position) * CFrame.Angles(0, now * (beacon:GetAttribute("Turns") or 0.5), 0)
	end
	local ramp = coast and coast:FindFirstChild("DuneJump")
	if ramp and (workspace.CurrentCamera.CFrame.Position - Vector3.new(-1030, 20, -50)).Magnitude < 500 then
		local lead = (now * 7) % 5 + 1 -- which row is bright
		for _, p in ipairs(ramp:GetChildren()) do
			local k = p:GetAttribute("Beat")
			if k then
				local near = math.max(0, 1 - math.min(math.abs(k - lead), 5 - math.abs(k - lead)))
				p.Color = DIM:Lerp(if p.Size.X > 15 then TEAL else WHITE, 0.35 + 0.65 * near)
			end
		end
	end
end)
