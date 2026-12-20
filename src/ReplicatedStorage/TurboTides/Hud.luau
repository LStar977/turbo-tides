-- Turbo Tides: what a driver sees on the screen: the speedometer from the Astra art, three lights that
-- show how big a boost a drift has earned, trick names in big letters, streaks past the edges during a
-- boost, water running down the screen after a soaking, and which buttons do what for the first while.
--   local hud = Hud.new(stats, press)      press(action, down): the thumb buttons on a touch screen
--                                          ("drift", "reset", "exit", "horn")
--   hud:update(dt, { speed, drifting, level, boosting })      every frame
--   hud:call("BACKFLIP!", 2)      hud:note("BOOST!")      Hud.soak(seconds)      hud:destroy()
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local UiKit = require(script.Parent:WaitForChild("UiKit"))

local Hud = {}
Hud.__index = Hud

local SWEEP = 114 -- degrees the needle turns to each side of straight up
local CHARGE = { Color3.fromRGB(255, 214, 64), Color3.fromRGB(255, 150, 40), Color3.fromRGB(255, 84, 150) }
local UNLIT = Color3.fromRGB(38, 62, 100)

-- ───────────── the whole screen: streaks and water ─────────────
local film = nil
local function screenFilm()
	if film and film.gui.Parent then
		return film
	end
	local gui = UiKit.screen("TT_Film", 0)
	gui.ScreenInsets = Enum.ScreenInsets.None
	local full = { Size = UDim2.fromScale(1, 1), ScaleType = Enum.ScaleType.Stretch, ImageTransparency = 1 }
	film = {
		gui = gui,
		lines = { UiKit.image(gui, "SpeedLines1", full), UiKit.image(gui, "SpeedLines2", full) },
		water = UiKit.image(gui, "WetScreen", full),
		strength = 0,
	}
	UiKit.onMenu(function()
		gui.Enabled = not UiKit.inMenu()
	end)
	return film
end

local function streaks(dt, on)
	local f = screenFilm()
	f.strength += ((if on then 1 else 0) - f.strength) * (1 - math.exp(-(if on then 14 else 6) * dt))
	local which = math.floor(os.clock() * 18) % 2 + 1
	for i, image in ipairs(f.lines) do
		image.ImageTransparency = if i == which and f.strength > 0.03 then 1 - 0.55 * f.strength else 1
	end
end

function Hud.soak(seconds)
	local water = screenFilm().water
	water.ImageTransparency = 0.05
	water.Position = UDim2.fromScale(0, 0)
	TweenService:Create(water, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { ImageTransparency = 1, Position = UDim2.fromScale(0, 0.16) }):Play()
end

-- ───────────── buttons to press ─────────────
local KEYS = {
	keys = { { "W", "S", "Drive" }, { "A", "D", "Steer" }, { "Space", "Drift / trick" }, { "R", "Reset" }, { "F", "Get out" } },
	pad = { { "RT", "LT", "Drive" }, { "A", "Drift / trick" }, { "Y", "Reset" }, { "B", "Get out" } },
}
local drivenFor = 0 -- seconds at the wheel so far: after a while nobody needs the hints

