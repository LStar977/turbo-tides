-- Turbo Tides: runs races on the active track (RaceConfig.Active). Players get in by standing on one of the
-- start pads in the paddock, on foot or in a vehicle, or from the menu; Lobby keeps the list and says when to
-- go. Then everybody is put on the starting grid, those on foot in the vehicle they picked in the garage, and
-- computer racers (RaceRivals) take the rest of the eight places, in front of them. A 3-2-1 countdown, laps
-- counted by how far round the track each car has got (RaceProgress), live positions, and a celebration at
-- the finish line for each finisher.
-- Whoever was in first also picks the kind of race (plain, or with PowerUps) and its time of day, which
-- changes the light for everyone (TT_Clock on workspace). Who gets in during a race is in the next one.
-- Anyone who cuts out too much of the track, or wanders off, is put back where they left it, so a
-- race can always be finished; it goes on until every player is home. Cars are held still on the grid
-- and for a few seconds after finishing through the "TT_Hold" attribute, which DriveController obeys.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local TT = ReplicatedStorage:WaitForChild("TurboTides")
local RaceConfig = require(TT:WaitForChild("RaceConfig"))
local RaceProgress = require(TT:WaitForChild("RaceProgress"))
local RivalPilot = require(TT:WaitForChild("RivalPilot"))
local Builder = require(TT:WaitForChild("VehicleBuilder"))
local RaceRivals = require(script.Parent:WaitForChild("RaceRivals"))
local Garage = require(script.Parent:WaitForChild("Garage"))
local Lobby = require(script.Parent:WaitForChild("Lobby"))
local Profile = require(script.Parent:WaitForChild("Profile"))
local PowerUps = require(script.Parent:WaitForChild("PowerUps"))
local track = RaceConfig.Active

local FIELD = 8 -- racers in every race
local CUT_GRACE = 0.8 -- seconds after cutting too much out before a racer is put back
local AWAY_GRACE = 10 -- seconds a racer may be far off the track before they are put back
local LOST_GRACE = 14 -- seconds off the road without getting any further before they are put back
local IDLE_LIMIT = 120 -- seconds without getting any further before a racer is out, so races always end
local LAP_OF_HONOUR = 7 -- seconds a rival drives on after finishing, before it leaves

local remotes = TT:FindFirstChild("Remotes")
if not remotes then
	remotes = Instance.new("Folder")
	remotes.Name = "Remotes"
	remotes.Parent = TT
end
local function remote(name)
	local r = remotes:FindFirstChild(name)
	if not r then
		r = Instance.new("RemoteEvent")
		r.Name = name
		r.Parent = remotes
	end
	return r
end
local raceEvent = remote("RaceEvent")
local hornEvent = remote("Horn")

local state = "idle" -- idle, countdown (from lining up to GO), racing
local race = { mode = "race", clock = "Day" } -- the kind of race, and the time of day
local current = nil -- stands for the race under way, so one that was called off doesn't go on
local liningUp = {} -- Player -> true while they are being put on the grid
local inMenu = {} -- Player -> true while a menu covers their screen: standing on a pad means nothing then
workspace:SetAttribute("TT_Clock", workspace:GetAttribute("TT_Clock") or "Day")
-- everyone in the race: { name, car, class, player or rival, progress, lap, lapStart, best, finished, place,
-- time, movedAt, backAt }
local racers = {}
local running = {} -- the same racers in the order they are running, leader first
local byPlayer = {} -- Player -> their racer
local fleet = {} -- every rival on the track, also after the race until they leave
local raceStart = 0
local finishedCount = 0
local firstHome, lastHome = nil, 0 -- when the first and the latest player finished
local orderShown, nextOrder, nextPace, nextLook = "", 0, 0, 0

local carOf = Garage.carOf

-- a spot on the road, raised to where this vehicle rides (and a little more, to settle gently)
local function raised(car, cf, extra)
	return cf + Vector3.new(0, (car:GetAttribute("RideHeight") or 2.5) + extra, 0)
