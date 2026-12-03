--!strict
-- Shared data shapes. Everything here must stay DataStore-serializable (no Instances, no Color3).

export type PepData = {
	id: string,
	rarity: number, -- 1..6 (index into GameConfig.Rarities)
	chain: number, -- number of beads, 2..10
	colors: { number }, -- bead color indices into GameConfig.BeadColors
	shape: string, -- "chain" or a GameConfig.Shapes id
	hat: string?,
	name: string?, -- already TextService-filtered
	golden: boolean?,
	duo: boolean?,
	mut: string?, -- GameConfig.Mutations id ("frost" | "lava" | "rainbow" | "galaxy")
	lvl: number?, -- feeding level 1..Config.Feed.maxLevel (nil = 1)
	bornHat: string?, -- the hat it was born with, so it can always put it back on
	acc: string?, -- Thrift Boutique accessory id (GameConfig.Thrift.items), worn as well as a hat
	locked: boolean?, -- trade lock: can't be put on sale at the Trading Hub or traded for coins
	pad: number?, -- saved pad index
}

export type Stats = {
	grabs: number,
	steals: number,
	folds: number,
	tugWins: number,
	robbed: number,
	banks: number,
	collects: number,
	burps: number,
	bounces: number,
	towers: number, -- days the Candy Tower bell was rung
	battleWins: number, -- Pep Battle Arena wins
	fishCaught: number, -- Peps caught at the Pinktide Pond
}

-- Daily Lab Tasks: progress counts from the moment the day's tasks were handed out.
export type TaskState = {
	day: number, -- os.time() // 86400 when these were assigned
	progress: { number },
	claimed: { boolean },
}

export type PlayerData = {
	version: number,
	coins: number,
	uncollected: number,
	peps: { PepData },
	foldex: { [string]: boolean }, -- shape id -> discovered
	rarities: { [string]: boolean }, -- tostring(rarity) -> ever owned
	evolves: number,
	membraneLevel: number,
	padLevel: number,
	trap: string?,
	lastSeen: number,
	collectCount: number,
	firstGrabDone: boolean,
	receipts: { string },
	stats: Stats,
	tasks: TaskState,
	index: { [string]: boolean }, -- "<rarity>:<coat id or plain>" -> ever owned
	wand: boolean, -- owns the Bubble Wand
	buddyId: string, -- Pep id that follows you around ("" = none)
	towerDay: number, -- os.time() // 86400 of the last Candy Tower prize
	earned: number, -- lifetime coins earned (never decreases)
	floor2: boolean, -- bought the Roof Deck (pads 25–36)
	floor3: boolean, -- bought the Sky Loft (pads 37–48)
	gacha: { pity: { [string]: number }, bank: number, opened: number, free: { [string]: number } }, -- capsule misses per tier, banked Prism Capsules, total opened, free capsules won
	bonus: { spinDay: number, spins: number, dispense: { [string]: number }, boosts: { [string]: number } }, -- Lucky Wheel day + bonus spins, gumball machine next-ready times (os.time), boost seconds left
	fishing: { rods: { [string]: boolean }, rod: string, best: number }, -- rods owned, rod in hand, best rarity caught
	alarm: boolean,
	turrets: number, -- 0..#Config.Defense.turretCosts
	loginLast: number, -- day number of the last daily-visit gift
	loginCount: number, -- total days visited (the 7-day cycle never resets)
	hats: { [string]: boolean }, -- Hat Wardrobe purchases
	accs: { [string]: boolean }, -- Thrift Boutique accessories owned
	codes: { [string]: boolean }, -- redeemed codes
}

return {}
