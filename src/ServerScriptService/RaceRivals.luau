-- Turbo Tides: the computer racers. Seven characters, each with their own vehicle, paint and way of
-- driving, fill the empty places on the starting grid. They drive with the same physics as players, so
-- they bump, slide and fly like everybody else. The ones near a player are driven by that player's
-- device (RivalHost), so touching them feels right; the rest are driven here.
-- To keep races close whatever a player drives, every rival's speed is set from the player's vehicle,
-- then eased a little when they pull away and raised a little when they fall behind.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TT = ReplicatedStorage:WaitForChild("TurboTides")
local Stats = require(TT:WaitForChild("VehicleStats"))
local Builder = require(TT:WaitForChild("VehicleBuilder"))
local RaceProgress = require(TT:WaitForChild("RaceProgress"))
local RivalPilot = require(TT:WaitForChild("RivalPilot"))
local RiderDoll = require(script.Parent:WaitForChild("RiderDoll"))

local RaceRivals = {}
local Rival = {}
Rival.__index = Rival

-- lane: where they like to drive, studs off the racing line; nerve: how fast they take bends;
-- flair: how often they drift
local CAST = {
	{ name = "Sunny Rae", class = "Bubble", paint = "Yellow", lane = 3, nerve = 0.4, flair = 0.6 },
	{ name = "Kiki Splash", class = "Riptide", paint = "Pink", lane = -2, nerve = 0.9, flair = 0.5 },
	{ name = "Big Kahuna", class = "Breaker", paint = "Red", lane = 4, nerve = 0.6, flair = 1 },
	{ name = "Breezy", class = "Swell", paint = "Black", lane = -4, nerve = 1, flair = 0.5 },
	{ name = "Rocket Crab", class = "DuneHopper", paint = "Green", lane = 1, nerve = 0.7, flair = 0.8 },
	{ name = "Captain Kelp", class = "Sandcastle", paint = "Signature", lane = 0, nerve = 0.5, flair = 0 },
	{ name = "Coco Loco", class = "BigWave", paint = "Blue", lane = -3, nerve = 0.8, flair = 0.6 },
}

-- each class's flying lap with a computer driver at its built speed, in seconds; and how its laps
-- change with its pace, slower and faster (lap = LAP / pace ^ that). All measured on Coral Coast: fast
-- cars gain less from going faster, since the bends hold them up
local LAP = { Bubble = 61.6, Riptide = 45.9, Breaker = 49.1, Swell = 45.4, DuneHopper = 51, Sandcastle = 70.6, BigWave = 55.6 }
local SLOWER = { Bubble = 0.93, Riptide = 0.85, Breaker = 0.79, Swell = 0.83, DuneHopper = 0.94, Sandcastle = 1.04, BigWave = 0.91 }
local FASTER = { Bubble = 0.78, Riptide = 0.49, Breaker = 0.62, Swell = 0.68, DuneHopper = 0.88, Sandcastle = 0.98, BigWave = 0.89 }

-- the pace at which a class laps in this many seconds
local function paceFor(class, lap)
	local gain = LAP[class] / lap
	return math.clamp(gain ^ (1 / (if gain < 1 then SLOWER else FASTER)[class]), 0.5, 1.3)
end

function RaceRivals.lapOf(class)
	return LAP[class] or LAP.Bubble
end

local NEAR, FAR = 280, 420 -- studs: closer than NEAR a player's device takes over, beyond FAR the server does

-- which vehicles take the sand shortcut
local SAND = { DuneHopper = true, BigWave = true, Sandcastle = true }

