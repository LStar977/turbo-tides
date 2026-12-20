-- Turbo Tides: the minimap: the track map art with the real road drawn on it, a dot for every racer in
-- the color of their paint, and an arrow for you. The picture lines up with the world, so a dot is
-- exactly where the racer is. Down in the left corner; on touch screens, where thumbs go there, it moves
-- up to the right.
--   Minimap.start()        once, from a client script
--   Minimap.mark(name, position or nil, color)      something else to show, like a wave on its way
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local UiKit = require(script.Parent:WaitForChild("UiKit"))

local Minimap = {}

-- the map picture was drawn at 1.585 studs to a pixel, 1536 x 1024 pixels, with the world's middle at
-- its own (tools/track_design.mjs)
local STUDS, WIDE, HIGH = 1.585, 1536, 1024
local function at(position)
	return UDim2.fromScale(position.X / STUDS / WIDE + 0.5, position.Z / STUDS / HIGH + 0.5)
end
Minimap.at = at

local player = Players.LocalPlayer
local map = nil
local dots = {} -- model -> its dot
local marks = {} -- name -> dot

local function dot(parent, size, color, z)
	local d = UiKit.frame(parent, { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(size, size), BackgroundTransparency = 0, BackgroundColor3 = color, ZIndex = z or 3 })
	UiKit.round(d, UDim.new(0.5, 0))
	UiKit.edge(d, UiKit.Navy, 2.5)
	return d
end

local function build()
	local gui = UiKit.screen("TT_Minimap", 3)
	local dock = UiKit.dock(gui, "Map", Vector2.new(0, 1), UDim2.new(0, 20, 1, -20), UDim2.fromOffset(276, 184), 0.6, 1.6)
	local picture = UiKit.image(dock, "Minimap", { Name = "Picture", Size = UDim2.fromScale(1, 1), ScaleType = Enum.ScaleType.Stretch })
	UiKit.round(picture, 18)
	UiKit.edge(picture, UiKit.Turquoise, 5)
	local rim = UiKit.frame(dock, { Size = UDim2.new(1, 12, 1, 12), Position = UDim2.fromOffset(-6, -6), ZIndex = 0 })
	UiKit.round(rim, 23)
	UiKit.edge(rim, UiKit.Navy, 2)
	local top = UiKit.frame(dock, { Name = "Dots", Size = UDim2.fromScale(1, 1), ZIndex = 5 })
	local me = UiKit.image(top, "MapArrow", { Name = "Me", AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(27, 27), ZIndex = 20, Visible = false })
	local pulse = UiKit.frame(top, { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(20, 20), BackgroundTransparency = 0.5, BackgroundColor3 = UiKit.Sun, ZIndex = 1, Visible = false })
	UiKit.round(pulse, UDim.new(0.5, 0))
	map = { gui = gui, dock = dock, dots = top, me = me, pulse = pulse }
	UiKit.onInput(function()
		local touch = UiKit.input() == "touch"
		dock.AnchorPoint = if touch then Vector2.new(1, 0) else Vector2.new(0, 1)
		dock.Position = if touch then UDim2.new(1, -14, 0, 14) else UDim2.new(0, 20, 1, -20)
		dock.Size = if touch then UDim2.fromOffset(216, 144) else UDim2.fromOffset(276, 184)
	end)
	UiKit.onMenu(function()
		gui.Enabled = not UiKit.inMenu()
	end)
end

function Minimap.mark(name, position, color)
	if not map then
		return
	end
	local d = marks[name]
	if not position then
		if d then
			d:Destroy()
			marks[name] = nil
		end
		return
	end
	if not d then
		d = dot(map.dots, 15, color or UiKit.Turquoise, 2)
		d.Rotation = 45
		d:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(0.2, 0)
		marks[name] = d
	end
	d.Position = at(position)
end

local function step()
	if not map.gui.Enabled then
		return
	end
	local folder = workspace:FindFirstChild("Vehicles")
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	local mine = seat and seat.Parent
	local seen = {}
	for _, model in ipairs(folder and folder:GetChildren() or {}) do
		local chassis = model.PrimaryPart
		-- only vehicles somebody is driving
		if chassis and model ~= mine and not chassis.Anchored and not model:GetAttribute("Leaving") then
			local d = dots[model]
			if not d then
				d = dot(map.dots, 14, model:GetAttribute("PaintColor") or UiKit.White)
				dots[model] = d
			end
			seen[model] = true
			d.Position = at(chassis.Position)
		end
	end
	for model, d in pairs(dots) do
		if not seen[model] then
			d:Destroy()
			dots[model] = nil
		end
	end
	local root = (mine and mine.PrimaryPart) or (humanoid and humanoid.RootPart)
	map.me.Visible, map.pulse.Visible = root ~= nil, root ~= nil
	if root then
		local look = root.CFrame.LookVector
		map.me.Position = at(root.Position)
		map.me.Rotation = math.deg(math.atan2(look.X, -look.Z))
		local beat = (os.clock() * 0.9) % 1
		map.pulse.Position = map.me.Position
		map.pulse.Size = UDim2.fromOffset(16 + 30 * beat, 16 + 30 * beat)
		map.pulse.BackgroundTransparency = 0.35 + 0.65 * beat
	end
end

function Minimap.start()
	if map then
		return
	end
	build()
	RunService.RenderStepped:Connect(step)
end

return Minimap
