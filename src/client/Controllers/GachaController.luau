--!strict
-- GachaController: Professor Posy's Capsule Lab on every client.
--   Posy     dressed from ReplicatedStorage.Art.Scientist (tools/blender/scientist_kit.py) with
--            KitRig: breathing, a resonance crystal spinning over her palm, glances at her notebook,
--            pushes up her glasses, waves hello, and zaps the Capsule Reactor when it runs.
--   Stand    the armillary rings, DNA helixes and atom emblem turn; the capsules in the globe
--            jiggle, and tumble while the crank spins.
--   Shop     a panel with every capsule tier, its exact odds, the pity counter, coat / golden
--            chances and price. The Robux Prism Capsule is hidden where paid random items aren't
--            allowed (the server refuses it there anyway).
--   Reveal   the camera swings to the machine: crank → a capsule pops out of the chute and bounces
--            into the tray → it floats up and shakes, its glow teasing the rarity colour → CRACK:
--            halves fly apart, flash, shockwave ring, hex burst, god rays, confetti → the Pep
--            appears spinning with a rarity banner. Tap to skip / continue.
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local Format = require(Shared.Util.Format)
local PepBuilder = require(Shared.Util.PepBuilder)
local PepMath = require(Shared.Util.PepMath)
local Remotes = require(Shared.Util.Remotes)
local State = require(script.Parent.Parent.State)
local KitRig = require(script.Parent.KitRig)
local UIKit = require(script.Parent.UIKit)

local GachaController = {}
local Sound: any
local Feel: any
local UI: any
local me = Players.LocalPlayer
local C = Config.Gacha
local new = UIKit.new

-- ---------------------------------------------------------------- Posy's rig
local COLORS: { [string]: Color3 } = {
	Skin = Color3.fromRGB(255, 226, 212),
	Hair = Color3.fromRGB(248, 152, 192),
	Yellow = Color3.fromRGB(255, 214, 96),
	Eye = Color3.fromRGB(236, 172, 60),
	Dark = Color3.fromRGB(70, 40, 50),
	Shut = Color3.fromRGB(70, 40, 50),
	White = Color3.fromRGB(255, 255, 255),
	Mouth = Color3.fromRGB(200, 80, 100),
	Blush = Color3.fromRGB(255, 182, 202),
	Gold = Color3.fromRGB(240, 192, 82),
	Lens = Color3.fromRGB(255, 190, 225),
	Leather = Color3.fromRGB(134, 88, 72),
	Gem = Color3.fromRGB(255, 110, 190),
	Flower = Color3.fromRGB(255, 152, 198),
	Pink = Color3.fromRGB(240, 122, 172),
	Rose = Color3.fromRGB(212, 86, 138),
	Cream = Color3.fromRGB(255, 248, 238),
	Ivory = Color3.fromRGB(246, 236, 218),
	Glove = Color3.fromRGB(216, 88, 134),
	Lace = Color3.fromRGB(238, 98, 152),
}
local ORDER = { "Hips", "Torso", "Head", "ArmUL", "ArmLL", "Book", "ArmUR", "ArmLR", "Crystal", "LegUL", "LegLL", "LegUR", "LegLR" }
local PARENT: { [string]: string } = {
	Torso = "Hips",
	Head = "Torso",
	ArmUL = "Torso",
	ArmLL = "ArmUL",
	Book = "ArmLL",
	ArmUR = "Torso",
	ArmLR = "ArmUR",
	Crystal = "ArmLR",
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

-- Her left is -X in Roblox space (left arm out = -Z rotation); +X swings a hanging limb forward.
-- She holds her notebook against her left hip and the crystal over her raised right palm.
local function base(t: number): (Pose, Vector3)
	local sway = math.sin(t * 0.8)
	return {
		Hips = A(0, 0.06 * sway, 0.02 * math.sin(t * 0.9)),
		Torso = A(0.02 * math.sin(t * 1.7), 0, 0),
		Head = A(0.02, 0.12 * math.sin(t * 0.35), 0.05 * math.sin(t * 0.5)),
		ArmUL = A(0.25, 0, -0.1),
		ArmLL = A(0.85, 0, 0.15),
		ArmUR = A(0.55, 0, 0.22),
		ArmLR = A(1.25, 0, -0.1),
		Crystal = CFrame.new(0, 0.07 * math.sin(t * 2.1), 0) * A(0, t * 1.3, 0),
		LegUL = A(0, 0, -0.02),
		LegUR = A(0, 0, 0.03),
	}, Vector3.new(0, 0.02 * math.sin(t * 1.7), 0)
end

type Gesture = { name: string, length: number, happy: boolean?, pose: (number) -> (Pose, Vector3) }

local GESTURES: { Gesture } = {
	{
		-- reads her notebook, head tilted, a little nod
		name = "read",
		length = 3.0,
		pose = function(k)
			return {
				Head = A(0.38 + 0.06 * math.sin(k * 5), -0.25, 0.08),
				Torso = A(0.08, -0.12, 0),
				ArmUL = A(0.75, 0, -0.05),
				ArmLL = A(1.35, 0, 0.55),
			}, Vector3.zero
		end,
	},
	{
		-- pushes her glasses up with a gloved finger
		name = "glasses",
		length = 1.8,
		pose = function(k)
			local up = math.sin(math.min(k / 0.5, 1) * math.pi / 2) * (1 - math.max(0, (k - 1.2) / 0.6))
			return {
				Head = A(-0.08 * up, 0, 0),
				ArmUR = A(0.55 + 1.6 * up, 0, 0.22 - 0.35 * up),
				ArmLR = A(1.25 + 0.9 * up, 0, -0.1),
			}, Vector3.zero
		end,
	},
	{
		-- studies the crystal, lifting it high
		name = "study",
		length = 3.0,
		pose = function(k)
			local up = math.sin(math.min(k / 0.6, 1) * math.pi / 2)
			return {
				Head = A(-0.25 * up, 0.2, 0.1),
				ArmUR = A(0.55 + 1.3 * up, 0, 0.22 + 0.1 * up),
				ArmLR = A(1.25 - 0.4 * up),
				Crystal = A(0, k * 5, 0),
			}, Vector3.zero
		end,
	},
}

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
			ArmUR = A(0.8 + 0.25 * math.sin(k * 6), 0, 0.35),
			ArmLR = A(1.0 + 0.25 * math.sin(k * 7)),
		}, Vector3.zero
	end,
}

