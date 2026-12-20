-- Turbo Tides: power-up races. Mystery bubbles float in rows across the road; driving through one gives a
-- power-up, better ones the farther back you are:
--   balloon  a water balloon, thrown at whoever is ahead (or behind, with the brake held): they spin out
--   shield   a bubble that stops the next hit
--   turbo    a fizzy soda: a long boost
--   jelly    a jellyfish left on the road behind: whoever drives into it spins out
--   wave     a tidal wave that runs up the road and tumbles everyone it passes, unless they are in the air
-- Everything that counts happens here: who takes a bubble, what flies where, and who is hit. Players' devices
-- draw it (PowerUpClient) from the same numbers. A hit or a turbo reaches whichever device drives the vehicle as
-- an attribute on it ("Hit", "Turbo"; see DriveController and RivalPilot).
-- The computer racers use theirs with a little sense, and go a bit easier on players.
--   PowerUps.start(track, racers, standings)   PowerUps.step(now)   PowerUps.stop()   PowerUps.forget(racer)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TT = ReplicatedStorage:WaitForChild("TurboTides")
local remotes = TT:WaitForChild("Remotes")
local itemEvent = remotes:FindFirstChild("PowerUp") or Instance.new("RemoteEvent")
itemEvent.Name = "PowerUp"
itemEvent.Parent = remotes
local PowerUpRules = require(TT:WaitForChild("PowerUpRules"))

local PowerUps = {}
local game_ = nil -- the race under way: { racers, standings, boxes, balloons, traps, waves, ... }
local rng = Random.new()

local READY = PowerUpRules.READY
local BACK = 4.5 -- seconds until a taken bubble is back
local SAFE = 3.4 -- seconds after a hit in which nothing else can hit them (longer for players)
local WAVE_REST = 16 -- seconds between one tidal wave and the next, whoever has it
local SHIELD = 10
local TRAP_LIFE = 40

-- chances by how far back a racer is: the first row that fits (share of the field in front of them)
local CHANCES = {
	{ upTo = 0.01, shield = 34, jelly = 36, balloon = 30 },
	{ upTo = 0.35, shield = 20, jelly = 18, balloon = 40, turbo = 22 },
	{ upTo = 0.7, balloon = 24, balloon3 = 20, turbo = 34, shield = 14, jelly = 6, wave = 2 },
	{ upTo = 2, turbo = 42, balloon3 = 30, wave = 12, shield = 16 },
}
local function draw(share)
	for _, row in ipairs(CHANCES) do
		if share <= row.upTo then
			local total = 0
			for kind, n in pairs(row) do
				total += if kind == "upTo" then 0 else n
			end
			local x = rng:NextNumber() * total
			for kind, n in pairs(row) do
				if kind ~= "upTo" then
					x -= n
					if x <= 0 then
						return kind
					end
				end
			end
		end
	end
	return "balloon"
end

local function chassisOf(r)
	return r.car and r.car.Parent and r.car.PrimaryPart
end
local function tell(msg)
	itemEvent:FireAllClients(msg)
end
local function tag(r, name, value)
	r.tagged = (r.tagged or 0) + 1
	r.car:SetAttribute(name, value .. ":" .. r.tagged)
end

-- ───────────── getting hit ─────────────
local function hit(r, kind, by)
	local chassis = chassisOf(r)
	local now = os.clock()
	if not chassis or r.finished or now < (r.safeUntil or 0) then
		return false
	end
	if r.shieldUntil then
		r.shieldUntil = nil
		r.safeUntil = now + 1
		r.car:SetAttribute("Shield", nil)
		tell({ type = "blocked", car = r.car })
		return false
	end
	r.safeUntil = now + SAFE + (if r.player then 2.5 else 0)
	tag(r, "Hit", if kind == "wave" then "Tumble" else "Dizzy")
	tell({ type = "hit", car = r.car, kind = kind, name = r.name, id = r.player and r.player.UserId, by = by and by.name, byId = by and by.player and by.player.UserId })
	return true
end

