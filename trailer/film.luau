-- The Turbo Tides trailer: the film set. Runs on the client of a playtest (trailer/film.mjs sends it), once. It
-- clears the game's own scripts and screens off this device, puts a copy of the cast on the road, and then shows
-- any moment of a recorded take from any camera, one frame at a time, as slowly as the camera crew needs. The
-- game's own modules draw everything (Visuals, VehicleFx, VehicleLights, Tricks, Crowd, PowerUpClient, SkyClient);
-- those that look at the clock get the film's clock instead. Titles come later (trailer/compose.swift).
local HttpService, ReplicatedStorage, RunService = game:GetService("HttpService"), game:GetService("ReplicatedStorage"), game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local TT = ReplicatedStorage.TurboTides
local player, camera = game.Players.LocalPlayer, workspace.CurrentCamera
local starter = game:GetService("StarterPlayer").StarterPlayerScripts
local sources = {}
for _, n in ipairs({ "PowerUpClient", "SkyClient" }) do sources[n] = starter[n].Source end
sources.Crowd = TT.Crowd.Source
for _, s in ipairs(player.PlayerScripts:GetChildren()) do if s:IsA("LocalScript") then s:Destroy() end end
for _, g in ipairs(player.PlayerGui:GetChildren()) do if g:IsA("ScreenGui") then g:Destroy() end end
for _, c in ipairs(game:GetService("SoundService"):GetChildren()) do c:Destroy() end
pcall(function() game:GetService("StarterGui"):SetCoreGuiEnabled(Enum.CoreGuiType.All, false) end)
player:SetAttribute("TT_Menu", nil)
for _, n in ipairs({ "TT_Parade", "TT_Showpiece" }) do local left = workspace:FindFirstChild(n) if left then left:Destroy() end end -- the title screen's cars
workspace:WaitForChild("Vehicles"):ClearAllChildren()
local pads = workspace:FindFirstChild("Race") and workspace.Race:FindFirstChild("RacePad") -- the start pads' signs count players, and there are none
for _, from in ipairs({ player.PlayerGui, pads }) do for _, d in ipairs(from:GetDescendants()) do if d:IsA("BillboardGui") then d.Enabled = false end end end
if player.Character then for _, d in ipairs(player.Character:GetDescendants()) do if d:IsA("BasePart") or d:IsA("Decal") then d.LocalTransparencyModifier = 1 d.Transparency = 1 end end end

local function need(n) return require(TT[n]) end
local UiKit, Sky, Visuals, VehicleFx, VehicleLights = need("UiKit"), need("Sky"), need("VehicleVisuals"), need("VehicleFx"), need("VehicleLights")
local Tricks, Stats, CoralCoast, Rules, RaceConfig = need("Tricks"), need("VehicleStats"), need("CoralCoast"), need("PowerUpRules"), need("RaceConfig")
need("Mixer").start().rack.Master.Volume = 0 -- a silent film: the music comes later
workspace.GlobalWind = Vector3.zero -- so the clouds hold still while a frame takes its time
local ROAD, N, STEP = CoralCoast.Road, #CoralCoast.Road, CoralCoast.RoadLength / #CoralCoast.Road

-- ───────────── the film's clock ─────────────
local F = { clock = 100, scale = 1, later = {}, takes = {}, actors = {} }
shared.Film = F
local Signal = {}
Signal.__index = Signal
local function signal() return setmetatable({ list = {} }, Signal) end
function Signal:Connect(f)
	local c = { f = f }
	table.insert(self.list, c)
	return { Disconnect = function() c.dead = true end }
end
function Signal:Fire(...)
	for i = #self.list, 1, -1 do if self.list[i].dead then table.remove(self.list, i) end end
	for _, c in ipairs(table.clone(self.list)) do if not c.dead then c.f(...) end end
