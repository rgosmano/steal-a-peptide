--!strict
-- CarryService: grab / carry / bank with server-side validation
-- (alive, distance <= grabRange + latency slack, rate limit, ownership, free pad, not frozen).
-- Also owns WalkSpeed: carry slow, sticky/goo slow, tug freeze and winner boost all combine here.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local RateLimiter = require(Shared.Util.RateLimiter)
local Remotes = require(Shared.Util.Remotes)

local CarryService = {}
local S: any
local fx: RemoteEvent
local carrying: { [Player]: any } = {}
local slowUntil: { [Player]: { t: number, factor: number } } = {}
local boostUntil: { [Player]: { t: number, factor: number } } = {}
local frozen: { [Player]: boolean } = {}
local insideSince: { [Player]: number } = {}
local grabLimiter = RateLimiter.new(3, 3)
local putDownLimiter = RateLimiter.new(1, 2)

function CarryService.init(services)
	S = services
	fx = Remotes.get("Fx")
end

local function rootPart(player: Player): BasePart?
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not hum or hum.Health <= 0 then
		return nil
	end
	return char:FindFirstChild("HumanoidRootPart") :: BasePart?
end
CarryService.rootPart = rootPart

function CarryService.inReach(player: Player, pos: Vector3): boolean
	local hrp = rootPart(player)
	if not hrp then
		return false
	end
	return (hrp.Position - pos).Magnitude <= Config.Carry.grabRange + Config.Carry.rangeSlack
end

function CarryService.carried(player: Player): any
	return carrying[player]
end

function CarryService.isFrozen(player: Player): boolean
	return frozen[player] == true
end

-- Shared preconditions for every grab.
function CarryService.canGrab(player: Player): boolean
	if not S.DataService.isReady(player) or carrying[player] or frozen[player] then
		return false
	end
	local plot = S.PlotService.get(player)
	if not plot or plot.evolving then
		return false
	end
	if not grabLimiter:check(player) then
		return false
	end
	return rootPart(player) ~= nil
end

function CarryService.refreshSpeed(player: Player)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum then
		return
	end
	local now = os.clock()
	local speed = Config.Carry.baseWalkSpeed
	if carrying[player] then
		speed *= Config.Carry.speedMult
	end
	local slow = slowUntil[player]
	if slow and slow.t > now then
		speed *= slow.factor
	end
	local boost = boostUntil[player]
	if boost and boost.t > now then
		speed *= boost.factor
	end
	if frozen[player] then
		speed = 0
	end
	if math.abs(hum.WalkSpeed - speed) > 0.01 then
		hum.WalkSpeed = speed
	end
	hum.UseJumpPower = false
	local jump = if frozen[player] then 0 else 7.2
	if hum.JumpHeight ~= jump then
		hum.JumpHeight = jump
	end
end

function CarryService.setSlow(player: Player, factor: number, duration: number)
	local cur = slowUntil[player]
	local t = os.clock() + duration
	if not cur or cur.t < os.clock() or factor <= cur.factor then
		slowUntil[player] = { t = t, factor = factor }
	else
		cur.t = math.max(cur.t, t)
	end
	CarryService.refreshSpeed(player)
end

function CarryService.setBoost(player: Player, factor: number, duration: number)
	boostUntil[player] = { t = os.clock() + duration, factor = factor }
	CarryService.refreshSpeed(player)
end

function CarryService.setFrozen(player: Player, on: boolean)
	frozen[player] = if on then true else nil
	CarryService.refreshSpeed(player)
end

-- Attach a Pep to the player's head. kind = "belt" | "own" | "steal"
function CarryService.attach(player: Player, rec: any, kind: string, victimId: number?)
	local char = player.Character
	local head = char and char:FindFirstChild("Head") :: BasePart?
	if not head then
		return false
	end
	local fromPos = rec.root.Position
	S.PepService.setState(rec, "Carried")
	rec.carrierId = player.UserId
	rec.beltT = nil
	rec.root.Anchored = false
	rec.root.CFrame = head.CFrame * CFrame.new(0, head.Size.Y / 2 + 0.25, 0)
	local weld = Instance.new("WeldConstraint")
	weld.Name = "CarryWeld"
	weld.Part0 = head
	weld.Part1 = rec.root
	weld.Parent = rec.root
	S.PepService.refresh(rec)
	carrying[player] = rec
	player:SetAttribute("Carrying", rec.data.id)
	CarryService.refreshSpeed(player)
	fx:FireAllClients("Grab", {
		pepId = rec.data.id,
		playerId = player.UserId,
		from = fromPos,
		rarity = rec.data.rarity,
		golden = rec.data.golden == true,
		steal = kind == "steal",
		victimId = victimId,
	})
	return true
