-- Turbo Tides: the time of day. Three looks for the same track: a sunny late morning, a sunset with the sun
-- low over the sea at the end of the start straight, and a moonlit night with every lamp, window and
-- headlight on. Runs on each player's device, so the menu can show one while a race runs in another.
--   Sky.start()                    once, from a client script: follows the race's choice (TT_Clock on workspace)
--   Sky.preview("Night" or nil)    show another one on this device for now (the menu does)
--   Sky.now                        "Day", "Sunset" or "Night": what this device shows
--   Sky.changed                    a signal for whoever else has lights to switch
-- Lamps are parts tagged TT_Lamp (studio/coast/night.luau): On and Off colors as attributes, any Lights and
-- effects inside. Those with NightOnly wait for the night; the rest already come on at sunset.
local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")

local Sky = { now = "Day" }
local changed = Instance.new("BindableEvent")
Sky.changed = changed.Event

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- hour: the clock, counting down from morning through sunset into the night before, so switching looks like
-- the sun going down; north: which way the sun's path leans (the sea lies to the south and east)
Sky.Looks = {
	Day = {
		hour = 10.4,
		north = 18,
		lighting = { Ambient = rgb(84, 88, 100), OutdoorAmbient = rgb(142, 146, 156), Brightness = 2.7, ColorShift_Top = rgb(14, 8, 0), ExposureCompensation = 0.12, EnvironmentDiffuseScale = 1, EnvironmentSpecularScale = 1 },
		Atmosphere = { Density = 0.27, Offset = 0.15, Color = rgb(205, 228, 245), Decay = rgb(150, 200, 220), Glare = 0.15, Haze = 1.2 },
		Bloom = { Intensity = 0.35, Size = 24, Threshold = 1.4 },
		Grade = { Brightness = 0.02, Contrast = 0.07, Saturation = 0.14, TintColor = rgb(255, 252, 244) },
		SunRays = { Intensity = 0.05, Spread = 0.7 },
		Sky = { StarCount = 0, SunAngularSize = 13, MoonAngularSize = 0 },
		Clouds = { Cover = 0.5, Density = 0.5, Color = rgb(255, 255, 255) },
		water = { WaterColor = rgb(16, 116, 140), WaterReflectance = 0.3, WaterTransparency = 0.38 },
	},
	Sunset = {
		hour = 6.42,
		north = 60,
		lighting = { Ambient = rgb(98, 72, 92), OutdoorAmbient = rgb(150, 104, 112), Brightness = 2.8, ColorShift_Top = rgb(70, 28, 0), ExposureCompensation = 0.04, EnvironmentDiffuseScale = 0.8, EnvironmentSpecularScale = 1 },
		Atmosphere = { Density = 0.33, Offset = 0.1, Color = rgb(255, 172, 118), Decay = rgb(212, 88, 108), Glare = 0.3, Haze = 1.95 },
		Bloom = { Intensity = 0.4, Size = 26, Threshold = 1.3 },
		Grade = { Brightness = 0.02, Contrast = 0.1, Saturation = 0.22, TintColor = rgb(255, 232, 214) },
		SunRays = { Intensity = 0.12, Spread = 0.85 },
		Sky = { StarCount = 400, SunAngularSize = 12, MoonAngularSize = 0 },
		Clouds = { Cover = 0.56, Density = 0.42, Color = rgb(255, 158, 138) },
		water = { WaterColor = rgb(96, 74, 120), WaterReflectance = 0.6, WaterTransparency = 0.3 },
	},
	Night = {
		hour = -4.3,
		north = 60,
		lighting = { Ambient = rgb(60, 70, 112), OutdoorAmbient = rgb(86, 102, 156), Brightness = 2.6, ColorShift_Top = rgb(10, 22, 60), ExposureCompensation = 0.5, EnvironmentDiffuseScale = 0.5, EnvironmentSpecularScale = 0.8 },
		Atmosphere = { Density = 0.3, Offset = 0.2, Color = rgb(64, 88, 150), Decay = rgb(22, 30, 70), Glare = 0, Haze = 1.1 },
		Bloom = { Intensity = 0.95, Size = 34, Threshold = 0.95 },
		Grade = { Brightness = 0.03, Contrast = 0.12, Saturation = 0.26, TintColor = rgb(226, 234, 255) },
		SunRays = { Intensity = 0, Spread = 0.5 },
		Sky = { StarCount = 5000, SunAngularSize = 0, MoonAngularSize = 10 },
		Clouds = { Cover = 0.42, Density = 0.28, Color = rgb(70, 82, 128) },
		water = { WaterColor = rgb(10, 44, 92), WaterReflectance = 0.8, WaterTransparency = 0.25 },
	},
}

