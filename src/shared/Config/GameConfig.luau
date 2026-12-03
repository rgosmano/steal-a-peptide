--!strict
-- GameConfig: the single source of truth for tuning (rarity table, spawn rates, income, prices).
-- Shared so the client can show prices. Server is still the only thing that decides outcomes.

export type ThriftItem = {
	id: string,
	kind: string,
	name: string,
	cost: number,
	tier: string,
	colors: { Color3 },
	lens: Color3?,
}

export type Rarity = {
	name: string,
	color: Color3,
	weight: number, -- relative spawn weight on the belt
	income: number, -- coins per second at chainMin
	price: number, -- belt price at chainMin
	chainMin: number,
	chainMax: number,
	glow: boolean,
	hitstopMs: number, -- game-feel: rarer = longer freeze on grab
	pitch: number, -- semitones added to grab SFX (rarer = brighter)
}

export type Shape = {
	id: string,
	name: string,
	icon: string,
	duoOnly: boolean?,
}

export type Theme = {
	name: string,
	floor: Color3,
	wall: Color3,
	accent: Color3,
}

local Rarities: { Rarity } = {
	{
		name = "Common",
		color = Color3.fromRGB(215, 220, 230),
		weight = 60,
		income = 1,
		price = 20,
		chainMin = 2,
		chainMax = 3,
		glow = false,
		hitstopMs = 40,
		pitch = 0,
	},
	{
		name = "Uncommon",
		color = Color3.fromRGB(90, 220, 120),
		weight = 25,
		income = 4,
		price = 120,
		chainMin = 3,
		chainMax = 4,
		glow = false,
		hitstopMs = 50,
		pitch = 2,
	},
	{
		name = "Rare",
		color = Color3.fromRGB(70, 160, 255),
		weight = 10,
		income = 15,
		price = 700,
		chainMin = 4,
		chainMax = 5,
		glow = false,
		hitstopMs = 60,
		pitch = 4,
	},
	{
		name = "Epic",
		color = Color3.fromRGB(180, 90, 255),
		weight = 4,
		income = 60,
		price = 3500,
		chainMin = 5,
		chainMax = 7,
		glow = true,
		hitstopMs = 80,
		pitch = 5,
	},
	{
		name = "Legendary",
		color = Color3.fromRGB(255, 200, 40),
		weight = 0.9,
		income = 250,
		price = 20000,
		chainMin = 7,
		chainMax = 9,
		glow = true,
		hitstopMs = 110,
		pitch = 7,
	},
	{
		name = "Mythic",
		color = Color3.fromRGB(255, 80, 170),
		weight = 0.1,
		income = 1200,
		price = 120000,
		chainMin = 9,
		chainMax = 10,
		glow = true,
		hitstopMs = 140,
		pitch = 9,
	},
	-- Top tiers: a server-wide moment when one shows up (big-screen call-out on spawn).
	-- Cosmic is also reachable by folding two Mythics, so skill/knowledge beats pure luck.
	{
		name = "Cosmic",
		color = Color3.fromRGB(80, 230, 255),
		weight = 0.02,
		income = 5000,
		price = 600000,
		chainMin = 9,
		chainMax = 10,
		glow = true,
		hitstopMs = 170,
		pitch = 11,
	},
	{
		name = "Secret",
		color = Color3.fromRGB(40, 30, 55),
		weight = 0.004,
		income = 20000,
		price = 2500000,
		chainMin = 10,
		chainMax = 10,
		glow = true,
		hitstopMs = 200,
		pitch = 12,
	},
}

export type Mutation = {
	id: string,
	name: string,
	icon: string,
	mult: number, -- income multiplier
	color: Color3,
	material: Enum.Material,
}

-- Mutations: a visible coat on any Pep (readable at a glance, multiplies income). Free only:
-- from the belt (small chance), weather events, and playtime gifts. Never sold.
local Mutations: { Mutation } = {
	{ id = "candy", name = "Candy", icon = "🍬", mult = 1.25, color = Color3.fromRGB(255, 150, 200), material = Enum.Material.SmoothPlastic },
	{ id = "frost", name = "Frosty", icon = "❄️", mult = 1.5, color = Color3.fromRGB(190, 235, 255), material = Enum.Material.Ice },
	{ id = "lava", name = "Lava", icon = "🌋", mult = 2, color = Color3.fromRGB(255, 110, 50), material = Enum.Material.Neon },
	{ id = "electric", name = "Electric", icon = "⚡", mult = 2.5, color = Color3.fromRGB(255, 235, 80), material = Enum.Material.Neon },
	{ id = "rainbow", name = "Rainbow", icon = "🌈", mult = 3, color = Color3.fromRGB(255, 255, 255), material = Enum.Material.SmoothPlastic },
	{ id = "galaxy", name = "Galaxy", icon = "🌌", mult = 4, color = Color3.fromRGB(90, 60, 200), material = Enum.Material.Glass },
}

-- 20 candy bead colors (one per amino acid). Index is what gets saved.
local BeadColors: { Color3 } = {
	Color3.fromRGB(255, 99, 132),
	Color3.fromRGB(255, 159, 64),
	Color3.fromRGB(255, 205, 86),
	Color3.fromRGB(75, 192, 192),
	Color3.fromRGB(54, 162, 235),
	Color3.fromRGB(153, 102, 255),
	Color3.fromRGB(255, 140, 200),
	Color3.fromRGB(120, 230, 160),
	Color3.fromRGB(250, 128, 114),
	Color3.fromRGB(100, 220, 255),
	Color3.fromRGB(190, 240, 90),
	Color3.fromRGB(255, 180, 120),
	Color3.fromRGB(170, 140, 255),
	Color3.fromRGB(255, 230, 140),
	Color3.fromRGB(130, 200, 255),
	Color3.fromRGB(255, 120, 90),
	Color3.fromRGB(200, 120, 220),
	Color3.fromRGB(110, 210, 200),
	Color3.fromRGB(245, 170, 220),
	Color3.fromRGB(180, 220, 255),
}

