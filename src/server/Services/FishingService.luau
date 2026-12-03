--!strict
-- FishingService: the Pinktide Fisherman, his Bait & Tackle stand and the Pinktide Pond.
--  * The stand (art/FisherStandKit.glb → ServerStorage.Art.FisherStand, tools/blender/fisher_kit.py) sits on
--    the south-west plaza with the four rods on its rack. Finn himself is an invisible collider "Root"
--    with a prompt; every client dresses and animates him (FishingController, art/FisherKit.glb →
--    ReplicatedStorage.Art.Fisher). His prompt opens the shop: buy / pick rods, and "Go fishing!".
--  * The pond (art/PondKit.glb → ServerStorage.Art.Pond, tools/blender/pond_kit.py) floats far away at
--    Config.Fishing.origin. Meshes don't collide: the ground, dock and walls are invisible parts. The
--    water, waterfall beams, petals and lights are made here.
--  * Fishing at the pond: your rod is a Tool (art/RodKit.glb → ReplicatedStorage.Art.Rods). Cast (the
--    client sends where), the server picks when a Pep bites and what it is (the rod's shown odds), the
--    client plays the reel game, and a win (no sooner than a real game could take) puts the Pep on a free
--    pad in your Lab (or sells it for coins when the Lab is full).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local Format = require(Shared.Util.Format)
local PepMath = require(Shared.Util.PepMath)
local RateLimiter = require(Shared.Util.RateLimiter)
local Remotes = require(Shared.Util.Remotes)

local FishingService = {}
local S: any
local fx: RemoteEvent
local remote: RemoteEvent
local C = Config.Fishing
local rng = Random.new()
local talkLimiter = RateLimiter.new(1, 2)
local actLimiter = RateLimiter.new(4, 6)
local origin = CFrame.new(C.origin)
local keeperRoot: BasePart? = nil
local backCf: CFrame? = nil
local arriveCf: CFrame = origin * CFrame.new(0, 3.5, -40)
local inside: { [Player]: boolean } = {}
local warping: { [Player]: boolean } = {}
local TOOL_NAME = "Fishing Rod"

type Cast = { target: Vector3, phase: string, castAt: number, biteAt: number, rarity: number, golden: boolean, mut: string? }
local casts: { [Player]: Cast } = {}

local COLORS: { [string]: Color3 } = {
	Grass = Color3.fromRGB(196, 214, 120),
	Sand = Color3.fromRGB(236, 214, 176),
	Rock = Color3.fromRGB(190, 150, 140),
	Pebble = Color3.fromRGB(220, 200, 190),
	Stone = Color3.fromRGB(222, 204, 194),
	Moss = Color3.fromRGB(150, 190, 100),
	Foam = Color3.fromRGB(255, 255, 255),
	Gold = Color3.fromRGB(240, 190, 80),
	Vine = Color3.fromRGB(90, 150, 80),
	Leaf = Color3.fromRGB(120, 190, 100),
	Flower = Color3.fromRGB(255, 140, 180),
	Yellow = Color3.fromRGB(255, 212, 90),
	Bark = Color3.fromRGB(140, 96, 80),
	Blossom = Color3.fromRGB(255, 160, 196),
	Light = Color3.fromRGB(255, 205, 225),
	Glow = Color3.fromRGB(255, 220, 140),
	Ribbon = Color3.fromRGB(245, 120, 170),
	Pink = Color3.fromRGB(240, 120, 170),
	Plank = Color3.fromRGB(196, 150, 110),
	Wood = Color3.fromRGB(170, 120, 86),
	Dark = Color3.fromRGB(110, 80, 66),
	Rope = Color3.fromRGB(220, 200, 160),
	Water = Color3.fromRGB(130, 210, 230),
	White = Color3.fromRGB(255, 255, 255),
	Brown = Color3.fromRGB(150, 96, 70),
	Sky = Color3.fromRGB(130, 200, 255),
	Rug = Color3.fromRGB(255, 200, 210),
	Crystal = Color3.fromRGB(255, 140, 210),
	Reed = Color3.fromRGB(120, 170, 90),
	Cattail = Color3.fromRGB(150, 100, 70),
	Carve = Color3.fromRGB(190, 160, 150),
	Shell = Color3.fromRGB(255, 236, 220),
}
local NEON: { [string]: boolean } = { Glow = true }
local GLASS: { [string]: boolean } = { Crystal = true }

-- rod colours (RodKit: <Rod>_<Colour>; the spool takes the rod's line colour)
local ROD_COLORS: { [string]: Color3 } = {
	Bamboo = Color3.fromRGB(222, 196, 130),
	Node = Color3.fromRGB(180, 150, 92),
	Twine = Color3.fromRGB(235, 220, 190),
	Wood = Color3.fromRGB(170, 112, 80),
	Line = Color3.fromRGB(255, 255, 255),
	Red = Color3.fromRGB(230, 70, 80),
	White = Color3.fromRGB(255, 248, 246),
	Pink = Color3.fromRGB(255, 128, 180),
	Rose = Color3.fromRGB(240, 100, 160),
	Cream = Color3.fromRGB(255, 244, 232),
	Gold = Color3.fromRGB(240, 190, 80),
	Gem = Color3.fromRGB(255, 150, 220),
	Blue = Color3.fromRGB(60, 130, 230),
	Moss = Color3.fromRGB(90, 160, 80),
	Leaf = Color3.fromRGB(120, 200, 90),
	Vine = Color3.fromRGB(80, 150, 70),
	Silver = Color3.fromRGB(210, 215, 225),
	Glass = Color3.fromRGB(150, 210, 255),
	Dark = Color3.fromRGB(60, 56, 66),
	Black = Color3.fromRGB(30, 28, 34),
}
local ROD_KIT_NAME: { [string]: string } = { twig = "Twig", starlight = "Starlight", river = "River", crimson = "Crimson" }

-- ---------------------------------------------------------------- helpers
local function invisible(parent: Instance, name: string, size: Vector3, cf: CFrame, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape or Enum.PartType.Block
	p.Size = size
	p.CFrame = cf
	p.Anchored = true
	p.Transparency = 1
	p.CanTouch = false
	p.Parent = parent
	return p
end

local function signFace(parent: Instance, cf: CFrame, size: Vector2, text: string, color: Color3)
	local sign = invisible(parent, "SignFace", Vector3.new(size.X, size.Y, 0.05), cf * CFrame.new(0, 0, -0.06))
	sign.CanCollide = false
	sign.CanQuery = false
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
	label.TextColor3 = color
	label.TextStrokeColor3 = Color3.fromRGB(255, 245, 225)
	label.TextStrokeTransparency = 0
	label.Parent = gui
	gui.Parent = sign
end

local function styled(t: BasePart, colour: string, cf: CFrame, colors: { [string]: Color3 }): BasePart
	local p = t:Clone()
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CFrame = cf
	p.Color = colors[colour] or p.Color
	p.Material = if NEON[colour] then Enum.Material.Neon elseif GLASS[colour] then Enum.Material.Glass else Enum.Material.SmoothPlastic
	p.Transparency = if GLASS[colour] then 0.08 else 0
	p.Reflectance = if colour == "Gold" then 0.15 elseif GLASS[colour] then 0.25 else 0
	p.CastShadow = not NEON[colour]
	return p
end

-- ---------------------------------------------------------------- rods
-- The parts of one rod, as offsets from its grip (rod upright along +Y, reel toward -Z).
local function rodPieces(rodId: string): ({ { part: BasePart, offset: CFrame } }, CFrame?)
	local kit = ReplicatedStorage:FindFirstChild("Art") and ReplicatedStorage.Art:FindFirstChild("Rods")
	local name = ROD_KIT_NAME[rodId]
	local grip = kit and kit:FindFirstChild("Pivot_" .. name .. "Grip") :: BasePart?
	local tip = kit and kit:FindFirstChild("Pivot_" .. name .. "Tip") :: BasePart?
	if not kit or not grip then
		return {}, nil
	end
	local base = CFrame.new(grip.Position)
	local out = {}
	for _, t in kit:GetChildren() do
		if t:IsA("BasePart") and string.sub(t.Name, 1, #name + 1) == name .. "_" then
			table.insert(out, { part = t, offset = base:ToObjectSpace(t.CFrame) })
		end
	end
	return out, if tip then base:ToObjectSpace(CFrame.new(tip.Position)) else nil
end

local function colourOf(part: BasePart): string
	return string.match(part.Name, "_(%w+)$") or ""
end

local function dressRodPart(p: BasePart, rodId: string)
	local colour = colourOf(p)
	p.Color = if colour == "Spool" then C.rods[rodId].line elseif rodId == "crimson" and colour == "Gem" then Color3.fromRGB(220, 20, 50) else (ROD_COLORS[colour] or p.Color)
	p.Material = if colour == "Gem" or colour == "Glass" then Enum.Material.Glass else Enum.Material.SmoothPlastic
	p.Transparency = if colour == "Glass" then 0.3 else 0
	p.Reflectance = if colour == "Gold" or colour == "Silver" then 0.2 else 0
end

-- A fishing rod Tool: an invisible Handle at the grip with the rod pieces welded on, and a "Tip"
-- attachment where the line starts (the client draws the line and bobber).
local function makeTool(rodId: string): Tool
	local tool = Instance.new("Tool")
	tool.Name = TOOL_NAME
	tool.ToolTip = C.rods[rodId].name
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool:SetAttribute("Rod", rodId)
	-- held in the right hand: butt at the hip, tip up and out over the water (tuned in a play-test)
	tool.Grip = CFrame.Angles(math.rad(40), 0, 0)
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.35, 1.2, 0.35)
	handle.Transparency = 1
	handle.CanCollide = false
	handle.Massless = true
	handle.CFrame = CFrame.new()
	handle.Parent = tool
	local pieces, tipOffset = rodPieces(rodId)
	for _, pc in pieces do
		local p = pc.part:Clone()
		p.Anchored = false
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		p.CFrame = handle.CFrame * pc.offset
		dressRodPart(p, rodId)
		local w = Instance.new("WeldConstraint")
		w.Part0 = handle
		w.Part1 = p
		w.Parent = p
		p.Parent = tool
	end
	local att = Instance.new("Attachment")
	att.Name = "Tip"
	att.CFrame = tipOffset or CFrame.new(0, 6, 0)
	att.Parent = handle
	return tool
end

local function removeTools(player: Player)
	for _, where in { player:FindFirstChildOfClass("Backpack"), player.Character } do
		if where then
			for _, t in where:GetChildren() do
				if t:IsA("Tool") and t.Name == TOOL_NAME then
					t:Destroy()
				end
			end
		end
	end
end

local function giveRod(player: Player)
	local data = S.DataService.get(player)
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not data or not backpack then
		return
	end
	removeTools(player)
	local tool = makeTool(data.fishing.rod)
	tool.Parent = backpack
	-- put it straight in their hand
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		hum:EquipTool(tool)
	end
end

-- ---------------------------------------------------------------- the stand
local function standFrame(): CFrame
	local at = C.standAt
	local hit = Workspace:Raycast(at + Vector3.new(0, 30, 0), Vector3.new(0, -60, 0))
	local ground = if hit then hit.Position.Y else at.Y
	local pos = Vector3.new(at.X, ground, at.Z)
	return CFrame.lookAt(pos, Vector3.new(C.faceToward.X, ground, C.faceToward.Z))
end

local function buildStand(parent: Instance, at: CFrame): CFrame?
	local kit = ServerStorage:FindFirstChild("Art") and ServerStorage.Art:FindFirstChild("FisherStand")
	local originPart = kit and kit:FindFirstChild("Pivot_Origin")
	if not kit or not originPart or not originPart:IsA("BasePart") then
		warn("[FishingService] ServerStorage.Art.FisherStand is missing; Finn has no stand")
		return nil
	end
	local base = CFrame.new(originPart.Position)
	local stand = Instance.new("Model")
	stand.Name = "Stand"
	local keeper = at
	local racks: { [number]: CFrame } = {}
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
				signFace(stand, CFrame.new(world.Position) * at.Rotation, Vector2.new(4.2, 0.85), "Bait & Tackle", Color3.fromRGB(205, 60, 130))
			elseif string.sub(colour, 1, 4) == "Rack" then
				racks[tonumber(string.sub(colour, 5)) or 0] = CFrame.new(world.Position) * at.Rotation
			else
				stand:SetAttribute("Pivot" .. colour, world.Position)
			end
			continue
		end
		local p = styled(t, colour, world, COLORS)
		p.CanCollide = group == "Stand" and (colour == "Plank" or colour == "Wood" or colour == "Dark")
		p.CanQuery = p.CanCollide
		p:SetAttribute("Group", group)
		if colour == "Glow" then
			local light = Instance.new("PointLight")
			light.Color = Color3.fromRGB(255, 214, 160)
			light.Brightness = 1.3
			light.Range = 10
			light.Parent = p
		end
		p.Parent = stand
	end
	-- the four rods for sale, standing in the rack
	for i, rodId in C.order do
		local slot = racks[i]
		if slot then
			local pieces = rodPieces(rodId)
			for _, pc in pieces do
				local p = pc.part:Clone()
				p.Anchored = true
				p.CanCollide = false
				p.CanQuery = false
				p.CanTouch = false
				-- the grip sits 1.55 studs above the rod's butt, and the reel faces the street
				p.CFrame = slot * CFrame.new(0, 1.55, 0) * pc.offset
				dressRodPart(p, rodId)
				p.Parent = stand
			end
		end
	end
	stand:SetAttribute("Front", at.LookVector)
	stand.Parent = parent
	return keeper
end

local function near(player: Player): boolean
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	return hrp ~= nil and keeperRoot ~= nil and (hrp.Position - keeperRoot.Position).Magnitude <= C.talkRange + 8
end

local function buildKeeper(parent: Instance, feet: CFrame)
	local m = Instance.new("Model")
	m.Name = "Finn"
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
	prompt.ActionText = "Fishing"
	prompt.ObjectText = `{C.name} 🎣 {C.title}`
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = C.talkRange
	prompt.RequiresLineOfSight = false
	prompt.UIOffset = Vector2.new(0, 40)
	prompt.Parent = root
	prompt.Triggered:Connect(function(player: Player)
		if not talkLimiter:check(player) or not near(player) then
			return
		end
		fx:FireAllClients("FinnTalk", { userId = player.UserId, kind = "hello" })
		fx:FireClient(player, "FishMenu", {})
	end)
	m.Parent = parent
end

-- ---------------------------------------------------------------- the pond
local function buildPond(parent: Instance)
	local kit = ServerStorage:FindFirstChild("Art") and ServerStorage.Art:FindFirstChild("Pond")
	local originPart = kit and kit:FindFirstChild("Pivot_Origin")
	if not kit or not originPart or not originPart:IsA("BasePart") then
		warn("[FishingService] ServerStorage.Art.Pond is missing; no pond")
		return
	end
	local base = CFrame.new(originPart.Position)
	local pivots: { [string]: Vector3 } = {}
	local scene = Instance.new("Model")
	scene.Name = "Scene"
	for _, t in kit:GetChildren() do
		if not t:IsA("BasePart") then
			continue
		end
		local group, colour = string.match(t.Name, "^(%w+)_(%w+)$")
		if not group or not colour then
			continue
		end
		local world = origin * base:ToObjectSpace(t.CFrame)
		if group == "Pivot" then
			pivots[colour] = world.Position
			parent:SetAttribute("Pivot" .. colour, world.Position)
			continue
		end
		local p = styled(t, colour, world, COLORS)
		p:SetAttribute("Group", group)
		if colour == "Glow" then
			local light = Instance.new("PointLight")
			light.Color = Color3.fromRGB(255, 210, 150)
			light.Brightness = 1.6
			light.Range = 14
			light.Parent = p
		end
		if group == "Tree" and colour == "Blossom" then
			-- falling cherry petals
			local e = Instance.new("ParticleEmitter")
			e.Texture = C.fx.petal
			e.Rate = 6
			e.Lifetime = NumberRange.new(5, 8)
			e.Speed = NumberRange.new(0.5, 1.5)
			e.Acceleration = Vector3.new(0.6, -1.2, 0.3)
			e.SpreadAngle = Vector2.new(180, 180)
			e.Size = NumberSequence.new(0.35)
			e.Rotation = NumberRange.new(0, 360)
			e.RotSpeed = NumberRange.new(-90, 90)
			e.Shape = Enum.ParticleEmitterShape.Box
			e.Parent = p
		end
		p.Parent = scene
	end
	scene.Parent = parent
	local R = C.pondRadius
	-- the water: a glassy disc with drifting caustic ripples on top
	local water = Instance.new("Part")
	water.Name = "Water"
	water.Shape = Enum.PartType.Cylinder
	water.Size = Vector3.new(0.4, R * 2 + 0.6, R * 2 + 0.6)
	water.CFrame = origin * CFrame.new(0, C.waterY - 0.2, 0) * CFrame.Angles(0, 0, math.rad(90))
	water.Color = Color3.fromRGB(110, 205, 220)
	water.Material = Enum.Material.Glass
	water.Transparency = 0.35
	water.Reflectance = 0.15
	water.Anchored = true
	water.CanCollide = false
	water.CanQuery = false
	water.CanTouch = false
	water.CastShadow = false
	water.Parent = parent
	local ripple = Instance.new("Part")
	ripple.Name = "Ripple"
	ripple.Size = Vector3.new(R * 2, 0.05, R * 2)
	ripple.CFrame = origin * CFrame.new(0, C.waterY + 0.02, 0)
	ripple.Transparency = 1
	ripple.Anchored = true
	ripple.CanCollide = false
	ripple.CanQuery = false
	ripple.CanTouch = false
	ripple.Parent = parent
	for i, spd in { 0.5, -0.35 } do
		local tex = Instance.new("Texture")
		tex.Name = "Ripple" .. i
		tex.Texture = C.fx.ripple
		tex.Face = Enum.NormalId.Top
		tex.StudsPerTileU = 14 + 6 * i
		tex.StudsPerTileV = 14 + 6 * i
		tex.Transparency = 0.55
		tex.Color3 = Color3.fromRGB(230, 255, 255)
		tex:SetAttribute("Speed", spd)
		tex.Parent = ripple
	end
	-- the waterfalls: scrolling beams with mist and foam where they land
	for i = 1, 2 do
		local top, bot = pivots["Fall" .. i .. "Top"], pivots["Fall" .. i .. "Bot"]
		if top and bot then
			local holder = invisible(parent, "Fall" .. i, Vector3.one * 0.2, CFrame.new(top))
			holder.CanCollide = false
			holder.CanQuery = false
			local a0 = Instance.new("Attachment")
			a0.Parent = holder
			local a1 = Instance.new("Attachment")
			a1.Parent = holder -- (parent first: WorldPosition is only world-relative once it has a part)
			a1.WorldPosition = bot
			local beam = Instance.new("Beam")
			beam.Attachment0 = a0
			beam.Attachment1 = a1
			beam.Texture = C.fx.fall
			beam.TextureMode = Enum.TextureMode.Stretch
			beam.TextureLength = 1
			beam.TextureSpeed = -1.2
			beam.Width0 = if i == 1 then 4.2 else 2.6
			beam.Width1 = if i == 1 then 4.8 else 3.0
			beam.Color = ColorSequence.new(Color3.fromRGB(220, 250, 255))
			beam.Transparency = NumberSequence.new(0.15)
			beam.LightEmission = 0.4
			beam.FaceCamera = true
			beam.Segments = 10
			beam.CurveSize0 = 1.2
			beam.Parent = holder
			local mist = Instance.new("ParticleEmitter")
			mist.Texture = C.fx.splash
			mist.Rate = 8
			mist.Lifetime = NumberRange.new(0.6, 1.1)
			mist.Speed = NumberRange.new(2, 4)
			mist.SpreadAngle = Vector2.new(60, 60)
			mist.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(1, 2.4) })
			mist.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1) })
			mist.EmissionDirection = Enum.NormalId.Top
			mist.Parent = a1
		end
	end
	-- walkable ground: a ring of invisible slabs around the pond, out to the island's edge
	local inner, outer = R + 0.4, C.islandRadius
	local n = 36
	for k = 0, n - 1 do
		local a = 2 * math.pi * (k + 0.5) / n
		local mid = (inner + outer) / 2
		local w = 2 * math.pi * outer / n * 1.08
		invisible(parent, "Ground", Vector3.new(w, 2, outer - inner), origin * CFrame.Angles(0, -a, 0) * CFrame.new(0, -1, -mid))
		-- a low wall along the island edge so nobody falls off
		invisible(parent, "Edge", Vector3.new(w, 10, 1), origin * CFrame.Angles(0, -a, 0) * CFrame.new(0, 5, -(outer - 1)))
	end
	-- the art's own frame: "back" runs from the arrival gate toward the waterfalls
	local centre = origin.Position
	local arrive = pivots.Arrive or (centre - Vector3.new(0, 0, 42))
	local flat = Vector3.new(arrive.X - centre.X, 0, arrive.Z - centre.Z)
	local toGate = if flat.Magnitude > 0.1 then flat.Unit else Vector3.new(0, 0, -1)
	local back = -toGate
	local side = back:Cross(Vector3.yAxis).Unit
	-- the dock: a walkable deck from the shore out over the water, with rails (its planks are meshes)
	local dock = pivots.Dock
	local DOCK_LEN = 16
	if dock then
		local mid = dock + toGate * (DOCK_LEN / 2 - 0.8)
		local deckCf = CFrame.lookAt(Vector3.new(mid.X, dock.Y - 0.5, mid.Z), Vector3.new(mid.X, dock.Y - 0.5, mid.Z) + toGate)
		invisible(parent, "Dock", Vector3.new(6, 1, DOCK_LEN), deckCf)
		for _, s in { -1, 1 } do
			invisible(parent, "DockRail", Vector3.new(0.4, 8, DOCK_LEN), deckCf * CFrame.new(s * 3.2, 4.5, 0))
		end
		-- (+Z is the pond end: lookAt faces the shore)
		invisible(parent, "DockRail", Vector3.new(6.4, 8, 0.4), deckCf * CFrame.new(0, 4.5, DOCK_LEN / 2 + 0.2))
	end
	-- the pond: a fence ring at the water's edge (open where the dock meets it), and a floor below
	for k = 0, 47 do
		local a = 2 * math.pi * (k + 0.5) / 48
		local p = origin * CFrame.Angles(0, -a, 0) * CFrame.new(0, 0, -(R + 0.2))
		if dock then
			local rel = p.Position - dock
			local along = rel:Dot(toGate)
			local perp = (Vector3.new(rel.X, 0, rel.Z) - toGate * along).Magnitude
			if perp < 3.6 and along > -1 and along < DOCK_LEN + 1 then
				continue -- the dock's mouth
			end
		end
		invisible(parent, "PondFence", Vector3.new(2 * math.pi * R / 48 * 1.1, 9, 0.6), p * CFrame.new(0, 4.5, 0))
	end
	invisible(parent, "PondFloor", Vector3.new(R * 2.2, 1, R * 2.2), origin * CFrame.new(0, -3.2, 0))
	-- the hill behind the falls can't be climbed: a wall along the near half of its base
	local hill = centre + back * 38
	local last: Vector3? = nil
	for k = 0, 24 do
		local a = math.pi * k / 24
		local p = hill + side * (38 * math.cos(a)) - back * (15.5 * math.sin(a))
		if last then
			local m = (p + last) / 2
			invisible(parent, "HillWall", Vector3.new(1, 16, (p - last).Magnitude + 0.6), CFrame.lookAt(m, p) + Vector3.new(0, 8, 0))
		end
		last = p
	end
	-- the way home: the flower gate's prompt
	local exitPos = pivots.Exit
	if exitPos then
		signFace(parent, CFrame.lookAt(exitPos, Vector3.new(centre.X, exitPos.Y, centre.Z)), Vector2.new(3.4, 0.8), "Home ✨", Color3.fromRGB(205, 60, 130))
		local floorY = centre.Y
		local gate = invisible(parent, "ExitGate", Vector3.new(6, 6, 1), CFrame.lookAt(Vector3.new(exitPos.X, floorY + 3, exitPos.Z), Vector3.new(centre.X, floorY + 3, centre.Z)))
		gate.CanCollide = false
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Go home"
		prompt.ObjectText = "Leave the pond"
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 10
		prompt.RequiresLineOfSight = false
		prompt.Parent = gate
		prompt.Triggered:Connect(function(player: Player)
			if talkLimiter:check(player) then
				FishingService.leave(player)
			end
		end)
	end
	arriveCf = CFrame.lookAt(Vector3.new(arrive.X, centre.Y + 3.5, arrive.Z), centre + Vector3.new(0, 3.5, 0))
