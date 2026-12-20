-- Turbo Tides: handling for each vehicle class, starting from the design doc's targets and tuned in
-- playtests. Speeds are studs per second (about km/h); times are seconds; lengths are studs;
-- angles are radians. Wheel size and spacing come from each vehicle's 3D model (attributes on the
-- template in ServerStorage.VehicleTemplates); the numbers here are fallbacks.
--   kind       "car" (steers with its front wheels), "bike" (a car that leans), "tank" (turns by its tracks)
--   sandFactor share of top speed kept on sand; sandGrip share of sideways grip kept on sand
--   rearGrip   share of sideways grip at the back wheels at low speed: below 1, the tail steps out of
--              slow corners (it firms up with speed, or the car would weave on the straights)
--   driver     "hidden" inside a closed cab, or "seen" riding on top
--   pose       how a seen driver sits: joint angles in degrees, see VehicleVisuals.rider
local rad = math.rad
local Stats = {}

Stats.Bubble = {
	displayName = "Bubble",
	class = "Everyday car",
	kind = "car",
	topSpeed = 110,
	reverseSpeed = 35,
	accelTime = 4.0, -- from a standstill to about 95% of top speed
	brakeDecel = 80,
	rollDecel = 8, -- slowing when coasting
	grip = 10, -- how fast sideways sliding is cancelled, per second
	rearGrip = 1,
	mu = 1.6, -- tire friction limit, as a multiple of the load on the wheel
	steerLock = rad(34), -- the most the front wheels turn
	turnRate = rad(120), -- fastest turn at low speed, per second
	turnRateTop = rad(70), -- fastest turn at top speed
	steerRate = 7, -- how quickly the front wheels follow the input
	canDrift = true,
	driftMinSpeed = 0.35, -- share of top speed needed to start a drift
	driftTurn = rad(70), -- turn rate in a drift, per second
	driftTurnTight = rad(110), -- steering into the drift
	driftTurnWide = rad(35), -- steering out of it
	driftGrip = 3.0, -- how quickly the path bends toward the nose (lower = wider slide angle)
	driftDrag = 6, -- speed lost per second while sliding
	driftResponse = 8, -- how quickly the car takes up the drift's turn rate
	boostMultiplier = 1.25, -- top speed during a drift boost
	boostLevels = { 0.5, 1.0, 1.5 }, -- boost seconds for a short, medium and long drift
	boostCharge = { 0.6, 1.2, 1.9 }, -- drift seconds needed for each level
	sandFactor = 60 / 110,
	sandGrip = 1,
	mass = 185,
	chassisSize = Vector3.new(6, 1.4, 11),
	wheelbase = 8.0,
	track = 5.8,
	wheelRadius = 1.5,
	suspensionRest = 1.8, -- travel below the body
	suspensionHz = 2.4, -- bounce frequency
	suspensionDamping = 0.6, -- 1 = no bounce at all
	driver = "hidden",
	paint = { name = "White", color = Color3.fromRGB(238, 240, 242) },
	camera = { back = 15, up = 5.5 },
}

local function from(base, changes)
	local s = table.clone(base)
	for k, v in pairs(changes) do
		s[k] = v
	end
	return s
end

-- sports car: the highest top speed and sharp steering, but it skates on sand
Stats.Riptide = from(Stats.Bubble, {
	displayName = "Riptide",
	class = "Sports car",
	topSpeed = 160,
	accelTime = 5.0,
	brakeDecel = 95,
	grip = 12,
	mu = 2.0,
	turnRate = rad(125),
	turnRateTop = rad(68),
	steerRate = 9,
	driftTurn = rad(62),
	driftTurnTight = rad(98),
	driftTurnWide = rad(30),
	driftGrip = 3.2,
	sandFactor = 70 / 160,
	sandGrip = 0.3,
	mass = 230,
	chassisSize = Vector3.new(6.6, 1.3, 13),
	suspensionRest = 1.3,
	suspensionHz = 3.0,
	suspensionDamping = 0.7,
	paint = { name = "Turquoise", color = Color3.fromRGB(18, 190, 200) },
	camera = { back = 16, up = 5 },
})

-- muscle car: the quickest launch, a loose tail and long drifts that charge fastest
Stats.Breaker = from(Stats.Bubble, {
	displayName = "Breaker",
	class = "Muscle car",
	topSpeed = 145,
	accelTime = 3.2,
	brakeDecel = 80,
	grip = 10,
	rearGrip = 0.68,
	mu = 1.7,
	turnRate = rad(118),
	turnRateTop = rad(66),
	driftTurn = rad(68),
	driftTurnTight = rad(106),
	driftTurnWide = rad(30),
	driftGrip = 2.5,
	driftDrag = 4,
	boostCharge = { 0.45, 0.9, 1.4 },
	sandFactor = 70 / 145,
	sandGrip = 0.45,
	mass = 290,
	chassisSize = Vector3.new(6.8, 1.5, 13),
	suspensionRest = 1.6,
	suspensionHz = 2.4,
	paint = { name = "Blue", color = Color3.fromRGB(16, 78, 214) },
	camera = { back = 16, up = 5.5 },
})

