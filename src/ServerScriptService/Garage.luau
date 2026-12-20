-- Turbo Tides: looks after vehicles that players drive: who may get in, handing the physics to the driver,
-- parking what they leave behind, and bringing a player the vehicle they picked in the garage menu.
--   Garage.park7()                       the seven that stand in the paddock
--   Garage.bring(player, class, paint)   their own one, with them in the driver's seat (waits; true if it worked)
--   Garage.bring(player, class, paint, at, ready)   the same, at a given spot (where its centre goes);
--                                        ready(model) runs before anybody sits in it
--   Garage.isBringing(player)            one is on its way to them
--   Garage.carOf(player)                 the vehicle a player is driving, or nil
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TT = ReplicatedStorage:WaitForChild("TurboTides")
local Builder = require(TT:WaitForChild("VehicleBuilder"))
local Stats = require(TT:WaitForChild("VehicleStats"))
local RaceConfig = require(TT:WaitForChild("RaceConfig"))

local Garage = {}

local folder = workspace:FindFirstChild("Vehicles") or Instance.new("Folder")
folder.Name = "Vehicles"
folder.Parent = workspace
Garage.folder = folder

local own = {} -- Player -> the vehicle they brought from the garage

-- People on foot don't bump into vehicles, or into each other: nobody gets run over, or shoved off a start pad
for _, name in ipairs({ "TT_Vehicles", "TT_People" }) do
	if not PhysicsService:IsCollisionGroupRegistered(name) then
		PhysicsService:RegisterCollisionGroup(name)
	end
end
PhysicsService:CollisionGroupSetCollidable("TT_People", "TT_Vehicles", false)
PhysicsService:CollisionGroupSetCollidable("TT_People", "TT_People", false)
local function person(character)
	local function soft(p)
		if p:IsA("BasePart") then
			p.CollisionGroup = "TT_People"
		end
	end
	character.DescendantAdded:Connect(soft)
	for _, p in ipairs(character:GetDescendants()) do
		soft(p)
	end
end
local function arrive(player)
	player.CharacterAdded:Connect(person)
	if player.Character then
		person(player.Character)
	end
end
Players.PlayerAdded:Connect(arrive)
for _, player in ipairs(Players:GetPlayers()) do
	arrive(player)
end