-- The 8 hero folds. "chain" (unfolded) is the default shape and is not in this list.
local Shapes: { Shape } = {
	{ id = "cloud", name = "Cloud Puff", icon = "☁️" },
	{ id = "crab", name = "Pincher Crab", icon = "🦀" },
	{ id = "jellyfish", name = "Jelly Bell", icon = "🎐" },
	{ id = "robot", name = "Bead Bot", icon = "🤖" },
	{ id = "rocket", name = "Rocket Pep", icon = "🚀" },
	{ id = "dragon", name = "Bead Dragon", icon = "🐉" },
	{ id = "crownsnake", name = "Crown Snake", icon = "👑" },
	{ id = "star", name = "Twin Star", icon = "⭐", duoOnly = true },
	{ id = "snail", name = "Spiral Snail", icon = "🐌" },
	{ id = "butterfly", name = "Flutter Wing", icon = "🦋" },
	{ id = "octopus", name = "Bead Octo", icon = "🐙" },
	{ id = "ufo", name = "Saucer Pep", icon = "🛸" },
}

-- Deterministic recipes so kids can share them at school. Key = "<lowRarity>-<highRarity>".
-- Twin Star is duo-only: two different players fold two Peps of the SAME rarity together.
-- Secret (8) folds as if it were Cosmic (7) — see PepMath.recipeKey.
local Recipes: { [string]: string } = {
	["1-1"] = "cloud",
	["1-2"] = "crab",
	["1-3"] = "jellyfish",
	["1-4"] = "robot",
	["1-5"] = "rocket",
	["1-6"] = "dragon",
	["1-7"] = "octopus",
	["2-2"] = "snail",
	["2-3"] = "robot",
	["2-4"] = "jellyfish",
	["2-5"] = "dragon",
	["2-6"] = "crownsnake",
	["2-7"] = "butterfly",
	["3-3"] = "butterfly",
	["3-4"] = "rocket",
	["3-5"] = "crownsnake",
	["3-6"] = "rocket",
	["3-7"] = "ufo",
	["4-4"] = "octopus",
	["4-5"] = "robot",
	["4-6"] = "dragon",
	["4-7"] = "dragon",
	["5-5"] = "ufo",
	["5-6"] = "crownsnake",
	["5-7"] = "crownsnake",
	["6-6"] = "crownsnake",
	["6-7"] = "ufo",
	["7-7"] = "octopus",
}

-- Lab themes; each Evolve moves to the next one.
local Themes: { Theme } = {
	{ name = "Bubblegum", floor = Color3.fromRGB(255, 214, 232), wall = Color3.fromRGB(255, 160, 200), accent = Color3.fromRGB(255, 90, 160) },
	{ name = "Mint Chip", floor = Color3.fromRGB(210, 255, 232), wall = Color3.fromRGB(130, 230, 180), accent = Color3.fromRGB(60, 190, 130) },
	{ name = "Lemon Fizz", floor = Color3.fromRGB(255, 250, 200), wall = Color3.fromRGB(255, 225, 100), accent = Color3.fromRGB(255, 170, 40) },
	{ name = "Grape Soda", floor = Color3.fromRGB(230, 215, 255), wall = Color3.fromRGB(175, 140, 255), accent = Color3.fromRGB(120, 70, 230) },
	{ name = "Ocean Pop", floor = Color3.fromRGB(205, 240, 255), wall = Color3.fromRGB(110, 200, 255), accent = Color3.fromRGB(30, 140, 230) },
	{ name = "Lava Lamp", floor = Color3.fromRGB(255, 225, 205), wall = Color3.fromRGB(255, 140, 90), accent = Color3.fromRGB(230, 60, 60) },
}