-- zaps the Capsule Reactor (on her left) with the crystal
local ZAP: Gesture = {
	name = "zap",
	length = 2.4,
	pose = function(k)
		local up = math.sin(math.min(k / 0.4, 1) * math.pi / 2)
		local jolt = if k > 0.4 and k < 1.6 then 0.06 * math.sin(k * 40) else 0
		return {
			Torso = A(-0.05, -0.55 * up, 0),
			Head = A(0.05, -0.5 * up, 0),
			ArmUR = A(0.55 + 1.1 * up, -0.2 * up, 0.22 - 0.9 * up + jolt),
			ArmLR = A(1.25 - 1.0 * up),
			Crystal = A(0, k * 14, 0),
		}, Vector3.zero
	end,
}

local CHEER: Gesture = {
	name = "cheer",
	length = 2.4,
	happy = true,
	pose = function(k)
		local w = math.sin(k * 9)
		return {
			Torso = A(-0.12, 0, 0),
			Head = A(-0.2, 0, 0),
			ArmUR = A(2.6, 0, 0.3 + 0.2 * w),
			ArmLR = A(0.2),
			ArmUL = A(2.3, 0, -0.3 - 0.2 * w),
			ArmLL = A(0.4),
			Crystal = A(0, k * 8, 0),
		}, Vector3.new(0, 0.15 * math.abs(math.sin(k * 6)), 0)
	end,
}

type Keeper = {
	rig: KitRig.Rig,
	root: BasePart,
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
	bubble: BillboardGui,
	bubbleText: TextLabel,
	bubbleToken: number,
	crystal: BasePart?,
}
local posy: Keeper? = nil

-- ---------------------------------------------------------------- the stand's moving parts
type Mover = { kind: string, parts: { BasePart }, rest: { CFrame }, pivot: CFrame, axis: Vector3 }
local movers: { [string]: Mover } = {}
local stand: Model? = nil
local standRot = CFrame.identity
local spinBoost = 0 -- 0..1: the machine is running (crank fast, capsules tumble)

local function collect(model: Model)
	stand = model
	local front = model:GetAttribute("Front")
	if typeof(front) == "Vector3" then
		standRot = CFrame.lookAt(Vector3.zero, front)
	end
	local axes: { [string]: Vector3 } = {
		Rings = Vector3.yAxis,
		HelixL = Vector3.yAxis,
		HelixR = Vector3.yAxis,
		Atom = standRot.LookVector,
		Crank = standRot.RightVector,
		Balls = Vector3.yAxis,
	}
	for kind, axis in axes do
		local pv = model:GetAttribute("Pivot" .. kind)
		if typeof(pv) ~= "Vector3" then
			continue
		end
		local pivot = CFrame.new(pv)
		local parts, rest = {}, {}
		for _, p in model:GetChildren() do
			if p:IsA("BasePart") and p:GetAttribute("Group") == kind then
				table.insert(parts, p)
				table.insert(rest, pivot:ToObjectSpace(p.CFrame))
			end
		end
		if #parts > 0 then
			movers[kind] = { kind = kind, parts = parts, rest = rest, pivot = pivot, axis = axis }
		end
	end
end