end

local function players()
	local list = {}
	for _, r in ipairs(racers) do
		if r.player then
			table.insert(list, r)
		end
	end
	return list
end

local function tellPlayers(msg)
	for _, r in ipairs(racers) do
		if r.player then
			raceEvent:FireClient(r.player, msg)
		end
	end
end

-- back to an ordinary car
local function release(r)
	if r.car and r.car.Parent then
		r.car:SetAttribute("TT_Hold", nil)
		r.car:SetAttribute("TT_Respawn", nil)
		RaceRivals.untag(r.car)
	end
end

local drop -- (below)
local function hold(r, on)
	if r.car and r.car.Parent then
		r.car:SetAttribute("TT_Hold", if on then true else nil)
	end
end

local function clearFleet()
	for _, rival in ipairs(fleet) do
		rival:remove()
	end
	fleet = {}
end

local function reset()
	racers, running, byPlayer = {}, {}, {}
	state, firstHome, lastHome, finishedCount, orderShown = "idle", nil, 0, 0, ""
	current = nil
	PowerUps.stop()
end

-- in the race that is on, and not across the line yet
local function isRacing(player)
	local r = byPlayer[player]
	return r ~= nil and not r.finished
end
-- free to get in for the next one?
local function mayRace(player)
	local away = inMenu[player] and not carOf(player) -- (who sits in a vehicle has no menu open, whatever we were told)
	return player:GetAttribute("TT_Loaded") == true and not away and not liningUp[player] and not isRacing(player)
end