end

-- ---------------------------------------------------------------- warping
local function warp(player: Player, to: CFrame, entering: boolean)
	if warping[player] then
		return
	end
	local char = player.Character
	if not char or not char:FindFirstChild("HumanoidRootPart") then
		return
	end
	warping[player] = true
	fx:FireClient(player, "PondWarp", { entering = entering })
	task.delay(0.45, function()
		warping[player] = nil
		if not player.Parent or player.Character ~= char then
			return
		end
		char:PivotTo(to)
		inside[player] = entering
		player:SetAttribute("AtPond", entering)
		if entering then
			giveRod(player)
		else
			casts[player] = nil
			removeTools(player)
		end
	end)
end

function FishingService.enter(player: Player)
	if inside[player] or player:GetAttribute("Carrying") or player:GetAttribute("InArena") or player:GetAttribute("InThrift") then
		return
	end
	local x = rng:NextNumber(-3, 3)
	warp(player, arriveCf * CFrame.new(x, 0, 0), true)
end

function FishingService.leave(player: Player)
	if not inside[player] then
		return
	end
	warp(player, backCf or CFrame.new(0, 6, 0), false)
end

-- ---------------------------------------------------------------- fishing
local function rollRarity(odds: { [number]: number }): number
	local total = 0
	for _, w in odds do
		total += w
	end
	local roll = rng:NextNumber() * total
	local best = 1
	for r = 1, #Config.Rarities do
		local w = odds[r]
		if w then
			best = r
			roll -= w
			if roll <= 0 then
				return r
			end
		end
	end
	return best
