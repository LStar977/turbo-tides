-- Turbo Tides: a vehicle's lights after dark: headlights that light the road, a soft flare on each lamp, a
-- glow in the color of its paint on the road underneath, and brighter taillights. Made on each device, for
-- every vehicle it animates; off in the sun.
--   local lights = VehicleLights.new(model, stats, mine)    mine: this device drives it
--   lights:set("Night")        the time of day (Sky.now)
--   lights:face(eye)           every frame: the flares only show from in front
--   lights:follow(turn)        every frame: the lamps go with a body that leans or does a trick (Visuals.turn)
--   lights:destroy()
local VehicleLights = {}
VehicleLights.__index = VehicleLights

-- where the headlights are, from the physics box's centre: half the distance between them, height, and how
-- far forward of the front wheels (z) or of the centre (nose), in studs; one: a single lamp in the middle
local LAMPS = {
	Bubble = { x = 2.3, y = 0.9, z = -2.9 },
	Riptide = { x = 2.6, y = 0.45, z = -3.1 },
	Breaker = { x = 2.5, y = 0.75, z = -3.2 },
	Swell = { x = 0, y = 1.5, nose = -2.9, one = true },
	DuneHopper = { x = 1.5, y = 1.7, z = -1.4 },
	Sandcastle = { x = 2.6, y = 1.4, z = -2.6 },
	BigWave = { x = 2.7, y = 2.9, z = -2.6 },
}
local GLOW = require(script.Parent:WaitForChild("UiImages")).SoftGlow.id
local WHITE = Color3.fromRGB(255, 240, 210)

function VehicleLights.new(model, s, mine)
	local chassis = model.PrimaryPart
	local at = LAMPS[model:GetAttribute("Class")] or LAMPS.Bubble
	local front = at.nose or (model:GetAttribute("FrontZ") or -s.wheelbase / 2) + at.z
	local self = setmetatable({ model = model, parts = {}, flares = {}, switches = {}, skins = {}, lamps = {}, turn = CFrame.identity }, VehicleLights)
	local function mount(name, cf)
		local a = Instance.new("Attachment")
		a.Name = name
		a.CFrame = cf
		a.Parent = chassis
		table.insert(self.parts, a)
		return a
	end
	local function lamp(name, cf)
		local a = mount(name, cf)
		table.insert(self.lamps, { at = a, rest = cf })
		return a
	end
	-- one wide beam for both headlights: cheaper than two, and looks the same on the road
	local beam = Instance.new("SpotLight")
	beam.Face = Enum.NormalId.Front
	beam.Angle, beam.Range, beam.Brightness, beam.Color = 72, if mine then 60 else 46, if mine then 5 else 3, WHITE
	beam.Shadows = false
	beam.Enabled = false
	beam.Parent = lamp("HeadBeam", CFrame.new(0, at.y + 0.6, front) * CFrame.Angles(math.rad(-9), 0, 0))
	table.insert(self.switches, beam)
	for _, side in ipairs(if at.one then { 0 } else { -1, 1 }) do
		local a = lamp("HeadFlare", CFrame.new(side * at.x, at.y, front))
		local flare = Instance.new("ParticleEmitter")
		flare.Texture = GLOW
		flare.Color = ColorSequence.new(WHITE)
		flare.Size = NumberSequence.new(2.6)
		flare.Transparency = NumberSequence.new(0.35)
		flare.Lifetime = NumberRange.new(0.2)
		flare.Rate = 12
		flare.Speed = NumberRange.new(0)
		flare.LockedToPart = true
		flare.LightEmission, flare.LightInfluence, flare.Brightness = 1, 0, 1.2
		flare.ZOffset = 0.2
		flare.Enabled = false
		flare.Parent = a
		table.insert(self.flares, flare)
	end
	local paint = model:GetAttribute("PaintColor") or Color3.new(1, 1, 1)
	local h, sat, v = paint:ToHSV()
	local under = Instance.new("PointLight")
	under.Color = Color3.fromHSV(h, math.min(1, sat * 1.15), math.max(v, 0.75))
	under.Range, under.Brightness, under.Shadows = 12, 2.4, false
	under.Enabled = false
	under.Parent = mount("UnderGlow", CFrame.new(0, -(model:GetAttribute("RideHeight") or 2.5) + 0.9, 0))
	table.insert(self.switches, under)
	self.under = under
	return self
end

function VehicleLights:set(clock)
	local on = clock ~= "Day"
	self.on = on
	for _, s in ipairs(self.switches) do
		s.Enabled = on and (s ~= self.under or clock == "Night")
	end
end

function VehicleLights:face(eye)
	local chassis = self.model.PrimaryPart
	local show = self.on and chassis ~= nil and (eye - chassis.Position):Dot(chassis.CFrame.LookVector) > 4
	if show ~= self.facing then
		self.facing = show
		for _, flare in ipairs(self.flares) do
			flare.Enabled = show
		end
	end
end

function VehicleLights:follow(turn)
	if self.on and turn and turn ~= self.turn then
		self.turn = turn
		for _, l in ipairs(self.lamps) do
			l.at.CFrame = turn * l.rest
		end
	end
end

function VehicleLights:destroy()
	for _, a in ipairs(self.parts) do
		a:Destroy()
	end
end

return VehicleLights
