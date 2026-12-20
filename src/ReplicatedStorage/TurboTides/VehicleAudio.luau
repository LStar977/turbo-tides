-- Turbo Tides: what a vehicle sounds like, worked out from how it moves: an engine that climbs
-- through its gears, tires squealing in a slide, sand crunching, the boost, bumps, scrapes, landings
-- and the horn. Runs on each device for every driven vehicle in earshot; the driver's own also gets
-- the wind. Which recordings each class uses is in SoundBank.
local Mixer = require(script.Parent:WaitForChild("Mixer"))
local SoundBank = require(script.Parent:WaitForChild("SoundBank"))

local VehicleAudio = {}
VehicleAudio.__index = VehicleAudio

local REACH = 420 -- studs from which a vehicle can be heard

local function lerp(a, b, t)
	return a + (b - a) * t
end
local function smooth(a, b, x)
	local t = math.clamp((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)
end

-- model: a built vehicle; s: its VehicleStats; mine: this device drives it
function VehicleAudio.new(model, s, mine)
	local chassis = model.PrimaryPart
	local voice = SoundBank.Engines[model:GetAttribute("Class")] or SoundBank.Engines.Bubble
	local spot = Instance.new("Attachment")
	spot.Name = "TT_Voice"
	spot.Parent = chassis
	local speaker = Mixer.emitter(spot, REACH, 24)
	local self = setmetatable({
		model = model,
		chassis = chassis,
		s = s,
		mine = mine,
		voice = voice,
		spot = spot,
		idle = Mixer.loop(voice.idle, speaker),
		run = Mixer.loop(voice.run, speaker),
		skid = Mixer.loop(SoundBank.Skid, speaker),
		sand = Mixer.loop(SoundBank.Sand, speaker),
		scrape = Mixer.loop(SoundBank.Scrape, speaker),
		rpm = 0.62, -- a little rev as the driver gets in
		gear = 1,
		load = 0.5,
		shiftAt = -1,
		lastV = chassis.AssemblyLinearVelocity,
		lastPos = chassis.Position,
		hitAt = -1,
		scrapeAt = -1,
		grounded = true,
		fall = 0,
		airFor = 0,
		slide = 0,
	}, VehicleAudio)
	if voice.layer then
		self.layer = Mixer.loop(voice.layer, speaker)
	end
	if voice.extra then -- the tank's treads
		self.extra = Mixer.loop(voice.extra, speaker)
	end
	if mine then
		self.wind = Mixer.loop(SoundBank.Wind, speaker)
		-- what it last ran into, to pick the right bump
		self.touch = chassis.Touched:Connect(function(part)
			if part.CanCollide and not part:IsDescendantOf(model) then
				self.touched, self.touchedAt = part, os.clock()
				if part.Name == "Wall" then
					self.scrapeAt = os.clock()
				end
			end
		end)
	end
	return self
end

-- a bump's sound: wood for fences, bodywork for other vehicles, a thud for anything else
function VehicleAudio:bump(hard)
	local part = if self.touchedAt and os.clock() - self.touchedAt < 0.25 then self.touched else nil
	local kind = SoundBank.Thud
	if part and (part.Name == "Wall" or part.Material == Enum.Material.Wood or part.Material == Enum.Material.WoodPlanks) then
		kind = SoundBank.WoodHit
	elseif part and part.Name == "Chassis" then
		kind = SoundBank.BodyHit
	end
	local pick = kind[math.random(#kind)]
	Mixer.shot(pick, self.chassis, math.clamp(hard, 0.15, 1), 0.92 + math.random() * 0.16)
end

-- m: speed (along the vehicle), throttle, drifting, boosting, sandShare (0..1), grounded
function VehicleAudio:update(dt, m)
	local chassis, s, voice = self.chassis, self.s, self.voice
	if dt <= 0 or not chassis.Parent then
		return
	end
	local now = os.clock()
	local velocity = chassis.AssemblyLinearVelocity
	local pos = chassis.Position
	-- (a computer racer's own top speed is set by its pace: its engine should not scream past it)
	local share = math.abs(m.speed) / (s.topSpeed * (self.model:GetAttribute("Pace") or 1))
	local level = if self.mine then 1 else 0.7 -- in a pack of eight, your own engine stays in front
	local powered = math.abs(m.throttle) > 0.05

	-- ── the engine: revs rise through each gear and drop at the shift
	local edges = voice.gears
	if self.gear < #edges and share > edges[self.gear] then
		self.gear += 1
		self.shiftAt = now
	elseif self.gear > 1 and share < edges[self.gear - 1] - 0.035 then
		self.gear -= 1
	end
	local want = math.max(0.15, share / edges[self.gear])
	if powered and self.gear == 1 then
		want = math.max(want, 0.4) -- pulling away
	end
	if powered and not m.grounded then
		want = 1.08 -- wheels spinning free in the air
	elseif m.drifting then
		want += 0.1
	end
	if m.boosting then
		want += 0.12
	end
	self.rpm = lerp(self.rpm, math.min(want, 1.2), 1 - math.exp(-(if want < self.rpm then 17 else 8) * dt))
	self.load = lerp(self.load, if powered then 1 else 0.42, 1 - math.exp(-9 * dt))
	local rpm = self.rpm * (1 + 0.011 * math.sin(now * 1.9) + 0.007 * math.sin(now * 5.3)) -- never perfectly steady
	local shifting = if now - self.shiftAt < 0.11 then 0.5 else 1
	local running = smooth(0.2, 0.46, rpm)
	self.run:set(running * self.load * shifting * level, lerp(voice.run.low, voice.run.high, rpm))
	if self.layer then
		self.layer:set(running * self.load * shifting * level, lerp(voice.layer.low, voice.layer.high, rpm))
	end
	self.idle:set((1 - running) * (0.6 + 0.4 * self.load) * level, lerp(voice.idle.low, voice.idle.high, math.min(rpm / 0.46, 1)))
	if self.extra then
		self.extra:set(smooth(0.03, 0.35, math.max(share, math.abs(chassis.AssemblyAngularVelocity.Y) * 0.2)) * level, lerp(0.7, 1.5, math.min(share, 1.1)))
	end

	-- ── tires: squealing sideways on the road, crunching on sand
	local side = math.abs(velocity:Dot(chassis.CFrame.RightVector))
	local slide = if m.grounded and s.kind ~= "tank" then smooth(9, 34, side) else 0
	if m.grounded and m.throttle < -0.05 and m.speed > 30 then
		slide = math.max(slide, 0.45) -- hard braking
	end
	self.slide = lerp(self.slide, slide, 1 - math.exp(-12 * dt))
	self.skid:set(self.slide * (1 - m.sandShare) * level, 0.9 + 0.22 * math.min(share, 1.1))
	self.sand:set(if m.grounded then m.sandShare * smooth(4, 70, math.abs(m.speed)) else 0, 0.8 + 0.5 * math.min(share, 1))
	if self.wind then
		self.wind:set(smooth(45, 175, velocity.Magnitude), 0.85 + 0.4 * math.min(velocity.Magnitude / 170, 1))
	end

	-- ── the boost
	if m.boosting and not self.boosting then
		Mixer.shot(SoundBank.Boost, chassis, 1, 1)
		Mixer.shot(SoundBank.BoostZoom, chassis, 0.8, 1)
	end
	self.boosting = m.boosting

	-- ── bumps, scrapes and landings
	local jumped = (pos - self.lastPos).Magnitude > 12 + velocity.Magnitude * dt * 2 -- put back on the track
	if not jumped then
		-- only sideways and lengthwise: the springs deal with up and down
		local change = velocity - self.lastV
		local jolt = Vector3.new(change.X, 0, change.Z).Magnitude - 130 * dt
		if not m.grounded then
			self.fall = math.min(self.fall, velocity.Y)
			self.airFor += dt
		elseif not self.grounded then
			if self.fall < -16 and self.airFor > 0.2 then
				Mixer.shot(SoundBank.Landing, chassis, math.clamp(-self.fall / 75, 0.25, 1), if s.mass > 500 then 0.8 else 1)
				jolt = 0
			end
			self.fall, self.airFor = 0, 0
		end
		if jolt > 13 and now - self.hitAt > 0.18 then
			self.hitAt = now
			self:bump((jolt - 6) / 60)
		end
	end
	self.grounded = m.grounded
	self.lastV, self.lastPos = velocity, pos
	-- scraping: Touched tells when contact begins; this tells that it goes on
	if self.mine and velocity.Magnitude > 14 and now > (self.feelAt or 0) then
		self.feelAt = now + 0.05
		for _, part in ipairs(chassis:GetTouchingParts()) do
			if part.Name == "Wall" then
				self.scrapeAt = now
				break
			end
		end
	end
	local scraping = now - self.scrapeAt < 0.22 and velocity.Magnitude > 14
	self.scrape:set(if scraping then smooth(14, 110, velocity.Magnitude) else 0, 0.85 + 0.35 * math.min(share, 1))
end

function VehicleAudio:honk()
	local horn = self.voice.horn
	Mixer.shot(horn, self.chassis, 1, 1, 600)
end

function VehicleAudio:destroy()
	if self.touch then
		self.touch:Disconnect()
	end
	for _, name in ipairs({ "idle", "run", "layer", "skid", "sand", "scrape", "extra", "wind" }) do
		if self[name] then
			self[name]:destroy()
		end
	end
	self.spot:Destroy()
end

return VehicleAudio
