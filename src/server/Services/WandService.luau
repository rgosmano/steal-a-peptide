--!strict
-- WandService: the Bubble Wand, a defender's toy (fixes "getting robbed: nothing to do" from the
-- kid sim). Point and tap: a bubble flies out and traps the nearest THIEF in the aim cone —
-- someone carrying a Pep that isn't theirs — for 2 s, so the owner (or a friend) can catch up
-- and start a tug-of-war. Players who aren't stealing can't be bubbled, so it can't be used to
-- grief. Bought once with coins (never Robux), kept forever.
--
-- Server-authoritative: the client only sends where it aimed. Range, cone, cooldown, target
-- eligibility and immunity are all checked here.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local Remotes = require(Shared.Util.Remotes)

local WandService = {}
local S: any
local fx: RemoteEvent
local lastFire: { [Player]: number } = {}
local immuneUntil: { [Player]: number } = {}

local TOOL_NAME = "BubbleWand"

function WandService.init(services)
	S = services
	fx = Remotes.get("Fx")
end

-- Colours for the Art.Wand meshes (the kit is white; every piece is tinted here).
local WAND_COLORS: { [string]: Color3 } = {
	WandShaft = Color3.fromRGB(255, 140, 195),
	WandSpiral = Color3.fromRGB(255, 200, 80),
	WandCollar = Color3.fromRGB(255, 200, 80),
	WandPommel = Color3.fromRGB(255, 200, 80),
	WandPommelGem = Color3.fromRGB(255, 120, 190),
	WandBow = Color3.fromRGB(255, 130, 190),
	WandBowGem = Color3.fromRGB(255, 200, 80),
	WandFrame = Color3.fromRGB(255, 200, 80),
	WandGem = Color3.fromRGB(255, 150, 205),
	WandWings = Color3.fromRGB(246, 240, 255),
}

-- Art.Wand (art/WandKit.glb): the star wand, modelled in Blender. Its pieces keep the layout
-- they were modelled in; the shaft becomes the Handle and everything else is welded to it. A
-- "Tip" attachment marks the middle of the star gem, where every shot starts (FeelController).
-- Returns nil when the kit is missing, and the old rod-and-ring wand is used instead.
local function artTool(): Tool?
	local art = ServerStorage:FindFirstChild("Art")
	local kit = art and art:FindFirstChild("Wand")
	if not (kit and kit:FindFirstChild("WandShaft") and kit:FindFirstChild("WandGem")) then
		return nil
	end
	local tool = Instance.new("Tool")
	tool.Name = TOOL_NAME
	tool.ToolTip = "Bubble a thief!"
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	local handle: BasePart? = nil
	local gem: BasePart? = nil
	for _, t in kit:GetChildren() do
		if t:IsA("BasePart") then
			local p = t:Clone()
			p.Anchored = false
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.Massless = true
			p.CastShadow = false
			p.Color = WAND_COLORS[t.Name] or p.Color
			p.Material = if t.Name == "WandGem" or t.Name == "WandPommelGem" then Enum.Material.Glass else Enum.Material.SmoothPlastic
			if t.Name == "WandGem" or t.Name == "WandPommelGem" then
				p.Reflectance = 0.25
			elseif t.Name ~= "WandWings" and t.Name ~= "WandShaft" and t.Name ~= "WandBow" then
				p.Reflectance = 0.12 -- the gold pieces
			end
			if t.Name == "WandShaft" then
				p.Name = "Handle"
				handle = p
			elseif t.Name == "WandGem" then
				gem = p
			end
			p.Parent = tool
		end
	end
	local h = handle :: BasePart
	for _, p in tool:GetChildren() do
		if p:IsA("BasePart") and p ~= h then
			local w = Instance.new("WeldConstraint")
			w.Part0 = h
			w.Part1 = p
			w.Parent = p
		end
	end
	local tip = Instance.new("Attachment")
	tip.Name = "Tip"
	tip.Parent = h
	tip.WorldPosition = (gem :: BasePart).Position
	local glow = Instance.new("PointLight") -- FeelController flashes it on every shot
	glow.Name = "TipGlow"
	glow.Color = Color3.fromRGB(255, 150, 210)
	glow.Brightness = 0
	glow.Range = 14
	glow.Parent = gem
	-- hold the lower third of the shaft, wand up and slightly forward
	tool.Grip = CFrame.new(0, -h.Size.Y * 0.28, 0)
	return tool
end

local function makeTool(): Tool
	local fancy = artTool()
	if fancy then
		return fancy
	end
	local tool = Instance.new("Tool")
	tool.Name = TOOL_NAME
	tool.ToolTip = "Bubble a thief!"
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool.Grip = CFrame.new(0, -0.9, 0)
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.35, 2.4, 0.35)
	handle.Color = Color3.fromRGB(255, 140, 210)
	handle.Material = Enum.Material.SmoothPlastic
	handle.CanCollide = false
	handle.Massless = true
	handle.Parent = tool
	local ring = Instance.new("Part")
	ring.Name = "Ring"
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.2, 1.3, 1.3)
	ring.Color = Color3.fromRGB(150, 230, 255)
	ring.Material = Enum.Material.Neon
	ring.CanCollide = false
	ring.Massless = true
	ring.CFrame = handle.CFrame * CFrame.new(0, 1.5, 0) * CFrame.Angles(0, math.rad(90), 0)
	ring.Parent = tool
	local w = Instance.new("WeldConstraint")
	w.Part0 = handle
	w.Part1 = ring
	w.Parent = ring
	return tool
