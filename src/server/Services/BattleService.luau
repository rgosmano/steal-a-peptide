--!strict
-- BattleService: Pep battles in the Warlock's arena (ArenaService builds the place).
--  * Two podiums face each other on the compass star. Use a podium's "Battle!" prompt and you
--    step onto it with your best Pep (highest income) as your fighter. Nobody can lose a Pep: the
--    fighter is a copy that only exists on screen.
--  * When both podiums are taken the battle starts. Alone? Wait for a challenger, or pick
--    "Fight the Warlock" and his own Pep takes the other side.
--  * The fight is a tap race decided here on the server: each tap (BattleTap, rate-capped)
--    pushes the bar toward the other side; reaching the end wins at once, otherwise whoever
--    leads when time runs out. Every client in the arena sees the fight (BattleController).
--  * Winners earn coins (seconds of income), losers a small consolation; a short cooldown after.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local Format = require(Shared.Util.Format)
local RateLimiter = require(Shared.Util.RateLimiter)
local Remotes = require(Shared.Util.Remotes)

local BattleService = {}
local S: any
local B = Config.Battle
local battleRemote: RemoteEvent
local tapLimiter = RateLimiter.new(B.maxTapsPerSecond, B.maxTapsPerSecond)
local actionLimiter = RateLimiter.new(2, 3)
local promptLimiter = RateLimiter.new(1, 2)

type Side = {
	player: Player?, -- nil = the Warlock's Pep
	name: string,
	pep: { [string]: any },
	pepName: string,
	taps: number,
}

type Battle = {
	id: number,
	sides: { Side },
	value: number, -- -1 = left (side 1) wins .. +1 = right (side 2) wins
	phase: string, -- "countdown" | "fight" | "over"
	startsAt: number,
	endsAt: number,
	warlockCps: number,
	warlockAcc: number,
}

local podiums: { [number]: Player? } = {} -- 1 = left, 2 = right
local podiumCf: { [number]: CFrame } = {}
local battle: Battle? = nil
local nextId = 0
local cooldownUntil: { [Player]: number } = {}
local frozen: { [Player]: boolean } = {}

-- the Warlock's own Pep: a galaxy crown-snake in a starry cape
local WARLOCK_PEP = {
	id = "warlock",
	rarity = 5,
	chain = 7,
	colors = { 6, 7, 6, 7, 6, 7, 6 },
	shape = "crownsnake",
	mut = "galaxy",
	acc = "cape_starry",
}

local function sideOf(player: Player): number?
	local b = battle
	if b then
		for i, s in b.sides do
			if s.player == player then
				return i
			end
		end
	end
	for i = 1, 2 do
		if podiums[i] == player then
			return i
		end
	end
	return nil
end

local function arenaPlayers(): { Player }
	local out = {}
	for _, p in Players:GetPlayers() do
		if S.ArenaService.inside(p) then
			table.insert(out, p)
		end
	end
	return out
end

local function broadcast(phase: string, payload: any)
	for _, p in arenaPlayers() do
		battleRemote:FireClient(p, phase, payload)
	end
end

-- CarryService owns WalkSpeed / JumpHeight (it re-applies them all the time), so freeze through it
local function freeze(player: Player, on: boolean)
	if on and not frozen[player] then
		frozen[player] = true
		S.CarryService.setFrozen(player, true)
	elseif not on and frozen[player] then
		frozen[player] = nil
		S.CarryService.setFrozen(player, false)
	end
end

-- your fighter: the Pep with the highest income you own on a pad
local function bestPep(player: Player): (any?, string?)
	local best, bestIncome = nil, -1
	for _, rec in S.PepService.byOwner(player.UserId) do
		if rec.state == "Pad" and rec.model then
			local inc = rec.model:GetAttribute("Income") or 0
			if inc > bestIncome then
				best, bestIncome = rec, inc
			end
		end
	end
	if not best then
		return nil, nil
	end
	local d = best.data
	local copy = {
		id = "fighter" .. player.UserId,
		rarity = d.rarity,
		chain = d.chain,
		colors = table.clone(d.colors),
		shape = d.shape,
		hat = d.hat,
		golden = d.golden,
		mut = d.mut,
		acc = d.acc,
	}
	return copy, best.model:GetAttribute("DisplayName") or "Pep"
