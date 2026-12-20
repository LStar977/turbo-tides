-- Turbo Tides: the screen while the game loads: the logo on the sea, in place of Roblox's own, until the title
-- screen behind it is ready (TT_MenuReady, set by MenuClient). It stands alone: nothing else has arrived yet.
local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local LOGO = "rbxassetid://123759902345652" -- UiImages.Logo
local TURQUOISE, SEA, WHITE = Color3.fromRGB(31, 200, 214), Color3.fromRGB(24, 96, 200), Color3.new(1, 1, 1)
local player = Players.LocalPlayer

local gui = Instance.new("ScreenGui")
gui.Name = "TT_Loading"
gui.DisplayOrder = 200
gui.ScreenInsets = Enum.ScreenInsets.None
gui.ResetOnSpawn = false
local back = Instance.new("Frame")
back.Size = UDim2.fromScale(1, 1)
back.BorderSizePixel = 0
back.BackgroundColor3 = WHITE
back.Parent = gui
local shade = Instance.new("UIGradient")
shade.Rotation = 90
shade.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(120, 220, 250)), ColorSequenceKeypoint.new(0.55, TURQUOISE), ColorSequenceKeypoint.new(1, SEA) })
shade.Parent = back
-- rolling waves along the bottom
local waves = {}
for row = 1, 3 do
	for k = 0, 8 do
		local w = Instance.new("Frame")
		w.AnchorPoint = Vector2.new(0.5, 0)
		w.Size = UDim2.fromScale(0.2, 0.5)
		w.BackgroundColor3 = ({ Color3.fromRGB(64, 190, 226), Color3.fromRGB(38, 150, 214), Color3.fromRGB(24, 110, 196) })[row]
		w.BorderSizePixel = 0
		w.ZIndex = row + 1
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0.5, 0)
		c.Parent = w
		w.Parent = back
		table.insert(waves, { frame = w, row = row, k = k })
	end
end
local logo = Instance.new("ImageLabel")
logo.Image = LOGO
logo.BackgroundTransparency = 1
logo.ScaleType = Enum.ScaleType.Fit
logo.AnchorPoint = Vector2.new(0.5, 0.5)
logo.Position = UDim2.fromScale(0.5, 0.42)
logo.Size = UDim2.fromScale(0.62, 0.62)
logo.ZIndex = 10
logo.Parent = back
local word = Instance.new("TextLabel")
word.BackgroundTransparency = 1
word.Font = Enum.Font.FredokaOne
word.TextColor3 = WHITE
word.TextScaled = true
word.Text = "Waxing the surfboards..."
word.AnchorPoint = Vector2.new(0.5, 0.5)
word.Position = UDim2.fromScale(0.5, 0.86)
word.Size = UDim2.fromScale(0.6, 0.05)
word.ZIndex = 10
word.Parent = back
gui.Parent = player:WaitForChild("PlayerGui")
task.spawn(function()
	ContentProvider:PreloadAsync({ logo })
end)
ReplicatedFirst:RemoveDefaultLoadingScreen()

local t0 = os.clock()
local conn = RunService.RenderStepped:Connect(function()
	local t = os.clock() - t0
	logo.Rotation = 1.6 * math.sin(t * 1.4)
	for _, w in ipairs(waves) do
		local x = (w.k / 7.5 + t * 0.03 * (if w.row % 2 == 0 then -1 else 1)) % 1.2 - 0.1
		w.frame.Position = UDim2.fromScale(x, 0.7 + 0.075 * w.row + 0.012 * math.sin(t * 2 + w.k * 1.3 + w.row))
	end
end)
task.spawn(function()
	local LINES = { "Waxing the surfboards...", "Filling up water balloons...", "Waking up the gulls...", "Warming up the engines...", "Feeding the jellyfish..." }
	local n = 1
	while gui.Parent do
		task.wait(1.6)
		n = n % #LINES + 1
		word.Text = LINES[n]
	end
end)

if not game:IsLoaded() then
	game.Loaded:Wait()
end
while not player:GetAttribute("TT_MenuReady") and os.clock() - t0 < 25 do
	task.wait(0.1)
end
task.wait(math.max(0, 1.2 - (os.clock() - t0)))
TweenService:Create(word, TweenInfo.new(0.2), { TextTransparency = 1 }):Play()
local up = TweenService:Create(back, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = UDim2.fromScale(0, -1.15) })
up:Play()
up.Completed:Wait()
conn:Disconnect()
gui:Destroy()
