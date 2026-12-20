-- Turbo Tides: the next race, as every device knows it: who is in, what kind it is, and when it starts. The
-- server writes it to TT_Next on workspace (Lobby); the signs over the start pads, the card on the screen and
-- the menus all show it from here, so everybody sees the same numbers.
--   NextRace.ids, count, places     who is in (user ids in the order they came), how many of them fit, out of how many
--   NextRace.mode                   "race" or "power", what the first one in chose (nil: nobody is in)
--   NextRace.race                   the race that is on now (nil: the track is free): { mode, lap, laps, over }
--   NextRace.changed                fires when any of it changes
--   NextRace.left()                 whole seconds until it starts, 0 for "now" (nil: not counting down)
--   NextRace.place()                where I am in the line: 1 to places is in, more is in the race after it
--   NextRace.soon()                 how long the race that is on still takes, in words
--   NextRace.faces(parent, props)   a row of circles, one for each place, with the faces of who is in
--   NextRace.badge(parent, props, ask)   the menus' little panel; ask: what to press to get in
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local UiKit = require(script.Parent:WaitForChild("UiKit"))

local NextRace = { ids = {}, count = 0, places = 8 }
local changed = Instance.new("BindableEvent")
NextRace.changed = changed.Event
local me = Players.LocalPlayer.UserId

NextRace.Kinds = {
	race = { title = "RACE", color = UiKit.Sun, ink = UiKit.Navy },
	power = { title = "POWER-UPS", color = Color3.fromRGB(178, 96, 255), ink = UiKit.White },
}
function NextRace.kind(mode)
	return NextRace.Kinds[mode or NextRace.mode] or NextRace.Kinds.race
end