local EFFECTS = { "Atmosphere", "Bloom", "Grade", "SunRays", "Sky" }

local function blend(a, b, t)
	if typeof(a) == "Color3" then
		return a:Lerp(b, t)
	end
	return a + (b - a) * t
end

-- a look between two: t = 0 is the first, 1 the second
function Sky.show(from, to, t)
	local A, B = Sky.Looks[from], Sky.Looks[to]
	Lighting.ClockTime = blend(A.hour, B.hour, t) % 24
	Lighting.GeographicLatitude = blend(A.north, B.north, t)
	for k, v in pairs(B.lighting) do
		Lighting[k] = blend(A.lighting[k], v, t)
	end
	for _, name in ipairs(EFFECTS) do
		local e = Lighting:FindFirstChild(name)
		if e then
			for k, v in pairs(B[name]) do
				local x = blend(A[name][k], v, t)
				e[k] = if k == "StarCount" then math.floor(x) else x
			end
		end
	end
	local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds")
	if clouds then
		for k, v in pairs(B.Clouds) do
			clouds[k] = blend(A.Clouds[k], v, t)
		end
	end
	for k, v in pairs(B.water) do
		workspace.Terrain[k] = blend(A.water[k], v, t)
	end
end

-- ───────────── lamps ─────────────
local function lampOn(clock, p)
	return clock == "Night" or (clock == "Sunset" and not p:GetAttribute("NightOnly"))
end
function Sky.light(p, clock)
	local on = lampOn(clock, p)
	if p:IsA("BasePart") then
		local color = p:GetAttribute(if on then "On" else "Off")
		if color then
			p.Color = color
		end
		if p:GetAttribute("Glows") then
			p.Material = if on then Enum.Material.Neon else Enum.Material.SmoothPlastic
		end
		if p:GetAttribute("Hidden") then
			p.Transparency = if on then p:GetAttribute("Shown") or 0 else 1
		end
	end
	for _, d in ipairs(p:GetDescendants()) do
		if d:IsA("Light") or d:IsA("ParticleEmitter") or d:IsA("Beam") then
			d.Enabled = on
		elseif d:IsA("SurfaceGui") then
			d.LightInfluence = if on then 0 else 1
			d.Brightness = if on then d:GetAttribute("OnBrightness") or 1.05 else 1
		end
	end
end

-- ───────────── changing ─────────────
local started, preview = false, nil
local shownFrom, shownTo, shownAt = "Day", "Day", 1
local conn = nil

local function go(clock, seconds)
	if clock == Sky.now and started then
		return
	end
	local from = Sky.now
	if conn then
		conn:Disconnect() -- already changing: start from the look it was heading for
		conn = nil
	end
	Sky.now = clock
	if seconds <= 0 then
		Sky.show(from, clock, 1)
	else
		local t0 = os.clock()
		conn = RunService.Heartbeat:Connect(function()
			local t = math.min(1, (os.clock() - t0) / seconds)
			Sky.show(from, clock, t * t * (3 - 2 * t))
			if t >= 1 then
				conn:Disconnect()
				conn = nil
			end
		end)
	end
	-- lamps come on one after another, not all in the same blink
	local lamps = CollectionService:GetTagged("TT_Lamp")
	task.spawn(function()
		for i, p in ipairs(lamps) do
			if Sky.now ~= clock then
				return -- changed again meanwhile
			end
			Sky.light(p, clock)
			if seconds > 0 and i % math.max(1, math.ceil(#lamps / (seconds * 50))) == 0 then
				task.wait()
			end
		end
	end)
	changed:Fire(clock)
end

local function wanted()
	return preview or workspace:GetAttribute("TT_Clock") or "Day"
end

function Sky.preview(clock)
	preview = clock
	go(wanted(), 1.4)
end

function Sky.start()
	if started then
		return
	end
	Sky.show("Day", "Day", 1)
	go(wanted(), 0)
	started = true
	workspace:GetAttributeChangedSignal("TT_Clock"):Connect(function()
		go(wanted(), 1.4)
	end)
	for _, p in ipairs(CollectionService:GetTagged("TT_Lamp")) do
		Sky.light(p, Sky.now)
	end
	-- pieces of the map arrive and leave as the player moves
	CollectionService:GetInstanceAddedSignal("TT_Lamp"):Connect(function(p)
		task.defer(Sky.light, p, Sky.now)
	end)
end

return Sky
