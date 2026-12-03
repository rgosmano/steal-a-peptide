--!strict
-- DataService: ProfileStore-style session locking on top of plain DataStores.
--  * Load claims a lock {job, time}. If another server holds a fresh lock we wait and retry
--    (that server saves + releases on leave). After ~25 s we take the lock over (stale server).
--  * Saves only write while WE own the lock -> no rejoin dupes / no clobbering.
--  * If DataStores are unavailable (Studio without API access) the player gets fresh in-memory
--    data and nothing is saved, so real data is never overwritten by a failed load.
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local Types = require(Shared.Types)

type Profile = {
	data: Types.PlayerData,
	ready: boolean,
	noSave: boolean,
	saving: boolean,
	released: boolean,
}

local DataService = {}
local S: any
local store: DataStore? = nil
local canSave = true
local profiles: { [Player]: Profile } = {}
local LOCK_TIMEOUT = 1800
local MAX_ATTEMPTS = 6

local function defaultData(): Types.PlayerData
	return {
		version = 1,
		coins = Config.StartCoins,
		uncollected = 0,
		peps = {},
		foldex = {},
		rarities = {},
		evolves = 0,
		membraneLevel = 1,
		padLevel = 0,
		trap = nil,
		lastSeen = 0,
		collectCount = 0,
		firstGrabDone = false,
		receipts = {},
		stats = { grabs = 0, steals = 0, folds = 0, tugWins = 0, robbed = 0, banks = 0, collects = 0, burps = 0, bounces = 0, towers = 0, battleWins = 0, fishCaught = 0 },
		tasks = { day = 0, progress = {}, claimed = {} },
		index = {},
		wand = false,
		buddyId = "",
		towerDay = 0,
		earned = 0,
		floor2 = false,
		floor3 = false,
		gacha = { pity = {}, bank = 0, opened = 0, free = {} },
		bonus = { spinDay = 0, spins = 0, dispense = {}, boosts = {} },
		fishing = { rods = { twig = true }, rod = "twig", best = 0 },
		alarm = false,
		turrets = 0,
		loginLast = 0,
		loginCount = 0,
		hats = {},
		accs = {},
		codes = {},
	}
end