local crankAngle = 0
local function stepStand(dt: number, now: number)
	if not stand then
		return
	end
	crankAngle += dt * (0.6 + 14 * spinBoost)
	for kind, m in movers do
		local motion: CFrame
		if kind == "Rings" then
			motion = CFrame.fromAxisAngle(Vector3.yAxis, now * (0.5 + 4 * spinBoost))
		elseif kind == "HelixL" or kind == "HelixR" then
			motion = CFrame.fromAxisAngle(Vector3.yAxis, now * (if kind == "HelixL" then 0.7 else -0.7))
		elseif kind == "Atom" then
			motion = CFrame.fromAxisAngle(m.axis, now * (0.8 + 3 * spinBoost))
		elseif kind == "Crank" then
			motion = CFrame.fromAxisAngle(m.axis, crankAngle)
		else -- Balls: a lazy bob, a tumbling churn while the machine runs
			local j = spinBoost
			motion = CFrame.new(0, 0.04 * math.sin(now * 2) + j * 0.12 * math.sin(now * 23), 0)
				* CFrame.Angles(j * 0.25 * math.sin(now * 17), now * 0.15 + j * now * 3, j * 0.25 * math.cos(now * 19))
		end
		local cfs = table.create(#m.parts)
		for i, rest in m.rest do
			cfs[i] = m.pivot * motion * rest
		end
		Workspace:BulkMoveTo(m.parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

local function pivotOf(name: string): Vector3?
	local v = stand and stand:GetAttribute("Pivot" .. name)
	return if typeof(v) == "Vector3" then v else nil
end

-- ---------------------------------------------------------------- Posy's behaviour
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

local function tags(root: BasePart): (BillboardGui, TextLabel)
	local tag = new("BillboardGui", {
		Name = "NameTag",
		Size = UDim2.fromOffset(240, 46),
		StudsOffset = Vector3.new(0, 4.9, 0),
		MaxDistance = 90,
		LightInfluence = 0,
		AlwaysOnTop = true,
	}, root)
	local name = UIKit.label(tag, { Size = UDim2.fromScale(1, 0.6), Text = C.name, TextColor3 = Color3.fromRGB(240, 110, 170), TextStrokeColor3 = Color3.new(1, 1, 1), TextStrokeTransparency = 0 })
	name.Name = "Name"
	UIKit.label(tag, { Size = UDim2.fromScale(1, 0.4), Position = UDim2.fromScale(0, 0.6), Text = `🧪 {C.title}`, TextColor3 = Color3.fromRGB(205, 150, 60), TextStrokeColor3 = Color3.new(1, 1, 1), TextStrokeTransparency = 0.2 })
	local bb = new("BillboardGui", {
		Name = "Speech",
		Size = UDim2.fromOffset(290, 88),
		StudsOffset = Vector3.new(0, 6.8, 0),
		MaxDistance = 70,
		LightInfluence = 0,
		AlwaysOnTop = true,
		Enabled = false,
	}, root)
	local frame = new("Frame", { Size = UDim2.new(1, 0, 1, -14), BackgroundColor3 = Color3.fromRGB(255, 252, 248) }, bb)
	UIKit.corner(frame, 18)
	UIKit.stroke(frame, Color3.fromRGB(240, 122, 172), 3)
	local text = UIKit.label(frame, {
		Size = UDim2.new(1, -24, 1, -12),
		Position = UDim2.fromOffset(12, 6),
		TextWrapped = true,
		TextColor3 = Color3.fromRGB(150, 60, 110),
	})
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

local function stepPosy(s: Keeper, dt: number, now: number)
	local t = now - s.t0
	local who = nearestPlayer(s.root.Position, C.greetRange)
	local _, whoPos = nearestPlayer(s.root.Position, C.greetRange + 14)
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
	if whoPos and (not s.gesture or s.gesture.name ~= "zap") then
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

local function attach(keeper: Model)
	local root = keeper:WaitForChild("Root", 10)
	local art = ReplicatedStorage:FindFirstChild("Art")
	local kit = art and art:FindFirstChild("Scientist")
	if not root or not root:IsA("BasePart") or not kit or not kit:IsA("Model") or not kit:FindFirstChild("Pivot_Origin") then
		return
	end
	local rig = KitRig.build(kit, COLORS, ORDER, PARENT, function(colour: string): Enum.Material
		return if colour == "Gem" or colour == "Lens" then Enum.Material.Glass else Enum.Material.SmoothPlastic
	end)
	rig.model.Name = "PosyLook"
	rig.model.Parent = Workspace
	local crystal: BasePart? = nil
	for _, p in rig.model:GetChildren() do
		if p:IsA("BasePart") then
			if p.Name == "Head_Lens" then
				p.Transparency = 0.72
			elseif p.Name == "Crystal_Gem" then
				p.Material = Enum.Material.Neon
				p.Color = Color3.fromRGB(255, 140, 210)
				crystal = p
			elseif p.Name == "Head_Eye" then
				p.Material = Enum.Material.Neon
			end
		end
	end
	if crystal then
		new("ParticleEmitter", {
			Texture = C.fx.flare,
			Color = ColorSequence.new(Color3.fromRGB(255, 170, 225), Color3.fromRGB(255, 230, 150)),
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, 0.35), NumberSequenceKeypoint.new(1, 0) }),
			Lifetime = NumberRange.new(0.5, 1.0),
			Rate = 3,
			Speed = NumberRange.new(0.3, 0.8),
			LightEmission = 1,
			Rotation = NumberRange.new(0, 360),
		}, crystal)
		new("PointLight", { Color = Color3.fromRGB(255, 150, 215), Brightness = 1.2, Range = 6 }, crystal)
	end
	local bubble, text = tags(root)
	local s: Keeper = {
		rig = rig,
		root = root,
		feet = root.CFrame * CFrame.new(0, -root.Size.Y / 2, 0),
		t0 = os.clock(),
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
		crystal = crystal,
	}
	setShut(s, false)
	posy = s
	stepPosy(s, 0, os.clock())
end

-- ---------------------------------------------------------------- the shop panel
local gui: ScreenGui
local panel: Frame
local list: ScrollingFrame

local function oddsLine(tier: any): string
	local bits = {}
	for r = 1, #Config.Rarities do
		local w = tier.odds[r]
		if w then
			local rr = Config.Rarities[r]
			local hex = UIKit.shade(rr.color, 0.78):ToHex() -- darker, so pale rarities read on the card
			local pct = if w >= 1 then string.format("%g", w) else string.format("%.1f", w)
			table.insert(bits, `<font color="#{hex}"><b>{rr.name}</b></font> {pct}%`)
		end
	end
	return table.concat(bits, "  ·  ")
end