local function splash(at, by, direct)
	tell({ type = "splash", at = at })
	for _, r in ipairs(game_.racers) do
		local chassis = chassisOf(r)
		if chassis and r ~= by and (r == direct or (chassis.Position - at).Magnitude < PowerUpRules.SPLASH) then
			hit(r, "balloon", by)
		end
	end
end

-- ───────────── using them ─────────────
-- the racer nearest ahead (way 1) or behind (way -1) within reach road points
local function nearest(r, way, reach)
	local best, found = reach, nil
	for _, o in ipairs(game_.racers) do
		if o ~= r and not o.finished and chassisOf(o) then
			local gap = (o.progress.fine - r.progress.fine) * way
			if gap > 0.4 and gap < best then
				best, found = gap, o
			end
		end
	end
	return found, best
end

local function throw(r, back)
	local chassis = chassisOf(r)
	local way = if back then -1 else 1
	local target = nearest(r, way, 42)
	local look = chassis.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z).Unit * way
	local from = chassis.Position + Vector3.new(0, 4.5, 0) + flat * 3
	local aim, seconds
	if target then
		local them = chassisOf(target)
		local to = them.Position - from
		-- only at what is more or less in front, and near enough to reach
		if to.Magnitude > 230 or Vector3.new(to.X, 0, to.Z).Unit:Dot(flat) < 0.35 then
			target = nil
		else
			seconds = math.clamp(to.Magnitude / 190, 0.45, 1.15)
			local off = if r.rival then 5 + (if target.player then 6 else 0) else 2
			aim = them.Position + them.AssemblyLinearVelocity * seconds + Vector3.new(rng:NextNumber(-off, off), -1.5, rng:NextNumber(-off, off))
		end
	end
	if not target then
		seconds = 0.85
		aim = from + flat * 110 + chassis.AssemblyLinearVelocity * (if back then 0.2 else 0.5) - Vector3.new(0, 6, 0)
	end
	local pull = Vector3.new(0, -PowerUpRules.PULL, 0)
	local speed = (aim - from) / seconds - pull * seconds / 2
	game_.count += 1
	local b = { id = game_.count, from = from, speed = speed, pull = pull, seconds = seconds, at = os.clock(), by = r }
	table.insert(game_.balloons, b)
	tell({ type = "throw", id = b.id, from = from, speed = speed, seconds = seconds, car = r.car })
end

local function dropJelly(r)
	local chassis = chassisOf(r)
	local cf = chassis.CFrame
	local at = cf.Position - cf.LookVector * (chassis.Size.Z / 2 + 5)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { workspace.Vehicles }
	params.IgnoreWater = true
	local ground = workspace:Raycast(at + Vector3.new(0, 6, 0), Vector3.new(0, -60, 0), params)
	at = ground and ground.Position or at - Vector3.new(0, 2, 0)
	game_.count += 1
	table.insert(game_.traps, { id = game_.count, at = at, by = r, since = os.clock() })
	tell({ type = "jelly", id = game_.count, at = at, car = r.car })
end

local function raiseWave(r)
	game_.count += 1
	local w = { id = game_.count, from = r.progress.fine % r.progress.lap + 4, at = os.clock(), by = r, done = {} }
	table.insert(game_.waves, w)
	tell({ type = "wave", id = w.id, from = w.from, start = workspace:GetServerTimeNow(), car = r.car })
end

local function use(r, back)
	local item = r.item
	local now = os.clock()
	if not game_ or not item or now < item.ready or r.finished or not chassisOf(r) then
		return
	end
	item.count -= 1
	item.ready = now + 0.35
	local kind = item.kind
	if item.count <= 0 then
		r.item = nil
	end
	if r.player then
		itemEvent:FireClient(r.player, { type = "left", count = math.max(item.count, 0) })
	end
	if kind == "balloon" then
		throw(r, back)
	elseif kind == "shield" then
		r.shieldUntil = now + SHIELD
		r.car:SetAttribute("Shield", true)
		tell({ type = "shield", car = r.car })
	elseif kind == "turbo" then
		tag(r, "Turbo", "Soda")
		tell({ type = "turbo", car = r.car })
	elseif kind == "jelly" then
		dropJelly(r)
	elseif kind == "wave" then
		raiseWave(r)
	end