local function ground()
	local p = RaycastParams.new()
	p.FilterType = Enum.RaycastFilterType.Exclude
	p.FilterDescendantsInstances = { folder }
	p.IgnoreWater = true
	p.CollisionGroup = "TT_Vehicles" -- (not somebody's head)
	return p
end

local function still(chassis)
	chassis.Anchored = true
	-- an anchored part remembers its speed and would shoot off with it when the next driver gets in
	chassis.AssemblyLinearVelocity = Vector3.zero
	chassis.AssemblyAngularVelocity = Vector3.zero
end

-- stand it back on its wheels where it stopped, facing the same way, and hold it there
local function park(model)
	local chassis = model.PrimaryPart
	if not chassis or not chassis.Parent then
		return
	end
	local look = chassis.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 0.1 then
		flat = Vector3.new(0, 0, -1)
	end
	local pos = chassis.Position
	local hit = workspace:Raycast(pos + Vector3.new(0, 4, 0), Vector3.new(0, -40, 0), ground())
	local y = hit and hit.Position.Y + Builder.rideHeight(model:GetAttribute("Class")) or pos.Y
	still(chassis)
	model:PivotTo(CFrame.lookAt(Vector3.new(pos.X, y, pos.Z), Vector3.new(pos.X, y, pos.Z) + flat.Unit))
end

-- a seated driver adds no weight, so a vehicle handles the same for everyone; inside a closed cab
-- they are hidden, so nobody's head pokes through the roof. Returns a function that undoes both.
-- (On an open vehicle they take up a riding pose: each device does that, in VehicleView.)
local function boardDriver(humanoid, hidden)
	local undo = {}
	for _, p in ipairs(humanoid.Parent:GetDescendants()) do
		if p:IsA("BasePart") then
			undo[p] = { Massless = p.Massless, Transparency = p.Transparency }
			p.Massless = true
			if hidden then
				p.Transparency = 1
			end
		elseif hidden and p:IsA("Decal") then
			undo[p] = { Transparency = p.Transparency }
			p.Transparency = 1
		end
	end
	return function()
		for p, props in pairs(undo) do
			if p.Parent then
				for k, v in pairs(props) do
					p[k] = v
				end
			end
		end
	end
end

local RETURN_AFTER = 15 -- seconds an empty vehicle may stand away from its parking spot
local REMOVE_AFTER = 40 -- and one that a player brought along, before it is put away

local PAINTS = { "Signature" }
for _, name in ipairs(Stats.PaintOrder) do
	table.insert(PAINTS, name)
end

-- home: its parking spot; owner: the player who brought it (nil: anybody may drive it)
local function setup(model, home, owner)
	local chassis = model.PrimaryPart
	local seat = model:FindFirstChild("DriverSeat")
	local drive, color = chassis:FindFirstChild("DrivePrompt"), chassis:FindFirstChild("ColorPrompt")
	local s = Stats[model:GetAttribute("Class")]
	drive.Triggered:Connect(function(player)
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if owner and player ~= owner then
			return
		end
		if humanoid and humanoid.Health > 0 and not seat.Occupant and not humanoid.SeatPart then
			-- step into the seat first, so sitting pulls the driver to the car and not the car to the driver
			player.Character:PivotTo(seat.CFrame * CFrame.new(0, 2.5, 0))
			seat:Sit(humanoid)
		end
	end)
	if owner then
		color:Destroy()
		color = nil
	else
		color.Triggered:Connect(function()
			if not seat.Occupant then
				local i = table.find(PAINTS, model:GetAttribute("Paint")) or 1
				Builder.paint(model, PAINTS[i % #PAINTS + 1])
				color.ObjectText = if model:GetAttribute("Paint") == "Signature" then s.paint.name else model:GetAttribute("Paint")
			end
		end)
		color.ObjectText = s.paint.name
	end
	local restore = nil
	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		local humanoid = seat.Occupant
		if restore then
			restore()
			restore = nil
		end
		if humanoid then
			drive.Enabled = false
			if color then
				color.Enabled = false
			end
			restore = boardDriver(humanoid, s.driver == "hidden")
			chassis.AssemblyLinearVelocity = Vector3.zero
			chassis.AssemblyAngularVelocity = Vector3.zero
			chassis.Anchored = false
			local player = Players:GetPlayerFromCharacter(humanoid.Parent)
			if player then
				chassis:SetNetworkOwner(player)
			end
		elseif model.Parent then
			drive.Enabled = true
			if color then
				color.Enabled = true
			end
			park(model)
		end
	end)
	-- an empty vehicle goes back to its parking spot: at once if it fell off the world, otherwise
	-- after a while, so nobody's abandoned car blocks the track (a driven one is put back on the
	-- road by its driver's DriveController). One a player brought is put away instead.
	task.spawn(function()
		local empty = 0
		while model.Parent do
			local away = owner ~= nil or (chassis.Position - home.Position).Magnitude > 12
			empty = if seat.Occupant or not away then 0 else empty + 1
			local fell = chassis.Position.Y < -60 and not seat.Occupant
			if owner and (empty > REMOVE_AFTER or fell or not owner.Parent) then
				if own[owner] == model then
					own[owner] = nil
				end
				model:Destroy()
			elseif not owner and (empty > RETURN_AFTER or fell) then
				empty = 0
				still(chassis)
				model:PivotTo(home)
			end
			task.wait(1)
		end
	end)
end

local function standing(class, spot)
	local hit = workspace:Raycast(Vector3.new(spot.X, spot.Y + 60, spot.Z), Vector3.new(0, -160, 0), ground())
	local y = (hit and hit.Position.Y or spot.Y) + Builder.rideHeight(class)
	return spot.Rotation + Vector3.new(spot.X, y, spot.Z)
end

-- one of each, side by side in the paddock, facing the RACE pad
function Garage.park7()
	for i, class in ipairs(Stats.Order) do
		local home = standing(class, RaceConfig.Active.parking[i])
		local model = Builder.build(class, "Signature", home)
		model.Parent = folder
		setup(model, home)
	end
	print(("Turbo Tides: %d vehicles ready"):format(#Stats.Order))
end

function Garage.humanoid(player)
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	return if humanoid and humanoid.Health > 0 and humanoid.RootPart then humanoid else nil
end

function Garage.carOf(player)
	local humanoid = Garage.humanoid(player)
	local seat = humanoid and humanoid.SeatPart
	if seat and seat.Name == "DriverSeat" and seat.Parent and seat.Parent.PrimaryPart then
		return seat.Parent
	end
	return nil
end

-- out of whatever they sit in; waits until they are
function Garage.stand(player)
	local humanoid = Garage.humanoid(player)
	local seat = humanoid and humanoid.SeatPart
	if not seat then
		return
	end
	local weld = seat:FindFirstChild("SeatWeld")
	if weld then
		weld:Destroy()
	end
	humanoid.Sit = false
	local t0 = os.clock()
	while humanoid.SeatPart and os.clock() - t0 < 1.5 do
		task.wait()
	end
end

local function freeSlot()
	for _, slot in ipairs(RaceConfig.Active.slots) do
		local free = true
		for _, model in ipairs(folder:GetChildren()) do
			local chassis = model.PrimaryPart
			if chassis and Vector2.new(chassis.Position.X - slot.X, chassis.Position.Z - slot.Z).Magnitude < 11 then
				free = false
			end
		end
		if free then
			return slot
		end
	end
	return RaceConfig.Active.slots[math.random(#RaceConfig.Active.slots)]
end

local busy = {} -- Player -> true while a vehicle is on its way
function Garage.bring(player, class, paint, at, ready)
	if busy[player] then
		return false
	end
	busy[player] = true
	local ok = false
	local t0 = os.clock()
	while not Garage.humanoid(player) and player.Parent and os.clock() - t0 < 8 do
		task.wait(0.1)
	end
	local humanoid = Garage.humanoid(player)
	if humanoid then
		Garage.stand(player)
		if own[player] then
			own[player]:Destroy()
			own[player] = nil
		end
		local model = Builder.build(class, paint, at or standing(class, freeSlot()))
		model:SetAttribute("Owner", player.UserId)
		own[player] = model
		if ready then
			ready(model)
		end
		model.Parent = folder
		setup(model, model.PrimaryPart.CFrame, player)
		local seat = model:FindFirstChild("DriverSeat")
		for _ = 1, 12 do
			humanoid = Garage.humanoid(player)
			if not humanoid or not seat.Parent then
				break
			end
			if not seat.Occupant then
				player.Character:PivotTo(seat.CFrame * CFrame.new(0, 2.5, 0))
				seat:Sit(humanoid)
			end
			task.wait(0.15)
			if seat.Occupant == humanoid then
				ok = true
				break
			end
		end
	end
	busy[player] = nil
	return ok
end

function Garage.isBringing(player)
	return busy[player] == true
end

-- out of their vehicle and back at the start, with the one they brought put away: they opened the garage menu
function Garage.putAway(player)
	Garage.stand(player)
	if own[player] then
		own[player]:Destroy()
		own[player] = nil
	end
	if Garage.humanoid(player) then
		local spots = RaceConfig.Active.spawns
		local spot = spots[((table.find(Players:GetPlayers(), player) or 1) - 1) % #spots + 1]
		local hit = workspace:Raycast(spot.Position + Vector3.new(0, 60, 0), Vector3.new(0, -160, 0), ground())
		player.Character:PivotTo(spot + Vector3.new(0, (hit and hit.Position.Y or spot.Y) - spot.Y + 3.6, 0))
	end
end

Players.PlayerRemoving:Connect(function(player)
	if own[player] then
		own[player]:Destroy()
		own[player] = nil
	end
	busy[player] = nil
end)

return Garage
