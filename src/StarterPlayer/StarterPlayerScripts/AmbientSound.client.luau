-- Turbo Tides: the sounds of the place: surf along the shore, gulls, jungle birds on the ridge (crickets
-- and frogs at night), the crowd in the grandstand, the echo in the tunnel, and the music. M switches the
-- music off and on.
local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local TT = ReplicatedStorage:WaitForChild("TurboTides")
local Mixer = require(TT:WaitForChild("Mixer"))
local SoundBank = require(TT:WaitForChild("SoundBank"))
local RaceConfig = require(TT:WaitForChild("RaceConfig"))
local Sky = require(TT:WaitForChild("Sky"))

Mixer.start()
Mixer.music(SoundBank.Music.Paddock)

-- one recording can play from many places at once, so the whole shore shares one pair of players
local places = RaceConfig.Active.sounds
local function chorus(spec, spots, reach, full, height)
	local loop = nil
	for _, at in ipairs(spots) do
		local spot = Instance.new("Attachment")
		spot.Name = "TT_Ambience"
		spot.Parent = workspace.Terrain
		spot.WorldPosition = at + Vector3.new(0, height or 4, 0)
		local speaker = Mixer.emitter(spot, reach, full)
		if loop then
			loop:addSpeaker(speaker)
		else
			loop = Mixer.loop(spec, speaker)
			loop:set(1)
		end
	end
	return loop
end
chorus(SoundBank.Surf, places.surf, 520, 60)
local gulls = chorus(SoundBank.Gulls, places.gulls, 480, 40, 40)
local birds = chorus(SoundBank.Jungle, places.jungle, 520, 90, 20)
local crickets = chorus(SoundBank.NightJungle, places.jungle, 520, 90, 10)
local function wildlife(clock)
	gulls:set(if clock == "Night" then 0 elseif clock == "Sunset" then 0.5 else 1)
	birds:set(if clock == "Night" then 0 else 1)
	crickets:set(if clock == "Night" then 1 elseif clock == "Sunset" then 0.35 else 0)
end
Sky.changed:Connect(wildlife)
wildlife(Sky.now)
chorus(SoundBank.Crowd, places.crowd, 420, 70, 8)

-- the tunnel: full echo well inside, fading at its mouths
local tunnel = places.tunnel -- road points through the tunnel, as positions
local nextLook = 0
RunService.Heartbeat:Connect(function()
	local now = os.clock()
	if now < nextLook then
		return
	end
	nextLook = now + 0.1
	local eye = workspace.CurrentCamera.CFrame.Position
	local best, which = math.huge, 1
	for i, p in ipairs(tunnel) do
		local d = (p - eye).Magnitude
		if d < best then
			best, which = d, i
		end
	end
	local inside = if best < 34 then math.min(which - 1, #tunnel - which) / 3 else 0
	Mixer.setEcho(math.clamp(inside, 0, 1))
end)

ContextActionService:BindAction("TT_Music", function(_, state)
	if state == Enum.UserInputState.Begin then
		Mixer.setMusicOn(not Mixer.isMusicOn())
	end
	return Enum.ContextActionResult.Pass
end, false, Enum.KeyCode.M)
