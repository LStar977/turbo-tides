-- Turbo Tides: keeps a racer on course, on their own screen. Off the road a sign says so, with an
-- arrow that turns toward the nearest place to rejoin; going backwards it says that too. It also keeps the car's
-- respawn spot (R) at the last place it was properly on the track. The server does the counting
-- (RaceService) and puts anyone back who cut out too much or got lost; this shows why.
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local RaceProgress = require(script.Parent:WaitForChild("RaceProgress"))
local Mixer = require(script.Parent:WaitForChild("Mixer"))
local SoundBank = require(script.Parent:WaitForChild("SoundBank"))
local UiKit = require(script.Parent:WaitForChild("UiKit"))

local RaceGuide = {}
RaceGuide.__index = RaceGuide

local OFF_TRACK = 62 -- studs from the middle of the road (it is 25 to the edge)
local CORAL, SUN, NAVY = Color3.fromRGB(240, 78, 66), UiKit.Sun, UiKit.Navy

local function resetKey()
	local input = UserInputService.PreferredInput
	if input == Enum.PreferredInput.Gamepad then
		return "press Y"
	elseif input == Enum.PreferredInput.Touch then
		return "tap Reset"
	end
	return "press R"
end

local function makeSign(gui)
	local dock = UiKit.dock(gui, "GuideDock", Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.27), UDim2.fromOffset(500, 92), 0.62, 1.6)
	local sign = Instance.new("Frame")
	sign.Name = "Guide"
	sign.AnchorPoint = Vector2.new(0.5, 0.5)
	sign.Position = UDim2.fromScale(0.5, 0.5)
	sign.Size = UDim2.fromOffset(500, 92)
	sign.BackgroundColor3 = CORAL
	sign.BackgroundTransparency = 0.08
	sign.Visible = false
	sign.Parent = dock
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 20)
	corner.Parent = sign
	local edge = Instance.new("UIStroke")
	edge.Thickness = 4
	edge.Color = Color3.new(1, 1, 1)
	edge.Parent = sign
	local scale = Instance.new("UIScale")
	scale.Parent = sign
	local function line(name, y, height, font)
		local l = Instance.new("TextLabel")
		l.Name = name
		l.BackgroundTransparency = 1
		l.Position = UDim2.new(0, 92, 0, y)
		l.Size = UDim2.new(1, -112, 0, height)
		l.Font = font
		l.TextScaled = true
		l.TextColor3 = Color3.new(1, 1, 1)
		l.Text = ""
		l.Parent = sign
		return l
	end
	-- the arrow: two thick bars meeting at a point, on a round yellow badge
	local badge = Instance.new("Frame")
	badge.Name = "Arrow"
	badge.AnchorPoint = Vector2.new(0.5, 0.5)
	badge.Position = UDim2.new(0, 48, 0.5, 0)
	badge.Size = UDim2.fromOffset(70, 70)
	badge.BackgroundColor3 = SUN
	badge.Parent = sign
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(1, 0)
	round.Parent = badge
	for _, part in ipairs({ { 0, 6, 9, 38, 0 }, { -10, -9, 9, 30, 45 }, { 10, -9, 9, 30, -45 } }) do
		local bar = Instance.new("Frame")
		bar.AnchorPoint = Vector2.new(0.5, 0.5)
		bar.Position = UDim2.new(0.5, part[1], 0.5, part[2])
		bar.Size = UDim2.fromOffset(part[3], part[4])
		bar.Rotation = part[5]
		bar.BackgroundColor3 = NAVY
		bar.BorderSizePixel = 0
		bar.Parent = badge
		local soft = Instance.new("UICorner")
		soft.CornerRadius = UDim.new(0, 4)
		soft.Parent = bar
	end
	return sign, line("Title", 8, 46, UiKit.Font), line("Hint", 54, 27, UiKit.Font), scale, badge
end

function RaceGuide.new(gui)
	local self = setmetatable({}, RaceGuide)
	self.sign, self.title, self.hint, self.scale, self.arrow = makeSign(gui)
	return self
