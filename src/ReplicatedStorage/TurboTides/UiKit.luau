-- Turbo Tides: the look of every menu and everything on the screen while racing: the palette, the font,
-- and ready-made pieces (text with an outline, glossy buttons, panels, round chips) built from the
-- Astra UI kit. Runs on each player's device.
--   local gui = UiKit.screen("TT_Garage", 10)
--   local corner = UiKit.dock(gui, "Corner", Vector2.new(1, 1), UDim2.new(1, -20, 1, -20), UDim2.fromOffset(200, 200))
--   UiKit.text(corner, { text = "Hello", size = 30 })
-- A dock grows and shrinks with the window; inside it, sizes are in points of a 1180 x 700 screen.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Images = require(script.Parent:WaitForChild("UiImages"))
local Mixer = require(script.Parent:WaitForChild("Mixer"))
local SoundBank = require(script.Parent:WaitForChild("SoundBank"))

local UiKit = {
	Navy = Color3.fromRGB(16, 44, 88),
	Deep = Color3.fromRGB(10, 28, 60),
	Sea = Color3.fromRGB(31, 111, 209),
	Turquoise = Color3.fromRGB(31, 200, 214),
	Sun = Color3.fromRGB(255, 210, 63),
	Coral = Color3.fromRGB(255, 107, 91),
	Palm = Color3.fromRGB(43, 182, 115),
	Sand = Color3.fromRGB(244, 217, 166),
	White = Color3.new(1, 1, 1),
	Silver = Color3.fromRGB(214, 222, 234),
	Bronze = Color3.fromRGB(240, 160, 96),
	Font = Enum.Font.FredokaOne,
	Images = Images,
}

-- ───────────── size: everything follows the window ─────────────
local scales = {} -- UIScale -> { least, most }
local function fit()
	local camera = workspace.CurrentCamera
	local v = if camera then camera.ViewportSize else Vector2.new(1180, 700)
	return math.min(v.X / 1180, v.Y / 700)
end
UiKit.fit = fit
local function refit()
	local f = fit()
	for s, range in pairs(scales) do
		s.Scale = math.clamp(f, range[1], range[2])
	end
end
local watching = false
local function watch()
	if watching then
		return
	end
	watching = true
	local camera = workspace.CurrentCamera
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(refit)
end

-- make a frame follow the window's size; least and most keep it readable on phones and huge screens
function UiKit.scaled(frame, least, most)
	watch()
	local s = Instance.new("UIScale")
	s.Name = "Fit"
	scales[s] = { least or 0.62, most or 1.8 }
	s.Scale = math.clamp(fit(), scales[s][1], scales[s][2])
	s.Destroying:Connect(function()
		scales[s] = nil
	end)
	s.Parent = frame
	return s
end

function UiKit.screen(name, order)
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.DisplayOrder = order or 1
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return gui
end

function UiKit.frame(parent, props)
	local f = Instance.new("Frame")
	f.BackgroundTransparency = 1
	f.BorderSizePixel = 0
	for k, v in pairs(props or {}) do
		f[k] = v
	end
	f.Parent = parent
	return f
end

-- a clear frame in one part of the screen, for pieces that belong together
function UiKit.dock(gui, name, anchor, position, size, least, most)
	local f = UiKit.frame(gui, { Name = name, AnchorPoint = anchor, Position = position, Size = size })
	UiKit.scaled(f, least, most)
	return f
end

-- how far the Roblox buttons reach down the top left corner, in pixels
function UiKit.topbar()
	local inset = GuiService.TopbarInset
	return if inset.Height > 0 then inset.Max.Y else 0
end

