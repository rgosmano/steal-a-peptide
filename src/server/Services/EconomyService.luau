--!strict
-- EconomyService: 1 s income tick, collect plate, coin spending, purchases dispatch, client sync.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local Format = require(Shared.Util.Format)
local PepMath = require(Shared.Util.PepMath)
local RateLimiter = require(Shared.Util.RateLimiter)
local Remotes = require(Shared.Util.Remotes)

local EconomyService = {}
local S: any
local notifyRemote: RemoteEvent
local syncRemote: RemoteEvent
local fx: RemoteEvent
local purchaseLimiter = RateLimiter.new(3, 4)
local collectDebounce: { [Player]: number } = {}
local collectEma: { [Player]: number } = {}
local lastAutoCollect: { [Player]: number } = {}

function EconomyService.init(services)
	S = services
	notifyRemote = Remotes.get("Notify")
	syncRemote = Remotes.get("DataSync")
	fx = Remotes.get("Fx")
end

function EconomyService.notify(player: Player, text: string, kind: string?)
	notifyRemote:FireClient(player, text, kind or "info")
end

function EconomyService.coins(player: Player): number
	local d = S.DataService.get(player)
	return if d then d.coins else 0
end

function EconomyService.addCoins(player: Player, amount: number)
	local d = S.DataService.get(player)
	if not d then
		return
	end
	d.coins = math.max(0, math.floor(d.coins + amount))
	if amount > 0 then
		d.earned += math.floor(amount)
	end
	local ls = player:FindFirstChild("leaderstats")
	local v = ls and ls:FindFirstChild("Coins")
	if v then
		(v :: IntValue).Value = d.coins
	end
end

function EconomyService.spend(player: Player, amount: number): boolean
	local d = S.DataService.get(player)
	if not d or amount < 0 or d.coins < amount then
		return false
	end
	EconomyService.addCoins(player, -amount)
	return true
end

-- Admin event: everyone's income × mult for a while (shown to clients via Workspace attributes).
function EconomyService.setEventCoins(mult: number, seconds: number)
	Workspace:SetAttribute("EventCoinsMult", mult)
	Workspace:SetAttribute("EventCoinsUntil", Workspace:GetServerTimeNow() + seconds)
	for _, p in Players:GetPlayers() do
		EconomyService.sync(p)
	end
	task.delay(seconds + 0.1, function()
		for _, p in Players:GetPlayers() do
			EconomyService.sync(p)
		end
	end)
end

function EconomyService.eventMult(): number
	local untilT = Workspace:GetAttribute("EventCoinsUntil")
	if type(untilT) == "number" and Workspace:GetServerTimeNow() < untilT then
		return tonumber(Workspace:GetAttribute("EventCoinsMult")) or 1
	end
	return 1
end

function EconomyService.incomePerSecond(player: Player): number
	local d = S.DataService.get(player)
	local plot = S.PlotService.get(player)
	if not d or not plot then
		return 0
	end
	local total = 0
	for _, rec in S.PepService.byOwner(player.UserId) do
		if rec.state == "Pad" and rec.plotIndex == plot.index then
			total += PepMath.income(rec.data)
		end
	end
	return total
		* EconomyService.eventMult()
		* PepMath.multiplier(d.evolves)
		* (1 + S.QuestService.friendBoost(player) + S.IndexService.bonus(player) + S.WardrobeService.groupBonus(player))
		* S.MonetizationService.incomeMult(player)
		* S.BonusService.incomeMult(player)
end

function EconomyService.setupPlayer(player: Player, data: any)
	local ls = Instance.new("Folder")
	ls.Name = "leaderstats"
	local coins = Instance.new("IntValue")
	coins.Name = "Coins"
	coins.Value = data.coins
	coins.Parent = ls
	ls.Parent = player
end

