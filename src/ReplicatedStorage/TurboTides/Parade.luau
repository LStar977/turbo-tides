-- Turbo Tides: vehicles that only drive past, for show: behind the title screen. They follow the road by the
-- numbers, with no physics, and exist on this device alone.
--   Parade.start({ { class = "Riptide", paint = "Pink", from = 960, to = 130, at = 0, side = 8, speed = 150 }, ... })
--     from, to: road points it drives between, over and over; at: studs it is ahead at the start; side: studs
--     from the middle of the road
--   Parade.stop()
local RunService = game:GetService("RunService")

local TT = script.Parent
local Builder = require(TT:WaitForChild("VehicleBuilder"))
local CoralCoast = require(TT:WaitForChild("CoralCoast"))
local Stats = require(TT:WaitForChild("VehicleStats"))
local Visuals = require(TT:WaitForChild("VehicleVisuals"))
local VehicleLights = require(TT:WaitForChild("VehicleLights"))
local Sky = require(TT:WaitForChild("Sky"))

local Parade = {}
local cars, conn = {}, nil
local ROAD, N = CoralCoast.Road, #CoralCoast.Road
local STEP = CoralCoast.RoadLength / N

local function point(i)
	local p = ROAD[(i - 1) % N + 1]
	return Vector3.new(p[1], p[2], p[3])
end

-- a place on the road, studs past point 1, and the way it runs there
function Parade.along(s)
	local f = s / STEP
	local i = math.floor(f)
	local t = f - i
	local a, b, c, d = point(i), point(i + 1), point(i + 2), point(i + 3)
	local here = b:Lerp(c, t)
	local way = (c - a):Lerp(d - b, t)
	return here, way.Unit
end

-- a copy of a vehicle to look at: standing at cf (where its physics box's centre goes), wheels on the ground
function Parade.copy(class, paint)
	local source = TT:WaitForChild("ShowVehicles"):WaitForChild(class)
	local model = source:Clone()
	Builder.paint(model, paint)
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") then
			p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
			p.Anchored = p == model.PrimaryPart
		end
	end
	return model
end

-- how far each spring is pressed when it stands still
function Parade.rest(s, model)
	local ride = model:GetAttribute("RideHeight") or 2.5
	local radius = model:GetAttribute("WheelRadius") or s.wheelRadius
	local press = math.clamp(s.suspensionRest - (ride - radius), 0, s.suspensionRest)
	return { FL = press, FR = press, RL = press, RR = press }
end

function Parade.start(list)
	Parade.stop()
	local folder = Instance.new("Folder")
	folder.Name = "TT_Parade"
	folder.Parent = workspace
	for _, entry in ipairs(list) do
		local s = Stats[entry.class]
		local model = Parade.copy(entry.class, entry.paint or "Signature")
		local ride = model:GetAttribute("RideHeight") or 2.5
		model.Parent = folder
		local from = (entry.from - 1) * STEP
		local long = ((entry.to - entry.from) % N) * STEP
		local car = {
			model = model,
			visual = Visuals.new(model, s),
			lights = VehicleLights.new(model, s, false),
			rest = Parade.rest(s, model),
			entry = entry,
			from = from,
			long = long,
			gone = entry.at or 0,
			ride = ride,
		}
		car.lights:set(Sky.now)
		table.insert(cars, car)
	end
	cars.folder = folder
	cars.sky = Sky.changed:Connect(function(clock)
		for _, car in ipairs(cars) do
			car.lights:set(clock)
		end
	end)
	conn = RunService.RenderStepped:Connect(function(dt)
		local now = os.clock()
		for _, car in ipairs(cars) do
			local e = car.entry
			car.gone = (car.gone + e.speed * dt) % car.long
			local here, way = Parade.along(car.from + car.gone)
			local right = Vector3.new(-way.Z, 0, way.X).Unit
			local sway = (e.side or 0) + 1.2 * math.sin(now * 0.6 + e.speed)
			local at = here + right * sway + Vector3.new(0, car.ride + 0.04 * math.sin(now * 21 + e.speed), 0)
			car.model.PrimaryPart.CFrame = CFrame.lookAt(at, at + way)
			car.lights:face(workspace.CurrentCamera.CFrame.Position)
			car.visual:update(dt, { speed = e.speed, steer = 0, comp = car.rest, grounded = true, yaw = 0, braking = false })
			car.lights:follow(car.visual.turn)
		end
	end)
end

function Parade.stop()
	if conn then
		conn:Disconnect()
		conn = nil
	end
	if cars.sky then
		cars.sky:Disconnect()
	end
	if cars.folder then
		cars.folder:Destroy()
	end
	cars = {}
end

return Parade
