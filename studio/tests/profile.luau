-- Saving and loading a player, against a pretend data store.   node tools/playtest/profile.mjs (Play mode)
local source = __PROFILE__
local shelf, calls, fail = {}, { get = 0, update = 0 }, 0
local FakeStore = {
	GetDataStore = function()
		return {
			GetAsync = function(_, key)
				calls.get += 1
				if fail > 0 then fail -= 1 error("502: try later") end
				return shelf[key]
			end,
			UpdateAsync = function(_, key, f)
				calls.update += 1
				if fail > 0 then fail -= 1 error("502: try later") end
				local value, ids = f(shelf[key])
				shelf[key], shelf.ids = value, ids
				return value
			end,
		}
	end,
}
source = source:gsub('game:GetService%("DataStoreService"%)', "shared.TTFakeStore", 1):gsub('script%.Parent', 'game.ServerScriptService')
shared.TTFakeStore = FakeStore
local m = Instance.new("ModuleScript")
m.Name = "TT_ProfileTest"
m.Source = source
m.Parent = game.ServerScriptService
local Profile = require(m)
m:Destroy()
local player = game.Players:GetPlayers()[1]
local key = "User_" .. player.UserId
local out, bad = {}, 0
local function check(name, ok, got)
	if not ok then bad += 1 end
	out[#out + 1] = (if ok then "ok   " else "FAIL ") .. name .. (if ok then "" else ": " .. tostring(got))
end
local names = { "TT_Class", "TT_Paint", "TT_Mode", "TT_Clock", "TT_Level", "TT_Races", "TT_Wins", "TT_Best_Riptide", "TT_Loaded" }
local before = {}
for _, n in ipairs(names) do before[n] = player:GetAttribute(n) player:SetAttribute(n, nil) end
-- a returning player
shelf[key] = { version = 1, class = "Riptide", paint = "Pink", mode = "power", clock = "Night", level = 1.07, races = 12, wins = 5, best = { Riptide = 46.2 } }
fail = 1 -- and the first try fails
Profile.start()
local t0 = os.clock()
repeat task.wait(0.1) until player:GetAttribute("TT_Loaded") or os.clock() - t0 > 12
check("loads after a failed try", player:GetAttribute("TT_Loaded") == true)
check("vehicle", player:GetAttribute("TT_Class") == "Riptide", player:GetAttribute("TT_Class"))
check("paint", player:GetAttribute("TT_Paint") == "Pink", player:GetAttribute("TT_Paint"))
check("mode and time of day", player:GetAttribute("TT_Mode") == "power" and player:GetAttribute("TT_Clock") == "Night")
check("level, races, wins, best lap", player:GetAttribute("TT_Level") == 1.07 and player:GetAttribute("TT_Races") == 12 and player:GetAttribute("TT_Wins") == 5 and player:GetAttribute("TT_Best_Riptide") == 46.2)
-- nonsense from a player's device is ignored
Profile.choose(player, { class = "Hovercraft", paint = 7, mode = "boom", clock = {} })
check("nonsense is ignored", player:GetAttribute("TT_Class") == "Riptide" and player:GetAttribute("TT_Paint") == "Pink" and player:GetAttribute("TT_Mode") == "power" and player:GetAttribute("TT_Clock") == "Night")
Profile.save(player)
check("nothing changed, nothing written", calls.update == 0, calls.update)
Profile.choose(player, { class = "Swell", paint = "Black" })
check("a slower lap is no record", Profile.raced(player, "Riptide", 3, 47.9, 1.05) == false)
check("a faster lap is", Profile.raced(player, "Riptide", 1, 45.91234, 1.02) == true)
Profile.save(player)
local s = shelf[key]
check("written once", calls.update == 1, calls.update)
check("what was written", s.class == "Swell" and s.paint == "Black" and s.races == 14 and s.wins == 6 and s.level == 1.02 and s.best.Riptide == 45.912, s.class .. " " .. tostring(s.races) .. " " .. tostring(s.wins) .. " " .. tostring(s.best.Riptide))
check("marked as this player's data", shelf.ids and shelf.ids[1] == player.UserId)
local stats = player:FindFirstChild("leaderstats")
check("wins in the player list", stats and stats:FindFirstChild("Wins") ~= nil)
for _, n in ipairs(names) do player:SetAttribute(n, before[n]) end
return table.concat(out, "\n") .. "\n" .. (if bad == 0 then "ALL PASSED" else bad .. " FAILED")