end

local function sideInfo(s: Side): any
	return { name = s.name, userId = if s.player then s.player.UserId else 0, pep = s.pep, pepName = s.pepName, warlock = s.player == nil }
end

local function stepOnto(player: Player, i: number)
	local char = player.Character
	local cf = podiumCf[i]
	if char and cf then
		char:PivotTo(cf * CFrame.new(0, 4.3, 0))
	end
end

-- ---------------------------------------------------------------- ending
local function reward(player: Player, share: number): number
	local income = S.EconomyService.incomePerSecond(player) or 0
	local prize = math.max(B.minReward, math.floor(income * B.rewardSeconds))
	local amount = math.floor(prize * share)
	if amount > 0 then
		S.EconomyService.addCoins(player, amount)
	end
	return amount
end

local function finish(b: Battle, winner: number)
	if b.phase == "over" then
		return
	end
	b.phase = "over"
	local vsWarlock = b.sides[1].player == nil or b.sides[2].player == nil
	local share = if vsWarlock then B.warlockShare else 1
	local prizes = { 0, 0 }
	for i, s in b.sides do
		local p = s.player
		if p and p.Parent then
			if winner == 0 then
				prizes[i] = reward(p, share * 0.5)
				S.EconomyService.notify(p, `🤝 A draw! +💰{Format.abbrev(prizes[i])}`, "info")
			elseif i == winner then
				prizes[i] = reward(p, share)
				local data = S.DataService.get(p)
				if data then
					data.stats.battleWins += 1
				end
				S.EconomyService.notify(p, `🏆 {s.pepName} wins the battle! +💰{Format.abbrev(prizes[i])}`, "good")
			else
				prizes[i] = reward(p, share * B.loseShare)
				S.EconomyService.notify(p, `So close! Here's +💰{Format.abbrev(prizes[i])} for a brave fight`, "soft")
			end
			S.EconomyService.sync(p)
			cooldownUntil[p] = os.clock() + B.cooldown
		end
	end
	broadcast("end", { id = b.id, winner = winner, value = b.value, prizes = prizes, taps = { b.sides[1].taps, b.sides[2].taps } })
	task.delay(3.2, function()
		for _, s in b.sides do
			local p = s.player
			if p then
				freeze(p, false)
				if p.Parent then
					battleRemote:FireClient(p, "clear", { id = b.id })
				end
			end
		end
		if battle == b then
			battle = nil
		end
		for i = 1, 2 do
			if podiums[i] and (b.sides[i].player == podiums[i]) then
				podiums[i] = nil
			end
		end
		broadcast("podiums", { left = podiums[1] and podiums[1].UserId or 0, right = podiums[2] and podiums[2].UserId or 0 })
	end)
end

-- ---------------------------------------------------------------- starting
local function start(sides: { Side })
	nextId += 1
	local now = os.clock()
	local b: Battle = {
		id = nextId,
		sides = sides,
		value = 0,
		phase = "countdown",
		startsAt = now + B.countdown,
		endsAt = now + B.countdown + B.duration,
		warlockCps = B.warlockCps[1] + math.random() * (B.warlockCps[2] - B.warlockCps[1]),
		warlockAcc = 0,
	}
	battle = b
	for i, s in sides do
		if s.player then
			freeze(s.player, true)
			stepOnto(s.player, i)
		end
	end
	broadcast("start", {
		id = b.id,
		left = sideInfo(sides[1]),
		right = sideInfo(sides[2]),
		countdown = B.countdown,
		duration = B.duration,
	})
end

local function tryStart()
	if battle then
		return
	end
	local a, b = podiums[1], podiums[2]
	if not a or not b then
		return
	end
	local pa, na = bestPep(a)
	local pb, nb = bestPep(b)
	if not pa or not pb then
		return
	end
	start({
		{ player = a, name = a.DisplayName, pep = pa, pepName = na or "Pep", taps = 0 },
		{ player = b, name = b.DisplayName, pep = pb, pepName = nb or "Pep", taps = 0 },
	})