local function capsuleCard(tierId: string, order: number)
	local tier = C.tiers[tierId]
	local d = State.data or {}
	local g = d.gacha or { pity = {}, bank = 0 }
	local f: Frame = new("Frame", { Name = tierId, Size = UDim2.new(1, -8, 0, 168), BackgroundTransparency = 1, LayoutOrder = order, ZIndex = 7 }, list)
	local lip = UIKit.jellyBg(f, UIKit.ART.tile, UIKit.TILE_SLICE, UIKit.shade(tier.color, 0.85), 86 / 256, 1)
	lip.Size = UDim2.new(1, 0, 1, -4)
	lip.Position = UDim2.fromOffset(0, 4)
	local bg = UIKit.jellyBg(f, UIKit.ART.tile, UIKit.TILE_SLICE, Color3.new(1, 1, 1), 86 / 256, 2)
	bg.Size = UDim2.new(1, 0, 1, -4)
	UIKit.gradient(bg, Color3.new(1, 1, 1), tier.color:Lerp(Color3.new(1, 1, 1), 0.78))
	-- the capsule, turning slowly in a sunburst
	local well = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(96, 96), Position = UDim2.fromOffset(10, 12), ZIndex = 3 }, f)
	UIKit.burst(well, UDim2.fromScale(1.35, 1.35), tier.color, 3, 0.55)
	local icon = new("ImageLabel", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Image = tier.icon, ZIndex = 4 }, well)
	TweenService:Create(icon, TweenInfo.new(1.4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Rotation = 8 }):Play()
	local title = UIKit.label(f, { Size = UDim2.new(1, -250, 0, 30), Position = UDim2.fromOffset(116, 10), Text = tier.name, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 4 })
	UIKit.outline(title, Color3.new(1, 1, 1), 2)
	local extras = `✨ Special coat {math.floor(tier.coat * 100)}%  ·  🌟 Golden {math.floor(tier.golden * 100 + 0.5)}%`
	UIKit.label(f, { Size = UDim2.new(1, -250, 0, 20), Position = UDim2.fromOffset(116, 40), Text = extras, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = UIKit.SOFT_INK, ZIndex = 4 })
	-- exact odds, every rarity it can give
	UIKit.label(f, {
		Size = UDim2.new(1, -24, 0, 36),
		Position = UDim2.fromOffset(12, 112),
		Text = "Odds: " .. oddsLine(tier),
		RichText = true,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = UIKit.INK,
		ZIndex = 4,
	})
	-- pity: a guaranteed pull after N misses
	local misses = g.pity[tierId] or 0
	local left = math.max(1, tier.pity - misses)
	local pr = Config.Rarities[tier.pityRarity]
	UIKit.label(f, {
		Size = UDim2.new(1, -250, 0, 18),
		Position = UDim2.fromOffset(116, 64),
		Text = if left <= 1 then `💫 Next one is a guaranteed {pr.name} or better!` else `💫 {pr.name}+ guaranteed within {left} opens`,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = UIKit.shade(pr.color, 0.7),
		ZIndex = 4,
	})
	UIKit.progress(f, UDim2.new(1, -254, 0, 14), UDim2.fromOffset(116, 88), misses / math.max(1, tier.pity), pr.color, 4)
	-- buy button
	local btnText: string, btnColor: Color3, onClick: () -> ()
	local won = (g.free and g.free[tierId]) or 0
	if tier.cost and won > 0 then
		-- free capsules won on the Lucky Wheel open first
		btnText, btnColor = `FREE ×{won}`, UIKit.PINK
		onClick = function()
			Remotes.get("Gacha"):FireServer("open", tierId)
		end
	elseif tier.cost then
		local afford = (d.coins or 0) >= tier.cost
		btnText, btnColor = `💰{Format.abbrev(tier.cost)}`, if afford then UIKit.GREEN else UIKit.GREY
		onClick = function()
			if not afford then
				Sound.play("UIBack", { jitter = 0 })
				UI.toast(`Need 💰{Format.abbrev(tier.cost)} for a {tier.name}`, "error")
				return
			end
			Remotes.get("Gacha"):FireServer("open", tierId)
		end
	else
		local product = Config.Monetization.Capsules[tier.product]
		btnText, btnColor = if product and product.id ~= 0 then `R$ {product.price}` else "Soon", UIKit.PURPLE
		onClick = function()
			Remotes.get("Gacha"):FireServer("robux", tierId)
		end
	end
	local caption, btnIcon = btnText, nil
	local price = string.match(btnText, "^💰(.+)$")
	if price then
		caption, btnIcon = price, UIKit.ART.coin
	end
	local b = UIKit.button(f, {
		name = "Open",
		size = UDim2.fromOffset(124, 58),
		pos = UDim2.new(1, -12, 0, 14),
		anchor = Vector2.new(1, 0),
		color = btnColor,
		text = caption,
		icon = btnIcon,
		layout = "row",
		onClick = onClick,
	})
	b.ZIndex = 5
	if not tier.cost and (g.bank or 0) > 0 then
		local saved = UIKit.button(f, {
			name = "Saved",
			size = UDim2.fromOffset(124, 40),
			pos = UDim2.new(1, -12, 0, 76),
			anchor = Vector2.new(1, 0),
			color = UIKit.PINK,
			text = `Open saved ×{g.bank}`,
			onClick = function()
				Remotes.get("Gacha"):FireServer("banked", tierId)
			end,
		})
		saved.ZIndex = 5
	end
end