function UiKit.round(f, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = if typeof(radius) == "UDim" then radius else UDim.new(0, radius or 12)
	c.Parent = f
	return c
end

function UiKit.edge(f, color, thickness, position)
	local s = Instance.new("UIStroke")
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Color = color or UiKit.Navy
	s.Thickness = thickness or 3
	if position then
		s.BorderStrokePosition = position
	end
	s.Parent = f
	return s
end

-- ───────────── words ─────────────
-- props: text, size (points), color, outline (share of the letter height; 0 = none), outlineColor,
-- and any TextLabel property. Without Size it fills its parent.
function UiKit.text(parent, props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = UiKit.Font
	l.Size = UDim2.fromScale(1, 1)
	l.Text = props.text or ""
	l.TextSize = props.size or 24
	l.TextColor3 = props.color or UiKit.White
	local outline = props.outline or 0.1
	if outline > 0 then
		local s = Instance.new("UIStroke")
		s.Name = "Outline"
		s.StrokeSizingMode = Enum.StrokeSizingMode.ScaledSize
		s.Thickness = outline
		s.Color = props.outlineColor or UiKit.Navy
		s.Parent = l
	end
	for k, v in pairs(props) do
		if k ~= "text" and k ~= "size" and k ~= "color" and k ~= "outline" and k ~= "outlineColor" then
			l[k] = v
		end
	end
	l.Parent = parent
	return l
end

-- show or hide a text together with its outline
function UiKit.fade(label, transparency, seconds)
	local outline = label:FindFirstChild("Outline")
	if seconds then
		TweenService:Create(label, TweenInfo.new(seconds), { TextTransparency = transparency }):Play()
		if outline then
			TweenService:Create(outline, TweenInfo.new(seconds), { Transparency = transparency }):Play()
		end
	else
		label.TextTransparency = transparency
		if outline then
			outline.Transparency = transparency
		end
	end
end

-- ───────────── pictures ─────────────
function UiKit.image(parent, name, props)
	local i = Instance.new("ImageLabel")
	i.BackgroundTransparency = 1
	i.Image = if Images[name] then Images[name].id else name
	i.ScaleType = Enum.ScaleType.Fit
	for k, v in pairs(props or {}) do
		i[k] = v
	end
	i.Parent = parent
	return i
end

-- the UI kit's panel: white with a thick turquoise rim, at any size
function UiKit.panel(parent, props)
	local p = UiKit.frame(parent, props)
	p.BackgroundTransparency = 0
	p.BackgroundColor3 = UiKit.White
	UiKit.round(p, 30)
	local rim = UiKit.edge(p, UiKit.Turquoise, 10)
	local shine = Instance.new("UIGradient")
	shine.Rotation = 90
	shine.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(220, 255, 255)),
		ColorSequenceKeypoint.new(0.12, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(150, 190, 205)),
	})
	shine.Parent = rim
	return p
end

-- a dark see-through pill with an icon at its left end
function UiKit.chip(parent, icon, props)
	local p = UiKit.frame(parent, props)
	p.BackgroundTransparency = 0.35
	p.BackgroundColor3 = UiKit.Navy
	UiKit.round(p, UDim.new(0.5, 0))
	if icon then
		UiKit.image(p, icon, { Name = "Icon", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, 14, 0.5, 0), Size = UDim2.new(0, 46, 0, 46) })
	end
	return p
end

-- a little key cap, for hints
function UiKit.key(parent, label, props)
	local k = UiKit.frame(parent, props)
	k.BackgroundTransparency = 0
	k.BackgroundColor3 = UiKit.White
	UiKit.round(k, 7)
	UiKit.edge(k, UiKit.Navy, 2)
	UiKit.text(k, { text = label, size = 17, color = UiKit.Navy, outline = 0 })
	return k
end

-- ───────────── buttons ─────────────
-- props: text, style ("Yellow" or "Turquoise"), textSize, sound, and ImageButton properties. The picture
-- is 458 x 183, so a button looks best at about two and a half times as wide as high.
function UiKit.button(parent, props, onClick)
	local style = props.style or "Yellow"
	local b = Instance.new("ImageButton")
	b.Name = props.Name or props.text or "Button"
	b.BackgroundTransparency = 1
	b.AutoButtonColor = false
	b.Image = Images["Button" .. style].id
	b.ScaleType = Enum.ScaleType.Slice
	b.SliceCenter = Rect.new(91, 88, 366, 94)
	b.Size = props.Size or UDim2.fromOffset(220, 88)
	b.SliceScale = b.Size.Y.Offset / 183
	for k, v in pairs(props) do
		if k ~= "text" and k ~= "style" and k ~= "textSize" and k ~= "sound" then
			b[k] = v
		end
	end
	local label = UiKit.text(b, {
		Name = "Label",
		text = props.text or "",
		size = props.textSize or 34,
		color = UiKit.White,
		Position = UDim2.fromScale(0, -0.03),
		outline = 0.11,
	})
	local press = Instance.new("UIScale")
	press.Name = "Press"
	press.Parent = b
	local function to(scale, seconds)
		TweenService:Create(press, TweenInfo.new(seconds or 0.14, Enum.EasingStyle.Back), { Scale = scale }):Play()
	end
	local over = false
	local function enter()
		if not over then
			over = true
			to(1.06)
			Mixer.ui(SoundBank.UiHover, 0.5)
		end
	end
	local function leave()
		over = false
		to(1)
	end
	b.MouseEnter:Connect(enter)
	b.MouseLeave:Connect(leave)
	b.SelectionGained:Connect(enter)
	b.SelectionLost:Connect(leave)
	b.MouseButton1Down:Connect(function()
		to(0.94, 0.06)
	end)
	b.MouseButton1Up:Connect(function()
		to(if over then 1.06 else 1)
	end)
	local busy = false
	b.Activated:Connect(function()
		if busy then
			return
		end
		busy = true
		Mixer.ui(props.sound or SoundBank.UiClick)
		task.delay(0.15, function()
			busy = false
		end)
		if onClick then
			onClick(b)
		end
	end)
	-- a bright outline instead of the plain blue box when a gamepad picks it
	local ring = UiKit.frame(nil, { Size = UDim2.new(1, 14, 1, 14), Position = UDim2.fromOffset(-7, -7) })
	UiKit.round(ring, UDim.new(0.5, 0))
	UiKit.edge(ring, UiKit.White, 5)
	b.SelectionImageObject = ring
	b.Parent = parent
	return b, label