end
shared.FilmNow = function() return F.clock end
shared.FilmStep = signal()
shared.FilmRemote = { OnClientEvent = signal(), FireServer = function() end }
shared.FilmDelay = function(seconds, f, ...) table.insert(F.later, { at = F.clock + seconds, f = f, args = { ... } }) end
shared.FilmDebris = function(o, seconds) shared.FilmDelay(seconds, function() o:Destroy() end) end
shared.FilmTween = function(seconds, ...) return TweenInfo.new(seconds / F.scale, ...) end
shared.FilmScale = function() return F.scale end
local function patched(source)
	source = source:gsub("os%.clock%(%)", "shared.FilmNow()"):gsub("workspace:GetServerTimeNow%(%)", "shared.FilmNow()")
	source = source:gsub("RunService%.RenderStepped", "shared.FilmStep"):gsub("RunService%.Heartbeat", "shared.FilmStep")
	source = source:gsub("TweenInfo%.new%(", "shared.FilmTween("):gsub("Debris:AddItem%(", "shared.FilmDebris("):gsub("task%.delay%(", "shared.FilmDelay(")
	source = source:gsub("e:Emit%(count%)", "if not shared.FilmQuiet then e.TimeScale = shared.FilmScale() e:Emit(count) end")
	source = source:gsub('TT:WaitForChild%("Remotes"%):WaitForChild%("PowerUp"%)', "shared.FilmRemote")
	return source
end
local function run(source, asModule)
	local m = Instance.new("ModuleScript")
	m.Source = patched(source) .. (if asModule then "" else "\nreturn true")
	m.Parent = TT
	local ok, result = pcall(require, m)
	m:Destroy()
	assert(ok, result)
	return result
end
local Crowd = run(sources.Crowd:gsub("script%.Parent", 'game.ReplicatedStorage.TurboTides'), true)
Crowd.start()
run(sources.PowerUpClient)
run(sources.SkyClient)

-- ───────────── the cast ─────────────
local function actorOf(name)
	local model = ReplicatedStorage:WaitForChild("FilmCast", 30):WaitForChild(name, 10):Clone()
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") then
			p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
			p.Anchored = p == model.PrimaryPart
		end
	end
	model.Parent = workspace.Vehicles
	local s = Stats[model:GetAttribute("Class")]
	local a = { name = name, model = model, s = s, visual = Visuals.new(model, s), fx = VehicleFx.forVehicle(model, s), lights = VehicleLights.new(model, s, false), body = Tricks.body(), middle = Visuals.middle(model) }
	for _, f in ipairs(a.lights.flares) do f.Size, f.Transparency = NumberSequence.new(2), NumberSequence.new(0.7) end -- softer than in the game: a camera sees them all at once
	a.lamps = {} -- where its lamps sit, so they turn with it when it leans or flips
	for _, at in ipairs(a.lights.parts) do if at.Name ~= "UnderGlow" then table.insert(a.lamps, { at = at, rest = at.CFrame }) end end
	if model:GetAttribute("Class") == "Swell" then for _, l in ipairs(a.lamps) do l.rest = CFrame.new(0, 1.5, -2.9) * l.rest.Rotation end end -- measured in a picture: the game has it 1 stud too high and too far forward
	a.ride = model:GetAttribute("RideHeight") or 2.5
	a.trails = {}
	for _, d in ipairs(model:GetDescendants()) do if d:IsA("Trail") then table.insert(a.trails, { trail = d, life = d.Lifetime }) end end
	return a
end

function F.load(name, meta, data)
	local take = HttpService:JSONDecode(meta)
	take.data = data
	F.takes[name] = take
	for _, who in ipairs(take.cast) do F.actors[who] = F.actors[who] or actorOf(who) end
	return #take.events
end

local FRAME = 44
local function read(take, i, f)
	local o = (f * take.cars + (i - 1)) * FRAME
	local b = take.data
	local r = function(k) return buffer.readf32(b, o + k * 4) end
	return CFrame.new(r(0), r(1), r(2), r(3), r(4), r(5), r(6)), r(7), r(8), o
end
-- where vehicle i is at a moment of the take
local function at(take, i, t)
	local f = math.clamp(t * take.rate, 0, take.frames - 1.001)
	local k = math.floor(f)
	return (read(take, i, k)):Lerp((read(take, i, k + 1)), f - k)
end
-- the same, steadied over a moment, for the camera: place and heading
local function steady(take, i, t, w)
	local p, h = Vector3.zero, Vector3.zero
	for k = -4, 4 do
		p += at(take, i, t + k * w / 4).Position / 9
		local l = at(take, i, t + k * w * 0.75).LookVector
		h += Vector3.new(l.X, 0, l.Z)
	end
	h = if h.Magnitude > 0.1 then h.Unit else Vector3.new(0, 0, -1)
	return p, h, Vector3.new(-h.Z, 0, h.X)
