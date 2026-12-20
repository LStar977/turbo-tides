-- Turbo Tides: the start pads on this player's screen. Over each pad in the paddock floats a big sign with how
-- many are in ("2/8"), their faces and the countdown; the pad, the lights round it and the arrows on the sand
-- that lead to it come alive. Whoever is in has a card at the top of the screen with the same numbers; anybody
-- else near the pads gets a line that says what to do. It all comes from NextRace, so everyone sees the same.
-- The pads themselves are built by studio/coast/race_area.luau (workspace.Race.RacePad).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local TT = ReplicatedStorage:WaitForChild("TurboTides")
local UiKit = require(TT:WaitForChild("UiKit"))
local NextRace = require(TT:WaitForChild("NextRace"))
local RaceConfig = require(TT:WaitForChild("RaceConfig"))
local Mixer = require(TT:WaitForChild("Mixer"))
local SoundBank = require(TT:WaitForChild("SoundBank"))
local raceEvent = TT:WaitForChild("Remotes"):WaitForChild("RaceEvent")

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local track = RaceConfig.Active
local middle = (track.pad.center + track.powerPad.center) / 2 -- of the two pads

local function scaledEdge(f, color, share)
	local e = UiKit.edge(f, color, share)
	e.StrokeSizingMode = Enum.StrokeSizingMode.ScaledSize
	return e
end

-- what the countdown says, for signs and cards (nil: there is none), and is it about to happen?
local function countdown()
	local left = NextRace.left()
	return left and (if left > 0 then tostring(left) else "GO"), left ~= nil and left <= 5
end

-- ───────────── a sign over a pad ─────────────
-- (everything in it is a share of its size, since it is seen from near and far)
local function buildSign(spot, kindHere)
	local bb = Instance.new("BillboardGui")
	bb.Name = "TT_PadSign"
	bb.Size = UDim2.fromScale(31, 18.4)
	bb.LightInfluence = 0
	bb.MaxDistance = 240 -- (from farther away it would look over the roof of the grandstand)
	bb.Adornee = spot
	bb.ResetOnSpawn = false
	local body = UiKit.frame(bb, { Name = "Body", Size = UDim2.fromScale(1, 0.83), BackgroundTransparency = 0.08, BackgroundColor3 = UiKit.Navy })
	UiKit.round(body, UDim.new(0.12, 0))
	local rim = scaledEdge(body, UiKit.White, 0.028)
	local head = UiKit.frame(body, { Name = "Head", Position = UDim2.fromScale(0.022, 0.035), Size = UDim2.fromScale(0.956, 0.215), BackgroundTransparency = 0, BackgroundColor3 = UiKit.Sun })
	UiKit.round(head, UDim.new(0.4, 0))
	local title = UiKit.text(head, { Name = "Title", Position = UDim2.fromScale(0.03, 0.07), Size = UDim2.fromScale(0.94, 0.86), TextScaled = true, outline = 0 })
	local count = UiKit.text(body, { Name = "Count", color = UiKit.White, Position = UDim2.fromScale(0.02, 0.225), Size = UDim2.fromScale(0.96, 0.42), TextScaled = true, outline = 0 })
	local pop = Instance.new("UIScale")
	pop.Parent = count
	local status = UiKit.text(body, { Name = "Status", Position = UDim2.fromScale(0.03, 0.62), Size = UDim2.fromScale(0.94, 0.15), TextScaled = true, outline = 0 })
	NextRace.faces(body, { Name = "Faces", Position = UDim2.fromScale(0.035, 0.775), Size = UDim2.fromScale(0.93, 0.19) })
	local arrow = UiKit.image(bb, "MapArrow", { Name = "Arrow", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.85), Size = UDim2.fromScale(0.16, 0.16), Rotation = 180 })
	bb.Parent = spot
	local self = { gui = bb, rim = rim, head = head, title = title, count = count, pop = pop, status = status, arrow = arrow, kindHere = kindHere, before = NextRace.count }

	function self.show()
		local kind = NextRace.kind(NextRace.mode or kindHere)
		rim.Color, head.BackgroundColor3 = kind.color, kind.color
		title.Text = if not NextRace.race then kind.title elseif NextRace.count > 0 then "NEXT: " .. kind.title else "NEXT RACE"
		title.TextColor3 = kind.ink
		count.Text = ("%d/%d"):format(NextRace.count, NextRace.places)
		local left, soon = countdown()
		status.TextColor3 = if left and soon then UiKit.Coral:Lerp(UiKit.White, 0.2) else UiKit.Sun
		if left then
			status.Text = if left == "GO"
				then "HERE WE GO!"
				elseif NextRace.quick == "full" then "FULL! STARTS IN " .. left
				elseif NextRace.quick == "all" and NextRace.count > 1 then "EVERYBODY'S IN! " .. left
				else "STARTS IN " .. left
		elseif NextRace.race then
			status.Text = string.upper("Starts " .. NextRace.soon())
		else
			status.Text = "STAND HERE TO RACE!"
		end
		if NextRace.count ~= self.before then
			self.before = NextRace.count
			pop.Scale = 1.35
			UiKit.tween(pop, 0.4, { Scale = 1 }, Enum.EasingStyle.Back)
		end
	end
	self.show()
	return self
