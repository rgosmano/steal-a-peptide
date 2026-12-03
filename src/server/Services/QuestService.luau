--!strict
-- QuestService: three small "come back / stay a bit" systems, all free and honest.
--  * Daily Lab Tasks — the SAME 3 tasks for everyone each day (deterministic from the date) so
--    kids can compare at school. Coins only; nothing expires with a guilt message.
--  * Playtime gifts — real elapsed play time this session unlocks gifts (coins, or a free
--    mutated Pep). No fake timers, nothing for sale.
--  * Friend boost — +10% income per Roblox friend in the server (max +30%). Feeds the
--    "intentional co-play days" discovery signal.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local Format = require(Shared.Util.Format)
local PepMath = require(Shared.Util.PepMath)
local RateLimiter = require(Shared.Util.RateLimiter)
local Remotes = require(Shared.Util.Remotes)

local QuestService = {}
local S: any
local fx: RemoteEvent
local claimLimiter = RateLimiter.new(2, 4)
local joinedAt: { [Player]: number } = {} -- server time
local giftsClaimed: { [Player]: { [number]: boolean } } = {}
local friends: { [Player]: { [Player]: boolean } } = {}
local syncQueued: { [Player]: boolean } = {}

function QuestService.init(services)
	S = services
	fx = Remotes.get("Fx")
end

-- ---------- daily tasks ----------

local function today(): number
	return os.time() // 86400
end

