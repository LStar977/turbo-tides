-- Turbo Tides: who is in the next race. There are two ways in, and they count together, up to eight players:
-- stand on a start pad in the paddock, on foot or in a vehicle (stepping off takes you out again), or press
-- START! in the menu (then you are in until you open the menu again, or leave).
-- Whoever has been in the longest decides what kind of race it is, and both pads show that one. It starts
-- when the time is up, and sooner when all eight places are taken or everybody in the game is in. While a race
-- is on, the next one fills up and waits for it to end.
--   Lobby.ask(player, mode, clock)    they pressed START!
--   Lobby.leave(player)               out again, whichever way they got in
--   Lobby.has(player)
--   Lobby.step(now, may, busy)        looks who stands where; true when it is time to go. may(player): could they
--                                     race now? busy: nil, or the race that is on: { lap, laps, over }
--   Lobby.take()                      who goes: the players, and the kind of race they chose
-- Every device shows the same thing (NextRace) from TT_Next on workspace: what publish() below writes.
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TT = ReplicatedStorage:WaitForChild("TurboTides")
local RaceConfig = require(TT:WaitForChild("RaceConfig"))
local Garage = require(script.Parent:WaitForChild("Garage"))

local Lobby = {}

local track = RaceConfig.Active
local RULES = RaceConfig.Start
local PADS = { race = track.pad.center, power = track.powerPad.center }

local list = {} -- in the order they came: { player, how = "pad" or "menu", mode, clock }
local openedAt = nil -- when the wait began (nil: nobody is in, or a race is on)
local deadline = 0 -- when it is over
local quickSince = nil -- since when there has been nobody left to wait for
local endsAt, endsAtServer = nil, nil -- when the race starts: by this machine's clock, and by everybody's
local shown = ""

local function find(player)
	for i, e in ipairs(list) do
		if e.player == player then
			return e, i
		end
	end
	return nil
end

function Lobby.has(player)
	return find(player) ~= nil
end

local function add(player, how, mode, clock)
	table.insert(list, { player = player, how = how, mode = mode, clock = clock })
	if openedAt then
		-- someone new: never off again before they have looked round (but not forever)
		local now = os.clock()
		deadline = math.min(math.max(deadline, now + RULES.late), openedAt + 2 * RULES.wait)
	end
end

function Lobby.leave(player)
	local _, i = find(player)
	if i then
		table.remove(list, i)
	end
end

function Lobby.ask(player, mode, clock)
	local e = find(player)
	if e then
		e.how = "menu" -- they were standing on a pad: now they may walk about
	else
		add(player, "menu", mode, clock)
	end
end

-- the pad a player stands on, or has driven onto. Someone on one has to go a step past its edge to be off it
local function padUnder(player, now_)
	local car = Garage.carOf(player)
	local humanoid = Garage.humanoid(player)
	local at = (car and car.PrimaryPart.Position) or (humanoid and humanoid.RootPart.Position)
	if not at then
		return nil
	end
	for mode, c in pairs(PADS) do
		local reach = track.pad.radius + (if now_ == mode then 2 else 0)
		if Vector2.new(at.X - c.X, at.Z - c.Z).Magnitude <= reach and math.abs(at.Y - c.Y) < 30 then
			return mode
		end
	end
	return nil
end

local function look(may)
	for _, player in ipairs(Players:GetPlayers()) do
		local e = find(player)
		if not may(player) then
			if e then
				Lobby.leave(player)
			end
		elseif not e or e.how == "pad" then
			local mode = padUnder(player, e and e.mode)
			if mode ~= (e and e.mode) then
				if e then
					Lobby.leave(player)
				end
				if mode then
					add(player, "pad", mode, player:GetAttribute("TT_Clock") or "Day")
				end
			end
		end
	end
	for i = #list, 1, -1 do
		if not list[i].player.Parent then
			table.remove(list, i)
		end
	end
end

local function publish(busy, quick)
	local ids = {}
	for i, e in ipairs(list) do
		ids[i] = e.player.UserId -- (whoever comes after the last place is in the race after it)
	end
	local text = HttpService:JSONEncode({
		ids = ids,
		places = RULES.places,
		mode = list[1] and list[1].mode,
		clock = list[1] and list[1].clock,
		ends = endsAtServer,
		quick = quick,
		race = busy,
	})
	if text ~= shown then
		shown = text
		workspace:SetAttribute("TT_Next", text)
	end
end

function Lobby.step(now, may, busy)
	look(may)
	local count = math.min(#list, RULES.places)
	local quick = nil
	local ends = nil
	if count == 0 or busy then
		openedAt, quickSince = nil, nil
	else
		if not openedAt then
			openedAt, deadline = now, now + RULES.wait
		end
		quick = if count >= RULES.places then "full" elseif count >= #Players:GetPlayers() then "all" else nil
		quickSince = if quick then quickSince or now else nil
		ends = if quick then math.min(deadline, quickSince + RULES.soon) else deadline
	end
	if ends ~= endsAt then
		endsAt = ends
		endsAtServer = if ends then math.floor((workspace:GetServerTimeNow() + ends - now) * 100) / 100 else nil
	end
	publish(busy, quick)
	return endsAt ~= nil and now >= endsAt
end

function Lobby.take()
	local going = {}
	local mode, clock = list[1].mode, list[1].clock
	for i = 1, math.min(#list, RULES.places) do
		going[i] = table.remove(list, 1).player
	end
	openedAt, quickSince, endsAt, endsAtServer = nil, nil, nil, nil
	return going, mode, clock
end

Players.PlayerRemoving:Connect(Lobby.leave)

return Lobby
