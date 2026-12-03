--!strict
-- PepService: registry of every Pep in the server (belt, carried, on pads, in the chamber).
-- The record's ownerId is the source of truth for who a Pep belongs to; models only mirror it
-- through attributes so clients can render prompts, tags and animations.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local PepBuilder = require(Shared.Util.PepBuilder)
local PepMath = require(Shared.Util.PepMath)
local Remotes = require(Shared.Util.Remotes)
local Types = require(Shared.Types)

export type State = "Belt" | "Carried" | "Pad" | "Chamber" | "Listed" -- Listed: on sale at a Trading Hub stall
export type Record = {
	data: Types.PepData,
	model: Model,
	root: BasePart,
	prompt: ProximityPrompt,
	ownerId: number, -- 0 = nobody (on the belt)
	state: State,
	padIndex: number?,
	plotIndex: number?,
	carrierId: number?,
	price: number,
	-- steal bookkeeping
	stolenFromPad: number?,
	stealTime: number?,
	stealPos: Vector3?,
	-- belt
	beltT: number?,
	-- picked up from your own pad: don't auto-bank until you leave the Lab once
	holdUntilExit: boolean?,
}

local PepService = {}
local S: any
local records: { [string]: Record } = {}
local folder: Folder
local renameLimiter: any
local sellLimiter: any

function PepService.init(services)
	S = services
	folder = Instance.new("Folder")
	folder.Name = "Peps"
	folder.Parent = Workspace
	local RateLimiter = require(Shared.Util.RateLimiter)
	renameLimiter = RateLimiter.new(0.3, 2)
	sellLimiter = RateLimiter.new(2, 3)
end

local function setAttr(rec: Record)
	local m = rec.model
	m:SetAttribute("OwnerId", rec.ownerId)
	m:SetAttribute("State", rec.state)
	m:SetAttribute("CarrierId", rec.carrierId or 0)
	m:SetAttribute("PlotIndex", rec.plotIndex or 0)
	m:SetAttribute("Price", rec.price)
	m:SetAttribute("Income", PepMath.income(rec.data))
	m:SetAttribute("DisplayName", PepMath.displayName(rec.data))
	m:SetAttribute("Hat", rec.data.hat or "")
	m:SetAttribute("Duo", rec.data.duo == true)
	m:SetAttribute("Mutation", rec.data.mut)
	m:SetAttribute("Level", rec.data.lvl or 1)
	m:SetAttribute("BornHat", rec.data.bornHat or rec.data.hat or "")
	m:SetAttribute("Acc", rec.data.acc or "")
	m:SetAttribute("FeedCost", PepMath.feedCost(rec.data))
	m:SetAttribute("Locked", rec.data.locked == true)
end

function PepService.create(data: Types.PepData, cf: CFrame, state: State, ownerId: number?): Record
	local model = PepBuilder.build(data)
	model:PivotTo(cf)
	local root = model.PrimaryPart :: BasePart
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "GrabPrompt"
	prompt.ActionText = "Grab"
	prompt.ObjectText = PepMath.displayName(data)
	prompt.MaxActivationDistance = Config.Carry.grabRange
	prompt.RequiresLineOfSight = false
	prompt.HoldDuration = 0
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.UIOffset = Vector2.new(0, 30)
	prompt.Parent = root

	local rec: Record = {
		data = data,
		model = model,
		root = root,
		prompt = prompt,
		ownerId = ownerId or 0,
		state = state,
		padIndex = nil,
		plotIndex = nil,
		carrierId = nil,
		price = PepMath.price(data),
	}
	records[data.id] = rec
	setAttr(rec)
	model.Parent = folder
	prompt.Triggered:Connect(function(player: Player)
		PepService.onPrompt(player, rec)
	end)
	return rec
end

function PepService.get(id: string): Record?
	return records[id]
end

function PepService.all(): { [string]: Record }
	return records
end

function PepService.setState(rec: Record, state: State)
	rec.state = state
	rec.prompt.Enabled = state == "Belt" or state == "Pad"
	if state ~= "Carried" then
		rec.carrierId = nil
	end
	if state ~= "Pad" then
		rec.padIndex = nil
	end
	setAttr(rec)
