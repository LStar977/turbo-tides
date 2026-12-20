-- Turbo Tides: the sound desk on each player's device, built from Roblox's audio objects. Sounds in
-- the world go through a microphone on the camera, an echo that is turned up in the tunnel, and a
-- limiter; music and interface sounds go to the limiter directly, each with its own volume.
--   Mixer.start()                          once, from a client script (the others call it too)
--   Mixer.loop(spec, emitter)              an endless sound without an audible seam (see Loop below)
--   Mixer.shot(spec, place, volume, speed)  a one-off sound at a part, an attachment or a position
--   Mixer.ui(spec, volume, speed)          a one-off interface sound
--   Mixer.emitter(parent, reach, full)     a 3D speaker: full volume within `full` studs, silent at `reach`
--   Mixer.music(spec or nil)               fade to another tune, or to silence
--   Mixer.setEcho(0..1)                    how much the world echoes
-- A spec is an entry of SoundBank: { id, volume, from, to, speed }.
-- SoundService.DefaultListenerLocation must be None in the place, or everything is heard twice.
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local Mixer = {}
local desk = nil

local function wire(from, to)
	local w = Instance.new("Wire")
	w.SourceInstance = from
	w.TargetInstance = to
	w.Parent = to
	return w
end

local function make(class, name, parent, props)
	local o = Instance.new(class)
	o.Name = name
	for k, v in pairs(props or {}) do
		o[k] = v
	end
	o.Parent = parent
	return o
end

function Mixer.start()
	if desk then
		return desk
	end
	local rack = make("Folder", "TT_Sound", SoundService)
	local output = make("AudioDeviceOutput", "Speakers", rack)
	-- the world: microphone on the camera -> tunnel echo -> limiter -> speakers
	local mic = make("AudioListener", "TT_Ears", workspace.CurrentCamera)
	local echo = make("AudioReverb", "TunnelEcho", rack, {
		DecayTime = 2.2,
		DryLevel = 0,
		WetLevel = -80,
		EarlyDelayTime = 0.02,
		LateDelayTime = 0.035,
		HighCutFrequency = 5200,
	})
	local world = make("AudioFader", "World", rack, { Volume = 1 })
	local limiter = make("AudioLimiter", "Limiter", rack, { MaxLevel = -1, Release = 0.08 })
	wire(mic, echo)
	wire(echo, world)
	wire(world, limiter)
	local ui = make("AudioFader", "Interface", rack, { Volume = 1 })
	local music = make("AudioFader", "Music", rack, { Volume = 1 })
	wire(ui, limiter)
	wire(music, limiter)
	-- everything; this level puts full-throttle racing at about -20 LUFS, comfortable next to other
	-- games (playtests turn it down)
	local master = make("AudioFader", "Master", rack, { Volume = 0.65 })
	wire(limiter, master)
	wire(master, output)
	desk = { rack = rack, mic = mic, echo = echo, world = world, ui = ui, music = music, echoNow = 0, musicOn = true }
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		if workspace.CurrentCamera then
			mic.Parent = workspace.CurrentCamera
		end
	end)
	return desk
end

local function player(spec, parent)
	return make("AudioPlayer", "Player", parent, { Asset = spec.id, Volume = 0, PlaybackSpeed = spec.speed or 1 })
end

-- a speaker in the world; parent: a part or an attachment
function Mixer.emitter(parent, reach, full)
	full = full or 14
	local e = make("AudioEmitter", "Speaker", parent)
	local span = reach - full
	e:SetDistanceAttenuation({
		[0] = 1,
		[full] = 1,
		[full + span * 0.12] = 0.5,
		[full + span * 0.35] = 0.18,
		[full + span * 0.7] = 0.045,
		[reach] = 0,
	})
	return e
end

-- ───────────── endless sounds ─────────────
-- A stretch of a recording played round and round would tick at the seam. So a second player, half
-- a round ahead, takes over for a moment while the first passes its seam.
local SEAM = 0.22 -- the share of a round over which they change places
local Loop = {}
Loop.__index = Loop
local running = {} -- [loop] = true

function Mixer.loop(spec, emitter)
	local self = setmetatable({ spec = spec, volume = 0, speed = spec.speed or 1, players = {} }, Loop)
	self.holder = make("Folder", "Loop", emitter.Parent)
	for i = 1, 2 do
		local p = player(spec, self.holder)
		wire(p, emitter)
		self.players[i] = p
	end
	running[self] = true
	return self
end

-- play it from another place too
function Loop:addSpeaker(emitter)
	for _, p in ipairs(self.players) do
		wire(p, emitter)
	end
end

function Loop:set(volume, speed)
	self.volume = volume
	if speed then
		self.speed = speed
	end
end

