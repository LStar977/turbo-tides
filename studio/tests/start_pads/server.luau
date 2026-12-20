-- temporary: watches a test of the start pads with several simulated players (only when started by
-- ExecuteMultiplayerTestAsync with "TTPADS <laps>"). It checks that everyone who was in goes to the same race,
-- in the right vehicle, and writes down everything that happens.
local STS = game:GetService("StudioTestService")
local ok, args = pcall(function() return STS:GetTestArgs() end)
local laps = ok and type(args) == "string" and tonumber(args:match("^TTPADS (%d+)"))
if not laps then return end
local Players, HttpService = game:GetService("Players"), game:GetService("HttpService")
local RaceConfig = require(game.ReplicatedStorage.TurboTides.RaceConfig)
RaceConfig.Active.laps = laps -- (the race service reads it when a race starts)
local log, t0 = {}, os.clock()
local function note(s) log[#log + 1] = ("%6.1f  %s"):format(os.clock() - t0, s) end
game:GetService("LogService").MessageOut:Connect(function(m, kind)
	if (kind == Enum.MessageType.MessageError or kind == Enum.MessageType.MessageWarning) and not m:find("asset content representation") and not m:find("StudioAccessToApis") then note("SERVER " .. tostring(kind.Name) .. ": " .. m) end
end)
local say = Instance.new("RemoteEvent")
say.Name = "TT_Test"
say.Parent = game.ReplicatedStorage
local ending = false
local function finish(why)
	if ending then return end
	ending = true
	note("end: " .. why)
	STS:EndTest(table.concat(log, "\n"))
end
local want = tonumber(args:match("(%d+)$")) or 4
local function carsNow()
	local out = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local h = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
		local car = h and h.SeatPart and h.SeatPart.Parent
		out[#out + 1] = p.Name .. "=" .. (car and ("%s %s%s at %d,%d"):format(car:GetAttribute("Class"), tostring(car:GetAttribute("Paint")), car:GetAttribute("TT_Hold") and " held" or "", car.PrimaryPart.Position.X, car.PrimaryPart.Position.Z) or "on foot")
	end
	return table.concat(out, ", ")
end
say.OnServerEvent:Connect(function(p, what)
	what = tostring(what)
	if what == "KICK ME" then note(p.Name .. " leaves the game") p:Kick("test") return end
	note(p.Name .. ": " .. what)
	if what:find("^CARS") then note("   cars: " .. carsNow()) end
	if what:find("^ALL DONE") then task.delay(2, finish, "the plan is complete") end
end)
task.delay(420 + 330 * laps, finish, "time is up")
repeat task.wait(0.2) until #Players:GetPlayers() >= want or os.clock() - t0 > 180
note(#Players:GetPlayers() .. " players, " .. laps .. " laps")
local list = Players:GetPlayers()
table.sort(list, function(a, b) return a.UserId > b.UserId end)
for i, p in ipairs(list) do p:SetAttribute("TestNumber", i) p:SetAttribute("TestCount", #list) end
-- the list of who is in, as it changes
local before = ""
workspace:GetAttributeChangedSignal("TT_Next"):Connect(function()
	local s = HttpService:JSONDecode(workspace:GetAttribute("TT_Next"))
	local names = {}
	for i, id in ipairs(s.ids) do local p = Players:GetPlayerByUserId(id) names[i] = p and tostring(p:GetAttribute("TestNumber")) or tostring(id) end
	local line = ("%d/%d [%s] %s %s%s%s"):format(math.min(#s.ids, s.places), s.places, table.concat(names, " "), tostring(s.mode), s.ends and ("starts in %.1f"):format(s.ends - workspace:GetServerTimeNow()) or "no countdown", s.quick and " (" .. s.quick .. ")" or "", s.race and ("; race on, lap %s, over in %s"):format(tostring(s.race.lap), s.race.over and ("%d"):format(s.race.over - workspace:GetServerTimeNow()) or "?") or "")
	if line ~= before then before = line note("NEXT " .. line) end
end)