end

function PepService.refresh(rec: Record)
	setAttr(rec)
end

function PepService.onPrompt(player: Player, rec: Record)
	if records[rec.data.id] ~= rec then
		return
	end
	if rec.state == "Belt" then
		S.CarryService.tryBuyFromBelt(player, rec)
	elseif rec.state == "Pad" then
		if rec.ownerId == player.UserId then
			S.CarryService.tryPickUpOwn(player, rec)
		else
			S.StealService.tryStealFromPad(player, rec)
		end
	end
end

-- Puts a (non-carried) Pep on a pad of `plot`. Caller must have detached it.
function PepService.placeOnPad(rec: Record, plot: any, padIndex: number, ownerId: number)
	rec.ownerId = ownerId
	rec.plotIndex = plot.index
	rec.holdUntilExit = nil
	S.PlotService.occupy(plot, padIndex, rec.data.id)
	rec.root.Anchored = true
	rec.model:PivotTo(S.PlotService.padTop(plot, padIndex))
	PepService.setState(rec, "Pad")
	rec.padIndex = padIndex
	rec.data.pad = padIndex
	setAttr(rec)
	rec.model:SetAttribute("PadIndex", padIndex)
	S.IndexService.record(ownerId, rec.data)
end

function PepService.byOwner(userId: number): { Record }
	local out = {}
	for _, rec in records do
		if rec.ownerId == userId then
			table.insert(out, rec)
		end
	end
	return out
end

