--!strict
-- GachaService: Professor Posy's Capsule Lab on the east plaza.
--  * The stand (art/CapsuleLabKit.glb → ServerStorage.Art.CapsuleLab, tools/blender/scientist_kit.py):
--    a hexagonal dais, the honeycomb back board with a spinning atom, DNA helix columns, her lab
--    bench and the Capsule Reactor (a glass globe of capsules in spinning armillary rings, a crank,
--    a chute and a tray). Moving pieces are tagged with a Group attribute and their pivots are
--    stored as attributes on the stand model; every client animates them (GachaController).
--  * Professor Posy herself is an invisible collider "Root" with a prompt; clients dress and
--    animate her (art/ScientistKit.glb → ReplicatedStorage.Art.Scientist).
--  * Opening a capsule: coins (or a banked Robux Prism Capsule) → a rarity from the tier's shown
--    odds (with the pity guarantee) → a brand-new Pep on a free pad in your Lab. The client plays
--    the reveal. A full Lab is refused BEFORE anything is spent.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local PepMath = require(Shared.Util.PepMath)
local RateLimiter = require(Shared.Util.RateLimiter)
local Remotes = require(Shared.Util.Remotes)

local GachaService = {}
local S: any
local fx: RemoteEvent
local remote: RemoteEvent
local C = Config.Gacha
local rng = Random.new()
local talkLimiter = RateLimiter.new(1, 2)
local actLimiter = RateLimiter.new(2, 3)
local busyUntil: { [Player]: number } = {}
local keeperRoot: BasePart? = nil

local COLORS: { [string]: Color3 } = {
	Cream = Color3.fromRGB(255, 246, 236),
	Pink = Color3.fromRGB(240, 122, 172),
	Rose = Color3.fromRGB(212, 86, 138),
	Blush = Color3.fromRGB(255, 200, 222),
	Gold = Color3.fromRGB(240, 192, 82),
	Glow = Color3.fromRGB(255, 222, 150),
	Crystal = Color3.fromRGB(250, 110, 200),
	Glass = Color3.fromRGB(225, 242, 255),
	Gem = Color3.fromRGB(255, 110, 190),
	Yellow = Color3.fromRGB(255, 212, 96),
	White = Color3.fromRGB(255, 255, 255),
	Mint = Color3.fromRGB(140, 230, 190),
	Lilac = Color3.fromRGB(196, 160, 255),
	Sky = Color3.fromRGB(130, 200, 255),
	Leaf = Color3.fromRGB(120, 196, 120),
	Flower = Color3.fromRGB(255, 150, 196),
	Dark = Color3.fromRGB(70, 44, 96),
}
local NEON: { [string]: boolean } = { Glow = true }
local GLASS: { [string]: boolean } = { Glass = true, Crystal = true, Gem = true }
-- the walkable / solid pieces of the stand (meshes collide by their own shape)
local SOLID: { [string]: boolean } = { Cream = true, Pink = true }

-- ---------------------------------------------------------------- the stand
local function standFrame(): CFrame
	local at = C.standAt
	local hit = Workspace:Raycast(at + Vector3.new(0, 30, 0), Vector3.new(0, -60, 0))
	local ground = if hit then hit.Position.Y else at.Y
	local pos = Vector3.new(at.X, ground, at.Z)
	return CFrame.lookAt(pos, Vector3.new(C.faceToward.X, ground, C.faceToward.Z))
end

local function signFace(parent: Instance, cf: CFrame, text: string)
	local sign = Instance.new("Part")
	sign.Name = "SignFace"
	sign.Size = Vector3.new(3.4, 0.7, 0.05)
	sign.CFrame = cf * CFrame.new(0, 0, -0.06)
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
	label.Text = text
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(255, 252, 240)
	label.TextStrokeColor3 = Color3.fromRGB(190, 60, 120)
	label.TextStrokeTransparency = 0
	label.Parent = gui
	gui.Parent = sign
	sign.Parent = parent
end