local function fill()
	for _, c in list:GetChildren() do
		if c:IsA("Frame") then
			c:Destroy()
		end
	end
	local d = State.data or {}
	UIKit.header(list, 1, `Every capsule hatches a brand-new Pep onto a free pad in your Lab ✨`, Color3.fromRGB(255, 224, 240))
	local order = 2
	local restricted = d.policy == nil or d.policy.paidRandomRestricted ~= false
	for _, id in C.order do
		local tier = C.tiers[id]
		if tier.product and restricted then
			continue -- paid random items: hidden where they aren't allowed
		end
		capsuleCard(id, order)
		order += 1
	end
	UIKit.header(list, order, `Capsules opened: {(d.gacha and d.gacha.opened) or 0}  ·  Odds are per capsule; pity resets on a hit.`, Color3.fromRGB(236, 230, 246))
end

-- ---------------------------------------------------------------- the reveal
local revealing = false
local skip = false

local function sleep(t: number)
	local untilT = os.clock() + t
	while os.clock() < untilT and not skip do
		task.wait()
	end
end

local function tween(inst: Instance, t: number, props: { [string]: any }, style: Enum.EasingStyle?, dir: Enum.EasingDirection?): Tween
	local tw = TweenService:Create(inst, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

local fxFolder: Folder

-- a capsule model from Art.Capsule, tinted for the tier
local function makeCapsule(tier: any): (Model?, { BasePart }, { BasePart })
	local art = ReplicatedStorage:FindFirstChild("Art")
	local kit = art and art:FindFirstChild("Capsule")
	local origin = kit and kit:FindFirstChild("Pivot_Origin") :: BasePart?
	if not kit or not origin then
		return nil, {}, {}
	end
	local m = Instance.new("Model")
	m.Name = "Capsule"
	local top, bot = {}, {}
	local base = CFrame.new(origin.Position)
	for _, t in kit:GetChildren() do
		if not t:IsA("BasePart") or t.Name == "Pivot_Origin" then
			continue
		end
		local half, colour = string.match(t.Name, "^(%w+)_(%w+)$")
		local p = t:Clone()
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CFrame = base:ToObjectSpace(t.CFrame)
		if colour == "Glass" then
			p.Material = Enum.Material.Glass
			p.Color = tier.color:Lerp(Color3.new(1, 1, 1), 0.55)
			p.Transparency = 0.35
		elseif colour == "Shell" then
			p.Color = tier.color
			p.Material = Enum.Material.SmoothPlastic
		elseif colour == "Gold" then
			p.Color = Color3.fromRGB(245, 196, 84)
			p.Reflectance = 0.2
		else
			p.Color = Color3.new(1, 1, 1)
		end
		p:SetAttribute("Rest", p.CFrame)
		p.Parent = m
		table.insert(if half == "Top" then top else bot, p)
	end
	local pivot = Instance.new("Part")
	pivot.Name = "Core"
	pivot.Anchored = true
	pivot.CanCollide = false
	pivot.CanQuery = false
	pivot.Transparency = 1
	pivot.Size = Vector3.one * 0.2
	pivot.CFrame = CFrame.identity
	pivot.Parent = m
	m.PrimaryPart = pivot
	m.Parent = fxFolder
	return m, top, bot
end

local function billboard(at: Vector3, image: string, studs: number, color: Color3, alpha: number): (Part, ImageLabel, BillboardGui)
	local anchor = Instance.new("Part")
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one * 0.2
	anchor.CFrame = CFrame.new(at)
	anchor.Parent = fxFolder
	local bb = new("BillboardGui", { Size = UDim2.fromScale(studs, studs), LightInfluence = 0, AlwaysOnTop = false, Brightness = 2 }, anchor)
	local img = new("ImageLabel", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Image = image, ImageColor3 = color, ImageTransparency = alpha }, bb)
	return anchor, img, bb
end

local function emitter(at: Vector3, texture: string, color: Color3, count: number, opts: any?): Part
	local o = opts or {}
	local anchor = Instance.new("Part")
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one * 0.2
	anchor.CFrame = CFrame.new(at)
	anchor.Parent = fxFolder
	local e = new("ParticleEmitter", {
		Texture = texture,
		Color = ColorSequence.new(color),
		Size = o.size or NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 0) }),
		Lifetime = o.lifetime or NumberRange.new(0.6, 1.1),
		Speed = o.speed or NumberRange.new(10, 18),
		SpreadAngle = Vector2.new(180, 180),
		Drag = o.drag or 3,
		LightEmission = 1,
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-120, 120),
		Rate = 0,
	}, anchor)
	e:Emit(count)
	task.delay(3, function()
		anchor:Destroy()
	end)
	return anchor
end

-- screen veil for the flash and the banner
local flash: Frame
local banner: Frame
local bannerTitle: TextLabel
local bannerName: TextLabel
local bannerSub: TextLabel
local skipHint: TextLabel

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