end

-- follow this car round the track until stop()
function RaceGuide:start(car, config)
	self:stop()
	self.car = car
	self.progress = RaceProgress.new(config)
	self.offFor, self.backFor, self.noticeUntil = 0, 0, 0
	self.target = nil
	self.conn = RunService.Heartbeat:Connect(function(dt)
		self:step(dt)
	end)
end

function RaceGuide:stop()
	if self.conn then
		self.conn:Disconnect()
		self.conn = nil
	end
	self.sign.Visible = false
	if self.car then
		self.car:SetAttribute("TT_Respawn", nil)
		self.car = nil
	end
end

-- the server put the car back: say why for a moment
function RaceGuide:sentBack(why)
	self.noticeTitle = if why == "cut" then "THAT CUT TOO MUCH!" else "BACK ON TRACK!"
	self.noticeHint = if why == "cut" then "Carry on from here to finish your lap" else "You were a long way from the road"
	self.noticeUntil = os.clock() + 3
	self.offFor, self.backFor = 0, 0
end

function RaceGuide:step(dt)
	local chassis = self.car and self.car.PrimaryPart
	if not chassis then
		return
	end
	local now = os.clock()
	local p = self.progress
	local pos = chassis.Position
	p:update(pos, now)

	-- R brings the car back to the last good spot
	if p.spotIndex and p.spotIndex ~= self.spotShown then
		self.spotShown = p.spotIndex
		self.car:SetAttribute("TT_Respawn", p:spot() + Vector3.new(0, (self.car:GetAttribute("RideHeight") or 2.5) + 0.9, 0))
	end

	-- off the track, or going the wrong way round it?
	local velocity = chassis.AssemblyLinearVelocity
	local along = velocity:Dot(p:frame(p.index).LookVector)
	self.offFor = if p.off > OFF_TRACK or p.cutSince then self.offFor + dt else math.max(0, self.offFor - dt * 4)
	self.offFor = math.min(self.offFor, 1)
	self.backFor = if p.off < OFF_TRACK and along < -14 then math.min(self.backFor + dt, 1.5) else math.max(0, self.backFor - dt * 4)
	local off, wrong = self.offFor > 0.6, self.backFor > 1.2

	local title, hint
	if now < self.noticeUntil then
		title, hint = self.noticeTitle, self.noticeHint
	elseif wrong then
		title, hint = "WRONG WAY!", "Turn around and follow the arrow"
	elseif off then
		title, hint = "OFF TRACK", ("Follow the arrow, or %s to go back"):format(resetKey())
	end
	if title then
		self.title.Text, self.hint.Text = title, hint
		self.scale.Scale = 1 + 0.035 * math.sin(now * 9)
	end
	if title and not self.sign.Visible and now >= self.noticeUntil then
		Mixer.ui(SoundBank.Warn)
	end
	self.sign.Visible = title ~= nil

	-- the arrow: to the nearest place to rejoin, or along the road when going the wrong way
	local pointing = title ~= nil and now >= self.noticeUntil
	if pointing ~= self.arrow.Visible then
		self.arrow.Visible = pointing
		local left = if pointing then 92 else 18 -- the words use the whole sign when there is no arrow
		for _, l in ipairs({ self.title, self.hint }) do
			l.Position = UDim2.new(0, left, 0, l.Position.Y.Offset)
			l.Size = UDim2.new(1, -left - 20, 0, l.Size.Y.Offset)
		end
	end
	if pointing then
		local aim
		if wrong then
			aim = p:frame(p.index).LookVector
		else
			if not self.target or now - self.targetAt > 0.2 then
				self.target, self.targetAt = p:rejoin(pos), now
			end
			aim = self.target.Position - pos
		end
		-- up on the sign is straight ahead
		local view = workspace.CurrentCamera.CFrame
		self.arrow.Rotation = math.deg(math.atan2(aim:Dot(view.RightVector), aim:Dot(Vector3.new(view.LookVector.X, 0, view.LookVector.Z))))
	end
end

return RaceGuide
