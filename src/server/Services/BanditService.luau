--!strict
-- BanditService: the Bead Bandit, a PvE raider so even a 1-player server gets chases.
-- Every few minutes it picks an UNLOCKED Lab with Peps on the ground floor, walks over the
-- bridge, grabs one and runs back toward the plaza. Anyone who touches it catches it: the Pep
-- goes home and the catcher gets a coin prize (helping a friend counts!). Lock your bubble while
-- it's on the way and it bonks off. Bubble Turrets and the Bubble Wand freeze it.
-- Low punishment: if it escapes, the Pep wriggles free and hops home — you only miss the prize.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local Format = require(Shared.Util.Format)
local PepBuilder = require(Shared.Util.PepBuilder)
local PepMath = require(Shared.Util.PepMath)
local Remotes = require(Shared.Util.Remotes)

type Raid = {
	plot: any,
	ownerId: number,
	model: Model,
	pos: Vector3,
	path: { Vector3 },
	i: number,
	rec: any?,
	targetId: string,
	targetPad: number,
	carrying: boolean,
	fleeing: boolean,
	frozenUntil: number,
	immuneUntil: number,
	t0: number,
}

local BanditService = {}
local S: any
local fx: RemoteEvent
local raid: Raid? = nil
local B = Config.Bandit

function BanditService.init(services)
	S = services
	fx = Remotes.get("Fx")
end

function BanditService.current(): Raid?
	return raid
end

local function nameTag(): BillboardGui
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(170, 34)
	bb.AlwaysOnTop = true
	bb.MaxDistance = 160
	bb.LightInfluence = 0
	local l = Instance.new("TextLabel")
	l.Size = UDim2.fromScale(1, 1)
	l.BackgroundTransparency = 1
	l.Text = "🦝 BEAD BANDIT"
	l.TextScaled = true
	l.Font = Enum.Font.FredokaOne
	l.TextColor3 = Color3.fromRGB(255, 120, 120)
	l.TextStrokeTransparency = 0.1
	l.Parent = bb
	return bb
end

-- The hooded candy rogue (art/BanditKit.glb → ReplicatedStorage.Art.Bandit). The server only
-- moves an invisible Root at her feet; every client dresses and animates her
-- (BanditController) from the attributes set here.
local USE_ART = false
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude
local function buildArtModel(): Model
	local m = Instance.new("Model")
	m.Name = "BeadBandit"
	m:SetAttribute("Look", "art")
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(2, 0.2, 2)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.Parent = m
	m.PrimaryPart = root
	local bb = nameTag()
	bb.StudsOffset = Vector3.new(0, 8.6, 0)
	bb.Parent = root
	return m
end

local function buildModel(): Model
	local art = ReplicatedStorage:FindFirstChild("Art")
	USE_ART = art ~= nil and art:FindFirstChild("Bandit") ~= nil
	if USE_ART then
		return buildArtModel()
	end
	local m = PepBuilder.build({ id = "Bandit", rarity = 3, chain = 3, colors = { 13, 6, 13 }, shape = "chain", hat = "tophat" })
	m.Name = "BeadBandit"
	local head = m:FindFirstChild("B1") :: BasePart?
	if head then
		-- a little robber mask across the eyes
		local mask = Instance.new("Part")
		mask.Name = "Mask"
		mask.Size = Vector3.new(1.75, 0.42, 0.25)
		mask.Color = Color3.fromRGB(30, 25, 40)
		mask.CanCollide = false
		mask.Massless = true
		mask.CFrame = head.CFrame * CFrame.new(0, 0.2, -0.82)
		mask.Parent = m
		local w = Instance.new("WeldConstraint")
		w.Part0 = head
		w.Part1 = mask
		w.Parent = mask
		local bb = nameTag()
		bb.StudsOffset = Vector3.new(0, 4.5, 0)
		bb.Parent = head
	end
	m:ScaleTo(1.4)
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") then
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
		end
	end
	return m
end

local function L(plot: any, x: number, z: number): Vector3
	return (plot.cframe * CFrame.new(x, 0, z)).Position + Vector3.new(0, 0.4, 0)
end

