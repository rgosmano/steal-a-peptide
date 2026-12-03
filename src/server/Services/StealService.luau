--!strict
-- StealService: enter an unlocked Lab, grab a Pep (it rides on your head and calls its owner),
-- carry it home. A stolen Pep is safe once it touches your pad. Ownership only changes on bank.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PepMath = require(Shared.Util.PepMath)
local Remotes = require(Shared.Util.Remotes)

local StealService = {}
local S: any
local fx: RemoteEvent
local lastRobbed: { [number]: number } = {} -- userId -> os.clock() (for session_end_reason)

function StealService.init(services)
	S = services
	fx = Remotes.get("Fx")
end

function StealService.recentlyRobbed(player: Player, within: number): boolean
	return os.clock() - (lastRobbed[player.UserId] or -math.huge) < within
end

function StealService.tryStealFromPad(thief: Player, rec: any)
	if rec.state ~= "Pad" or rec.ownerId == thief.UserId or rec.ownerId == 0 then
		return
	end
	if not S.CarryService.canGrab(thief) then
		return
	end
	local victimPlot = S.PlotService.all()[rec.plotIndex or 0]
	if not victimPlot or victimPlot.ownerId ~= rec.ownerId or victimPlot.evolving then
		return
	end
	local hrp = S.CarryService.rootPart(thief)
	if not hrp then
		return
	end
	S.MetricsService.log(thief, "steal_attempt", rec.data.rarity)
	-- grab while locked: rejected even if the client got through the bubble somehow
	if S.MembraneService.isLocked(victimPlot) then
		S.EconomyService.notify(thief, "🔒 That Lab is locked!", "error")
		return
	end
	-- teleport-grab: you must actually be standing in that Lab, next to the Pep
	if not S.PlotService.isInside(victimPlot, hrp.Position, 2) or not S.CarryService.inReach(thief, rec.root.Position) then
		return
	end
	if S.PlotService.freePadCount(thief) <= 0 then
		S.EconomyService.notify(thief, "Your Lab is full! Make room before stealing.", "error")
		return
	end
	local victimId = rec.ownerId
	rec.stolenFromPad = rec.padIndex -- pad stays reserved for the owner until the thief banks
	rec.stealTime = os.clock()
	rec.stealPos = rec.root.Position
	local padIndex = rec.padIndex
	if not S.CarryService.attach(thief, rec, "steal", victimId) then
		rec.stolenFromPad = nil
		return
	end
	-- keep the victim's pad reserved while the chase is on
	S.PlotService.occupy(victimPlot, padIndex, rec.data.id)
	local victim = Players:GetPlayerByUserId(victimId)
	rec.model:SetAttribute("CallingFor", if victim then victim.DisplayName else "")
	lastRobbed[victimId] = os.clock()
	if victim then
		S.EconomyService.notify(victim, `😱 {thief.DisplayName} grabbed {PepMath.displayName(rec.data)}! Catch them for a Tug-of-war!`, "alert")
	end
end

function StealService.completeSteal(thief: Player, rec: any)
	local victimId = rec.ownerId
	local victimPlot = S.PlotService.getByUserId(victimId)
	if victimPlot and rec.stolenFromPad then
		S.PlotService.vacate(victimPlot, rec.stolenFromPad, rec.data.id)
	end
	rec.stolenFromPad = nil
	rec.stealTime = nil
	rec.stealPos = nil
	rec.model:SetAttribute("CallingFor", nil)
	local td = S.DataService.get(thief)
	if td then
		td.stats.steals += 1
	end
	S.QuestService.bump(thief, "steals")
	local victim = Players:GetPlayerByUserId(victimId)
	if victim then
		local vd = S.DataService.get(victim)
		if vd then
			vd.stats.robbed += 1
		end
		S.EconomyService.notify(victim, `aww… {thief.DisplayName} got away with it. Lock 🔒 your Lab or go get one back!`, "soft")
		S.EconomyService.sync(victim)
	end
	S.MetricsService.log(thief, "steal_success", rec.data.rarity)
	if rec.data.rarity >= 4 then
		S.FoldexService.callout(`🏃 {thief.DisplayName} pulled off a {PepMath.displayName(rec.data)} heist!`, nil)
	end
end

-- Tug lost / thief died / thief left: the Pep hops back onto the owner's reserved pad.
function StealService.returnToOwner(rec: any)
	S.CarryService.detach(rec)
	rec.model:SetAttribute("CallingFor", nil)
	local ownerPlot = S.PlotService.getByUserId(rec.ownerId)
	local pad = rec.stolenFromPad
	rec.stolenFromPad = nil
	rec.stealTime = nil
	rec.stealPos = nil
	if ownerPlot then
		if not pad or (ownerPlot.padPeps[pad] ~= nil and ownerPlot.padPeps[pad] ~= rec.data.id) then
			local owner = Players:GetPlayerByUserId(rec.ownerId)
			pad = if owner then S.PlotService.freePadFor(owner) else S.PlotService.freePad(ownerPlot, 24)
		end
		if pad then
			S.PepService.placeOnPad(rec, ownerPlot, pad, rec.ownerId)
			fx:FireAllClients("Return", { pepId = rec.data.id })
			return
		end
	end
	S.PepService.destroy(rec)
end

return StealService
