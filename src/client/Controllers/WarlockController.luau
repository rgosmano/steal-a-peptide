--!strict
-- WarlockController: brings the Warlock to life on every client: at his stand on the plaza and as
-- referee in the Pep Battle Arena. The server places invisible "Root" colliders in models named
-- "Warlock" (ArenaService); this dresses each in the art kit (ReplicatedStorage.Art.Warlock,
-- tools/blender/warlock_kit.py) with KitRig and animates him in code:
--   idle     breathing, a slow sway, the orb spinning over his raised left palm, blinking
--   look     his head turns to the nearest player
--   greet    a sweeping bow when someone walks up
--   gestures every few seconds: lifts the orb high, taps his staff, studies the orb
--   talk     (prompt) a flourish of the staff and a speech bubble
--   referee  in the arena: raises his staff when a battle starts, cheers when it ends
-- It also spins the stand's halo and bobs its crystal, and turns the arena's floating halos.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local Remotes = require(Shared.Util.Remotes)
local KitRig = require(script.Parent.KitRig)

local WarlockController = {}
local Sound: any
local me = Players.LocalPlayer
local C = Config.Arena

local COLORS: { [string]: Color3 } = {
	Skin = Color3.fromRGB(255, 224, 208),
	Hair = Color3.fromRGB(246, 140, 184),
	Eye = Color3.fromRGB(255, 196, 70),
	Dark = Color3.fromRGB(60, 34, 44),
	Shut = Color3.fromRGB(60, 34, 44),
	White = Color3.fromRGB(255, 255, 255),
	Mouth = Color3.fromRGB(190, 80, 100),
	Gold = Color3.fromRGB(245, 192, 72),
	Gem = Color3.fromRGB(255, 104, 186),
	Pink = Color3.fromRGB(234, 108, 160),
	Rose = Color3.fromRGB(208, 76, 130),
	Blush = Color3.fromRGB(255, 188, 216),
	Cream = Color3.fromRGB(255, 247, 236),
	Yellow = Color3.fromRGB(255, 214, 108),
	Pants = Color3.fromRGB(70, 50, 70),
	Boot = Color3.fromRGB(60, 44, 58),
	Wood = Color3.fromRGB(100, 60, 56),
}
local ORDER = { "Hips", "Torso", "Head", "ArmUL", "ArmLL", "Orb", "ArmUR", "ArmLR", "Staff", "LegUL", "LegLL", "LegUR", "LegLR" }
local PARENT: { [string]: string } = {
	Torso = "Hips",
	Head = "Torso",
	ArmUL = "Torso",
	ArmLL = "ArmUL",
	Orb = "ArmLL",
	ArmUR = "Torso",
	ArmLR = "ArmUR",
	Staff = "ArmLR",
	LegUL = "Hips",
	LegLL = "LegUL",
	LegUR = "Hips",
	LegLR = "LegUR",
}
local OPEN_EYES = { "Eye", "Dark", "White" }

type Pose = KitRig.Pose

local function A(x: number, y: number?, z: number?): CFrame
	return CFrame.Angles(x, y or 0, z or 0)
end

-- ---------------------------------------------------------------- poses
-- His left is -X in Roblox space: a left arm swings out with -Z rotation, the right with +Z;
-- +X rotation swings a hanging limb forward. The staff counter-rotates to stay upright.
local function base(t: number): (Pose, Vector3)
	local sway = math.sin(t * 0.7)
	return {
		Hips = A(0, 0.05 * sway, 0.015 * math.sin(t * 0.9)),
		Torso = A(0.02 * math.sin(t * 1.6), 0, 0),
		Head = A(0.03, 0.1 * math.sin(t * 0.33), 0.04 * math.sin(t * 0.45)),
		ArmUL = A(0.75, 0, -0.32), -- left hand raised a little, palm up under the orb
		ArmLL = A(1.05),
		Orb = A(0, t * 1.4, 0),
		ArmUR = A(0.12, 0, 0.1),
		ArmLR = A(0.3),
		Staff = A(-0.42, 0, -0.1),
	}, Vector3.new(0, 0.02 * math.sin(t * 1.6), 0)
end

type Gesture = { name: string, length: number, happy: boolean?, pose: (number) -> (Pose, Vector3) }