-- A Lab is a target if its owner is here, it isn't locked/evolving, and has a Pep on the ground floor.
local function pickTarget(forcePlot: any?): (any?, any?)
	local options = {}
	for _, plot in S.PlotService.all() do
		if forcePlot and plot ~= forcePlot then
			continue
		end
		local owner = plot.ownerId and Players:GetPlayerByUserId(plot.ownerId)
		if not owner or not S.DataService.isReady(owner) or plot.evolving or S.MembraneService.isLocked(plot) then
			continue
		end
		for _, rec in S.PepService.byOwner(owner.UserId) do
			if rec.state == "Pad" and rec.plotIndex == plot.index and rec.padIndex and rec.padIndex <= 24 then
				table.insert(options, { plot = plot, rec = rec })
			end
		end
	end
	if #options == 0 then
		return nil, nil
	end
	local pick = options[S.ConfigService.rng:NextInteger(1, #options)]
	return pick.plot, pick.rec
end

local function reward(player: Player, scale: number): number
	local amount = math.floor(math.max(B.rewardMin, S.EconomyService.incomePerSecond(player) * B.rewardSeconds) * scale)
	S.EconomyService.addCoins(player, amount)
	S.EconomyService.sync(player)
	return amount
end

local function finish(how: string, by: Player?)
	local r = raid
	if not r then
		return
	end
	raid = nil
	r.model:SetAttribute("Ended", how) -- clients play the dizzy spin / run-off
	r.model:SetAttribute("Carrying", false)
	local rec = r.rec
	if rec and S.PepService.get(rec.data.id) == rec and r.carrying then
		rec.model:SetAttribute("CallingFor", nil)
		S.StealService.returnToOwner(rec)
	end
	fx:FireAllClients("Bandit", { phase = how, plotIndex = r.plot.index, ownerId = r.ownerId, by = by and by.UserId or 0, pos = r.pos })
	task.delay(if how == "escaped" then 0.2 else 0.6, function()
		r.model:Destroy()
	end)
end

local function catch(player: Player)
	local r = raid :: Raid
	local owner = Players:GetPlayerByUserId(r.ownerId)
	if r.carrying then
		local amount = reward(player, 1)
		S.EconomyService.notify(player, `🦝 You caught the Bead Bandit! +💰{Format.abbrev(amount)}`, "good")
		if owner and owner ~= player then
			S.EconomyService.notify(owner, `🦝 {player.DisplayName} caught the Bandit — your Pep is home! 💕`, "good")
		end
		S.FoldexService.callout(`🦝 {player.DisplayName} caught the Bead Bandit!`, Color3.fromRGB(255, 200, 120))
		finish("caught", player)
	else
		local amount = reward(player, 1 / 3)
		S.EconomyService.notify(player, `🦝 You scared the Bandit off! +💰{Format.abbrev(amount)}`, "good")
		finish("scared", player)
	end
end

function BanditService.freeze(seconds: number): boolean
	local r = raid
	if not r then
		return false
	end
	local now = os.clock()
	if now < r.immuneUntil then
		return false
	end
	r.frozenUntil = now + seconds
	r.immuneUntil = now + seconds + 3
	r.model:SetAttribute("FrozenUntil", Workspace:GetServerTimeNow() + seconds)
	fx:FireAllClients("BanditBubbled", { seconds = seconds })
	return true
end

-- Starts a raid now. Returns false if one is running or no Lab qualifies.
function BanditService.spawn(forcePlot: any?): boolean
	if raid then
		return false
	end
	local plot, rec = pickTarget(forcePlot)
	if not plot or not rec then
		return false
	end
	local start = L(plot, 0, -82)
	local padPos = (rec.root.Position :: Vector3) * Vector3.new(1, 0, 1) + Vector3.new(0, start.Y, 0)
	local model = buildModel()
	model:PivotTo(CFrame.new(start))
	model.Parent = Workspace
	raid = {
		plot = plot,
		ownerId = plot.ownerId,
		model = model,
		pos = start,
		-- plaza -> bridge -> doorway -> the Pep's pad (then the same way back + off the plaza)
		path = { L(plot, 0, -42), L(plot, 0, -24), padPos },
		i = 1,
		rec = nil,
		targetId = rec.data.id,
		targetPad = rec.padIndex,
		carrying = false,
		fleeing = false,
		frozenUntil = 0,
		immuneUntil = 0,
		t0 = os.clock(),
	}
	local owner = Players:GetPlayerByUserId(plot.ownerId)
	if owner then
		S.EconomyService.notify(owner, "🦝 A Bead Bandit is sneaking toward your Lab! Lock 🔒 it or catch it!", "alert")
	end
	fx:FireAllClients("Bandit", { phase = "incoming", plotIndex = plot.index, ownerId = plot.ownerId })
	return true
end

local function flee(r: Raid)
	r.fleeing = true
	r.model:SetAttribute("Fleeing", true)
	local plot = r.plot
	r.path = { L(plot, 0, -24), L(plot, 0, -42), L(plot, 0, -82), L(plot, 0, -110) }
	r.i = 1
end

local function step(dt: number)
	local r = raid
	if not r then
		return
	end
	local now = os.clock()
	-- give up after a minute no matter what (stuck / nobody around)
	if now - r.t0 > 60 then
		finish("escaped", nil)
		return
	end
	-- catching: any live player touching it
	for _, p in Players:GetPlayers() do
		local hrp = S.CarryService.rootPart(p)
		if hrp and (hrp.Position - r.pos).Magnitude <= B.catchRange then
			catch(p)
			return
		end
	end
	-- the Pep it targeted is gone (sold, owner left...) -> run off
	if not r.carrying and not r.fleeing then
		local target = S.PepService.get(r.targetId)
		if not target or target.state ~= "Pad" or target.padIndex ~= r.targetPad then
			flee(r)
		elseif S.MembraneService.isLocked(r.plot) then
			local owner = Players:GetPlayerByUserId(r.ownerId)
			if owner then
				S.EconomyService.notify(owner, "🦝 BONK! The Bandit bounced off your bubble!", "good")
			end
			fx:FireAllClients("Bandit", { phase = "bonked", plotIndex = r.plot.index, ownerId = r.ownerId, pos = r.pos })
			flee(r)
		end
	end
	if r.carrying and r.rec and S.PepService.get(r.rec.data.id) ~= r.rec then
		r.carrying = false -- owner left / Pep destroyed: just run
		r.rec = nil
		r.model:SetAttribute("Carrying", false)
	end
	if now < r.frozenUntil then
		return
	end
	local target = r.path[r.i]
	if not target then
		finish(if r.carrying then "escaped" else "left", nil)
		return
	end
	local delta = target - r.pos
	local dist = delta.Magnitude
	local move = B.speed * dt
	if dist <= move then
		r.pos = target
		r.i += 1
		-- reached the pad: grab
		if not r.fleeing and r.i > #r.path then
			local rec = S.PepService.get(r.targetId)
			if rec and rec.state == "Pad" and rec.padIndex == r.targetPad then
				S.PlotService.vacate(r.plot, rec.padIndex, rec.data.id)
				rec.stolenFromPad = rec.padIndex
				S.PepService.setState(rec, "Carried")
				local owner = Players:GetPlayerByUserId(r.ownerId)
				rec.model:SetAttribute("CallingFor", if owner then owner.DisplayName else "")
				r.rec = rec
				r.carrying = true
				r.model:SetAttribute("Carrying", true)
				local name = PepMath.displayName(rec.data)
				if owner then
					S.EconomyService.notify(owner, `🦝 The Bandit grabbed {name}! CATCH IT!`, "alert")
					S.FoldexService.callout(`🦝 The Bead Bandit is robbing {owner.DisplayName}'s Lab! Catch it!`, Color3.fromRGB(255, 120, 120))
				end
				fx:FireAllClients("Bandit", { phase = "grab", plotIndex = r.plot.index, ownerId = r.ownerId, pepId = rec.data.id })
			end
			flee(r)
		end
	else
		r.pos += delta.Unit * move
	end
	-- face where it's going (the old bead look waddles; the art look is animated on clients)
	local dir = (r.path[r.i] or r.pos) - r.pos
	local look = if dir.Magnitude > 0.05 then Vector3.new(dir.X, 0, dir.Z) else Vector3.new(0, 0, 1)
	local at = r.pos
	if USE_ART then
		-- stand on whatever is underneath (bridges and floors sit above the path height), so the
		-- Pep on her head and the bubble line up with the feet every client draws
		local ignore: { Instance } = { r.model }
		local pepsFolder = Workspace:FindFirstChild("Peps")
		if pepsFolder then
			table.insert(ignore, pepsFolder)
		end
		for _, p in Players:GetPlayers() do
			if p.Character then
				table.insert(ignore, p.Character)
			end
		end
		groundParams.FilterDescendantsInstances = ignore
		local hit = Workspace:Raycast(r.pos + Vector3.new(0, 4, 0), Vector3.new(0, -14, 0), groundParams)
		if hit then
			at = Vector3.new(r.pos.X, hit.Position.Y, r.pos.Z)
		end
	end
	local bob = if USE_ART then 0 else math.abs(math.sin(now * 10)) * 0.5
	local cf = CFrame.lookAt(at + Vector3.new(0, bob, 0), at + Vector3.new(0, bob, 0) + look)
	r.model:PivotTo(cf)
	if r.carrying and r.rec then
		-- on top of her hood, held up by both hands
		r.rec.model:PivotTo(cf * CFrame.new(0, if USE_ART then 7.0 else 5.5, 0))
	end
end

function BanditService.start()
	RunService.Heartbeat:Connect(function(dt)
		local ok, err = pcall(step, dt)
		if not ok then
			warn("[BanditService]", err)
			if raid then
				finish("left", nil)
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(S.ConfigService.rng:NextNumber(B.minInterval, B.maxInterval))
			BanditService.spawn(nil)
		end
	end)
	if RunService:IsStudio() then
		-- Studio test hook: Workspace attribute DebugBandit = true sends a Bandit right now.
		Workspace:GetAttributeChangedSignal("DebugBandit"):Connect(function()
			if Workspace:GetAttribute("DebugBandit") == true then
				Workspace:SetAttribute("DebugBandit", false)
				BanditService.spawn(nil)
			end
		end)
	end
end

return BanditService
