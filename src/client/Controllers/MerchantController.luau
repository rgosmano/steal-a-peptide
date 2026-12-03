--!strict
-- MerchantController: brings Lunette the Trinket Merchant to life on every client, and her stall.
-- The server places an invisible "Root" collider with a Talk prompt (MerchantService); this
-- dresses it in the art kit (ReplicatedStorage.Art.Merchant, tools/blender/merchant_kit.py) via
-- KitRig and animates her in code:
--   idle     breathing, a gentle sway, glances around, blinking
--   look     her head (and a little of her body) turns to the nearest player
--   greet    a wave with happy ^^ eyes when someone walks up
--   gestures every few seconds: presents her wares, admires the gem in her hand, giggles with a
--            finger to her lips, or sways with her hands clasped
--   talk     (Talk prompt) a curtsy, then she chats with a speech bubble
-- The stall's lanterns sway and its orrery rings spin.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local Remotes = require(Shared.Util.Remotes)
local KitRig = require(script.Parent.KitRig)

local MerchantController = {}
local Sound: any
local me = Players.LocalPlayer
local C = Config.Merchant

local COLORS: { [string]: Color3 } = {
	Skin = Color3.fromRGB(255, 222, 205),
	Hair = Color3.fromRGB(252, 152, 188),
	Pink = Color3.fromRGB(236, 88, 148),
	Magenta = Color3.fromRGB(210, 58, 126),
	Blouse = Color3.fromRGB(255, 248, 242),
	Cream = Color3.fromRGB(255, 245, 234),
	Yellow = Color3.fromRGB(255, 212, 96),
	Gold = Color3.fromRGB(245, 192, 72),
	Brown = Color3.fromRGB(116, 66, 54),
	Boot = Color3.fromRGB(112, 60, 52),
	Gem = Color3.fromRGB(255, 100, 180),
	Eye = Color3.fromRGB(240, 152, 52),
	Dark = Color3.fromRGB(70, 36, 44),
	Shut = Color3.fromRGB(70, 36, 44),
	White = Color3.fromRGB(255, 255, 255),
	Blush = Color3.fromRGB(255, 160, 184),
	Mouth = Color3.fromRGB(196, 64, 88),
}
local ORDER = { "Hips", "Torso", "Head", "ArmUL", "ArmLL", "ArmUR", "ArmLR", "Gem", "LegUL", "LegLL", "LegUR", "LegLR" }
local PARENT: { [string]: string } = {
	Torso = "Hips",
	Head = "Torso",
	ArmUL = "Torso",
	ArmLL = "ArmUL",
	ArmUR = "Torso",
	ArmLR = "ArmUR",
	Gem = "ArmLR",
	LegUL = "Hips",
	LegLL = "LegUL",
	LegUR = "Hips",
	LegLR = "LegUR",
}

type Pose = KitRig.Pose

local function A(x: number, y: number?, z: number?): CFrame
	return CFrame.Angles(x, y or 0, z or 0)
end

-- ---------------------------------------------------------------- poses
-- Her left is -X in Roblox space: a left arm swings out with -Z rotation, the right with +Z.
-- +X rotation swings a hanging limb forward; a +Y head turn looks to her left.

local function base(t: number): (Pose, Vector3)
	return {
		Hips = A(0, 0.04 * math.sin(t * 0.6), 0.02 * math.sin(t * 0.8)),
		Torso = A(0.02 * math.sin(t * 1.8), 0, 0),
		Head = A(0.04, 0.12 * math.sin(t * 0.37), 0.06 * math.sin(t * 0.5)),
		ArmUL = A(0.05, 0, -0.12),
		ArmLL = A(0.15),
		ArmUR = A(0.1, 0, 0.12),
		ArmLR = A(0.35),
	}, Vector3.new(0, 0.015 * math.sin(t * 1.8), 0)
end

type Gesture = { name: string, length: number, happy: boolean?, pose: (number) -> (Pose, Vector3) }

