-- Turbo Tides: brings the grandstand crowd to life on this device. Fans sway while they wait and
-- go wild when someone finishes: jumping, arms in the air, signs waving and speech bubbles.
-- Only this device moves them (the server's copy stands still), so the crowd costs the server
-- nothing and every player sees a lively stand.
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Crowd = {}

local SHOULDER_X, SHOULDER_Y, HALF_ARM = 1.25, 1.0, 0.85 -- matches the fans the race-area builder makes
local LINES = {
	"WOOHOO!",
	"YOU'RE THE BEST!",
	"AMAZING!!",
	"WHAT A RACE!",
	"CHAMPION!",
	"YEAAAH!",
	"SO FAST!",
	"LEGEND!",
	"WOOHOO!!",
	"INCREDIBLE!",
}

local fans = {}
local center = Vector3.zero
local cheerUntil = 0
local started = false
local acc = 0

local function collect(folder)
	local list, sum = {}, Vector3.zero
	for _, model in ipairs(folder:GetChildren()) do
		local body = model:FindFirstChild("Body")
		if model:IsA("Model") and body then
			local root = body.CFrame
			local fan = {
				model = model,
				root = root,
				phase = model:GetAttribute("Phase") or math.random() * 2 * math.pi,
				sign = model:GetAttribute("Sign") == true,
				parts = {},
			}
			for _, p in ipairs(model:GetChildren()) do
				if p:IsA("BasePart") then
					table.insert(fan.parts, {
						part = p,
						rel = root:ToObjectSpace(p.CFrame),
						arm = if p.Name == "ArmL" then -1 elseif p.Name == "ArmR" then 1 else 0,
						held = p.Name == "Sign",
					})
				end
			end
			table.insert(list, fan)
			sum += root.Position
		end
	end
	fans = list
	if #list > 0 then
		center = sum / #list
	end
end

local function step(dt)
	if #fans == 0 then
		return
	end
	local now = os.clock()
	local cheering = now < cheerUntil
	acc += dt
	if not cheering and acc < 1 / 20 then
		return -- a calm crowd only needs 20 updates a second
	end
	acc = 0
	local cam = workspace.CurrentCamera
	if cam and (cam.CFrame.Position - center).Magnitude > 600 then
		return
	end
	-- energy rises to 1 while cheering and fades over the last second and a half
	local energy = if cheering then math.clamp((cheerUntil - now) / 1.5, 0, 1) else 0
	local parts, cframes, n = {}, {}, 0
	for _, fan in ipairs(fans) do
		local ph = fan.phase
		local lift = 0.08 * math.sin(now * 2.2 + ph) * (1 - energy) + 1.3 * math.abs(math.sin(now * 7 + ph)) * energy
		local raise = if fan.sign
			then 2.75
			else 0.12 + 0.08 * math.sin(now * 1.3 + ph) + (2.45 + 0.4 * math.sin(now * 11 + ph)) * energy
		local tilt = 0.05 * math.sin(now * 1.7 + ph) * (1 - energy) + 0.3 * math.sin(now * 6 + ph) * energy
		local root = fan.root * CFrame.new(0, lift, 0)
		local upper = if fan.sign then root * CFrame.Angles(0, 0, tilt) else root
		for _, e in ipairs(fan.parts) do
			local cf
			if e.arm ~= 0 then
				cf = upper
					* CFrame.new(e.arm * SHOULDER_X, SHOULDER_Y, 0)
					* CFrame.Angles(0, 0, e.arm * raise)
					* CFrame.new(0, -HALF_ARM, 0)
			elseif e.held then
				cf = upper * e.rel
			else
				cf = root * e.rel
			end
			n += 1
			parts[n] = e.part
			cframes[n] = cf
		end
	end
	workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
end

local function bubble(fan, text)
	local head = fan.model:FindFirstChild("Head")
	if not head then
		return
	end
	local width = math.clamp(#text * 0.85 + 2, 6, 15)
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromScale(width, 3.4)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 3.4, 0)
	bb.MaxDistance = 300
	bb.LightInfluence = 0
	bb.Adornee = head
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 1)
	frame.Position = UDim2.fromScale(0.5, 1)
	frame.Size = UDim2.fromScale(0, 0)
	frame.BackgroundColor3 = Color3.new(1, 1, 1)
	frame.BorderSizePixel = 0
	frame.Parent = bb
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.4, 0)
	corner.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Color = Color3.fromRGB(30, 30, 40)
	stroke.Parent = frame
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.fromScale(0.88, 0.76)
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(30, 30, 40)
	label.Text = text
	label.Parent = frame
	bb.Parent = head
	TweenService:Create(frame, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Size = UDim2.fromScale(1, 1) }):Play()
	task.delay(2.6, function()
		local shrink = TweenService:Create(frame, TweenInfo.new(0.2), { Size = UDim2.fromScale(0, 0) })
		shrink:Play()
		shrink.Completed:Wait()
		bb:Destroy()
	end)
end

-- Start animating once the crowd is in this device's world (call once).
function Crowd.start()
	if started then
		return
	end
	started = true
	task.spawn(function()
		local race = workspace:WaitForChild("Race", 60)
		local folder = race and race:WaitForChild("Crowd", 60)
		if not folder then
			return
		end
		collect(folder)
		RunService.Heartbeat:Connect(step)
		-- the crowd can arrive in pieces when a player joins: look again once it has settled
		task.wait(5)
		collect(folder)
	end)
end

-- Go wild for some seconds, with speech bubbles over fans near the finisher (at: a position).
function Crowd.cheer(seconds, name, at, bubbles)
	cheerUntil = math.max(cheerUntil, os.clock() + seconds)
	local pool = {}
	for _, fan in ipairs(fans) do
		local p = fan.root.Position
		if Vector2.new(p.X - at.X, p.Z - at.Z).Magnitude < 115 then
			table.insert(pool, fan)
		end
	end
	for i = 1, math.min(bubbles, #pool) do
		local fan = table.remove(pool, math.random(#pool))
		local text = if i % 4 == 0 and name then "GO " .. string.upper(name) .. "!" else LINES[math.random(#LINES)]
		task.delay((i - 1) * 0.3 + math.random() * 0.25, bubble, fan, text)
	end
end

return Crowd