local GESTURES: { Gesture } = {
	{
		-- lifts the orb high over his head, magic swirling
		name = "raise",
		length = 3.0,
		pose = function(k)
			local up = math.sin(math.min(k / 0.6, 1) * math.pi / 2)
			return {
				Torso = A(-0.08 * up, -0.1, 0),
				Head = A(-0.25 * up, -0.15, 0),
				ArmUL = A(0.75 + 1.9 * up, 0, -0.32 + 0.1 * up),
				ArmLL = A(1.05 - 0.75 * up),
				Orb = A(0, k * 6, 0),
			}, Vector3.zero
		end,
	},
	{
		-- taps the staff on the ground twice
		name = "tap",
		length = 2.0,
		pose = function(k)
			local b = math.max(0, math.sin(k * 6.3))
			return {
				ArmUR = A(0.35 - 0.3 * b, 0, 0.12),
				ArmLR = A(0.55 - 0.25 * b),
				Staff = A(-0.88 + 0.55 * b, 0, -0.1),
			}, Vector3.new(0, -0.03 * b, 0)
		end,
	},
	{
		-- studies the orb, tilting his head
		name = "study",
		length = 3.2,
		pose = function(k)
			return {
				Head = A(0.3, 0.35, 0.15),
				Torso = A(0.05, 0.12, 0),
				ArmUL = A(1.15, 0, -0.1),
				ArmLL = A(1.3, 0, 0.4),
				Orb = A(0, k * 3, 0),
			}, Vector3.zero
		end,
	},
}

local BOW: Gesture = {
	name = "bow",
	length = 1.9,
	happy = true,
	pose = function(k)
		local d = math.sin(math.min(k / 1.2, 1) * math.pi)
		return {
			Torso = A(0.45 * d),
			Head = A(0.25 * d),
			ArmUL = A(0.9 + 0.4 * d, 0, 0.55 * d), -- hand to his chest
			ArmLL = A(1.6 * d + 1.05 * (1 - d), 0, 0.6 * d),
		}, Vector3.new(0, -0.05 * d, 0)
	end,
}

local TALK: Gesture = {
	name = "talk",
	length = 3.6,
	pose = function(k)
		if k < 0.9 then
			-- a flourish: staff sweeps up and out
			local d = math.sin(math.min(k / 0.9, 1) * math.pi)
			return {
				Torso = A(-0.1 * d, 0.15 * d, 0),
				ArmUR = A(1.6 * d + 0.12, 0, 0.5 * d + 0.1),
				ArmLR = A(0.3 - 0.2 * d),
				Staff = A(-0.42 - 1.2 * d, 0, -0.1),
			}, Vector3.zero
		end
		return {
			Torso = A(0.03 * math.sin(k * 5), 0.06 * math.sin(k * 3), 0),
			Head = A(0.05, 0.1 * math.sin(k * 2.5), 0.06),
			ArmUL = A(0.95 + 0.2 * math.sin(k * 6), 0, -0.45),
			ArmLL = A(0.9 + 0.2 * math.sin(k * 7)),
		}, Vector3.zero
	end,
}

local CHEER: Gesture = {
	name = "cheer",
	length = 2.6,
	happy = true,
	pose = function(k)
		local w = math.sin(k * 9)
		return {
			Torso = A(-0.12, 0, 0),
			Head = A(-0.2, 0, 0),
			ArmUR = A(2.7, 0, 0.25 + 0.2 * w),
			ArmLR = A(0.15),
			Staff = A(-0.2, 0, 0),
			ArmUL = A(2.4, 0, -0.3 - 0.2 * w),
			ArmLL = A(0.3),
			Orb = A(0, k * 8, 0),
		}, Vector3.new(0, 0.12 * math.abs(math.sin(k * 6)), 0)
	end,
}

local START: Gesture = {
	name = "start",
	length = 2.2,
	pose = function(k)
		local up = math.sin(math.min(k / 0.5, 1) * math.pi / 2)
		return {
			Torso = A(-0.06 * up),
			ArmUR = A(0.12 + 2.5 * up, 0, 0.1 + 0.2 * up),
			ArmLR = A(0.3 - 0.15 * up),
			Staff = A(-0.42 + 0.2 * up, 0, -0.1),
		}, Vector3.zero
	end,
}

-- ---------------------------------------------------------------- state
type State = {
	rig: KitRig.Rig,
	root: BasePart,
	feet: CFrame,
	referee: boolean,
	t0: number,
	gesture: Gesture?,
	gestureAt: number,
	nextGesture: number,
	nextBlink: number,
	blinkUntil: number,
	shut: boolean?,
	yaw: number,
	greeted: { [Player]: number },
	bubble: BillboardGui?,
	bubbleText: TextLabel?,
	bubbleToken: number,
}
local warlocks: { State } = {}
local spinners: { { parts: { BasePart }, rest: { CFrame }, pivot: CFrame, kind: string, phase: number } } = {}

