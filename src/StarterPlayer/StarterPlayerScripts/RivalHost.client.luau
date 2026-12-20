-- Turbo Tides: drives the computer racers this device has been put in charge of: the ones near its
-- player. The server hands them over as they come close (the "Host" attribute on each, together with
-- the physics of its vehicle) and takes them back when they are far away.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local TT = ReplicatedStorage:WaitForChild("TurboTides")
local RaceConfig = require(TT:WaitForChild("RaceConfig"))
local RivalPilot = require(TT:WaitForChild("RivalPilot"))
local folder = workspace:WaitForChild("Vehicles")
local me = Players.LocalPlayer.UserId
local trickEvent = TT:WaitForChild("Remotes"):WaitForChild("Trick")

local function announce(model, tag)
	trickEvent:FireServer(model, tag) -- so everybody else sees it too
end

local pilots = {} -- model -> RivalPilot
local function letGo(model)
	if pilots[model] then
		pilots[model]:destroy()
		pilots[model] = nil
	end
end
folder.ChildRemoved:Connect(letGo)

RunService.PreSimulation:Connect(function(dt)
	local busy = false
	for _, model in ipairs(folder:GetChildren()) do
		if model:GetAttribute("Host") ~= me then
			letGo(model)
		elseif pilots[model] or RivalPilot.ready(model) then
			pilots[model] = pilots[model] or RivalPilot.new(model, RaceConfig.Active.progress, false, announce)
			busy = true
		end
	end
	if busy then
		local others = RivalPilot.traffic(folder)
		for _, pilot in pairs(pilots) do
			pilot:step(dt, others)
		end
	end
end)
