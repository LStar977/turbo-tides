-- Turbo Tides: every sound in the game. All of them are from libraries Roblox licenses free for any
-- experience: Pro Sound Effects recordings, and music by APM.
-- A spec: id; volume (evens out how loud the recordings are); from, to (the seconds to use: for an
-- endless sound, a stretch where the recording is steady); speed (1 = as recorded).
local function sound(id, volume, from, to, speed)
	return { id = "rbxassetid://" .. id, volume = volume, from = from, to = to, speed = speed }
end
-- an engine recording, played slower at low revs and faster at high revs
local function revs(id, volume, from, to, low, high)
	local s = sound(id, volume, from, to)
	s.low, s.high = low, high
	return s
end

local SoundBank = {}

-- gears: the share of top speed at which each gear runs out
SoundBank.Engines = {
	Bubble = {
		idle = revs(9125349859, 2.6, 14, 15.9, 0.95, 1.5), -- 2001 Volkswagen Beetle
		run = revs(9112787430, 2.5, 5, 6.5, 0.55, 1.5), -- a small four-stroke engine
		gears = { 0.22, 0.41, 0.67, 1 },
		horn = sound(9112942218, 0.6, 1.85, 2.4, 1.18),
	},
	Riptide = {
		idle = revs(9125556863, 0.55, 17, 27, 1, 1.9), -- Ferrari 308
		run = revs(9112782186, 1.5, 27.3, 30.9, 0.7, 2.1), -- Formula One car
		-- with the Kawasaki's scream over it, tuned to the same notes
		layer = revs(9114895897, 0.5, 38.5, 40.2, 0.457, 1.37),
		gears = { 0.15, 0.28, 0.45, 0.68, 1 },
		horn = sound(9114402335, 4.5, 0, 0.6),
	},
	Breaker = {
		idle = revs(9112962141, 1.1, 21.5, 31, 0.9, 1.6), -- 1969 Chevrolet Chevelle
		run = revs(9112961173, 2.4, 14.3, 16.2, 0.55, 1.9),
		gears = { 0.23, 0.42, 0.67, 1 },
		horn = sound(9114887380, 1.8, 1.91, 2.75, 0.84),
	},
	Swell = {
		idle = revs(9114895897, 0.7, 13.8, 15.7, 0.95, 1.5), -- Kawasaki Z1000
		run = revs(9114895897, 1.1, 38.5, 40.2, 0.55, 1.75),
		gears = { 0.11, 0.2, 0.32, 0.48, 0.7, 1 },
		horn = sound(9114887380, 1.5, 0, 0.66, 1.45),
	},
	DuneHopper = {
		idle = revs(9114819130, 3, 10.1, 12, 1, 1.7), -- Honda XL250
		run = revs(9112787824, 1, 4.6, 6.1, 0.55, 1.65), -- a go-kart's exhaust
		gears = { 0.22, 0.41, 0.67, 1 },
		horn = sound(9112942218, 0.6, 1.85, 2.4, 1.5),
	},
	Sandcastle = {
		idle = revs(9112735582, 0.46, 14.4, 16.3, 0.55, 0.85), -- 1982 diesel dump truck
		run = revs(9112735582, 0.57, 14.4, 16.3, 0.8, 1.5),
		extra = sound(9116245626, 0.3, 2.7, 8.7), -- treads: an old push mower's ratchet
		gears = { 0.55, 1 },
		horn = sound(9114075665, 2.2, 0, 1.94, 0.68),
	},
	BigWave = {
		idle = revs(9112735112, 0.75, 2.4, 4.2, 0.5, 0.75), -- 1969 Chevelle again, much deeper
		run = revs(9112735112, 0.97, 2.4, 4.2, 0.65, 1.7),
		gears = { 0.22, 0.41, 0.67, 1 },
		horn = sound(9114075665, 2, 0, 1.94),
	},
}