end

local function holdingRod(player: Player): string?
	local char = player.Character
	local tool = char and char:FindFirstChild(TOOL_NAME)
	return if tool and tool:IsA("Tool") then tool:GetAttribute("Rod") :: string? else nil
end

local function cast(player: Player, target: any)
	local rodId = holdingRod(player)
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not inside[player] or not rodId or not hrp or typeof(target) ~= "Vector3" or casts[player] then
		return
	end
	local rod = C.rods[rodId]
	local lt = origin:PointToObjectSpace(target)
	local lp = origin:PointToObjectSpace(hrp.Position)
	local flat = Vector3.new(lt.X, 0, lt.Z)
	local dist = (Vector3.new(lp.X, 0, lp.Z) - flat).Magnitude
	if flat.Magnitude > C.pondRadius - 1 or dist > C.castRange.max + 6 or Vector3.new(lp.X, 0, lp.Z).Magnitude > C.pondRadius + 10 then
		return
	end
	local water = origin * Vector3.new(lt.X, C.waterY, lt.Z)
	local now = os.clock()
	local c: Cast = {
		target = water,
		phase = "wait",
		castAt = now,
		biteAt = now + 0.7 + rng:NextNumber(rod.bite[1], rod.bite[2]),
		rarity = 1,
		golden = false,
		mut = nil,
	}
	casts[player] = c
	fx:FireAllClients("FishCast", { userId = player.UserId, target = water, rod = rodId })
	task.delay(c.biteAt - now, function()
		if casts[player] ~= c or not player.Parent then
			return
		end
		c.phase = "bite"
		c.biteAt = os.clock()
		c.rarity = rollRarity(rod.odds)
		c.golden = rng:NextNumber() < rod.golden
		c.mut = if not c.golden and rng:NextNumber() < rod.coat then S.ConfigService.rollMutation() else nil
		fx:FireAllClients("FishBite", { userId = player.UserId })
		remote:FireClient(player, "hook", { rarity = c.rarity, golden = c.golden, zone = rod.zone, reel = rod.reel })
		-- nobody reels forever
		task.delay(C.maxReelSeconds + 2, function()
			if casts[player] == c then
				casts[player] = nil
				fx:FireAllClients("FishLost", { userId = player.UserId })
			end
		end)
	end)
