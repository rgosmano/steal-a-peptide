--!strict
-- ConfigService: server-side access to GameConfig + the server's RNG (rarity rolls, new Peps).
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local PepMath = require(Shared.Util.PepMath)
local Types = require(Shared.Types)

local ConfigService = {}
ConfigService.Config = Config
ConfigService.Math = PepMath

local rng = Random.new()
ConfigService.rng = rng

function ConfigService.newId(): string
	return (string.gsub(HttpService:GenerateGUID(false), "-", "")):sub(1, 16)
end

-- luck multiplies the weight of Rare and above.
function ConfigService.rollRarity(luck: number): number
	local weights = {}
	local total = 0
	for i, r in Config.Rarities do
		local w = r.weight
		if i >= 3 then
			w *= luck
		end
		weights[i] = w
		total += w
	end
	local roll = rng:NextNumber() * total
	for i, w in weights do
		roll -= w
		if roll <= 0 then
			return i
		end
	end
	return 1
end

function ConfigService.randomColors(n: number): { number }
	local colors = {}
	for i = 1, n do
		colors[i] = rng:NextInteger(1, #Config.BeadColors)
	end
	return colors
end

-- Weighted pick of a mutation id (weights from GameConfig.Weather.weights).
function ConfigService.rollMutation(): string
	local w = Config.Weather.weights
	local total = 0
	for _, id in Config.Weather.order do
		total += w[id] or 0
	end
	local roll = rng:NextNumber() * total
	for _, id in Config.Weather.order do
		roll -= w[id] or 0
		if roll <= 0 then
			return id
		end
	end
	return Config.Weather.order[1]
end

function ConfigService.makePep(rarity: number, golden: boolean?, mut: string?): Types.PepData
	local r = Config.Rarities[rarity]
	local chain = rng:NextInteger(r.chainMin, r.chainMax)
	local hat: string? = nil
	if rarity == 5 and rng:NextNumber() < 0.5 then
		hat = "crown"
	elseif rarity == 6 then
		hat = Config.Hats[rng:NextInteger(1, #Config.Hats)]
	elseif rarity == 7 then
		hat = if rng:NextNumber() < 0.5 then "antenna" else "halo"
	elseif rarity == 8 then
		hat = "halo"
	end
	return {
		id = ConfigService.newId(),
		rarity = rarity,
		chain = chain,
		colors = ConfigService.randomColors(chain),
		shape = "chain",
		hat = hat,
		golden = if golden then true else nil,
		mut = if golden then nil else mut,
	}
end

-- Validates and cleans a PepData coming out of a DataStore (never trust saved shapes blindly).
function ConfigService.sanitizePep(raw: any): Types.PepData?
	if type(raw) ~= "table" then
		return nil
	end
	local rarity = tonumber(raw.rarity)
	local chain = tonumber(raw.chain)
	if not rarity or not chain or not Config.Rarities[rarity] then
		return nil
	end
	chain = math.clamp(math.floor(chain), 1, Config.Fold.maxChain)
	local colors = {}
	for i = 1, chain do
		local c = if type(raw.colors) == "table" then tonumber(raw.colors[i]) else nil
		colors[i] = if c and Config.BeadColors[c] then c else rng:NextInteger(1, #Config.BeadColors)
	end
	local shape = if type(raw.shape) == "string" and (raw.shape == "chain" or PepMath.shape(raw.shape)) then raw.shape else "chain"
	local hat = if type(raw.hat) == "string" and table.find(Config.Hats, raw.hat) then raw.hat else nil
	return {
		id = if type(raw.id) == "string" and #raw.id <= 40 then raw.id else ConfigService.newId(),
		rarity = rarity,
		chain = chain,
		colors = colors,
		shape = shape,
		hat = hat,
		name = if type(raw.name) == "string" then string.sub(raw.name, 1, 60) else nil,
		golden = if raw.golden == true then true else nil,
		duo = if raw.duo == true then true else nil,
		mut = if type(raw.mut) == "string" and PepMath.mutation(raw.mut) then raw.mut else nil,
		bornHat = if type(raw.bornHat) == "string" and table.find(Config.Hats, raw.bornHat) then raw.bornHat else nil,
		acc = if Config.thriftItem(raw.acc) then raw.acc else nil,
		locked = if raw.locked == true then true else nil,
		lvl = if tonumber(raw.lvl) and tonumber(raw.lvl) > 1 then math.clamp(math.floor(tonumber(raw.lvl) :: number), 1, Config.Feed.maxLevel) else nil,
		pad = tonumber(raw.pad),
	}
end

return ConfigService