-- count characters, in a random order
function RaceRivals.cast(count)
	local rng, pool, out = Random.new(), table.clone(CAST), {}
	for i = #pool, 2, -1 do
		local j = rng:NextInteger(1, i)
		pool[i], pool[j] = pool[j], pool[i]
	end
	for i = 1, math.min(count, #pool) do
		out[i] = pool[i]
	end
	return out
end

-- a name over a racer's vehicle (players' too); each device adds the place and hides its own (RaceClient)
function RaceRivals.tag(model, name)
	RaceRivals.untag(model)
	local color = model:GetAttribute("PaintColor") or Color3.new(1, 1, 1)
	local tag = Instance.new("BillboardGui")
	tag.Name = "NameTag"
	tag.Adornee = model.PrimaryPart
	tag.Size = UDim2.fromOffset(150, 30)
	tag.StudsOffsetWorldSpace = Vector3.new(0, model:GetExtentsSize().Y * 0.5 + 3.2, 0)
	tag.MaxDistance = 260
	tag.LightInfluence = 0
	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Text = name
	label.Parent = tag
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2.5
	stroke.Color = color:Lerp(Color3.new(0, 0, 0), 0.55)
	stroke.Parent = label
	tag:SetAttribute("Racer", name)
	tag.Parent = model
end
function RaceRivals.untag(model)
	local tag = model:FindFirstChild("NameTag")
	if tag then
		tag:Destroy()
	end
end

-- who: a character; slot: where the vehicle's centre goes (already at its riding height); config: the
-- track's progress settings; host: the player whose device drives it first (nil: the server). It
-- waits, held, for the race.
function RaceRivals.spawn(who, slot, config, host)
	local s = Stats[who.class]
	local rng = Random.new()
	local model = Builder.build(who.class, who.paint, slot)
	model.Name = who.name
	for name, value in pairs({
		Rival = who.name,
		Route = if SAND[who.class] then "sand" else "road",
		Lane = who.lane,
		Nerve = who.nerve,
		Flair = who.flair,
		Seed = rng:NextInteger(1, 1e6),
		Wait = 0.05 + rng:NextNumber() * 0.4,
		Pace = 1,
		TT_Hold = true,
	}) do
		model:SetAttribute(name, value)
	end
	for _, d in ipairs(model.PrimaryPart:GetChildren()) do
		if d:IsA("ProximityPrompt") then
			d:Destroy()
		end
	end
	local color = model:GetAttribute("PaintColor")
	if s.driver == "seen" then
		RiderDoll.add(model, s.pose or {}, color)
	end
	RaceRivals.tag(model, who.name)
	local self = setmetatable({
		name = who.name,
		class = who.class,
		car = model,
		config = config,
		progress = RaceProgress.new(config),
		base = 1, -- its speed for this race, before easing
		pace = 1,
		honkAt = 0,
		waited = 0,
	}, Rival)
	model.Parent = workspace:WaitForChild("Vehicles")
	-- carries its weight for the moment between one device letting go of it and the next taking over
	local chassis = model.PrimaryPart
	local bridge = Instance.new("VectorForce")
	bridge.Name = "TT_Bridge"
	bridge.Attachment0 = chassis:FindFirstChild("Upright")
	bridge.RelativeTo = Enum.ActuatorRelativeTo.World
	bridge.ApplyAtCenterOfMass = true
	bridge.Enabled = false
	bridge.Parent = chassis
	self.bridge = bridge
	chassis.Anchored = false
	self:handTo(host)
	return self
end

-- who drives it from now on: a player's device, or nil for the server
function Rival:handTo(host)
	local chassis = self.car.PrimaryPart
	if not chassis then
		return
	end
	if self.pilot then
		self.pilot:destroy()
		self.pilot = nil
	end
	self.host = host
	if host then
		-- (weighed now: an anchored vehicle, as it is when built, weighs infinity)
		self.bridge.Force = Vector3.new(0, chassis.AssemblyMass * workspace.Gravity, 0)
	end
	self.bridge.Enabled = host ~= nil and chassis.AssemblyMass < 1e6
	self.bridgeUntil = os.clock() + 0.6
	self.car:SetAttribute("Host", if host then host.UserId else 0)
	chassis:SetNetworkOwner(host)
	if not host then
		self.pilot = RivalPilot.new(self.car, self.config, true)
	end