local function reconcile(d: any): Types.PlayerData
	local def = defaultData() :: any
	if type(d) ~= "table" then
		return def
	end
	for k, v in def do
		if d[k] == nil or type(d[k]) ~= type(v) then
			d[k] = v
		end
	end
	for k, v in def.stats do
		if type(d.stats[k]) ~= "number" then
			d.stats[k] = v
		end
	end
	local cleanIndex = {}
	for k, v in d.index do
		if type(k) == "string" and v == true and #k <= 20 then
			cleanIndex[k] = true
		end
	end
	d.index = cleanIndex
	local cleanAccs = {}
	for k, v in d.accs do
		if v == true and Config.thriftItem(k) then
			cleanAccs[k] = true
		end
	end
	d.accs = cleanAccs
	local t = d.tasks
	if type(t.day) ~= "number" or type(t.progress) ~= "table" or type(t.claimed) ~= "table" then
		d.tasks = def.tasks
	else
		for i = 1, Config.Tasks.perDay do
			t.progress[i] = math.max(0, math.floor(tonumber(t.progress[i]) or 0))
			t.claimed[i] = t.claimed[i] == true
		end
	end
	local g = d.gacha
	local cleanPity = {}
	if type(g.pity) == "table" then
		for id, n in g.pity do
			if type(id) == "string" and Config.Gacha.tiers[id] and type(n) == "number" then
				cleanPity[id] = math.clamp(math.floor(n), 0, 1000)
			end
		end
	end
	g.pity = cleanPity
	g.bank = math.clamp(math.floor(tonumber(g.bank) or 0), 0, 1000)
	g.opened = math.max(0, math.floor(tonumber(g.opened) or 0))
	local cleanFree = {}
	if type(g.free) == "table" then
		for id, n in g.free do
			if type(id) == "string" and Config.Gacha.tiers[id] and type(n) == "number" and n >= 1 then
				cleanFree[id] = math.clamp(math.floor(n), 0, 1000)
			end
		end
	end
	g.free = cleanFree
	local b = d.bonus
	b.spinDay = math.max(0, math.floor(tonumber(b.spinDay) or 0))
	b.spins = math.clamp(math.floor(tonumber(b.spins) or 0), 0, 1000)
	local cleanDispense, cleanBoosts = {}, {}
	if type(b.dispense) == "table" then
		for id, t in b.dispense do
			if type(id) == "string" and #id <= 8 and type(t) == "number" then
				cleanDispense[id] = t
			end
		end
	end
	if type(b.boosts) == "table" then
		for id, s in b.boosts do
			if type(id) == "string" and Config.Bonus.boosts[id] and type(s) == "number" and s > 0 then
				cleanBoosts[id] = math.min(s, Config.Bonus.maxBoostSeconds)
			end
		end
	end
	b.dispense, b.boosts = cleanDispense, cleanBoosts
	local fsh = d.fishing
	local cleanRods = { twig = true }
	if type(fsh.rods) == "table" then
		for id, v in fsh.rods do
			if v == true and type(id) == "string" and Config.Fishing.rods[id] then
				cleanRods[id] = true
			end
		end
	end
	fsh.rods = cleanRods
	if type(fsh.rod) ~= "string" or not cleanRods[fsh.rod] then
		fsh.rod = "twig"
	end
	fsh.best = math.clamp(math.floor(tonumber(fsh.best) or 0), 0, #Config.Rarities)
	local clean = {}
	for _, raw in d.peps do
		local p = S.ConfigService.sanitizePep(raw)
		if p then
			table.insert(clean, p)
		end
	end
	d.peps = clean
	d.coins = math.max(0, math.floor(tonumber(d.coins) or 0))
	d.membraneLevel = math.clamp(math.floor(d.membraneLevel), 1, #Config.Membrane.levels)
	d.padLevel = math.clamp(math.floor(d.padLevel), 0, #Config.Pads.upgradeCosts)
	d.turrets = math.clamp(math.floor(d.turrets), 0, #Config.Defense.turretCosts)
	d.earned = math.max(0, d.earned, d.coins) -- old saves: at least what you hold now
	if d.trap ~= nil and not Config.Traps[d.trap] then
		d.trap = nil
	end
	return d
end

local function keyFor(player: Player): string
	return "p_" .. player.UserId
end

function DataService.init(services)
	S = services
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(Config.SaveKey)
	end)
	if ok then
		store = result
	else
		canSave = false
		warn("[DataService] DataStores unavailable; running without saves:", result)
	end
end

-- Yields. Returns nil if the player left while loading.
function DataService.load(player: Player): Types.PlayerData?
	local profile: Profile = { data = defaultData(), ready = false, noSave = true, saving = false, released = false }
	if canSave and store then
		local key = keyFor(player)
		for attempt = 1, MAX_ATTEMPTS do
			local status = "error"
			local loaded: any = nil
			local ok, err = pcall(function()
				(store :: DataStore):UpdateAsync(key, function(old: any)
					local now = os.time()
					if
						type(old) == "table"
						and type(old.lock) == "table"
						and old.lock.job ~= game.JobId
						and now - (tonumber(old.lock.time) or 0) < LOCK_TIMEOUT
						and attempt < MAX_ATTEMPTS
					then
						status = "locked"
						return nil -- cancel the write; someone else owns the session
					end
					loaded = if type(old) == "table" and old.data ~= nil then old.data else defaultData()
					status = "ok"
					return { data = loaded, lock = { job = game.JobId, time = now } }
				end)
			end)
			if ok and status == "ok" then
				profile.data = reconcile(loaded)
				profile.noSave = false
				break
			end
			if not ok then
				warn("[DataService] load error:", err)
				local msg = tostring(err)
				if string.find(msg, "StudioAccessToApisNotAllowed") or string.find(msg, "403") then
					canSave = false
					break
				end
			end
			if not player.Parent then
				return nil
			end
			task.wait(if attempt < 3 then 3 else 6)
		end
	end
	if not player.Parent then
		if not profile.noSave then
			DataService._release(player, profile)
		end
		return nil
	end
	profiles[player] = profile
	if profile.noSave then
		player:SetAttribute("SavingOff", true)
	end
	return profile.data
end

function DataService.get(player: Player): Types.PlayerData?
	local p = profiles[player]
	return if p then p.data else nil
end

function DataService.isReady(player: Player): boolean
	local p = profiles[player]
	return p ~= nil and p.ready
end

function DataService.markReady(player: Player)
	local p = profiles[player]
	if p then
		p.ready = true
	end
end

local function deepCopy(t: any): any
	if type(t) ~= "table" then
		return t
	end
	local c = {}
	for k, v in t do
		c[k] = deepCopy(v)
	end
	return c
end

-- Snapshot is taken synchronously (before any yield) so callers can destroy Peps right after.
function DataService.save(player: Player, release: boolean)
	local profile = profiles[player]
	if not profile or profile.released then
		return
	end
	if profile.ready then
		profile.data.peps = S.PepService.snapshot(player)
	end
	profile.data.lastSeen = os.time()
	if profile.noSave or not canSave or not store then
		if release then
			profile.released = true
		end
		return
	end
	local payload = deepCopy(profile.data)
	if release then
		profile.released = true
	end
	DataService._write(player, payload, release)
end

function DataService._write(player: Player, payload: any, release: boolean)
	local key = keyFor(player)
	local ok, err = pcall(function()
		(store :: DataStore):UpdateAsync(key, function(old: any)
			if type(old) == "table" and type(old.lock) == "table" and old.lock.job ~= game.JobId then
				return nil -- another server took over; never clobber its data
			end
			return { data = payload, lock = if release then nil else { job = game.JobId, time = os.time() } }
		end)
	end)
	if not ok then
		warn("[DataService] save failed for", player.UserId, err)
	end
end

function DataService._release(player: Player, _profile: Profile)
	if not store then
		return
	end
	pcall(function()
		(store :: DataStore):UpdateAsync(keyFor(player), function(old: any)
			if type(old) == "table" and type(old.lock) == "table" and old.lock.job == game.JobId then
				old.lock = nil
				return old
			end
			return nil
		end)
	end)
end

function DataService.forget(player: Player)
	profiles[player] = nil
end

function DataService.start()
	task.spawn(function()
		while true do
			task.wait(Config.AutosaveInterval)
			for player, profile in profiles do
				if profile.ready and not profile.released then
					task.spawn(DataService.save, player, false)
				end
			end
		end
	end)

	game:BindToClose(function()
		local pending = 0
		for _, player in Players:GetPlayers() do
			if profiles[player] and not profiles[player].released then
				pending += 1
				task.spawn(function()
					DataService.save(player, true)
					pending -= 1
				end)
			end
		end
		local t0 = os.clock()
		while pending > 0 and os.clock() - t0 < 25 do
			task.wait(0.2)
		end
	end)
end

return DataService
