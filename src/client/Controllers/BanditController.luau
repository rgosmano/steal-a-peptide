--!strict
-- BanditController: dresses the Bead Bandit and animates her, on every client.
-- The server walks an invisible anchored "Root" part around (Workspace.BeadBandit, see
-- BanditService); this controller builds her from the art kit (art/BanditKit.glb →
-- ReplicatedStorage.Art.Bandit, modelled in tools/blender/bandit_kit.py) and poses her in code:
--   sneak  tiptoeing in, hunched, peeking left and right
--   grab   a quick crouch-and-reach when she snatches the Pep
--   run    sprinting off with the Pep on her head, both hands steadying it, cape streaming
--   flee   running with her arms flailing (bonked off a bubble, or the Pep got away)
--   frozen wriggling inside a Bubble Wand / turret bubble
--   idle   hand on hip, flipping her gold coin
--   dizzy  spinning when somebody catches or scares her
-- Every piece is rigid and named <Bone>_<Colour>; "Pivot_<Bone>" markers in the kit are the
-- joints. The server's attributes (Carrying, Fleeing, FrozenUntil, Ended) pick the move.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local BanditController = {}

local COLORS: { [string]: Color3 } = {
	Skin = Color3.fromRGB(255, 218, 198),
	Hair = Color3.fromRGB(255, 140, 182),
	Magenta = Color3.fromRGB(190, 36, 108),
	Pink = Color3.fromRGB(240, 86, 158),
	Blouse = Color3.fromRGB(255, 226, 234),
	Yellow = Color3.fromRGB(255, 210, 92),
	Gold = Color3.fromRGB(245, 190, 70),
	Brown = Color3.fromRGB(120, 66, 58),
	Dark = Color3.fromRGB(74, 38, 46),
	Stocking = Color3.fromRGB(100, 52, 62),
	Boot = Color3.fromRGB(130, 50, 64),
	Gem = Color3.fromRGB(255, 100, 180),
	Eye = Color3.fromRGB(240, 172, 40),
	White = Color3.fromRGB(255, 255, 255),
}

local PARENT: { [string]: string } = {
	Torso = "Hips",
	Head = "Torso",
	Cape = "Torso",
	ArmUL = "Torso",
	ArmLL = "ArmUL",
	ArmUR = "Torso",
	ArmLR = "ArmUR",
	Coin = "ArmLR",
	LegUL = "Hips",
	LegLL = "LegUL",
	LegUR = "Hips",
	LegLR = "LegUR",
}
-- parents before children
local ORDER = { "Hips", "Torso", "Head", "Cape", "ArmUL", "ArmLL", "ArmUR", "ArmLR", "Coin", "LegUL", "LegLL", "LegUR", "LegLR" }

type Pose = { [string]: CFrame }

type Rig = {
	model: Model,
	parts: { BasePart },
	rest: { CFrame },
	bones: { string },
	pivots: { [string]: Vector3 },
	pose: Pose, -- smoothed joint rotations
	hips: Vector3, -- smoothed hip offset
	spin: number,
	phase: number,
	speed: number,
	vis: CFrame,
	ground: number,
	lastPos: Vector3,
	wasCarrying: boolean,
	grabUntil: number,
	t0: number,
}

local current: { root: BasePart, bandit: Model, rig: Rig }? = nil

local function kit(): Model?
	local art = ReplicatedStorage:FindFirstChild("Art")
	local k = art and art:FindFirstChild("Bandit")
	return if k and k:IsA("Model") and k:FindFirstChild("Pivot_Origin") then k else nil
end

local function buildRig(k: Model): Rig
	local origin = (k:FindFirstChild("Pivot_Origin") :: BasePart).Position
	local base = CFrame.new(origin)
	local model = Instance.new("Model")
	model.Name = "BanditLook"
	local rig: Rig = {
		model = model,
		parts = {},
		rest = {},
		bones = {},
		pivots = {},
		pose = {},
		hips = Vector3.zero,
		spin = 0,
		phase = 0,
		speed = 0,
		vis = CFrame.identity,
		ground = 0,
		lastPos = Vector3.zero,
		wasCarrying = false,
		grabUntil = 0,
		t0 = os.clock(),
	}
	for _, t in k:GetChildren() do
		if not t:IsA("BasePart") then
			continue
		end
		local bone, colour = string.match(t.Name, "^(%w+)_(%w+)$")
		if bone == "Pivot" and colour then
			rig.pivots[colour] = t.Position - origin
			continue
		end
		if not bone or not colour then
			continue
		end
		local p = t:Clone()
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = colour ~= "Gold" and colour ~= "Gem"
		p.Color = COLORS[colour :: string] or p.Color
		p.Material = if colour == "Gem" then Enum.Material.Glass else Enum.Material.SmoothPlastic
		p.Reflectance = if colour == "Gold" then 0.15 elseif colour == "Gem" then 0.2 else 0
		p.Parent = model
		table.insert(rig.parts, p)
		table.insert(rig.rest, base:ToObjectSpace(t.CFrame))
		table.insert(rig.bones, bone :: string)
	end
	for _, b in ORDER do
		rig.pose[b] = CFrame.identity
		rig.pivots[b] = rig.pivots[b] or Vector3.zero
	end
	return rig
