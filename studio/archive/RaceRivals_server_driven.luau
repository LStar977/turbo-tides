-- Turbo Tides: the computer racers. Seven characters, each with their own vehicle, paint and way of
-- driving, fill the empty places on the starting grid. They drive with the same physics as players
-- (CarPhysics, run here on the server), so they bump, slide and fly like everybody else.
-- To keep races close whatever a player drives, every rival's speed is set from the player's vehicle,
-- then eased a little when they pull away and raised a little when they fall behind.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TT = ReplicatedStorage:WaitForChild("TurboTides")
local Stats = require(TT:WaitForChild("VehicleStats"))
local Builder = require(TT:WaitForChild("VehicleBuilder"))
local CarPhysics = require(TT:WaitForChild("CarPhysics"))
local RaceProgress = require(TT:WaitForChild("RaceProgress"))
local RivalDriver = require(script.Parent:WaitForChild("RivalDriver"))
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

-- each class's flying lap with a computer driver at its built speed, in seconds (measured)
local LAP = { Bubble = 62, Riptide = 45.5, Breaker = 49.7, Swell = 47, DuneHopper = 51.7, Sandcastle = 71, BigWave = 56.8 }

function RaceRivals.lapOf(class)
	return LAP[class] or LAP.Bubble
end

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

local function nameTag(model, name, color)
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
	tag.Parent = model
end

-- who: a character; slot: where the vehicle's centre goes (already at its riding height)
function RaceRivals.spawn(who, slot, config)
	local s = Stats[who.class]
	local model = Builder.build(who.class, who.paint, slot)
	model.Name = who.name
	model:SetAttribute("Rival", who.name)
	for _, d in ipairs(model.PrimaryPart:GetChildren()) do
		if d:IsA("ProximityPrompt") then
			d:Destroy()
		end
	end
	local color = model:GetAttribute("PaintColor")
	if s.driver == "seen" then
		RiderDoll.add(model, s.pose or {}, color)
	end
	nameTag(model, who.name, color)
	model.Parent = workspace:WaitForChild("Vehicles")
	local chassis = model.PrimaryPart
	chassis.Anchored = false
	chassis:SetNetworkOwner(nil) -- the server drives it
	local rng = Random.new()
	local self = setmetatable({
		name = who.name,
		who = who,
		class = who.class,
		car = model,
		s = s,
		physics = CarPhysics.new(model, s, { model }),
		driver = RivalDriver.new(config, if SAND[who.class] then "sand" else "road", {
			lane = who.lane,
			nerve = who.nerve,
			flair = who.flair,
			seed = rng:NextInteger(1, 1e6),
		}),
		progress = RaceProgress.new(config),
		width = math.max(model:GetAttribute("Width") or 7, 4),
		base = 1, -- its speed for this race, before easing
		pace = 1,
		wait = 0.05 + rng:NextNumber() * 0.4, -- how late it reacts to GO
		lostFor = 0,
		stuckFor = 0,
		honkAt = 0,
	}, Rival)
	self.physics.width = self.width
	return self
end

-- set every rival's speed so their laps come out near the player's. LAP is a near-perfect lap, so
-- even the quickest rival aims a little above it; the slowest are easy to pass
function RaceRivals.setPace(rivals, playerClass, difficulty)
	local order = table.clone(rivals)
	local rng = Random.new()
	for i = #order, 2, -1 do
		local j = rng:NextInteger(1, i)
		order[i], order[j] = order[j], order[i]
	end
	for i, r in ipairs(order) do
		local rank = if #order > 1 then (i - 1) / (#order - 1) else 0.5
		local lap = LAP[playerClass] * (1.03 + 0.12 * rank) * difficulty
		r.base = math.clamp(LAP[r.class] / lap, 0.6, 1.3)
	end
end

-- ease off far ahead of the leading player, push on far behind; gap: road points ahead of them
function Rival:ease(gap, dt)
	local want = self.base
	if gap > 25 then
		want *= 1 - 0.12 * math.clamp((gap - 25) / 130, 0, 1)
	elseif gap < -20 then
		want *= 1 + 0.1 * math.clamp((-gap - 20) / 130, 0, 1)
	end
	self.pace += (want - self.pace) * math.min(1, dt * 0.6)
end

-- one physics step. others: every vehicle on the track; racing: seconds since GO (nil before it)
function Rival:step(dt, others, racing)
	local model, physics = self.car, self.physics
	local chassis = model.PrimaryPart
	if not chassis then
		return
	end
	local hold = model:GetAttribute("TT_Hold") == true
	local input
	if hold or not racing or racing < self.wait then
		input = { throttle = 0, steer = 0, hold = true }
	else
		input = self.driver:decide(dt, physics, self.pace, others)
	end
	input.pace = self.pace
	physics:step(dt, input)
	-- what other devices need to show it: pedals and boost
	local pedal = if input.hold then 0 else math.sign(input.throttle)
	if pedal ~= self.pedal then
		self.pedal = pedal
		model:SetAttribute("Throttle", pedal)
	end
	local boosting = physics.boostTime > 0
	if boosting ~= self.boosting then
		self.boosting = boosting
		model:SetAttribute("Boost", boosting or nil)
	end
	-- upside down, in the sea, off the road or getting nowhere: back onto the track
	if racing and not hold then
		self.lostFor = if (self.driver.off or 0) > 70 then self.lostFor + dt else 0
		-- getting nowhere: the progress kept by the race has not grown for a while
		self.stuckFor = if self.progress.at > (self.reached or 0) + 1 then 0 else self.stuckFor + dt
		if self.stuckFor == 0 then
			self.reached = self.progress.at
		end
		if physics.flipTime > 1.5 or chassis.Position.Y < -1.5 or self.lostFor > 2.5 or self.stuckFor > 4.5 then
			self:putBack(others)
		end
	end
end

function Rival:putBack(others)
	local p = self.progress
	local i = p.spotIndex or 1
	local chassis = self.car.PrimaryPart
	-- a little farther back if someone is in the way
	for _ = 1, 6 do
		local at, free = p:frame(i).Position, true
		for _, o in ipairs(others) do
			if o.chassis ~= chassis and (o.pos - at).Magnitude < 14 then
				free = false
			end
		end
		if free then
			break
		end
		i = math.max(1, i - 3)
	end
	local spot = p:frame(i) + Vector3.new(0, (self.car:GetAttribute("RideHeight") or 2.5) + 0.8, 0)
	chassis.CFrame = spot
	chassis.AssemblyLinearVelocity = spot.LookVector * 35
	chassis.AssemblyAngularVelocity = Vector3.zero
	self.physics:calm()
	self.driver:relocate()
	self.lostFor, self.stuckFor = 0, 0
	self.putBacks = (self.putBacks or 0) + 1
end

function Rival:remove()
	self.physics:destroy()
	self.car:Destroy()
end

return RaceRivals