-- what a player asks for in a menu: "choose" (remember a pick), "drive" (bring my vehicle), "join" (the
-- same, and race), "walk" (on foot, please), "menu" (it is open: put my vehicle away, and leave the race if
-- there is one); and "leave" from the card on the screen (not the next race after all). Everything else in
-- msg is optional: class, paint, mode, clock
raceEvent.OnServerEvent:Connect(function(player, msg)
	if type(msg) ~= "table" then
		return
	end
	if msg.type == "walk" or msg.type == "drive" or msg.type == "join" then
		inMenu[player] = nil
	end
	if not player:GetAttribute("TT_Loaded") then
		return
	end
	Profile.choose(player, msg)
	if msg.type == "menu" then
		inMenu[player] = true
		Lobby.leave(player)
		if isRacing(player) then
			drop(player)
		end
		Garage.putAway(player)
		return
	elseif msg.type == "leave" then
		Lobby.leave(player)
		return
	elseif msg.type ~= "drive" and msg.type ~= "join" or isRacing(player) or liningUp[player] then
		return
	end
	local class, paint = player:GetAttribute("TT_Class"), player:GetAttribute("TT_Paint")
	local car = carOf(player)
	local fits = car and (msg.class == nil or (car:GetAttribute("Class") == class and car:GetAttribute("Paint") == paint))
	if not fits or msg.type == "drive" then
		-- (if it doesn't work out, they are on foot: the race finds them a vehicle when it starts)
		Garage.bring(player, class, paint)
		if not player.Parent then
			return
		end
	end
	raceEvent:FireClient(player, { type = "seated" })
	if msg.type == "join" and mayRace(player) then
		Lobby.ask(player, player:GetAttribute("TT_Mode"), player:GetAttribute("TT_Clock"))
	end
end)
-- everybody arrives in a menu: the title screen
local function arrive(player)
	inMenu[player] = true
end
Players.PlayerAdded:Connect(arrive)
for _, player in ipairs(Players:GetPlayers()) do
	arrive(player)
end
Players.PlayerRemoving:Connect(function(player)
	inMenu[player], liningUp[player] = nil, nil
end)

-- a player is out of the race
function drop(player, reason)
	local r = byPlayer[player]
	if not r then
		return
	end
	byPlayer[player] = nil
	for _, list in ipairs({ racers, running }) do
		local at = table.find(list, r)
		if at then
			table.remove(list, at)
		end
	end
	release(r)
	if player.Parent then
		raceEvent:FireClient(player, { type = "out", reason = reason }) -- (no reason: they asked to leave)
	end
	PowerUps.forget(r)
	if #players() == 0 then
		-- nobody left to race against: the rivals go home
		for _, rival in ipairs(fleet) do
			rival.leaveAt = rival.leaveAt or os.clock() + 3
		end
		reset()
	end
end

-- follow a racer's car along the track; true when it has just finished a lap. Puts players back on
-- the track when they cut too much of it out or lose their way (RivalPilot does that for rivals).
local function follow(r, now)
	local p = r.progress
	local before = p.at
	p:update(r.car.PrimaryPart.Position, now)
	if p.at > before then
		r.movedAt = now
	end
	if r.player and now - r.backAt > 2 then
		local cut = p.cutSince and now - p.cutSince > CUT_GRACE
		local lost = p.awaySince and now - p.awaySince > AWAY_GRACE
		if p.off > track.progress.roadHalf + 20 and now - r.movedAt > LOST_GRACE then
			lost = true
		end
		if cut or lost then
			r.backAt, r.movedAt = now, now
			p.cutSince, p.awaySince = nil, nil
			local spot = raised(r.car, p:spot() or track.grid[1], 0.9)
			raceEvent:FireClient(r.player, { type = "back", cframe = spot, why = if cut then "cut" else "lost" })
		end
	end
	return p.at >= r.lap * p.lap
end

-- everyone in the order they are running, leader first. Starts from the order they were in: a racer
-- only moves up once they are clearly in front (half a point, 3 studs), so places don't flicker when
-- two cars run side by side.
local function standings()
	local function leads(a, b)
		if a.place or b.place then
			return a.place ~= nil and (b.place == nil or a.place < b.place)
		end
		return a.progress.fine > b.progress.fine + 0.5
	end
	for i = 2, #running do
		local r, j = running[i], i
		while j > 1 and leads(r, running[j - 1]) do
			running[j] = running[j - 1]
			j -= 1
		end
		running[j] = r
	end
	return running
end

local function sendStandings(now)
	if now < nextOrder then
		return
	end
	nextOrder = now + 0.2
	local names, key = {}, {}
	local order = standings()
	for i, r in ipairs(order) do
		names[i] = r.name
		key[i] = r.name .. (if r.place then "*" else "")
	end
	local now_ = table.concat(key, "|")
	if now_ == orderShown then
		return
	end
	orderShown = now_
	for i, r in ipairs(order) do
		if r.player then
			raceEvent:FireClient(r.player, { type = "standing", place = i, names = names })
		end
	end
end

-- how fast a player drives, learned from each race: their best lap compared with a near-perfect one
-- in the same vehicle. Rivals are set to match it next time, a touch quicker for someone who won and a
-- touch gentler for someone who came in near the back.
local FIRST_LEVEL = 1.12
local function levelOf(player)
	return player:GetAttribute("TT_Level") or FIRST_LEVEL
end
local function levelAfter(r)
	local level = levelOf(r.player)
	if r.best then
		level = level * 0.4 + 0.6 * r.best / RaceRivals.lapOf(r.class)
	end
	if r.place == 1 then
		level *= 0.985
	elseif not r.place or r.place >= 5 then
		level *= 1.02
	end
	return math.clamp(level, 0.97, 1.4)
end

local function endRace()
	local now = os.clock()
	local list = {}
	for i, r in ipairs(standings()) do
		local row = { name = r.name, id = r.player and r.player.UserId, place = i, time = r.time, best = r.best }
		if not r.finished then
			if r.rival then
				-- still out there: the time it is heading for
				local gone = math.max(now - raceStart, 1)
				row.time = gone * (track.laps * r.progress.lap) / math.max(r.progress.at, 1)
			else
				row.place, row.dnf = nil, true
			end
		end
		table.insert(list, row)
	end
	local drivers = players()
	for _, r in ipairs(drivers) do
		release(r)
		local record = Profile.raced(r.player, r.class, r.place, r.best, levelAfter(r))
		for _, row in ipairs(list) do
			if row.id == r.player.UserId then
				row.record = record
			end
		end
	end
	for _, rival in ipairs(fleet) do
		rival.leaveAt = rival.leaveAt or now + 5
	end
	for _, player in ipairs(Players:GetPlayers()) do
		local raced = byPlayer[player] ~= nil
		raceEvent:FireClient(player, { type = "results", list = list, again = raced })
	end
	reset()
end

-- each of these players in a vehicle, for a place on the grid: the one they sit in, or the one they picked in
-- the garage, brought to its place. Waits until they are; returns the vehicles in the same order (nil: no luck)
local function seatAll(going, firstPlace)
	local cars, left = {}, #going
	local open = true
	for i, player in ipairs(going) do
		task.spawn(function()
			local car = carOf(player)
			if not car and player.Parent and not inMenu[player] then
				local class, paint = player:GetAttribute("TT_Class"), player:GetAttribute("TT_Paint")
				local spot = track.grid[firstPlace + i - 1] + Vector3.new(0, Builder.rideHeight(class) + 0.3, 0)
				Garage.bring(player, class, paint, spot, function(model)
					model:SetAttribute("TT_Hold", true)
					model:SetAttribute("TT_Respawn", spot)
				end)
				car = carOf(player)
				while open and not car and player.Parent and Garage.isBringing(player) do
					task.wait(0.1) -- theirs was on its way already: they had just asked for it
					car = carOf(player)
				end
			end
			if open then
				cars[i] = car
				left -= 1
			elseif car and car.Parent then
				car:SetAttribute("TT_Hold", nil) -- too late for this race: theirs to drive about in
				car:SetAttribute("TT_Respawn", nil)
			end
		end)
	end
	local t0 = os.clock()
	while left > 0 and os.clock() - t0 < 6 do
		task.wait()
	end
	open = false
	return cars
end

local function startRace()
	local going, mode, clock = Lobby.take()
	local this = {}
	current, state = this, "countdown"
	race = { mode = mode, clock = clock }
	clearFleet()
	for _, player in ipairs(going) do
		liningUp[player] = true
		raceEvent:FireClient(player, { type = "lineup", mode = mode, clock = clock })
	end
	workspace:SetAttribute("TT_Clock", clock)
	task.wait(0.55) -- by now a wave covers their screens
	-- rivals fill the places in front; players line up behind them
	local cast = RaceRivals.cast(math.min(FIELD, #track.grid) - #going)
	racers, running, byPlayer = {}, {}, {}
	for i, who in ipairs(cast) do
		local slot = track.grid[i] + Vector3.new(0, Builder.rideHeight(who.class) + 0.3, 0)
		local rival = RaceRivals.spawn(who, slot, track.progress, if going[1].Parent then going[1] else nil)
		table.insert(fleet, rival)
		local r = { name = rival.name, car = rival.car, class = who.class, rival = rival, progress = rival.progress }
		table.insert(racers, r)
		table.insert(running, r)
	end
	local cars = seatAll(going, #cast + 1)
	for i, player in ipairs(going) do
		liningUp[player] = nil
		local car = cars[i]
		if car and player.Parent and carOf(player) == car then
			local r = { name = player.DisplayName, player = player, car = car, class = car:GetAttribute("Class") }
			table.insert(racers, r)
			table.insert(running, r)
			byPlayer[player] = r
			hold(r, true)
			RaceRivals.tag(car, r.name)
			local spot = raised(car, track.grid[#cast + i], 0.3)
			car:SetAttribute("TT_Respawn", spot)
			raceEvent:FireClient(player, { type = "grid", cframe = spot, field = FIELD, mode = race.mode, clock = race.clock })
		elseif player.Parent then
			if car and car.Parent then
				car:SetAttribute("TT_Hold", nil)
				car:SetAttribute("TT_Respawn", nil)
			end
			raceEvent:FireClient(player, { type = "out", reason = if not inMenu[player] then "your vehicle didn't turn up. Try again!" else nil })
		end
	end
	local drivers = players()
	if #drivers == 0 then
		-- everyone has gone: no race
		clearFleet()
		reset()
		return
	end
	-- how fast the rivals go: from what the quickest player drives, and how they have been doing
	local class, level = drivers[1].class, 0
	for _, r in ipairs(drivers) do
		if RaceRivals.lapOf(r.class) < RaceRivals.lapOf(class) then
			class = r.class
		end
		level += levelOf(r.player) / #drivers
	end
	RaceRivals.setPace(fleet, class, level)
	task.wait(1.4)
	for n = 3, 1, -1 do
		if current ~= this then
			return
		end
		tellPlayers({ type = "count", n = n })
		task.wait(1)
	end
	if current ~= this then
		return
	end
	raceStart = os.clock()
	for _, r in ipairs(racers) do
		r.progress = r.progress or RaceProgress.new(track.progress)
		r.progress:reset()
		r.lap, r.lapStart, r.movedAt, r.backAt = 1, raceStart, raceStart, 0
		hold(r, false)
	end
	for _, rival in ipairs(fleet) do
		task.delay(1.5, rival.car.SetAttribute, rival.car, "Wait", 0) -- whoever takes over later drives straight on
	end
	tellPlayers({ type = "go", laps = track.laps, field = #racers })
	orderShown, nextOrder = "", 0
	if race.mode == "power" then
		PowerUps.start(track, racers, standings)
	end
	state = "racing"
end

local function finish(r, now)
	r.finished = true
	finishedCount += 1
	r.place = finishedCount
	r.time = now - raceStart
	if r.player then
		firstHome = firstHome or now
		lastHome = now
		hold(r, true)
		raceEvent:FireClient(r.player, { type = "finish", place = r.place, time = r.time, best = r.best, hold = track.finishHold })
		task.delay(track.finishHold, hold, r, false)
	else
		r.rival:setPace(r.rival.base * 0.75) -- a lap of honour, out of everyone's way
		r.rival.leaveAt = now + LAP_OF_HONOUR
	end
	if r.player or r.place <= 3 then
		raceEvent:FireAllClients({ type = "celebrate", name = r.name, place = r.place, rival = r.rival ~= nil, at = r.car.PrimaryPart.Position })
	end
end

-- ───────────── the rivals: how fast, when they honk, and when they leave ─────────────
local function mindRivals(now)
	for i = #fleet, 1, -1 do
		if fleet[i].leaveAt and now > fleet[i].leaveAt then
			fleet[i]:remove(true)
			table.remove(fleet, i)
		end
	end
	if now < nextPace then
		return
	end
	local dt = 0.2
	nextPace = now + dt
	-- the ones near a player go to that player's device
	local nearby = {}
	for _, player in ipairs(Players:GetPlayers()) do
		local car = carOf(player)
		if car then
			table.insert(nearby, { player = player, at = car.PrimaryPart.Position })
		end
	end
	for _, rival in ipairs(fleet) do
		rival:chooseHost(nearby)
	end
	if state ~= "racing" then
		return
	end
	-- the player nearest the front sets the pace they are measured against
	local lead, cars = nil, {}
	for _, r in ipairs(racers) do
		if r.player and not r.finished and r.car.PrimaryPart then
			lead = math.max(lead or 0, r.progress.at)
			table.insert(cars, r.car.PrimaryPart)
		end
	end
	for _, r in ipairs(racers) do
		if r.rival and r.rival.car.Parent then
			if lead and not r.finished then
				r.rival:ease(r.progress.at - lead, dt)
			end
			if r.rival:impatient(cars, now, dt) then
				hornEvent:FireAllClients(r.rival.car)
			end
		end
	end
end

RunService.PreSimulation:Connect(function(dt)
	if #fleet > 0 then
		local others = RivalPilot.traffic(workspace.Vehicles)
		for _, rival in ipairs(fleet) do
			rival:step(dt, others)
		end
	end
end)

-- ───────────── for those who wait for the next one ─────────────
local told = nil -- what they were told last: { mode, lap, laps, over }
local nextGuess = 0
-- the race that is on: its leader's lap, and about when it will be over (by everybody's clock)
local function underWay(now)
	if state == "idle" then
		told = nil
		return nil
	end
	local lap, over = 0, told and told.over
	if state == "racing" then
		local gone = now - raceStart
		local first, last = math.huge, 0 -- seconds from GO to the first and the last player's finish
		for _, r in ipairs(racers) do
			if r.player then
				lap = math.max(lap, r.lap or 1)
				local whole = r.time or gone * track.laps * r.progress.lap / math.max(r.progress.at, 1)
				first, last = math.min(first, whole), math.max(last, whole)
			end
		end
		if now >= nextGuess and gone > 20 and first < math.huge then
			nextGuess = now + 3
			local guess = workspace:GetServerTimeNow() - gone + math.max(gone, math.min(last, first + track.endAfterWinner)) + track.finishHold
			if not over or math.abs(guess - over) > 8 then
				over = math.floor(guess)
			end
		end
	end
	if not told or told.mode ~= race.mode or told.lap ~= lap or told.over ~= over then
		told = { mode = race.mode, lap = lap, laps = track.laps, over = over }
	end
	return told
end

-- ───────────── the race ─────────────
RunService.Heartbeat:Connect(function()
	local now = os.clock()
	mindRivals(now)

	-- anyone who got out of their car, or left the game, is out of the race (after the finish they may)
	for player, r in pairs(table.clone(byPlayer)) do
		if not player.Parent or (not r.finished and carOf(player) ~= r.car) then
			drop(player, "you left your car")
		end
	end

	PowerUps.step(now)
	if now >= nextLook then
		nextLook = now + 0.1
		if Lobby.step(now, mayRace, underWay(now)) then
			task.spawn(function()
				local ok, e = xpcall(startRace, debug.traceback)
				if not ok then
					-- whatever went wrong, the next race must still be possible
					warn("Turbo Tides: the race could not start: " .. tostring(e))
					local sorry = { type = "out", reason = "something went wrong. Try again!" }
					for _, r in ipairs(players()) do
						release(r)
						raceEvent:FireClient(r.player, sorry)
					end
					for player in pairs(liningUp) do
						raceEvent:FireClient(player, sorry)
					end
					table.clear(liningUp)
					clearFleet()
					reset()
				end
			end)
		end
	end
	if state == "racing" then
		local allHome = true
		for _, r in ipairs(table.clone(racers)) do
			if not r.finished and r.car.PrimaryPart then
				if r.player then
					allHome = false
				end
				if r.player and now - r.movedAt > IDLE_LIMIT then
					drop(r.player, "you stopped racing")
				elseif follow(r, now) then
					local lapTime = now - r.lapStart
					r.best = if r.best then math.min(r.best, lapTime) else lapTime
					r.lapStart = now
					if r.lap >= track.laps then
						finish(r, now)
					else
						r.lap += 1
						if r.player then
							raceEvent:FireClient(r.player, { type = "lap", lap = r.lap, laps = track.laps, lapTime = lapTime })
						end
					end
				end
			end
		end
		if state ~= "racing" then
			return -- the last player just left
		end
		sendStandings(now)
		if allHome and now - lastHome >= track.finishHold then
			endRace()
		elseif firstHome and now - firstHome >= track.endAfterWinner then
			endRace()
		end
	end
end)
