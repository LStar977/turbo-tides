-- The Turbo Tides trailer: records a take. Runs on the server of a playtest (trailer/film.mjs sends it). The
-- computer racers drive a lap with the game's own physics and tricks, kept close together so they fill the
-- picture, and where every vehicle is, sixty times a second, goes into a buffer (see FRAME). A power-up take
-- also runs the game's PowerUps and keeps everything it tells the players.
local P = __PARAMS__ -- { name, seconds, power, gifts = { { at = seconds, who = n, kind, count } }, spread }
local ReplicatedStorage, ServerScriptService, RunService = game:GetService("ReplicatedStorage"), game:GetService("ServerScriptService"), game:GetService("RunService")
local TT = ReplicatedStorage.TurboTides
local RaceConfig = require(TT.RaceConfig)
local RaceRivals = require(ServerScriptService.RaceRivals)
local RivalPilot = require(TT.RivalPilot)
local Builder = require(TT.VehicleBuilder)
local RiderDoll = require(ServerScriptService.RiderDoll)
local Stats = require(TT.VehicleStats)
local track = RaceConfig.Active

-- the cast, in their signature colors as in the key art; ahead: where in the pack they like to be (road points)
local CAST = {
	{ name = "Riptide", class = "Riptide", paint = "Signature", lane = -3, nerve = 0.9, flair = 1, ahead = 5 },
	{ name = "Breaker", class = "Breaker", paint = "Signature", lane = 5, nerve = 0.8, flair = 1, ahead = 2 },
	{ name = "Swell", class = "Swell", paint = "Signature", lane = -8, nerve = 1, flair = 0.8, ahead = 1 },
	{ name = "Bubble", class = "Bubble", paint = "Red", lane = 8, nerve = 0.8, flair = 1, ahead = -2 },
	{ name = "BigWave", class = "BigWave", paint = "Signature", lane = -5, nerve = 0.8, flair = 1, ahead = -4 },
	{ name = "DuneHopper", class = "DuneHopper", paint = "Signature", lane = 2, nerve = 0.8, flair = 1, ahead = 0 },
	{ name = "Sandcastle", class = "Sandcastle", paint = "Signature", lane = 7, nerve = 0.8, flair = 0.6, ahead = -8 },
	{ name = "Pinky", class = "Bubble", paint = "Pink", lane = -9, nerve = 0.8, flair = 1, ahead = -6 },
}
-- copies for the players' devices to film with
local old = ReplicatedStorage:FindFirstChild("FilmCast")
if not old then
	local shelf = Instance.new("Folder")
	shelf.Name = "FilmCast"
	for _, who in ipairs(CAST) do
		local m = Builder.build(who.class, who.paint, CFrame.new(0, 500, 0))
		m.Name = who.name
		if Stats[who.class].driver == "seen" then
			RiderDoll.add(m, Stats[who.class].pose or {}, m:GetAttribute("PaintColor"))
		end
		for _, d in ipairs(m:GetDescendants()) do
			if d:IsA("ProximityPrompt") or d:IsA("VehicleSeat") then d:Destroy() end
		end
		m.Parent = shelf
	end
	shelf.Parent = ReplicatedStorage
end

local fleet = {}
for i, who in ipairs(CAST) do
	local slot = track.grid[i] + Vector3.new(0, Builder.rideHeight(who.class) + 0.3, 0)
	local rival = RaceRivals.spawn(who, slot, track.progress, nil)
	rival.car:SetAttribute("Route", if P.sand and table.find(P.sand, i) then "sand" else "road")
	rival.who = who
	fleet[i] = rival
end
RaceRivals.setPace(fleet, "Breaker", P.level or 1)
for _, r in ipairs(fleet) do r.pilot:destroy() r.pilot = RivalPilot.new(r.car, track.progress, true) end -- (the route was set after it was made)