function Loop:step()
	local spec, a, b = self.spec, self.players[1], self.players[2]
	local level = self.volume * (spec.volume or 1)
	if level < 0.002 then
		-- nothing to hear: rest until there is
		if self.playing then
			a:Stop()
			b:Stop()
			self.playing = false
		end
		return
	end
	if not a.IsReady or not b.IsReady then
		return
	end
	local from = spec.from or 0
	local to = math.min(spec.to or a.TimeLength, a.TimeLength)
	local long = to - from
	if not self.playing then
		self.playing = true
		for i, p in ipairs(self.players) do
			p.LoopRegion = NumberRange.new(from, to)
			p.Looping = true
			p.PlaybackSpeed = self.speed
			p.Volume = 0
			p:Play()
			p.TimePosition = from + long * (if i == 1 then 0.25 else 0.75)
		end
	end
	if math.abs(a.PlaybackSpeed - self.speed) > 0.002 then
		a.PlaybackSpeed, b.PlaybackSpeed = self.speed, self.speed
	end
	local round = math.clamp((a.TimePosition - from) / long, 0, 1)
	local clear = math.min(round, 1 - round) / SEAM -- 0 at the seam, 1 and over well away from it
	local turn = math.pi / 2 * math.min(clear, 1)
	a.Volume, b.Volume = level * math.sin(turn), level * math.cos(turn)
end

function Loop:destroy()
	running[self] = nil
	self.holder:Destroy()
end

RunService.Heartbeat:Connect(function()
	for loop in pairs(running) do
		loop:step()
	end
end)

-- ───────────── one-off sounds ─────────────
local function play(spec, parent, target, volume, speed)
	local p = player(spec, parent)
	p.Volume = (spec.volume or 1) * (volume or 1)
	p.PlaybackSpeed = (spec.speed or 1) * (speed or 1)
	wire(p, target)
	task.spawn(function()
		local t0 = os.clock()
		while not p.IsReady and os.clock() - t0 < 3 do
			task.wait()
		end
		if not p.IsReady or not p.Parent then
			return
		end
		if spec.from or spec.to then
			p.PlaybackRegion = NumberRange.new(spec.from or 0, spec.to or p.TimeLength)
		end
		p:Play()
	end)
	local seconds = ((spec.to or 12) - (spec.from or 0)) / math.max(0.2, p.PlaybackSpeed) + 3.5
	Debris:AddItem(p, seconds)
	return p, seconds
end

-- place: a part or attachment the sound moves with, or a position
function Mixer.shot(spec, place, volume, speed, reach)
	if not spec then
		warn("Turbo Tides: a sound is missing from SoundBank")
		return nil
	end
	Mixer.start()
	local holder = make("Attachment", "TT_Shot", if typeof(place) == "Vector3" then workspace.Terrain elseif place:IsA("Attachment") then place.Parent else place)
	if typeof(place) == "Vector3" then
		holder.WorldPosition = place
	end
	local p, seconds = play(spec, holder, Mixer.emitter(holder, reach or 420, 22), volume, speed)
	Debris:AddItem(holder, seconds)
	return p
end

function Mixer.ui(spec, volume, speed)
	if not spec then
		warn("Turbo Tides: a sound is missing from SoundBank")
		return nil
	end
	local d = Mixer.start()
	return (play(spec, d.rack, d.ui, volume, speed))
end

-- ───────────── music ─────────────
local tune = nil
function Mixer.music(spec)
	local d = Mixer.start()
	if (tune and tune.spec) == spec then
		return
	end
	local old = tune
	tune = nil
	if old then
		local fade = TweenService:Create(old.player, TweenInfo.new(1.6), { Volume = 0 })
		fade:Play()
		fade.Completed:Connect(function()
			old.player:Destroy()
		end)
	end
	if spec then
		local p = player(spec, d.rack)
		p.Name = "Tune"
		p.Looping = true
		wire(p, d.music)
		tune = { spec = spec, player = p }
		task.spawn(function()
			while p.Parent and not p.IsReady do
				task.wait(0.1)
			end
			if p.Parent then
				p:Play()
				TweenService:Create(p, TweenInfo.new(if old then 1.2 else 2.5), { Volume = spec.volume or 0.3 }):Play()
			end
		end)
	end
end

-- the last lap plays a little faster
function Mixer.musicSpeed(speed)
	if tune then
		TweenService:Create(tune.player, TweenInfo.new(0.8), { PlaybackSpeed = (tune.spec.speed or 1) * speed }):Play()
	end
end

function Mixer.isMusicOn()
	return Mixer.start().musicOn
end

function Mixer.setMusicOn(on)
	local d = Mixer.start()
	d.musicOn = on
	TweenService:Create(d.music, TweenInfo.new(0.35), { Volume = if on then 1 else 0 }):Play()
end

-- turn the music down for a moment, under a cheer
function Mixer.duck(level, seconds)
	local d = Mixer.start()
	if not d.musicOn then
		return
	end
	TweenService:Create(d.music, TweenInfo.new(0.3), { Volume = level }):Play()
	task.delay(seconds, function()
		if d.musicOn then
			TweenService:Create(d.music, TweenInfo.new(1.5), { Volume = 1 }):Play()
		end
	end)
end

-- ───────────── the tunnel ─────────────
function Mixer.setEcho(amount)
	local d = Mixer.start()
	if math.abs(amount - d.echoNow) > 0.01 then
		d.echoNow = amount
		d.echo.WetLevel = if amount <= 0.01 then -80 else -26 + 20 * amount
	end
end

return Mixer
