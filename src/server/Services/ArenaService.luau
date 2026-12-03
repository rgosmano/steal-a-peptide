--!strict
-- ArenaService: the Pep Battle Arena and the Warlock's stand.
--  * The stand (art/WarlockStandKit.glb → ServerStorage.Art.WarlockStand) sits on the west plaza.
--    The Warlock himself is an invisible collider "Root" with a prompt; every client dresses and
--    animates him (WarlockController, art/WarlockKit.glb → ReplicatedStorage.Art.Warlock).
--    Talking to him warps you to the arena (no carrying a Pep in).
--  * The arena (art/ArenaKit.glb → ServerStorage.Art.Arena) floats far above the map at
--    Config.Arena.origin: a compass-star floor on a sky rock, balustrades and lanterns, crystal
--    pillars, a grand gate with a winged star, balconies, banners, islands in the sky. Props are
--    placed from LAYOUT; walkable surfaces are plain invisible Parts (meshes don't collide).
--  * A second Warlock stands at the gate as referee. The exit arch at the entrance takes you home.
-- Battles themselves are BattleService.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local RateLimiter = require(Shared.Util.RateLimiter)
local Remotes = require(Shared.Util.Remotes)

local ArenaService = {}
local S: any
local fx: RemoteEvent
local C = Config.Arena
local talkLimiter = RateLimiter.new(0.4, 1)
local inside: { [Player]: boolean } = {}
local warping: { [Player]: boolean } = {}
local backCf: CFrame? = nil -- where leaving the arena drops you: in front of the stand
local origin = CFrame.new(C.origin)
local R_FLOOR = 34
local R_EDGE = 48 -- outer edge of the terrace

local COLORS: { [string]: Color3 } = {
	Marble = Color3.fromRGB(252, 244, 240),
	Cream = Color3.fromRGB(255, 246, 232),
	Pink = Color3.fromRGB(238, 118, 168),
	Rose = Color3.fromRGB(214, 82, 136),
	Gold = Color3.fromRGB(245, 192, 72),
	Glow = Color3.fromRGB(255, 220, 130),
	Crystal = Color3.fromRGB(250, 95, 190),
	Glass = Color3.fromRGB(255, 175, 225),
	Rock = Color3.fromRGB(176, 124, 166),
	Grass = Color3.fromRGB(156, 214, 136),
	Leaf = Color3.fromRGB(112, 182, 112),
	Flower = Color3.fromRGB(255, 140, 190),
	Blush = Color3.fromRGB(255, 200, 225),
	Blossom = Color3.fromRGB(255, 178, 212),
	Bark = Color3.fromRGB(150, 100, 90),
	Water = Color3.fromRGB(170, 228, 255),
	Shadow = Color3.fromRGB(150, 90, 130),
}
local NEON: { [string]: boolean } = { Glow = true, Water = true }
-- crystals are pink glass: as Neon they glowed almost white and lost their colour
local GLASS: { [string]: boolean } = { Glass = true, Crystal = true }

-- ---------------------------------------------------------------- layout
-- Arena-local positions (studs): the entrance is at -Z, the gate at +Z, floor top at y = 0.
-- face = the way the prop's front looks; `center` = toward the middle of the floor.
type Entry = { kind: string, pos: Vector3, face: Vector3?, center: boolean?, scale: number?, tag: string? }

local function layout(): { Entry }
	local L: { Entry } = {
		{ kind = "Underside", pos = Vector3.zero },
		{ kind = "Floor", pos = Vector3.zero },
		{ kind = "Terrace", pos = Vector3.zero },
		{ kind = "Gate", pos = Vector3.new(0, 0, 41), face = Vector3.new(0, 0, -1) },
		{ kind = "Halo", pos = Vector3.new(0, 25, 39.5), face = Vector3.new(0, 0, -1), tag = "Spin" },
		{ kind = "Halo", pos = Vector3.new(0, 31, 41), face = Vector3.new(0, 0, -1), scale = 0.6, tag = "Spin" },
		{ kind = "Carpet", pos = Vector3.new(0, 0, -40), face = Vector3.new(0, 0, -1) },
		{ kind = "Podium", pos = Vector3.new(-12, 0, 0), face = Vector3.new(1, 0, 0), tag = "PodiumL" },
		{ kind = "Podium", pos = Vector3.new(12, 0, 0), face = Vector3.new(-1, 0, 0), tag = "PodiumR" },
	}
	for _, p in { Vector3.new(-9, 0, -40), Vector3.new(9, 0, -40), Vector3.new(-30, 0, 24), Vector3.new(30, 0, 24) } do
		table.insert(L, { kind = "Pillar", pos = p, center = true })
	end
	for _, s in { 1, -1 } do
		table.insert(L, { kind = "Balcony", pos = Vector3.new(s * 42, 0, 4), center = true })
		table.insert(L, { kind = "Banner", pos = Vector3.new(s * 38.4, 13.5, 4), center = true })
		table.insert(L, { kind = "Banner", pos = Vector3.new(s * 11.6, 16.5, 38.4), face = Vector3.new(0, 0, -1) })
		table.insert(L, { kind = "Island", pos = Vector3.new(s * 95, 30, 110), center = true })
		table.insert(L, { kind = "Island", pos = Vector3.new(s * 120, 12, -40), center = true, scale = 0.7 })
	end
	table.insert(L, { kind = "Island", pos = Vector3.new(-30, 55, 150), center = true, scale = 0.8 })
	-- balustrade ring with planters and lanterns, open at the entrance and the gate
	local RR = R_FLOOR + 1.2
	for k = 0, 27 do
		local a = 2 * math.pi * (k + 0.5) / 28 - math.pi / 2
		local rel = (a + math.pi / 2 + math.pi) % (2 * math.pi) - math.pi
		if math.abs(rel) < 0.2 or math.abs(math.abs(rel) - math.pi) < 0.32 then
			continue
		end
		local pos = Vector3.new(RR * math.cos(a), 0, RR * math.sin(a))
		table.insert(L, { kind = "Rail", pos = pos, center = true })
		if k % 2 == 0 then
			table.insert(L, { kind = "Planter", pos = pos + Vector3.new(0, 3.0, 0), center = true, scale = 0.9 })
		end
		local b = 2 * math.pi * (k + 1) / 28 - math.pi / 2
		table.insert(L, { kind = "Lantern", pos = Vector3.new(RR * math.cos(b), 0, RR * math.sin(b)), center = true })
	end
	return L
end

-- ---------------------------------------------------------------- building helpers
local function kitParts(kit: Instance): ({ [string]: { BasePart } }, { [string]: BasePart })
	local groups: { [string]: { BasePart } } = {}
	local pivots: { [string]: BasePart } = {}
	for _, t in kit:GetChildren() do
		if t:IsA("BasePart") then
			local group, colour = string.match(t.Name, "^(%w+)_(%w+)$")
			if group == "Pivot" and colour then
				pivots[colour] = t
			elseif group then
				groups[group] = groups[group] or {}
				table.insert(groups[group], t)
			end
		end
	end
	return groups, pivots
end

local function styled(t: BasePart, colour: string, cf: CFrame, scale: number): BasePart
	local p = t:Clone()
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Size = t.Size * scale
	p.CFrame = cf
	p.Color = COLORS[colour] or p.Color
	p.Material = if NEON[colour] then Enum.Material.Neon elseif GLASS[colour] then Enum.Material.Glass else Enum.Material.SmoothPlastic
	p.Transparency = if colour == "Glass" or colour == "Water" then 0.25 elseif colour == "Crystal" then 0.08 else 0
	p.Reflectance = if colour == "Gold" then 0.15 elseif colour == "Crystal" then 0.25 else 0
	p.CastShadow = not NEON[colour] and not GLASS[colour]
	return p
end

-- an invisible walkable / blocking part
local function solid(parent: Instance, name: string, size: Vector3, cf: CFrame, shape: Enum.PartType?): Part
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

-- ---------------------------------------------------------------- the arena
local function buildArena(parent: Instance): { [string]: CFrame }
	local tags: { [string]: CFrame } = {}
	local art = ServerStorage:FindFirstChild("Art")
	local kit = art and art:FindFirstChild("Arena")
	if not kit then
		warn("[ArenaService] ServerStorage.Art.Arena is missing; the arena has no props")
	else
		local groups, pivots = kitParts(kit)
		for n, e in layout() do
			local base = pivots[e.kind]
			local list = groups[e.kind]
			if not base or not list then
				continue
			end
			local face = if e.center then (Vector3.new(-e.pos.X, 0, -e.pos.Z)).Unit else (e.face or Vector3.new(0, 0, -1))
			local cf = origin * CFrame.lookAt(e.pos, e.pos + face)
			local s = e.scale or 1
			local model = Instance.new("Model")
			model.Name = e.kind .. n
			for _, t in list do
				local colour = string.match(t.Name, "_(%w+)$") or ""
				local rel = base.CFrame:ToObjectSpace(t.CFrame)
				local p = styled(t, colour, cf * CFrame.new(rel.Position * s) * rel.Rotation, s)
				if colour == "Glow" and (e.kind == "Lantern" or e.kind == "Halo") then
					local light = Instance.new("PointLight")
					light.Color = Color3.fromRGB(255, 214, 160)
					light.Brightness = 0.8
					light.Range = 14
					light.Shadows = false
					light.Parent = p
				end
				p.Parent = model
			end
			if e.tag then
				model:SetAttribute("Tag", e.tag)
				tags[e.tag] = cf
			end
			model.Parent = parent
		end
	end

	-- walkable floor + terrace, the rails, gate wall and balconies as simple solids
	local cols = Instance.new("Folder")
	cols.Name = "Collision"
	cols.Parent = parent
	solid(cols, "Ground", Vector3.new(2, R_EDGE * 2, R_EDGE * 2), origin * CFrame.new(0, -1, 0) * CFrame.Angles(0, 0, math.pi / 2), Enum.PartType.Cylinder)
	for k = 0, 47 do -- an invisible fence round the terrace edge so nobody walks off the rock
		local a = 2 * math.pi * k / 48
		local pos = Vector3.new(R_EDGE * math.cos(a), 8, R_EDGE * math.sin(a))
		solid(cols, "Fence", Vector3.new(6.6, 16, 1), origin * CFrame.lookAt(pos, Vector3.new(0, 8, 0)))
	end
	for _, p in { Vector3.new(-9, 0, -40), Vector3.new(9, 0, -40), Vector3.new(-30, 0, 24), Vector3.new(30, 0, 24) } do
		solid(cols, "Pillar", Vector3.new(3.6, 14, 3.6), origin * CFrame.new(p + Vector3.new(0, 7, 0)))
	end
	solid(cols, "GateWall", Vector3.new(24, 20, 6), origin * CFrame.new(0, 10, 42))
	for _, s in { 1, -1 } do
		solid(cols, "Balcony", Vector3.new(7, 7.2, 18), origin * CFrame.new(s * 42, 3.6, 4))
	end
	-- the rail ring (low walls) with gaps for the entrance and the gate
	local RR = R_FLOOR + 1.2
	for k = 0, 27 do
		local a = 2 * math.pi * (k + 0.5) / 28 - math.pi / 2
		local rel = (a + math.pi / 2 + math.pi) % (2 * math.pi) - math.pi
		if math.abs(rel) < 0.2 or math.abs(math.abs(rel) - math.pi) < 0.32 then
			continue
		end
		local pos = Vector3.new(RR * math.cos(a), 1.5, RR * math.sin(a))
		solid(cols, "Rail", Vector3.new(8, 3, 0.9), origin * CFrame.lookAt(pos, Vector3.new(0, 1.5, 0)))
	end
	return tags
end

-- the way home: a glowing arch behind the entrance carpet
local function buildExit(parent: Instance): BasePart
	local at = origin * CFrame.new(0, 0, -45) -- faces +Z, into the arena
	local function part(name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = cf
		p.Color = color
		p.Material = mat
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = parent
		return p
	end
	local gold = Color3.fromRGB(245, 192, 72)
	for _, s in { 1, -1 } do
		part("ExitPost", Vector3.new(0.8, 8, 0.8), at * CFrame.new(s * 3, 4, 0), gold, Enum.Material.SmoothPlastic)
	end
	part("ExitTop", Vector3.new(7, 0.8, 0.8), at * CFrame.new(0, 8.2, 0), gold, Enum.Material.SmoothPlastic)
	local veil = part("ExitVeil", Vector3.new(5.2, 7.6, 0.2), at * CFrame.new(0, 4, 0), Color3.fromRGB(255, 160, 215), Enum.Material.Neon)
	veil.Transparency = 0.45
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back -- the side facing into the arena
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 0.25, 0)
	label.Position = UDim2.fromScale(0, 0.05)
	label.BackgroundTransparency = 1
	label.Text = "✨ Home ✨"
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.3
	label.Parent = gui
	gui.Parent = veil
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Go home"
	prompt.ObjectText = "Leave the arena"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = veil
	prompt.Triggered:Connect(function(player: Player)
		if talkLimiter:check(player) then
			ArenaService.leave(player)
		end
	end)
	return veil
end

-- ---------------------------------------------------------------- the stand
local function standFrame(): CFrame
	local at = C.standAt
	local hit = Workspace:Raycast(at + Vector3.new(0, 30, 0), Vector3.new(0, -60, 0))
	local ground = if hit then hit.Position.Y else at.Y
	local pos = Vector3.new(at.X, ground, at.Z)
	return CFrame.lookAt(pos, Vector3.new(C.faceToward.X, ground, C.faceToward.Z))
end

local SIGN_TEXT = "Pep Battle Arena"

local function buildStand(parent: Instance, at: CFrame): CFrame?
	local art = ServerStorage:FindFirstChild("Art")
	local kit = art and art:FindFirstChild("WarlockStand")
	local originPart = kit and kit:FindFirstChild("Pivot_Origin")
	if not kit or not originPart or not originPart:IsA("BasePart") then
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
				local sign = Instance.new("Part")
				sign.Name = "SignFace"
				sign.Size = Vector3.new(3.0, 0.7, 0.05)
				sign.CFrame = CFrame.new(world.Position) * at.Rotation * CFrame.new(0, 0, -0.08)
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
				label.Text = SIGN_TEXT
				label.Font = Enum.Font.FredokaOne
				label.TextScaled = true
				label.TextColor3 = Color3.fromRGB(205, 60, 130)
				label.TextStrokeColor3 = Color3.fromRGB(255, 240, 210)
				label.TextStrokeTransparency = 0
				label.Parent = gui
				gui.Parent = sign
				sign.Parent = stand
			else
				stand:SetAttribute("Pivot" .. colour, world.Position) -- Halo / Crystal spin and bob on clients
			end
			continue
		end
		local p = styled(t, colour, world, 1)
		p.CanCollide = group == "Stand" and (colour == "Cream" or colour == "Pink")
		p.CanQuery = p.CanCollide
		p:SetAttribute("Group", group)
		if colour == "Glow" and group == "Stand" then
			local light = Instance.new("PointLight")
			light.Color = Color3.fromRGB(255, 210, 150)
			light.Brightness = 1.4
			light.Range = 12
			light.Parent = p
		end
		p.Parent = stand
	end
	stand.Parent = parent
	return keeper
end

-- The Warlock: an invisible collider the size of him. `prompt` = talk to him (the stand only).
local function buildKeeper(parent: Instance, feet: CFrame, withPrompt: boolean): Model
	local m = Instance.new("Model")
	m.Name = "Warlock"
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
	if withPrompt then
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Battle Arena"
		prompt.ObjectText = `{C.name} ✨ {C.title}`
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = C.talkRange
		prompt.RequiresLineOfSight = false
		prompt.UIOffset = Vector2.new(0, 40)
		prompt.Parent = root
		prompt.Triggered:Connect(function(player: Player)
			if not talkLimiter:check(player) then
				return
			end
			local char = player.Character
			local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			if not hrp or (hrp.Position - root.Position).Magnitude > C.talkRange + 6 then
				return
			end
			if player:GetAttribute("Carrying") then
				fx:FireAllClients("WarlockTalk", { userId = player.UserId, carry = true })
				return
			end
			fx:FireAllClients("WarlockTalk", { userId = player.UserId, warp = true })
			task.delay(C.warpDelay, function()
				if player.Parent and not player:GetAttribute("Carrying") then
					ArenaService.enter(player)
				end
			end)
		end)
	end
	m.Parent = parent
	return m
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
	fx:FireClient(player, "ArenaWarp", { entering = entering })
	task.delay(0.45, function()
		warping[player] = nil
		if not player.Parent or player.Character ~= char then
			return
		end
		if not entering then
			S.BattleService.release(player) -- off a podium / out of a battle first
		end
		char:PivotTo(to)
		inside[player] = entering
		player:SetAttribute("InArena", entering)
	end)
end

function ArenaService.inside(player: Player): boolean
	return inside[player] == true
end

function ArenaService.origin(): CFrame
	return origin
end

function ArenaService.enter(player: Player)
	if inside[player] or player:GetAttribute("Carrying") or player:GetAttribute("InThrift") then
		return
	end
	local x = math.random(-30, 30) / 10
	warp(player, origin * CFrame.new(x, 3.5, -40) * CFrame.Angles(0, math.pi, 0), true)
end

function ArenaService.leave(player: Player)
	if not inside[player] then
		return
	end
	warp(player, backCf or CFrame.new(0, 6, 0), false)
end

function ArenaService.init(services)
	S = services
	fx = Remotes.get("Fx")
end

function ArenaService.start()
	local world = Instance.new("Folder")
	world.Name = "Arena"
	world.Parent = Workspace
	local tags = buildArena(world)
	world:SetAttribute("Origin", origin.Position)
	for name, cf in tags do
		world:SetAttribute("At" .. name, cf.Position)
	end
	buildExit(world)
	-- the referee, by the gate, looking at the star
	buildKeeper(world, origin * CFrame.lookAt(Vector3.new(0, 0, 31), Vector3.new(0, 0, 0)), false)

	local plaza = Instance.new("Folder")
	plaza.Name = "WarlockStand"
	plaza.Parent = Workspace
	local at = standFrame()
	local feet = buildStand(plaza, at)
	local art = ReplicatedStorage:FindFirstChild("Art")
	if feet and art and art:FindFirstChild("Warlock") then
		buildKeeper(plaza, feet, true)
	end
	backCf = CFrame.new(at.Position + at.LookVector * 9 + Vector3.new(0, 3.5, 0)) * at.Rotation

	local function track(player: Player)
		player.CharacterAdded:Connect(function()
			-- respawning (falling, resetting) always lands you back home
			inside[player] = nil
			player:SetAttribute("InArena", false)
		end)
	end
	for _, p in Players:GetPlayers() do
		track(p)
	end
	Players.PlayerAdded:Connect(track)
	Players.PlayerRemoving:Connect(function(player)
		inside[player] = nil
		warping[player] = nil
		talkLimiter:clear(player)
	end)

	-- Studio-only test hook: Workspace attribute DebugArena = "enter" / "leave".
	if RunService:IsStudio() then
		Workspace:GetAttributeChangedSignal("DebugArena"):Connect(function()
			local v = Workspace:GetAttribute("DebugArena")
			if v == nil then
				return
			end
			for _, p in Players:GetPlayers() do
				if v == "enter" then
					ArenaService.enter(p)
				elseif v == "leave" then
					ArenaService.leave(p)
				end
			end
			Workspace:SetAttribute("DebugArena", nil)
		end)
	end
end

return ArenaService