local GameConfig = {
	Rarities = Rarities,
	BeadColors = BeadColors,
	Shapes = Shapes,
	Recipes = Recipes,
	Themes = Themes,
	Mutations = Mutations,
	-- "crown" stays last: the day-2 "new hat" gift picks from all but the last entry.
	Hats = { "party", "bow", "tophat", "flower", "antenna", "halo", "beanie", "propeller", "headphones", "crown" },
	GoldColor = Color3.fromRGB(255, 205, 60),

	StartCoins = 50,
	FirstPepFree = true, -- first Grab within 20 s: the very first belt Pep is free

	Belt = {
		spawnInterval = 2.6,
		speed = 7, -- studs / s
		maxOnBelt = 16,
	},
	Golden = {
		minInterval = 240,
		maxInterval = 360,
		warning = 15,
		rushDuration = 20,
		rushInterval = 0.8,
		rushLuck = 4,
		mythicChance = 0.3,
		cosmicChance = 0.04,
	},
	MutationChance = 0.025, -- belt spawns outside weather
	-- Server-wide weather: everyone sees the sky change at once ("everyone ran at once" moments).
	Weather = {
		minInterval = 300,
		maxInterval = 480,
		warning = 8,
		duration = 60,
		beltChance = 0.45, -- belt spawns get the weather's mutation
		padChance = 0.04, -- per 5 s, each un-mutated Pep on a pad catches it
		padTick = 5,
		order = { "candy", "frost", "lava", "electric", "rainbow", "galaxy" },
		weights = { candy = 30, frost = 28, lava = 18, electric = 12, rainbow = 8, galaxy = 4 },
		names = {
			candy = "🍬 SUGAR STORM",
			frost = "❄️ SNOW DAY",
			lava = "🌋 LAVA SPLASH",
			electric = "⚡ THUNDERSTORM",
			rainbow = "🌈 RAINBOW RAIN",
			galaxy = "🌌 METEOR SHOWER",
		},
	},
	-- Pep Index: every rarity × coat you've ever owned (8 × 7 = 56). Every 8 entries = +5% coins
	-- forever. Gives collectors a reason to chase coats, not just rarities.
	Index = { milestoneEvery = 8, bonusPer = 0.05 },
	-- Bubble Wand: a toy for DEFENDERS. It only bubbles a player who is carrying someone else's Pep
	-- (a thief), freezing them briefly so the owner can catch up and start a tug-of-war. It can't
	-- touch players who aren't stealing, so there's nothing to grief with. Bought with coins.
	Wand = { cost = 2000, cooldown = 8, range = 60, coneDegrees = 16, freeze = 2, immunity = 6 },
	-- Titles over your head, earned only by playing (never sold). First match wins, so the list
	-- runs from most to least impressive. stat = a stats field, or "index" / "evolves".
	Titles = {
		{ text = "🦹 Master Thief", stat = "steals", min = 25, color = Color3.fromRGB(255, 120, 120) },
		{ text = "📗 Pep Professor", stat = "index", min = 40, color = Color3.fromRGB(140, 230, 140) },
		{ text = "🌀 Fold Wizard", stat = "folds", min = 10, color = Color3.fromRGB(150, 200, 255) },
		{ text = "💪 Tug Champ", stat = "tugWins", min = 10, color = Color3.fromRGB(255, 170, 80) },
		{ text = "🍭 Tower Climber", stat = "towers", min = 3, color = Color3.fromRGB(255, 150, 210) },
		{ text = "📗 Collector", stat = "index", min = 16, color = Color3.fromRGB(170, 235, 170) },
		{ text = "🚀 Evolved", stat = "evolves", min = 1, color = Color3.fromRGB(255, 200, 120) },
		{ text = "🦹 Sneaky", stat = "steals", min = 5, color = Color3.fromRGB(255, 160, 160) },
		{ text = "🌱 Pep Rookie", stat = "grabs", min = 0, color = Color3.fromRGB(220, 220, 230) },
	},
	-- Candy Tower: a spiral obby in the plaza. Ring the bell on top for a daily prize (the climb is
	-- the fun part; falling just drops you back on the soft plaza).
	Tower = { center = Vector3.new(136, 0, 0), radius = 11, steps = 18, rise = 3.2, prizeSeconds = 300, prizeMin = 500 },
	Buddy = { scale = 0.6 },
	-- Lab stories, bought at the Lab Lift console in your Lab (PlotService). Each adds 12 pads:
	-- the Roof Deck (stairs + pads 25–36) and the Sky Loft inside the dome (pads 37–48, lift only).
	-- Saves that already had the free 2nd floor keep it. The lift rides anyone between built floors.
	Floors = {
		{ name = "Ground Floor", icon = "🧪", desc = "Where it all started." },
		{ name = "Roof Deck", icon = "🏗️", price = 40000, pads = 12, firstPad = 25, attr = "Floor2", desc = "A sunny deck on the roof: +12 pads." },
		{ name = "Sky Loft", icon = "☁️", price = 400000, pads = 12, firstPad = 37, attr = "Floor3", desc = "A loft up in the bubble: +12 pads." },
	},
	Lift = { range = 9 }, -- how close you must be to a Lab Lift console to use it
	-- Lab defenses (coins only). They make raids harder, never impossible: stealing is the game.
	--  Alarm: you get a siren + "X is in your Lab!" the moment someone walks in.
	--  Bubble Turrets: candy cannons on your Lab corners bubble intruders (freeze, then immunity).
	Defense = {
		alarmCost = 5000,
		turretCosts = { 25000, 150000 },
		turretCooldown = 6,
		turretRange = 45,
		freeze = 1.5,
		immunity = 5,
		alarmCooldown = 12,
	},
	-- Admin events ("admin abuse" style): only the experience owner, group admins (rank >= 254)
	-- and the user ids below can trigger them (in Studio everyone can, for testing).
	Admins = { userIds = {} :: { number }, groupRank = 254 },
	AdminEvents = { luckMult = 10, luckSeconds = 120, coinsMult = 2, coinsSeconds = 300, rainCount = 25 },
	-- Bead Bandit: a PvE raid so quiet servers still get chases. It sneaks into an UNLOCKED Lab,
	-- grabs a Pep and runs. Anyone who touches it gets the reward and the Pep goes home. If it
	-- escapes, the Pep wriggles free and hops home anyway (low punishment) — you just miss the prize.
	Bandit = {
		minInterval = 150,
		maxInterval = 300,
		speed = 12, -- studs/s (players run 16, 13.6 while carrying)
		catchRange = 6,
		rewardSeconds = 120,
		rewardMin = 300,
		freeze = 2,
	},
	-- Lunette the Trinket Merchant: a stall on the east plaza with a keeper who greets players.
	-- Talking to her whisks you off to her Thrift Boutique (see Thrift below).
	Merchant = {
		name = "Lunette",
		title = "Trinket Merchant",
		stallAt = Vector3.new(30, 0, 22), -- stall centre on the ground
		faceToward = Vector3.new(0, 0, 8), -- the stall front looks at this point
		talkRange = 10,
		greetRange = 16, -- she waves at players who come this close
		lines = {
			"Welcome, welcome! ✨",
			"A little magic for your everyday life?",
			"Something rare, cute, and just a bit… special? ♡",
			"Ooh, that Pep of yours is adorable!",
		},
		warpLine = "Off you go: happy thrifting! ✨",
		carryLine = "Put that Pep down first, sweetie! ♡",
	},
	-- The Warlock and his Pep Battle Arena, a floating star-court far above the map. His stand
	-- sits on the west plaza (Lunette's mirror); talking to him warps you to the arena.
	Arena = {
		name = "The Warlock",
		title = "Keeper of the Pep Arena",
		standAt = Vector3.new(-30, 0, 22), -- stand centre on the ground
		faceToward = Vector3.new(0, 0, 8),
		talkRange = 10,
		greetRange = 16,
		origin = Vector3.new(0, 2000, 0), -- centre of the arena floor's top surface
		warpDelay = 1.0,
		lines = {
			"Welcome, challenger. The stars are watching ✨",
			"Every Pep has a little magic. Show me yours!",
			"Tap fast, tap true, and the arena is yours.",
			"Ah, a brave one. I like brave ones.",
		},
		warpLine = "To the arena! May your taps be swift ✨",
		carryLine = "Set that Pep down in your Lab first, friend.",
	},
	-- Professor Posy's Capsule Lab on the east plaza: crank the Capsule Reactor and a capsule pops
	-- out with a Pep inside, sent straight to a free pad in your Lab. Every tier lists its exact odds
	-- (rarity index -> percent, summing to 100) in the shop, and `pity` guarantees a pull of at
	-- least `pityRarity` after that many misses in a row. `coat` = chance of a special coat
	-- (a weather mutation). The Prism Capsule costs Robux: it is a paid random item, so it is hidden
	-- and refused wherever PolicyService restricts those (MonetizationService.canSellRandom).
	Gacha = {
		name = "Professor Posy",
		title = "Capsule Scientist",
		standAt = Vector3.new(84, 0, 26),
		faceToward = Vector3.new(84, 0, 8),
		talkRange = 10,
		greetRange = 16,
		cooldown = 5.5, -- seconds between openings (the reveal plays meanwhile)
		order = { "bubble", "star", "nova", "prism" },
		tiers = {
			bubble = {
				name = "Bubble Capsule",
				color = Color3.fromRGB(110, 196, 255),
				icon = "rbxassetid://108644229886244",
				cost = 2500,
				odds = { [1] = 52, [2] = 30, [3] = 13, [4] = 4.2, [5] = 0.8 },
				coat = 0.15,
				golden = 0.01,
				pity = 30,
				pityRarity = 4,
			},
			star = {
				name = "Star Capsule",
				color = Color3.fromRGB(255, 196, 70),
				icon = "rbxassetid://75154641302571",
				cost = 30000,
				odds = { [2] = 38, [3] = 38, [4] = 18.5, [5] = 5, [6] = 0.5 },
				coat = 0.3,
				golden = 0.02,
				pity = 25,
				pityRarity = 5,
			},
			nova = {
				name = "Nova Capsule",
				color = Color3.fromRGB(176, 116, 255),
				icon = "rbxassetid://85657432353222",
				cost = 300000,
				odds = { [3] = 40, [4] = 37, [5] = 17.5, [6] = 4.8, [7] = 0.7 },
				coat = 0.5,
				golden = 0.03,
				pity = 20,
				pityRarity = 6,
			},
			prism = {
				name = "Prism Capsule",
				color = Color3.fromRGB(255, 104, 186),
				icon = "rbxassetid://135533552105593",
				product = "PrismCapsule", -- Robux: Monetization.Capsules.PrismCapsule
				odds = { [4] = 52, [5] = 34, [6] = 11, [7] = 2.6, [8] = 0.4 },
				coat = 0.75,
				golden = 0.05,
				pity = 10,
				pityRarity = 6,
			},
		},
		fx = {
			rays = "rbxassetid://136834455181842", -- art/fx/fx_gacharays.png (tools/blender/scientist_kit.py)
			ring = "rbxassetid://110277590189962", -- fx_gacharing.png
			hex = "rbxassetid://105541766514305", -- fx_gachahex.png
			flare = "rbxassetid://117820027971848", -- fx_gachaflare.png
		},
		lines = {
			"Welcome to my Capsule Lab! ✨",
			"Each capsule hides a brand-new Pep. Crank and see!",
			"Science is just magic with notes. Lots of notes!",
			"Ooh, I have a good feeling about this one!",
		},
		fullLine = "Your Lab is full! Free a pad first, then come back ♡",
		carryLine = "Pop that Pep onto a pad first, then we'll crank!",
	},
	-- The Pinktide Fisherman and his pond (FishingService). His Bait & Tackle stand sits on the south-west
	-- plaza; he sells rods and warps you to the Pinktide Pond, a floating island far away. Cast, wait for
	-- a bite, then win the reel game (keep the Pep inside your zone) to catch it: a brand-new Pep goes to a
	-- free pad in your Lab (or is sold for coins if the Lab is full). Every rod's odds are shown.
	--   zone   = width of your catch zone (fraction of the bar)   reel = progress per second inside it
	--   bite   = seconds before a bite (min, max)                  coat / golden = special coat / golden chance
	Fishing = {
		name = "Finn",
		title = "The Pinktide Fisherman",
		standAt = Vector3.new(-86, 0, -32),
		faceToward = Vector3.new(-86, 0, -8),
		talkRange = 10,
		greetRange = 16,
		origin = Vector3.new(800, 2000, 0), -- the pond's centre, at the island's ground level
		pondRadius = 21,
		waterY = -0.7, -- water surface, relative to origin
		islandRadius = 54,
		warpDelay = 0.8,
		castRange = { min = 7, max = 20 },
		drain = 0.16, -- progress lost per second while the Pep is outside your zone
		startProgress = 0.3,
		maxReelSeconds = 40,
		order = { "twig", "starlight", "river", "crimson" },
		rods = {
			twig = {
				name = "Twig Rod",
				desc = "A trusty bamboo starter rod.",
				cost = 0,
				icon = "rbxassetid://137789519685372",
				line = Color3.fromRGB(255, 255, 255),
				zone = 0.24,
				reel = 0.3,
				bite = { 7, 13 },
				coat = 0.05,
				golden = 0.005,
				odds = { [1] = 62, [2] = 28, [3] = 8.5, [4] = 1.4, [5] = 0.1 },
			},
			starlight = {
				name = "Starlight Ribbon Rod",
				desc = "A graceful, magical rod that guides fortunate catches with the power of stars.",
				cost = 25000,
				icon = "rbxassetid://112804146221525",
				line = Color3.fromRGB(255, 150, 205),
				zone = 0.28,
				reel = 0.36,
				bite = { 6, 11 },
				coat = 0.1,
				golden = 0.01,
				odds = { [1] = 40, [2] = 33, [3] = 20, [4] = 6, [5] = 0.9, [6] = 0.1 },
			},
			river = {
				name = "Riverbloom Rod",
				desc = "A nature-blessed rod that harnesses the vitality of rivers and lakes.",
				cost = 250000,
				icon = "rbxassetid://136523813173644",
				line = Color3.fromRGB(120, 225, 230),
				zone = 0.32,
				reel = 0.42,
				bite = { 5, 9 },
				coat = 0.15,
				golden = 0.015,
				odds = { [2] = 35, [3] = 35, [4] = 22, [5] = 6.8, [6] = 1.1, [7] = 0.1 },
			},
			crimson = {
				name = "Crimson Reaver Rod",
				desc = "A bold rod forged for rivalry and legendary hauls.",
				cost = 2500000,
				icon = "rbxassetid://128924689213456",
				line = Color3.fromRGB(235, 60, 70),
				zone = 0.36,
				reel = 0.5,
				bite = { 4, 8 },
				coat = 0.25,
				golden = 0.025,
				odds = { [3] = 35, [4] = 38, [5] = 20, [6] = 6, [7] = 0.9, [8] = 0.1 },
			},
		},
		fx = {
			ripple = "rbxassetid://97304272625038", -- art/fx/fx_pondripple.png (tools/blender/pond_kit.py)
			fall = "rbxassetid://98972901929861",
			petal = "rbxassetid://131268960168215",
			splash = "rbxassetid://122908430955469",
		},
		lines = {
			"Ahoy! The Peps are biting today! 🎣",
			"Patience is the secret ingredient. And a good rod!",
			"I once caught a Pep THIS big. Well... this big.",
			"The pond's sparkly today. That means good luck!",
		},
		warpLine = "To the Pinktide Pond! Tight lines! 🎣",
		carryLine = "Put that Pep down in your Lab first, friend!",
	},
	-- Lirien Astrabel, the Traveling Merchant (MarketService). Her caravan waits on the east plaza; she
	-- drives you to the Starlight Trading Hub, a floating trading city far away. There you can claim one
	-- of the stalls around the crystal fountain and put up to `perStall` of your Peps on it at your own
	-- price; any other player can buy them. A bought Pep hops onto a free pad in the buyer's Lab and the
	-- coins (minus the hub fee) go straight to the seller. Peps on sale stay yours: they don't earn while
	-- on show, can't be stolen, and come home when you take them back (or when you leave the server).
	-- Trade-locked Peps (🔒 in the Pep menu) can't be put on sale or traded for coins.
	Market = {
		name = "Lirien",
		title = "The Traveling Merchant",
		standAt = Vector3.new(86, 0, -34), -- her parked caravan on the east plaza
		faceToward = Vector3.new(86, 0, -8),
		talkRange = 12,
		greetRange = 18,
		origin = Vector3.new(-900, 2000, 0), -- the hub's plaza centre, at ground level
		islandRadius = 96,
		stalls = 12,
		perStall = 4,
		minPrice = 10,
		maxPrice = 1e13,
		fee = 0.05, -- the hub's cut of every sale (shown to both sides)
		buyRange = 16, -- how close to a stall you must be to buy from it
		warpDelay = 0.8,
		-- awning stripe colours, one pair per stall
		stripes = {
			{ Color3.fromRGB(240, 120, 170), Color3.fromRGB(255, 220, 120) },
			{ Color3.fromRGB(160, 200, 255), Color3.fromRGB(255, 248, 240) },
			{ Color3.fromRGB(190, 140, 255), Color3.fromRGB(255, 220, 240) },
			{ Color3.fromRGB(120, 210, 170), Color3.fromRGB(255, 244, 200) },
			{ Color3.fromRGB(255, 160, 110), Color3.fromRGB(255, 236, 200) },
			{ Color3.fromRGB(240, 100, 140), Color3.fromRGB(255, 255, 255) },
		},
		lines = {
			"Welcome, traveler! The Starlight Trading Hub awaits! ✨",
			"Fresh news from the hub: rare Peps are changing hands today!",
			"Every Pep has a story. Some have a price tag too!",
			"Hop aboard! The ponies know the way by heart.",
		},
		warpLine = "All aboard for the Starlight Trading Hub! ✨",
		homeLine = "Back to the plaza? Hop in, friend!",
		carryLine = "Put that Pep down in your Lab first, then we'll ride!",
	},
	-- Pep battles: two Peps fight on the star; the bar is a tap race (taps counted on the server).
	-- The bar runs -1 (left wins) .. +1 (right wins); a side that pushes it all the way wins at once,
	-- otherwise whoever leads when time runs out. Nobody can lose a Pep: winners earn coins.
	Battle = {
		countdown = 3,
		duration = 10,
		step = 0.045, -- bar movement per tap
		maxTapsPerSecond = 14,
		warlockCps = { 5.0, 7.0 }, -- his Pep taps somewhere in this range, wobbling a little
		rewardSeconds = 40, -- a win pays this many seconds of your income...
		minReward = 250, -- ...but never less than this
		loseShare = 0.2, -- the loser still gets this much of the winner's prize
		warlockShare = 0.5, -- battles against the Warlock pay half (no farming him)
		cooldown = 10, -- seconds before you can battle again
	},
	-- Lunette's Thrift Boutique: a little shop far above the map (out of sight). Every player gets
	-- their own rack of one-of-a-kind accessories for their Peps; what you buy leaves the rack and
	-- fresh finds arrive every `restockSeconds`. Coins only, cosmetic only. Accessories go in their
	-- own slot, so a Pep can wear a hat AND an accessory (Pep menu → Style).
	-- kind = the mesh set in ReplicatedStorage.Art.Thrift (<Kind>_A/B/C/Gold/Lens, D<Kind>_… on a
	-- hanger). colors tint A / B / C; lens tints the glasses' lenses.
	Thrift = {
		origin = Vector3.new(0, 1000, 0), -- floor centre of the shop
		size = Vector3.new(56, 16, 40),
		slots = 12, -- 3 racks × 4 hangers
		restockSeconds = 480,
		warpDelay = 1.0, -- Lunette's curtsy before you vanish
		tiers = {
			common = { label = "Pre-loved", weight = 60, color = Color3.fromRGB(150, 215, 255) },
			rare = { label = "Rare find", weight = 30, color = Color3.fromRGB(200, 140, 255) },
			vintage = { label = "Vintage ✨", weight = 10, color = Color3.fromRGB(255, 200, 70) },
		},
		items = {
			{ id = "scarf_berry", kind = "Scarf", name = "Berry Scarf", cost = 400, tier = "common", colors = { Color3.fromRGB(240, 84, 140), Color3.fromRGB(255, 240, 248), Color3.fromRGB(255, 205, 80) } },
			{ id = "scarf_mint", kind = "Scarf", name = "Mint Chip Scarf", cost = 400, tier = "common", colors = { Color3.fromRGB(120, 215, 175), Color3.fromRGB(255, 255, 255), Color3.fromRGB(255, 130, 180) } },
			{ id = "scarf_grape", kind = "Scarf", name = "Grape Soda Scarf", cost = 1800, tier = "rare", colors = { Color3.fromRGB(150, 95, 230), Color3.fromRGB(255, 225, 90), Color3.fromRGB(120, 215, 255) } },
			{ id = "bandana_cherry", kind = "Bandana", name = "Cherry Bandana", cost = 350, tier = "common", colors = { Color3.fromRGB(230, 60, 75), Color3.fromRGB(255, 255, 255) } },
			{ id = "bandana_denim", kind = "Bandana", name = "Denim Bandana", cost = 350, tier = "common", colors = { Color3.fromRGB(80, 125, 205), Color3.fromRGB(255, 255, 255) } },
			{ id = "bandana_lime", kind = "Bandana", name = "Lime Fizz Bandana", cost = 1500, tier = "rare", colors = { Color3.fromRGB(150, 225, 70), Color3.fromRGB(255, 110, 180) } },
			{ id = "bowtie_bubble", kind = "Bowtie", name = "Bubblegum Bow Tie", cost = 300, tier = "common", colors = { Color3.fromRGB(255, 120, 185), Color3.fromRGB(255, 255, 255) } },
			{ id = "bowtie_navy", kind = "Bowtie", name = "Dapper Bow Tie", cost = 1600, tier = "rare", colors = { Color3.fromRGB(45, 60, 120), Color3.fromRGB(255, 205, 70) } },
			{ id = "bowtie_gold", kind = "Bowtie", name = "Golden Gala Bow", cost = 5000, tier = "vintage", colors = { Color3.fromRGB(255, 200, 70), Color3.fromRGB(255, 90, 150) } },
			{ id = "collar_lace", kind = "Collar", name = "Lace Collar", cost = 600, tier = "common", colors = { Color3.fromRGB(255, 244, 236), Color3.fromRGB(255, 120, 175), Color3.fromRGB(255, 255, 255) } },
			{ id = "collar_lilac", kind = "Collar", name = "Lilac Ruffle", cost = 2200, tier = "rare", colors = { Color3.fromRGB(200, 165, 255), Color3.fromRGB(255, 255, 255), Color3.fromRGB(255, 205, 80) } },
			{ id = "lei_tropic", kind = "Lei", name = "Flower Lei", cost = 500, tier = "common", colors = { Color3.fromRGB(255, 120, 180), Color3.fromRGB(255, 255, 255), Color3.fromRGB(255, 210, 70) } },
			{ id = "lei_sunset", kind = "Lei", name = "Sunset Lei", cost = 2000, tier = "rare", colors = { Color3.fromRGB(255, 140, 60), Color3.fromRGB(255, 225, 90), Color3.fromRGB(240, 70, 120) } },
			{ id = "pearls_classic", kind = "Pearls", name = "Pearl Necklace", cost = 2500, tier = "rare", colors = { Color3.fromRGB(255, 248, 238), Color3.fromRGB(255, 120, 170) } },
			{ id = "pearls_rose", kind = "Pearls", name = "Rose Pearls", cost = 6000, tier = "vintage", colors = { Color3.fromRGB(255, 190, 215), Color3.fromRGB(230, 40, 90) } },
			{ id = "cape_bubble", kind = "Cape", name = "Bubble Cape", cost = 800, tier = "common", colors = { Color3.fromRGB(255, 130, 190), Color3.fromRGB(255, 255, 255) } },
			{ id = "cape_hero", kind = "Cape", name = "Hero Cape", cost = 3000, tier = "rare", colors = { Color3.fromRGB(230, 55, 65), Color3.fromRGB(255, 210, 70) } },
			{ id = "cape_starry", kind = "Cape", name = "Starry Night Cape", cost = 8000, tier = "vintage", colors = { Color3.fromRGB(40, 45, 110), Color3.fromRGB(255, 255, 255) } },
			{ id = "shades_star", kind = "Shades", name = "Star Shades", cost = 450, tier = "common", colors = { Color3.fromRGB(255, 110, 180) }, lens = Color3.fromRGB(60, 40, 80) },
			{ id = "shades_gold", kind = "Shades", name = "Superstar Shades", cost = 7000, tier = "vintage", colors = { Color3.fromRGB(255, 205, 70) }, lens = Color3.fromRGB(90, 40, 120) },
			{ id = "hearts_pink", kind = "Hearts", name = "Heart Glasses", cost = 450, tier = "common", colors = { Color3.fromRGB(255, 100, 170) }, lens = Color3.fromRGB(255, 150, 200) },
			{ id = "hearts_red", kind = "Hearts", name = "Crush Glasses", cost = 1800, tier = "rare", colors = { Color3.fromRGB(220, 30, 60) }, lens = Color3.fromRGB(255, 90, 110) },
			{ id = "specs_round", kind = "Specs", name = "Bookworm Specs", cost = 300, tier = "common", colors = { Color3.fromRGB(130, 80, 55) }, lens = Color3.fromRGB(225, 240, 255) },
			{ id = "specs_mint", kind = "Specs", name = "Minty Specs", cost = 1500, tier = "rare", colors = { Color3.fromRGB(100, 210, 170) }, lens = Color3.fromRGB(225, 250, 240) },
		} :: { ThriftItem },
	},
	-- Feeding: spend coins to level a Pep up (Lv1..Lv5), +25% income per level.
	-- Cost = Pep's belt price × costMult × current level. Folding makes a fresh Lv1 Pep.
	Feed = { maxLevel = 5, perLevel = 0.25, costMult = 0.6 },
	-- Daily visits: one gift per day you play, a 7-day cycle that NEVER resets if you miss days.
	Login = {
		{ kind = "coins", seconds = 60, min = 100 },
		{ kind = "coins", seconds = 120, min = 250 },
		{ kind = "coins", seconds = 180, min = 500 },
		{ kind = "coins", seconds = 240, min = 800 },
		{ kind = "coins", seconds = 300, min = 1200 },
		{ kind = "coins", seconds = 450, min = 2000 },
		{ kind = "pep", luck = 8 },
	},
	GlobalBoard = { storeName = "AllTimeEarned_v1", refresh = 120, size = 8 },
	-- Hat Wardrobe (coins, cosmetic only): buy once, put on any of your Peps from the Pep menu.
	-- Crown and halo are NOT for sale — they stay a flex that only rare Peps are born with.
	HatShop = {
		{ id = "party", name = "Party Hat", icon = "🥳", cost = 300 },
		{ id = "bow", name = "Big Bow", icon = "🎀", cost = 300 },
		{ id = "flower", name = "Daisy", icon = "🌼", cost = 600 },
		{ id = "beanie", name = "Snow Beanie", icon = "🧶", cost = 1200 },
		{ id = "headphones", name = "Headphones", icon = "🎧", cost = 2500 },
		{ id = "tophat", name = "Top Hat", icon = "🎩", cost = 4000 },
		{ id = "propeller", name = "Propeller Cap", icon = "🚁", cost = 6000 },
		{ id = "antenna", name = "Bloop Antennae", icon = "📡", cost = 9000 },
	},
	-- Redeemable codes (case-insensitive). Post them on your game page / community yourself —
	-- the game never shows links (CLAUDE.md rule 4). `expires` = os.time() seconds, nil = never.
	Codes = {
		PEPLAUNCH = { coins = 500, note = "Launch gift" },
		BUBBLES = { coins = 1500, note = "Bubble bonus" },
		FOLDME = { pepLuck = 3, note = "A free coated Pep" },
	} :: { [string]: { coins: number?, pepLuck: number?, note: string, expires: number? } },
	-- Roblox group bonus: set id to your group's id to turn it on (0 = hidden).
	Group = { id = 0, bonus = 0.1 },
	-- Daily Lab Tasks: the same 3 for everyone each day (kids compare them), coins only.
	Tasks = {
		perDay = 3,
		pool = {
			{ id = "grab", stat = "grabs", goal = 5, text = "Grab 5 Peps", icon = "✋" },
			{ id = "bank", stat = "banks", goal = 8, text = "Bank 8 Peps", icon = "🏠" },
			{ id = "collect", stat = "collects", goal = 10, text = "Collect coins 10 times", icon = "💰" },
			{ id = "steal", stat = "steals", goal = 1, text = "Steal a Pep", icon = "🦹" },
			{ id = "fold", stat = "folds", goal = 1, text = "Fold 2 Peps together", icon = "🌀" },
			{ id = "tug", stat = "tugWins", goal = 1, text = "Win a tug-of-war", icon = "🔗" },
			{ id = "burp", stat = "burps", goal = 3, text = "Make the Ribosome burp 3 times", icon = "🫧" },
			{ id = "bounce", stat = "bounces", goal = 5, text = "Bounce on 5 bounce pads", icon = "🟣" },
			{ id = "tower", stat = "towers", goal = 1, text = "Ring the Candy Tower bell", icon = "🔔" },
			{ id = "fish", stat = "fishCaught", goal = 3, text = "Catch 3 Peps at the Pinktide Pond", icon = "🎣" },
		},
		rewardSeconds = 240, -- reward = this many seconds of your income...
		rewardMin = 150, -- ...but never less than this
	},
	-- Playtime gifts (this session). Free, never sold, timers are real elapsed play time.
	Gifts = {
		{ minutes = 1, kind = "coins", seconds = 60, min = 60 },
		{ minutes = 4, kind = "coins", seconds = 120, min = 150 },
		{ minutes = 8, kind = "pep", luck = 3 },
		{ minutes = 15, kind = "coins", seconds = 300, min = 600 },
		{ minutes = 25, kind = "pep", luck = 6 },
		{ minutes = 40, kind = "coins", seconds = 600, min = 2000 },
		{ minutes = 60, kind = "spin" }, -- a bonus Lucky Wheel spin
	},
	-- Simulator bonuses (BonusService), all free and never sold:
	--  * the Lucky Wheel on the west plaza: one free spin a day, plus bonus spins from gifts. Odds are
	--    the segment weights below (shown on the wheel's panel). Capsule prizes become free capsules to
	--    open at Professor Posy's stand.
	--  * the two plaza gumball machines: a free gumball every `cooldown` seconds each (coins, sometimes
	--    a Sugar Rush), like the timed dispensers of the big simulators.
	--  * boosts: Sugar Rush (x2 coins) and Coin Magnet (coins collect themselves). They only count down
	--    while you're in the game, and stack up to `maxBoostSeconds`.
	Bonus = {
		wheel = {
			name = "Lucky Wheel",
			standAt = Vector3.new(-84, 0, 28),
			faceToward = Vector3.new(-84, 0, 8),
			talkRange = 12,
			spinSeconds = 5.5,
			bulbRadius = 5.35, -- WheelKit BULB_R (tools/blender/wheel_kit.py)
			labelRadius = 2.85, -- where each prize picture sits on its segment
			-- 8 segments, clockwise from the top (the pointer); weight = chance out of the total (100)
			prizes = {
				{ kind = "coins", seconds = 300, min = 500, weight = 20 },
				{ kind = "boost", boost = "sugar", minutes = 10, weight = 15 },
				{ kind = "coins", seconds = 900, min = 1500, weight = 16 },
				{ kind = "boost", boost = "magnet", minutes = 10, weight = 12 },
				{ kind = "capsule", tier = "bubble", weight = 14 },
				{ kind = "coins", seconds = 2700, min = 5000, weight = 10 },
				{ kind = "boost", boost = "sugar", minutes = 20, weight = 9 },
				{ kind = "capsule", tier = "star", weight = 4 },
			},
		},
		dispenser = { cooldown = 7200, seconds = 180, min = 300, sugarChance = 0.3, sugarMinutes = 5, range = 10 },
		boosts = {
			sugar = { name = "Sugar Rush", desc = "x2 coins", icon = "rbxassetid://86866412147923", color = Color3.fromRGB(255, 120, 178) },
			magnet = { name = "Coin Magnet", desc = "coins collect themselves", icon = "rbxassetid://114547340745986", color = Color3.fromRGB(255, 92, 120) },
		},
		maxBoostSeconds = 7200,
		icons = { spin = "rbxassetid://81344579062061", gumball = "rbxassetid://127471615954654" }, -- art/ui/bonus_*.png
	},
	-- Playing with friends: income boost per Roblox friend in this server.
	FriendBoost = { perFriend = 0.1, max = 0.3 },
	Burp = { cooldown = 10, luck = 1.5 },
	Carry = {
		baseWalkSpeed = 16,
		speedMult = 0.85, -- carrying = 15% slower
		grabRange = 10,
		rangeSlack = 2.5, -- latency tolerance on top of grabRange
		bankRange = 6,
		autoBankDelay = 2.5, -- inside your Lab this long = auto-bank on first free pad
		maxThiefSpeed = 16 * 1.4, -- anti-teleport: a steal can't be banked faster than this allows
	},
	Tug = {
		duration = 5,
		step = 0.065, -- bar movement per tap (bar runs -1..1)
		maxTapsPerSecond = 14,
		triggerRange = 6,
		pairCooldown = 8,
		winnerImmunity = 5,
		winnerBoost = 1.35,
		boostDuration = 3,
	},
	Membrane = {
		cooldown = 30,
		levels = {
			{ lock = 60, cost = 0, name = "Bubble" },
			{ lock = 75, cost = 2500, name = "Jelly Spikes" },
			{ lock = 90, cost = 15000, name = "Googly Eyes" },
			{ lock = 105, cost = 80000, name = "Guard Pep" },
			{ lock = 120, cost = 400000, name = "Rainbow" },
		},
	},
	Pads = {
		base = 8,
		perUpgrade = 2,
		upgradeCosts = { 600, 4000, 20000, 100000 },
		passBonus = 8,
		max = 24,
	},
	TrapOrder = { "bounce", "slime", "sticky" },
	Traps = {
		bounce = { name = "Bounce Pad", icon = "🟣", cost = 1500 },
		slime = { name = "Slide Slime", icon = "🟢", cost = 3500 },
		sticky = { name = "Sticky Gel", icon = "🟡", cost = 8000 },
	},
	Evolve = {
		baseCost = 50000,
		costGrowth = 4,
		multPerEvolve = 0.5,
	},
	Economy = {
		tick = 1,
		offlineCap = 1800,
		offlineRate = 0.5,
		sellRate = 0.5,
		pepOfDayEvery = 5,
		autoCollectInterval = 5,
		missingYouHours = 20,
	},
	Fold = {
		showSeconds = 4, -- gather -> helix -> compress -> implode needs the extra beat
		revealSeconds = 2.5,
		slotTimeout = 45,
		maxChain = 10,
		maxRarity = 7, -- folding two equal rarities steps up, but never into Secret
		foldIncomeBonus = 1.5,
		duoIncomeBonus = 1.2,
	},
	Monetization = {
		-- Fill ids in after creating the passes / products on the Creator Dashboard (see
		-- docs/COMPLIANCE.md for the setup list). id = 0 shows "Soon" in the 💎 Robux shop.
		-- `price` is only the SUGGESTED price for the dashboard; the shop always shows the live
		-- price Roblox returns. Rules (CLAUDE.md): cosmetics + convenience only, nothing that
		-- decides fights, paid random items only with odds shown (Capsules), no countdown/"last chance" copy.
		GamePasses = {
			DoubleCoins = { id = 0, price = 199, name = "2× Coins", icon = "💰", desc = "Every Pep earns double coins, forever." },
			ExtraPads = { id = 0, price = 99, name = "+8 Lab Pads", icon = "🧪", desc = "8 more pads in your Lab." },
			AutoCollect = { id = 0, price = 149, name = "Auto-Collect", icon = "🧲", desc = "Coins collect themselves every 5 s." },
			VIP = { id = 0, price = 199, name = "VIP", icon = "⭐", desc = "Gold VIP tag + a ⭐ next to your name on Top Labs." },
			RainbowTrail = { id = 0, price = 99, name = "Rainbow Trail", icon = "🌈", desc = "A sparkly rainbow trail follows you. Looks only." },
			GoldBubble = { id = 0, price = 149, name = "Golden Bubble", icon = "🫧", desc = "Your Lab's lock bubble shines gold. Looks only." },
		},
		PassOrder = { "DoubleCoins", "ExtraPads", "AutoCollect", "VIP", "RainbowTrail", "GoldBubble" },
		-- Coin packs (consumable developer products). Fixed, shown amounts — never random.
		-- Amount = this many minutes of your current income, but never less than `min`.
		Products = {
			CoinsSmall = { id = 0, price = 49, name = "Coin Pouch", icon = "💰", minutes = 15, min = 1000 },
			CoinsMedium = { id = 0, price = 129, name = "Coin Bag", icon = "💰", minutes = 45, min = 5000 },
			CoinsLarge = { id = 0, price = 349, name = "Coin Chest", icon = "🧰", minutes = 180, min = 25000 },
		},
		ProductOrder = { "CoinsSmall", "CoinsMedium", "CoinsLarge" },
		-- Sold at Professor Posy's stand, not in the 💎 shop. A paid random item: its odds are shown
		-- before you buy, and it is hidden + refused where PolicyService restricts paid random items.
		-- A bought capsule is banked first, so a full Lab never loses it.
		Capsules = {
			PrismCapsule = { id = 0, price = 99, name = "Prism Capsule", icon = "🔮", capsule = "prism", random = true },
		},
		DevProducts = {} :: { [number]: { name: string, random: boolean } },
		-- Paid random items exist (Capsules above): odds shown, PolicyService honoured.
		HasPaidRandomItems = true,
	},

	SaveKey = "StealAPeptide_v1",
	AutosaveInterval = 60,
	MaxPepNameLength = 20,
}

local thriftById: { [string]: ThriftItem } = {}
for _, item in GameConfig.Thrift.items do
	thriftById[item.id] = item
end

-- A Thrift Boutique accessory by id (nil for anything unknown, e.g. a stale save).
function GameConfig.thriftItem(id: any): ThriftItem?
	return if type(id) == "string" then thriftById[id] else nil
end

return GameConfig