-- Every Pep this player owns, wherever it is right now (pads, carried, chamber, or being
-- carried by a thief who hasn't banked it yet). Stored without Instances.
function PepService.snapshot(player: Player): { Types.PepData }
	local out = {}
	for _, rec in records do
		if rec.ownerId == player.UserId then
			local d = table.clone(rec.data)
			d.colors = table.clone(rec.data.colors)
			d.pad = if rec.state == "Pad" then rec.padIndex else (rec.stolenFromPad or nil)
			table.insert(out, d)
		end
	end
	return out
end

function PepService.destroy(rec: Record)
	if records[rec.data.id] == rec then
		records[rec.data.id] = nil
	end
	if rec.state == "Carried" and rec.carrierId then
		S.CarryService.forceRelease(rec)
	end
	-- free any pad reserved for this Pep (its pad, or the victim's pad while it's being stolen)
	for _, plot in S.PlotService.all() do
		for k, id in plot.padPeps do
			if id == rec.data.id then
				plot.padPeps[k] = nil
			end
		end
	end
	rec.model:Destroy()
end

-- Rebuilds a Pep sitting on a pad (after its look changed: new hat, new mutation). Same id.
function PepService.rebuild(rec: Record): Record?
	if records[rec.data.id] ~= rec or rec.state ~= "Pad" or not rec.padIndex or not rec.plotIndex then
		return nil
	end
	local plot = S.PlotService.all()[rec.plotIndex]
	if not plot then
		return nil
	end
	local pad, owner, d = rec.padIndex, rec.ownerId, rec.data
	PepService.destroy(rec)
	local fresh = PepService.create(d, S.PlotService.padTop(plot, pad), "Pad", owner)
	PepService.placeOnPad(fresh, plot, pad, owner)
	return fresh
end

-- Called after the owner's data snapshot was taken (player leaving / evolving).
function PepService.destroyOwned(player: Player)
	for _, rec in PepService.byOwner(player.UserId) do
		if rec.state == "Carried" and rec.carrierId and rec.carrierId ~= player.UserId then
			local thief = Players:GetPlayerByUserId(rec.carrierId)
			if thief then
				S.EconomyService.notify(thief, "That Pep went home with its owner 👋")
			end
		end
		S.FoldService.forget(rec)
		PepService.destroy(rec)
	end
end

-- Restores saved Peps onto the player's pads.
function PepService.restore(player: Player, data: Types.PlayerData)
	local plot = S.PlotService.get(player)
	if not plot then
		return
	end
	local overflow = 0
	local saved = data.peps
	data.peps = {}
	-- first pass: Peps that remember their pad
	local pending = {}
	local seen: { [string]: boolean } = {}
	for _, d in saved do
		if records[d.id] or seen[d.id] then
			d.id = S.ConfigService.newId() -- never let two live Peps share an id
		end
		seen[d.id] = true
	end
	for _, d in saved do
		if d.pad and S.PlotService.isUsable(player, d.pad) and plot.padPeps[d.pad] == nil then
			local rec = PepService.create(d, S.PlotService.padTop(plot, d.pad), "Pad", player.UserId)
			PepService.placeOnPad(rec, plot, d.pad, player.UserId)
		else
			table.insert(pending, d)
		end
	end
	for _, d in pending do
		local pad = S.PlotService.freePadFor(player)
		if pad then
			local rec = PepService.create(d, S.PlotService.padTop(plot, pad), "Pad", player.UserId)
			PepService.placeOnPad(rec, plot, pad, player.UserId)
		else
			overflow += PepMath.sellValue(d)
		end
	end
	if overflow > 0 then
		data.coins += overflow
		S.EconomyService.notify(player, `Your Lab was full, so extra Peps were traded for 💰{overflow}`)
	end
end

function PepService.start()
	Remotes.get("RenamePep").OnServerEvent:Connect(function(player: Player, pepId: any, name: any)
		if type(pepId) ~= "string" or type(name) ~= "string" then
			return
		end
		if #name == 0 or utf8.len(name) == nil or (utf8.len(name) :: number) > Config.MaxPepNameLength then
			return
		end
		if not renameLimiter:check(player) then
			S.EconomyService.notify(player, "Slow down a little! ⏳")
			return
		end
		local rec = records[pepId]
		if not rec or rec.ownerId ~= player.UserId then
			return
		end
		local TextService = game:GetService("TextService")
		local ok, filtered = pcall(function()
			local result = TextService:FilterStringAsync(name, player.UserId, Enum.TextFilterContext.PublicChat)
			return result:GetNonChatStringForBroadcastAsync()
		end)
		if not ok or type(filtered) ~= "string" then
			S.EconomyService.notify(player, "Couldn't name it right now, try again later.")
			return
		end
		if records[pepId] ~= rec then
			return
		end
		rec.data.name = filtered
		rec.prompt.ObjectText = filtered
		setAttr(rec)
		S.EconomyService.notify(player, `Say hi to {filtered}! 👋`, "good")
	end)

	Remotes.get("FeedPep").OnServerEvent:Connect(function(player: Player, pepId: any)
		if type(pepId) ~= "string" or not sellLimiter:check(player) then
			return
		end
		local rec = records[pepId]
		if not rec or rec.ownerId ~= player.UserId or rec.state ~= "Pad" then
			return
		end
		local cost = PepMath.feedCost(rec.data)
		if not cost then
			S.EconomyService.notify(player, "This Pep is already max level! ⭐")
			return
		end
		if not S.EconomyService.spend(player, cost) then
			S.EconomyService.notify(player, `Need 💰{cost}`, "error")
			return
		end
		rec.data.lvl = (rec.data.lvl or 1) + 1
		setAttr(rec)
		Remotes.get("Fx"):FireAllClients("Fed", { pepId = rec.data.id, lvl = rec.data.lvl })
		S.EconomyService.notify(player, `🍬 Yum! {PepMath.displayName(rec.data)} is now Lv{rec.data.lvl}`, "good")
		S.EconomyService.sync(player)
	end)

	Remotes.get("SellPep").OnServerEvent:Connect(function(player: Player, pepId: any)
		if type(pepId) ~= "string" or not sellLimiter:check(player) then
			return
		end
		local rec = records[pepId]
		if not rec or rec.ownerId ~= player.UserId or rec.state ~= "Pad" then
			return
		end
		if rec.data.locked then
			S.EconomyService.notify(player, "🔒 This Pep is trade-locked. Unlock it in its menu first.", "error")
			return
		end
		local value = PepMath.sellValue(rec.data)
		local pos = rec.root.Position
		PepService.destroy(rec)
		S.EconomyService.addCoins(player, value)
		Remotes.get("Fx"):FireAllClients("Poof", { pos = pos })
		S.EconomyService.notify(player, `Traded for 💰{value}`, "good")
		S.EconomyService.sync(player)
	end)
end

return PepService
