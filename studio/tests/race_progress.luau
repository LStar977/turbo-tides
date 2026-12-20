-- Tests for RaceProgress: imaginary racers drive the real track's path. Run by tools/test.mjs, which
-- puts the module sources in place of the two markers. Returns a report.
local folder = Instance.new("Folder")
folder.Name = "TT_Test"
local function module(name, source)
	local m = Instance.new("ModuleScript")
	m.Name = name
	m.Source = source
	m.Parent = folder
	return m
end
game:GetService("ReplicatedStorage").TurboTides.CoralCoast:Clone().Parent = folder
module("RaceConfig", __RACECONFIG__)
module("RaceProgress", __RACEPROGRESS__)
folder.Parent = game:GetService("ServerStorage")
local Config = require(folder.RaceConfig).Active.progress
local RaceProgress = require(folder.RaceProgress)
local C = require(folder.CoralCoast)
local N = #C.Road
local function road(i, side)
	i = (i - 1) % N + 1
	local p, q = C.Road[i], C.Road[i % N + 1]
	local d = Vector3.new(q[1] - p[1], 0, q[3] - p[3]).Unit
	return Vector3.new(p[1], p[2], p[3]) + Vector3.new(-d.Z, 0, d.X) * (side or 0)
end
local function sand(k)
	k = math.clamp(k, 1, #C.Sand)
	return Vector3.new(C.Sand[k][1], C.Sand[k][2], C.Sand[k][3])
end

-- a drive is a list of places; the racer goes straight from one to the next
local function drive(p, places, speed, rate, t)
	local events = { cut = false, away = false }
	local pos = places[1]
	local step = speed / rate
	local left = step -- studs to go before the next update
	for i = 2, #places do
		while (places[i] - pos).Magnitude >= left do
			pos += (places[i] - pos).Unit * left
			left = step
			t += 1 / rate
			p:update(pos, t)
			events.cut = events.cut or p.cutSince ~= nil
			events.away = events.away or p.awaySince ~= nil
		end
		left -= (places[i] - pos).Magnitude
		pos = places[i]
	end
	p:update(pos, t)
	return events, t
end
local function along(from, to, side)
	local out = {}
	for i = from, to, if to >= from then 2 else -2 do
		out[#out + 1] = road(i, if type(side) == "function" then side(i) else side)
	end
	return out
end
local function join(...)
	local out = {}
	for _, l in ipairs({ ... }) do
		table.move(l, 1, #l, #out + 1, out)
	end
	return out
end
local function shortcut(from, to)
	local out = {}
	for k = from, to, 2 do
		out[#out + 1] = sand(k)
	end
	return out
end

local report, failed = {}, 0
local function check(name, ok, detail)
	if not ok then
		failed += 1
	end
	report[#report + 1] = (if ok then "ok    " else "FAIL  ") .. name .. (if detail then "  (" .. detail .. ")" else "")
end
local function laps(p)
	return math.floor(p.at / p.lap)
end
local function fresh()
	return RaceProgress.new(Config)
end

do
	local p = fresh()
	local e = drive(p, along(1070, 1070 + N * 3 + 14), 165, 60, 0)
	check("three clean laps on the road", laps(p) == 3 and not e.cut and not e.away, ("%d laps"):format(laps(p)))
end
do
	local p = fresh()
	local e = drive(p, along(1070, 1070 + N + 14), 180, 7, 0)
	check("a laggy player, seen only 7 times a second", laps(p) == 1 and not e.cut, ("%d laps"):format(laps(p)))
end
do
	local bad = {}
	for _, side in ipairs({ -100, -60, 60, 100 }) do
		for from = 20, N - 60, 70 do
			local p = fresh()
			local e = drive(p, join(along(1070, 1080 + from), along(1080 + from + 4, 1080 + from + 50, side), along(1080 + from + 54, 1070 + N + 14)), 150, 30, 0)
			if laps(p) ~= 1 or e.cut then
				bad[#bad + 1] = from .. "/" .. side
			end
		end
	end
	check("running 60 to 100 studs wide, anywhere on the lap", #bad == 0, if #bad > 0 then table.concat(bad, " ") else "60 places tried")
end
do
	local p = fresh()
	local e = drive(p, join(along(1070, 1080 + 560), { road(600, 210), road(640, 200) }, along(1080 + 664, 1070 + N + 14)), 150, 30, 0)
	check("a long way off, back within 900 studs", laps(p) == 1 and e.away and not e.cut)
end
do
	local p = fresh()
	local e, t = drive(p, join(along(1070, 1080 + 90), { sand(130) }, shortcut(130, 383), along(1080 + 856, 1080 + 900)), 150, 30, 0)
	local held = p.at
	check("cutting from the start straight to the shortcut doesn't count", laps(p) == 0 and e.cut and held < 120, ("stuck at %d of 1080"):format(held))
	-- put back where they left off, they can finish the lap
	local spot = p:spot()
	check("...and the place they are put back is where they left", (spot.Position - road(91)).Magnitude < 60, ("%.0f studs away"):format((spot.Position - road(91)).Magnitude))
	p.cutSince = nil
	local e2 = drive(p, join({ spot.Position }, along(1080 + 92, 1070 + N + 14)), 150, 30, t)
	check("...and from there the lap can be finished", laps(p) == 1 and not e2.cut)
end
do
	local p = fresh()
	local e = drive(p, join(along(1070, 1080 + 500), { road(950) }, along(1080 + 951, 1070 + N + 14)), 150, 30, 0)
	check("cutting the whole infield (ridge to the last curve) doesn't count", laps(p) == 0 and e.cut, ("stuck at %d of 1080"):format(p.at))
end
do
	local p = fresh()
	local e = drive(p, join(along(1070, 1080 + C.SandLeaves), shortcut(2, 230), along(1080 + 730, 1070 + N + 14)), 110, 30, 0)
	check("leaving the shortcut early, toward the town", laps(p) == 1 and not e.cut)
end
do
	local p = fresh()
	local e = drive(p, join(along(1070, 1080 + C.SandLeaves), shortcut(2, 383), along(1080 + C.SandJoins + 1, 1070 + N + 14)), 110, 30, 0)
	check("the sand shortcut", laps(p) == 1 and not e.cut, ("%d laps"):format(laps(p)))
end
do
	local p = fresh()
	local e = drive(p, join(along(1070, 1080 + 520), { sand(200) }, shortcut(201, 383), along(1080 + C.SandJoins + 1, 1070 + N + 14)), 110, 30, 0)
	check("joining the shortcut partway, from the ridge", laps(p) == 1 and not e.cut)
end
do
	local p = fresh()
	drive(p, join(along(1070, 1080 + N - 40), along(1080 + N - 36, 1080 + N + 30, 80)), 150, 30, 0)
	local before = laps(p)
	drive(p, along(1080 + N + 32, 1080 + N + 60), 150, 30, 60)
	check("passing the finish 80 studs wide counts once back on the road", before == 0 and laps(p) == 1)
end
do
	local p = fresh()
	drive(p, join(along(1070, 1080 + N - 30), { road(1080, -145), road(60, -145) }, along(1080 + N + 90, 1080 + N + 120)), 150, 30, 0)
	check("going round behind the grandstand and back still counts", laps(p) == 1)
end
do
	local p = fresh()
	local e = drive(p, along(1078, 400), 120, 30, 0)
	check("driving the wrong way gets nowhere", p.at <= 1, ("at %.0f"):format(p.at))
end
do
	-- tiny cuts on every bend must not add up to much: straight lines between points 40 apart
	local p, places = fresh(), { road(1070) }
	for i = 1080, 1080 + N, 40 do
		places[#places + 1] = road(i)
	end
	places[#places + 1] = road(14)
	local e = drive(p, places, 150, 30, 0)
	check("straightening every bend a little is fine", laps(p) == 1 and not e.cut)
end

-- the old way, for comparison: twelve gates in order, 94 studs wide
do
	local W = C.RoadWidth
	local function from(name) for _, s in ipairs(C.Sections) do if s.name == name then return s.from end end end
	local ids = { from("pier") + 45, from("headland") + 6, from("lighthouse") + 5, from("lighthouse") + 78, from("ridge") + 45, from("ridge") + 130, from("town") - 2, from("town") + 64, from("dune") + 4, C.SandJoins + 4, from("last") + 24, 2 }
	local gates = {}
	for k, i in ipairs(ids) do
		local a, b = road(i), road(i + 1)
		gates[k] = { cf = CFrame.lookAt(a, Vector3.new(b.X, a.Y, b.Z)), half = Vector3.new(W + 44, 34, 14) / 2 }
	end
	local function old(places)
		local nxt, done, pos, step = 1, 0, places[1], 150 / 30
		for i = 2, #places do
			while (places[i] - pos).Magnitude > step do
				pos += (places[i] - pos).Unit * step
				local l = gates[nxt].cf:PointToObjectSpace(pos)
				if math.abs(l.X) <= gates[nxt].half.X and math.abs(l.Y) <= gates[nxt].half.Y and math.abs(l.Z) <= gates[nxt].half.Z then
					if nxt == 12 then nxt = 1 done += 1 else nxt += 1 end
				end
			end
			pos = places[i]
		end
		return done
	end
	local clean = old(along(1070, 1080 + N * 3 + 14))
	local wide = old(join(along(1070, 1080 + 530), along(1080 + 534, 1080 + 560, 60), along(1080 + 564, 1080 + N * 3 + 14)))
	report[#report + 1] = ("old code: %d laps when driving cleanly, %d when running 60 studs wide once"):format(clean, wide)
end
folder:Destroy()
table.insert(report, 1, if failed == 0 then "ALL PASSED" else failed .. " FAILED")
return table.concat(report, "\n")