end

itemEvent.OnServerEvent:Connect(function(player, what, back)
	if what ~= "use" or not game_ then
		return
	end
	for _, r in ipairs(game_.racers) do
		if r.player == player then
			use(r, back == true)
		end
	end
end)

-- ───────────── the computer racers ─────────────
local function consider(r, now)
	local item = r.item
	if not item or now < (r.thinkAt or 0) or now < item.ready then
		return
	end
	r.thinkAt = now + 0.4
	local held = now - item.since
	local tired = held > r.patience -- long enough: use it anyway
	if item.kind == "balloon" then
		local target, gap = nearest(r, 1, 30)
		if target and gap > 2 then
			-- with a player in front they wait longer, and don't always throw
			if not target.player or rng:NextNumber() < 0.3 or held > 7 then
				use(r)
			end
		elseif tired then
			use(r, nearest(r, -1, 20) ~= nil)
		end
	elseif item.kind == "jelly" then
		local _, gap = nearest(r, -1, 16)
		if gap < 14 and rng:NextNumber() < 0.4 or tired then
			use(r)
		end
	elseif item.kind == "shield" then
		local danger = false
		for _, b in ipairs(game_.balloons) do
			local chassis = chassisOf(r)
			local lands = b.from + b.speed * b.seconds + b.pull * b.seconds ^ 2 / 2
			danger = danger or (b.by ~= r and (lands - chassis.Position).Magnitude < 40 and rng:NextNumber() < 0.5)
		end
		if danger or tired then
			use(r)
		end
	elseif item.kind == "turbo" then
		local chassis = chassisOf(r)
		local turning = chassis and math.abs(chassis.AssemblyAngularVelocity.Y) or 1
		if (turning < 0.2 and held > 1.5 and rng:NextNumber() < 0.4) or tired then
			use(r)
		end
	elseif item.kind == "wave" then
		if held > 2 or tired then
			use(r)
		end
	end
end

-- ───────────── the race ─────────────
function PowerUps.start(track, racers, standings)
	PowerUps.stop()
	local boxes = PowerUpRules.boxes(track)
	game_ = { racers = racers, standings = standings, boxes = boxes, balloons = {}, traps = {}, waves = {}, count = 0, track = track, taken = {} }
	for _, r in ipairs(racers) do
		r.item, r.shieldUntil, r.safeUntil = nil, nil, nil
		r.patience = rng:NextNumber(5, 12)
	end
	tell({ type = "on" })
end

function PowerUps.stop()
	if not game_ then
		return
	end
	for _, r in ipairs(game_.racers) do
		if r.car and r.car.Parent then
			r.car:SetAttribute("Shield", nil)
		end
	end
	game_ = nil
	tell({ type = "off" })
end

function PowerUps.forget(r)
	if game_ and r.car and r.car.Parent then
		r.car:SetAttribute("Shield", nil)
	end
end

