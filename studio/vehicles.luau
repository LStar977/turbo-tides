-- Turbo Tides: turns the generated vehicle models (workspace.VehicleRaw, or the copy kept in
-- ServerStorage) into finished templates in ServerStorage.VehicleTemplates, which VehicleBuilder
-- clones. Sizes them, places every piece around the physics box's centre at its resting height,
-- uses one wheel model for both sides, and dresses each piece in its paintable color map, with
-- shine (roughness) and chrome (metalness) maps.
-- Run with:  node tools/vehicles_build.mjs   (it fills in the uploaded texture ids)
local TEX = game:GetService("HttpService"):JSONDecode([==[__TEXTURES__]==])
local SS = game:GetService("ServerStorage")
local copy = game:GetService("ReplicatedStorage").TurboTides.VehicleStats:Clone()
local Stats = require(copy)
local raw = workspace:FindFirstChild("VehicleRaw") or SS:FindFirstChild("VehicleRaw")
assert(raw, "no VehicleRaw models")

-- scale; which pieces; seat (from the physics centre, or "ground" height above the road)
local CONFIG = {
	Bubble = { scale = 1.08, body = "car body", wheelTex = { "Bubble_Wheel" } },
	Riptide = { scale = 1.1, body = "car body", wheelTex = { "Riptide_Wheel" }, pipes = { x = 0.52, y = -0.72, z = -0.35, d = 0.82 } },
	Breaker = { scale = 1.18, body = "car body", wheelTex = { "Breaker_Wheel", "Breaker_WheelRear" }, pipes = { x = 0.62, y = -1.35, z = -0.45, d = 0.78 }, bumper = { y = -0.5, z = -0.05, w = 6.2, d = 0.72 } },
	Swell = { scale = 1.22, body = "motorcycle body", bike = true, wheelTex = { "Swell_Wheel", "Swell_WheelRear" }, seatUp = 3.9, seatZ = 2.05, lean = -34, tail = { x = 0.2, y = 1.3, z = -0.05 } },
	DuneHopper = { scale = 0.93, body = "atv body", wheelTex = { "DuneHopper_Wheel" }, bars = "handlebars", seatUp = 3.45, seatZ = 1.4, lean = -12 },
	Sandcastle = { scale = 1.12, body = "tank hull with tracks", tank = true, turret = "turret with cannon", seatUp = 6.1, seatZ = 1.6 },
	BigWave = { scale = 1.05, body = "truck body", wheelTex = { "BigWave_Wheel" }, tail = { x = 1, y = 2.3, z = -0.2 } },
}

local function dress(part, name, color, painted)
	local old = part:FindFirstChildOfClass("SurfaceAppearance")
	if old then
		old:Destroy()
	end
	local sa = Instance.new("SurfaceAppearance")
	sa.AlphaMode = Enum.AlphaMode.Overlay
	sa.ColorMap = TEX[name .. "_Color"] or ""
	sa.RoughnessMap = TEX[name .. "_Rough"] or ""
	if TEX[name .. "_Metal"] then
		sa.MetalnessMap = TEX[name .. "_Metal"]
	end
	if TEX[name .. "_Glow"] then
		sa.EmissiveMaskContent = Content.fromUri(TEX[name .. "_Glow"])
		sa.EmissiveStrength = 0.5 -- taillights glow a little; VehicleVisuals turns them up for braking
		part:SetAttribute("Lights", true)
	end
	sa.Parent = part
	part.TextureID = ""
	part.Material = Enum.Material.SmoothPlastic
	part.Color = color
	part:SetAttribute("Painted", painted or nil)
end