-- motorcycle: light and quick, leans into turns and turns tightest; easy to bump around
Stats.Swell = from(Stats.Bubble, {
	displayName = "Swell",
	class = "Motorcycle",
	kind = "bike",
	topSpeed = 150,
	accelTime = 3.5,
	brakeDecel = 85,
	grip = 11,
	mu = 1.8,
	steerLock = rad(38),
	turnRate = rad(142),
	turnRateTop = rad(86),
	steerRate = 10,
	driftTurn = rad(78),
	driftTurnTight = rad(124),
	driftTurnWide = rad(40),
	sandFactor = 65 / 150,
	sandGrip = 0.5,
	mass = 90,
	chassisSize = Vector3.new(2.6, 1.6, 7.5),
	track = 2.2,
	wheelRadius = 1.9,
	suspensionRest = 1.4,
	suspensionHz = 2.8,
	suspensionDamping = 0.65,
	driver = "seen",
	lean = rad(38), -- the most it leans into a turn
	pose = { thigh = 88, spread = 27, knee = 92, arm = 88, armOut = 6, elbow = 8, waist = 6, head = 34 },
	paint = { name = "Yellow", color = Color3.fromRGB(250, 186, 20) },
	camera = { back = 12, up = 5 },
})

-- ATV: bouncy springs and knobbly tires; sand barely slows it, so the shortcut is its own
Stats.DuneHopper = from(Stats.Bubble, {
	displayName = "Dune Hopper",
	class = "ATV",
	topSpeed = 120,
	accelTime = 3.8,
	grip = 9,
	mu = 1.6,
	turnRate = rad(130),
	turnRateTop = rad(74),
	driftTurn = rad(74),
	driftTurnTight = rad(114),
	sandFactor = 112 / 120,
	sandGrip = 1,
	mass = 140,
	chassisSize = Vector3.new(5, 1.6, 8.5),
	track = 6,
	wheelRadius = 2.1,
	suspensionRest = 2.4,
	suspensionHz = 1.9,
	suspensionDamping = 0.38,
	driver = "seen",
	pose = { thigh = 74, spread = 38, knee = 72, arm = 68, armOut = 12, elbow = 62, waist = 4, head = 12 },
	paint = { name = "Coral", color = Color3.fromRGB(250, 96, 74) },
	camera = { back = 13.5, up = 5.5 },
})

-- toy tank: slow but nothing can push it and sand doesn't slow it; it turns on the spot, can't drift
Stats.Sandcastle = from(Stats.Bubble, {
	displayName = "Sandcastle",
	class = "Toy tank",
	kind = "tank",
	topSpeed = 85,
	reverseSpeed = 45,
	accelTime = 6.0,
	brakeDecel = 70,
	grip = 14,
	mu = 2.2,
	turnRate = rad(105),
	turnRateTop = rad(64),
	steerRate = 6,
	canDrift = false,
	sandFactor = 1,
	sandGrip = 1,
	mass = 1400,
	chassisSize = Vector3.new(8.4, 2.2, 12),
	track = 7.6,
	wheelRadius = 1.6,
	suspensionRest = 1.2,
	suspensionHz = 2.6,
	suspensionDamping = 0.8,
	driver = "seen",
	pose = { thigh = 70, arm = 42, armOut = 14, elbow = 46 },
	paint = { name = "Sand", color = Color3.fromRGB(228, 188, 128) },
	camera = { back = 17, up = 8 },
})

-- monster truck: huge tires on long, soft springs; rolls over curbs and rocks and flies farthest
Stats.BigWave = from(Stats.Bubble, {
	displayName = "Big Wave",
	class = "Monster truck",
	topSpeed = 115,
	reverseSpeed = 40,
	accelTime = 5.0,
	brakeDecel = 70,
	grip = 8.5,
	mu = 1.7,
	turnRate = rad(105),
	turnRateTop = rad(64),
	steerRate = 5,
	driftTurn = rad(62),
	driftTurnTight = rad(96),
	driftTurnWide = rad(30),
	sandFactor = 105 / 115,
	sandGrip = 0.9,
	mass = 620,
	chassisSize = Vector3.new(7.4, 2, 12),
	track = 9.6,
	wheelRadius = 3.6,
	suspensionRest = 3.2,
	suspensionHz = 1.55,
	suspensionDamping = 0.42,
	airLift = 0.5, -- floats longest in the air
	paint = { name = "Green", color = Color3.fromRGB(34, 158, 62) },
	camera = { back = 20, up = 9.5 },
})

-- the order they park in, and the seven paints every vehicle can wear besides its own
Stats.Order = { "Bubble", "Riptide", "Breaker", "Swell", "DuneHopper", "Sandcastle", "BigWave" }
Stats.PaintOrder = { "Blue", "Red", "Yellow", "Green", "Pink", "Black", "White" }
Stats.Paints = {
	Blue = Color3.fromRGB(39, 98, 222),
	Red = Color3.fromRGB(222, 44, 44),
	Yellow = Color3.fromRGB(255, 205, 40),
	Green = Color3.fromRGB(44, 172, 84),
	Pink = Color3.fromRGB(244, 112, 178),
	Black = Color3.fromRGB(26, 27, 32),
	White = Color3.fromRGB(240, 242, 244),
}

-- the color a paint name means on a class ("Signature" is the class's own)
function Stats.paintColor(class, paint)
	if paint == "Signature" then
		return Stats[class].paint.color
	end
	return Stats.Paints[paint] or Stats[class].paint.color
end

return Stats