local function read()
	local ok, s = pcall(function()
		return HttpService:JSONDecode(workspace:GetAttribute("TT_Next") or "{}")
	end)
	s = if ok and type(s) == "table" then s else {}
	NextRace.ids = s.ids or {}
	NextRace.places = s.places or 8
	NextRace.count = math.min(#NextRace.ids, NextRace.places)
	NextRace.mode, NextRace.clock = s.mode, s.clock
	NextRace.ends, NextRace.quick, NextRace.race = s.ends, s.quick, s.race
	changed:Fire()
end

function NextRace.left()
	-- (a little less, so a wait of three seconds begins with a 3 although the news took a moment to get here)
	return NextRace.ends and math.max(0, math.ceil(NextRace.ends - workspace:GetServerTimeNow() - 0.12))
end

function NextRace.place()
	return table.find(NextRace.ids, me)
end

function NextRace.soon()
	local over = NextRace.race and NextRace.race.over
	local left = over and over - workspace:GetServerTimeNow()
	if not left then
		return "when this one is over"
	elseif left < 20 then
		return "very soon"
	elseif left < 50 then
		return "in under a minute"
	end
	local minutes = math.floor(left / 60 + 0.5)
	return if minutes <= 1 then "in about a minute" else ("in about %d minutes"):format(minutes)
end

-- ───────────── faces ─────────────
-- Everything is a share of the row, so the same row works on the screen and on a sign in the world.
function NextRace.faces(parent, props)
	local row = UiKit.frame(parent, props)
	local spots = {}
	for i = 1, NextRace.places do
		local ring = UiKit.frame(row, { Name = "Place" .. i, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale((i - 0.5) / NextRace.places, 0.5), Size = UDim2.fromScale(1, 0.92), BackgroundTransparency = 0.35, BackgroundColor3 = UiKit.Deep })
		local square = Instance.new("UIAspectRatioConstraint")
		square.Parent = ring
		UiKit.round(ring, UDim.new(0.5, 0))
		local edge = UiKit.edge(ring, UiKit.White, 0.06)
		edge.StrokeSizingMode = Enum.StrokeSizingMode.ScaledSize
		local grow = Instance.new("UIScale")
		grow.Parent = ring
		local letter = UiKit.text(ring, { Name = "Letter", Size = UDim2.fromScale(0.8, 0.8), Position = UDim2.fromScale(0.1, 0.1), TextScaled = true, color = UiKit.Navy, outline = 0 })
		local face = UiKit.image(ring, "", { Name = "Face", Size = UDim2.fromScale(1, 1) })
		UiKit.round(face, UDim.new(0.5, 0))
		spots[i] = { ring = ring, edge = edge, grow = grow, letter = letter, face = face }
	end
	local function show()
		for i, s in ipairs(spots) do
			local id = NextRace.ids[i]
			if id ~= s.id or not s.drawn then
				local new = id ~= nil and s.drawn
				s.id, s.drawn = id, true
				local who = id and Players:GetPlayerByUserId(id)
				s.ring.BackgroundColor3 = if id then UiKit.White else UiKit.Deep
				s.ring.BackgroundTransparency = if id then 0 else 0.35
				s.edge.Color = if id == me then UiKit.Coral elseif id then UiKit.Sun else UiKit.White
				s.edge.Transparency = if id then 0 else 0.55
				-- (players in a Studio test have no picture: their first letter instead)
				s.face.Image = if id and id > 0 then ("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150"):format(id) else ""
				s.letter.Text = if id and id <= 0 and who then string.upper(string.sub(who.DisplayName, -1)) else ""
				if new then
					s.grow.Scale = 1.5
					UiKit.tween(s.grow, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
				end
			end
		end
	end
	show()
	local conn = NextRace.changed:Connect(show)
	row.Destroying:Connect(function()
		conn:Disconnect()
	end)
	return row
end

-- ───────────── in the menus ─────────────
-- there only while somebody is waiting, or a race is on
function NextRace.badge(parent, props, ask)
	local panel = UiKit.frame(parent, props)
	panel.BackgroundTransparency = 0.12
	panel.BackgroundColor3 = UiKit.Navy
	UiKit.round(panel, 22)
	local rim = UiKit.edge(panel, UiKit.Sun, 4)
	local count = UiKit.text(panel, { Name = "Count", size = 40, color = UiKit.Sun, Position = UDim2.fromOffset(12, 0), Size = UDim2.new(0, 84, 1, 0) })
	local function text(name, y, color, most)
		local l = UiKit.text(panel, { Name = name, color = color, TextScaled = true, Position = UDim2.new(0, 104, y, if y == 0 then 8 else 1), Size = UDim2.new(1, -120, 0.5, -9), TextXAlignment = Enum.TextXAlignment.Left })
		local limit = Instance.new("UITextSizeConstraint")
		limit.MaxTextSize = most
		limit.Parent = l
		return l
	end
	local line, hint = text("Line", 0, UiKit.White, 24), text("Hint", 0.5, UiKit.Sun, 21)
	local function show()
		local on = NextRace.count > 0 or NextRace.race ~= nil
		panel.Visible = on
		if not on then
			return
		end
		local left = NextRace.left()
		local kind = NextRace.kind()
		count.Text = ("%d/%d"):format(NextRace.count, NextRace.places)
		if NextRace.count > 0 then
			rim.Color = kind.color
			line.Text = if left then ("%s starts in %d"):format(kind.title, left) else "The next race starts " .. NextRace.soon()
			hint.Text = ask
		else
			rim.Color = UiKit.Turquoise
			line.Text = "A race is on!"
			hint.Text = "The next one starts " .. NextRace.soon()
		end
	end
	show()
	local conn = NextRace.changed:Connect(show)
	local tick_ = 0
	local beat = RunService.Heartbeat:Connect(function(dt)
		tick_ += dt
		if tick_ > 0.2 then
			tick_ = 0
			show()
		end
	end)
	panel.Destroying:Connect(function()
		conn:Disconnect()
		beat:Disconnect()
	end)
	return panel
end

workspace:GetAttributeChangedSignal("TT_Next"):Connect(read)
read()

return NextRace
