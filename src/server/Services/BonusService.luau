--!strict
-- BonusService: the simulator bonuses (all free, never sold).
--  * Lucky Wheel (west plaza, art/WheelKit.glb → ReplicatedStorage.Art.Wheel, tools/blender/wheel_kit.py):
--    one free spin a day + bonus spins (playtime gift). The server picks the segment from the shown
--    weights, tells every client the wheel's start and end angle (they all see the same spin), then pays
--    out when it stops. Capsule prizes become free capsules at Professor Posy's stand.
--  * Gumball machines (the two fair machines by the spawn): a free gumball every Config cooldown, each.
--  * Boosts: Sugar Rush (x2 coins, EconomyService.incomePerSecond) and Coin Magnet (auto-collect,
--    EconomyService's income tick). Seconds left are saved and only count down while you're online.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local Format = require(Shared.Util.Format)
local RateLimiter = require(Shared.Util.RateLimiter)
local Remotes = require(Shared.Util.Remotes)

local BonusService = {}
local S: any
local fx: RemoteEvent
local B = Config.Bonus
local W = B.wheel
local rng = Random.new()
local limiter = RateLimiter.new(1, 3)
local wheelRoot: BasePart? = nil
local wheelStand: Model? = nil
local wheelPhi = 0 -- the wheel's angle (radians, counter-clockwise seen from the front)
local wheelBusyUntil = 0
local machines: { [string]: BasePart } = {} -- dispenser id -> its base part (prompt + distance checks)

local COLORS: { [string]: Color3 } = {
	Cream = Color3.fromRGB(255, 246, 236),
	Pink = Color3.fromRGB(255, 120, 178),
	Mint = Color3.fromRGB(130, 228, 190),
	Yellow = Color3.fromRGB(255, 214, 90),
	Lilac = Color3.fromRGB(190, 150, 255),
	Sky = Color3.fromRGB(120, 196, 255),
	White = Color3.fromRGB(255, 255, 255),
	Gold = Color3.fromRGB(240, 192, 82),
	Gem = Color3.fromRGB(255, 110, 190),
	Cloud = Color3.fromRGB(255, 214, 236),
}

local function today(): number
	return os.time() // 86400
end

-- ---------------------------------------------------------------- boosts
function BonusService.boostLeft(player: Player, id: string): number
	local d = S.DataService.get(player)
	return d and d.bonus.boosts[id] or 0
end

function BonusService.active(player: Player, id: string): boolean
	return BonusService.boostLeft(player, id) > 0
end

function BonusService.incomeMult(player: Player): number
	return if BonusService.active(player, "sugar") then 2 else 1
end

local function publishBoosts(player: Player)
	local d = S.DataService.get(player)
	if not d then
		return
	end
	local now = Workspace:GetServerTimeNow()
	for id in B.boosts do
		local left = d.bonus.boosts[id] or 0
		player:SetAttribute("BoostEnds_" .. id, if left > 0 then now + left else nil)
	end
end

function BonusService.addBoost(player: Player, id: string, seconds: number)
	local d = S.DataService.get(player)
	if not d or not B.boosts[id] then
		return
	end
	d.bonus.boosts[id] = math.min((d.bonus.boosts[id] or 0) + seconds, B.maxBoostSeconds)
	publishBoosts(player)
	fx:FireClient(player, "BoostAdded", { id = id, seconds = seconds })
end

function BonusService.addSpins(player: Player, n: number)
	local d = S.DataService.get(player)
	if not d then
		return
	end
	d.bonus.spins = math.min(d.bonus.spins + n, 1000)
	S.EconomyService.sync(player)
end

function BonusService.clientState(player: Player): any
	local d = S.DataService.get(player)
	if not d then
		return nil
	end
	return {
		freeSpin = d.bonus.spinDay ~= today(),
		spins = d.bonus.spins,
		dispense = d.bonus.dispense,
		now = os.time(),
	}
end

-- ---------------------------------------------------------------- prizes
local function coinsFor(player: Player, seconds: number, min: number): number
	return math.max(min, math.floor(S.EconomyService.incomePerSecond(player) * seconds))
end

local function prizeText(p: any, amount: number?): string
	if p.kind == "coins" then
		return `💰{Format.abbrev(amount or 0)}`
	elseif p.kind == "boost" then
		return `{B.boosts[p.boost].name} ({p.minutes} min)`
	else
		return `a free {Config.Gacha.tiers[p.tier].name}`
	end
end

local function award(player: Player, p: any): string
	local d = S.DataService.get(player)
	if not d then
		return ""
	end
	if p.kind == "coins" then
		local amount = coinsFor(player, p.seconds, p.min)
		S.EconomyService.addCoins(player, amount)
		return prizeText(p, amount)
	elseif p.kind == "boost" then
		BonusService.addBoost(player, p.boost, p.minutes * 60)
	else
		d.gacha.free[p.tier] = (d.gacha.free[p.tier] or 0) + 1
	end
	return prizeText(p)
end

-- ---------------------------------------------------------------- the wheel
local function pickPrize(): number
	local total = 0
	for _, p in W.prizes do
		total += p.weight
	end
	local roll = rng:NextNumber() * total
	for i, p in W.prizes do
		roll -= p.weight
		if roll <= 0 then
			return i
		end
	end
	return 1
end

local function spin(player: Player)
	local d = S.DataService.get(player)
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not d or not wheelRoot or not hrp or (hrp.Position - wheelRoot.Position).Magnitude > W.talkRange + 8 then
		return
	end
	if os.clock() < wheelBusyUntil then
		S.EconomyService.notify(player, "🎡 The wheel is still spinning, one sec!")
		return
	end
	local free = d.bonus.spinDay ~= today()
	if not free and d.bonus.spins <= 0 then
		S.EconomyService.notify(player, "🎡 Out of spins! A new free spin comes tomorrow (or from a playtime gift).", "error")
		return
	end
	if free then
		d.bonus.spinDay = today()
	else
		d.bonus.spins -= 1
	end
	local index = pickPrize()
	local n = #W.prizes
	local step = 2 * math.pi / n
	-- land segment `index` under the pointer: wheel angle = its offset (mod a turn), +4..6 turns,
	-- and a little jitter inside the segment so it doesn't always stop dead centre
	local target = (index - 1) * step + (rng:NextNumber() - 0.5) * step * 0.6
	local base = wheelPhi - (wheelPhi % (2 * math.pi))
	local to = base + 2 * math.pi * rng:NextInteger(4, 6) + target
	local from = wheelPhi
	wheelPhi = to
	if wheelStand then
		wheelStand:SetAttribute("Phi", to) -- where late joiners first see it
	end
	wheelBusyUntil = os.clock() + W.spinSeconds + 0.6
	fx:FireAllClients("WheelSpin", { userId = player.UserId, from = from, to = to, index = index, seconds = W.spinSeconds })
	S.EconomyService.sync(player)
	task.delay(W.spinSeconds, function()
		if not player.Parent then
			return
		end
		local p = W.prizes[index]
		local what = award(player, p)
		S.EconomyService.notify(player, `🎡 Lucky Wheel: {what}!`, "good")
		fx:FireAllClients("WheelWin", { userId = player.UserId, index = index, text = what })
		S.EconomyService.sync(player)
	end)
end

local function standFrame(): CFrame
	local at = W.standAt
	local hit = Workspace:Raycast(at + Vector3.new(0, 30, 0), Vector3.new(0, -60, 0))
	local ground = if hit then hit.Position.Y else at.Y
	local pos = Vector3.new(at.X, ground, at.Z)
	return CFrame.lookAt(pos, Vector3.new(W.faceToward.X, ground, W.faceToward.Z))
end

local function signFace(parent: Instance, cf: CFrame)
	local sign = Instance.new("Part")
	sign.Name = "SignFace"
	sign.Size = Vector3.new(4.8, 0.8, 0.05)
	sign.CFrame = cf * CFrame.new(0, 0, -0.04)
	sign.Transparency = 1
	sign.Anchored = true
	sign.CanCollide = false
	sign.CanQuery = false
	sign.CanTouch = false
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.PixelsPerStud = 80
	gui.LightInfluence = 0.2
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = "Lucky Wheel"
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(235, 80, 150)
	label.TextStrokeColor3 = Color3.fromRGB(255, 240, 210)
	label.TextStrokeTransparency = 0
	label.Parent = gui
	gui.Parent = sign
	sign.Parent = parent
end

local function buildWheel(parent: Instance)
	local art = ReplicatedStorage:FindFirstChild("Art")
	local kit = art and art:FindFirstChild("Wheel")
	local originPart = kit and kit:FindFirstChild("Pivot_Origin")
	if not kit or not originPart or not originPart:IsA("BasePart") then
		warn("[BonusService] ReplicatedStorage.Art.Wheel is missing; no Lucky Wheel")
		return
	end
	local at = standFrame()
	local base = CFrame.new(originPart.Position)
	local stand = Instance.new("Model")
	stand.Name = "Stand"
	for _, t in kit:GetChildren() do
		if not t:IsA("BasePart") then
			continue
		end
		local group, colour = string.match(t.Name, "^(%w+)_(%w+)$")
		if not group or not colour or group == "Gumball" then
			continue
		end
		local world = at * base:ToObjectSpace(t.CFrame)
		if group == "Pivot" then
			if colour == "Sign" then
				signFace(stand, CFrame.new(world.Position) * at.Rotation)
			elseif colour ~= "Origin" and colour ~= "Gumball" then
				stand:SetAttribute("Pivot" .. colour, world.Position)
			end
			continue
		end
		local p = t:Clone()
		p.Anchored = true
		p.CanTouch = false
		p.CFrame = world
		p.Color = COLORS[colour] or p.Color
		p.Material = if colour == "Gem" then Enum.Material.Glass else Enum.Material.SmoothPlastic
		p.Reflectance = if colour == "Gold" then 0.15 else 0
		p.CanCollide = group == "Stand" and (colour == "Cream" or colour == "Pink")
		p.CanQuery = p.CanCollide
		p:SetAttribute("Group", group)
		p.Parent = stand
	end
	stand:SetAttribute("Front", at.LookVector)
	stand:SetAttribute("Phi", 0)
	-- the prize pictures on the segments: flat cards that turn with the wheel (Group = "Wheel")
	local center = stand:GetAttribute("PivotWheel")
	if typeof(center) == "Vector3" then
		local right = -at.RightVector -- the viewer's right, facing the wheel
		local face = CFrame.lookAt(center, center + at.LookVector)
		for i, p in W.prizes do
			local a = (i - 1) * 2 * math.pi / #W.prizes
			local pos = center + (right * math.sin(a) + Vector3.yAxis * math.cos(a)) * W.labelRadius + at.LookVector * 0.62
			local card = Instance.new("Part")
			card.Name = "Prize" .. i
			card.Size = Vector3.new(1.75, 1.75, 0.05)
			card.Transparency = 1
			card.Anchored = true
			card.CanCollide = false
			card.CanQuery = false
			card.CanTouch = false
			card.CFrame = CFrame.new(pos) * face.Rotation * CFrame.Angles(0, 0, -a)
			card:SetAttribute("Group", "Wheel")
			card:SetAttribute("Prize", i)
			card.Parent = stand
		end
	end
	stand.Parent = parent
	wheelStand = stand
	-- an invisible pedestal in front with the prompt
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(4, 6, 1)
	root.CFrame = at * CFrame.new(0, 3, -4.6)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanTouch = false
	root.Parent = parent
	wheelRoot = root
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Lucky Wheel"
	prompt.ObjectText = "Free spin every day!"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = W.talkRange
	prompt.RequiresLineOfSight = false
	prompt.Parent = root
	prompt.Triggered:Connect(function(player: Player)
		if limiter:check(player) then
			fx:FireClient(player, "WheelMenu", {})
		end
	end)
end

-- ---------------------------------------------------------------- gumball machines
local function dispense(player: Player, id: string)
	local d = S.DataService.get(player)
	local base = machines[id]
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not d or not base or not hrp or (hrp.Position - base.Position).Magnitude > B.dispenser.range + 6 then
		return
	end
	local readyAt = d.bonus.dispense[id] or 0
	if os.time() < readyAt then
		local left = readyAt - os.time()
		S.EconomyService.notify(player, `🍬 This gumball machine refills in {left // 3600}h {(left % 3600) // 60}m.`)
		return
	end
	d.bonus.dispense[id] = os.time() + B.dispenser.cooldown
	local amount = coinsFor(player, B.dispenser.seconds, B.dispenser.min)
	S.EconomyService.addCoins(player, amount)
	local sugar = rng:NextNumber() < B.dispenser.sugarChance
	fx:FireAllClients("Gumball", { userId = player.UserId, machine = id, amount = amount, sugar = sugar })
	task.delay(1.4, function()
		if not player.Parent then
			return
		end
		if sugar then
			BonusService.addBoost(player, "sugar", B.dispenser.sugarMinutes * 60)
		end
		S.EconomyService.notify(player, `🍬 Free gumball: 💰{Format.abbrev(amount)}{if sugar then ` + Sugar Rush ({B.dispenser.sugarMinutes} min)!` else "!"}`, "good")
		S.EconomyService.sync(player)
	end)
end

local function hookMachines()
	-- DecorService builds them; find each machine folder and its base by name
	local deadline = os.clock() + 30
	local found: { Instance } = {}
	while #found == 0 and os.clock() < deadline do
		for _, f in Workspace:GetDescendants() do
			if f.Name == "GumballMachine" and f:FindFirstChild("GumballBase") then
				table.insert(found, f)
			end
		end
		if #found == 0 then
			task.wait(1)
		end
	end
	for _, f in found do
		local base = f:FindFirstChild("GumballBase") :: BasePart
		local id = if base.Position.X < 0 then "L" else "R"
		f:SetAttribute("Dispenser", id)
		machines[id] = base
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Free Gumball"
		prompt.ObjectText = "Gumball Machine"
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = B.dispenser.range
		prompt.RequiresLineOfSight = false
		prompt.Parent = base
		prompt.Triggered:Connect(function(player: Player)
			if limiter:check(player) and S.DataService.isReady(player) then
				dispense(player, id)
			end
		end)
	end
end

-- ---------------------------------------------------------------- lifecycle
function BonusService.init(services)
	S = services
	fx = Remotes.get("Fx")
end

function BonusService.setupPlayer(player: Player)
	publishBoosts(player)
end

function BonusService.start()
	local folder = Instance.new("Folder")
	folder.Name = "LuckyWheel"
	folder.Parent = Workspace
	buildWheel(folder)
	task.spawn(hookMachines)
	Remotes.get("Bonus").OnServerEvent:Connect(function(player: Player, action: any)
		if type(action) ~= "string" or not limiter:check(player) or not S.DataService.isReady(player) then
			return
		end
		if action == "spin" then
			spin(player)
		end
	end)
	-- boosts tick down only while you're here
	task.spawn(function()
		while true do
			local dt = task.wait(1)
			for _, player in Players:GetPlayers() do
				local d = S.DataService.get(player)
				if d then
					local ended = false
					for id, left in d.bonus.boosts do
						local n = left - dt
						if n <= 0 then
							d.bonus.boosts[id] = nil
							ended = true
							player:SetAttribute("BoostEnds_" .. id, nil)
						else
							d.bonus.boosts[id] = n
						end
					end
					if ended then
						S.EconomyService.sync(player)
					end
				end
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		limiter:clear(player)
	end)
	-- Studio-only test hook: Workspace attribute DebugBonus = "spin" (add 3 spins), "sugar" / "magnet"
	-- (add 5 min of that boost) or "gumball" (refill both machines) for everyone.
	if RunService:IsStudio() then
		Workspace:GetAttributeChangedSignal("DebugBonus"):Connect(function()
			local v = Workspace:GetAttribute("DebugBonus")
			if type(v) ~= "string" then
				return
			end
			Workspace:SetAttribute("DebugBonus", nil)
			for _, p in Players:GetPlayers() do
				local d = S.DataService.get(p)
				if not d then
					continue
				end
				if v == "spin" then
					BonusService.addSpins(p, 3)
				elseif B.boosts[v] then
					BonusService.addBoost(p, v, 300)
					S.EconomyService.sync(p)
				elseif v == "gumball" then
					d.bonus.dispense = {}
					S.EconomyService.sync(p)
				end
			end
		end)
	end
end

return BonusService