local function buildStand(parent: Instance, at: CFrame): CFrame?
	local art = ServerStorage:FindFirstChild("Art")
	local kit = art and art:FindFirstChild("CapsuleLab")
	local originPart = kit and kit:FindFirstChild("Pivot_Origin")
	if not kit or not originPart or not originPart:IsA("BasePart") then
		warn("[GachaService] ServerStorage.Art.CapsuleLab is missing; Professor Posy has no stand")
		return nil
	end
	local base = CFrame.new(originPart.Position)
	local stand = Instance.new("Model")
	stand.Name = "Stand"
	local keeper = at
	for _, t in kit:GetChildren() do
		if not t:IsA("BasePart") then
			continue
		end
		local group, colour = string.match(t.Name, "^(%w+)_(%w+)$")
		if not group or not colour then
			continue
		end
		local world = at * base:ToObjectSpace(t.CFrame)
		if group == "Pivot" then
			if colour == "Keeper" then
				keeper = CFrame.new(world.Position) * at.Rotation
			elseif colour == "Sign" then
				signFace(stand, CFrame.new(world.Position) * at.Rotation, "Capsule Lab")
			else
				stand:SetAttribute("Pivot" .. colour, world.Position)
			end
			continue
		end
		local p = t:Clone()
		p.Anchored = true
		p.CanTouch = false
		p.CFrame = world
		p.Color = COLORS[colour] or p.Color
		p.Material = if NEON[colour] then Enum.Material.Neon elseif GLASS[colour] then Enum.Material.Glass else Enum.Material.SmoothPlastic
		p.Transparency = if colour == "Glass" then 0.55 elseif colour == "Crystal" then 0.1 else 0
		p.Reflectance = if colour == "Gold" then 0.15 elseif colour == "Glass" then 0.15 else 0
		p.CastShadow = not NEON[colour] and colour ~= "Glass"
		p.CanCollide = group == "Stand" and SOLID[colour] == true
		p.CanQuery = p.CanCollide
		p:SetAttribute("Group", group)
		if colour == "Glow" and group == "Stand" then
			local light = Instance.new("PointLight")
			light.Color = Color3.fromRGB(255, 214, 170)
			light.Brightness = 1.2
			light.Range = 10
			light.Parent = p
		end
		p.Parent = stand
	end
	stand:SetAttribute("Front", at.LookVector)
	stand.Parent = parent
	return keeper
end

local function talk(player: Player, kind: string)
	fx:FireAllClients("PosyTalk", { userId = player.UserId, kind = kind })
end

local function near(player: Player): boolean
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	return hrp ~= nil and keeperRoot ~= nil and (hrp.Position - keeperRoot.Position).Magnitude <= C.talkRange + 8
end

local function buildKeeper(parent: Instance, feet: CFrame): Model
	local m = Instance.new("Model")
	m.Name = "Posy"
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(2, 7, 1.6)
	root.CFrame = feet * CFrame.new(0, 3.5, 0)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = true
	root.CanTouch = false
	root.Parent = m
	m.PrimaryPart = root
	keeperRoot = root
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Capsules"
	prompt.ObjectText = `{C.name} ✨ {C.title}`
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = C.talkRange
	prompt.RequiresLineOfSight = false
	prompt.UIOffset = Vector2.new(0, 40)
	prompt.Parent = root
	prompt.Triggered:Connect(function(player: Player)
		if not talkLimiter:check(player) or not near(player) then
			return
		end
		talk(player, "hello")
		fx:FireClient(player, "GachaMenu", {})
	end)
	m.Parent = parent
	return m
end

-- ---------------------------------------------------------------- rolling
-- Rarity from the tier's published odds. After `pity - 1` misses in a row (pulls below
-- `pityRarity`), the next pull only rolls among the rarities at or above it.
local function rollRarity(tier: any, misses: number): number
	local forced = misses + 1 >= tier.pity
	local total = 0
	for r, w in tier.odds do
		if not forced or r >= tier.pityRarity then
			total += w
		end
	end
	local roll = rng:NextNumber() * total
	local best = 1
	for r = 1, #Config.Rarities do
		local w = tier.odds[r]
		if w and (not forced or r >= tier.pityRarity) then
			best = r
			roll -= w
			if roll <= 0 then
				return r
			end
		end
	end
	return best
end

-- Makes the Pep, puts it on a free pad and tells the opener's client to play the reveal.
local function grant(player: Player, tierId: string): boolean
	local data = S.DataService.get(player)
	local plot = S.PlotService.get(player)
	local pad = plot and S.PlotService.freePadFor(player)
	local tier = C.tiers[tierId]
	if not data or not plot or not pad or not tier then
		return false
	end
	local misses = data.gacha.pity[tierId] or 0
	local rarity = rollRarity(tier, misses)
	local pityHit = misses + 1 >= tier.pity
	data.gacha.pity[tierId] = if rarity >= tier.pityRarity then 0 else misses + 1
	data.gacha.opened += 1
	local golden = rng:NextNumber() < tier.golden
	local mut = if not golden and rng:NextNumber() < tier.coat then S.ConfigService.rollMutation() else nil
	local pep = S.ConfigService.makePep(rarity, golden, mut)
	local rec = S.PepService.create(pep, S.PlotService.padTop(plot, pad), "Pad", player.UserId)
	S.PepService.placeOnPad(rec, plot, pad, player.UserId)
	if pep.mut then
		fx:FireAllClients("Mutated", { pepId = pep.id, mut = pep.mut })
	end
	busyUntil[player] = os.clock() + C.cooldown
	remote:FireClient(player, "result", {
		tier = tierId,
		pep = pep,
		pad = pad,
		pity = data.gacha.pity[tierId],
		pityHit = pityHit,
		bank = data.gacha.bank,
	})
	fx:FireAllClients("GachaCrank", { userId = player.UserId, tier = tierId, rarity = rarity })
	if rarity >= 6 or golden then
		local r = Config.Rarities[rarity]
		task.delay(4.5, function()
			S.FoldexService.callout(`🧪 {player.DisplayName} hatched a {PepMath.displayName(pep)} from a {tier.name}!`, r.color)
		end)
	end
	pcall(function()
		S.MetricsService.log(player, "gacha_open", rarity, tierId)
	end)
	S.EconomyService.sync(player)
	return true