-- FRAME, 44 bytes a vehicle: position (3 f32), turning as a quaternion (4 f32), speed and steering (2 f32),
-- springs pressed (4 u8), flags (u8: drift 1, boost 2, brake 4, on the ground 8), share on sand (u8), spare (2)
local FRAME, RATE = 44, 60
local frames = math.floor(P.seconds * RATE)
local buf = buffer.create(frames * #fleet * FRAME)
local events = {}
local function quaternion(cf)
	local axis, angle = cf:ToAxisAngle()
	local s = math.sin(angle / 2)
	return axis.X * s, axis.Y * s, axis.Z * s, math.cos(angle / 2)
end
local clock, n, go = 0, 0, false
local seen = {}
local racers = {}
for i, r in ipairs(fleet) do racers[i] = { name = r.who.name, car = r.car, rival = r, progress = r.progress, index = i } end
local function standings()
	local list = table.clone(racers)
	table.sort(list, function(a, b) return a.progress.fine > b.progress.fine end)
	return list
end
-- the game's own power-ups, with what they tell everyone written down
local PowerUps = nil
if P.power then
	shared.FilmTell = function(msg)
		local copy = table.clone(msg)
		if msg.car then
			for i, r in ipairs(fleet) do if r.car == msg.car then copy.car = i end end
		end
		table.insert(events, { t = clock, kind = "power", msg = copy })
	end
	local m = Instance.new("ModuleScript")
	m.Source = (ServerScriptService.PowerUps.Source:gsub("itemEvent:FireAllClients%(msg%)", "shared.FilmTell(msg)"):gsub("local CHANCES = {", "local CHANCES = shared.FilmChances or {"))
	m.Parent = ServerScriptService
	PowerUps = require(m)
	m:Destroy()
end
local gifts = table.clone(P.gifts or {})
local conns = {}
conns[1] = RunService.PreSimulation:Connect(function(dt)
	local others = RivalPilot.traffic(workspace.Vehicles)
	for _, r in ipairs(fleet) do r:step(dt, others) end
end)
conns[2] = RunService.Heartbeat:Connect(function(dt)
	if not go then return end
	clock += dt
	local now, sum = os.clock(), 0
	for _, r in ipairs(fleet) do
		r.progress:update(r.car.PrimaryPart.Position, now)
		sum += r.progress.fine
	end
	local mean = sum / #fleet
	for _, r in ipairs(fleet) do
		local gap = r.progress.fine - (mean + r.who.ahead * (P.spread or 1))
		if clock > 2.5 then r:setPace(r.base * (1 - 0.3 * math.clamp(gap / 14, -1, 1))) end
	end
	if PowerUps then
		for k = #gifts, 1, -1 do
			if clock >= gifts[k].at then
				local g = table.remove(gifts, k)
				racers[g.who].item = { kind = g.kind, count = g.count or 1, ready = 0, since = os.clock() - 20 }
				racers[g.who].patience = 0
			end
		end
		PowerUps.step(now)
	end
	while n < frames and n / RATE <= clock do
		for i, r in ipairs(fleet) do
			local o = (n * #fleet + (i - 1)) * FRAME
			local cf, ph = r.car.PrimaryPart.CFrame, r.pilot.physics
			local qx, qy, qz, qw = quaternion(cf)
			for k, v in ipairs({ cf.X, cf.Y, cf.Z, qx, qy, qz, qw, ph.speed, if ph.s.kind == "tank" then ph.tankSteer * 0.6 else ph.steer }) do
				buffer.writef32(buf, o + (k - 1) * 4, v)
			end
			for k, c in ipairs({ "FL", "FR", "RL", "RR" }) do
				buffer.writeu8(buf, o + 35 + k, math.clamp(math.floor(ph.comp[c] / ph.s.suspensionRest * 255), 0, 255))
			end
			buffer.writeu8(buf, o + 40, (if ph.drifting then 1 else 0) + (if ph.boostTime > 0 then 2 else 0) + (if ph.braking then 4 else 0) + (if ph.grounded > 0 then 8 else 0))
			buffer.writeu8(buf, o + 41, math.floor(ph.sandShare * 255))
		end
		n += 1
	end
	for i, r in ipairs(fleet) do
		seen[i] = seen[i] or {}
		for _, name in ipairs({ "Trick", "Hit", "Shield" }) do
			local v = r.car:GetAttribute(name)
			if v ~= seen[i][name] then
				seen[i][name] = v
				table.insert(events, { t = clock, kind = name, car = i, value = if v == nil then "" else tostring(v) })
			end
		end
	end
end)
task.wait(1.5) -- settle on the grid
for _, r in ipairs(fleet) do r.car:SetAttribute("TT_Hold", nil) r.car:SetAttribute("Wait", 0.02 + 0.2 * math.random()) end
go = true
if PowerUps then PowerUps.start(track, racers, standings) end
task.wait(P.seconds + 0.3)
for _, c in ipairs(conns) do c:Disconnect() end
if PowerUps then PowerUps.stop() end
local report = {}
for i, r in ipairs(fleet) do report[i] = ("%s at %d%s"):format(r.who.name, r.progress.fine, if r.pilot.putBacks > 0 then " (put back " .. r.pilot.putBacks .. ")" else "") end
for _, r in ipairs(fleet) do r:remove() end
shared.TTBuf = buf
shared.FilmMeta = game:GetService("HttpService"):JSONEncode({ name = P.name, rate = RATE, frames = n, cars = #fleet, bytes = buffer.len(buf), cast = (function() local c = {} for i, who in ipairs(CAST) do c[i] = who.name end return c end)(), events = (function()
	local out = {}
	for i, e in ipairs(events) do
		local m = nil
		if e.msg then
			m = {}
			for k, v in pairs(e.msg) do m[k] = if typeof(v) == "Vector3" then { v.X, v.Y, v.Z } else v end
		end
		out[i] = { t = e.t, kind = e.kind, car = e.car, value = e.value, msg = m }
	end
	return out
end)() })
return ("take %s: %d frames, %d events, %d bytes; %s"):format(P.name, n, #events, buffer.len(buf), table.concat(report, ", "))