end

-- ---------------------------------------------------------------- podiums
local function leavePodium(player: Player)
	local b = battle
	if b and b.phase ~= "over" then
		local i = sideOf(player)
		if i and b.sides[i].player == player then
			-- walking out mid-battle forfeits it (against the Warlock it just ends)
			if b.sides[3 - i].player == nil then
				b.phase = "over"
				broadcast("end", { id = b.id, winner = 3 - i, value = b.value, prizes = { 0, 0 }, taps = { b.sides[1].taps, b.sides[2].taps }, forfeit = true })
				battle = nil
			else
				finish(b, 3 - i)
			end
		end
	end
	for i = 1, 2 do
		if podiums[i] == player then
			podiums[i] = nil
		end
	end
	freeze(player, false)
	if player.Parent then
		battleRemote:FireClient(player, "clear", {})
	end
	broadcast("podiums", { left = podiums[1] and podiums[1].UserId or 0, right = podiums[2] and podiums[2].UserId or 0 })
end

local function join(player: Player, i: number)
	if not promptLimiter:check(player) or not S.ArenaService.inside(player) or not S.DataService.isReady(player) then
		return
	end
	if sideOf(player) or podiums[i] or (battle and battle.phase ~= "over") then
		return
	end
	if player:GetAttribute("Carrying") then
		return
	end
	local until_ = cooldownUntil[player]
	if until_ and os.clock() < until_ then
		S.EconomyService.notify(player, `Catch your breath! Ready in {math.ceil(until_ - os.clock())}s`, "info")
		return
	end
	local pep = bestPep(player)
	if not pep then
		S.EconomyService.notify(player, "You need a Pep on a pad in your Lab to battle!", "error")
		return
	end
	podiums[i] = player
	freeze(player, true)
	stepOnto(player, i)
	broadcast("podiums", { left = podiums[1] and podiums[1].UserId or 0, right = podiums[2] and podiums[2].UserId or 0 })
	if podiums[3 - i] then
		tryStart()
	else
		battleRemote:FireClient(player, "wait", { side = i })
	end
end

local function vsWarlock(player: Player)
	if battle or not S.ArenaService.inside(player) then
		return
	end
	local i = nil
	for k = 1, 2 do
		if podiums[k] == player then
			i = k
		end
	end
	if not i or podiums[3 - i] then
		return
	end
	local pep, pepName = bestPep(player)
	if not pep then
		return
	end
	local me: Side = { player = player, name = player.DisplayName, pep = pep, pepName = pepName or "Pep", taps = 0 }
	local him: Side = { player = nil, name = Config.Arena.name, pep = WARLOCK_PEP, pepName = "Stardust", taps = 0 }
	start(if i == 1 then { me, him } else { him, me })
end

function BattleService.release(player: Player)
	if sideOf(player) then
		leavePodium(player)
	end
end

-- ---------------------------------------------------------------- the race
local function onTap(player: Player)
	local b = battle
	if not b or b.phase ~= "fight" or not tapLimiter:check(player) then
		return
	end
	local i = sideOf(player)
	if not i or b.sides[i].player ~= player then
		return
	end
	b.sides[i].taps += 1
	b.value = math.clamp(b.value + (if i == 1 then -B.step else B.step), -1, 1)
	if math.abs(b.value) >= 1 then
		finish(b, if b.value < 0 then 1 else 2)
	end
end