end
F.at, F.steady = at, steady

-- ───────────── cameras: each gives a place, what it looks at, and a lens ─────────────
local function mix(v, k) -- a number, or { first, last }
	if type(v) == "table" then return v[1] + (v[2] - v[1]) * k end
	return v
end
local function roadPoint(i, side, up)
	local function p(k) local q = ROAD[(k - 1) % N + 1] return Vector3.new(q[1], q[2], q[3]) end
	local k = math.floor(i)
	local here = p(k):Lerp(p(k + 1), i - k)
	local d = ((p(k + 1) - p(k - 1)) * Vector3.new(1, 0, 1)).Unit
	return here + Vector3.new(-d.Z, 0, d.X) * (side or 0) + Vector3.new(0, up or 0, 0), d
end
local Cams = {}
-- beside, behind or ahead of a vehicle, riding along: x to its right, y up, z behind; aim the same way
function Cams.ride(take, c, t, k)
	local p, h, r = steady(take, c.car, t, c.steady or 0.2)
	local eye = p + r * mix(c.x or 0, k) + Vector3.new(0, mix(c.y or 4, k), 0) - h * mix(c.z or 16, k)
	local aim = p + r * mix(c.ax or 0, k) + Vector3.new(0, mix(c.ay or 1.5, k), 0) - h * mix(c.az or 0, k)
	return eye, aim
end
-- standing at the roadside (a road point, studs to its right, studs up), or moving from there to `to`
function Cams.post(take, c, t, k)
	local e = if c.ease == false then k else k * k * (3 - 2 * k)
	local eye = roadPoint(mix(c.at, e), mix(c.side or 0, e), mix(c.up or 4, e))
	local aim
	if c.car then
		local p = steady(take, c.car, t + (c.early or 0), 0.12)
		aim = p + Vector3.new(0, c.ay or 1.5, 0)
	else
		aim = roadPoint(mix(c.look, e), mix(c.lookSide or 0, e), mix(c.lookUp or 2, e))
	end
	return eye, aim
end
-- anywhere in the world: from a to b, looking from p to q
function Cams.fly(_, c, _, k)
	local e = if c.ease == false then k else k * k * (3 - 2 * k)
	local v = function(q) return Vector3.new(q[1], q[2], q[3]) end
	return v(c.from):Lerp(v(c.to or c.from), e), v(c.look):Lerp(v(c.look2 or c.look), e)
end
-- over the middle of the pack
function Cams.drone(take, c, t, k)
	local p, h, r = Vector3.zero, Vector3.zero, nil
	local cars = c.cars or { 1, 2, 3, 4, 5, 6 }
	for _, i in ipairs(cars) do local q, d = steady(take, i, t, 0.35) p += q / #cars h += d end
	h = h.Unit r = Vector3.new(-h.Z, 0, h.X)
	return p + r * mix(c.x or 0, k) + Vector3.new(0, mix(c.y or 30, k), 0) - h * mix(c.z or 40, k), p + Vector3.new(0, c.ay or 0, 0) - h * mix(c.az or -10, k)
end
-- round the turntable in the garage
function Cams.garage(_, c, t, k)
	local spot = workspace.CoralCoast.Garage.CarSpot
	local way = spot:GetAttribute("Look")
	local r = Vector3.new(-way.Z, 0, way.X)
	local at_ = spot.Position + Vector3.new(0, mix(c.ay or 2.2, k), 0)
	return at_ - way * mix(c.back or 22, k) + r * mix(c.x or 0, k) + Vector3.new(0, mix(c.up or 4, k), 0), at_
end

-- ───────────── one frame ─────────────
local emitters = {}
for _, d in ipairs(workspace:GetDescendants()) do if d:IsA("ParticleEmitter") then emitters[d] = true end end
workspace.DescendantAdded:Connect(function(d) if d:IsA("ParticleEmitter") then emitters[d] = true d.TimeScale = math.clamp(F.scale, 0, 1) end end)
workspace.DescendantRemoving:Connect(function(d) emitters[d] = nil end)
local WAVES = workspace.Terrain.WaterWaveSpeed
local function setScale(scale)
	F.scale = scale
	for e in pairs(emitters) do e.TimeScale = math.clamp(scale, 0, 1) end
end
-- a soft background for close shots
local focus = Instance.new("DepthOfFieldEffect")
focus.Enabled = false
focus.Parent = game:GetService("Lighting")