end

-- Puts the wand in the backpack and in StarterGear (so it comes back after every respawn).
function WandService.giveTool(player: Player)
	local data = S.DataService.get(player)
	if not data or not data.wand then
		return
	end
	local gear = player:FindFirstChild("StarterGear")
	if gear and not gear:FindFirstChild(TOOL_NAME) then
		makeTool().Parent = gear
	end
	local backpack = player:FindFirstChildOfClass("Backpack")
	local char = player.Character
	local has = (backpack and backpack:FindFirstChild(TOOL_NAME)) or (char and char:FindFirstChild(TOOL_NAME))
	if backpack and not has then
		makeTool().Parent = backpack
	end
end

function WandService.buy(player: Player)
	local data = S.DataService.get(player)
	if not data then
		return
	end
	if data.wand then
		S.EconomyService.notify(player, "You already have the Bubble Wand! 🔵")
		return
	end
	if not S.EconomyService.spend(player, Config.Wand.cost) then
		S.EconomyService.notify(player, `Need 💰{Config.Wand.cost}`, "error")
		return
	end
	data.wand = true
	WandService.giveTool(player)
	S.EconomyService.notify(player, "🔵 Bubble Wand! Tap to bubble a thief carrying a Pep.", "good")
	S.EconomyService.sync(player)
end

local function isThief(p: Player): boolean
	local rec = S.CarryService.carried(p)
	return rec ~= nil and rec.ownerId ~= p.UserId
end

local function onFire(player: Player, aim: any)
	if typeof(aim) ~= "Vector3" or aim ~= aim then
		return
	end
	local data = S.DataService.get(player)
	if not data or not data.wand then
		return
	end
	local char = player.Character
	local tool = char and char:FindFirstChild(TOOL_NAME)
	local head = char and char:FindFirstChild("Head") :: BasePart?
	if not tool or not head then
		return -- must actually be holding the wand
	end
	local now = os.clock()
	if now - (lastFire[player] or -math.huge) < Config.Wand.cooldown then
		return
	end
	lastFire[player] = now

	local origin = head.Position
	-- the shot visibly leaves the star on the wand; aiming and range still use the head
	local handle = tool:FindFirstChild("Handle")
	local tipAtt = handle and handle:FindFirstChild("Tip")
	local from = if tipAtt and tipAtt:IsA("Attachment") then tipAtt.WorldPosition else origin
	local toAim = aim - origin
	if toAim.Magnitude < 0.1 then
		return
	end
	local dir = toAim.Unit
	local cosCone = math.cos(math.rad(Config.Wand.coneDegrees))
	local best: Player? = nil
	local bestDot = -1
	for _, other in Players:GetPlayers() do
		if other == player or not isThief(other) or (immuneUntil[other] or 0) > now then
			continue
		end
		local hrp = S.CarryService.rootPart(other)
		if not hrp then
			continue
		end
		local v = hrp.Position - origin
		local dist = v.Magnitude
		if dist > Config.Wand.range or dist < 0.1 then
			continue
		end
		local dot = dir:Dot(v.Unit)
		if dot >= cosCone and dot > bestDot then
			best, bestDot = other, dot
		end
	end

	local to = origin + dir * Config.Wand.range
	local hitId = 0
	-- no player thief in the cone? the Bead Bandit counts as a thief while it carries a Pep
	local bandit = S.BanditService.current()
	if not best and bandit and bandit.carrying then
		local v = bandit.pos - origin
		if v.Magnitude <= Config.Wand.range and v.Magnitude > 0.1 and dir:Dot(v.Unit) >= cosCone and S.BanditService.freeze(Config.Wand.freeze) then
			to = bandit.pos + Vector3.new(0, 2, 0)
			S.EconomyService.notify(player, "🔵 Bubbled the Bandit! Go catch it!", "good")
		end
	end
	if best then
		local hrp = S.CarryService.rootPart(best) :: BasePart
		to = hrp.Position
		hitId = best.UserId
		immuneUntil[best] = now + Config.Wand.freeze + Config.Wand.immunity
		S.CarryService.setSlow(best, 0, Config.Wand.freeze)
		S.EconomyService.notify(best, `🔵 {player.DisplayName} bubbled you! Wiggle free…`, "soft")
		S.EconomyService.notify(player, `🔵 Got {best.DisplayName}! Catch them!`, "good")
	end
	fx:FireAllClients("WandShot", { from = from, to = to, shooterId = player.UserId, hitId = hitId, freeze = Config.Wand.freeze })
end

function WandService.start()
	Remotes.get("WandFire").OnServerEvent:Connect(onFire)
	Players.PlayerRemoving:Connect(function(player)
		lastFire[player] = nil
		immuneUntil[player] = nil
	end)
end

return WandService