end

-- ───────────── the pads ─────────────
local pads, arrows = {}, {}
local function adopt(m)
	if not m:IsA("Model") or not m:GetAttribute("Kind") or pads[m] then
		return
	end
	local spot, floor = m:WaitForChild("SignSpot", 20), m:WaitForChild("Floor", 20)
	if not spot or not floor then
		return
	end
	local kindHere = m:GetAttribute("Kind")
	local p = { model = m, floor = floor, spot = spot, pips = {}, color = NextRace.kind(kindHere).color, sign = buildSign(spot, kindHere), kindHere = kindHere, beam = m:FindFirstChild("Glow", true) }
	for i = 1, NextRace.places do
		p.pips[i] = m:WaitForChild("Pip" .. i, 5)
	end
	pads[m] = p
end
task.spawn(function()
	local race = workspace:WaitForChild("Race", 60)
	local folder = race and race:WaitForChild("RacePad", 60)
	if not folder then
		return
	end
	folder.ChildAdded:Connect(adopt)
	for _, m in ipairs(folder:GetChildren()) do
		task.spawn(adopt, m)
	end
	local lead = folder:WaitForChild("Arrows", 20)
	for _, a in ipairs(lead and lead:GetChildren() or {}) do
		table.insert(arrows, { part = a, beat = a:GetAttribute("Beat") or 1, kind = a:GetAttribute("Kind") })
	end
end)

local DARK, SHADE = Color3.fromRGB(28, 40, 70), Color3.fromRGB(40, 20, 0)
local onPad = nil -- the pad I am on, once I am in: the card says it all then, and the sign would be in the way
local function animate(dt)
	local now = os.clock()
	local eye = camera.CFrame.Position
	if (eye - middle).Magnitude > 420 then
		return
	end
	for _, p in pairs(pads) do
		-- from close by the sign gets smaller, and the column of light goes: they would fill the screen
		local far = (eye - p.spot.Position).Magnitude
		p.sign.gui.Enabled = onPad ~= p.kindHere
		local size = math.clamp(far / 52, 0.42, 1)
		p.sign.gui.Size = UDim2.fromScale(31 * size, 18.4 * size)
		if p.beam then
			p.beam.Enabled = Vector2.new(eye.X - p.spot.Position.X, eye.Z - p.spot.Position.Z).Magnitude > track.pad.radius + 18
		end
		local kind = NextRace.kind(NextRace.mode or p.kindHere)
		p.color = p.color:Lerp(kind.color, 1 - math.exp(-6 * dt))
		-- it breathes while it waits for someone, and beats faster as the start comes near
		local left = NextRace.left()
		local pulse = 0.5 + 0.5 * math.sin(now * (if left and left < 5 then 11 elseif NextRace.count > 0 then 5 else 2.4))
		p.floor.Color = p.color:Lerp(SHADE, 0.16 - 0.12 * pulse)
		for i, pip in pairs(p.pips) do
			local lit = i <= NextRace.count
			pip.Color = if lit then p.color:Lerp(UiKit.White, 0.45 + 0.4 * pulse) else DARK
			pip.Material = if lit then Enum.Material.Neon else Enum.Material.SmoothPlastic
		end
		if p.beam then
			p.beam.Color = ColorSequence.new(p.color)
			p.beam.Brightness = 1.2 + 0.9 * pulse
		end
		p.sign.arrow.Position = UDim2.fromScale(0.5, 0.845 + 0.028 * math.abs(math.sin(now * 3.4)))
		p.sign.arrow.Visible = not (NextRace.quick and left)
	end
	-- a ripple of light runs over the arrows, from where you arrive to the pads
	local lead = (now * 6.5) % 8
	for _, a in ipairs(arrows) do
		local near = math.max(0, 1 - math.abs(a.beat - lead) / 1.6)
		local color = NextRace.kind(NextRace.mode or a.kind).color
		a.part.Color = color:Lerp(UiKit.White, 0.75 * near)
		a.part.Transparency = 0.45 - 0.45 * near
	end
