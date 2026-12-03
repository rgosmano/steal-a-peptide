--!strict
-- MarketController: Lirien the Traveling Merchant, her caravan rides, and the Starlight Trading Hub.
--   Lirien   two of her (the plaza and the hub's caravan bay), dressed from ReplicatedStorage.Art.Trader
--            (tools/blender/lirien_kit.py) with KitRig: her star staff planted at her side, a welcoming
--            open hand, a cheerful wave, a twirl of her staff, a curtsy, pointing the way.
--   Caravans the parked ones (built by the server) have idle ponies: nodding heads, swishing tails, a
--            stamp of a hoof now and then.
--   The ride a cutscene: the caravan rolls in along its road (wheels turning, ponies trotting, Lirien at
--            the reins), the camera riding alongside; you hop off at the end. Tap to skip.
--   Stalls   claim a free stall; your stall menu lists your Peps (trade-locked ones are greyed out) with a
--            price box each, and what's on sale with "Take back". Someone else's stall shows its Peps,
--            prices and a Buy button (tap twice to confirm), or hold F at the cushion to buy.
--            Floating price tags over every Pep on sale; coins burst out when one sells.
local ContextActionService = game:GetService("ContextActionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local Format = require(Shared.Util.Format)
local PepBuilder = require(Shared.Util.PepBuilder)
local Remotes = require(Shared.Util.Remotes)
local State = require(script.Parent.Parent.State)
local KitRig = require(script.Parent.KitRig)
local UIKit = require(script.Parent.UIKit)

local MarketController = {}
local Sound: any
local Feel: any
local UI: any
local me = Players.LocalPlayer
local C = Config.Market
local new = UIKit.new
local origin = CFrame.new(C.origin)

type Pose = KitRig.Pose

local function A(x: number, y: number?, z: number?): CFrame
	return CFrame.Angles(x, y or 0, z or 0)
end

local function tween(inst: Instance, t: number, props: { [string]: any }, style: Enum.EasingStyle?): Tween
	local tw = TweenService:Create(inst, TweenInfo.new(t, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

local function ease(k: number, len: number, inT: number, outT: number): number
	local up = math.sin(math.min(k / inT, 1) * math.pi / 2)
	local down = 1 - math.clamp((k - (len - outT)) / outT, 0, 1)
	return up * down
end

-- ================================================================ Lirien
local COLORS: { [string]: Color3 } = {
	Skin = Color3.fromRGB(255, 224, 208),
	Hair = Color3.fromRGB(196, 140, 98),
	Eye = Color3.fromRGB(236, 176, 70),
	Dark = Color3.fromRGB(70, 40, 46),
	Shut = Color3.fromRGB(70, 40, 46),
	White = Color3.fromRGB(255, 255, 255),
	Mouth = Color3.fromRGB(190, 80, 100),
	Teeth = Color3.fromRGB(255, 255, 255),
	Tongue = Color3.fromRGB(240, 120, 140),
	Blush = Color3.fromRGB(255, 170, 185),
	Gold = Color3.fromRGB(240, 192, 82),
	Gem = Color3.fromRGB(255, 120, 200),
	Hat = Color3.fromRGB(255, 240, 214),
	Yellow = Color3.fromRGB(255, 214, 104),
	Ribbon = Color3.fromRGB(240, 120, 170),
	Flower = Color3.fromRGB(255, 140, 180),
	Leaf = Color3.fromRGB(126, 186, 110),
	Cream = Color3.fromRGB(255, 246, 232),
	Pink = Color3.fromRGB(238, 118, 168),
	Rose = Color3.fromRGB(226, 92, 150),
	Leather = Color3.fromRGB(126, 80, 60),
	Brown = Color3.fromRGB(160, 104, 76),
	Wood = Color3.fromRGB(178, 122, 86),
}
local ORDER = { "Hips", "Torso", "Head", "ArmUL", "ArmLL", "Staff", "ArmUR", "ArmLR", "LegUL", "LegLL", "LegUR", "LegLR" }
local PARENT: { [string]: string } = {
	Torso = "Hips",
	Head = "Torso",
	ArmUL = "Torso",
	ArmLL = "ArmUL",
	Staff = "ArmLL",
	ArmUR = "Torso",
	ArmLR = "ArmUR",
	LegUL = "Hips",
	LegLL = "LegUL",
	LegUR = "Hips",
	LegLR = "LegUR",
}
local OPEN_EYES = { "Eye", "Dark", "White" }

-- Her right is +X in Roblox space (a +Z turn lifts the right arm out, -Z the left); +X swings a hanging
-- limb forward. Her left hand holds the staff a little out from her side (clear of her hat brim) and
-- the Staff bone undoes the arm's turn so it stands upright; her right hand is open in welcome.
local LEFT = { ArmUL = A(0.12, 0, -0.32), ArmLL = A(0.45, 0, 0) }
local function staffFor(ul: CFrame, ll: CFrame, lean: CFrame?): CFrame
	return (ul * ll):Inverse() * (lean or A(-0.04, 0, -0.06))
end

local function base(t: number): (Pose, Vector3)
	local sway = math.sin(t * 0.8)
	return {
		Hips = A(0, 0.06 * sway, 0.02 * math.sin(t * 0.9)),
		Torso = A(0.02 * math.sin(t * 1.7), 0, 0),
		Head = A(0.02, 0.12 * math.sin(t * 0.35), 0.06 * math.sin(t * 0.5)),
		ArmUL = LEFT.ArmUL,
		ArmLL = LEFT.ArmLL,
		Staff = staffFor(LEFT.ArmUL, LEFT.ArmLL),
		ArmUR = A(0.35, 0, 0.45 + 0.03 * math.sin(t * 1.7)),
		ArmLR = A(0.7, 0, 0),
		LegUL = A(0, 0, -0.03),
		LegUR = A(0, 0, 0.04),
	}, Vector3.new(0, 0.02 * math.sin(t * 1.7), 0)
end

type Gesture = { name: string, length: number, happy: boolean?, pose: (number) -> (Pose, Vector3) }

local WAVE: Gesture = {
	name = "wave",
	length = 2.0,
	happy = true,
	pose = function(k)
		local w = math.sin(k * 11)
		return {
			Torso = A(-0.05, 0.12, 0),
			Head = A(-0.05, 0.1, 0.12),
			ArmUR = A(0.3, 0, 2.5),
			ArmLR = A(0.3 + 0.35 * w, 0, 0),
		}, Vector3.new(0, 0.05 * math.abs(math.sin(k * 5)), 0)
	end,
}

local TALK: Gesture = {
	name = "talk",
	length = 3.2,
	pose = function(k)
		return {
			Torso = A(0.03 * math.sin(k * 5), 0.08 * math.sin(k * 3), 0),
			Head = A(0.04, 0.12 * math.sin(k * 2.5), 0.08),
			ArmUR = A(0.8 + 0.25 * math.sin(k * 6), 0, 0.5),
			ArmLR = A(1.0 + 0.25 * math.sin(k * 7)),
		}, Vector3.zero
	end,
}

local GESTURES: { Gesture } = {
	{
		-- raises her staff high: the crystal flashes
		name = "raise",
		length = 2.4,
		happy = true,
		pose = function(k)
			local u = ease(k, 2.4, 0.45, 0.6)
			local ul = LEFT.ArmUL:Lerp(A(2.5, 0, -0.35), u)
			local ll = LEFT.ArmLL:Lerp(A(0.15), u)
			return {
				Torso = A(-0.08 * u, 0, 0),
				Head = A(-0.25 * u, 0, -0.1 * u),
				ArmUL = ul,
				ArmLL = ll,
				Staff = staffFor(ul, ll, A(-0.04, 0, -0.06 - 0.15 * u)),
			}, Vector3.new(0, 0.05 * u, 0)
		end,
	},
	{
		-- a little curtsy
		name = "curtsy",
		length = 2.2,
		happy = true,
		pose = function(k)
			local u = ease(k, 2.2, 0.6, 0.7)
			return {
				Torso = A(0.3 * u, 0, 0),
				Head = A(0.25 * u, 0, 0),
				ArmUR = A(0.3, 0, 0.6 + 0.2 * u),
				ArmLR = A(0.2),
				LegUL = A(-0.1 * u, 0, -0.03),
				LegLL = A(0.3 * u),
				LegUR = A(0.45 * u, 0, 0.05),
				LegLR = A(0.2 * u),
			}, Vector3.new(0, -0.25 * u, 0)
		end,
	},
	{
		-- shades her eyes and looks out along the road
		name = "look",
		length = 3.0,
		pose = function(k)
			local u = ease(k, 3.0, 0.5, 0.6)
			return {
				Torso = A(-0.04 * u, 0.35 * u, 0),
				Head = A(-0.12 * u, 0.45 * u - 0.15 * u * math.sin(k * 1.5), 0),
				ArmUR = A(0.3 + 1.9 * u, 0, 0.15 + 0.45 * u),
				ArmLR = A(0.25 + 1.9 * u),
			}, Vector3.zero
		end,
	},
	{
		-- checks the trade ledger she keeps in her head (a tap of the chin, a nod)
		name = "think",
		length = 2.6,
		pose = function(k)
			local u = ease(k, 2.6, 0.4, 0.5)
			return {
				Head = A(-0.1 * u + 0.1 * u * math.sin(k * 5) * (if k > 1.6 then 1 else 0), 0.25 * u, 0.12 * u),
				ArmUR = A(0.6 + 1.2 * u, 0, 0.2),
				ArmLR = A(0.7 + 1.5 * u),
			}, Vector3.zero
		end,
	},
}

-- points the way: "All aboard!"
local POINT: Gesture = {
	name = "point",
	length = 2.4,
	happy = true,
	pose = function(k)
		local u = ease(k, 2.4, 0.3, 0.4)
		return {
			Torso = A(-0.06, 0.2 * u, 0),
			Head = A(-0.1 * u, 0.3 * u, 0),
			ArmUR = A(1.45 * u, 0.3 * u, 0.9 * u),
			ArmLR = A(0.1),
		}, Vector3.new(0, 0.04 * math.abs(math.sin(k * 6)) * u, 0)
	end,
}

local CHEER: Gesture = {
	name = "cheer",
	length = 2.2,
	happy = true,
	pose = function(k)
		local w = math.sin(k * 9)
		local ul = A(2.4, 0, -0.35 - 0.15 * w)
		local ll = A(0.3)
		return {
			Torso = A(-0.12, 0, 0),
			Head = A(-0.2, 0, 0),
			ArmUL = ul,
			ArmLL = ll,
			Staff = staffFor(ul, ll),
			ArmUR = A(2.5, 0, 0.3 + 0.2 * w),
			ArmLR = A(0.3),
		}, Vector3.new(0, 0.15 * math.abs(math.sin(k * 6)), 0)
	end,
}

-- sitting on the driver's bench with the reins
local function driving(t: number): (Pose, Vector3)
	local bob = math.sin(t * 9)
	return {
		Torso = A(0.08 + 0.03 * bob, 0, 0),
		Head = A(0.02, 0.15 * math.sin(t * 0.7), 0.05 * math.sin(t)),
		ArmUL = A(0.9, 0, -0.15),
		ArmLL = A(0.9 + 0.08 * bob),
		Staff = staffFor(A(0.9, 0, -0.15), A(0.9), A(-0.6, 0, -0.1)),
		ArmUR = A(0.9, 0, 0.15),
		ArmLR = A(0.9 + 0.08 * bob),
		LegUL = A(1.5, 0, -0.04),
		LegLL = A(-1.45),
		LegUR = A(1.5, 0, 0.04),
		LegLR = A(-1.45),
	}, Vector3.new(0, 0.04 * math.abs(bob), 0)
end

type Keeper = {
	rig: KitRig.Rig,
	root: BasePart?,
	feet: CFrame,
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
	crystal: BasePart?,
}
local keepers: { [string]: Keeper } = {} -- "plaza" / "hub"

local function playGesture(s: Keeper, g: Gesture)
	s.gesture = g
	s.gestureAt = os.clock()
	s.nextGesture = os.clock() + g.length + 3 + math.random() * 4
end

local function setShut(s: Keeper, on: boolean)
	if s.shut == on then
		return
	end
	s.shut = on
	for _, c in OPEN_EYES do
		KitRig.setVisible(s.rig, c, not on)
	end
	KitRig.setVisible(s.rig, "Shut", on)
end

local function say(s: Keeper, text: string)
	local bubble, label = s.bubble, s.bubbleText
	if not bubble or not label then
		return
	end
	s.bubbleToken += 1
	local token = s.bubbleToken
	bubble.Enabled = true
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
			bubble.Enabled = false
		end
	end)
end

local function tags(root: BasePart): (BillboardGui, TextLabel)
	local tag = new("BillboardGui", {
		Name = "NameTag",
		Size = UDim2.fromOffset(260, 46),
		StudsOffset = Vector3.new(0, 4.7, 0),
		MaxDistance = 90,
		LightInfluence = 0,
		AlwaysOnTop = true,
	}, root)
	UIKit.label(tag, { Size = UDim2.fromScale(1, 0.6), Text = C.name, TextColor3 = Color3.fromRGB(240, 110, 170), TextStrokeColor3 = Color3.new(1, 1, 1), TextStrokeTransparency = 0 })
	UIKit.label(tag, { Size = UDim2.fromScale(1, 0.4), Position = UDim2.fromScale(0, 0.6), Text = `✨ {C.title}`, TextColor3 = Color3.fromRGB(205, 150, 60), TextStrokeColor3 = Color3.new(1, 1, 1), TextStrokeTransparency = 0.2 })
	local bb = new("BillboardGui", {
		Name = "Speech",
		Size = UDim2.fromOffset(300, 88),
		StudsOffset = Vector3.new(0, 6.8, 0),
		MaxDistance = 70,
		LightInfluence = 0,
		AlwaysOnTop = true,
		Enabled = false,
	}, root)
	local frame = new("Frame", { Size = UDim2.new(1, 0, 1, -14), BackgroundColor3 = Color3.fromRGB(255, 252, 248) }, bb)
	UIKit.corner(frame, 18)
	UIKit.stroke(frame, Color3.fromRGB(240, 122, 172), 3)
	local text = UIKit.label(frame, { Size = UDim2.new(1, -24, 1, -12), Position = UDim2.fromOffset(12, 6), TextWrapped = true, TextColor3 = Color3.fromRGB(150, 60, 110) })
	new("UITextSizeConstraint", { MaxTextSize = 26 }, text)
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

local function buildLirien(name: string): KitRig.Rig?
	local art = ReplicatedStorage:FindFirstChild("Art")
	local kit = art and art:FindFirstChild("Trader")
	if not kit or not kit:IsA("Model") or not kit:FindFirstChild("Pivot_Origin") then
		return nil
	end
	local rig = KitRig.build(kit, COLORS, ORDER, PARENT, function(colour: string): Enum.Material
		return if colour == "Gem" then Enum.Material.Glass else Enum.Material.SmoothPlastic
	end)
	rig.model.Name = name
	for _, p in rig.model:GetChildren() do
		if p:IsA("BasePart") and p.Name == "Head_Eye" then
			p.Material = Enum.Material.Neon
		elseif p:IsA("BasePart") and p.Name == "Staff_Gem" then
			p.Material = Enum.Material.Neon
			new("PointLight", { Color = Color3.fromRGB(255, 150, 215), Brightness = 1.2, Range = 7 }, p)
		end
	end
	rig.model.Parent = Workspace
	return rig
end

local function stepKeeper(s: Keeper, dt: number, now: number)
	local root = s.root
	if not root then
		return
	end
	local t = now - s.t0
	local who = nearestPlayer(root.Position, C.greetRange)
	local _, whoPos = nearestPlayer(root.Position, C.greetRange + 14)
	if who and not s.gesture and now - (s.greeted[who] or -math.huge) > 25 then
		s.greeted[who] = now
		playGesture(s, WAVE)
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
	if whoPos and (not s.gesture or s.gesture.name ~= "look") then
		local rel = s.feet:PointToObjectSpace(whoPos)
		targetYaw = math.clamp(math.atan2(-rel.X, -rel.Z), -1.0, 1.0)
	end
	s.yaw += (targetYaw - s.yaw) * math.min(1, dt * 4)
	pose.Head = A(0, s.yaw * 0.7, 0) * (pose.Head or CFrame.identity)
	pose.Torso = A(0, s.yaw * 0.25, 0) * (pose.Torso or CFrame.identity)
	if now > s.nextBlink then
		s.blinkUntil = now + 0.13
		s.nextBlink = now + 2.6 + math.random() * 3
	end
	setShut(s, (s.gesture ~= nil and s.gesture.happy == true) or now < s.blinkUntil)
	KitRig.smooth(s.rig, pose, hips, dt, 9)
	KitRig.apply(s.rig, s.feet)
end

local function attachKeeper(where: string, keeper: Model)
	local root = keeper:WaitForChild("Root", 10)
	if not root or not root:IsA("BasePart") then
		return
	end
	local rig = buildLirien("LirienLook")
	if not rig then
		return
	end
	local bubble, text = tags(root)
	local s: Keeper = {
		rig = rig,
		root = root,
		feet = root.CFrame * CFrame.new(0, -root.Size.Y / 2, 0),
		t0 = os.clock() + math.random() * 5,
		gesture = nil,
		gestureAt = 0,
		nextGesture = os.clock() + 2,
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
	keepers[where] = s
	stepKeeper(s, 0, os.clock())
end

-- ================================================================ caravans (parked and riding)
type Mover = { parts: { BasePart }, rest: { CFrame }, pivot: CFrame } -- rest relative to the pivot (caravan frame)
type Wagon = {
	model: Model,
	cf: CFrame, -- the caravan's own frame (origin on the ground, front = LookVector)
	groups: { [string]: Mover },
	statics: { BasePart },
	staticRest: { CFrame },
	phase: number,
}
local parked: { Wagon } = {}

local CARAVAN_COLORS: { [string]: Color3 } = {
	Cream = Color3.fromRGB(255, 244, 230),
	Pink = Color3.fromRGB(238, 118, 168),
	Rose = Color3.fromRGB(226, 92, 150),
	Yellow = Color3.fromRGB(255, 214, 104),
	Gold = Color3.fromRGB(240, 192, 82),
	Gem = Color3.fromRGB(255, 132, 210),
	Glow = Color3.fromRGB(255, 224, 150),
	Glass = Color3.fromRGB(200, 236, 255),
	Wood = Color3.fromRGB(178, 122, 86),
	Dark = Color3.fromRGB(90, 60, 50),
	Brown = Color3.fromRGB(160, 104, 76),
	Leather = Color3.fromRGB(126, 80, 60),
	Plush = Color3.fromRGB(255, 200, 222),
	Coat = Color3.fromRGB(255, 248, 240),
	Mane = Color3.fromRGB(255, 226, 170),
	Muzzle = Color3.fromRGB(255, 222, 216),
	Blush = Color3.fromRGB(255, 176, 196),
	White = Color3.fromRGB(255, 255, 255),
	Flower = Color3.fromRGB(255, 140, 182),
	Leaf = Color3.fromRGB(126, 186, 110),
}

local ANIMATED = { "WheelFL", "WheelFR", "WheelBL", "WheelBR", "HeadA", "HeadB", "TailA", "TailB" }
for _, t in { "A", "B" } do
	for i = 1, 4 do
		table.insert(ANIMATED, `Leg{t}{i}`)
	end
end

-- Gathers a caravan model's moving groups (by their Group attribute) around their pivots.
local function wagonFrom(model: Model, cf: CFrame): Wagon
	local w: Wagon = { model = model, cf = cf, groups = {}, statics = {}, staticRest = {}, phase = math.random() * 10 }
	for _, name in ANIMATED do
		local pv = model:GetAttribute("Pivot" .. name)
		if typeof(pv) == "Vector3" then
			-- the pivot in the caravan's own frame, axes aligned with the caravan (wheels turn about its axle)
			w.groups[name] = { parts = {}, rest = {}, pivot = CFrame.new(cf:PointToObjectSpace(pv)) }
		end
	end
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") and p.Name ~= "Collider" then
			local g = p:GetAttribute("Group")
			local m = type(g) == "string" and w.groups[g]
			if m then
				table.insert(m.parts, p)
				table.insert(m.rest, (cf * m.pivot):ToObjectSpace(p.CFrame))
			else
				table.insert(w.statics, p)
				table.insert(w.staticRest, cf:ToObjectSpace(p.CFrame))
			end
		end
	end
	return w
end

-- Poses a wagon: `at` is where it is now; `roll` = distance travelled (wheels), `trot` = 0..1 gait.
local function poseWagon(w: Wagon, at: CFrame, now: number, roll: number, trot: number, moveStatics: boolean)
	local parts, cfs = {}, {}
	if moveStatics then
		for i, p in w.statics do
			table.insert(parts, p)
			table.insert(cfs, at * w.staticRest[i])
		end
	end
	local t = now + w.phase
	for name, m in w.groups do
		local motion: CFrame
		local first = string.sub(name, 1, 3)
		if first == "Whe" then
			local r = if string.sub(name, 6, 6) == "F" then 1.2 else 1.5
			motion = CFrame.Angles(-roll / r, 0, 0)
		elseif first == "Hea" then
			local nod = if trot > 0 then 0.18 * math.sin(t * 9) * trot else 0.08 * math.sin(t * 1.3) + (if math.sin(t * 0.37) > 0.93 then 0.25 else 0)
			motion = CFrame.Angles(nod, 0, 0)
		elseif first == "Tai" then
			motion = CFrame.Angles(0.1 * math.sin(t * 1.1), 0.35 * math.sin(t * (if trot > 0 then 5 else 1.7)), 0)
		else -- legs: a two-beat trot (diagonal pairs move together); idle: an occasional stamp
			local idx = tonumber(string.sub(name, 5, 5)) or 1
			local pair = if idx == 1 or idx == 4 then 0 else math.pi
			local swing = if trot > 0 then 0.55 * math.sin(t * 9 + pair) * trot else (if idx == 1 and math.sin(t * 0.5) > 0.96 then 0.4 * math.sin(t * 20) else 0)
			motion = CFrame.Angles(swing, 0, 0)
		end
		local piv = at * m.pivot
		for i, p in m.parts do
			table.insert(parts, p)
			table.insert(cfs, piv * motion * m.rest[i])
		end
	end
	if #parts > 0 then
		Workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

local function watchParked(folder: Instance)
	local function add(m: Instance)
		if m:IsA("Model") and m:GetAttribute("Caravan") then
			task.wait(0.5) -- let its parts replicate
			local pv = m:GetAttribute("PivotOrigin")
			if typeof(pv) ~= "Vector3" then
				return
			end
			-- the wagon's frame: from its origin toward its front marker
			local front = m:GetAttribute("PivotFront")
			local look = if typeof(front) == "Vector3" then (front - pv) * Vector3.new(1, 0, 1) else Vector3.new(0, 0, -1)
			local cf = CFrame.lookAt(pv, pv + look.Unit)
			table.insert(parked, wagonFrom(m, cf))
		end
	end
	for _, m in folder:GetChildren() do
		task.spawn(add, m)
	end
	folder.ChildAdded:Connect(function(m)
		task.spawn(add, m)
	end)
end

local fxFolder: Folder

local function buildRidingWagon(): Wagon?
	local art = ReplicatedStorage:FindFirstChild("Art")
	local kit = art and art:FindFirstChild("Caravan")
	local o = kit and kit:FindFirstChild("Pivot_Origin") :: BasePart?
	local fr = kit and kit:FindFirstChild("Pivot_Front") :: BasePart?
	if not kit or not o or not fr then
		return nil
	end
	local look = (fr.Position - o.Position) * Vector3.new(1, 0, 1)
	local kitCf = CFrame.lookAt(o.Position, o.Position + look.Unit)
	local model = Instance.new("Model")
	model.Name = "RidingCaravan"
	for _, t in kit:GetChildren() do
		if not t:IsA("BasePart") then
			continue
		end
		local group, colour = string.match(t.Name, "^(%w+)_(%w+)$")
		if not group or not colour then
			continue
		end
		if group == "Pivot" then
			model:SetAttribute("Pivot" .. colour, t.Position)
			continue
		end
		local p = t:Clone()
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Color = CARAVAN_COLORS[colour] or p.Color
		p.Material = if colour == "Glow" then Enum.Material.Neon elseif colour == "Gem" or colour == "Glass" then Enum.Material.Glass else Enum.Material.SmoothPlastic
		p.Transparency = if colour == "Glass" then 0.45 elseif colour == "Gem" then 0.05 else 0
		p.Reflectance = if colour == "Gold" then 0.15 else 0
		p:SetAttribute("Group", group)
		p.Parent = model
	end
	model.Parent = fxFolder
	return wagonFrom(model, kitCf)
end

-- ================================================================ the ride (cutscene)
local veil: Frame
local skipHint: TextLabel
local riding = false
local skipRide = false

local function setControls(on: boolean)
	pcall(function()
		local pm = require(me:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule") :: ModuleScript) :: any
		local controls = pm:GetControls()
		if on then
			controls:Enable()
		else
			controls:Disable()
		end
	end)
end

local function hideCharacter(on: boolean)
	local char = me.Character
	if not char then
		return
	end
	for _, p in char:GetDescendants() do
		if p:IsA("BasePart") or p:IsA("Decal") then
			(p :: any).LocalTransparencyModifier = if on then 1 else 0
		end
	end
end

-- Catmull-Rom through `pts` (with the ends repeated), sampled by distance
local function buildPath(pts: { Vector3 }): ({ Vector3 }, number)
	local dense = {}
	local n = #pts
	for i = 1, n - 1 do
		local p0, p1, p2, p3 = pts[math.max(1, i - 1)], pts[i], pts[i + 1], pts[math.min(n, i + 2)]
		for s = 0, 11 do
			local t = s / 12
			local t2, t3 = t * t, t * t * t
			table.insert(dense, 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3))
		end
	end
	table.insert(dense, pts[n])
	local len = 0
	for i = 2, #dense do
		len += (dense[i] - dense[i - 1]).Magnitude
	end
	return dense, len
end

local function sampleAt(dense: { Vector3 }, d: number): (Vector3, Vector3)
	local acc = 0
	for i = 2, #dense do
		local seg = (dense[i] - dense[i - 1]).Magnitude
		if acc + seg >= d then
			local k = if seg > 0 then (d - acc) / seg else 0
			return dense[i - 1]:Lerp(dense[i], k), (dense[i] - dense[i - 1]).Unit
		end
		acc += seg
	end
	local last = dense[#dense]
	return last, (last - dense[#dense - 1]).Unit
end

local function ride(to: string)
	if riding then
		return
	end
	riding = true
	skipRide = false
	setControls(false)
	veil.Visible = true
	veil.BackgroundTransparency = 1
	tween(veil, 0.35, { BackgroundTransparency = 0 })
	Sound.play("MutateSparkle", { step = 7, jitter = 0 })
	task.wait(0.5)
	-- the road: into the hub along the causeway and through the gate, or onto the plaza
	local pts: { Vector3 } = {}
	local hub = Workspace:FindFirstChild("TradingHub")
	local endCf: CFrame? = nil
	local parkedModel: Model? = nil
	if to == "hub" and hub then
		for i = 1, 5 do
			local p = hub:GetAttribute("PivotPath" .. i)
			if typeof(p) == "Vector3" then
				table.insert(pts, p)
			end
		end
		local stop, face = hub:GetAttribute("PivotCaravanStop"), hub:GetAttribute("PivotCaravanFace")
		if typeof(stop) == "Vector3" and typeof(face) == "Vector3" then
			table.insert(pts, stop)
			endCf = CFrame.lookAt(stop, Vector3.new(face.X, stop.Y, face.Z))
		end
		parkedModel = hub:FindFirstChild("Caravan") :: Model?
	else
		local plaza = Workspace:FindFirstChild("LirienCaravan")
		local ccf = plaza and plaza:GetAttribute("CaravanCf")
		if typeof(ccf) == "CFrame" then
			endCf = ccf
			table.insert(pts, ccf.Position - ccf.LookVector * 48)
			table.insert(pts, ccf.Position - ccf.LookVector * 20)
			table.insert(pts, ccf.Position)
			parkedModel = plaza and plaza:FindFirstChild("Caravan") :: Model?
		end
	end
	local wagon = if #pts >= 2 and endCf then buildRidingWagon() else nil
	local driver = if wagon then buildLirien("LirienDriver") else nil
	local cam = Workspace.CurrentCamera
	local oldType = cam.CameraType
	local hidden: { [BasePart]: number } = {}
	if wagon and endCf then
		if parkedModel then
			for _, p in parkedModel:GetDescendants() do
				if p:IsA("BasePart") then
					hidden[p] = p.LocalTransparencyModifier
					p.LocalTransparencyModifier = 1
				end
			end
		end
		hideCharacter(true)
		cam.CameraType = Enum.CameraType.Scriptable
		skipHint.Visible = true
		local dense, len = buildPath(pts)
		local speed = if to == "hub" then 20 else 16
		local total = len / speed
		local t0 = os.clock()
		local driverRest = wagon.model:GetAttribute("PivotDriver")
		local driverLocal = if typeof(driverRest) == "Vector3" then wagon.cf:PointToObjectSpace(driverRest) else Vector3.new(0, 2.5, -1.9)
		local camCf = nil
		local clop = 0
		tween(veil, 0.5, { BackgroundTransparency = 1 })
		while not skipRide do
			local el = os.clock() - t0
			local k = math.clamp(el / total, 0, 1)
			-- ease in and out of the drive
			local e = k * k * (3 - 2 * k)
			local d = e * len
			local pos, dir = sampleAt(dense, d)
			if k >= 1 then
				dir = endCf.LookVector
			end
			local at = CFrame.lookAt(pos, pos + Vector3.new(dir.X, 0, dir.Z))
			local trot = math.clamp(math.min(k, 1 - k) * 6, 0, 1)
			poseWagon(wagon, at, os.clock(), d, trot, true)
			if driver then
				local seat = at * driverLocal
				KitRig.smooth(driver, (driving(os.clock())), Vector3.zero, 1 / 60, 30)
				KitRig.apply(driver, CFrame.new(seat - Vector3.new(0, 3.3, 0)) * at.Rotation * CFrame.new(0, 0, 0.35))
			end
			-- the camera rides alongside, a little behind and above, looking ahead of the caravan
			local want = at * CFrame.new(-15, 8, 13)
			local look = (at * CFrame.new(0, 3, -6)).Position
			local goal = CFrame.lookAt(want.Position, look)
			camCf = if camCf then camCf:Lerp(goal, 0.08) else goal
			cam.CFrame = camCf
			if trot > 0.3 and os.clock() > clop then
				clop = os.clock() + 0.28
				Sound.play("TugTap", { volume = 0.12, jitter = 0.2 })
			end
			if k >= 1 then
				break
			end
			task.wait()
		end
		-- arrived: the parked caravan takes over, you hop off
		veil.BackgroundTransparency = 0.2
		tween(veil, 0.4, { BackgroundTransparency = 1 })
		for p, v in hidden do
			p.LocalTransparencyModifier = v
		end
		wagon.model:Destroy()
		if driver then
			driver.model:Destroy()
		end
	else
		task.wait(0.4)
		tween(veil, 0.6, { BackgroundTransparency = 1 })
	end
	hideCharacter(false)
	skipHint.Visible = false
	cam.CameraType = if oldType == Enum.CameraType.Scriptable then Enum.CameraType.Custom else oldType
	setControls(true)
	local root = State.rootPart()
	if root then
		Feel.burst(root.Position, 14, { color = ColorSequence.new(Color3.fromRGB(255, 190, 225)), speed = NumberRange.new(5, 9) })
	end
	Sound.play("Poof", { volume = 0.5 })
	if to == "hub" then
		UI.banner("✨ The Starlight Trading Hub ✨", Color3.fromRGB(255, 140, 190), 2.6)
	end
	task.delay(0.6, function()
		veil.Visible = false
	end)
	riding = false
end

-- ================================================================ stalls, price tags, menus
local gui: ScreenGui
local panel: Frame
local list: ScrollingFrame
local panelTitle: TextLabel?
local openStall: number? = nil
local openMode = "browse"
local armedBuy: { [string]: number } = {}

local RARITY_FALLBACK = Config.Rarities[1]

local function stallModel(i: number): Model?
	local hub = Workspace:FindFirstChild("TradingHub")
	local folder = hub and hub:FindFirstChild("Stalls")
	return folder and folder:FindFirstChild("Stall" .. i) :: Model?
end

local function myStall(): number?
	local hub = Workspace:FindFirstChild("TradingHub")
	local folder = hub and hub:FindFirstChild("Stalls")
	if not folder then
		return nil
	end
	for _, m in folder:GetChildren() do
		if m:GetAttribute("OwnerId") == me.UserId then
			return m:GetAttribute("StallIndex") :: number?
		end
	end
	return nil
end

local function pepModels(): { Model }
	local out = {}
	local peps = Workspace:FindFirstChild("Peps")
	if peps then
		for _, m in peps:GetChildren() do
			if m:IsA("Model") then
				table.insert(out, m)
			end
		end
	end
	return out
end

local function listingsOf(stall: number): { [number]: Model }
	local out = {}
	for _, m in pepModels() do
		if m:GetAttribute("State") == "Listed" and m:GetAttribute("StallIndex") == stall then
			out[(m:GetAttribute("Spot") :: number?) or (#out + 1)] = m
		end
	end
	return out
end

-- "1.5k", "2m", "3b", "4t", "12,000" -> number
local function parsePrice(text: string): number?
	local s = string.lower(string.gsub(string.gsub(text, ",", ""), "%s", ""))
	s = string.gsub(s, "💰", "")
	local num, suffix = string.match(s, "^([%d%.]+)([kmbt]?)$")
	local n = tonumber(num)
	if not n then
		return nil
	end
	local mult = ({ k = 1e3, m = 1e6, b = 1e9, t = 1e12 } :: any)[suffix] or 1
	return math.floor(n * mult)
end

local function rarityOf(m: Model): any
	return Config.Rarities[(m:GetAttribute("Rarity") :: number?) or 1] or RARITY_FALLBACK
end

local function pepCard(order: number, m: Model, height: number): (Frame, number)
	local rr = rarityOf(m)
	local f: Frame = new("Frame", { Name = m.Name, Size = UDim2.new(1, -8, 0, height), BackgroundTransparency = 1, LayoutOrder = order, ZIndex = 7 }, list)
	local bg = UIKit.jellyBg(f, UIKit.ART.tile, UIKit.TILE_SLICE, Color3.new(1, 1, 1), 86 / 256, 2)
	bg.Size = UDim2.new(1, 0, 1, -4)
	UIKit.gradient(bg, Color3.new(1, 1, 1), rr.color:Lerp(Color3.new(1, 1, 1), 0.75))
	local dot = new("Frame", { Size = UDim2.fromOffset(46, 46), Position = UDim2.fromOffset(12, 12), BackgroundColor3 = rr.color, ZIndex = 4 }, f)
	UIKit.corner(dot, 23)
	UIKit.stroke(dot, Color3.new(1, 1, 1), 3)
	local lvl = (m:GetAttribute("Level") :: number?) or 1
	UIKit.label(dot, { Size = UDim2.fromScale(1, 1), Text = `Lv{lvl}`, TextColor3 = Color3.new(1, 1, 1), ZIndex = 5 })
	local name = UIKit.label(f, { Size = UDim2.new(1, -250, 0, 26), Position = UDim2.fromOffset(68, 8), Text = (m:GetAttribute("DisplayName") :: string?) or "Pep", TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 4 })
	UIKit.outline(name, Color3.new(1, 1, 1), 2)
	local extras = { rr.name }
	if m:GetAttribute("Golden") then
		table.insert(extras, "🌟 Golden")
	end
	local mut = m:GetAttribute("Mutation")
	if type(mut) == "string" then
		table.insert(extras, `✨ {mut}`)
	end
	local inc = (m:GetAttribute("Income") :: number?) or 0
	table.insert(extras, `💰{Format.abbrev(inc)}/s`)
	UIKit.label(f, { Size = UDim2.new(1, -250, 0, 20), Position = UDim2.fromOffset(68, 36), Text = table.concat(extras, "  ·  "), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = UIKit.shade(rr.color, 0.7), ZIndex = 4 })
	return f, inc
end

local function clearList()
	for _, c in list:GetChildren() do
		if c:IsA("Frame") then
			c:Destroy()
		end
	end
end

local fill: () -> ()

local function fillManage(stall: number)
	local mine = listingsOf(stall)
	local count = 0
	for _ in mine do
		count += 1
	end
	if panelTitle then
		panelTitle.Text = `🏪 Your Stall #{stall}`
	end
	UIKit.header(list, 1, `On sale ({count}/{C.perStall}) · the hub keeps {math.floor(C.fee * 100)}% of each sale`, Color3.fromRGB(255, 226, 240))
	local order = 2
	for spot = 1, C.perStall do
		local m = mine[spot]
		if not m then
			continue
		end
		local f = pepCard(order, m, 74)
		order += 1
		local price = (m:GetAttribute("ListPrice") :: number?) or 0
		UIKit.label(f, { Size = UDim2.fromOffset(150, 26), Position = UDim2.new(1, -290, 0, 22), Text = `💰{Format.abbrev(price)}`, TextColor3 = UIKit.INK, ZIndex = 4 })
		local id = m.Name
		UIKit.button(f, {
			name = "Back",
			size = UDim2.fromOffset(130, 50),
			pos = UDim2.new(1, -12, 0, 10),
			anchor = Vector2.new(1, 0),
			color = UIKit.BLUE,
			text = "Take back",
			onClick = function()
				Remotes.get("Market"):FireServer("unlist", id)
			end,
		}).ZIndex = 5
	end
	if count == 0 then
		UIKit.header(list, order, "Nothing on sale yet. Pick a Pep below and set your price!", Color3.fromRGB(236, 230, 246))
		order += 1
	end
	UIKit.header(list, order, "Your Peps (in your Lab)", Color3.fromRGB(220, 240, 255))
	order += 1
	local own = {}
	for _, m in pepModels() do
		if m:GetAttribute("OwnerId") == me.UserId and m:GetAttribute("State") == "Pad" then
			table.insert(own, m)
		end
	end
	table.sort(own, function(a, b)
		return ((a:GetAttribute("Income") :: number?) or 0) > ((b:GetAttribute("Income") :: number?) or 0)
	end)
	for _, m in own do
		local f = pepCard(order, m, 74)
		order += 1
		local id = m.Name
		if m:GetAttribute("Locked") then
			UIKit.label(f, { Size = UDim2.fromOffset(220, 40), Position = UDim2.new(1, -232, 0, 16), Text = "🔒 Trade-locked", TextColor3 = UIKit.SOFT_INK, ZIndex = 4 })
			continue
		end
		local suggest = math.max(C.minPrice, (m:GetAttribute("Price") :: number?) or C.minPrice)
		local box = new("TextBox", {
			Name = "PriceBox",
			Size = UDim2.fromOffset(120, 44),
			Position = UDim2.new(1, -150, 0, 13),
			AnchorPoint = Vector2.new(1, 0),
			Text = Format.abbrev(suggest),
			PlaceholderText = "price",
			Font = UIKit.FONT,
			TextScaled = true,
			TextColor3 = UIKit.INK,
			BackgroundColor3 = Color3.new(1, 1, 1),
			ClearTextOnFocus = false,
			ZIndex = 6,
		}, f)
		UIKit.corner(box, 12)
		UIKit.stroke(box, UIKit.PINK, 2)
		new("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6), PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4) }, box)
		UIKit.button(f, {
			name = "Sell",
			size = UDim2.fromOffset(124, 50),
			pos = UDim2.new(1, -12, 0, 10),
			anchor = Vector2.new(1, 0),
			color = UIKit.GREEN,
			text = "Sell",
			icon = UIKit.ART.tag,
			layout = "row",
			onClick = function()
				local p = parsePrice(box.Text)
				if not p or p < C.minPrice or p > C.maxPrice then
					Sound.play("UIBack", { jitter = 0 })
					UI.toast(`Type a price like 500, 25k or 1.5m (💰{Format.abbrev(C.minPrice)} to 💰{Format.abbrev(C.maxPrice)})`, "error")
					return
				end
				Remotes.get("Market"):FireServer("list", id, p)
			end,
		}).ZIndex = 5
	end
	if #own == 0 then
		UIKit.header(list, order, "No Peps on your pads right now.", Color3.fromRGB(236, 230, 246))
		order += 1
	end
	local closeRow: Frame = new("Frame", { Name = "Close", Size = UDim2.new(1, -8, 0, 64), BackgroundTransparency = 1, LayoutOrder = order, ZIndex = 7 }, list)
	UIKit.button(closeRow, {
		name = "CloseStall",
		size = UDim2.new(1, -20, 0, 54),
		pos = UDim2.new(0.5, 0, 0, 4),
		anchor = Vector2.new(0.5, 0),
		color = UIKit.GREY,
		text = "Close my stall (Peps go home)",
		onClick = function()
			panel.Visible = false
			Remotes.get("Market"):FireServer("close")
		end,
	}).ZIndex = 8
end

local function fillBrowse(stall: number)
	local sm = stallModel(stall)
	local owner = sm and (sm:GetAttribute("OwnerName") :: string?) or "?"
	if panelTitle then
		panelTitle.Text = `🏪 {owner}'s Stall`
	end
	local items = listingsOf(stall)
	UIKit.header(list, 1, `Buy a Pep: it hops onto a free pad in your Lab. You have 💰{Format.abbrev(State.data.coins or 0)}.`, Color3.fromRGB(255, 226, 240))
	local order = 2
	for spot = 1, C.perStall do
		local m = items[spot]
		if not m then
			continue
		end
		local f = pepCard(order, m, 74)
		order += 1
		local price = (m:GetAttribute("ListPrice") :: number?) or 0
		local afford = (State.data.coins or 0) >= price
		local id = m.Name
		local armed = (armedBuy[id] or 0) > os.clock()
		local b = UIKit.button(f, {
			name = "Buy",
			size = UDim2.fromOffset(150, 52),
			pos = UDim2.new(1, -12, 0, 10),
			anchor = Vector2.new(1, 0),
			color = if armed then UIKit.PINK elseif afford then UIKit.GREEN else UIKit.GREY,
			text = if armed then "Tap again ✔" else Format.abbrev(price),
			icon = if armed then nil else UIKit.ART.coin,
			layout = "row",
			onClick = function()
				if not afford then
					Sound.play("UIBack", { jitter = 0 })
					UI.toast(`Need 💰{Format.abbrev(price)}`, "error")
					return
				end
				if (armedBuy[id] or 0) > os.clock() then
					armedBuy[id] = nil
					Remotes.get("Market"):FireServer("buy", stall, spot, price)
				else
					armedBuy[id] = os.clock() + 3
					Sound.play("UIClick", { jitter = 0 })
					fill()
					task.delay(3.1, function()
						if panel.Visible then
							fill()
						end
					end)
				end
			end,
		})
		b.ZIndex = 5
	end
	if order == 2 then
		UIKit.header(list, order, "Nothing on sale right now. Check back soon!", Color3.fromRGB(236, 230, 246))
	end
end

fill = function()
	clearList()
	local stall = openStall
	if not stall then
		return
	end
	if openMode == "manage" and myStall() == stall then
		fillManage(stall)
	else
		fillBrowse(stall)
	end
end

local function openPanel(stall: number, mode: string)
	openStall = stall
	openMode = mode
	fill()
	panel.Visible = true
	Sound.play("UIClick", { jitter = 0 })
end

-- Lirien's little travel dialog on the plaza
local travel: Frame

local function buildTravel()
	travel = new("Frame", {
		Name = "Travel",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -40),
		Size = UDim2.fromOffset(460, 230),
		Visible = false,
		ZIndex = 12,
	}, gui)
	UIKit.slab(travel, 0.28)
	local title = UIKit.label(travel, { Size = UDim2.new(1, -80, 0, 36), Position = UDim2.fromOffset(18, 12), Text = "✨ The Starlight Trading Hub", TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 4 })
	UIKit.outline(title, Color3.new(1, 1, 1), 2)
	UIKit.label(travel, {
		Size = UDim2.new(1, -36, 0, 70),
		Position = UDim2.fromOffset(18, 52),
		Text = "Claim a stall and sell your Peps at your own price, or buy Peps from other players. 🔒 Trade-locked Peps stay safely home.",
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = UIKit.SOFT_INK,
		ZIndex = 4,
	})
	UIKit.button(travel, {
		name = "Ride",
		size = UDim2.new(1, -36, 0, 62),
		pos = UDim2.new(0.5, 0, 1, -16),
		anchor = Vector2.new(0.5, 1),
		color = UIKit.PINK,
		text = "Ride to the Trading Hub!",
		icon = UIKit.ART.caravan,
		layout = "row",
		onClick = function()
			travel.Visible = false
			Remotes.get("Market"):FireServer("go")
		end,
	}).ZIndex = 5
	UIKit.button(travel, {
		size = UDim2.fromOffset(44, 44),
		pos = UDim2.new(1, -12, 0, 8),
		anchor = Vector2.new(1, 0),
		color = Color3.fromRGB(255, 236, 246),
		text = "",
		icon = UIKit.ART.close,
		layout = "icon",
		onClick = function()
			travel.Visible = false
		end,
	}).ZIndex = 5
end

-- a little turning statue of every Pep on sale, on its cushion, with a price tag over it
type Statue = { model: Model, src: Model, spot: Vector3, offset: CFrame, half: number, price: TextLabel, phase: number }
local statues: { [Model]: Statue } = {}

local function makeStatue(m: Model): Statue?
	local json = m:GetAttribute("PepJson")
	local stall = m:GetAttribute("StallIndex")
	local spot = m:GetAttribute("Spot")
	local sm = type(stall) == "number" and stallModel(stall)
	local at = sm and sm:GetAttribute("PivotSpot" .. tostring(spot))
	if type(json) ~= "string" or typeof(at) ~= "Vector3" then
		return nil
	end
	local ok, data = pcall(function()
		return HttpService:JSONDecode(json)
	end)
	if not ok or type(data) ~= "table" then
		return nil
	end
	local statue = PepBuilder.build(data)
	for _, p in statue:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
		elseif p:IsA("BillboardGui") then
			p:Destroy()
		end
	end
	statue.Name = "Statue"
	statue.Parent = fxFolder
	local size = statue:GetExtentsSize()
	statue:ScaleTo(math.clamp(1.8 / math.max(size.X, size.Y, size.Z, 0.5), 0.15, 1.2))
	local box, bsize = statue:GetBoundingBox()
	local offset = statue:GetPivot():ToObjectSpace(box)
	local rr = rarityOf(m)
	-- (drawn on top so the awning's scallops never hide it; only nearby, so it doesn't show through walls far away)
	local bb = new("BillboardGui", {
		Name = "PriceTag",
		Size = UDim2.fromOffset(160, 60),
		StudsOffset = Vector3.new(0, bsize.Y / 2 + 0.85, 0),
		LightInfluence = 0,
		AlwaysOnTop = true,
		MaxDistance = 40,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, statue.PrimaryPart)
	-- a candy price pill: rarity-coloured jelly rim, cream face with gloss, a rendered coin and the price
	local pill = new("Frame", { Name = "Pill", Size = UDim2.new(1, 0, 0, 38), BackgroundTransparency = 1 }, bb)
	local rim = UIKit.jellyBg(pill, UIKit.ART.pill, UIKit.PILL_SLICE, UIKit.shade(rr.color, 0.85), 38 / 128, 1)
	rim.Position = UDim2.fromOffset(0, 3)
	local face = UIKit.jellyBg(pill, UIKit.ART.pill, UIKit.PILL_SLICE, Color3.fromRGB(255, 252, 248), 38 / 128, 2)
	UIKit.gradient(face, Color3.new(1, 1, 1), Color3.fromRGB(236, 228, 246))
	new("ImageLabel", {
		Name = "Coin",
		BackgroundTransparency = 1,
		Image = UIKit.ART.coin,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 4, 0.5, 0),
		Size = UDim2.fromOffset(34, 34),
		ZIndex = 3,
	}, pill)
	local price = UIKit.label(pill, { Name = "Price", Size = UDim2.new(1, -48, 1, -8), Position = UDim2.fromOffset(40, 4), Text = "", TextColor3 = UIKit.INK, ZIndex = 3 })
	local r = UIKit.label(bb, { Size = UDim2.new(1, 0, 0, 20), Position = UDim2.fromOffset(0, 40), Text = rr.name, TextColor3 = rr.color })
	UIKit.outline(r, Color3.new(1, 1, 1), 2)
	Feel.burst(at + Vector3.new(0, 1, 0), 8, { color = ColorSequence.new(rr.color), speed = NumberRange.new(3, 6) })
	return { model = statue, src = m, spot = at, offset = offset, half = bsize.Y / 2, price = price, phase = math.random() * 6 }
end

local function stepTags()
	local seen = {}
	for _, m in pepModels() do
		local price = m:GetAttribute("ListPrice")
		if m:GetAttribute("State") == "Listed" and type(price) == "number" then
			seen[m] = true
			local s = statues[m]
			if not s then
				s = makeStatue(m)
				statues[m] = s
			end
			if s then
				s.price.Text = Format.abbrev(price)
			end
		end
	end
	for m, s in statues do
		if not seen[m] then
			s.model:Destroy()
			statues[m] = nil
		end
	end
end

local function stepStatues(now: number)
	for _, s in statues do
		local up = s.half + 0.1 + 0.12 * math.sin(now * 2 + s.phase)
		local cf = CFrame.new(s.spot + Vector3.new(0, up, 0)) * CFrame.Angles(0, now * 0.9 + s.phase, 0)
		s.model:PivotTo(cf * s.offset:Inverse())
	end
end

-- ================================================================ hub HUD
local hud: Frame
local hudHint: TextLabel

local function stepHud()
	local inHub = me:GetAttribute("InHub") == true and not riding
	hud.Visible = inHub
	if not inHub then
		return
	end
	local mine = myStall()
	if mine then
		local n = 0
		for _ in listingsOf(mine) do
			n += 1
		end
		hudHint.Text = `🏪 Stall #{mine}: {n}/{C.perStall} on sale`
	else
		hudHint.Text = "🏪 Walk up to a free stall to sell your Peps!"
	end
	local myBtn = hud:FindFirstChild("MyStall", true) :: GuiObject?
	if myBtn then
		myBtn.Visible = mine ~= nil
	end
end

local function buildUI()
	gui = new("ScreenGui", {
		Name = "MarketUI",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 7,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, me:WaitForChild("PlayerGui"))
	panel, list = UIKit.panel(gui, "StallPanel", "🏪 Stall")
	panelTitle = panel:FindFirstChild("Title", true) :: TextLabel?
	new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, list)
	veil = new("Frame", { Name = "Veil", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(255, 226, 238), BackgroundTransparency = 1, Visible = false, ZIndex = 50 }, gui)
	skipHint = UIKit.label(gui, { Name = "SkipHint", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -30), Size = UDim2.fromOffset(260, 30), Text = "Tap to skip ⏩", TextColor3 = Color3.new(1, 1, 1), Visible = false, ZIndex = 51 })
	UIKit.outline(skipHint, UIKit.INK, 2)
	local catcher = new("TextButton", { Name = "SkipRide", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", Visible = false, ZIndex = 49 }, gui)
	catcher.Activated:Connect(function()
		skipRide = true
	end)
	skipHint:GetPropertyChangedSignal("Visible"):Connect(function()
		catcher.Visible = skipHint.Visible
	end)
	ContextActionService:BindAction("RideSkip", function(_, inputState)
		if riding and inputState == Enum.UserInputState.Begin then
			skipRide = true
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.Space, Enum.KeyCode.Return, Enum.KeyCode.ButtonA)
	buildTravel()
	-- the hub HUD: what's going on, your stall, a way home (right edge, clear of the left column)
	hud = new("Frame", { Name = "HubHud", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false }, gui)
	local pill = new("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 172), Size = UDim2.new(0.8, 0, 0, 44), BackgroundColor3 = Color3.fromRGB(255, 252, 248), BackgroundTransparency = 0.1 }, hud)
	new("UISizeConstraint", { MaxSize = Vector2.new(440, 44) }, pill)
	UIKit.corner(pill, 22)
	UIKit.stroke(pill, Color3.fromRGB(240, 150, 200), 3)
	hudHint = UIKit.label(pill, { Size = UDim2.new(1, -20, 1, -8), Position = UDim2.fromOffset(10, 4), Text = "", TextColor3 = UIKit.INK })
	UIKit.button(hud, {
		name = "Home",
		size = UDim2.fromOffset(130, 56),
		pos = UDim2.new(1, -16, 0, 316),
		anchor = Vector2.new(1, 0),
		color = UIKit.PINK,
		text = "Home",
		icon = UIKit.ART.house,
		layout = "row",
		onClick = function()
			Remotes.get("Market"):FireServer("home")
		end,
	}).ZIndex = 5
	UIKit.button(hud, {
		name = "MyStall",
		size = UDim2.fromOffset(130, 56),
		pos = UDim2.new(1, -16, 0, 250),
		anchor = Vector2.new(1, 0),
		color = UIKit.BLUE,
		text = "My stall",
		icon = UIKit.ART.stall,
		layout = "row",
		onClick = function()
			local s = myStall()
			if s then
				openPanel(s, "manage")
			end
		end,
	}).ZIndex = 5
end

-- ================================================================ start
function MarketController.init(sound: any, feel: any, ui: any)
	Sound = sound
	Feel = feel
	UI = ui
end

local crystal: { parts: { BasePart }, rest: { CFrame }, pivot: CFrame }? = nil

local function setupHub(hub: Instance)
	local city = hub:WaitForChild("City", 60)
	if city then
		local pv = city:GetAttribute("PivotCrystal")
		if typeof(pv) == "Vector3" then
			local pivot = CFrame.new(pv)
			local parts, rest = {}, {}
			for _, p in city:GetChildren() do
				if p:IsA("BasePart") and p:GetAttribute("Group") == "Crystal" then
					table.insert(parts, p)
					table.insert(rest, pivot:ToObjectSpace(p.CFrame))
				end
			end
			crystal = { parts = parts, rest = rest, pivot = pivot }
		end
	end
	watchParked(hub)
	local keeper = hub:WaitForChild("Lirien", 30)
	if keeper and keeper:IsA("Model") then
		attachKeeper("hub", keeper)
	end
end

function MarketController.start()
	fxFolder = Instance.new("Folder")
	fxFolder.Name = "MarketFx"
	fxFolder.Parent = Workspace
	buildUI()
	task.spawn(function()
		local plaza = Workspace:WaitForChild("LirienCaravan", 60)
		if plaza then
			watchParked(plaza)
			local keeper = plaza:WaitForChild("Lirien", 30)
			if keeper and keeper:IsA("Model") then
				attachKeeper("plaza", keeper)
			end
		end
	end)
	task.spawn(function()
		local hub = Workspace:WaitForChild("TradingHub", 60)
		if hub then
			setupHub(hub)
		end
	end)
	Remotes.get("Fx").OnClientEvent:Connect(function(kind: string, d: any)
		if type(d) ~= "table" then
			return
		end
		if kind == "LirienMenu" then
			travel.Visible = true
			Sound.play("UIClick", { jitter = 0 })
		elseif kind == "LirienTalk" then
			local s = keepers[d.where or "plaza"]
			if not s then
				return
			end
			if d.kind == "warp" then
				playGesture(s, POINT)
				say(s, C.warpLine)
			elseif d.kind == "home" then
				playGesture(s, POINT)
				say(s, C.homeLine)
			elseif d.kind == "carry" then
				playGesture(s, TALK)
				say(s, C.carryLine)
			else
				playGesture(s, TALK)
				say(s, C.lines[math.random(1, #C.lines)])
			end
		elseif kind == "CaravanRide" then
			panel.Visible = false
			travel.Visible = false
			task.spawn(ride, d.to)
		elseif kind == "MarketOpen" then
			openPanel(d.stall, d.mode)
		elseif kind == "MarketListed" then
			local sm = stallModel(d.stall)
			if sm then
				Feel.burst(sm:GetPivot().Position + Vector3.new(0, 4, 0), 10, { color = ColorSequence.new(Color3.fromRGB(255, 220, 120)), speed = NumberRange.new(4, 8) })
			end
			if panel.Visible then
				task.delay(0.2, fill)
			end
		elseif kind == "MarketUnlisted" or kind == "MarketClaim" or kind == "MarketClosed" then
			if panel.Visible then
				task.delay(0.2, fill)
			end
		elseif kind == "MarketSold" then
			local at: Vector3 = if typeof(d.at) == "Vector3" then d.at else Vector3.zero
			Feel.burst(at + Vector3.new(0, 1, 0), 24, { color = ColorSequence.new(Color3.fromRGB(255, 214, 80)), speed = NumberRange.new(8, 16), accel = Vector3.new(0, -30, 0) })
			local s = keepers.hub
			if s and math.random() < 0.5 then
				playGesture(s, CHEER)
				say(s, "Another happy trade! ✨")
			end
			if d.seller == me.UserId then
				Sound.play("StingCoins", { jitter = 0 })
				Sound.play("CoinTing", { jitter = 0 })
				UI.banner(`💰 SOLD! +{Format.abbrev(math.floor((d.price or 0) * (1 - C.fee)))}`, Color3.fromRGB(255, 205, 60), 2.4)
			elseif d.buyer == me.UserId then
				Sound.play("ConfettiPop", { jitter = 0 })
				Sound.chord("FoldFanfare", math.min(12, ((d.rarity or 1) - 1) * 2))
				Feel.confetti(at + Vector3.new(0, 2, 0), 40)
				UI.banner("🎉 It's yours!", (Config.Rarities[d.rarity or 1] or RARITY_FALLBACK).color, 2.4)
				panel.Visible = false
			end
			if panel.Visible then
				task.delay(0.2, fill)
			end
		end
	end)
	State.changed:Connect(function()
		if panel.Visible then
			fill()
		end
	end)
	me:GetAttributeChangedSignal("InHub"):Connect(function()
		if me:GetAttribute("InHub") ~= true then
			panel.Visible = false
		end
	end)
	-- my own stall: the cushion buy prompts are useless to me, and the main one says "Manage"
	local ProximityPromptService = game:GetService("ProximityPromptService")
	ProximityPromptService.PromptShown:Connect(function(prompt: ProximityPrompt)
		local stall = prompt:FindFirstAncestorWhichIsA("Model")
		while stall and not stall:GetAttribute("StallIndex") do
			stall = stall.Parent and stall.Parent:FindFirstAncestorWhichIsA("Model")
		end
		if stall and stall:GetAttribute("OwnerId") == me.UserId then
			if prompt.Name == "BuyPrompt" then
				prompt.Enabled = false
			else
				prompt.ActionText = "Manage"
			end
		end
	end)
	RunService.Heartbeat:Connect(function()
		-- walking away from a stall closes its menu
		if panel.Visible and openStall then
			local sm = stallModel(openStall)
			local root = State.rootPart()
			if not sm or not root or (root.Position - sm:GetPivot().Position).Magnitude > C.buyRange + 14 then
				if not (openMode == "manage" and me:GetAttribute("InHub") == true) then
					panel.Visible = false
				end
			end
		end
		if travel.Visible then
			local s = keepers.plaza
			local root = State.rootPart()
			if not s or not s.root or not root or (root.Position - s.root.Position).Magnitude > C.talkRange + 10 then
				travel.Visible = false
			end
		end
	end)
	local tagClock = 0
	RunService.RenderStepped:Connect(function(dt)
		local now = os.clock()
		local cam = Workspace.CurrentCamera
		local camPos = if cam then cam.CFrame.Position else Vector3.zero
		local ok, err = pcall(function()
			for _, s in keepers do
				if s.root and (camPos - s.root.Position).Magnitude < 260 then
					stepKeeper(s, dt, now)
				end
			end
			for _, w in parked do
				if w.model.Parent and (camPos - w.cf.Position).Magnitude < 220 then
					poseWagon(w, w.cf, now, 0, 0, false)
				end
			end
			local cr = crystal
			if cr and (camPos - cr.pivot.Position).Magnitude < 400 then
				local m = CFrame.new(0, 0.3 * math.sin(now * 0.8), 0) * CFrame.Angles(0, now * 0.35, 0)
				local cfs = table.create(#cr.parts)
				for i, r in cr.rest do
					cfs[i] = cr.pivot * m * r
				end
				Workspace:BulkMoveTo(cr.parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
			end
			if now > tagClock then
				tagClock = now + 0.4
				stepTags()
			end
			stepStatues(now)
			stepHud()
		end)
		if not ok then
			warn("[MarketController]", err)
		end
	end)
	local _ = UserInputService
end

return MarketController