local GESTURES: { Gesture } = {
	{
		-- like her character sheet: one hand open toward her goods, the gem held up
		name = "present",
		length = 3.2,
		pose = function(_k)
			return {
				Hips = A(0, -0.08, 0.03),
				Torso = A(0, -0.15, 0.04),
				Head = A(0.05, -0.2, 0.12),
				ArmUL = A(0.55, 0, -0.95),
				ArmLL = A(0.55),
				ArmUR = A(1.5, 0, 0.35),
				ArmLR = A(1.45, 0, -0.25),
			}, Vector3.zero
		end,
	},
	{
		-- admires the gem in her hand, turning it in the light
		name = "admire",
		length = 3.4,
		pose = function(k)
			return {
				Torso = A(-0.05, -0.1, 0),
				Head = A(0.15, -0.3, 0.08),
				ArmUL = A(0.15, 0, -0.55),
				ArmLL = A(0.45, 0, 1.35),
				ArmUR = A(1.15, 0, 0.1),
				ArmLR = A(1.85),
				Gem = A(0, k * 9, 0),
			}, Vector3.zero
		end,
	},
	{
		-- a mischievous giggle, finger to her lips
		name = "giggle",
		length = 2.4,
		happy = true,
		pose = function(k)
			local b = math.abs(math.sin(k * 16))
			return {
				Torso = A(-0.06, 0.08, 0.05 * math.sin(k * 16)),
				Head = A(-0.1, 0.15, 0.15),
				ArmUL = A(0.4, 0, 0.25),
				ArmLL = A(1.1, 0, 0.6),
				ArmUR = A(0.75, 0, -0.25),
				ArmLR = A(2.25),
			}, Vector3.new(0, 0.05 * b, 0)
		end,
	},
	{
		-- hands clasped, swaying happily
		name = "sway",
		length = 3.6,
		pose = function(k)
			local s = math.sin(k * 3)
			return {
				Hips = A(0, 0, 0.08 * s),
				Torso = A(0, 0, -0.04 * s),
				Head = A(0.05, 0, -0.14 * s),
				ArmUL = A(0.45, 0, 0.32),
				ArmLL = A(0.95, 0, 0.55),
				ArmUR = A(0.45, 0, -0.32),
				ArmLR = A(0.95, 0, -0.55),
			}, Vector3.zero
		end,
	},
}

local WAVE: Gesture = {
	name = "wave",
	length = 1.8,
	happy = true,
	pose = function(k)
		local w = math.sin(k * 11)
		return {
			Torso = A(0, 0, -0.04),
			Head = A(0, 0, 0.12),
			ArmUL = A(0.15, 0, -0.55),
			ArmLL = A(0.45, 0, 1.35),
			ArmUR = A(2.65, 0, 0.3 + 0.35 * w),
			ArmLR = A(0.35 + 0.3 * w),
		}, Vector3.zero
	end,
}

local TALK: Gesture = {
	name = "talk",
	length = 3.6,
	happy = true,
	pose = function(k)
		if k < 1.1 then
			-- curtsy: right foot back, knees dip, skirt held out
			local d = math.sin(math.min(k / 1.1, 1) * math.pi)
			return {
				Torso = A(-0.35 * d),
				Head = A(-0.25 * d),
				ArmUL = A(0.15, 0, -0.65),
				ArmLL = A(0.25),
				ArmUR = A(0.15, 0, 0.65),
				ArmLR = A(0.25),
				LegUR = A(-0.4 * d),
				LegLR = A(-0.55 * d),
				LegUL = A(0.12 * d),
				LegLL = A(-0.3 * d),
			}, Vector3.new(0, -0.3 * d, 0)
		end
		-- chatting: little bounces and hand gestures
		local b = math.abs(math.sin(k * 7))
		return {
			Torso = A(0.04 * math.sin(k * 5), 0.06 * math.sin(k * 3), 0),
			Head = A(0.05, 0.1 * math.sin(k * 2.5), 0.1),
			ArmUL = A(0.75, 0, -0.35),
			ArmLL = A(1.0 + 0.25 * math.sin(k * 7)),
			ArmUR = A(0.6, 0, 0.3),
			ArmLR = A(1.2 + 0.2 * math.sin(k * 6 + 1)),
		}, Vector3.new(0, 0.05 * b, 0)
	end,
}