end

-- ───────────── the card: you are in ─────────────
local gui = UiKit.screen("TT_NextRace", 7)
local dock = UiKit.dock(gui, "Card", Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 12), UDim2.fromOffset(496, 146), 0.6, 1.5)
dock.Visible = false
local card = UiKit.frame(dock, { Name = "Panel", Size = UDim2.new(1, 0, 0, 104), BackgroundTransparency = 0.12, BackgroundColor3 = UiKit.Navy })
UiKit.round(card, 26)
local cardRim = UiKit.edge(card, UiKit.Sun, 5)
local cardPop = Instance.new("UIScale")
cardPop.Parent = card
local dial = UiKit.frame(card, { Name = "Dial", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, 58, 0.5, 0), Size = UDim2.fromOffset(84, 84), BackgroundTransparency = 0, BackgroundColor3 = UiKit.Sun })
UiKit.round(dial, UDim.new(0.5, 0))
UiKit.edge(dial, UiKit.White, 4)
local dialPop = Instance.new("UIScale")
dialPop.Parent = dial
local number = UiKit.text(dial, { Name = "Number", size = 54, outline = 0 })
local flag = UiKit.image(dial, "IconCheckeredFlag", { Name = "Flag", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.52, 0.5), Size = UDim2.fromScale(0.7, 0.7) })
local title = UiKit.text(card, { Name = "Title", size = 29, color = UiKit.Sun, Position = UDim2.fromOffset(114, 9), Size = UDim2.new(1, -214, 0, 38), TextXAlignment = Enum.TextXAlignment.Left })
local total = UiKit.text(card, { Name = "Total", size = 38, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 8), Size = UDim2.fromOffset(100, 40), TextXAlignment = Enum.TextXAlignment.Right })
NextRace.faces(card, { Name = "Faces", Position = UDim2.fromOffset(110, 53), Size = UDim2.new(1, -124, 0, 42) })
local hint = UiKit.text(dock, { Name = "Hint", size = 20, outline = 0, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 112), Size = UDim2.fromOffset(0, 31), AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 0.2, BackgroundColor3 = UiKit.Navy })
UiKit.round(hint, UDim.new(0.5, 0))
local hintPad = Instance.new("UIPadding")
hintPad.PaddingLeft, hintPad.PaddingRight = UDim.new(0, 16), UDim.new(0, 16)
hintPad.Parent = hint
local leave = Instance.new("TextButton")
leave.Name = "Leave"
leave.AnchorPoint = Vector2.new(0.5, 0)
leave.Position = UDim2.new(0.5, 0, 0, 111)
leave.Size = UDim2.fromOffset(112, 33)
leave.BackgroundColor3 = UiKit.Coral
leave.AutoButtonColor = true
leave.Font = UiKit.Font
leave.Text = "LEAVE"
leave.TextSize = 20
leave.TextColor3 = UiKit.White
UiKit.round(leave, UDim.new(0.5, 0))
UiKit.edge(leave, UiKit.White, 2.5)
leave.Parent = dock
leave.Activated:Connect(function()
	Mixer.ui(SoundBank.UiClick)
	raceEvent:FireServer({ type = "leave" })
end)

-- a line for those who are not in
local tip = UiKit.dock(gui, "Tip", Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 14), UDim2.fromOffset(760, 46), 0.6, 1.5)
tip.Visible = false
local pill = UiKit.chip(tip, nil, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), Size = UDim2.fromOffset(0, 46), AutomaticSize = Enum.AutomaticSize.X })
pill.BackgroundTransparency = 0.2
local pillPad = Instance.new("UIPadding")
pillPad.PaddingLeft, pillPad.PaddingRight = UDim.new(0, 24), UDim.new(0, 24)
pillPad.Parent = pill
local tipText = UiKit.text(pill, { Name = "Text", size = 25, Size = UDim2.fromScale(0, 1), AutomaticSize = Enum.AutomaticSize.X })

