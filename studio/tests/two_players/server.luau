-- temporary: watches a two-player test (only when started by ExecuteMultiplayerTestAsync with "TT2P")
local STS = game:GetService("StudioTestService")
local ok, args = pcall(function() return STS:GetTestArgs() end)
if not ok or args ~= "TT2P" then return end
local Players = game:GetService("Players")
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
say.OnServerEvent:Connect(function(p, what)
	note(p.Name .. ": " .. tostring(what))
	if tostring(what):find("^ALL DONE") then task.delay(2, finish, "the plan is complete") end
end)
task.delay(400, finish, "time is up")
repeat task.wait(0.2) until #Players:GetPlayers() >= 2 or os.clock() - t0 > 60
note(#Players:GetPlayers() .. " players")
if #Players:GetPlayers() < 2 then finish("players missing") return end
local list = Players:GetPlayers()
table.sort(list, function(a, b) return a.UserId > b.UserId end)
for i, p in ipairs(list) do p:SetAttribute("TestNumber", i) end
-- what happens to the rivals: whose device has them, and whether any gets lost
local host, gone, swaps = {}, {}, 0
local nextLine = 0
while not ending do
	local line = {}
	for _, m in ipairs(workspace.Vehicles:GetChildren()) do
		if m:GetAttribute("Rival") then
			local h = m:GetAttribute("Host")
			local ch = m.PrimaryPart
			if host[m] ~= nil and host[m] ~= h then swaps += 1 end
			host[m] = h
			if not gone[m] then
				gone[m] = true
				if ch then ch.AncestryChanged:Connect(function() if not ch:IsDescendantOf(workspace) and not m:GetAttribute("Leaving") and not ending and m:GetAttribute("Host") ~= 0 and ch.Position.Y < -50 then note("LOST " .. m.Name) end end) end
			end
			if ch and not ch.Anchored then
				local owner = ch:GetNetworkOwner()
				line[#line + 1] = ("%s:%s%s"):format(m.Name:sub(1, 5), tostring(h), (owner and owner.UserId or 0) == h and "" or "(owner " .. tostring(owner) .. "!)")
			end
		end
	end
	if os.clock() > nextLine and #line > 0 then nextLine = os.clock() + 20 note("hosts " .. table.concat(line, " ") .. "  swaps so far " .. swaps) end
	task.wait(0.1)
end