end

-- a round button for a thumb: press(true) while a finger is on it, press(false) when it lifts
function UiKit.thumb(parent, props, press)
	local size = props.size or 66
	local b = Instance.new("ImageButton")
	b.Name = props.text
	b.AutoButtonColor = false
	b.AnchorPoint = Vector2.new(0.5, 0.5)
	b.Position = props.position
	b.Size = UDim2.fromOffset(size, size)
	b.BackgroundColor3 = props.color or UiKit.Navy
	b.BackgroundTransparency = 0.15
	UiKit.round(b, UDim.new(0.5, 0))
	UiKit.edge(b, UiKit.White, if size > 90 then 5 else 3)
	UiKit.text(b, { text = props.text, size = props.textSize or 19 })
	local grow = Instance.new("UIScale")
	grow.Parent = b
	local finger = nil
	b.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			finger = input
			grow.Scale = 0.9
			press(true)
		end
	end)
	b.InputEnded:Connect(function(input)
		if finger and (input == finger or input.UserInputType == Enum.UserInputType.MouseButton1) then
			finger = nil
			grow.Scale = 1
			press(false)
		end
	end)
	b.Parent = parent
	return b
end

-- what the player is holding: "keys", "pad" or "touch"
function UiKit.input()
	local input = UserInputService.PreferredInput
	if input == Enum.PreferredInput.Gamepad then
		return "pad"
	elseif input == Enum.PreferredInput.Touch then
		return "touch"
	end
	return "keys"
end
function UiKit.onInput(callback)
	local conn = UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(callback)
	callback()
	return conn
end

function UiKit.tween(object, seconds, goal, style, direction)
	local t = TweenService:Create(object, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out), goal)
	t:Play()
	return t
end

-- a wave sweeps over the screen; covered() runs while it hides everything, then it sweeps on. Waits for both
local wiping = false
function UiKit.wipe(covered)
	if wiping then
		covered()
		return
	end
	wiping = true
	local gui = UiKit.screen("TT_Wipe", 100)
	gui.ScreenInsets = Enum.ScreenInsets.None
	local wave = UiKit.frame(gui, { Name = "Wave", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(-0.9, 0.5), Size = UDim2.fromScale(1.5, 1.8), Rotation = 8, BackgroundTransparency = 0, BackgroundColor3 = UiKit.Turquoise })
	local shade = Instance.new("UIGradient")
	shade.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(24, 120, 214)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(31, 200, 214)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(24, 120, 214)),
	})
	shade.Parent = wave
	-- foam: round white blobs along both edges
	for side = 0, 1 do
		for k = 0, 11 do
			local blob = UiKit.frame(wave, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(side, (k + 0.5) / 12), Size = UDim2.fromScale(0.1 + 0.03 * (k % 3), 0.11 + 0.03 * (k % 2)), BackgroundTransparency = 0, BackgroundColor3 = UiKit.White })
			UiKit.round(blob, UDim.new(0.5, 0))
		end
	end
	Mixer.ui(SoundBank.Wipe, 0.6)
	UiKit.tween(wave, 0.42, { Position = UDim2.fromScale(0.5, 0.5) }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out).Completed:Wait()
	local ok, e = pcall(covered)
	if not ok then
		warn("Turbo Tides: " .. tostring(e))
	end
	task.wait(0.12)
	UiKit.tween(wave, 0.42, { Position = UDim2.fromScale(1.9, 0.5) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In).Completed:Wait()
	gui:Destroy()
	wiping = false
end

function UiKit.ordinal(n)
	if n % 100 >= 11 and n % 100 <= 13 then
		return n .. "th"
	end
	return n .. (({ "st", "nd", "rd" })[n % 10] or "th")
end
function UiKit.placeColor(place)
	return if place == 1 then UiKit.Sun elseif place == 2 then UiKit.Silver elseif place == 3 then UiKit.Bronze else UiKit.White
end
function UiKit.clock(t)
	return ("%d:%05.2f"):format(math.floor(t / 60), t % 60)
end

-- is a menu (the title screen or the garage) covering the game?
function UiKit.inMenu()
	return Players.LocalPlayer:GetAttribute("TT_Menu") ~= nil
end
function UiKit.onMenu(callback)
	Players.LocalPlayer:GetAttributeChangedSignal("TT_Menu"):Connect(callback)
	callback()
end

return UiKit