end

-- ---------------------------------------------------------------- poses
local function A(x: number, y: number?, z: number?): CFrame
	return CFrame.Angles(x, y or 0, z or 0)
end

-- Her left is -X in Roblox space, so "arm out" is -Z rotation on the left, +Z on the right.
local function sneak(ph: number, t: number): (Pose, Vector3)
	local s = math.sin(ph)
	return {
		Hips = A(0, 0.12 * s, 0),
		Torso = A(-0.32, -0.1 * s, 0),
		Head = A(0.22, 0.55 * math.sin(t * 1.7), 0.06 * math.sin(t * 1.7)),
		Cape = A(-0.12 - 0.05 * math.cos(ph), 0, 0.05 * s),
		ArmUL = A(0.95 + 0.12 * s, 0, -0.3),
		ArmLL = A(1.1 + 0.15 * math.sin(t * 9), 0, 0.2),
		ArmUR = A(0.95 - 0.12 * s, 0, 0.3),
		ArmLR = A(1.1 + 0.15 * math.sin(t * 9 + 1.5), 0, -0.2),
		Coin = CFrame.identity,
		LegUL = A(0.3 + 0.6 * s),
		LegLL = A(-(0.35 + 0.7 * math.max(0, s))),
		LegUR = A(0.3 - 0.6 * s),
		LegLR = A(-(0.35 + 0.7 * math.max(0, -s))),
	}, Vector3.new(0, -0.38 + 0.14 * math.abs(math.cos(ph)), 0)
end

local function run(ph: number, carrying: boolean, t: number): (Pose, Vector3)
	local s = math.sin(ph)
	local pose: Pose = {
		Hips = A(0, 0.1 * s, 0),
		Torso = A(-0.18, -0.16 * s, 0),
		Head = A(-0.05, 0, 0.05 * s),
		Cape = A(-0.75 - 0.15 * math.sin(2 * ph), 0, 0.08 * s),
		Coin = CFrame.identity,
		LegUL = A(0.95 * s),
		LegLL = A(-(0.25 + 1.25 * math.max(0, -s))),
		LegUR = A(-0.95 * s),
		LegLR = A(-(0.25 + 1.25 * math.max(0, s))),
	}
	if carrying then
		-- both hands up steadying the Pep on her head
		pose.ArmUL = A(2.75 + 0.06 * s, 0, -0.42)
		pose.ArmLL = A(0.75, 0, 0.25)
		pose.ArmUR = A(2.75 - 0.06 * s, 0, 0.42)
		pose.ArmLR = A(0.75, 0, -0.25)
	else
		-- panicked flailing
		pose.ArmUL = A(2.3 + 0.5 * math.sin(t * 15), 0, -0.7)
		pose.ArmLL = A(0.5 + 0.4 * math.sin(t * 15 + 1), 0, 0)
		pose.ArmUR = A(2.3 + 0.5 * math.sin(t * 15 + 2), 0, 0.7)
		pose.ArmLR = A(0.5 + 0.4 * math.sin(t * 15 + 3), 0, 0)
	end
	return pose, Vector3.new(0, -0.05 + 0.18 * math.abs(s), 0)
end

local function grab(): (Pose, Vector3)
	return {
		Hips = CFrame.identity,
		Torso = A(-0.75),
		Head = A(0.35),
		Cape = A(-0.3),
		ArmUL = A(1.15, 0, -0.15),
		ArmLL = A(0.3),
		ArmUR = A(1.15, 0, 0.15),
		ArmLR = A(0.3),
		Coin = CFrame.identity,
		LegUL = A(0.9),
		LegLL = A(-1.4),
		LegUR = A(0.6),
		LegLR = A(-1.2),
	}, Vector3.new(0, -0.75, 0)