local function reveal(d: any)
	if revealing then
		return
	end
	local tier = C.tiers[d.tier]
	local pep = d.pep
	local rarity: number = pep.rarity
	local rr = Config.Rarities[rarity]
	local tray, chute, globe = pivotOf("Tray"), pivotOf("Chute"), pivotOf("Rings")
	if not tier or not tray or not chute or not globe then
		UI.banner(`🧪 {PepMath.displayName(pep)}!`, rr.color, 3)
		return
	end
	revealing = true
	skip = false
	panel.Visible = false
	setControls(false)
	local cam = Workspace.CurrentCamera
	local oldType = cam.CameraType
	local front = standRot.LookVector
	local right = standRot.RightVector
	-- the reveal point floats in front of the machine at eye level
	local R = tray + front * 3.2 + Vector3.new(0, 3.4, 0)
	cam.CameraType = Enum.CameraType.Scriptable
	local shot = CFrame.lookAt(R + front * 7.5 + Vector3.new(0, 0.9, 0) - right * 1.4, R:Lerp(globe, 0.3) - Vector3.new(0, 0.5, 0))
	tween(cam, 0.7, { CFrame = shot }, Enum.EasingStyle.Sine)
	skipHint.Visible = true
	skipHint.Text = "Tap to skip ⏩"

	-- 1) Posy zaps the machine; it hums, cranks and churns
	if posy then
		playGesture(posy, ZAP)
		say(posy, if rarity >= 5 then "Ooh, the needle's going wild!" else "Activating the Capsule Reactor! ✨")
	end
	Sound.play("WeatherChime", { jitter = 0, volume = 0.6 })
	local stop = false
	task.spawn(function()
		local t0 = os.clock()
		while not stop do
			spinBoost = math.min(1, (os.clock() - t0) / 0.4)
			task.wait()
		end
		while spinBoost > 0 do
			spinBoost = math.max(0, spinBoost - 0.05)
			task.wait()
		end
	end)
	if posy and posy.crystal then
		emitter(posy.crystal.Position, C.fx.flare, Color3.fromRGB(255, 170, 225), 10, { speed = NumberRange.new(3, 6) })
	end
	for i = 1, 6 do
		task.delay(i * 0.13, function()
			Sound.play("TugTap", { jitter = 0, step = i, volume = 0.35 })
		end)
	end
	sleep(1.0)
	stop = true

	-- 2) a capsule pops out of the chute and bounces into the tray
	local cap, top, bot = makeCapsule(tier)
	if not cap then
		revealing = false
		setControls(true)
		cam.CameraType = oldType
		return
	end
	local SMALL = 0.42
	cap:ScaleTo(SMALL)
	local spinY = 0
	local capCf = CFrame.new(chute)
	local function placeCap(cf: CFrame)
		cap:PivotTo(cf)
	end
	placeCap(capCf)
	Sound.play("Poof", { jitter = 0 })
	local t0 = os.clock()
	local hop = 0.55
	while os.clock() - t0 < hop and not skip do
		local k = (os.clock() - t0) / hop
		local p = chute:Lerp(tray + Vector3.new(0, SMALL, 0), k) + Vector3.new(0, 1.3 * math.sin(k * math.pi), 0)
		placeCap(CFrame.new(p) * CFrame.Angles(k * 6, 0, k * 3))
		task.wait()
	end
	Sound.play("BankThunk", { jitter = 0, volume = 0.5 })
	Feel.burst(tray, 10, { color = ColorSequence.new(tier.color), speed = NumberRange.new(4, 8), lifetime = NumberRange.new(0.3, 0.5) })
	sleep(0.35)

	-- 3) it floats up to eye level, growing, with a glow and slow rays behind it
	local light = new("PointLight", { Color = Color3.new(1, 1, 1), Brightness = 0, Range = 10 }, cap.PrimaryPart)
	local raysAnchor, rays = billboard(R - front * 0.8, C.fx.rays, 9, Color3.new(1, 1, 1), 1)
	t0 = os.clock()
	local rise = 0.7
	local BIG = 1.15
	while os.clock() - t0 < rise and not skip do
		local k = math.clamp((os.clock() - t0) / rise, 0, 1)
		local e = 1 - (1 - k) ^ 3
		cap:ScaleTo(SMALL + (BIG - SMALL) * e)
		spinY += 0.12
		placeCap(CFrame.new(tray:Lerp(R, e)) * CFrame.Angles(0, spinY, 0))
		rays.ImageTransparency = 1 - 0.6 * e
		light.Brightness = 1.0 * e
		task.wait()
	end
	cap:ScaleTo(BIG)
	Sound.play("GiftOpen", { jitter = 0, volume = 0.5 })

	-- 4) three shakes, each stronger; the glow teases its way up to the rarity colour
	local tease = { Color3.new(1, 1, 1), Config.Rarities[math.max(1, rarity - 1)].color, rr.color }
	local shakes = if rarity >= 5 then 4 else 3
	for s = 1, shakes do
		if skip then
			break
		end
		local col = tease[math.min(s, #tease)]
		if s == shakes then
			col = rr.color
		end
		tween(light, 0.2, { Color = col, Brightness = 0.8 + 0.4 * s })
		tween(rays, 0.2, { ImageColor3 = col, ImageTransparency = 0.45 - 0.08 * s })
		Sound.play("PepSqueak", { jitter = 0, step = s * 3, volume = 0.6 })
		local st = os.clock()
		local len = 0.32
		while os.clock() - st < len and not skip do
			local k = (os.clock() - st) / len
			local wob = math.sin(k * math.pi * 6) * (0.18 + 0.08 * s) * (1 - k)
			spinY += 0.02
			placeCap(CFrame.new(R) * CFrame.Angles(0, spinY, wob))
			rays.Rotation += 2
			task.wait()
		end
		sleep(0.18)
	end

	-- 5) CRACK! halves fly apart, flash, shockwave, hex burst, flare
	skip = false
	local capPivot = cap:GetPivot()
	for _, p in top do
		local from = p.CFrame
		tween(p, 0.6, { CFrame = from + Vector3.new(0, 4, 0) + front * 1.5, Transparency = 1 }, Enum.EasingStyle.Quad)
	end
	for _, p in bot do
		local from = p.CFrame
		tween(p, 0.6, { CFrame = from - Vector3.new(0, 3, 0) + front * 1.0, Transparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	end
	flash.Visible = true
	flash.BackgroundColor3 = rr.color:Lerp(Color3.new(1, 1, 1), 0.6)
	flash.BackgroundTransparency = 0.05
	tween(flash, 0.5, { BackgroundTransparency = 1 })
	task.delay(0.55, function()
		flash.Visible = false
	end)
	local ringAnchor, ring, ringBb = billboard(capPivot.Position, C.fx.ring, 2, rr.color, 0)
	tween(ringBb, 0.6, { Size = UDim2.fromScale(16, 16) })
	tween(ring, 0.6, { ImageTransparency = 1 })
	local _, flare = billboard(capPivot.Position + front * 0.5, C.fx.flare, 10, rr.color:Lerp(Color3.new(1, 1, 1), 0.4), 0)
	tween(flare, 0.8, { ImageTransparency = 1, Rotation = 45 })
	emitter(capPivot.Position, C.fx.hex, rr.color, 14 + rarity * 3, { size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.0), NumberSequenceKeypoint.new(1, 0) }), speed = NumberRange.new(12, 22) })
	emitter(capPivot.Position, C.fx.flare, Color3.new(1, 1, 1), 18, { size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 0) }), speed = NumberRange.new(6, 14) })
	if rarity >= 4 then
		Feel.confetti(capPivot.Position + Vector3.new(0, 1, 0), 30 + rarity * 8)
	end
	if Feel.fovPulse then
		Feel.fovPulse(-6, 0.35)
	end
	Sound.play("ConfettiPop", { jitter = 0 })
	Sound.chord("FoldFanfare", math.min(12, (rarity - 1) * 2))
	if rarity >= 6 then
		Sound.play("StingRainbow", { jitter = 0 })
	elseif pep.golden then
		Sound.play("StingGolden", { jitter = 0 })
	end
	Sound.duck(2.5)
	task.delay(0.7, function()
		cap:Destroy()
		ringAnchor:Destroy()
	end)

	-- 6) the Pep appears, spinning on the rays, with its banner
	local model = PepBuilder.build(pep)
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
		end
	end
	model.Parent = fxFolder
	local size = model:GetExtentsSize()
	local fit = math.clamp(3.2 / math.max(size.X, size.Y, size.Z, 0.5), 0.4, 2.5)
	model:ScaleTo(0.05)
	local center = R
	model:PivotTo(CFrame.lookAt(center, center + front))
	tween(rays, 0.4, { ImageColor3 = rr.color, ImageTransparency = 0.25 })
	local _, rays2 = billboard(R - front * 1.0, C.fx.rays, 13, rr.color:Lerp(Color3.new(1, 1, 1), 0.5), 0.55)
	local ok = true
	task.spawn(function()
		local st = os.clock()
		while ok and model.Parent do
			local k = math.clamp((os.clock() - st) / 0.45, 0, 1)
			-- Back easing: overshoot a little, then settle
			local c1 = 1.70158
			local e = 1 + (c1 + 1) * (k - 1) ^ 3 + c1 * (k - 1) ^ 2
			model:ScaleTo(math.max(0.05, fit * e))
			local yaw = (os.clock() - st) * 1.2
			model:PivotTo(CFrame.new(center + Vector3.new(0, 0.15 * math.sin(os.clock() * 2), 0)) * CFrame.lookAt(Vector3.zero, front) * CFrame.Angles(0, yaw, 0))
			rays.Rotation += 0.6
			rays2.Rotation -= 0.35
			task.wait()
		end
	end)
	if posy then
		playGesture(posy, if rarity >= 4 then CHEER else TALK)
		say(posy, if rarity >= 6 then "INCREDIBLE! A discovery for the textbooks!" elseif rarity >= 4 then "Wonderful! What a specimen ♡" else "A lovely little Pep! Take good care of it.")
	end
	bannerTitle.Text = string.upper(rr.name) .. "!"
	bannerTitle.TextColor3 = rr.color
	bannerName.Text = PepMath.displayName(pep)
	local extras = {}
	if pep.golden then
		table.insert(extras, "🌟 GOLDEN!")
	end
	if pep.mut then
		local m = PepMath.mutation(pep.mut)
		table.insert(extras, `{if m and m.icon then m.icon else "✨"} {if m and m.name then m.name else pep.mut} coat!`)
	end
	if d.pityHit then
		table.insert(extras, "💫 Pity guarantee!")
	end
	table.insert(extras, `Sent to pad {d.pad} in your Lab 🏠`)
	bannerSub.Text = table.concat(extras, "  ·  ")
	banner.Visible = true
	local bs = banner:FindFirstChildOfClass("UIScale") :: UIScale
	bs.Scale = 0.3
	UIKit.tweenScale(bs, 1, 0.4, Enum.EasingStyle.Back)
	skipHint.Text = "Tap to continue"
	skip = false
	sleep(if rarity >= 5 then 6 else 4.5)

	-- back to the game
	ok = false
	banner.Visible = false
	skipHint.Visible = false
	tween(rays, 0.3, { ImageTransparency = 1 })
	tween(rays2, 0.3, { ImageTransparency = 1 })
	task.delay(0.35, function()
		model:Destroy()
		raysAnchor:Destroy()
		for _, c in fxFolder:GetChildren() do
			c:Destroy()
		end
	end)
	cam.CameraType = oldType
	setControls(true)
	revealing = false
	if State.data and State.data.gacha and (State.data.gacha.bank or 0) > 0 then
		UI.toast(`🔮 You still have {State.data.gacha.bank} saved Prism Capsule(s)!`, "good")
	end
