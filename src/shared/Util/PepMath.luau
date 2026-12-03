--!strict
-- Pure formulas (income, prices, recipes). Shared so client displays match server math exactly.
local Config = require(script.Parent.Parent.Config.GameConfig)
local Types = require(script.Parent.Parent.Types)

local PepMath = {}

function PepMath.rarityScale(rarity: number): number
	return 1 + (rarity - 1) * 0.08
end

function PepMath.income(data: Types.PepData): number
	local r = Config.Rarities[data.rarity] or Config.Rarities[1]
	local inc = r.income * (1 + 0.15 * math.max(0, data.chain - r.chainMin))
	if data.shape ~= "chain" then
		inc *= Config.Fold.foldIncomeBonus
	end
	if data.duo then
		inc *= Config.Fold.duoIncomeBonus
	end
	if data.golden then
		inc *= 2
	end
	local mut = PepMath.mutation(data.mut)
	if mut then
		inc *= mut.mult
	end
	inc *= PepMath.levelMult(data.lvl)
	return math.floor(inc * 10 + 0.5) / 10
end

function PepMath.levelMult(lvl: number?): number
	return 1 + Config.Feed.perLevel * (math.clamp(lvl or 1, 1, Config.Feed.maxLevel) - 1)
end

-- Coins to feed this Pep up one level (nil when it's maxed).
function PepMath.feedCost(data: Types.PepData): number?
	local lvl = data.lvl or 1
	if lvl >= Config.Feed.maxLevel then
		return nil
	end
	local r = Config.Rarities[data.rarity] or Config.Rarities[1]
	return math.max(10, math.floor(r.price * Config.Feed.costMult * lvl))
end

function PepMath.mutation(id: string?): Config.Mutation?
	if not id then
		return nil
	end
	for _, m in Config.Mutations do
		if m.id == id then
			return m
		end
	end
	return nil
end

function PepMath.price(data: Types.PepData): number
	local r = Config.Rarities[data.rarity] or Config.Rarities[1]
	return math.floor(r.price * (1 + 0.1 * math.max(0, data.chain - r.chainMin)))
end

function PepMath.sellValue(data: Types.PepData): number
	local base = PepMath.price(data)
	if data.shape ~= "chain" then
		base *= 2
	end
	local mut = PepMath.mutation(data.mut)
	if mut then
		base *= mut.mult
	end
	base *= PepMath.levelMult(data.lvl)
	return math.floor(base * Config.Economy.sellRate)
end

-- Pep Index: one entry per rarity × coat ("plain" = no coat). Golden Peps count as plain.
function PepMath.indexKey(rarity: number, mut: string?): string
	return `{rarity}:{mut or "plain"}`
end

function PepMath.indexSize(): number
	return #Config.Rarities * (#Config.Mutations + 1)
end

function PepMath.indexBonus(found: number): number
	return math.floor(found / Config.Index.milestoneEvery) * Config.Index.bonusPer
end

-- Coin pack size: `minutes` of income, floored at the pack minimum. Shown before buying.
function PepMath.coinPack(incomePerSecond: number, minutes: number, minimum: number): number
	return math.max(minimum, math.floor(incomePerSecond * minutes * 60))
end

function PepMath.padCount(padLevel: number, hasPass: boolean): number
	local n = Config.Pads.base + Config.Pads.perUpgrade * padLevel + (if hasPass then Config.Pads.passBonus else 0)
	return math.min(Config.Pads.max, n)
end

function PepMath.padUpgradeCost(padLevel: number): number?
	return Config.Pads.upgradeCosts[padLevel + 1]
end

function PepMath.evolveCost(evolves: number): number
	return math.floor(Config.Evolve.baseCost * Config.Evolve.costGrowth ^ evolves)
end

function PepMath.multiplier(evolves: number): number
	return 1 + Config.Evolve.multPerEvolve * evolves
end

function PepMath.lockSeconds(level: number): number
	local lv = Config.Membrane.levels[math.clamp(level, 1, #Config.Membrane.levels)]
	return lv.lock
end

function PepMath.recipeKey(a: number, b: number): string
	local cap = Config.Fold.maxRarity
	local lo, hi = math.min(a, b, cap), math.min(math.max(a, b), cap)
	return `{lo}-{hi}`
end

function PepMath.foldShape(ra: number, rb: number, duo: boolean): string
	if duo and ra == rb then
		return "star"
	end
	return Config.Recipes[PepMath.recipeKey(ra, rb)] or "cloud"
end

function PepMath.foldRarity(ra: number, rb: number): number
	local r = math.max(ra, rb)
	if ra == rb and r < Config.Fold.maxRarity then
		r += 1
	end
	return math.min(#Config.Rarities, r)
end

function PepMath.shape(id: string): Config.Shape?
	for _, s in Config.Shapes do
		if s.id == id then
			return s
		end
	end
	return nil
end

function PepMath.displayName(data: Types.PepData): string
	if data.name and data.name ~= "" then
		return data.name
	end
	local mut = PepMath.mutation(data.mut)
	local prefix = if mut then mut.name .. " " else ""
	local s = PepMath.shape(data.shape)
	if s then
		return prefix .. s.name
	end
	local r = Config.Rarities[data.rarity]
	return `{prefix}{r and r.name or "?"} Pep`
end

return PepMath
