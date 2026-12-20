-- Turbo Tides: runs races on the active track (RaceConfig.Active). Drive onto the RACE pad to start
-- one; anyone else who drives onto it in the next few seconds joins in. Then: the starting grid, a
-- 3-2-1 countdown, laps counted by how far round the track each car has got (RaceProgress), and a
-- celebration at the finish line for each finisher. Anyone who cuts out too much of the track, or
-- wanders off, is put back where they left it, so a race can always be finished. Cars are held still
-- on the grid and for a few seconds after finishing through the "TT_Hold" attribute, which each
-- driver's DriveController obeys.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local TT = ReplicatedStorage:WaitForChild("TurboTides")
local RaceConfig = require(TT:WaitForChild("RaceConfig"))
local RaceProgress = require(TT:WaitForChild("RaceProgress"))
local track = RaceConfig.Active

local CUT_GRACE = 0.8 -- seconds after cutting too much out before a racer is put back
local AWAY_GRACE = 10 -- seconds a racer may be far off the track before they are put back
local IDLE_LIMIT = 120 -- seconds without getting any further before a racer is out, so races always end

local remotes = TT:FindFirstChild("Remotes")
if not remotes then
	remotes = Instance.new("Folder")
	remotes.Name = "Remotes"
	remotes.Parent = TT
end
local raceEvent = remotes:FindFirstChild("RaceEvent")
if not raceEvent then
	raceEvent = Instance.new("RemoteEvent")
	raceEvent.Name = "RaceEvent"
	raceEvent.Parent = remotes
end

local state = "idle" -- idle, gathering, countdown, racing
local racers = {} -- [Player] = { car, progress, lap, lapStart, best, finished, place, time, movedAt, backAt }
local results = {} -- finishers in order, then anyone who dropped out
local gatherEnds, raceStart, lastFinishAt = 0, 0, 0
local winnerAt = nil
local finishedCount = 0