-- ---------------------------------------------------------------- state
type State = {
	rig: KitRig.Rig,
	root: BasePart,
	stall: Model?,
	feet: CFrame,
	t0: number,
	gesture: Gesture?,
	gestureAt: number,
	nextGesture: number,
	nextBlink: number,
	blinkUntil: number,
	happy: boolean,
	yaw: number,
	greeted: { [Player]: number },
	bubble: BillboardGui,
	bubbleText: TextLabel,
	bubbleToken: number,
	stallParts: { { part: BasePart, rest: CFrame, pivot: Vector3, kind: string } },
}
local st: State? = nil

local function playGesture(s: State, g: Gesture)
	s.gesture = g
	s.gestureAt = os.clock()
	s.nextGesture = os.clock() + g.length + 2.5 + math.random() * 3.5
end

local function setHappy(s: State, on: boolean)
	if s.happy == on then
		return
	end
	s.happy = on
	for _, c in { "Eye", "Dark", "White" } do
		KitRig.setVisible(s.rig, c, not on)
	end
	KitRig.setVisible(s.rig, "Shut", on)
end

local function say(s: State, text: string)
	s.bubbleToken += 1
	local token = s.bubbleToken
	s.bubble.Enabled = true
	s.bubbleText.Text = text
	s.bubbleText.MaxVisibleGraphemes = 0
	local n = utf8.len(text) or #text
	task.spawn(function()
		for i = 1, n do
			if token ~= s.bubbleToken then
				return
			end
			s.bubbleText.MaxVisibleGraphemes = i
			task.wait(0.03)
		end
		task.wait(3.2)
		if token == s.bubbleToken then
			s.bubble.Enabled = false
		end
	end)
end

local function makeBubble(root: BasePart): (BillboardGui, TextLabel)
	-- name tag
	local tag = Instance.new("BillboardGui")
	tag.Name = "NameTag"
	tag.Size = UDim2.fromOffset(200, 44)
	tag.StudsOffset = Vector3.new(0, 4.4, 0)
	tag.MaxDistance = 90
	tag.LightInfluence = 0
	tag.AlwaysOnTop = true -- it sits up under the awning
	local name = Instance.new("TextLabel")
	name.Size = UDim2.fromScale(1, 0.62)
	name.BackgroundTransparency = 1
	name.Text = C.name
	name.Font = Enum.Font.FredokaOne
	name.TextScaled = true
	name.TextColor3 = Color3.fromRGB(255, 120, 180)
	name.TextStrokeColor3 = Color3.fromRGB(255, 255, 255)
	name.TextStrokeTransparency = 0
	name.Parent = tag
	local title = Instance.new("TextLabel")
	title.Size = UDim2.fromScale(1, 0.38)
	title.Position = UDim2.fromScale(0, 0.62)
	title.BackgroundTransparency = 1
	title.Text = C.title
	title.Font = Enum.Font.FredokaOne
	title.TextScaled = true
	title.TextColor3 = Color3.fromRGB(200, 150, 60)
	title.TextStrokeColor3 = Color3.fromRGB(255, 255, 255)
	title.TextStrokeTransparency = 0.2
	title.Parent = tag
	tag.Parent = root
	-- speech bubble
	local bb = Instance.new("BillboardGui")
	bb.Name = "Speech"
	bb.Size = UDim2.fromOffset(280, 86)
	bb.StudsOffset = Vector3.new(0, 6.1, 0)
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
	stroke.Color = Color3.fromRGB(255, 120, 180)
	stroke.Thickness = 3
	stroke.Parent = frame
	local tail = Instance.new("Frame")
	tail.AnchorPoint = Vector2.new(0.5, 0.5)
	tail.Position = UDim2.new(0.5, 0, 1, -14)
	tail.Size = UDim2.fromOffset(18, 18)
	tail.Rotation = 45
	tail.BackgroundColor3 = Color3.fromRGB(255, 252, 248)
	tail.ZIndex = 0
	tail.Parent = bb
	local tailStroke = stroke:Clone()
	tailStroke.Parent = tail
	local text = Instance.new("TextLabel")
	text.Size = UDim2.new(1, -24, 1, -12)
	text.Position = UDim2.fromOffset(12, 6)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.FredokaOne
	text.TextScaled = true
	text.TextWrapped = true
	text.TextColor3 = Color3.fromRGB(150, 60, 100)
	text.ZIndex = 2
	text.Parent = frame
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = 26
	limit.Parent = text
	bb.Parent = root
	return bb, text
