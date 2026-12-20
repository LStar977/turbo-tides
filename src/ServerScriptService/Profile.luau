-- Turbo Tides: what the game remembers about each player: their vehicle and paint, the kind of race and
-- time of day they picked last, how well they drive (so rivals stay a good match), races, wins and best
-- laps. It is on the Player as attributes, which their own device reads too, and saved to a data store
-- when it changes: at the latest when they leave.
--   TT_Class, TT_Paint, TT_Mode ("race", "power"), TT_Clock ("Day", "Sunset", "Night"), TT_Level,
--   TT_Races, TT_Wins, TT_Best_<Class> (seconds), and TT_Loaded once all of it is there
-- In Studio, saving needs Game Settings > Security > Enable Studio Access to API Services. Without it the
-- game plays the same, and forgets when the playtest stops.
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Stats = require(ReplicatedStorage:WaitForChild("TurboTides"):WaitForChild("VehicleStats"))

local Profile = {}
Profile.Modes = { race = true, power = true }
Profile.Clocks = { Day = true, Sunset = true, Night = true }

local EVERY = 60 -- seconds between saves of whatever changed
local saves = {} -- Player -> { dirty, safe } (safe: what was stored has been read, so it may be replaced)
local store, offline = nil, false

local function try(what, f)
	for attempt = 1, 3 do
		local ok, result = pcall(f)
		if ok then
			return true, result
		end
		local why = tostring(result)
		if RunService:IsStudio() and (why:find("not allowed") or why:find("API access") or why:find("must publish")) then
			if not offline then
				offline = true
				print("Turbo Tides: nothing is saved in this playtest. To try saving in Studio: Game Settings > Security > Enable Studio Access to API Services")
			end
			return false, why
		end
		warn(("Turbo Tides: could not %s (try %d): %s"):format(what, attempt, why))
		task.wait(attempt * 2)
	end
	return false, "gave up"
end

local function key(player)
	return "User_" .. player.UserId
end

local function pack(player)
	local best = {}
	for _, class in ipairs(Stats.Order) do
		best[class] = player:GetAttribute("TT_Best_" .. class)
	end
	return {
		version = 1,
		class = player:GetAttribute("TT_Class"),
		paint = player:GetAttribute("TT_Paint"),
		mode = player:GetAttribute("TT_Mode"),
		clock = player:GetAttribute("TT_Clock"),
		level = player:GetAttribute("TT_Level"),
		races = player:GetAttribute("TT_Races"),
		wins = player:GetAttribute("TT_Wins"),
		best = best,
	}
end

function Profile.save(player)
	local s = saves[player]
	if not s or not s.dirty or not s.safe or offline or not store then
		return
	end
	s.dirty = false
	local data, id = pack(player), player.UserId
	local ok = try("save " .. key(player), function()
		return store:UpdateAsync(key(player), function()
			return data, { id }
		end)
	end)
	if not ok then
		s.dirty = true
	end
end

local function set(player, name, value)
	if player:GetAttribute(name) ~= value then
		player:SetAttribute(name, value)
		if saves[player] then
			saves[player].dirty = true
		end
	end
end

local function isPaint(paint)
	return paint == "Signature" or Stats.Paints[paint] ~= nil
end

-- a player picked something (checked here: it comes from their device)
function Profile.choose(player, want)
	if type(want.class) == "string" and table.find(Stats.Order, want.class) then
		set(player, "TT_Class", want.class)
	end
	if type(want.paint) == "string" and isPaint(want.paint) then
		set(player, "TT_Paint", want.paint)
	end
	if type(want.mode) == "string" and Profile.Modes[want.mode] then
		set(player, "TT_Mode", want.mode)
	end
	if type(want.clock) == "string" and Profile.Clocks[want.clock] then
		set(player, "TT_Clock", want.clock)
	end
end

-- a race is over for them. Returns whether it was their best lap ever in this vehicle
function Profile.raced(player, class, place, best, level)
	set(player, "TT_Races", (player:GetAttribute("TT_Races") or 0) + 1)
	if place == 1 then
		set(player, "TT_Wins", (player:GetAttribute("TT_Wins") or 0) + 1)
	end
	set(player, "TT_Level", level)
	local name = "TT_Best_" .. class
	local before = player:GetAttribute(name)
	local record = best ~= nil and (before == nil or best < before - 0.001)
	if record then
		set(player, name, math.floor(best * 1000 + 0.5) / 1000)
	end
	return record and before ~= nil
end

local function load(player)
	local data = nil
	saves[player] = { dirty = false, safe = false }
	if store and not offline then
		local ok, result = try("load " .. key(player), function()
			return store:GetAsync(key(player))
		end)
		if ok and saves[player] then
			saves[player].safe = true
			data = result
		end
	end
	if not player.Parent then
		return
	end
	data = if type(data) == "table" then data else {}
	local defaults = { TT_Class = "Bubble", TT_Paint = "Signature", TT_Mode = "race", TT_Clock = "Day" }
	for name, value in pairs(defaults) do
		player:SetAttribute(name, player:GetAttribute(name) or value)
	end
	Profile.choose(player, data)
	for name, value in pairs({ TT_Level = data.level, TT_Races = data.races or 0, TT_Wins = data.wins or 0 }) do
		if type(value) == "number" then
			player:SetAttribute(name, value)
		end
	end
	for _, class in ipairs(Stats.Order) do
		local lap = type(data.best) == "table" and data.best[class]
		if type(lap) == "number" then
			player:SetAttribute("TT_Best_" .. class, lap)
		end
	end
	saves[player].dirty = false
	-- wins show in Roblox's own player list
	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"
	local wins = Instance.new("IntValue")
	wins.Name = "Wins"
	wins.Value = player:GetAttribute("TT_Wins") or 0
	wins.Parent = stats
	player:GetAttributeChangedSignal("TT_Wins"):Connect(function()
		wins.Value = player:GetAttribute("TT_Wins") or 0
	end)
	stats.Parent = player
	player:SetAttribute("TT_Loaded", true)
end

function Profile.start()
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore("TurboTides")
	end)
	store = if ok then result else nil
	offline = store == nil
	Players.PlayerAdded:Connect(load)
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(load, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		Profile.save(player)
		saves[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(EVERY)
			for player in pairs(saves) do
				task.spawn(Profile.save, player)
			end
		end
	end)
	game:BindToClose(function()
		local waiting = 0
		for player in pairs(saves) do
			waiting += 1
			task.spawn(function()
				Profile.save(player)
				waiting -= 1
			end)
		end
		local t0 = os.clock()
		while waiting > 0 and os.clock() - t0 < 20 do
			task.wait()
		end
	end)
end

return Profile