local marks = {} -- tire marks, laid down piece by piece: a Trail counts real seconds, and a frame takes a few of those
local ground = Instance.new("Folder")
ground.Name = "FilmMarks"
ground.Parent = workspace
local function lay(a)
	for _, t in ipairs(a.trails) do
		local trail = t.trail
		local on = trail.Enabled
		trail.Enabled = false
		local p, q = trail.Attachment0.WorldPosition, trail.Attachment1.WorldPosition
		local now = (p + q) / 2
		local d = t.last and now - t.last
		if on and d and d.Magnitude > 0.25 and d.Magnitude < 16 then
			local piece = Instance.new("Part")
			piece.Anchored, piece.CanCollide, piece.CanQuery, piece.CanTouch, piece.CastShadow = true, false, false, false, false
			piece.Material, piece.Color = Enum.Material.SmoothPlastic, trail.Color.Keypoints[1].Value
			piece.Size = Vector3.new((p - q).Magnitude, 0.05, d.Magnitude + 0.2)
			piece.CFrame = CFrame.lookAt(t.last + d / 2, now)
			local alpha = trail.Transparency.Keypoints[1].Value
			piece.Transparency = alpha
			piece.Parent = ground
			table.insert(marks, { part = piece, at = F.clock, life = t.life, alpha = alpha })
		end
		t.last = if on then now else nil
	end
end
local function fade()
	for i = #marks, 1, -1 do
		local m = marks[i]
		local age = (F.clock - m.at) / m.life
		if age >= 1 or age < 0 then m.part:Destroy() table.remove(marks, i) else m.part.Transparency = m.alpha + (1 - m.alpha) * age ^ 1.6 end
	end
end

local function advance(shot, T, dt)
	F.clock += dt
	for i = #F.later, 1, -1 do local l = F.later[i] if F.clock >= l.at then table.remove(F.later, i) task.spawn(l.f, unpack(l.args)) end end
	local take = shot.take and F.takes[shot.take]
	if take then
		for _, e in ipairs(take.events) do
			if e.t > T - dt and e.t <= T then
				local a = e.car and F.actors[take.cast[e.car]]
				if e.kind == "power" then
					local msg = {}
					for k, v in pairs(e.msg) do msg[k] = if type(v) == "table" then Vector3.new(v[1], v[2], v[3]) elseif k == "car" then F.actors[take.cast[v]].model else v end
					if msg.start then msg.start = F.clock end
					if msg.type ~= "on" and msg.type ~= "off" then shared.FilmRemote.OnClientEvent:Fire(msg) end
				elseif e.kind == "Shield" then
					a.model:SetAttribute("Shield", if e.value == "true" then true else nil)
				else
					local name = string.match(e.value, "^%a+")
					if name then a.body:play(name) end
				end
			end
		end
		for i, who in ipairs(take.cast) do
			local a = F.actors[who]
			local f = math.clamp(T * take.rate, 0, take.frames - 1.001)
			local k = math.floor(f)
			local A, va, sa, o = read(take, i, k)
			local B, vb, sb = read(take, i, k + 1)
			local x = f - k
			local cf = A:Lerp(B, x)
			a.model.PrimaryPart.CFrame = cf
			local turn = at(take, i, T + 0.06).LookVector:Cross(at(take, i, T - 0.06).LookVector).Y / 0.12
			local rest, comp = a.s.suspensionRest, {}
			for n, c in ipairs({ "FL", "FR", "RL", "RR" }) do comp[c] = buffer.readu8(take.data, o + 35 + n) / 255 * rest end
			local flags, sand = buffer.readu8(take.data, o + 40), buffer.readu8(take.data, o + 41) / 255
			local speed = va + (vb - va) * x
			local down = bit32.btest(flags, 8)
			local twist = a.body:step(dt, a.middle)
			a.visual:update(dt, { speed = speed, steer = sa + (sb - sa) * x, comp = comp, grounded = down, yaw = -turn, braking = bit32.btest(flags, 4), twist = twist })
			local whole = twist
			if a.s.lean then whole = twist * CFrame.new(0, -a.ride, 0) * CFrame.Angles(0, 0, a.visual.lean) * CFrame.new(0, a.ride, 0) end
			for _, l in ipairs(a.lamps) do l.at.CFrame = whole * l.rest end
			a.fx:update(bit32.btest(flags, 1), sand, bit32.btest(flags, 2), speed, down)
			if a.model.Parent then lay(a) end
			a.lights:face(camera.CFrame.Position)
		end
	end
	fade()
	if F.shown then -- the vehicle on the turntable
		local s = F.shown
		s.yaw += dt * (s.spin or 0.6)
		local spot = workspace.CoralCoast.Garage.CarSpot
		s.drop = (s.drop or 0) * math.exp(-11 * dt)
		s.model.PrimaryPart.CFrame = spot.CFrame * CFrame.Angles(0, s.yaw, 0) + Vector3.new(0, s.ride + 4 * s.drop, 0)
		s.visual:update(dt, { speed = 0, steer = 0, comp = s.rest, grounded = true, yaw = 0, braking = false })
	end
	shared.FilmStep:Fire(dt)