end

local function frozen(t: number): (Pose, Vector3)
	local w = math.sin(t * 18)
	return {
		Hips = A(0, 0, 0.06 * w),
		Torso = A(-0.05, 0, 0.14 * w),
		Head = A(0.1, 0.35 * math.sin(t * 11), -0.1 * w),
		Cape = A(-0.2, 0, 0.1 * w),
		ArmUL = A(1.6 + 0.6 * math.sin(t * 20), 0, -0.8),
		ArmLL = A(0.6 + 0.5 * math.sin(t * 20 + 1)),
		ArmUR = A(1.6 + 0.6 * math.sin(t * 20 + 2.5), 0, 0.8),
		ArmLR = A(0.6 + 0.5 * math.sin(t * 20 + 3.5)),
		Coin = CFrame.identity,
		LegUL = A(0.5 * math.sin(t * 16)),
		LegLL = A(-0.6 - 0.4 * math.sin(t * 16)),
		LegUR = A(0.5 * math.sin(t * 16 + math.pi)),
		LegLR = A(-0.6 - 0.4 * math.sin(t * 16 + math.pi)),
	}, Vector3.new(0, 0.6 + 0.12 * math.abs(w), 0)
end

local COIN_CYCLE = 2.6
local function idle(t: number): (Pose, Vector3, number, number)
	local k = t % COIN_CYCLE
	-- right hand: wind up, flick the coin up, catch it
	local flickArm = if k < 0.25 then A(0.6, 0, 0.15) elseif k < 0.45 then A(1.1, 0, 0.15) else A(0.85, 0, 0.15)
	local flight = math.clamp((k - 0.4) / 0.85, 0, 1)
	local height = 4 * 1.9 * flight * (1 - flight)
	local spinX = if flight > 0 and flight < 1 then flight * 18 else 0
	return {
		Hips = A(0, 0.08, 0.03),
		Torso = A(0.03 * math.sin(t * 2), -0.1, 0),
		Head = A(0.06, 0.25 + 0.1 * math.sin(t * 0.7), 0.1),
		Cape = A(-0.06 - 0.04 * math.sin(t * 1.3), 0, 0.03 * math.sin(t * 0.9)),
		ArmUL = A(0.15, 0, -0.55), -- hand on hip
		ArmLL = A(0.45, 0, 1.35),
		ArmUR = flickArm,
		ArmLR = A(1.35),
		Coin = A(spinX),
		LegUL = A(0.05, 0, -0.08),
		LegLL = A(-0.05),
		LegUR = A(-0.12, 0.25, 0.05),
		LegLR = A(-0.35),
	}, Vector3.new(0, -0.03 + 0.02 * math.sin(t * 2), 0), height, flight
end

-- ---------------------------------------------------------------- per frame
local function smoothTo(rig: Rig, target: Pose, hips: Vector3, dt: number, rate: number)
	local a = 1 - math.exp(-dt * rate)
	for b, cf in target do
		rig.pose[b] = (rig.pose[b] or CFrame.identity):Lerp(cf, a)
	end
	rig.hips = rig.hips:Lerp(hips, a)
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function groundBelow(rig: Rig, root: BasePart, bandit: Model): number
	local ignore: { Instance } = { rig.model, bandit }
	for _, plr in game:GetService("Players"):GetPlayers() do
		if plr.Character then
			table.insert(ignore, plr.Character)
		end
	end
	for _, name in { "Peps", "ClientFx" } do
		local f = Workspace:FindFirstChild(name)
		if f then
			table.insert(ignore, f)
		end
	end
	rayParams.FilterDescendantsInstances = ignore
	local hit = Workspace:Raycast(root.Position + Vector3.new(0, 4, 0), Vector3.new(0, -14, 0), rayParams)
	return if hit then hit.Position.Y else root.Position.Y -- the server already stands her on the ground
end

