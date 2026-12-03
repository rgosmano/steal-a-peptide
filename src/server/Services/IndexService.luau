--!strict
-- IndexService: the Pep Index — every rarity × coat a player has ever had on their pads
-- (8 rarities × 7 coats incl. plain = 56). Every 8 entries = +5% coins forever. Collection
-- depth that makes coats and weather matter, and survives Evolve (like the Foldex).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local PepMath = require(Shared.Util.PepMath)
local Remotes = require(Shared.Util.Remotes)

local IndexService = {}
local S: any
local fx: RemoteEvent

function IndexService.init(services)
	S = services
	fx = Remotes.get("Fx")
end

local function count(data: any): number
	local n = 0
	for _ in data.index do
		n += 1
	end
	return n
end

function IndexService.found(player: Player): number
	local data = S.DataService.get(player)
	return if data then count(data) else 0
end

function IndexService.bonus(player: Player): number
	return PepMath.indexBonus(IndexService.found(player))
end

-- Called whenever a Pep lands on its owner's pad (bank, fold, gift, weather coat, restore).
function IndexService.record(ownerId: number, pep: any)
	local player = Players:GetPlayerByUserId(ownerId)
	local data = player and S.DataService.get(player)
	if not player or not data then
		return
	end
	local key = PepMath.indexKey(pep.rarity, if pep.golden then nil else pep.mut)
	if data.index[key] then
		return
	end
	local before = PepMath.indexBonus(count(data))
	data.index[key] = true
	local found = count(data)
	local after = PepMath.indexBonus(found)
	-- restoring saved Peps on join backfills old saves quietly; only live discoveries celebrate
	if not S.DataService.isReady(player) then
		return
	end
	local r = Config.Rarities[pep.rarity]
	local mut = PepMath.mutation(if pep.golden then nil else pep.mut)
	local label = (if mut then mut.icon .. " " .. mut.name .. " " else "") .. (if r then r.name else "?")
	S.EconomyService.notify(player, `📗 New in your Pep Index: {label}! ({found}/{PepMath.indexSize()})`, "good")
	if after > before then
		S.EconomyService.notify(player, `🏅 Index milestone! Coins +{math.floor(after * 100 + 0.5)}% forever`, "good")
		fx:FireClient(player, "IndexMilestone", { found = found, bonus = after })
	end
	S.EconomyService.sync(player)
end

return IndexService