end

local function aimCamera(shot, T, t)
	local k = math.clamp(t / shot.len, 0, 1)
	local c = shot.cam
	local eye, aim = Cams[c.kind](shot.take and F.takes[shot.take], c, T, k)
	local shake = c.shake or 0.06
	local n = F.clock
	eye += Vector3.new(math.sin(n * 5.1) + math.sin(n * 8.3), math.sin(n * 6.2) + math.sin(n * 9.7), math.sin(n * 4.6)) * shake
	if shot.jolt then for _, j in ipairs(shot.jolt) do local s = t - j if s >= 0 and s < 0.6 then eye += Vector3.new(math.sin(s * 70), math.sin(s * 83), math.sin(s * 61)) * 0.9 * math.exp(-s * 7) end end end
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = CFrame.lookAt(eye, aim) * CFrame.Angles(0, 0, math.rad(mix(c.roll or 0, k)))
	camera.FieldOfView = mix(c.fov or 55, k)
end

local SHOW = need("Parade")
function F.show(class, paint)
	if F.shown then F.shown.model:Destroy() F.shown = nil end
	if not class then return end
	local m = SHOW.copy(class, paint or "Signature")
	m.Parent = workspace
	local s = Stats[class]
	F.shown = { model = m, visual = Visuals.new(m, s), rest = SHOW.rest(s, m), ride = m:GetAttribute("RideHeight") or 2.5, yaw = F.yaw or 0.6, drop = 1, spin = if (F.yaw or 0.6) > 0 then -0.85 else 0.85 } -- it turns to face you
end

-- get ready for a shot: the light, the cast, and a moment run in real time so smoke and water are in the air
function F.open(json)
	local shot = HttpService:JSONDecode(json)
	F.shot, F.k = shot, 0
	F.sky = shot.sky or "Day"
	Sky.show(F.sky, F.sky, 1)
	for _, p in ipairs(CollectionService:GetTagged("TT_Lamp")) do Sky.light(p, F.sky) end
	Sky.now = F.sky
	local take = shot.take and F.takes[shot.take]
	for who, a in pairs(F.actors) do
		local inIt = take ~= nil and table.find(take.cast, who) ~= nil and not (shot.without and table.find(shot.without, who))
		a.model.Parent = if inIt then workspace.Vehicles else nil
		a.lights:set(F.sky)
		a.body = Tricks.body()
		a.model:SetAttribute("Shield", nil)
		for _, t in ipairs(a.trails) do t.trail:Clear() t.last = nil end
		for _, e in ipairs(a.model:GetDescendants()) do if e:IsA("ParticleEmitter") then e:Clear() end end
	end
	shared.FilmRemote.OnClientEvent:Fire({ type = "off" })
	if shot.power then
		shared.FilmRemote.OnClientEvent:Fire({ type = "on" })
	end
	for _, m in ipairs(marks) do m.part:Destroy() end
	table.clear(marks)
	F.show(nil)
	if shot.garage then F.yaw = shot.garage.yaw F.show(shot.garage.class, shot.garage.paint) end
	F.later = {}
	if shot.cheer then Crowd.cheer(60, "YOU", roadPoint(1), shot.cheer) end
	focus.Enabled = shot.dof ~= nil
	if shot.dof then focus.FocusDistance, focus.InFocusRadius, focus.FarIntensity, focus.NearIntensity = shot.dof[1], shot.dof[2], shot.dof[3], shot.dof[4] or 0 end
	setScale(1)
	workspace.Terrain.WaterWaveSpeed = WAVES
	local rate = shot.rate or 1
	local pre = shot.pre or 0.9
	local T = (shot.from or 0) - pre * rate
	if shot.warm then -- what led up to it, all at once and without splashes: shields, waves and bubbles already under way
		shared.FilmQuiet = true
		local step, to = 1 / 30, T
		T -= shot.warm
		while T < to do T += step advance(shot, T, step) end
		shared.FilmQuiet = false
	end
	aimCamera(shot, shot.from or 0, 0)
	local done = 0
	while done < pre do -- in real time
		local dt = math.min(RunService.RenderStepped:Wait(), 0.1)
		dt = math.min(dt, pre - done)
		done += dt
		T += dt * rate
		advance(shot, T, dt * rate)
	end
	F.T = shot.from or 0
	workspace.Terrain.WaterWaveSpeed = WAVES * math.clamp(rate / (shot.fps or 30) / (shot.wall or 0.6), 0.01, 1) -- steady through the shot: changing it makes the sea jump
	return ("open %s"):format(shot.name or "?")