end

-- hand it to the nearest of these players { player, at } when it comes close, and back when it is far
function Rival:chooseHost(nearby)
	local chassis = self.car.PrimaryPart
	if not chassis then
		return
	end
	local best, choice = NEAR, nil
	for _, n in ipairs(nearby) do
		local d = (n.at - chassis.Position).Magnitude
		if n.player == self.host then
			d -= FAR - NEAR -- it stays with the same player unless another is much nearer
		end
		if d < best then
			best, choice = d, n.player
		end
	end
	if choice ~= self.host then
		self:handTo(choice)
	end
end

-- before every physics step: drive it, if the server is the one driving
function Rival:step(dt, others)
	if self.bridge.Enabled and os.clock() > self.bridgeUntil then
		self.bridge.Enabled = false
	end
	if self.pilot and self.car.Parent then
		self.pilot:step(dt, others)
	end
end

function Rival:setPace(pace)
	self.pace = pace
	if math.abs(pace - (self.told or 0)) > 0.004 then
		self.told = pace
		self.car:SetAttribute("Pace", pace)
	end
end

-- set every rival's speed so their laps come out near the player's. level: the player's own laps
-- compared with a near-perfect one (1.1 = a tenth slower). The quickest rival laps like the player at
-- their best, so first place has to be earned; the slowest are easy to pass.
function RaceRivals.setPace(rivals, playerClass, level)
	local order = table.clone(rivals)
	local rng = Random.new()
	for i = #order, 2, -1 do
		local j = rng:NextInteger(1, i)
		order[i], order[j] = order[j], order[i]
	end
	for i, r in ipairs(order) do
		local rank = if #order > 1 then (i - 1) / (#order - 1) else 0.5
		local lap = LAP[playerClass] * level * (1 + 0.13 * rank)
		r.base = paceFor(r.class, lap)
		r:setPace(r.base)
	end
end

-- ease off when out in front of the leading player, push on when behind; gap: road points (6 studs)
-- ahead of them
function Rival:ease(gap, dt)
	local want = self.base
	if gap > 8 then
		want *= 1 - 0.15 * math.clamp((gap - 8) / 80, 0, 1)
	elseif gap < -6 then
		want *= 1 + 0.12 * math.clamp((-gap - 6) / 60, 0, 1)
	end
	self:setPace(self.pace + (want - self.pace) * math.min(1, dt * 0.6))
end

-- stuck behind a player for a moment? (true: time for a friendly honk)
function Rival:impatient(cars, now, dt)
	local chassis = self.car.PrimaryPart
	if not chassis then
		return false
	end
	local at = chassis.CFrame
	local speed = chassis.AssemblyLinearVelocity.Magnitude
	local behind = false
	for _, car in ipairs(cars) do
		local to = at:PointToObjectSpace(car.Position) -- ahead is below zero
		if to.Z < -6 and to.Z > -24 and math.abs(to.X) < 6 and speed > 20 and car.AssemblyLinearVelocity.Magnitude < speed + 5 then
			behind = true
		end
	end
	self.waited = if behind then self.waited + dt else 0
	if self.waited > 1.4 and now > self.honkAt then
		self.honkAt = now + 7 + math.random() * 6
		return true
	end
	return false
end

-- gone from the track: at once, or fading away first (VehicleView does that part)
function Rival:remove(fade)
	if self.pilot then
		self.pilot:destroy()
		self.pilot = nil
	end
	if fade then
		self.car:SetAttribute("Host", 0)
		self.car:SetAttribute("Leaving", true)
		if self.car.PrimaryPart then
			self.car.PrimaryPart.Anchored = true
		end
		task.delay(0.7, self.car.Destroy, self.car)
	else
		self.car:Destroy()
	end
end

return RaceRivals