local function step(dt: number)
	local cur = current
	if not cur then
		return
	end
	local root, bandit, rig = cur.root, cur.bandit, cur.rig
	if not root.Parent or not bandit.Parent then
		rig.model:Destroy() -- the raid is over (the server removed her)
		current = nil
		return
	end
	local now = os.clock()
	local t = now - rig.t0
	-- follow the server's root smoothly (it only replicates ~20-60 times a second)
	local target = root.CFrame
	rig.vis = rig.vis:Lerp(target, 1 - math.exp(-dt * 14))
	local moved = (Vector3.new(rig.vis.X, 0, rig.vis.Z) - Vector3.new(rig.lastPos.X, 0, rig.lastPos.Z)).Magnitude
	-- Studio check: a "PreviewSpeed" attribute animates her walking on the spot
	local preview = bandit:GetAttribute("PreviewSpeed")
	if type(preview) == "number" and RunService:IsStudio() then
		moved = preview * dt
	end
	rig.lastPos = rig.vis.Position
	rig.speed += (moved / math.max(dt, 1 / 240) - rig.speed) * math.min(1, dt * 8)
	rig.ground += (groundBelow(rig, root, bandit) - rig.ground) * math.min(1, dt * 12)

	local carrying = bandit:GetAttribute("Carrying") == true
	local fleeing = bandit:GetAttribute("Fleeing") == true
	local ended = bandit:GetAttribute("Ended")
	local frozenUntil = bandit:GetAttribute("FrozenUntil")
	local isFrozen = type(frozenUntil) == "number" and Workspace:GetServerTimeNow() < frozenUntil
	if carrying and not rig.wasCarrying then
		rig.grabUntil = now + 0.45
	end
	rig.wasCarrying = carrying

	local pose: Pose, hips: Vector3
	local coinUp, rate = 0, 16
	if ended == "caught" or ended == "scared" then
		rig.spin += dt * 16
		pose, hips = frozen(t * 1.4)
		hips += Vector3.new(0, 0.4, 0)
	elseif isFrozen then
		pose, hips = frozen(t)
	elseif now < rig.grabUntil then
		pose, hips = grab()
		rate = 22
	elseif rig.speed > 1.5 then
		if carrying or fleeing or ended == "escaped" then
			rig.phase += moved / 5.2 * 2 * math.pi
			pose, hips = run(rig.phase, carrying, t)
		else
			rig.phase += moved / 3.4 * 2 * math.pi
			pose, hips = sneak(rig.phase, t)
		end
		rate = 20
	else
		pose, hips, coinUp = idle(t)
	end
	smoothTo(rig, pose, hips, dt, rate)

	-- build the bone matrices (model space, origin between her feet)
	local M: { [string]: CFrame } = {}
	for _, b in ORDER do
		local piv = rig.pivots[b]
		local local_ = CFrame.new(piv) * rig.pose[b] * CFrame.new(-piv)
		local parent = PARENT[b]
		M[b] = if parent then M[parent] * local_ else CFrame.new(rig.hips) * local_
	end
	if coinUp > 0 then
		M.Coin = CFrame.new(0, coinUp, 0) * M.Coin
	end
	local origin = CFrame.new(rig.vis.X, rig.ground, rig.vis.Z) * rig.vis.Rotation * CFrame.Angles(0, rig.spin, 0)
	local cfs = table.create(#rig.parts)
	for i, p in rig.parts do
		cfs[i] = origin * M[rig.bones[i]] * rig.rest[i]
	end
	Workspace:BulkMoveTo(rig.parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
end

local function attach(bandit: Instance)
	if not bandit:IsA("Model") or bandit.Name ~= "BeadBandit" or bandit:GetAttribute("Look") ~= "art" then
		return
	end
	local k = kit()
	local root = bandit:WaitForChild("Root", 5)
	if not k or not root or not root:IsA("BasePart") then
		return
	end
	if current then
		current.rig.model:Destroy()
	end
	local rig = buildRig(k)
	rig.vis = root.CFrame
	rig.lastPos = root.Position
	rig.ground = root.Position.Y
	rig.model.Parent = Workspace
	current = { root = root, bandit = bandit, rig = rig }
	step(0)
	bandit.Destroying:Connect(function()
		if current and current.bandit == bandit then
			current.rig.model:Destroy()
			current = nil
		end
	end)
end

function BanditController.start()
	Workspace.ChildAdded:Connect(function(c)
		if c.Name == "BeadBandit" then
			task.defer(attach, c)
		end
	end)
	local existing = Workspace:FindFirstChild("BeadBandit")
	if existing then
		task.defer(attach, existing)
	end
	RunService.RenderStepped:Connect(function(dt)
		local ok, err = pcall(step, dt)
		if not ok then
			warn("[BanditController]", err)
		end
	end)
end

return BanditController