-- standing on a pad, or sitting in a vehicle on one?
local function whereAmI()
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local root = humanoid and humanoid.RootPart
	if not root then
		return nil, math.huge, false
	end
	local at = root.Position
	local on = nil
	for kind, c in pairs({ race = track.pad.center, power = track.powerPad.center }) do
		if Vector2.new(at.X - c.X, at.Z - c.Z).Magnitude <= track.pad.radius + 2 then
			on = kind
		end
	end
	return on, (at - middle).Magnitude, humanoid.SeatPart ~= nil
end

local function tipFor(near, driving)
	local left = countdown()
	local get = if driving then "Drive into a circle" else "Stand in a circle"
	if near > 300 then
		get = "Open the menu"
	end
	if left then
		return ("%s starts in %s!  %s to get in"):format(if NextRace.mode == "power" then "A power-up race" else "A race", left, get)
	elseif near > 300 or driving then
		return nil -- off on their own: leave them be
	elseif NextRace.race then
		return "A race is on! Stand in a circle to be in the next one"
	end
	return "Stand in a circle to race!"
end

local inBefore, countBefore, beeped = false, 0, nil
local function update()
	local place = NextRace.place()
	local racing = player:GetAttribute("TT_Racing") -- true on the track, "home" once across the line
	local mine = place ~= nil and racing ~= true and not UiKit.inMenu()
	local left, soon = countdown()
	local kind = NextRace.kind()
	dock.Visible = mine
	if mine then
		local waits = place > NextRace.places
		cardRim.Color, dial.BackgroundColor3 = kind.color, if soon then UiKit.Coral else kind.color
		number.TextColor3 = if soon then UiKit.White else kind.ink
		number.Text, flag.Visible = if left and not waits then left else "", not left or waits
		number.TextSize = if left == "GO" then 42 else 54
		title.Text = if waits
			then "YOU'RE NEXT IN LINE!"
			elseif NextRace.race then "YOU'RE IN THE NEXT RACE"
			elseif NextRace.quick == "full" then "IT'S FULL! LET'S GO!"
			elseif NextRace.quick == "all" then (if NextRace.count > 1 then "EVERYBODY'S IN!" else "GET READY!")
			else "YOU'RE IN!"
		title.TextSize = if #title.Text > 16 then 24 else 30
		total.Text = ("%d/%d"):format(NextRace.count, NextRace.places)
		-- below it: when, how to leave, or both
		local on, later = whereAmI(), NextRace.race ~= nil
		leave.Visible = on == nil
		leave.Position = UDim2.new(0.5, if later then 150 else 0, 0, 111)
		hint.Visible = on ~= nil or later
		hint.AnchorPoint = Vector2.new(if leave.Visible then 1 else 0.5, 0)
		hint.Position = UDim2.new(0.5, if leave.Visible then 84 else 0, 0, 112)
		hint.Text = if later then "It starts " .. NextRace.soon() else "Step out of the circle to leave"
		-- a tick for each of the last seconds
		if (left == "3" or left == "2" or left == "1") and left ~= beeped then
			beeped = left
			Mixer.ui(SoundBank.Beep, 0.45, 0.85)
			dialPop.Scale = 1.2
			UiKit.tween(dialPop, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
		elseif not left then
			beeped = nil
		end
	end
	if mine and not inBefore then
		cardPop.Scale = 0.7
		UiKit.tween(cardPop, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
		Mixer.ui(SoundBank.Chime, 1, 1)
		task.delay(0.13, Mixer.ui, SoundBank.Chime, 1, 1.26)
	elseif mine and NextRace.count > countBefore then
		Mixer.ui(SoundBank.Chime, 0.8, 1.5) -- somebody joined us
	end
	inBefore, countBefore = mine, NextRace.count
	onPad = if mine then (whereAmI()) else nil

	local text = nil
	if not mine and not place and not racing and not UiKit.inMenu() then
		local _, near, driving = whereAmI()
		text = tipFor(near, driving)
	end
	tip.Visible = text ~= nil
	if text and tipText.Text ~= text then
		tipText.Text = text
	end
	for _, p in pairs(pads) do
		p.sign.show()
	end
end

NextRace.changed:Connect(update)
UiKit.onMenu(update)
player:GetAttributeChangedSignal("TT_Racing"):Connect(update)
local nextLook = 0
RunService.RenderStepped:Connect(function(dt)
	animate(dt)
	if os.clock() > nextLook then
		nextLook = os.clock() + 0.1
		update()
	end
end)