local out = SS:FindFirstChild("VehicleTemplates") or Instance.new("Folder")
out.Name = "VehicleTemplates"
out.Parent = SS
local report = {}
for class, c in pairs(CONFIG) do
	local src, s, S = raw[class], Stats[class], c.scale
	local frame = src:GetPivot()
	local function piece(name)
		return src:FindFirstChild(name .. "_geom", true)
	end
	local function place(part) -- in model space, scaled
		local rel = frame:ToObjectSpace(part.CFrame)
		return CFrame.new(rel.Position * S) * rel.Rotation, part.Size * S
	end
	local sag = workspace.Gravity / (2 * math.pi * s.suspensionHz) ^ 2
	local rise = s.suspensionRest - sag -- physics centre above the wheel centres at rest
	local old = out:FindFirstChild(class)
	if old then
		old:Destroy()
	end
	local t = Instance.new("Model")
	t.Name = class
	local x0, y0, z0, radius, zF, zR, track, width
	local wheels = {}
	if c.tank then
		local cf, size = place(piece(c.body))
		radius = s.wheelRadius
		x0, z0 = cf.X, cf.Z
		y0 = cf.Y - size.Y / 2 + radius + rise
		zF, zR, track, width = -size.Z * 0.34, size.Z * 0.34, s.track, size.X
	elseif c.bike then
		local f, fs = place(piece("front wheel"))
		local r, rs = place(piece("rear wheel"))
		radius = (fs.Y + rs.Y) / 4
		x0, z0 = (f.X + r.X) / 2, (f.Z + r.Z) / 2
		y0 = (f.Y + r.Y) / 2 + rise
		zF, zR, track, width = f.Z - z0, r.Z - z0, s.track, 3
		wheels = { { "front wheel", f, "FL,FR", true, 1 }, { "rear wheel", r, "RL,RR", false, 2 } }
	else
		local fl, fls = place(piece("front left wheel"))
		local fr = place(piece("front right wheel"))
		local rl, rls = place(piece("rear left wheel"))
		local rr = place(piece("rear right wheel"))
		radius = (fls.Y + rls.Y) / 4
		x0, z0 = (fl.X + fr.X + rl.X + rr.X) / 4, (fl.Z + fr.Z + rl.Z + rr.Z) / 4
		y0 = (fl.Y + fr.Y + rl.Y + rr.Y) / 4 + rise
		zF, zR = (fl.Z + fr.Z) / 2 - z0, (rl.Z + rr.Z) / 2 - z0
		local xf, xr = (fr.X - fl.X) / 2, (rr.X - rl.X) / 2
		track = xf + xr
		width = 2 * math.max(xf, xr) + fls.X
		local rearTex = if c.wheelTex[2] then 2 else 1
		wheels = {
			{ "front left wheel", CFrame.new(x0 - xf, fl.Y, fl.Z) * fl.Rotation, "FL", true, 1 },
			{ "front left wheel", CFrame.new(x0 + xf, fr.Y, fr.Z) * CFrame.Angles(0, math.pi, 0) * fl.Rotation, "FR", true, 1 },
			{ if rearTex == 2 then "rear left wheel" else "front left wheel", CFrame.new(x0 - xr, rl.Y, rl.Z) * rl.Rotation, "RL", false, rearTex },
			{ if rearTex == 2 then "rear left wheel" else "front left wheel", CFrame.new(x0 + xr, rr.Y, rr.Z) * CFrame.Angles(0, math.pi, 0) * rl.Rotation, "RR", false, rearTex },
		}
	end
	local shift = CFrame.new(-x0, -y0, -z0)
	local function add(sourceName, name, cf, scale)
		local p = piece(sourceName):Clone()
		p.Name = name
		for _, d in ipairs(p:GetChildren()) do
			if not d:IsA("SurfaceAppearance") then
				d:Destroy()
			end
		end
		p.Size *= scale
		p.CFrame = shift * cf
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		pcall(function()
			p.CollisionFidelity = Enum.CollisionFidelity.Box
			p.RenderFidelity = Enum.RenderFidelity.Automatic
		end)
		p.Parent = t
		return p
	end
	local bodyCF, bodySize = place(piece(c.body))
	dress(add(c.body, "Body", bodyCF, S), class .. "_Body", s.paint.color, true)
	if c.bars then
		local cf, size = place(piece(c.bars))
		local bars = add(c.bars, "Handlebars", cf, S)
		dress(bars, class .. "_Bars", s.paint.color, true)
		bars:SetAttribute("Steers", true)
		bars:SetAttribute("Pivot", (shift * cf).Position - Vector3.new(0, size.Y / 2, 0))
	end
	if c.turret then
		local cf = place(piece(c.turret))
		local turret = add(c.turret, "Turret", cf, S)
		dress(turret, class .. "_Turret", s.paint.color, true)
		turret:SetAttribute("Steers", true)
		turret:SetAttribute("Pivot", Vector3.new(0, (shift * cf).Y, c.seatZ))
	end
	for i, w in ipairs(wheels) do
		local p = add(w[1], "Wheel" .. i, w[2], S)
		-- wheels on one axle line up at the same height
		p.CFrame = CFrame.new(p.Position.X, -rise, p.Position.Z) * p.CFrame.Rotation
		p:SetAttribute("Corners", w[3])
		p:SetAttribute("Steers", w[4] or nil)
		dress(p, c.wheelTex[w[5]], Color3.fromRGB(60, 60, 64), false)
	end
	-- chrome the models came without, from the art: exhaust pipes and a rear bumper. Places are
	-- measured from the body's middle (up) and its back end (z)
	local bodyAt = shift * bodyCF
	local rear = bodyAt.Z + bodySize.Z / 2
	local function bar(name, shape, size, at, turn, color, reflect)
		local p = Instance.new("Part")
		p.Name = name
		p.Shape = shape
		p.Size = size
		p.Color = color
		p.Material = if reflect > 0 then Enum.Material.Metal else Enum.Material.SmoothPlastic
		p.Reflectance = reflect
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.CFrame = CFrame.new(at) * turn
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
		p.Parent = t
		return p
	end
	local chrome, dark, along = Color3.fromRGB(150, 154, 166), Color3.fromRGB(18, 18, 20), CFrame.Angles(0, math.pi / 2, 0)
	if c.pipes then
		for _, side in ipairs({ -1, 1 }) do
			local at = Vector3.new(side * c.pipes.x, c.pipes.y, rear + c.pipes.z)
			bar("Exhaust", Enum.PartType.Cylinder, Vector3.new(1.5, c.pipes.d, c.pipes.d), at, along, chrome, 0.25)
			bar("ExhaustHole", Enum.PartType.Cylinder, Vector3.new(1.5, c.pipes.d * 0.7, c.pipes.d * 0.7), at + Vector3.new(0, 0, 0.03), along, dark, 0)
		end
	end
	if c.bumper then
		local b = c.bumper
		local at = Vector3.new(0, b.y, rear + b.z)
		bar("Bumper", Enum.PartType.Cylinder, Vector3.new(b.w, b.d, b.d), at, CFrame.identity, chrome, 0.25)
		for _, side in ipairs({ -1, 1 }) do
			bar("BumperEnd", Enum.PartType.Ball, Vector3.one * b.d, at + Vector3.new(side * b.w / 2, 0, 0), CFrame.identity, chrome, 0.25)
			bar("BumperGuard", Enum.PartType.Cylinder, Vector3.new(b.d * 1.5, b.d * 0.62, b.d * 0.62), at + Vector3.new(side * b.w * 0.27, 0.02, b.d * 0.3), CFrame.Angles(0, 0, math.pi / 2), chrome, 0.25)
		end
	end
	local ride = radius + rise
	local body = shift * bodyCF
	local length = bodySize.Z * 0.92
	local box
	if class == "BigWave" then
		box = Vector3.new(track * 0.86, 5.2, length * 0.86) -- low enough to bump smaller cars, not drive over them
	elseif c.bike then
		box = Vector3.new(1.9, 2.4, length)
	elseif c.tank then
		box = Vector3.new(width * 0.96, 3, length)
	else
		box = Vector3.new(math.min(bodySize.X, width) * 0.92, 2.2, length)
	end
	t:SetAttribute("RideHeight", ride)
	t:SetAttribute("WheelRadius", radius)
	t:SetAttribute("FrontZ", zF)
	t:SetAttribute("RearZ", zR)
	t:SetAttribute("Wheelbase", zR - zF)
	t:SetAttribute("Track", track)
	t:SetAttribute("Width", math.max(width, bodySize.X))
	t:SetAttribute("Box", box)
	-- where boost flames come out: how far apart (times 1.3 each side), height, and the back end
	t:SetAttribute("Tail", if c.pipes then Vector3.new(c.pipes.x / 1.3, c.pipes.y, rear + c.pipes.z + 0.8) elseif c.tail then Vector3.new(c.tail.x, c.tail.y, rear + c.tail.z) else Vector3.new(1, -rise + 0.2, rear + 0.2))
	t:SetAttribute("SeatTurn", c.lean)
	t:SetAttribute("Seat", if c.seatUp then Vector3.new(0, c.seatUp - ride, c.seatZ) else Vector3.new(0, 0, 0.4))
	t.Parent = out
	report[#report + 1] = ("%s: wheels r %.2f, base %.1f, track %.1f, rides %.2f up, body %.1f x %.1f x %.1f"):format(class, radius, zR - zF, track, ride, bodySize.X, bodySize.Y, bodySize.Z)
end
copy:Destroy()
if raw.Parent == workspace then
	raw.Parent = SS -- keep the originals for rebuilding
end
table.sort(report)
return table.concat(report, "\n")
