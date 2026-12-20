-- temporary: more players than places (only when started by ExecuteMultiplayerTestAsync with "TTFULL <places>"):
-- with that many places on the list, one player has to wait for the next race, and then gets into it.
local STS = game:GetService("StudioTestService")
local ok, args = pcall(function() return STS:GetTestArgs() end)
local places = ok and type(args) == "string" and tonumber(args:match("^TTFULL (%d+)"))
if not places then return end
local want = tonumber(args:match("(%d+)$"))
local Players, HttpService = game:GetService("Players"), game:GetService("HttpService")
local RaceConfig = require(game.ReplicatedStorage.TurboTides.RaceConfig)
RaceConfig.Active.laps, RaceConfig.Start.places = 1, places
local log, t0 = {}, os.clock()
local function note(s) log[#log + 1] = ("%6.1f  %s"):format(os.clock() - t0, s) end
game:GetService("LogService").MessageOut:Connect(function(m, kind)
	if (kind == Enum.MessageType.MessageError or kind == Enum.MessageType.MessageWarning) and not m:find("asset content representation") and not m:find("StudioAccessToApis") then note("SERVER " .. tostring(kind.Name) .. ": " .. m) end
end)
local say = Instance.new("RemoteEvent") say.Name = "TT_Test" say.Parent = game.ReplicatedStorage
local ending = false
local function finish(why) if ending then return end ending = true note("end: " .. why) STS:EndTest(table.concat(log, "\n")) end
say.OnServerEvent:Connect(function(p, what)
	note(p.Name .. ": " .. tostring(what))
	if tostring(what):find("^ALL DONE") then task.delay(2, finish, "the plan is complete") end
end)
task.delay(480, finish, "time is up")
repeat task.wait(0.2) until #Players:GetPlayers() >= want or os.clock() - t0 > 75
places = math.clamp(places, 1, math.max(1, #Players:GetPlayers() - 1)) -- (one too many, however many turned up)
RaceConfig.Start.places = places
note(#Players:GetPlayers() .. " players, " .. places .. " places")
local list = Players:GetPlayers()
table.sort(list, function(a, b) return a.UserId > b.UserId end)
for i, p in ipairs(list) do p:SetAttribute("TestNumber", i) end
local before = ""
workspace:GetAttributeChangedSignal("TT_Next"):Connect(function()
	local s = HttpService:JSONDecode(workspace:GetAttribute("TT_Next"))
	local names = {}
	for i, id in ipairs(s.ids) do local p = Players:GetPlayerByUserId(id) names[i] = p and tostring(p:GetAttribute("TestNumber")) or tostring(id) end
	local line = ("%d/%d [%s] +%d %s%s%s"):format(math.min(#s.ids, s.places), s.places, table.concat(names, " "), math.max(0, #s.ids - s.places), s.ends and ("starts in %.1f"):format(s.ends - workspace:GetServerTimeNow()) or "no countdown", s.quick and " (" .. s.quick .. ")" or "", s.race and "; race on" or "")
	if line ~= before then before = line note("NEXT " .. line) end
end)