end

-- other players see the machine run and a capsule pop
local function onCrank(d: any)
	if d.userId == me.UserId then
		return
	end
	if posy then
		playGesture(posy, ZAP)
	end
	spinBoost = 1
	task.delay(1.2, function()
		spinBoost = 0
	end)
	local tray = pivotOf("Tray")
	local tier = C.tiers[d.tier]
	if tray and tier then
		task.delay(1.0, function()
			emitter(tray + Vector3.new(0, 1, 0), C.fx.flare, tier.color, 12, { speed = NumberRange.new(4, 9) })
		end)
	end
end

local function buildUI()
	gui = new("ScreenGui", {
		Name = "CapsuleUI",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 7,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, me:WaitForChild("PlayerGui"))
	panel, list = UIKit.panel(gui, "CapsulePanel", "🧪 Posy's Capsule Lab")
	new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, list)
	flash = new("Frame", { Name = "Flash", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 40 }, gui)
	banner = new("Frame", {
		Name = "Reveal",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -40),
		Size = UDim2.new(0.9, 0, 0, 150),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 30,
	}, gui)
	new("UISizeConstraint", { MaxSize = Vector2.new(620, 150) }, banner)
	new("UIScale", { Scale = 1 }, banner)
	bannerTitle = UIKit.label(banner, { Size = UDim2.new(1, 0, 0, 64), Text = "", ZIndex = 31 })
	UIKit.outline(bannerTitle, Color3.new(1, 1, 1), 4)
	bannerName = UIKit.label(banner, { Size = UDim2.new(1, 0, 0, 40), Position = UDim2.fromOffset(0, 64), Text = "", TextColor3 = Color3.new(1, 1, 1), ZIndex = 31 })
	UIKit.outline(bannerName, UIKit.INK, 3)
	bannerSub = UIKit.label(banner, { Size = UDim2.new(1, 0, 0, 28), Position = UDim2.fromOffset(0, 108), Text = "", TextColor3 = Color3.fromRGB(255, 240, 200), ZIndex = 31 })
	UIKit.outline(bannerSub, UIKit.INK, 2.5)
	skipHint = UIKit.label(gui, {
		Name = "SkipHint",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 172),
		Size = UDim2.fromOffset(260, 30),
		Text = "",
		TextColor3 = Color3.new(1, 1, 1),
		Visible = false,
		ZIndex = 32,
	})
	UIKit.outline(skipHint, UIKit.INK, 2)
	-- any tap / click during the reveal skips ahead
	local catcher = new("TextButton", {
		Name = "TapCatcher",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		Visible = false,
		ZIndex = 29,
	}, gui)
	catcher.Activated:Connect(function()
		skip = true
	end)
	skipHint:GetPropertyChangedSignal("Visible"):Connect(function()
		catcher.Visible = skipHint.Visible
	end)
	ContextActionService:BindAction("GachaSkip", function(_, inputState)
		if revealing and inputState == Enum.UserInputState.Begin then
			skip = true
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.Space, Enum.KeyCode.Return, Enum.KeyCode.ButtonA)
end