end

local function reel(player: Player, won: any)
	local c = casts[player]
	if not c then
		return
	end
	if c.phase ~= "bite" then
		-- reeled in before a bite: just pull the line back
		casts[player] = nil
		fx:FireAllClients("FishCancel", { userId = player.UserId })
		return
	end
	local elapsed = os.clock() - c.biteAt
	casts[player] = nil
	if won ~= true or elapsed < 1.5 or elapsed > C.maxReelSeconds + 1 then
		fx:FireAllClients("FishLost", { userId = player.UserId })
		return
	end
	local data = S.DataService.get(player)
	local plot = S.PlotService.get(player)
	local pad = plot and S.PlotService.freePadFor(player)
	local pep = S.ConfigService.makePep(c.rarity, c.golden, c.mut)
	local sold = 0
	if plot and pad then
		local rec = S.PepService.create(pep, S.PlotService.padTop(plot, pad), "Pad", player.UserId)
		S.PepService.placeOnPad(rec, plot, pad, player.UserId)
		if pep.mut then
			fx:FireAllClients("Mutated", { pepId = pep.id, mut = pep.mut })
		end
	else
		sold = PepMath.sellValue(pep)
		S.EconomyService.addCoins(player, sold)
	end
	if data then
		data.fishing.best = math.max(data.fishing.best, c.rarity)
	end
	S.QuestService.bump(player, "fishCaught", 1, true)
	fx:FireAllClients("FishCatch", { userId = player.UserId, pep = pep, pad = pad, sold = sold, at = c.target })
	if c.rarity >= 6 or c.golden then
		task.delay(3, function()
			S.FoldexService.callout(`🎣 {player.DisplayName} fished up a {PepMath.displayName(pep)}!`, Config.Rarities[c.rarity].color)
		end)
	end
	pcall(function()
		S.MetricsService.log(player, "fish_catch", c.rarity, holdingRod(player) or "?")
	end)
	S.EconomyService.sync(player)