local function hints(gui)
	local row = UiKit.dock(gui, "Hints", Vector2.new(0.5, 1), UDim2.new(0.505, 0, 1, -14), UDim2.fromOffset(600, 34), 0.5, 1.2)
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 18)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = row
	UiKit.onInput(function()
		for _, c in ipairs(row:GetChildren()) do
			if c:IsA("Frame") then
				c:Destroy()
			end
		end
		for i, entry in ipairs(KEYS[UiKit.input()] or {}) do
			local group = UiKit.frame(row, { LayoutOrder = i, Size = UDim2.fromOffset(0, 30), AutomaticSize = Enum.AutomaticSize.X })
			local inner = layout:Clone()
			inner.Padding = UDim.new(0, 5)
			inner.Parent = group
			for k = 1, #entry - 1 do
				UiKit.key(group, entry[k], { LayoutOrder = k, Size = UDim2.fromOffset(if #entry[k] > 2 then 66 else 30, 28) })
			end
			UiKit.text(group, { text = entry[#entry], size = 19, LayoutOrder = 9, Size = UDim2.fromOffset(0, 28), AutomaticSize = Enum.AutomaticSize.X })
		end
	end)
	return row
end

-- ───────────── the driver's own corner ─────────────
function Hud.new(s, press)
	local gui = UiKit.screen("TT_DriveHud", 4)
	local self = setmetatable({ s = s, gui = gui, needle = 0, level = -1, shown = -1 }, Hud)

	local corner = UiKit.dock(gui, "Dash", Vector2.new(1, 1), UDim2.new(1, -18, 1, -14), UDim2.fromOffset(214, 252))
	local dial = UiKit.image(corner, "SpeedometerDial", { Name = "Dial", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 1), Size = UDim2.fromOffset(206, 207), ScaleType = Enum.ScaleType.Stretch })
	self.number = UiKit.text(dial, { Name = "Speed", text = "0", size = 46, Position = UDim2.fromScale(0.2, 0.67), Size = UDim2.fromScale(0.6, 0.2) })
	UiKit.text(dial, { text = "km/h", size = 17, Position = UDim2.fromScale(0.2, 0.855), Size = UDim2.fromScale(0.6, 0.08), color = Color3.fromRGB(170, 232, 255), outline = 0 })
	-- the needle's hub is the middle of its picture; on the dial it sits a little below the middle
	self.hand = UiKit.image(dial, "SpeedometerNeedle", { Name = "Needle", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.503, 0.6), Size = UDim2.fromScale(0.94, 0.94), Rotation = -SWEEP })

	-- the drift's three lights, over the dial
	local lights = UiKit.frame(corner, { Name = "Lights", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 0), Size = UDim2.fromOffset(122, 40), Visible = false })
	lights.BackgroundTransparency = 0.25
	lights.BackgroundColor3 = UiKit.Navy
	UiKit.round(lights, UDim.new(0.5, 0))
	self.lights, self.bulbs = lights, {}
	for i = 1, 3 do
		local b = UiKit.frame(lights, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, 24 + (i - 1) * 37, 0.5, 0), Size = UDim2.fromOffset(26, 26), BackgroundTransparency = 0, BackgroundColor3 = UNLIT })
		UiKit.round(b, UDim.new(0.5, 0))
		UiKit.edge(b, UiKit.White, 2.5)
		local grow = Instance.new("UIScale")
		grow.Parent = b
		self.bulbs[i] = { frame = b, grow = grow }
	end

	-- on a touch screen: buttons for the right thumb, and the dial in the middle, out of their way
	local thumbs = UiKit.dock(gui, "Thumbs", Vector2.new(1, 1), UDim2.new(1, -6, 1, -6), UDim2.fromOffset(340, 270), 0.66, 1.5)
	local function button(text, action, size, x, y, color, textSize)
		UiKit.thumb(thumbs, { text = text, size = size, textSize = textSize, color = color, position = UDim2.new(1, x, 1, y) }, function(down)
			press(action, down)
		end)
	end
	button("DRIFT", "drift", 132, -76, -76, UiKit.Coral, 30)
	button("RESET", "reset", 70, -44, -194, UiKit.Navy)
	button("HORN", "horn", 70, -124, -194, UiKit.Navy)
	button("EXIT", "exit", 70, -204, -194, UiKit.Navy)
	self.inputConn = UiKit.onInput(function()
		local touch = UiKit.input() == "touch"
		thumbs.Visible = touch
		corner.AnchorPoint = if touch then Vector2.new(0.5, 1) else Vector2.new(1, 1)
		corner.Position = if touch then UDim2.new(0.33, 0, 1, -4) else UDim2.new(1, -18, 1, -14)
	end)

	-- big words: a trick's name, with a smaller line under it
	local words = UiKit.dock(gui, "Words", Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.33), UDim2.fromOffset(700, 120), 0.6, 1.8)
	self.title = UiKit.text(words, { Name = "Title", size = 64, color = UiKit.Sun, Size = UDim2.new(1, 0, 0, 70), outline = 0.1 })
	self.under = UiKit.text(words, { Name = "Under", size = 32, Position = UDim2.fromOffset(0, 70), Size = UDim2.new(1, 0, 0, 36), outline = 0.12 })
	self.titlePop = Instance.new("UIScale")
	self.titlePop.Parent = self.title
	UiKit.fade(self.title, 1)
	UiKit.fade(self.under, 1)

	if drivenFor < 16 then
		self.hints = hints(gui)
	end
	self.menuConn = game:GetService("Players").LocalPlayer:GetAttributeChangedSignal("TT_Menu"):Connect(function()
		gui.Enabled = not UiKit.inMenu()
	end)
	gui.Enabled = not UiKit.inMenu()
	return self