end

local function labFull(player: Player): boolean
	return S.PlotService.freePadFor(player) == nil
end

-- A coin capsule: checks everything, THEN spends, then opens.
function GachaService.open(player: Player, tierId: string, free: boolean?)
	local tier = C.tiers[tierId]
	if not tier or not tier.cost or not S.DataService.isReady(player) then
		return
	end
	if (busyUntil[player] or 0) > os.clock() then
		return
	end
	if labFull(player) then
		talk(player, "full")
		S.EconomyService.notify(player, "🧪 Your Lab is full! Free a pad (sell or fold a Pep) first.", "error")
		return
	end
	local data = S.DataService.get(player)
	local won = data and (data.gacha.free[tierId] or 0) or 0
	if not free and won > 0 then
		-- a free capsule from the Lucky Wheel: used before any coins
		data.gacha.free[tierId] = if won > 1 then won - 1 else nil
	elseif not free and not S.EconomyService.spend(player, tier.cost) then
		S.EconomyService.notify(player, `Need 💰{tier.cost} for a {tier.name}`, "error")
		return
	end
	grant(player, tierId)
end

-- Opens a banked (bought with Robux) capsule as soon as there's a free pad.
function GachaService.openBanked(player: Player, tierId: string?)
	local data = S.DataService.get(player)
	if not data or data.gacha.bank <= 0 then
		return
	end
	if labFull(player) then
		S.EconomyService.notify(player, `🔮 Your Prism Capsule is saved ({data.gacha.bank})! Free a pad, then open it at {C.name}'s stand.`, "good")
		S.EconomyService.sync(player)
		return
	end
	if (busyUntil[player] or 0) > os.clock() then
		task.delay(busyUntil[player] - os.clock() + 0.1, function()
			if player.Parent then
				GachaService.openBanked(player, tierId)
			end
		end)
		return
	end
	data.gacha.bank -= 1
	if not grant(player, tierId or "prism") then
		data.gacha.bank += 1
	end
	S.DataService.save(player, false)
end

local function onAction(player: Player, action: any, tierId: any)
	if type(action) ~= "string" or type(tierId) ~= "string" or #tierId > 20 or not actLimiter:check(player) then
		return
	end
	local tier = C.tiers[tierId]
	if not tier or not near(player) then
		return
	end
	if action == "open" and tier.cost then
		GachaService.open(player, tierId)
	elseif action == "robux" and tier.product then
		if labFull(player) then
			talk(player, "full")
			S.EconomyService.notify(player, "🧪 Your Lab is full! Free a pad first.", "error")
			return
		end
		S.MonetizationService.promptCapsule(player, tier.product)
	elseif action == "banked" and tier.product then
		GachaService.openBanked(player, tierId)
	end
end

function GachaService.init(services)
	S = services
	fx = Remotes.get("Fx")
	remote = Remotes.get("Gacha")
end

function GachaService.start()
	local folder = Instance.new("Folder")
	folder.Name = "CapsuleLab"
	folder.Parent = Workspace
	local at = standFrame()
	local feet = buildStand(folder, at)
	if feet then
		buildKeeper(folder, feet)
	end
	remote.OnServerEvent:Connect(onAction)
	Players.PlayerRemoving:Connect(function(player)
		busyUntil[player] = nil
		talkLimiter:clear(player)
		actLimiter:clear(player)
	end)
	-- Studio-only test hook: Workspace attribute DebugGacha = "<tier>" opens one for every player
	-- for free (no distance check), "bank" banks a Prism Capsule for everyone.
	if RunService:IsStudio() then
		Workspace:GetAttributeChangedSignal("DebugGacha"):Connect(function()
			local v = Workspace:GetAttribute("DebugGacha")
			if type(v) ~= "string" then
				return
			end
			Workspace:SetAttribute("DebugGacha", nil)
			for _, p in Players:GetPlayers() do
				local data = S.DataService.get(p)
				if v == "bank" and data then
					data.gacha.bank += 1
					GachaService.openBanked(p, "prism")
				elseif C.tiers[v] then
					busyUntil[p] = nil
					if C.tiers[v].cost then
						GachaService.open(p, v, true)
					else
						grant(p, v)
					end
				end
			end
		end)
	end
end

return GachaService
