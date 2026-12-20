-- Turbo Tides: puts the vehicles in the paddock, lets drivers out, and passes on what one driver does for
-- everyone else to hear and see: the horn, and tricks in the air. Garage does the rest. It also keeps a copy
-- of every vehicle where players' devices can show it in the garage menu.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TT = ReplicatedStorage:WaitForChild("TurboTides")
local remotes = TT:FindFirstChild("Remotes") or Instance.new("Folder")
remotes.Name = "Remotes"
remotes.Parent = TT
local function remote(name)
	local r = remotes:FindFirstChild(name) or Instance.new("RemoteEvent")
	r.Name = name
	r.Parent = remotes
	return r
end
local exitEvent, hornEvent, trickEvent = remote("ExitVehicle"), remote("Horn"), remote("Trick")

local Builder = require(TT:WaitForChild("VehicleBuilder"))
local Stats = require(TT:WaitForChild("VehicleStats"))
local Tricks = require(TT:WaitForChild("Tricks"))
local Garage = require(script.Parent:WaitForChild("Garage"))
local Profile = require(script.Parent:WaitForChild("Profile"))

Profile.start()
Garage.park7()

-- for the garage menu: one of each, standing at the world's origin, with nothing in it but what you see
local show = Instance.new("Folder")
show.Name = "ShowVehicles"
for _, class in ipairs(Stats.Order) do
	local model = Builder.build(class, "Signature", CFrame.new())
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("ProximityPrompt") or d:IsA("VehicleSeat") then
			d:Destroy()
		end
	end
	model.Parent = show
end
show.Parent = TT

exitEvent.OnServerEvent:Connect(function(player)
	local car = Garage.carOf(player)
	if not car then
		return
	end
	local seat = car.DriverSeat
	Garage.stand(player)
	-- step out on the driver's side
	if player.Character and seat.Parent then
		player.Character:PivotTo(seat.CFrame * CFrame.new(-((car:GetAttribute("Width") or 7) / 2 + 2.6), 3, 0))
	end
end)

-- a driver honked: let everyone else hear it (no more than three times a second)
local lastHonk = {}
hornEvent.OnServerEvent:Connect(function(player)
	local car = Garage.carOf(player)
	if not car or os.clock() - (lastHonk[player] or 0) < 0.3 then
		return
	end
	lastHonk[player] = os.clock()
	for _, other in ipairs(Players:GetPlayers()) do
		if other ~= player then
			hornEvent:FireClient(other, car)
		end
	end
end)
Players.PlayerRemoving:Connect(function(player)
	lastHonk[player] = nil
end)

-- a trick, by a driver or by a computer racer on their device: every device shows it (VehicleView)
trickEvent.OnServerEvent:Connect(function(player, model, tag)
	if typeof(model) ~= "Instance" or model.Parent ~= Garage.folder or type(tag) ~= "string" or #tag > 24 then
		return
	end
	local move = Tricks.Moves[string.match(tag, "^(%a+):%d+$") or ""]
	if move and not move.slows and (model == Garage.carOf(player) or model:GetAttribute("Host") == player.UserId) then
		model:SetAttribute("Trick", tag)
	end
end)