-- driving
SoundBank.Skid = sound(9126158720, 0.55, 17.7, 18.9) -- a car drifting
SoundBank.Sand = sound(9126157444, 2, 4, 11) -- tires crunching over loose ground
SoundBank.Wind = sound(9120610116, 0.08, 4, 24)
SoundBank.Scrape = sound(9119186268, 1.8, 4.7, 6.5, 0.85)
SoundBank.Boost = sound(9114443964, 0.5) -- a burst of fire
SoundBank.BoostZoom = sound(9125647922, 1.3)
SoundBank.Charge = sound(9126073302, 3) -- a small bell for each boost light
SoundBank.Landing = sound(9117554954, 2.6, 0, 0.8, 0.72)
SoundBank.WoodHit = { sound(9120888471, 3.4), sound(9120890297, 5, 0, 1.5) }
SoundBank.BodyHit = { sound(9117554949, 1.3), sound(9117554954, 2.4, 0, 0.8) }
SoundBank.Thud = { sound(9116887596, 1.4, 0, 1.2, 0.9) }
SoundBank.Splash = sound(9119479010, 5)
SoundBank.Reset = sound(9126228629, 0.6, 0.2, 1.7, 1.2)

-- racing
SoundBank.Beep = sound(9117060347, 0.8)
SoundBank.Warn = sound(9117060347, 0.5, nil, nil, 0.6)
SoundBank.Chime = sound(9126073302, 4.5)
SoundBank.AirHorn = sound(9113071764, 0.55)
SoundBank.Party = sound(9112779173, 1.1, 1, 12) -- a festival crowd with parade horns
SoundBank.Cheer = sound(9112766176, 1.5, 0, 20)
SoundBank.Fireworks = sound(9114447096, 0.5)

-- tricks
SoundBank.Whoosh = sound(9126283592, 5.6, nil, nil, 0.8)

-- menus
SoundBank.UiHover = sound(9112893630, 6, 0, 0.5, 1.5)
SoundBank.UiClick = sound(9119669618, 5.9)
SoundBank.UiOpen = sound(9125646918, 6)
SoundBank.Wipe = sound(9120611452, 1.8, 0, 2.2, 1.5) -- a wave, quick and light
SoundBank.Spray = sound(9126283592, 3.2, nil, nil, 1.5)

-- power-ups
SoundBank.BubblePop = sound(9117848644, 1.05)
SoundBank.Roulette = sound(9114650491, 2.4)
SoundBank.ItemReady = sound(9125540237, 6.4)
SoundBank.Throw = sound(9126283894, 4.6, nil, nil, 0.7)
SoundBank.Splat = { sound(9120572784, 4.2), sound(9117940312, 6) }
SoundBank.ShieldUp = sound(9116420454, 4.2, 0, 1.6, 1.2)
SoundBank.Slip = sound(9119198150, 4.7)
SoundBank.Wave = sound(9120611452, 3.4)

-- the place
SoundBank.Surf = sound(9126201570, 0.75, 1, 15)
SoundBank.Gulls = sound(9112870623, 1.5, 1, 32)
SoundBank.Jungle = sound(9112802806, 1.1, 1, 34)
SoundBank.Crowd = sound(9112766533, 5, 2.5, 34)
SoundBank.NightJungle = sound(9112837706, 2.4, 1, 35) -- crickets, after sunset

SoundBank.Music = {
	Paddock = sound(1840692557, 0.2), -- "Summer Getaway"
	Race = sound(1842185237, 0.7), -- "Half Pipe"
	Sunset = sound(9043519458, 0.49), -- "Not into Guessing Games", instrumental
	Night = sound(9040183012, 0.45), -- "Feeling Dangerous", instrumental
	PowerUps = sound(9048733403, 0.37), -- "Push Wave"
}

-- what plays during a race: sunset and night have their own, and so do power-ups in the sun
function SoundBank.raceMusic(mode, time)
	local m = SoundBank.Music
	if time == "Sunset" then
		return m.Sunset
	elseif time == "Night" then
		return m.Night
	end
	return if mode == "power" then m.PowerUps else m.Race
end

return SoundBank