-- Offline earnings (capped, half rate) are framed as a gift, never as "you missed out".
function EconomyService.grantOffline(player: Player, data: any)
	if data.lastSeen <= 0 then
		return
	end
	local away = math.min(os.time() - data.lastSeen, Config.Economy.offlineCap)
	if away < 60 then
		return
	end
	local gift = math.floor(EconomyService.incomePerSecond(player) * away * Config.Economy.offlineRate)
	if gift > 0 then
		data.uncollected += gift
		EconomyService.notify(player, `Your Peps saved 💰{Format.abbrev(gift)} while you were away! Step on the gold plate.`, "good")
	end
end

function EconomyService.collect(player: Player, auto: boolean?)
	local d = S.DataService.get(player)
	local plot = S.PlotService.get(player)
	if not d or not plot then
		return
	end
	local amount = math.floor(d.uncollected)
	if amount <= 0 then
		return
	end
	d.uncollected -= amount
	EconomyService.addCoins(player, amount)
	d.collectCount += 1
	plot.collectLabel.Text = "0"
	S.QuestService.bump(player, "collects", 1, true)

	local ema = collectEma[player] or amount
	local big = amount > ema * 10 and ema > 0 and amount > 50
	collectEma[player] = ema * 0.7 + amount * 0.3

	local padPositions = {}
	for _, rec in S.PepService.byOwner(player.UserId) do
		if rec.state == "Pad" then
			table.insert(padPositions, rec.root.Position)
		end
	end
	fx:FireClient(player, "Collect", { amount = amount, from = padPositions, plate = plot.collectPlate.Position, big = big, auto = auto == true })

	-- "Pep of the Day": every 5th collect a pad Pep does a celebration dance everyone can see
	if not auto and d.collectCount % Config.Economy.pepOfDayEvery == 0 then
		local mine = {}
		for _, rec in S.PepService.byOwner(player.UserId) do
			if rec.state == "Pad" then
				table.insert(mine, rec)
			end
		end
		if #mine > 0 then
			local pick = mine[S.ConfigService.rng:NextInteger(1, #mine)]
			fx:FireAllClients("PepOfDay", { pepId = pick.data.id, ownerName = player.DisplayName })
		end
	end
	EconomyService.sync(player)
end

function EconomyService.sync(player: Player)
	local d = S.DataService.get(player)
	if not d then
		return
	end
	local plot = S.PlotService.get(player)
	local nextPad = PepMath.padUpgradeCost(d.padLevel)
	local nextMem = Config.Membrane.levels[d.membraneLevel + 1]
	syncRemote:FireClient(player, {
		coins = d.coins,
		incomePerSecond = EconomyService.incomePerSecond(player),
		multiplier = PepMath.multiplier(d.evolves),
		evolves = d.evolves,
		evolveCost = PepMath.evolveCost(d.evolves),
		padCount = S.PlotService.padCount(player),
		padUpgradeCost = nextPad,
		membraneLevel = d.membraneLevel,
		membraneNextCost = if nextMem then nextMem.cost else nil,
		lockSeconds = PepMath.lockSeconds(d.membraneLevel),
		trap = d.trap,
		foldex = d.foldex,
		rarities = d.rarities,
		plotIndex = if plot then plot.index else 0,
		firstGrabDone = d.firstGrabDone,
		collectCount = d.collectCount,
		passes = S.MonetizationService.ownedList(player),
		policy = S.MonetizationService.clientPolicy(player),
		savingOff = player:GetAttribute("SavingOff") == true,
		stats = d.stats,
		friendBoost = S.QuestService.friendBoost(player),
		tasks = S.QuestService.clientTasks(player),
		gifts = S.QuestService.clientGifts(player),
		index = d.index,
		indexBonus = S.IndexService.bonus(player),
		wand = d.wand,
		buddyId = d.buddyId,
		floor1Pads = S.PlotService.floor1Count(player),
		floor2 = d.floor2,
		floor3 = d.floor3,
		gacha = { pity = d.gacha.pity, bank = d.gacha.bank, opened = d.gacha.opened, free = d.gacha.free },
		bonus = S.BonusService.clientState(player),
		fishing = { rods = d.fishing.rods, rod = d.fishing.rod, best = d.fishing.best },
		earned = d.earned,
		alarm = d.alarm,
		turrets = d.turrets,
		login = S.QuestService.clientLogin(player),
		hats = S.WardrobeService.clientHats(player),
		accs = S.ThriftService.clientAccs(player),
		groupBonus = S.WardrobeService.groupBonus(player),
		towerDone = d.towerDay == os.time() // 86400,
	})
end

local function onPurchase(player: Player, kind: any)
	if type(kind) ~= "string" or #kind > 40 or not purchaseLimiter:check(player) then
		return
	end
	if not S.DataService.isReady(player) then
		return
	end
	if kind == "membrane" then
		S.MembraneService.upgrade(player)
	elseif kind == "pads" then
		S.PlotService.upgradePads(player)
	elseif string.sub(kind, 1, 5) == "trap:" then
		S.TrapService.buyLabTrap(player, string.sub(kind, 6))
	elseif kind == "wand" then
		S.WandService.buy(player)
	elseif string.sub(kind, 1, 4) == "hat:" then
		S.WardrobeService.buyHat(player, string.sub(kind, 5))
	elseif string.sub(kind, 1, 8) == "defense:" then
		S.DefenseService.buy(player, string.sub(kind, 9))
	elseif kind == "evolve" then
		S.EvolveService.evolve(player)
	elseif string.sub(kind, 1, 5) == "pass:" then
		S.MonetizationService.promptPass(player, string.sub(kind, 6))
	elseif string.sub(kind, 1, 8) == "product:" then
		S.MonetizationService.promptProduct(player, string.sub(kind, 9))
	end
end

function EconomyService.start()
	Remotes.get("Purchase").OnServerEvent:Connect(onPurchase)

	-- Studio-only test hook: Workspace attribute DebugGiveCoins = 5000 gives everyone that many coins.
	if game:GetService("RunService"):IsStudio() then
		Workspace:GetAttributeChangedSignal("DebugGiveCoins"):Connect(function()
			local n = Workspace:GetAttribute("DebugGiveCoins")
			if type(n) == "number" and n > 0 then
				for _, p in Players:GetPlayers() do
					EconomyService.addCoins(p, n)
					EconomyService.sync(p)
				end
			end
		end)
	end

	-- Collect plates: stepping on your own plate collects.
	for _, plot in S.PlotService.all() do
		plot.collectPlate.Touched:Connect(function(hit: BasePart)
			local char = hit.Parent
			local player = char and Players:GetPlayerFromCharacter(char)
			if not player or plot.ownerId ~= player.UserId then
				return
			end
			local now = os.clock()
			if (collectDebounce[player] or 0) > now then
				return
			end
			collectDebounce[player] = now + 0.6
			EconomyService.collect(player)
		end)
	end

	Players.PlayerRemoving:Connect(function(player)
		collectDebounce[player] = nil
		collectEma[player] = nil
		lastAutoCollect[player] = nil
		purchaseLimiter:clear(player)
	end)

	-- Income tick
	task.spawn(function()
		while true do
			task.wait(Config.Economy.tick)
			local now = Workspace:GetServerTimeNow()
			for _, player in Players:GetPlayers() do
				local d = S.DataService.get(player)
				local plot = S.PlotService.get(player)
				if d and plot and S.DataService.isReady(player) and not plot.evolving then
					d.uncollected += EconomyService.incomePerSecond(player) * Config.Economy.tick
					plot.collectLabel.Text = Format.abbrev(d.uncollected)
					if (S.MonetizationService.owns(player, "AutoCollect") or S.BonusService.active(player, "magnet")) and now - (lastAutoCollect[player] or 0) >= Config.Economy.autoCollectInterval then
						lastAutoCollect[player] = now
						EconomyService.collect(player, true)
					end
				end
			end
		end
	end)
end

return EconomyService