end

function CarryService.detach(rec: any)
	local weld = rec.root:FindFirstChild("CarryWeld")
	if weld then
		weld:Destroy()
	end
	rec.root.Anchored = true
	local carrierId = rec.carrierId
	if carrierId then
		local carrier = Players:GetPlayerByUserId(carrierId)
		if carrier then
			if carrying[carrier] == rec then
				carrying[carrier] = nil
			end
			carrier:SetAttribute("Carrying", nil)
			insideSince[carrier] = nil
			CarryService.refreshSpeed(carrier)
		end
	end
	rec.carrierId = nil
end

-- Used when the record is being destroyed while carried.
function CarryService.forceRelease(rec: any)
	CarryService.detach(rec)
end

function CarryService.tryBuyFromBelt(player: Player, rec: any)
	if rec.state ~= "Belt" or not CarryService.canGrab(player) then
		return
	end
	if not CarryService.inReach(player, rec.root.Position) then
		return
	end
	if S.PlotService.freePadCount(player) <= 0 then
		S.EconomyService.notify(player, "Your Lab is full! Get more pads 🛒 or trade a Pep.", "error")
		return
	end
	local data = S.DataService.get(player)
	local firstGrab = not data.firstGrabDone
	local free = rec.data.golden == true or (Config.FirstPepFree and firstGrab)
	if not free and not S.EconomyService.spend(player, rec.price) then
		S.EconomyService.notify(player, `Need 💰{rec.price}`, "error")
		return
	end
	rec.ownerId = player.UserId
	if not CarryService.attach(player, rec, "belt") then
		return
	end
	data.stats.grabs += 1
	data.rarities[tostring(rec.data.rarity)] = true
	S.QuestService.bump(player, "grabs")
	if firstGrab then
		data.firstGrabDone = true
		S.MetricsService.log(player, "first_grab_seconds", math.floor(S.SessionService.sessionSeconds(player)))
		S.EconomyService.notify(player, "Your first Pep is free! 🎁 Take it home 🏠", "good")
	end
	if rec.data.golden then
		S.FoldexService.callout(`✨ {player.DisplayName} got the GOLDEN Pep! ✨`, Config.GoldColor)
	elseif rec.data.rarity >= 4 or rec.data.mut then
		local r = Config.Rarities[rec.data.rarity]
		local mut = S.ConfigService.Math.mutation(rec.data.mut)
		local label = if mut then `{mut.icon} {string.upper(mut.name)} {string.upper(r.name)}` else string.upper(r.name)
		S.FoldexService.callout(`{player.DisplayName} grabbed a {label}!`, if r.name == "Secret" then Color3.new(1, 1, 1) else r.color)
	end
	S.EconomyService.sync(player)
end

function CarryService.tryPickUpOwn(player: Player, rec: any)
	if rec.state ~= "Pad" or rec.ownerId ~= player.UserId or not CarryService.canGrab(player) then
		return
	end
	if not CarryService.inReach(player, rec.root.Position) then
		return
	end
	local plot = S.PlotService.get(player)
	S.PlotService.vacate(plot, rec.padIndex, rec.data.id)
	rec.holdUntilExit = true -- don't instantly re-bank it; it's going to the Folding Chamber
	CarryService.attach(player, rec, "own")
	S.EconomyService.sync(player)
end

function CarryService.bank(player: Player, rec: any, pad: number): boolean
	local plot = S.PlotService.get(player)
	if not plot then
		return false
	end
	local stolen = rec.ownerId ~= player.UserId
	if stolen and rec.stealPos and rec.stealTime then
		-- anti-teleport: you can't have run home faster than the fastest legal speed
		local minTime = (rec.stealPos - plot.pads[pad].Position).Magnitude / Config.Carry.maxThiefSpeed
		if os.clock() - rec.stealTime < minTime * 0.8 then
			return false
		end
	end
	local fromPos = rec.root.Position
	CarryService.detach(rec)
	local victimId = rec.ownerId
	if stolen then
		S.StealService.completeSteal(player, rec)
	end
	S.PepService.placeOnPad(rec, plot, pad, player.UserId)
	local data = S.DataService.get(player)
	if data then
		data.rarities[tostring(rec.data.rarity)] = true
	end
	S.QuestService.bump(player, "banks", 1, true)
	fx:FireAllClients("Bank", {
		pepId = rec.data.id,
		from = fromPos,
		to = rec.root.Position,
		stolen = stolen,
		thiefId = player.UserId,
		victimId = if stolen then victimId else nil,
		income = rec.model:GetAttribute("Income"),
	})
	S.EconomyService.sync(player)
	return true
end