function GachaController.init(sound: any, feel: any, ui: any)
	Sound = sound
	Feel = feel
	UI = ui
end

function GachaController.start()
	fxFolder = Instance.new("Folder")
	fxFolder.Name = "CapsuleFx"
	fxFolder.Parent = Workspace
	buildUI()
	task.spawn(function()
		local folder = Workspace:WaitForChild("CapsuleLab", 60)
		local keeper = folder and folder:WaitForChild("Posy", 30)
		local st = folder and folder:WaitForChild("Stand", 30)
		if st and st:IsA("Model") then
			collect(st)
		end
		if keeper and keeper:IsA("Model") then
			attach(keeper)
		end
	end)
	Remotes.get("Fx").OnClientEvent:Connect(function(kind: string, d: any)
		if type(d) ~= "table" then
			return
		end
		if kind == "GachaMenu" then
			fill()
			panel.Visible = true
			Sound.play("UIClick", { jitter = 0 })
		elseif kind == "PosyTalk" and posy then
			playGesture(posy, TALK)
			say(posy, if d.kind == "full" then C.fullLine elseif d.kind == "carry" then C.carryLine else C.lines[math.random(1, #C.lines)])
		elseif kind == "GachaCrank" then
			onCrank(d)
		end
	end)
	Remotes.get("Gacha").OnClientEvent:Connect(function(kind: string, d: any)
		if kind == "result" and type(d) == "table" and type(d.pep) == "table" then
			task.spawn(reveal, d)
		end
	end)
	State.changed:Connect(function()
		if panel.Visible then
			fill()
		end
	end)
	RunService.Heartbeat:Connect(function()
		-- walking away closes the shop
		if panel.Visible and posy then
			local root = State.rootPart()
			if not root or (root.Position - posy.root.Position).Magnitude > C.talkRange + 10 then
				panel.Visible = false
			end
		end
	end)
	RunService.RenderStepped:Connect(function(dt)
		local now = os.clock()
		local cam = Workspace.CurrentCamera
		local camPos = if cam then cam.CFrame.Position else Vector3.zero
		local ok, err = pcall(function()
			if posy and (camPos - posy.root.Position).Magnitude < 260 then
				stepPosy(posy, dt, now)
			end
			if stand and (camPos - C.standAt).Magnitude < 300 then
				stepStand(dt, now)
			end
		end)
		if not ok then
			warn("[GachaController]", err)
		end
	end)
end

return GachaController
