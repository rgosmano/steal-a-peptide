--!strict
-- FoldService: walk onto a Folding Chamber slot carrying one of YOUR Peps to drop it in.
-- Two Peps in -> 3 s fold show -> a longer chain with a new shape. Recipes are deterministic
-- (shareable at school) and never paid-random. Duo folds (two different players) give BOTH
-- players a copy, and unlock the duo-only Twin Star.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local PepMath = require(Shared.Util.PepMath)
local Remotes = require(Shared.Util.Remotes)
local Types = require(Shared.Types)

type Slot = { part: BasePart, rec: any?, playerId: number?, since: number }

local FoldService = {}
local S: any
local fx: RemoteEvent
local slots: { Slot } = {}
local folding = false

function FoldService.init(services)
	S = services
	fx = Remotes.get("Fx")
	for _, part in S.WorldService.chamber.slots do
		table.insert(slots, { part = part, rec = nil, playerId = nil, since = 0 })
	end
end

function FoldService.combine(a: Types.PepData, b: Types.PepData, duo: boolean): Types.PepData
	local shape = PepMath.foldShape(a.rarity, b.rarity, duo)
	local chain = math.min(Config.Fold.maxChain, a.chain + b.chain)
	local colors = {}
	local ia, ib = 1, 1
	for i = 1, chain do
		if (i % 2 == 1 and ia <= #a.colors) or ib > #b.colors then
			colors[i] = a.colors[ia] or 1
			ia += 1
		else
			colors[i] = b.colors[ib] or 1
			ib += 1
		end
	end
	local hat = a.hat or b.hat
	if shape == "crownsnake" then
		hat = "crown"
	elseif duo and not hat then
		hat = "bow"
	end
	-- the stronger mutation coat survives the fold
	local ma, mb = PepMath.mutation(a.mut), PepMath.mutation(b.mut)
	local mut = if ma and mb then (if ma.mult >= mb.mult then ma.id else mb.id) elseif ma then ma.id elseif mb then mb.id else nil
	return {
		id = S.ConfigService.newId(),
		mut = if a.golden or b.golden then nil else mut,
		rarity = PepMath.foldRarity(a.rarity, b.rarity),
		chain = chain,
		colors = colors,
		shape = shape,
		hat = hat,
		golden = if a.golden or b.golden then true else nil,
		duo = if duo then true else nil,
	}
end

local function returnToPad(rec: any)
	if S.PepService.get(rec.data.id) ~= rec then
		return
	end
	local owner = Players:GetPlayerByUserId(rec.ownerId)
	local plot = owner and S.PlotService.get(owner)
	local pad = plot and S.PlotService.freePadFor(owner :: Player)
	if plot and pad then
		rec.model:SetAttribute("Folding", nil)
		S.PepService.placeOnPad(rec, plot, pad, rec.ownerId)
		fx:FireAllClients("Return", { pepId = rec.data.id })
	elseif owner then
		S.EconomyService.addCoins(owner, PepMath.sellValue(rec.data))
		S.PepService.destroy(rec)
		S.EconomyService.sync(owner)
	else
		S.PepService.destroy(rec)
	end
end

local function insert(player: Player, rec: any, slot: Slot)
	S.CarryService.detach(rec)
	S.PepService.setState(rec, "Chamber")
	rec.model:PivotTo(CFrame.new(slot.part.Position + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, math.pi, 0))
	slot.rec = rec
	slot.playerId = player.UserId
	slot.since = os.clock()
	fx:FireAllClients("ChamberInsert", { pepId = rec.data.id })
	local other = if slot == slots[1] then slots[2] else slots[1]
	if not other.rec then
		S.EconomyService.notify(player, "🌀 One Pep in! Bring another — or fold with a friend for a secret shape!", "info")
	end
	S.EconomyService.sync(player)
end

-- A record is going away (owner left): clear it from any slot.
function FoldService.forget(rec: any)
	for _, slot in slots do
		if slot.rec == rec then
			slot.rec = nil
			slot.playerId = nil
		end
	end
end

local function doFold()
	folding = true
	local a, b = slots[1].rec, slots[2].rec
	local pa, pb = slots[1].playerId, slots[2].playerId
	if not a or not b or not pa or not pb then
		folding = false
		return
	end
	local duo = pa ~= pb
	local center = S.WorldService.chamber.center
	a.model:PivotTo(CFrame.new(center + Vector3.new(-1.6, -2, 0)) * CFrame.Angles(0, math.pi, 0))
	b.model:PivotTo(CFrame.new(center + Vector3.new(1.6, -2, 0)) * CFrame.Angles(0, math.pi, 0))
	a.model:SetAttribute("Folding", true)
	b.model:SetAttribute("Folding", true)
	fx:FireAllClients("FoldStart", { pepIds = { a.data.id, b.data.id }, center = center, duo = duo })
	for _, uid in { pa, pb } do
		local p = Players:GetPlayerByUserId(uid)
		if p then
			S.MetricsService.log(p, "fold_attempt", if duo then 2 else 1)
		end
	end

	task.wait(Config.Fold.showSeconds)

	local aOk = S.PepService.get(a.data.id) == a
	local bOk = S.PepService.get(b.data.id) == b
	slots[1].rec, slots[1].playerId = nil, nil
	slots[2].rec, slots[2].playerId = nil, nil
	if not (aOk and bOk) then
		if aOk then
			returnToPad(a)
		end
		if bOk then
			returnToPad(b)
		end
		folding = false
		return
	end

	local result = FoldService.combine(a.data, b.data, duo)
	S.PepService.destroy(a)
	S.PepService.destroy(b)

	local recipients = if duo then { pa, pb } else { pa }
	local made = {}
	local names = {}
	local firsts = {}
	for i, uid in recipients do
		local p = Players:GetPlayerByUserId(uid)
		if p then
			local d = table.clone(result)
			d.colors = table.clone(result.colors)
			d.id = S.ConfigService.newId()
			local offset = if #recipients == 2 then (if i == 1 then -2.2 else 2.2) else 0
			local rec = S.PepService.create(d, CFrame.new(center + Vector3.new(offset, -2, 0)) * CFrame.Angles(0, math.pi, 0), "Chamber", uid)
			table.insert(made, rec)
			table.insert(names, p.DisplayName)
			if S.FoldexService.discover(p, result.shape) then
				table.insert(firsts, p.DisplayName)
			end
			local data = S.DataService.get(p)
			if data then
				data.stats.folds += 1
				data.rarities[tostring(result.rarity)] = true
			end
			S.QuestService.bump(p, "folds")
		end
	end
	local shape = PepMath.shape(result.shape)
	local pepIds = {}
	for _, rec in made do
		table.insert(pepIds, rec.data.id)
	end
	fx:FireAllClients("FoldReveal", {
		pepIds = pepIds,
		shape = result.shape,
		names = names,
		duo = duo,
		firsts = firsts,
		center = center,
	})
	if shape then
		local who = table.concat(names, " + ")
		S.FoldexService.callout(`{shape.icon} {who} folded a {shape.name}!`, Config.Rarities[result.rarity].color)
		S.FoldexService.rumor(`{who} folded a {shape.name}!`)
	end

	task.wait(Config.Fold.revealSeconds)
	for _, rec in made do
		returnToPad(rec)
	end
	for _, uid in recipients do
		local p = Players:GetPlayerByUserId(uid)
		if p then
			S.EconomyService.sync(p)
		end
	end
	folding = false
end

function FoldService.start()
	task.spawn(function()
		while true do
			task.wait(0.1)
			local now = os.clock()
			if not folding then
				for _, player in Players:GetPlayers() do
					local rec = S.CarryService.carried(player)
					if not rec or rec.ownerId ~= player.UserId or S.CarryService.isFrozen(player) then
						continue
					end
					local hrp = S.CarryService.rootPart(player)
					if not hrp then
						continue
					end
					for _, slot in slots do
						if not slot.rec then
							local p = slot.part.Position
							if Vector2.new(p.X - hrp.Position.X, p.Z - hrp.Position.Z).Magnitude <= 4 and math.abs(p.Y - hrp.Position.Y) < 8 then
								insert(player, rec, slot)
								break
							end
						end
					end
				end
				if slots[1].rec and slots[2].rec then
					task.spawn(doFold)
				else
					for _, slot in slots do
						if slot.rec and now - slot.since > Config.Fold.slotTimeout then
							local rec = slot.rec
							slot.rec, slot.playerId = nil, nil
							local owner = Players:GetPlayerByUserId(rec.ownerId)
							if owner then
								S.EconomyService.notify(owner, "Your Pep got bored waiting and hopped home 🏠")
							end
							returnToPad(rec)
						end
					end
				end
			end
		end
	end)
end

return FoldService
