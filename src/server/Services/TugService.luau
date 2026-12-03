--!strict
-- TugService: if the owner tags the thief, both freeze and mash/tap for 5 s. The bar decides who
-- keeps the Pep (comeback agency for the victim). Taps are counted on the server, rate-capped.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local RateLimiter = require(Shared.Util.RateLimiter)
local Remotes = require(Shared.Util.Remotes)

type Tug = {
	thief: Player,
	owner: Player,
	rec: any,
	value: number, -- +1 = owner wins, -1 = thief wins
	endsAt: number,
	over: boolean,
}

local TugService = {}
local S: any
local tugRemote: RemoteEvent
local fx: RemoteEvent
local active: { [Player]: Tug } = {}
local pairCooldown: { [string]: number } = {}
local immuneUntil: { [Player]: number } = {}
local tapLimiter = RateLimiter.new(Config.Tug.maxTapsPerSecond, Config.Tug.maxTapsPerSecond)

function TugService.init(services)
	S = services
	tugRemote = Remotes.get("Tug")
	fx = Remotes.get("Fx")
end

function TugService.inTug(player: Player): boolean
	return active[player] ~= nil
end

local function finish(tug: Tug, forcedWinner: Player?)
	if tug.over then
		return
	end
	tug.over = true
	active[tug.thief] = nil
	active[tug.owner] = nil
	S.CarryService.setFrozen(tug.thief, false)
	S.CarryService.setFrozen(tug.owner, false)
	local winner = forcedWinner or (if tug.value >= 0 then tug.owner else tug.thief) -- tie goes to the defender
	local loser = if winner == tug.owner then tug.thief else tug.owner
	pairCooldown[tug.thief.UserId .. ":" .. tug.owner.UserId] = os.clock() + Config.Tug.pairCooldown

	local rec = tug.rec
	local pos = if rec.root and rec.root.Parent then rec.root.Position else Vector3.zero
	if winner == tug.owner then
		if S.PepService.get(rec.data.id) == rec and rec.state == "Carried" then
			S.StealService.returnToOwner(rec)
		end
		S.EconomyService.notify(tug.owner, "💪 YOU WON THE TUG! Your Pep is home.", "good")
		S.EconomyService.notify(tug.thief, "aww… they pulled it back!", "soft")
	else
		immuneUntil[tug.thief] = os.clock() + Config.Tug.winnerImmunity
		S.CarryService.setBoost(tug.thief, Config.Tug.winnerBoost, Config.Tug.boostDuration)
		S.EconomyService.notify(tug.thief, "💨 YOU WON! RUN!", "good")
		S.EconomyService.notify(tug.owner, "aww… so close! Chase them!", "soft")
	end
	local wd = S.DataService.get(winner)
	if wd then
		wd.stats.tugWins += 1
	end
	S.QuestService.bump(winner, "tugWins")
	for _, p in { tug.thief, tug.owner } do
		if p.Parent then
			tugRemote:FireClient(p, "end", { won = p == winner })
		end
	end
	fx:FireAllClients("TugEnd", { winnerId = winner.UserId, loserId = loser.UserId, pos = pos })
	S.MetricsService.log(tug.owner, "tug_result", if winner == tug.owner then 1 else 0, "owner")
	S.MetricsService.log(tug.thief, "tug_result", if winner == tug.thief then 1 else 0, "thief")
end

local function start(thief: Player, owner: Player, rec: any)
	local tug: Tug = {
		thief = thief,
		owner = owner,
		rec = rec,
		value = 0,
		endsAt = os.clock() + Config.Tug.duration,
		over = false,
	}
	active[thief] = tug
	active[owner] = tug
	S.CarryService.setFrozen(thief, true)
	S.CarryService.setFrozen(owner, true)
	tugRemote:FireClient(thief, "start", { role = "thief", opponent = owner.DisplayName, duration = Config.Tug.duration })
	tugRemote:FireClient(owner, "start", { role = "owner", opponent = thief.DisplayName, duration = Config.Tug.duration })
	fx:FireAllClients("TugStart", { thiefId = thief.UserId, ownerId = owner.UserId, pepId = rec.data.id })
	task.delay(Config.Tug.duration, function()
		finish(tug)
	end)
end

function TugService.cancelFor(player: Player)
	local tug = active[player]
	if tug then
		finish(tug, if player == tug.thief then tug.owner else tug.thief)
	end
end

function TugService.start()
	Remotes.get("TugTap").OnServerEvent:Connect(function(player: Player)
		local tug = active[player]
		if not tug or tug.over or not tapLimiter:check(player) then
			return
		end
		local dir = if player == tug.owner then 1 else -1
		tug.value = math.clamp(tug.value + dir * Config.Tug.step, -1, 1)
		tugRemote:FireClient(tug.thief, "update", { value = tug.value })
		tugRemote:FireClient(tug.owner, "update", { value = tug.value })
		if math.abs(tug.value) >= 1 then
			finish(tug)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		TugService.cancelFor(player)
		tapLimiter:clear(player)
		immuneUntil[player] = nil
	end)

	-- Tag detection: owner within triggerRange of the thief carrying their Pep.
	task.spawn(function()
		while true do
			task.wait(0.1)
			local now = os.clock()
			for _, thief in Players:GetPlayers() do
				local rec = S.CarryService.carried(thief)
				if not rec or rec.ownerId == thief.UserId or active[thief] then
					continue
				end
				if (immuneUntil[thief] or 0) > now then
					continue
				end
				local owner = Players:GetPlayerByUserId(rec.ownerId)
				if not owner or active[owner] or S.CarryService.carried(owner) then
					continue
				end
				if (pairCooldown[thief.UserId .. ":" .. owner.UserId] or 0) > now then
					continue
				end
				local a = S.CarryService.rootPart(thief)
				local b = S.CarryService.rootPart(owner)
				if a and b and (a.Position - b.Position).Magnitude <= Config.Tug.triggerRange then
					start(thief, owner, rec)
				end
			end
		end
	end)
end

return TugService