local lastUpdate = 0
local function step(dt: number)
	local b = battle
	if not b or b.phase == "over" then
		return
	end
	local now = os.clock()
	if b.phase == "countdown" and now >= b.startsAt then
		b.phase = "fight"
		broadcast("fight", { id = b.id, endsIn = b.endsAt - now })
	end
	if b.phase ~= "fight" then
		return
	end
	-- the Warlock's Pep taps at its own wobbly pace
	for i, s in b.sides do
		if s.player == nil then
			local cps = b.warlockCps + 1.2 * math.sin(now * 1.7) + 0.6 * math.sin(now * 4.3)
			b.warlockAcc += math.max(0, cps) * dt
			while b.warlockAcc >= 1 and b.phase == "fight" do
				b.warlockAcc -= 1
				s.taps += 1
				b.value = math.clamp(b.value + (if i == 1 then -B.step else B.step), -1, 1)
				if math.abs(b.value) >= 1 then
					finish(b, if b.value < 0 then 1 else 2)
					return
				end
			end
		elseif not s.player.Parent or not S.ArenaService.inside(s.player) then
			leavePodium(s.player)
			return
		end
	end
	if now - lastUpdate >= 0.1 then
		lastUpdate = now
		broadcast("update", { id = b.id, value = b.value, taps = { b.sides[1].taps, b.sides[2].taps }, left = math.max(0, b.endsAt - now) })
	end
	if now >= b.endsAt then
		finish(b, if b.value < -0.001 then 1 elseif b.value > 0.001 then 2 else 0)
	end
end

-- ---------------------------------------------------------------- setup
local function buildPodiumPrompts()
	local arena = Workspace:WaitForChild("Arena", 30)
	if not arena then
		return
	end
	local origin = S.ArenaService.origin()
	-- side 1 (pink, left of the bar) stands at +X: the fight camera looks in from the entrance (-Z),
	-- so +X is on the left of the screen, matching the bar
	for i, x in { 12, -12 } do
		-- the podium faces the other one
		local pos = Vector3.new(x, 0, 0)
		podiumCf[i] = origin * CFrame.lookAt(pos, Vector3.new(-x, 0, 0))
		local pad = Instance.new("Part")
		pad.Name = "BattlePad" .. i
		pad.Shape = Enum.PartType.Cylinder
		pad.Size = Vector3.new(1.3, 6.4, 6.4)
		pad.CFrame = origin * CFrame.new(pos + Vector3.new(0, 0.65, 0)) * CFrame.Angles(0, 0, math.pi / 2)
		pad.Transparency = 1
		pad.Anchored = true
		pad.CanTouch = false
		pad.Parent = arena
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Battle!"
		prompt.ObjectText = if i == 1 then "Pink podium" else "Gold podium"
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 9
		prompt.RequiresLineOfSight = false
		prompt.Parent = pad
		prompt.Triggered:Connect(function(player: Player)
			join(player, i)
		end)
	end
end

function BattleService.init(services)
	S = services
	battleRemote = Remotes.get("Battle")
end

function BattleService.start()
	task.spawn(buildPodiumPrompts)
	Remotes.get("BattleTap").OnServerEvent:Connect(onTap)
	Remotes.get("BattleAction").OnServerEvent:Connect(function(player: Player, action: any)
		if not actionLimiter:check(player) then
			return
		end
		if action == "warlock" then
			vsWarlock(player)
		elseif action == "leave" then
			if not battle or battle.phase == "over" or not sideOf(player) or battle.sides[1].player ~= player and battle.sides[2].player ~= player then
				leavePodium(player)
			end
		end
	end)
	RunService.Heartbeat:Connect(step)
	-- leaving the arena / respawning / quitting takes you off your podium
	local function track(player: Player)
		player:GetAttributeChangedSignal("InArena"):Connect(function()
			if player:GetAttribute("InArena") ~= true and sideOf(player) then
				leavePodium(player)
			end
		end)
		player.CharacterRemoving:Connect(function()
			if sideOf(player) then
				leavePodium(player)
			end
			freeze(player, false)
		end)
	end
	for _, p in Players:GetPlayers() do
		track(p)
	end
	Players.PlayerAdded:Connect(track)
	Players.PlayerRemoving:Connect(function(player)
		if sideOf(player) then
			leavePodium(player)
		end
		cooldownUntil[player] = nil
		frozen[player] = nil
		tapLimiter:clear(player)
		actionLimiter:clear(player)
		promptLimiter:clear(player)
	end)
end

return BattleService