local function give(r)
	local order = game_.standings()
	local place = table.find(order, r) or #order
	local kind = draw((place - 1) / math.max(#order - 1, 1))
	local count = 1
	if kind == "wave" then
		if os.clock() < (game_.waveAt or 0) then
			kind = "turbo"
		else
			game_.waveAt = os.clock() + WAVE_REST
		end
	end
	if kind == "balloon3" then
		kind, count = "balloon", 3
	end
	local now = os.clock()
	r.item = { kind = kind, count = count, ready = now + READY, since = now + READY }
	r.patience = rng:NextNumber(5, 12)
	if r.player then
		itemEvent:FireClient(r.player, { type = "got", kind = kind, count = count })
	end
end
-- for tests in Studio: workspace's TT_Grant = "racer|kind|count" hands a racer a power-up
if game:GetService("RunService"):IsStudio() then
	workspace:GetAttributeChangedSignal("TT_Grant"):Connect(function()
		local name, kind, count = string.match(workspace:GetAttribute("TT_Grant") or "", "^(.-)|(%a+)|(%d+)")
		for _, r in ipairs(game_ and name and game_.racers or {}) do
			if r.name == name then
				r.item = { kind = kind, count = tonumber(count), ready = 0, since = os.clock() }
				if r.player then
					itemEvent:FireClient(r.player, { type = "got", kind = kind, count = tonumber(count) })
				end
			end
		end
	end)
end

function PowerUps.step(now)
	if not game_ or now < (game_.next or 0) then
		return
	end
	game_.next = now + 1 / 30
	local g = game_
	for _, r in ipairs(g.racers) do
		local chassis = chassisOf(r)
		if chassis and not r.finished then
			local pos = chassis.Position
			-- bubbles
			if not r.item then
				local reach = (r.car:GetAttribute("Width") or 7) / 2 + PowerUpRules.BOX + 1.2
				for i, box in ipairs(g.boxes) do
					if now > (g.taken[i] or 0) and math.abs(box.X - pos.X) < reach and math.abs(box.Z - pos.Z) < reach + 2 and math.abs(box.Y - pos.Y) < 9 then
						g.taken[i] = now + BACK
						tell({ type = "taken", box = i, car = r.car, back = BACK })
						give(r)
						break
					end
				end
			end
			if r.shieldUntil and now > r.shieldUntil then
				r.shieldUntil = nil
				r.car:SetAttribute("Shield", nil)
			end
			-- jellyfish on the road
			for k = #g.traps, 1, -1 do
				local t = g.traps[k]
				if (pos - t.at).Magnitude < PowerUpRules.TRAP + chassis.Size.X / 2 and (t.by ~= r or now - t.since > 1.2) then
					table.remove(g.traps, k)
					tell({ type = "squish", id = t.id })
					hit(r, "jelly", t.by)
					break
				end
			end
			if r.rival then
				consider(r, now)
			end
		elseif r.finished and r.shieldUntil then
			r.shieldUntil = nil -- across the line: no more need for it
			if r.car and r.car.Parent then
				r.car:SetAttribute("Shield", nil)
			end
		end
	end
	for k = #g.traps, 1, -1 do
		if now - g.traps[k].since > TRAP_LIFE then
			tell({ type = "squish", id = g.traps[k].id, quiet = true })
			table.remove(g.traps, k)
		end
	end
	-- water balloons in the air
	for k = #g.balloons, 1, -1 do
		local b = g.balloons[k]
		local t = now - b.at
		local at = b.from + b.speed * t + b.pull * t * t / 2
		local struck = nil
		for _, r in ipairs(g.racers) do
			local chassis = chassisOf(r)
			if chassis and r ~= b.by and (chassis.Position - at).Magnitude < PowerUpRules.STRIKE + chassis.Size.X / 2 then
				struck = r
			end
		end
		if struck or t >= b.seconds then
			table.remove(g.balloons, k)
			tell({ type = "landed", id = b.id })
			splash(if struck then chassisOf(struck).Position else at, b.by, struck)
		end
	end
	-- waves on the road
	for k = #g.waves, 1, -1 do
		local w = g.waves[k]
		local t = now - w.at
		if t > PowerUpRules.WAVE_LIFE then
			table.remove(g.waves, k)
		else
			local front = PowerUpRules.wavePoint(g.track, w.from + PowerUpRules.WAVE_SPEED * t)
			for _, r in ipairs(g.racers) do
				local chassis = chassisOf(r)
				if chassis and r ~= w.by and not w.done[r] then
					local to = chassis.Position - front.Position
					local ahead = to:Dot(front.LookVector)
					-- it rolls over whoever is within its reach; cars in the air are above it
					if ahead < 8 and ahead > -26 and math.abs(to:Dot(front.RightVector)) < 34 then
						w.done[r] = true
						if to.Y < 11 then
							hit(r, "wave", w.by)
						end
					end
				end
			end
		end
	end
end

Players.PlayerRemoving:Connect(function(player)
	for _, r in ipairs(game_ and game_.racers or {}) do
		if r.player == player then
			r.item = nil
		end
	end
end)

return PowerUps
