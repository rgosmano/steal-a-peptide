--!strict
-- WardrobeService: three small "make it yours / come back" systems.
--  * Hat Wardrobe — buy a hat once with coins, then put it on any of your Peps (Pep menu → 🎩).
--    Cosmetic only. Crown/halo aren't sold: rare Peps are born with them.
--  * Codes — type a code in Settings → 🎟️. Each code works once per player. The owner posts
--    codes on the game page / community; the game itself never shows links.
--  * Group bonus — +10% coins while you're in the game's Roblox group (off until Group.id is set).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local Format = require(Shared.Util.Format)
local PepMath = require(Shared.Util.PepMath)
local RateLimiter = require(Shared.Util.RateLimiter)
local Remotes = require(Shared.Util.Remotes)

local WardrobeService = {}
local S: any
local fx: RemoteEvent
local hatLimiter = RateLimiter.new(1.5, 4)
local codeLimiter = RateLimiter.new(0.5, 3)
local inGroup: { [Player]: boolean } = {}

function WardrobeService.init(services)
	S = services
	fx = Remotes.get("Fx")
end

local function shopHat(id: string): any?
	for _, h in Config.HatShop do
		if h.id == id then
			return h
		end
	end
	return nil
end

-- ---------- hats ----------

function WardrobeService.buyHat(player: Player, id: string)
	local data = S.DataService.get(player)
	local hat = shopHat(id)
	if not data or not hat then
		return
	end
	if data.hats[id] then
		S.EconomyService.notify(player, "You already own that hat! Tap a Pep → 🎩 to wear it.")
		return
	end
	if not S.EconomyService.spend(player, hat.cost) then
		S.EconomyService.notify(player, `Need 💰{hat.cost}`, "error")
		return
	end
	data.hats[id] = true
	S.EconomyService.notify(player, `{hat.icon} {hat.name} added to your wardrobe! Tap a Pep → 🎩`, "good")
	S.EconomyService.sync(player)
end

-- Cycles / sets a Pep's hat. hat = "" takes it off. Only hats you own (or the one the Pep was
-- born with) are allowed.
local function setHat(player: Player, pepId: any, hat: any)
	if type(pepId) ~= "string" or type(hat) ~= "string" or #hat > 20 or not hatLimiter:check(player) then
		return
	end
	local data = S.DataService.get(player)
	local rec = S.PepService.get(pepId)
	if not data or not rec or rec.ownerId ~= player.UserId or rec.state ~= "Pad" then
		return
	end
	local born = rec.data.bornHat or rec.data.hat
	if hat ~= "" and not data.hats[hat] and hat ~= born then
		return
	end
	if rec.data.shape == "crownsnake" then
		S.EconomyService.notify(player, "👑 A Crown Snake never takes off its crown!")
		return
	end
	-- remember what it was born with so it can always go back to it
	if rec.data.bornHat == nil and rec.data.hat then
		rec.data.bornHat = rec.data.hat
	end
	rec.data.hat = if hat == "" then nil else hat
	local fresh = S.PepService.rebuild(rec)
	if fresh then
		fx:FireAllClients("HatChanged", { pepId = fresh.data.id })
	end
end

function WardrobeService.clientHats(player: Player): { string }
	local data = S.DataService.get(player)
	local out = {}
	if data then
		for _, h in Config.HatShop do
			if data.hats[h.id] then
				table.insert(out, h.id)
			end
		end
	end
	return out
end

-- ---------- codes ----------

local function redeem(player: Player, raw: any)
	if type(raw) ~= "string" or #raw > 24 or not codeLimiter:check(player) then
		return
	end
	local data = S.DataService.get(player)
	if not data or not S.DataService.isReady(player) then
		return
	end
	local code = string.upper((string.gsub(raw, "%s", "")))
	local def = Config.Codes[code]
	if not def or (def.expires and os.time() > def.expires) then
		S.EconomyService.notify(player, "🎟️ That code doesn't work (check the spelling!)", "error")
		return
	end
	if data.codes[code] then
		S.EconomyService.notify(player, "🎟️ You already used that code!", "info")
		return
	end
	if def.pepLuck then
		local pad = S.PlotService.freePadFor(player)
		local plot = S.PlotService.get(player)
		if not pad or not plot then
			S.EconomyService.notify(player, "🎟️ Make room in your Lab first, then try again!", "error")
			return
		end
		data.codes[code] = true
		local pep = S.ConfigService.makePep(S.ConfigService.rollRarity(def.pepLuck), false, S.ConfigService.rollMutation())
		local rec = S.PepService.create(pep, S.PlotService.padTop(plot, pad), "Pad", player.UserId)
		S.PepService.placeOnPad(rec, plot, pad, player.UserId)
		fx:FireAllClients("Mutated", { pepId = pep.id, mut = pep.mut })
		S.EconomyService.notify(player, `🎟️ {def.note}: a {PepMath.displayName(pep)}!`, "good")
	else
		data.codes[code] = true
		S.EconomyService.addCoins(player, def.coins or 0)
		S.EconomyService.notify(player, `🎟️ {def.note}: +💰{Format.abbrev(def.coins or 0)}!`, "good")
	end
	fx:FireClient(player, "GiftOpened", { code = code })
	S.EconomyService.sync(player)
end

-- ---------- group bonus ----------

function WardrobeService.groupBonus(player: Player): number
	return if inGroup[player] then Config.Group.bonus else 0
end

function WardrobeService.start()
	Remotes.get("SetHat").OnServerEvent:Connect(setHat)
	Remotes.get("RedeemCode").OnServerEvent:Connect(redeem)
	local function onAdded(player: Player)
		if Config.Group.id == 0 then
			return
		end
		task.spawn(function()
			local ok, yes = pcall(function()
				return player:IsInGroup(Config.Group.id)
			end)
			if player.Parent and ok and yes then
				inGroup[player] = true
				S.EconomyService.notify(player, `👥 Group member bonus: +{math.floor(Config.Group.bonus * 100)}% coins!`, "good")
				S.EconomyService.sync(player)
			end
		end)
	end
	Players.PlayerAdded:Connect(onAdded)
	for _, p in Players:GetPlayers() do
		onAdded(p)
	end
	Players.PlayerRemoving:Connect(function(player)
		inGroup[player] = nil
		hatLimiter:clear(player)
		codeLimiter:clear(player)
	end)
end

return WardrobeService