end

-- ---------------------------------------------------------------- the shop
local function buyRod(player: Player, rodId: string)
	local data = S.DataService.get(player)
	local rod = C.rods[rodId]
	if not data or not rod then
		return
	end
	if data.fishing.rods[rodId] then
		data.fishing.rod = rodId
		S.EconomyService.notify(player, `🎣 {rod.name} in hand!`, "good")
	else
		if not S.EconomyService.spend(player, rod.cost) then
			S.EconomyService.notify(player, `Need 💰{Format.abbrev(rod.cost)} for the {rod.name}`, "error")
			return
		end
		data.fishing.rods[rodId] = true
		data.fishing.rod = rodId
		S.EconomyService.notify(player, `🎣 You bought the {rod.name}!`, "good")
		fx:FireAllClients("FinnTalk", { userId = player.UserId, kind = "sold" })
		S.DataService.save(player, false)
	end
	if inside[player] then
		casts[player] = nil
		giveRod(player)
	end
	S.EconomyService.sync(player)
end

local function onAction(player: Player, action: any, arg: any)
	if type(action) ~= "string" or not actLimiter:check(player) or not S.DataService.isReady(player) then
		return
	end
	if action == "cast" then
		cast(player, arg)
	elseif action == "reel" then
		reel(player, arg)
	elseif action == "buy" and type(arg) == "string" then
		if near(player) or inside[player] then
			buyRod(player, arg)
		end
	elseif action == "go" then
		if not near(player) then
			return
		end
		if player:GetAttribute("Carrying") then
			fx:FireAllClients("FinnTalk", { userId = player.UserId, kind = "carry" })
			return
		end
		fx:FireAllClients("FinnTalk", { userId = player.UserId, kind = "warp" })
		task.delay(C.warpDelay, function()
			if player.Parent then
				FishingService.enter(player)
			end
		end)
	elseif action == "leave" then
		FishingService.leave(player)
	end