end

-- ---------------------------------------------------------------- per frame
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

local function animateStall(s: State, t: number)
	for _, sp in s.stallParts do
		local spin: CFrame
		if sp.kind == "LanternL" or sp.kind == "LanternR" then
			local ph = if sp.kind == "LanternL" then 0 else 1.7
			spin = CFrame.Angles(0.06 * math.sin(t * 1.3 + ph), 0, 0.05 * math.sin(t * 0.9 + ph))
		elseif sp.kind == "OrreryA" then
			spin = CFrame.Angles(0, t * 0.9, 0)
		else
			spin = CFrame.Angles(0, -t * 1.4, 0)
		end
		sp.part.CFrame = CFrame.new(sp.pivot) * spin * CFrame.new(-sp.pivot) * sp.rest
	end
end

local function step(dt: number)
	local s = st
	if not s then
		return
	end
	if not s.root.Parent then
		s.rig.model:Destroy()
		st = nil
		return
	end
	local now = os.clock()
	local t = now - s.t0
	local cam = Workspace.CurrentCamera
	local far = cam and (cam.CFrame.Position - s.root.Position).Magnitude > 220
	if s.stall and not far then
		animateStall(s, t)
	end
	if far then
		return -- nobody can see her move from out here
	end

	-- greet anyone who walks up (once in a while per player); watch anyone a bit further out
	local who = nearestPlayer(s.root.Position, C.greetRange)
	local _, whoPos = nearestPlayer(s.root.Position, C.greetRange + 10)
	if who and (not s.gesture or s.gesture.name ~= "talk") and now - (s.greeted[who] or -math.huge) > 25 then
		s.greeted[who] = now
		playGesture(s, WAVE)
		if who == me then
			Sound.play("MutateSparkle", { at = s.root, step = 6, volume = 0.5 })
		end
	end
	-- gestures on a timer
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
	-- look at the nearest player: head mostly, body a little
	local targetYaw = 0
	if whoPos then
		local rel = s.feet:PointToObjectSpace(whoPos)
		targetYaw = math.clamp(math.atan2(-rel.X, -rel.Z), -1.1, 1.1)
	end
	s.yaw += (targetYaw - s.yaw) * math.min(1, dt * 4)
	pose.Head = A(0, s.yaw * 0.7, 0) * (pose.Head or CFrame.identity)
	pose.Torso = A(0, s.yaw * 0.3, 0) * (pose.Torso or CFrame.identity)

	-- eyes: happy during cheerful gestures, otherwise blink now and then
	if now > s.nextBlink then
		s.blinkUntil = now + 0.13
		s.nextBlink = now + 2.5 + math.random() * 2.8
	end
	setHappy(s, (s.gesture ~= nil and s.gesture.happy == true) or now < s.blinkUntil)

	KitRig.smooth(s.rig, pose, hips, dt, 9)
	KitRig.apply(s.rig, s.feet)
end