local function carOf(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	if seat and seat.Name == "DriverSeat" and seat.Parent and seat.Parent.PrimaryPart then
		return seat.Parent
	end
	return nil
end

-- a spot on the road, raised to where this vehicle rides (and a little more, to settle gently)
local function raised(car, cf, extra)
	return cf + Vector3.new(0, (car:GetAttribute("RideHeight") or 2.5) + extra, 0)
end

-- follow a racer's car along the track; true when it has just finished a lap. Puts them back on the
-- track when they cut too much of it out or lose their way.
local function follow(player, r, now)
	local p = r.progress
	local before = p.at
	p:update(r.car.PrimaryPart.Position, now)
	if p.at > before then
		r.movedAt = now
	end
	if now - r.backAt > 2 then
		local cut = p.cutSince and now - p.cutSince > CUT_GRACE
		local lost = p.awaySince and now - p.awaySince > AWAY_GRACE
		if cut or lost then
			r.backAt = now
			p.cutSince, p.awaySince = nil, nil
			local spot = raised(r.car, p:spot() or track.grid[1], 0.9)
			raceEvent:FireClient(player, { type = "back", cframe = spot, why = if cut then "cut" else "lost" })
		end
	end
	return p.at >= r.lap * p.lap
end

local function count(t)
	local n = 0
	for _ in pairs(t) do
		n += 1
	end
	return n
end

local function sendRacers(msg)
	for player in pairs(racers) do
		raceEvent:FireClient(player, msg)
	end
end

local function hold(r, on)
	if r.car and r.car.Parent then
		r.car:SetAttribute("TT_Hold", if on then true else nil)
	end
end

local function drop(player, reason)
	local r = racers[player]
	if not r then
		return
	end
	racers[player] = nil
	hold(r, false)
	if r.car then
		r.car:SetAttribute("TT_Respawn", nil)
	end
	if state == "racing" and not r.finished then
		table.insert(results, { name = player.DisplayName, dnf = true })
	end
	if player.Parent then
		raceEvent:FireClient(player, { type = "out", reason = reason })
	end
end

local function endRace()
	for player, r in pairs(racers) do
		hold(r, false)
		r.car:SetAttribute("TT_Respawn", nil)
		if not r.finished then
			table.insert(results, { name = player.DisplayName, dnf = true })
		end
	end
	raceEvent:FireAllClients({ type = "results", list = results })
	racers, results = {}, {}
	state, winnerAt, finishedCount = "idle", nil, 0
end

local function startRace()
	state = "countdown"
	results = {}
	local slot = 0
	for player, r in pairs(racers) do
		slot += 1
		if slot > #track.grid then
			drop(player, "the grid is full")
		else
			hold(r, true)
			local spot = raised(r.car, track.grid[slot], 0.3)
			r.car:SetAttribute("TT_Respawn", spot)
			raceEvent:FireClient(player, { type = "grid", cframe = spot })
		end
	end
	task.wait(1.2)
	for n = 3, 1, -1 do
		if next(racers) == nil then
			state = "idle"
			return
		end
		sendRacers({ type = "count", n = n })
		task.wait(1)
	end
	raceStart = os.clock()
	for _, r in pairs(racers) do
		r.progress = RaceProgress.new(track.progress)
		r.lap, r.lapStart, r.movedAt, r.backAt = 1, raceStart, raceStart, 0
		hold(r, false)
	end
	sendRacers({ type = "go", laps = track.laps })
	state = "racing"
end

local function finish(player, r, now)
	r.finished = true
	finishedCount += 1
	r.place = finishedCount
	r.time = now - raceStart
	winnerAt = winnerAt or now
	lastFinishAt = now
	hold(r, true)
	table.insert(results, { name = player.DisplayName, place = r.place, time = r.time, best = r.best })
	raceEvent:FireClient(player, { type = "finish", place = r.place, time = r.time, best = r.best, hold = track.finishHold })
	raceEvent:FireAllClients({ type = "celebrate", name = player.DisplayName, place = r.place, at = r.car.PrimaryPart.Position })
	task.delay(track.finishHold, hold, r, false)
end

RunService.Heartbeat:Connect(function()
	local now = os.clock()

	-- anyone who got out of their car, or left the game, is out of the race
	for player, r in pairs(racers) do
		if not player.Parent or carOf(player) ~= r.car then
			drop(player, "you left your car")
		end
	end

	if state == "idle" or state == "gathering" then
		-- drivers on the RACE pad join (and the first one starts the wait for others)
		for _, player in ipairs(Players:GetPlayers()) do
			local car = carOf(player)
			if car and not racers[player] then
				local p, c = car.PrimaryPart.Position, track.pad.center
				if Vector2.new(p.X - c.X, p.Z - c.Z).Magnitude <= track.pad.radius then
					if state == "idle" then
						state = "gathering"
						gatherEnds = now + track.gatherTime
					end
					racers[player] = { car = car }
					raceEvent:FireAllClients({ type = "gather", startsIn = gatherEnds - now, count = count(racers) })
					raceEvent:FireClient(player, { type = "joined", startsIn = gatherEnds - now })
				end
			end
		end
		if state == "gathering" then
			if next(racers) == nil then
				state = "idle"
				raceEvent:FireAllClients({ type = "cancel" })
			elseif now >= gatherEnds then
				state = "countdown"
				task.spawn(startRace)
			end
		end
	elseif state == "racing" then
		local allDone = true
		for player, r in pairs(racers) do
			if not r.finished then
				allDone = false
				if now - r.movedAt > IDLE_LIMIT then
					drop(player, "you stopped racing")
				elseif follow(player, r, now) then
					local lapTime = now - r.lapStart
					r.best = if r.best then math.min(r.best, lapTime) else lapTime
					r.lapStart = now
					if r.lap >= track.laps then
						finish(player, r, now)
					else
						r.lap += 1
						raceEvent:FireClient(player, { type = "lap", lap = r.lap, laps = track.laps, lapTime = lapTime })
					end
				end
			end
		end
		if next(racers) == nil then
			endRace()
		elseif allDone and now - lastFinishAt >= track.finishHold then
			endRace()
		elseif winnerAt and now - winnerAt >= track.endAfterWinner then
			endRace()
		end
	end
end)