end

function FishingService.inside(player: Player): boolean
	return inside[player] == true
end

function FishingService.init(services)
	S = services
	fx = Remotes.get("Fx")
	remote = Remotes.get("Fishing")
end

function FishingService.start()
	local pond = Instance.new("Folder")
	pond.Name = "Pond"
	pond.Parent = Workspace
	pond:SetAttribute("Origin", origin.Position)
	buildPond(pond)

	local plaza = Instance.new("Folder")
	plaza.Name = "FisherStand"
	plaza.Parent = Workspace
	local at = standFrame()
	local feet = buildStand(plaza, at)
	if feet then
		buildKeeper(plaza, feet)
	end
	backCf = CFrame.new(at.Position + at.LookVector * 9 + Vector3.new(0, 3.5, 0)) * at.Rotation

	remote.OnServerEvent:Connect(onAction)
	local function track(player: Player)
		player.CharacterAdded:Connect(function()
			-- respawning (falling, resetting) always lands you back home
			inside[player] = nil
			casts[player] = nil
			player:SetAttribute("AtPond", false)
		end)
	end
	for _, p in Players:GetPlayers() do
		track(p)
	end
	Players.PlayerAdded:Connect(track)
	Players.PlayerRemoving:Connect(function(player)
		inside[player] = nil
		warping[player] = nil
		casts[player] = nil
		talkLimiter:clear(player)
		actLimiter:clear(player)
	end)
	-- anyone who slips into the pond is popped back out at the arrival point
	task.spawn(function()
		while true do
			task.wait(1)
			for player in inside do
				local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if hrp then
					local lp = origin:PointToObjectSpace(hrp.Position)
					if lp.Y < -0.8 and Vector3.new(lp.X, 0, lp.Z).Magnitude < C.pondRadius then
						hrp.Parent:PivotTo(arriveCf)
					end
				end
			end
		end
	end)
	-- Studio-only test hook: Workspace attribute DebugPond = "enter" / "leave" / "<rod id>" (own it + hold it).
	if RunService:IsStudio() then
		Workspace:GetAttributeChangedSignal("DebugPond"):Connect(function()
			local v = Workspace:GetAttribute("DebugPond")
			if type(v) ~= "string" then
				return
			end
			Workspace:SetAttribute("DebugPond", nil)
			for _, p in Players:GetPlayers() do
				if v == "enter" then
					FishingService.enter(p)
				elseif v == "leave" then
					FishingService.leave(p)
				elseif C.rods[v] then
					local d = S.DataService.get(p)
					if d then
						d.fishing.rods[v] = true
						d.fishing.rod = v
						if inside[p] then
							giveRod(p)
						end
						S.EconomyService.sync(p)
					end
				end
			end
		end)
	end
end

return FishingService