end

-- m: speed, drifting, level (0 to 3: the boost this drift has earned), boosting
function Hud:update(dt, m)
	local full = self.s.topSpeed * self.s.boostMultiplier
	local want = math.clamp(m.speed / full, 0, 1)
	self.needle += (want - self.needle) * (1 - math.exp(-12 * dt))
	self.hand.Rotation = -SWEEP + 2 * SWEEP * self.needle + (if m.boosting then 2.5 * math.sin(os.clock() * 50) else 0)
	local whole = math.floor(m.speed + 0.5)
	if whole ~= self.shown then
		self.shown = whole
		self.number.Text = tostring(whole)
	end
	if self.lights.Visible ~= (m.drifting or false) then
		self.lights.Visible = m.drifting or false
		self.level = -1
	end
	if m.drifting and m.level ~= self.level then
		for i, b in ipairs(self.bulbs) do
			local lit = i <= m.level
			b.frame.BackgroundColor3 = if lit then CHARGE[m.level] else UNLIT
			if lit and i == m.level and m.level > math.max(self.level, 0) then
				b.grow.Scale = 1.7
				UiKit.tween(b.grow, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
			end
		end
		self.level = m.level
	end
	streaks(dt, m.boosting)
	if m.speed > 12 then
		drivenFor += dt
	end
	if self.hints then -- the power-up slot needs the same place
		local power = self.gui.Parent and self.gui.Parent:FindFirstChild("TT_PowerUps")
		self.hints.Visible = not (power and power.Enabled)
	end
	if self.hints and drivenFor > 16 then
		local row = self.hints
		self.hints = nil
		UiKit.tween(row, 0.8, { Position = UDim2.new(0.5, 0, 1, 70) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In).Completed:Connect(function()
			row:Destroy()
		end)
	end
end

-- call out a trick; count: how many in this jump so far
function Hud:call(title, count)
	self.title.Text = if count and count > 1 then ("%s  x%d"):format(title, count) else title
	self.title.TextColor3 = if count and count > 1 then UiKit.Coral else UiKit.Sun
	UiKit.fade(self.title, 0)
	self.titlePop.Scale = 0.5
	UiKit.tween(self.titlePop, 0.28, { Scale = 1 }, Enum.EasingStyle.Back)
	local token = {}
	self.token = token
	task.delay(1.1, function()
		if self.token == token and self.gui.Parent then
			UiKit.fade(self.title, 1, 0.25)
		end
	end)
end

-- a short line under it: "BOOST!", or a hint
function Hud:note(text, color, seconds)
	self.under.Text = text
	self.under.TextColor3 = color or UiKit.White
	UiKit.fade(self.under, 0)
	local token = {}
	self.noteToken = token
	task.delay(seconds or 0.9, function()
		if self.noteToken == token and self.gui.Parent then
			UiKit.fade(self.under, 1, 0.25)
		end
	end)
end

function Hud:destroy()
	self.menuConn:Disconnect()
	self.inputConn:Disconnect()
	self.gui:Destroy()
	local f = film
	if f then
		f.strength = 0
		for _, image in ipairs(f.lines) do
			image.ImageTransparency = 1
		end
	end
end

return Hud