local function playGesture(s: State, g: Gesture)
	s.gesture = g
	s.gestureAt = os.clock()
	s.nextGesture = os.clock() + g.length + 3 + math.random() * 4
end

local function setShut(s: State, on: boolean)
	if s.shut == on then
		return
	end
	s.shut = on
	for _, c in OPEN_EYES do
		KitRig.setVisible(s.rig, c, not on)
	end
	KitRig.setVisible(s.rig, "Shut", on)
end

local function say(s: State, text: string)
	local bb, label = s.bubble, s.bubbleText
	if not bb or not label then
		return
	end
	s.bubbleToken += 1
	local token = s.bubbleToken
	bb.Enabled = true
	label.Text = text
	label.MaxVisibleGraphemes = 0
	local n = utf8.len(text) or #text
	task.spawn(function()
		for i = 1, n do
			if token ~= s.bubbleToken then
				return
			end
			label.MaxVisibleGraphemes = i
			task.wait(0.03)
		end
		task.wait(3.2)
		if token == s.bubbleToken then
			bb.Enabled = false
		end
	end)
end

local function makeTags(root: BasePart): (BillboardGui, TextLabel)
	local tag = Instance.new("BillboardGui")
	tag.Name = "NameTag"
	tag.Size = UDim2.fromOffset(220, 46)
	tag.StudsOffset = Vector3.new(0, 4.9, 0)
	tag.MaxDistance = 90
	tag.LightInfluence = 0
	tag.AlwaysOnTop = true
	local name = Instance.new("TextLabel")
	name.Size = UDim2.fromScale(1, 0.6)
	name.BackgroundTransparency = 1
	name.Text = C.name
	name.Font = Enum.Font.FredokaOne
	name.TextScaled = true
	name.TextColor3 = Color3.fromRGB(240, 110, 170)
	name.TextStrokeColor3 = Color3.fromRGB(255, 255, 255)
	name.TextStrokeTransparency = 0
	name.Parent = tag
	local title = Instance.new("TextLabel")
	title.Size = UDim2.fromScale(1, 0.4)
	title.Position = UDim2.fromScale(0, 0.6)
	title.BackgroundTransparency = 1
	title.Text = C.title
	title.Font = Enum.Font.FredokaOne
	title.TextScaled = true
	title.TextColor3 = Color3.fromRGB(205, 150, 60)
	title.TextStrokeColor3 = Color3.fromRGB(255, 255, 255)
	title.TextStrokeTransparency = 0.2
	title.Parent = tag
	tag.Parent = root
	local bb = Instance.new("BillboardGui")
	bb.Name = "Speech"
	bb.Size = UDim2.fromOffset(290, 88)
	bb.StudsOffset = Vector3.new(0, 6.8, 0)
	bb.MaxDistance = 70
	bb.LightInfluence = 0
	bb.AlwaysOnTop = true
	bb.Enabled = false
	local frame = Instance.new("Frame")
	frame.Size = UDim2.new(1, 0, 1, -14)
	frame.BackgroundColor3 = Color3.fromRGB(255, 252, 248)
	frame.Parent = bb
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 18)
	corner.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(245, 192, 72)
	stroke.Thickness = 3
	stroke.Parent = frame
	local text = Instance.new("TextLabel")
	text.Size = UDim2.new(1, -24, 1, -12)
	text.Position = UDim2.fromOffset(12, 6)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.FredokaOne
	text.TextScaled = true
	text.TextWrapped = true
	text.TextColor3 = Color3.fromRGB(150, 60, 110)
	text.Parent = frame
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = 26
	limit.Parent = text
	bb.Parent = root
	return bb, text
end

local function nearestPlayer(pos: Vector3, range: number): (Player?, Vector3?)
	local best, bestPos, bestD = nil, nil, range
	for _, p in Players:GetPlayers() do
		local hrp = p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if hrp then
			local d = (hrp.Position - pos).Magnitude
			if d < bestD then
				best, bestPos, bestD = p, hrp.Position, d
			end
		end
	end
	return best, bestPos
end