local function attach(keeper: Model, stall: Model?)
	local root = keeper:WaitForChild("Root", 10)
	local art = ReplicatedStorage:FindFirstChild("Art")
	local kit = art and art:FindFirstChild("Merchant")
	if not root or not root:IsA("BasePart") or not kit or not kit:IsA("Model") or not kit:FindFirstChild("Pivot_Origin") then
		return
	end
	if st then
		st.rig.model:Destroy()
	end
	local rig = KitRig.build(kit, COLORS, ORDER, PARENT, function(colour: string): Enum.Material
		return if colour == "Gem" then Enum.Material.Glass else Enum.Material.SmoothPlastic
	end)
	rig.model.Name = "LunetteLook"
	rig.model.Parent = Workspace
	local bubble, text = makeBubble(root)
	local s: State = {
		rig = rig,
		root = root,
		stall = stall,
		feet = root.CFrame * CFrame.new(0, -root.Size.Y / 2, 0),
		t0 = os.clock(),
		gesture = nil,
		gestureAt = 0,
		nextGesture = os.clock() + 2,
		nextBlink = os.clock() + 1.5,
		blinkUntil = 0,
		happy = true,
		yaw = 0,
		greeted = {},
		bubble = bubble,
		bubbleText = text,
		bubbleToken = 0,
		stallParts = {},
	}
	setHappy(s, false)
	if stall then
		for _, p in stall:GetChildren() do
			local group = p:GetAttribute("Group")
			if p:IsA("BasePart") and type(group) == "string" and group ~= "Stall" then
				local pivot = stall:GetAttribute("Pivot" .. group)
				if typeof(pivot) == "Vector3" then
					table.insert(s.stallParts, { part = p, rest = CFrame.new(pivot):ToObjectSpace(p.CFrame), pivot = pivot, kind = group })
				end
			end
		end
		-- sparkles over the treasure chest and the crystals
		for _, p in stall:GetChildren() do
			if p:IsA("BasePart") and (p.Name == "Stall_Gem" or p.Name == "Stall_Aqua") then
				local e = Instance.new("ParticleEmitter")
				e.Texture = "rbxassetid://101984527721548" -- art/fx/fx_wandglint.png
				e.Color = ColorSequence.new(Color3.fromRGB(255, 200, 240), Color3.fromRGB(255, 240, 180))
				e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, 0.5), NumberSequenceKeypoint.new(1, 0) })
				e.Lifetime = NumberRange.new(0.6, 1.1)
				e.Rate = 2.5
				e.Speed = NumberRange.new(0.2, 0.6)
				e.LightEmission = 1
				e.Rotation = NumberRange.new(0, 360)
				e.Parent = p
			end
		end
	end
	st = s
	step(0)
end

function MerchantController.init(sound: any)
	Sound = sound
end

function MerchantController.start()
	task.spawn(function()
		local folder = Workspace:WaitForChild("Merchant", 60)
		if not folder then
			return
		end
		local keeper = folder:WaitForChild("Keeper", 30)
		local stall = folder:FindFirstChild("Stall")
		if keeper and keeper:IsA("Model") then
			attach(keeper, if stall and stall:IsA("Model") then stall else nil)
		end
	end)
	Remotes.get("Fx").OnClientEvent:Connect(function(kind: string, d: any)
		local s = st
		if kind ~= "MerchantTalk" or not s or type(d) ~= "table" then
			return
		end
		local line = if d.warp then C.warpLine elseif d.carry then C.carryLine else C.lines[d.line] or C.lines[1]
		playGesture(s, TALK)
		say(s, line)
		if d.userId == me.UserId then
			Sound.play("MutateSparkle", { at = s.root, step = 4, volume = 0.6 })
			-- a little sparkle where she stands
			local att = Instance.new("Attachment")
			att.Parent = Workspace.Terrain
			att.WorldPosition = s.root.Position + Vector3.new(0, 2.5, 0)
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
	end)
	RunService.RenderStepped:Connect(function(dt)
		local ok, err = pcall(step, dt)
		if not ok then
			warn("[MerchantController]", err)
		end
	end)
end

return MerchantController
