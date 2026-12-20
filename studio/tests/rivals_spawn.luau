-- server: rivals on the grid for a trial; my own script drives them, so it can measure
local Rivals = require(game.ServerScriptService.RaceRivals)
local TT = game.ReplicatedStorage.TurboTides
local Builder = require(TT.VehicleBuilder)
local track = require(TT.RaceConfig).Active
for _, m in ipairs(workspace.Vehicles:GetChildren()) do if m:GetAttribute("Rival") then m:Destroy() end end
local plr = game.Players:GetPlayers()[1]
local ONLY, PACE, FLAIR = "ONLYVALUE", PACEVALUE, FLAIRVALUE
local n = 0
for i, who in ipairs(Rivals.cast(7)) do
	if ONLY == "" or ONLY:find(who.class) then
		n += 1
		local r = Rivals.spawn(who, track.grid[i] + Vector3.new(0, Builder.rideHeight(who.class) + 0.3, 0), track.progress, nil)
		r.pilot:destroy() r.pilot = nil
		r:setPace(PACE)
		if FLAIR >= 0 then r.car:SetAttribute("Flair", FLAIR) end
	end
end
return n .. " rivals on the grid"