-- PUT DOWN button / Q: changed your mind about the Pep on your head. Only inside your own Lab:
-- outside it you have to walk the Pep home (no teleporting it to a pad, no dropping a steal).
-- * Your own Pep goes on the free pad nearest you (any free pad if that floor is full).
--   It doesn't count toward "bank" tasks, so put-down can't farm them.
-- * Someone else's Pep goes back onto its owner's pad (you gave up the steal).
-- Not while frozen (tug-of-war, bubbled).
function CarryService.putDown(player: Player)
	local rec = carrying[player]
	if not rec or frozen[player] or not putDownLimiter:check(player) then
		return
	end
	local plot = S.PlotService.get(player)
	local hrp = rootPart(player)
	if not plot or not hrp or not S.PlotService.isInside(plot, hrp.Position) then
		S.EconomyService.notify(player, "Bring it into your Lab to put it down 🏠", "info")
		return
	end
	if rec.ownerId ~= player.UserId then
		S.StealService.returnToOwner(rec)
		S.EconomyService.notify(player, "You put it back. It hopped home to its owner 🏠", "soft")
		return
	end
	if plot.evolving then
		return
	end
	local best: number? = nil
	do
		local bestDist = math.huge
		for _, k in S.PlotService.usable(player) do
			if plot.padPeps[k] == nil then
				local p = plot.pads[k].Position
				local d = (p - hrp.Position).Magnitude + (if math.abs(p.Y - hrp.Position.Y) < 7 then 0 else 1000)
				if d < bestDist then
					best, bestDist = k, d
				end
			end
		end
	end
	best = best or S.PlotService.freePadFor(player)
	if not best then
		S.EconomyService.notify(player, "Your Lab is full! Trade a Pep or get more pads 🛒", "error")
		return
	end
	local fromPos = rec.root.Position
	CarryService.detach(rec)
	S.PepService.placeOnPad(rec, plot, best, player.UserId)
	fx:FireAllClients("Bank", {
		pepId = rec.data.id,
		from = fromPos,
		to = rec.root.Position,
		stolen = false,
		thiefId = player.UserId,
		income = rec.model:GetAttribute("Income"),
	})
	S.EconomyService.sync(player)
end

-- Death / leaving while carrying: own Peps go home to your Lab, stolen ones go back to their owner.
function CarryService.dropHome(player: Player)
	local rec = carrying[player]
	if not rec then
		return
	end
	if rec.ownerId ~= player.UserId then
		S.StealService.returnToOwner(rec)
		return
	end
	CarryService.detach(rec)
	local plot = S.PlotService.get(player)
	local pad = plot and S.PlotService.freePadFor(player)
	if plot and pad then
		S.PepService.placeOnPad(rec, plot, pad, player.UserId)
	else
		S.PepService.destroy(rec)
	end
end

function CarryService.start()
	Remotes.get("PutDown").OnServerEvent:Connect(function(player)
		CarryService.putDown(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		grabLimiter:clear(player)
		putDownLimiter:clear(player)
		slowUntil[player] = nil
		boostUntil[player] = nil
		frozen[player] = nil
		insideSince[player] = nil
	end)

	task.spawn(function()
		while true do
			task.wait(0.1)
			local now = os.clock()
			for _, player in Players:GetPlayers() do
				CarryService.refreshSpeed(player)
			end
			for player, rec in carrying do
				if frozen[player] or not player.Parent then
					continue
				end
				local hrp = rootPart(player)
				local plot = S.PlotService.get(player)
				if not hrp or not plot or plot.evolving then
					continue
				end
				if not S.PlotService.isInside(plot, hrp.Position) then
					insideSince[player] = nil
					rec.holdUntilExit = nil
					continue
				end
				if rec.holdUntilExit then
					continue
				end
				insideSince[player] = insideSince[player] or now
				local best, bestDist = nil, Config.Carry.bankRange
				for _, k in S.PlotService.usable(player) do
					if plot.padPeps[k] == nil then
						local p = plot.pads[k].Position
						local d = Vector2.new(p.X - hrp.Position.X, p.Z - hrp.Position.Z).Magnitude
						-- same floor only (upstairs pads sit right above ground pads)
						if d < bestDist and math.abs(p.Y - hrp.Position.Y) < 7 then
							best, bestDist = k, d
						end
					end
				end
				if not best and now - (insideSince[player] :: number) > Config.Carry.autoBankDelay then
					best = S.PlotService.freePadFor(player)
					if not best then
						S.EconomyService.notify(player, "Your Lab is full! Trade a Pep or get more pads 🛒", "error")
						insideSince[player] = now + 5
					end
				end
				if best then
					CarryService.bank(player, rec, best)
				end
			end
		end
	end)
end

return CarryService