-- Same picks for every server on the same day.
local function todaysTasks(day: number): { any }
	local rng = Random.new(day * 7919 + 17)
	local pool = table.clone(Config.Tasks.pool)
	local out = {}
	for _ = 1, math.min(Config.Tasks.perDay, #pool) do
		local i = rng:NextInteger(1, #pool)
		table.insert(out, pool[i])
		table.remove(pool, i)
	end
	return out
end

local function ensureDay(data: any)
	local day = today()
	if data.tasks.day ~= day then
		data.tasks = { day = day, progress = {}, claimed = {} }
		for i = 1, Config.Tasks.perDay do
			data.tasks.progress[i] = 0
			data.tasks.claimed[i] = false
		end
	end
end

local function taskReward(player: Player): number
	local perSec = S.EconomyService.incomePerSecond(player)
	return math.max(Config.Tasks.rewardMin, math.floor(perSec * Config.Tasks.rewardSeconds))
end

local function queueSync(player: Player)
	if syncQueued[player] then
		return
	end
	syncQueued[player] = true
	task.delay(0.5, function()
		syncQueued[player] = nil
		if player.Parent then
			S.EconomyService.sync(player)
		end
	end)
end

-- Records progress for `stat`. countStat = also add to the lifetime stats table (for stats that
-- have no other counter, e.g. banks, collects, burps, bounces).
function QuestService.bump(player: Player, stat: string, n: number?, countStat: boolean?)
	local data = S.DataService.get(player)
	if not data or not S.DataService.isReady(player) then
		return
	end
	local amount = n or 1
	if countStat and type(data.stats[stat]) == "number" then
		data.stats[stat] += amount
	end
	ensureDay(data)
	local changed = false
	for i, def in todaysTasks(data.tasks.day) do
		if def.stat == stat and not data.tasks.claimed[i] then
			local before = data.tasks.progress[i] or 0
			if before < def.goal then
				local after = math.min(def.goal, before + amount)
				data.tasks.progress[i] = after
				changed = true
				if after >= def.goal then
					S.EconomyService.notify(player, `✅ Task done: {def.text}! Claim it in 📋`, "good")
					fx:FireClient(player, "TaskReady", { index = i })
				end
			end
		end
	end
	if changed then
		queueSync(player)
	end
end

function QuestService.clientTasks(player: Player): { any }
	local data = S.DataService.get(player)
	if not data then
		return {}
	end
	ensureDay(data)
	local reward = taskReward(player)
	local out = {}
	for i, def in todaysTasks(data.tasks.day) do
		table.insert(out, {
			icon = def.icon,
			text = def.text,
			goal = def.goal,
			progress = data.tasks.progress[i] or 0,
			claimed = data.tasks.claimed[i] == true,
			reward = reward,
		})
	end
	return out
end

local function claimTask(player: Player, index: any)
	if type(index) ~= "number" or index ~= index // 1 or index < 1 or index > Config.Tasks.perDay then
		return
	end
	if not claimLimiter:check(player) or not S.DataService.isReady(player) then
		return
	end
	local data = S.DataService.get(player)
	ensureDay(data)
	local def = todaysTasks(data.tasks.day)[index]
	if not def or data.tasks.claimed[index] or (data.tasks.progress[index] or 0) < def.goal then
		return
	end
	data.tasks.claimed[index] = true
	local reward = taskReward(player)
	S.EconomyService.addCoins(player, reward)
	S.EconomyService.notify(player, `{def.icon} Task reward: 💰{Format.abbrev(reward)}!`, "good")
	fx:FireClient(player, "TaskClaimed", { index = index, amount = reward })
	S.EconomyService.sync(player)
end

-- ---------- playtime gifts ----------

function QuestService.clientGifts(player: Player): { any }
	local start = joinedAt[player] or Workspace:GetServerTimeNow()
	local claimed = giftsClaimed[player] or {}
	local out = {}
	for i, g in Config.Gifts do
		table.insert(out, { kind = g.kind, minutes = g.minutes, readyAt = start + g.minutes * 60, claimed = claimed[i] == true })
	end
	return out
end

local function claimGift(player: Player, index: any)
	if type(index) ~= "number" or index ~= index // 1 or not Config.Gifts[index] then
		return
	end
	if not claimLimiter:check(player) or not S.DataService.isReady(player) then
		return
	end
	local claimed = giftsClaimed[player]
	local start = joinedAt[player]
	if not claimed or not start or claimed[index] then
		return
	end
	local g = Config.Gifts[index]
	if Workspace:GetServerTimeNow() < start + g.minutes * 60 then
		return
	end
	if g.kind == "coins" then
		claimed[index] = true
		local perSec = S.EconomyService.incomePerSecond(player)
		local amount = math.max(g.min or 0, math.floor(perSec * (g.seconds or 60)))
		S.EconomyService.addCoins(player, amount)
		S.EconomyService.notify(player, `🎁 Gift: 💰{Format.abbrev(amount)}!`, "good")
		fx:FireClient(player, "GiftOpened", { index = index, amount = amount })
	elseif g.kind == "spin" then
		claimed[index] = true
		S.BonusService.addSpins(player, 1)
		S.EconomyService.notify(player, "🎁 Gift: a bonus Lucky Wheel spin! 🎡 (west plaza)", "good")
		fx:FireClient(player, "GiftOpened", { index = index })
	else
		local plot = S.PlotService.get(player)
		local pad = plot and S.PlotService.freePadFor(player)
		if not plot or not pad then
			S.EconomyService.notify(player, "🎁 Make room in your Lab first (trade a Pep or add pads)!", "error")
			return
		end
		claimed[index] = true
		local rarity = S.ConfigService.rollRarity(g.luck or 1)
		local data = S.ConfigService.makePep(rarity, false, S.ConfigService.rollMutation())
		local rec = S.PepService.create(data, S.PlotService.padTop(plot, pad), "Pad", player.UserId)
		S.PepService.placeOnPad(rec, plot, pad, player.UserId)
		local d = S.DataService.get(player)
		if d then
			d.rarities[tostring(rarity)] = true
		end
		S.EconomyService.notify(player, `🎁 Gift: a {PepMath.displayName(data)} hopped into your Lab!`, "good")
		fx:FireClient(player, "GiftOpened", { index = index, pepId = data.id })
		fx:FireAllClients("Mutated", { pepId = data.id, mut = data.mut })
	end
	S.EconomyService.sync(player)
end

-- ---------- daily visits (7-day cycle that never resets) ----------

-- Called once the player's data is ready. Grants today's gift the first time they play today.
function QuestService.dailyVisit(player: Player)
	local data = S.DataService.get(player)
	if not data then
		return
	end
	local day = today()
	if data.loginLast == day then
		return
	end
	data.loginLast = day
	data.loginCount += 1
	local slot = (data.loginCount - 1) % #Config.Login + 1
	local g = Config.Login[slot]
	local what: string
	if g.kind == "pep" then
		local plot = S.PlotService.get(player)
		local pad = plot and S.PlotService.freePadFor(player)
		local pep = S.ConfigService.makePep(S.ConfigService.rollRarity(g.luck or 1), false, S.ConfigService.rollMutation())
		if plot and pad then
			local rec = S.PepService.create(pep, S.PlotService.padTop(plot, pad), "Pad", player.UserId)
			S.PepService.placeOnPad(rec, plot, pad, player.UserId)
			fx:FireAllClients("Mutated", { pepId = pep.id, mut = pep.mut })
			what = `a {PepMath.displayName(pep)}`
		else
			local coins = PepMath.sellValue(pep)
			S.EconomyService.addCoins(player, coins)
			what = `💰{Format.abbrev(coins)} (your Lab was full)`
		end
	else
		local amount = math.max(g.min or 0, math.floor(S.EconomyService.incomePerSecond(player) * (g.seconds or 60)))
		S.EconomyService.addCoins(player, amount)
		what = `💰{Format.abbrev(amount)}`
	end
	task.delay(4, function()
		if player.Parent then
			S.EconomyService.notify(player, `📅 Day {slot} visit gift: {what}!`, "good")
			fx:FireClient(player, "LoginReward", { day = slot, what = what })
			S.EconomyService.sync(player)
		end
	end)
end

function QuestService.clientLogin(player: Player): any
	local data = S.DataService.get(player)
	if not data then
		return nil
	end
	return { count = data.loginCount, slot = (math.max(1, data.loginCount) - 1) % #Config.Login + 1, days = #Config.Login }
end

-- ---------- friend boost ----------

function QuestService.friendBoost(player: Player): number
	local set = friends[player]
	if not set then
		return 0
	end
	local n = 0
	for other in set do
		if other.Parent then
			n += 1
		end
	end
	return math.min(Config.FriendBoost.max, n * Config.FriendBoost.perFriend)
end

local function linkFriends(player: Player)
	friends[player] = friends[player] or {}
	for _, other in Players:GetPlayers() do
		if other ~= player then
			local ok, isFriend = pcall(function()
				return player:IsFriendsWith(other.UserId)
			end)
			if ok and isFriend and player.Parent and other.Parent then
				friends[player][other] = true
				friends[other] = friends[other] or {}
				friends[other][player] = true
				for _, p in { player, other } do
					S.EconomyService.notify(p, `👫 Playing with a friend! Coins +{math.floor(QuestService.friendBoost(p) * 100 + 0.5)}%`, "good")
					queueSync(p)
				end
			end
		end
	end
end

function QuestService.start()
	Remotes.get("ClaimTask").OnServerEvent:Connect(claimTask)
	Remotes.get("ClaimGift").OnServerEvent:Connect(claimGift)

	local function onAdded(player: Player)
		joinedAt[player] = Workspace:GetServerTimeNow()
		giftsClaimed[player] = {}
		task.spawn(linkFriends, player)
	end
	Players.PlayerAdded:Connect(onAdded)
	for _, p in Players:GetPlayers() do
		onAdded(p)
	end
	Players.PlayerRemoving:Connect(function(player)
		local set = friends[player]
		if set then
			for other in set do
				if friends[other] then
					friends[other][player] = nil
					queueSync(other)
				end
			end
		end
		friends[player] = nil
		joinedAt[player] = nil
		giftsClaimed[player] = nil
		syncQueued[player] = nil
		claimLimiter:clear(player)
	end)
end

return QuestService