local function stepOne(s: State, dt: number, now: number)
	local t = now - s.t0
	local who = nearestPlayer(s.root.Position, C.greetRange)
	local _, whoPos = nearestPlayer(s.root.Position, C.greetRange + 14)
	if who and not s.referee and (not s.gesture or s.gesture.name ~= "talk") and now - (s.greeted[who] or -math.huge) > 25 then
		s.greeted[who] = now
		playGesture(s, BOW)
	end
	if s.gesture and now - s.gestureAt > s.gesture.length then
		s.gesture = nil
	end
	if not s.gesture and now > s.nextGesture then
		playGesture(s, GESTURES[math.random(1, #GESTURES)])
	end
	local pose, hips = base(t)
	if s.gesture then
		local gp, gh = s.gesture.pose(now - s.gestureAt)
		for b, cf in gp do
			pose[b] = cf
		end
		hips += gh
	end
	local targetYaw = 0
	if whoPos then
		local rel = s.feet:PointToObjectSpace(whoPos)
		targetYaw = math.clamp(math.atan2(-rel.X, -rel.Z), -1.0, 1.0)
	end
	s.yaw += (targetYaw - s.yaw) * math.min(1, dt * 4)
	pose.Head = A(0, s.yaw * 0.7, 0) * (pose.Head or CFrame.identity)
	pose.Torso = A(0, s.yaw * 0.25, 0) * (pose.Torso or CFrame.identity)
	if now > s.nextBlink then
		s.blinkUntil = now + 0.13
		s.nextBlink = now + 2.8 + math.random() * 3
	end
	setShut(s, (s.gesture ~= nil and s.gesture.happy == true) or now < s.blinkUntil)
	KitRig.smooth(s.rig, pose, hips, dt, 9)
	KitRig.apply(s.rig, s.feet)
end

local function step(dt: number)
	local now = os.clock()
	local cam = Workspace.CurrentCamera
	local camPos = if cam then cam.CFrame.Position else Vector3.zero
	for i = #warlocks, 1, -1 do
		local s = warlocks[i]
		if not s.root.Parent then
			s.rig.model:Destroy()
			table.remove(warlocks, i)
		elseif (camPos - s.root.Position).Magnitude < 260 then
			stepOne(s, dt, now)
		end
	end
	for _, sp in spinners do
		if (camPos - sp.pivot.Position).Magnitude > 600 then
			continue
		end
		local motion = if sp.kind == "Crystal"
			then CFrame.new(0, 0.25 * math.sin(now * 1.6 + sp.phase), 0) * CFrame.Angles(0, now * 0.8, 0)
			else CFrame.Angles(0, now * 0.45 + sp.phase, 0)
		local cfs = table.create(#sp.parts)
		for k, rest in sp.rest do
			cfs[k] = sp.pivot * motion * rest
		end
		Workspace:BulkMoveTo(sp.parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

local function attach(keeper: Model, referee: boolean)
	local root = keeper:WaitForChild("Root", 10)
	local art = ReplicatedStorage:FindFirstChild("Art")
	local kit = art and art:FindFirstChild("Warlock")
	if not root or not root:IsA("BasePart") or not kit or not kit:IsA("Model") or not kit:FindFirstChild("Pivot_Origin") then
		return
	end
	local rig = KitRig.build(kit, COLORS, ORDER, PARENT, function(colour: string): Enum.Material
		return if colour == "Gem" then Enum.Material.Glass else Enum.Material.SmoothPlastic
	end)
	rig.model.Name = if referee then "WarlockRefereeLook" else "WarlockLook"
	rig.model.Parent = Workspace
	for _, p in rig.model:GetChildren() do
		if p:IsA("BasePart") and (p.Name == "Orb_Gem" or p.Name == "Head_Eye") then
			p.Material = Enum.Material.Neon
		end
	end
	local bubble, text = makeTags(root)
	local s: State = {
		rig = rig,
		root = root,
		feet = root.CFrame * CFrame.new(0, -root.Size.Y / 2, 0),
		referee = referee,
		t0 = os.clock() + math.random() * 10,
		gesture = nil,
		gestureAt = 0,
		nextGesture = os.clock() + 2 + math.random() * 2,
		nextBlink = os.clock() + 1.5,
		blinkUntil = 0,
		shut = nil,
		yaw = 0,
		greeted = {},
		bubble = bubble,
		bubbleText = text,
		bubbleToken = 0,
	}
	setShut(s, false)
	-- sparkles drifting off the orb
	for _, p in rig.model:GetChildren() do
		if p:IsA("BasePart") and p.Name == "Orb_Gem" then
			local e = Instance.new("ParticleEmitter")
			e.Texture = "rbxassetid://101984527721548" -- art/fx/fx_wandglint.png
			e.Color = ColorSequence.new(Color3.fromRGB(255, 170, 225), Color3.fromRGB(255, 230, 150))
			e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, 0.4), NumberSequenceKeypoint.new(1, 0) })
			e.Lifetime = NumberRange.new(0.6, 1.2)
			e.Rate = 4
			e.Speed = NumberRange.new(0.3, 0.9)
			e.LightEmission = 1
			e.Rotation = NumberRange.new(0, 360)
			e.Parent = p
		end
	end
	table.insert(warlocks, s)
	stepOne(s, 0, os.clock())
end

local function collectSpinners(stand: Model?, arena: Instance?)
	if stand then
		for _, kind in { "Halo", "Crystal" } do
			local pivot = stand:GetAttribute("Pivot" .. kind)
			if typeof(pivot) == "Vector3" then
				local parts, rest = {}, {}
				local pv = CFrame.new(pivot)
				for _, p in stand:GetChildren() do
					if p:IsA("BasePart") and p:GetAttribute("Group") == kind then
						table.insert(parts, p)
						table.insert(rest, pv:ToObjectSpace(p.CFrame))
					end
				end
				if #parts > 0 then
					table.insert(spinners, { parts = parts, rest = rest, pivot = pv, kind = kind, phase = 0 })
				end
			end
		end
	end
	if arena then
		for _, m in arena:GetChildren() do
			if m:IsA("Model") and m:GetAttribute("Tag") == "Spin" then
				local cf = m:GetBoundingBox()
				local pv = CFrame.new(cf.Position)
				local parts, rest = {}, {}
				for _, p in m:GetChildren() do
					if p:IsA("BasePart") then
						table.insert(parts, p)
						table.insert(rest, pv:ToObjectSpace(p.CFrame))
					end
				end
				table.insert(spinners, { parts = parts, rest = rest, pivot = pv, kind = "Halo", phase = math.random() * 6 })
			end
		end
	end
end

local function sparkle(at: Vector3)
	local att = Instance.new("Attachment")
	att.Parent = Workspace.Terrain
	att.WorldPosition = at
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxassetid://94605489513462" -- art/fx/fx_wandstar.png
	e.Color = ColorSequence.new(Color3.fromRGB(255, 150, 210), Color3.fromRGB(255, 220, 120))
	e.Size = NumberSequence.new(0.6, 0)
	e.Lifetime = NumberRange.new(0.5, 0.9)
	e.Speed = NumberRange.new(4, 8)
	e.SpreadAngle = Vector2.new(180, 180)
	e.LightEmission = 0.8
	e.Rate = 0
	e.Parent = att
	e:Emit(14)
	task.delay(1.2, function()
		att:Destroy()
	end)
end

function WarlockController.init(sound: any)
	Sound = sound
end

function WarlockController.start()
	task.spawn(function()
		local folder = Workspace:WaitForChild("WarlockStand", 60)
		local keeper = folder and folder:WaitForChild("Warlock", 30)
		local stand = folder and folder:FindFirstChild("Stand")
		if keeper and keeper:IsA("Model") then
			attach(keeper, false)
		end
		local arena = Workspace:WaitForChild("Arena", 30)
		local ref = arena and arena:WaitForChild("Warlock", 30)
		if ref and ref:IsA("Model") then
			attach(ref, true)
		end
		collectSpinners(if stand and stand:IsA("Model") then stand else nil, arena)
	end)
	Remotes.get("Fx").OnClientEvent:Connect(function(kind: string, d: any)
		local s = warlocks[1]
		if kind ~= "WarlockTalk" or type(d) ~= "table" then
			return
		end
		for _, w in warlocks do
			if not w.referee then
				s = w
			end
		end
		if not s then
			return
		end
		playGesture(s, TALK)
		say(s, if d.warp then C.warpLine elseif d.carry then C.carryLine else C.lines[math.random(1, #C.lines)])
		if d.userId == me.UserId then
			Sound.play("MutateSparkle", { at = s.root, step = 3, volume = 0.6 })
			sparkle(s.root.Position + Vector3.new(0, 3, 0))
		end
	end)
	-- the referee reacts to the battles
	Remotes.get("Battle").OnClientEvent:Connect(function(phase: string, d: any)
		for _, w in warlocks do
			if w.referee then
				if phase == "start" then
					playGesture(w, START)
					say(w, "Challengers, take your places!")
				elseif phase == "fight" then
					say(w, "FIGHT! ✨")
				elseif phase == "end" and type(d) == "table" then
					playGesture(w, CHEER)
					say(w, if d.winner == 0 then "A perfect draw!" else "What a battle! ✨")
				end
			end
		end
	end)
	RunService.RenderStepped:Connect(function(dt)
		local ok, err = pcall(step, dt)
		if not ok then
			warn("[WarlockController]", err)
		end
	end)
end

return WarlockController