end

-- draw the next frame. fps: the film's; wall: real seconds the last one took, so smoke moves at the film's pace
function F.frame(fps, wall)
	local shot = F.shot
	local rate = shot.rate or 1
	local dt = rate / fps
	setScale(math.clamp(dt / math.max(wall, 0.02), 0.01, 1))
	local t = F.k / fps
	if F.k > 0 then F.T += dt end
	for _, s in ipairs(shot.skies or {}) do -- the light changing during the shot: { at, len, to }
		if t >= s.at and not s.done then
			s.from = s.from or Sky.now
			local k = math.clamp((t - s.at) / s.len, 0, 1)
			Sky.show(s.from, s.to, k * k * (3 - 2 * k))
			if k > 0.45 and Sky.now ~= s.to then
				Sky.now = s.to
				for _, a in pairs(F.actors) do a.lights:set(s.to) end
			end
			if k > 0.35 then -- the lamps come on one after another, nearest the camera first
				s.lamps = s.lamps or (function()
					local list, eye = CollectionService:GetTagged("TT_Lamp"), camera.CFrame.Position
					local far = {}
					for _, p in ipairs(list) do far[p] = (p:GetPivot().Position - eye).Magnitude end
					table.sort(list, function(a, b) return far[a] < far[b] end)
					return list
				end)()
				local upTo = math.floor(#s.lamps * math.clamp((k - 0.35) / 0.5, 0, 1) ^ 1.6)
				for i = (s.lit or 0) + 1, upTo do Sky.light(s.lamps[i], s.to) end
				s.lit = math.max(s.lit or 0, upTo)
			end
			s.done = k >= 1
		end
	end
	for _, g in ipairs(shot.swaps or {}) do -- other vehicles on the turntable
		if t >= g.at and not g.done then
			g.done = true
			F.yaw = g.yaw or (F.shown and F.shown.yaw or 0.6)
			F.show(g.class, g.paint)
		end
	end
	for _, c in ipairs(shot.confetti or {}) do
		if t >= c and t - 1 / fps < c then
			for _, e in ipairs(workspace.Race.Cannons:GetDescendants()) do if e:IsA("ParticleEmitter") then e.TimeScale = F.scale e:Emit(shot.paper or 14) end end
		end
	end
	for i, c in ipairs(shot.fireworks or {}) do
		if t >= c and t - 1 / fps < c then
			local spots = workspace.Race.Fireworks:GetChildren()
			local e = spots[(i * 2 - 1) % #spots + 1]:FindFirstChild("Burst")
			local colors = { Color3.fromRGB(255, 90, 90), Color3.fromRGB(255, 210, 63), Color3.fromRGB(80, 220, 255), Color3.fromRGB(140, 255, 120), Color3.fromRGB(255, 120, 220) }
			e.TimeScale = F.scale
			e.Color = ColorSequence.new(colors[i % #colors + 1])
			e:Emit(110)
		end
	end
	advance(shot, F.T, dt)
	aimCamera(shot, F.T, t)
	F.k += 1
	RunService.RenderStepped:Wait()
	RunService.RenderStepped:Wait()
	return tostring(F.k)
end
return "the set is ready: " .. #ReplicatedStorage.FilmCast:GetChildren() .. " in the cast"
