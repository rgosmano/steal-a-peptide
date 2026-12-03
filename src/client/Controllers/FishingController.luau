--!strict
-- FishingController: Finn the Pinktide Fisherman, his shop, and fishing at the Pinktide Pond.
--   Finn     dressed from ReplicatedStorage.Art.Fisher (tools/blender/fisher_kit.py) with KitRig: his rod
--            on his shoulder, breathing, tipping his hat, shading his eyes to look out to sea, checking
--            his tackle pouch, waving hello, pointing the way to the pond. His fish wind-chime sways.
--   Shop     a panel of the four rods with their exact catch odds, bite speed, reel power, coat and
--            golden chances; buy / pick, and "Go fishing!".
--   Pond     ripples drift, lily pads bob, Pep silhouettes swim under the water and now and then one
--            leaps out with a splash.
--   Fishing  tap the water to cast: your arm whips, the bobber arcs out on its line and plops in.
--            A bite dunks it with a "!" and starts the reel game: hold to push the green zone, keep
--            the Pep inside it to reel in, let go to drift back. Win: the Pep bursts out of the water
--            in an arc, spinning on god rays over your head, with a rarity banner, confetti and a
--            fanfare. Everyone nearby sees your cast, bite, catch or the one that got away.
local ContextActionService = game:GetService("ContextActionService")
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
local PepMath = require(Shared.Util.PepMath)
local Remotes = require(Shared.Util.Remotes)
local State = require(script.Parent.Parent.State)
local KitRig = require(script.Parent.KitRig)
local UIKit = require(script.Parent.UIKit)

local FishingController = {}
local Sound: any
local Feel: any
local UI: any
local me = Players.LocalPlayer
local C = Config.Fishing
local GFX = Config.Gacha.fx -- flare / rays / ring / hex textures
local new = UIKit.new
local origin = CFrame.new(C.origin)
local TOOL_NAME = "Fishing Rod"

type Pose = KitRig.Pose

local function A(x: number, y: number?, z: number?): CFrame
	return CFrame.Angles(x, y or 0, z or 0)
end

local function tween(inst: Instance, t: number, props: { [string]: any }, style: Enum.EasingStyle?, dir: Enum.EasingDirection?): Tween
	local tw = TweenService:Create(inst, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

local fxFolder: Folder

local function anchorPart(at: Vector3): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.one * 0.2
	p.CFrame = CFrame.new(at)
	p.Parent = fxFolder
	return p
end

local function billboard(at: Vector3, image: string, studs: number, color: Color3, alpha: number): (Part, ImageLabel, BillboardGui)
	local anchor = anchorPart(at)
	local bb = new("BillboardGui", { Size = UDim2.fromScale(studs, studs), LightInfluence = 0, Brightness = 2 }, anchor)
	local img = new("ImageLabel", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Image = image, ImageColor3 = color, ImageTransparency = alpha }, bb)
	return anchor, img, bb
end

-- a splash where something hits the water: droplets, a foam ring spreading flat on the surface
local function splash(at: Vector3, big: number)
	local surface = Vector3.new(at.X, origin.Y + C.waterY + 0.05, at.Z)
	Feel.burst(surface, math.floor(8 + 10 * big), {
		texture = C.fx.splash,
		color = ColorSequence.new(Color3.fromRGB(235, 252, 255)),
		size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5 + 0.4 * big), NumberSequenceKeypoint.new(1, 0.1) }),
		speed = NumberRange.new(6 + 4 * big, 11 + 6 * big),
		lifetime = NumberRange.new(0.45, 0.8),
		accel = Vector3.new(0, -40, 0),
		spread = Vector2.new(35, 35),
		light = 0.3,
	})
	local ring = anchorPart(surface)
	ring.Size = Vector3.new(0.6, 0.05, 0.6)
	local d = new("Decal", { Texture = C.fx.ripple, Face = Enum.NormalId.Top, Color3 = Color3.new(1, 1, 1), Transparency = 0.1 }, ring)
	local grow = 5 + 6 * big
	tween(ring, 0.9, { Size = Vector3.new(grow, 0.05, grow) }, Enum.EasingStyle.Quad)
	tween(d, 0.9, { Transparency = 1 })
	task.delay(1, function()
		ring:Destroy()
	end)
end

-- ================================================================ Finn
local COLORS: { [string]: Color3 } = {
	Skin = Color3.fromRGB(255, 222, 204),
	Hair = Color3.fromRGB(246, 140, 186),
	Eye = Color3.fromRGB(236, 172, 60),
	Dark = Color3.fromRGB(70, 40, 50),
	Shut = Color3.fromRGB(70, 40, 50),
	White = Color3.fromRGB(255, 255, 255),
	Mouth = Color3.fromRGB(200, 80, 100),
	Teeth = Color3.fromRGB(255, 255, 255),
	Blush = Color3.fromRGB(255, 176, 196),
	Freckle = Color3.fromRGB(214, 140, 120),
	Gold = Color3.fromRGB(240, 192, 82),
	Gem = Color3.fromRGB(255, 120, 190),
	Hat = Color3.fromRGB(255, 244, 222),
	Yellow = Color3.fromRGB(255, 212, 90),
	Ribbon = Color3.fromRGB(245, 120, 170),
	Flower = Color3.fromRGB(255, 120, 170),
	Shell = Color3.fromRGB(255, 232, 216),
	Cream = Color3.fromRGB(255, 246, 232),
	Pink = Color3.fromRGB(240, 120, 172),
	Leather = Color3.fromRGB(150, 98, 72),
	Brown = Color3.fromRGB(128, 82, 62),
	Rope = Color3.fromRGB(220, 200, 160),
	Glass = Color3.fromRGB(150, 220, 240),
	Glove = Color3.fromRGB(216, 96, 140),
	Plank = Color3.fromRGB(196, 150, 110),
	Wood = Color3.fromRGB(170, 120, 86),
	Water = Color3.fromRGB(130, 210, 230),
	Glow = Color3.fromRGB(255, 220, 140),
	Sky = Color3.fromRGB(130, 200, 255),
	Leaf = Color3.fromRGB(120, 190, 100),
}
local ORDER = { "Hips", "Torso", "Head", "ArmUL", "ArmLL", "ArmUR", "ArmLR", "Rod", "LegUL", "LegLL", "LegUR", "LegLR" }
local PARENT: { [string]: string } = {
	Torso = "Hips",
	Head = "Torso",
	ArmUL = "Torso",
	ArmLL = "ArmUL",
	ArmUR = "Torso",
	ArmLR = "ArmUR",
	Rod = "ArmLR",
	LegUL = "Hips",
	LegLL = "LegUL",
	LegUR = "Hips",
	LegLR = "LegUR",
}
local OPEN_EYES = { "Eye", "Dark", "White" }

-- His right is +X in Roblox space (a +Z turn lifts the right arm out, -Z the left); +X swings a hanging
-- limb forward. At rest his rod stands upright in his right hand. Here his hand holds it in front of his
-- chest and it leans up, back and out over his right shoulder (ROD_LEAN, in his own frame), clear of
-- his head and hat brim. The Rod bone's turn is whatever is left after the arm's.
local ROD_LEAN = Vector3.new(0.3, 0.7, 0.65).Unit
local SHOULDER = { ArmUR = A(0.45, 0, 0.18), ArmLR = A(1.35, 0, -0.1), Rod = CFrame.identity }
SHOULDER.Rod = (SHOULDER.ArmUR * SHOULDER.ArmLR):Inverse() * CFrame.fromMatrix(Vector3.zero, ROD_LEAN:Cross(Vector3.zAxis).Unit, ROD_LEAN)

local function base(t: number): (Pose, Vector3)
	local sway = math.sin(t * 0.8)
	return {
		Hips = A(0, 0.06 * sway, 0.02 * math.sin(t * 0.9)),
		Torso = A(0.02 * math.sin(t * 1.7), 0, 0),
		Head = A(0.02, 0.12 * math.sin(t * 0.35), 0.05 * math.sin(t * 0.5)),
		ArmUL = A(0.12, 0, -0.12 - 0.02 * math.sin(t * 1.7)),
		ArmLL = A(0.25, 0, 0),
		ArmUR = SHOULDER.ArmUR,
		ArmLR = SHOULDER.ArmLR,
		Rod = SHOULDER.Rod * A(0.03 * math.sin(t * 1.1), 0, 0),
		LegUL = A(0, 0, -0.03),
		LegUR = A(0, 0, 0.04),
	}, Vector3.new(0, 0.02 * math.sin(t * 1.7), 0)
end

type Gesture = { name: string, length: number, happy: boolean?, pose: (number) -> (Pose, Vector3) }

local function ease(k: number, len: number, inT: number, outT: number): number
	local up = math.sin(math.min(k / inT, 1) * math.pi / 2)
	local down = 1 - math.clamp((k - (len - outT)) / outT, 0, 1)
	return up * down
end

local GESTURES: { Gesture } = {
	{
		-- tips his sun hat with his free hand
		name = "hat",
		length = 1.8,
		happy = true,
		pose = function(k)
			local u = ease(k, 1.8, 0.4, 0.5)
			return {
				Head = A(0.12 * u, 0, -0.08 * u),
				ArmUL = A(0.4 + 2.3 * u, 0, -0.25 - 0.3 * u),
				ArmLL = A(0.25 + 1.5 * u),
			}, Vector3.zero
		end,
	},
	{
		-- shades his eyes and looks far out over the water
		name = "look",
		length = 3.2,
		pose = function(k)
			local u = ease(k, 3.2, 0.5, 0.6)
			return {
				Torso = A(-0.05 * u, -0.35 * u, 0),
				Head = A(-0.15 * u, -0.45 * u + 0.15 * u * math.sin(k * 1.5), 0),
				ArmUL = A(0.3 + 1.9 * u, 0, -0.15 - 0.45 * u),
				ArmLL = A(0.25 + 1.9 * u),
			}, Vector3.zero
		end,
	},
	{
		-- peeks into his tackle pouch and gives it a pat
		name = "tackle",
		length = 2.4,
		pose = function(k)
			local u = ease(k, 2.4, 0.4, 0.5)
			local pat = if k > 0.8 and k < 1.8 then 0.12 * math.abs(math.sin(k * 10)) else 0
			return {
				Torso = A(0.18 * u, 0.2 * u, 0),
				Head = A(0.45 * u, 0.2 * u, 0),
				ArmUL = A(0.35 * u - pat, 0, -0.2 * u),
				ArmLL = A(0.25 + 1.0 * u),
			}, Vector3.zero
		end,
	},
	{
		-- a big lazy stretch, rod and all
		name = "stretch",
		length = 2.6,
		happy = true,
		pose = function(k)
			local u = ease(k, 2.6, 0.6, 0.6)
			return {
				Torso = A(-0.12 * u, 0, 0),
				Head = A(-0.25 * u, 0, 0),
				ArmUL = A(2.8 * u, 0, -0.2 * u),
				ArmLL = A(0.2),
				ArmUR = SHOULDER.ArmUR:Lerp(A(2.6, 0, 0.2), u),
				ArmLR = SHOULDER.ArmLR:Lerp(A(0.2), u),
				Rod = SHOULDER.Rod:Lerp(A(-2.6), u), -- arm overhead: the rod stays pointing up
			}, Vector3.new(0, 0.06 * u, 0)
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
			Torso = A(-0.05, -0.12, 0),
			Head = A(-0.05, -0.1, -0.12),
			ArmUL = A(0.3, 0, -2.5),
			ArmLL = A(0.3 + 0.35 * w, 0, 0),
		}, Vector3.new(0, 0.05 * math.abs(math.sin(k * 5)), 0)
	end,
}

local TALK: Gesture = {
	name = "talk",
	length = 3.2,
	pose = function(k)
		return {
			Torso = A(0.03 * math.sin(k * 5), 0.08 * math.sin(k * 3), 0),
			Head = A(0.04, 0.12 * math.sin(k * 2.5), -0.08),
			ArmUL = A(0.8 + 0.25 * math.sin(k * 6), 0, -0.35),
			ArmLL = A(1.0 + 0.25 * math.sin(k * 7)),
		}, Vector3.zero
	end,
}

-- points the way: "To the pond!" with a flourish of his rod
local POINT: Gesture = {
	name = "point",
	length = 2.4,
	happy = true,
	pose = function(k)
		local u = ease(k, 2.4, 0.3, 0.4)
		local flick = math.sin(math.clamp((k - 0.9) / 0.6, 0, 1) * math.pi)
		return {
			Torso = A(-0.06, -0.2 * u, 0),
			Head = A(-0.1 * u, -0.3 * u, 0),
			ArmUL = A(1.4 * u, -0.3 * u, -0.9 * u),
			ArmLL = A(0.1),
			ArmUR = SHOULDER.ArmUR * A(0.25 * flick, 0, 0),
			Rod = SHOULDER.Rod * A(-0.35 * flick, 0, 0),
		}, Vector3.new(0, 0.05 * flick, 0)
	end,
}

local CHEER: Gesture = {
	name = "cheer",
	length = 2.2,
	happy = true,
	pose = function(k)
		local w = math.sin(k * 9)
		return {
			Torso = A(-0.12, 0, 0),
			Head = A(-0.2, 0, 0),
			ArmUL = A(2.3, 0, -0.3 - 0.2 * w),
			ArmLL = A(0.4),
			ArmUR = A(2.5, 0, 0.3 + 0.2 * w),
			ArmLR = A(0.2),
			Rod = A(-2.5), -- arm overhead: the rod held high, pointing up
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
}
local finn: Keeper? = nil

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
		Size = UDim2.fromOffset(260, 46),
		StudsOffset = Vector3.new(0, 4.6, 0),
		MaxDistance = 90,
		LightInfluence = 0,
		AlwaysOnTop = true,
	}, root)
	UIKit.label(tag, { Size = UDim2.fromScale(1, 0.6), Text = C.name, TextColor3 = Color3.fromRGB(240, 110, 170), TextStrokeColor3 = Color3.new(1, 1, 1), TextStrokeTransparency = 0 })
	UIKit.label(tag, { Size = UDim2.fromScale(1, 0.4), Position = UDim2.fromScale(0, 0.6), Text = `🎣 {C.title}`, TextColor3 = Color3.fromRGB(60, 150, 190), TextStrokeColor3 = Color3.new(1, 1, 1), TextStrokeTransparency = 0.2 })
	local bb = new("BillboardGui", {
		Name = "Speech",
		Size = UDim2.fromOffset(290, 88),
		StudsOffset = Vector3.new(0, 6.6, 0),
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

local function stepFinn(s: Keeper, dt: number, now: number)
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

local function attachFinn(keeper: Model)
	local root = keeper:WaitForChild("Root", 10)
	local art = ReplicatedStorage:FindFirstChild("Art")
	local kit = art and art:FindFirstChild("Fisher")
	if not root or not root:IsA("BasePart") or not kit or not kit:IsA("Model") or not kit:FindFirstChild("Pivot_Origin") then
		return
	end
	local rig = KitRig.build(kit, COLORS, ORDER, PARENT, function(colour: string): Enum.Material
		return if colour == "Gem" or colour == "Glass" then Enum.Material.Glass else Enum.Material.SmoothPlastic
	end)
	rig.model.Name = "FinnLook"
	rig.model.Parent = Workspace
	for _, p in rig.model:GetChildren() do
		if p:IsA("BasePart") then
			if p.Name == "Head_Eye" then
				p.Material = Enum.Material.Neon
			elseif string.match(p.Name, "_Glass$") then
				p.Transparency = 0.35
			end
		end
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
	}
	setShut(s, false)
	finn = s
	stepFinn(s, 0, os.clock())
end

-- the fish wind-chime on the stand's awning
type Chime = { parts: { BasePart }, rest: { CFrame }, pivot: CFrame }
local chime: Chime? = nil
local standAt: Vector3 = C.standAt

local function collectStand(model: Model)
	local pv = model:GetAttribute("PivotChime")
	local pivot = if typeof(pv) == "Vector3" then CFrame.new(pv) else nil
	local front = model:GetAttribute("Front")
	if typeof(front) == "Vector3" then
		standAt = model:GetPivot().Position
	end
	if not pivot then
		return
	end
	local parts, rest = {}, {}
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") and p:GetAttribute("Group") == "Chime" then
			table.insert(parts, p)
			table.insert(rest, pivot:ToObjectSpace(p.CFrame))
		end
	end
	if #parts > 0 then
		chime = { parts = parts, rest = rest, pivot = pivot }
	end
end

local function stepChime(now: number)
	local c = chime
	if not c then
		return
	end
	local m = CFrame.Angles(0.09 * math.sin(now * 1.3), now * 0.2, 0.07 * math.sin(now * 1.7 + 1))
	local cfs = table.create(#c.parts)
	for i, r in c.rest do
		cfs[i] = c.pivot * m * r
	end
	Workspace:BulkMoveTo(c.parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
end

-- ================================================================ the shop panel
local gui: ScreenGui
local panel: Frame
local list: ScrollingFrame

local function oddsLine(odds: { [number]: number }): string
	local bits = {}
	for r = 1, #Config.Rarities do
		local w = odds[r]
		if w then
			local rr = Config.Rarities[r]
			local hex = UIKit.shade(rr.color, 0.78):ToHex()
			local pct = if w >= 1 then string.format("%g", w) else string.format("%.1f", w)
			table.insert(bits, `<font color="#{hex}"><b>{rr.name}</b></font> {pct}%`)
		end
	end
	return table.concat(bits, "  ·  ")
end

local function rodCard(rodId: string, order: number)
	local rod = C.rods[rodId]
	local d = State.data or {}
	local fishing = d.fishing or { rods = { twig = true }, rod = "twig" }
	local owned = fishing.rods and fishing.rods[rodId] == true
	local equipped = fishing.rod == rodId
	local f: Frame = new("Frame", { Name = rodId, Size = UDim2.new(1, -8, 0, 176), BackgroundTransparency = 1, LayoutOrder = order, ZIndex = 7 }, list)
	local tint = rod.line
	local lip = UIKit.jellyBg(f, UIKit.ART.tile, UIKit.TILE_SLICE, UIKit.shade(tint, 0.85), 86 / 256, 1)
	lip.Size = UDim2.new(1, 0, 1, -4)
	lip.Position = UDim2.fromOffset(0, 4)
	local bg = UIKit.jellyBg(f, UIKit.ART.tile, UIKit.TILE_SLICE, Color3.new(1, 1, 1), 86 / 256, 2)
	bg.Size = UDim2.new(1, 0, 1, -4)
	UIKit.gradient(bg, Color3.new(1, 1, 1), tint:Lerp(Color3.new(1, 1, 1), 0.78))
	local well = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(96, 96), Position = UDim2.fromOffset(10, 12), ZIndex = 3 }, f)
	UIKit.burst(well, UDim2.fromScale(1.35, 1.35), tint, 3, 0.55)
	local icon = new("ImageLabel", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Image = rod.icon, ZIndex = 4 }, well)
	TweenService:Create(icon, TweenInfo.new(1.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Rotation = 7 }):Play()
	local title = UIKit.label(f, { Size = UDim2.new(1, -250, 0, 30), Position = UDim2.fromOffset(116, 8), Text = rod.name, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 4 })
	UIKit.outline(title, Color3.new(1, 1, 1), 2)
	UIKit.label(f, {
		Size = UDim2.new(1, -250, 0, 20),
		Position = UDim2.fromOffset(116, 38),
		Text = rod.desc or "",
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = UIKit.SOFT_INK,
		TextWrapped = true,
		ZIndex = 4,
	})
	local bite = `⏱️ Bites in {rod.bite[1]}–{rod.bite[2]}s  ·  🎯 Zone {math.floor(rod.zone * 100)}%  ·  💪 Reel {math.floor(rod.reel * 100)}%`
	UIKit.label(f, { Size = UDim2.new(1, -250, 0, 18), Position = UDim2.fromOffset(116, 62), Text = bite, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = UIKit.INK, ZIndex = 4 })
	local extras = `✨ Special coat {math.floor(rod.coat * 100)}%  ·  🌟 Golden {string.format("%g", rod.golden * 100)}%`
	UIKit.label(f, { Size = UDim2.new(1, -250, 0, 18), Position = UDim2.fromOffset(116, 84), Text = extras, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = UIKit.SOFT_INK, ZIndex = 4 })
	UIKit.label(f, {
		Size = UDim2.new(1, -24, 0, 40),
		Position = UDim2.fromOffset(12, 116),
		Text = "Catch odds: " .. oddsLine(rod.odds),
		RichText = true,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = UIKit.INK,
		ZIndex = 4,
	})
	local text: string, color: Color3, icon2: string? = "", UIKit.GREEN, nil
	if equipped then
		text, color = "In hand ✓", UIKit.GREY
	elseif owned then
		text, color = "Use", UIKit.BLUE
	elseif rod.cost <= 0 then
		text, color = "Free", UIKit.GREEN
	else
		local afford = (d.coins or 0) >= rod.cost
		text, color, icon2 = Format.abbrev(rod.cost), if afford then UIKit.GREEN else UIKit.GREY, UIKit.ART.coin
	end
	local b = UIKit.button(f, {
		name = "Buy",
		size = UDim2.fromOffset(124, 58),
		pos = UDim2.new(1, -12, 0, 14),
		anchor = Vector2.new(1, 0),
		color = color,
		text = text,
		icon = icon2,
		layout = "row",
		onClick = function()
			if equipped then
				return
			end
			if not owned and (d.coins or 0) < rod.cost then
				Sound.play("UIBack", { jitter = 0 })
				UI.toast(`Need 💰{Format.abbrev(rod.cost)} for the {rod.name}`, "error")
				return
			end
			Remotes.get("Fishing"):FireServer("buy", rodId)
		end,
	})
	b.ZIndex = 5
end

local function fill()
	for _, c in list:GetChildren() do
		if c:IsA("Frame") then
			c:Destroy()
		end
	end
	local d = State.data or {}
	local atPond = me:GetAttribute("AtPond") == true
	local top: Frame = new("Frame", { Name = "Go", Size = UDim2.new(1, -8, 0, 74), BackgroundTransparency = 1, LayoutOrder = 1, ZIndex = 7 }, list)
	if not atPond then
		local go = UIKit.button(top, {
			name = "GoFishing",
			size = UDim2.new(1, -20, 0, 62),
			pos = UDim2.new(0.5, 0, 0, 4),
			anchor = Vector2.new(0.5, 0),
			color = UIKit.BLUE,
			text = "Go fishing at the Pinktide Pond!",
			icon = C.rods.starlight.icon,
			layout = "row",
			onClick = function()
				panel.Visible = false
				Remotes.get("Fishing"):FireServer("go")
			end,
		})
		go.ZIndex = 8
	else
		UIKit.label(top, { Size = UDim2.new(1, 0, 1, 0), Text = "Pick a rod — it goes straight into your hands 🎣", TextColor3 = UIKit.INK, ZIndex = 8 })
	end
	UIKit.header(list, 2, `Every Pep you reel in hops onto a free pad in your Lab (sold for coins if it's full) ✨`, Color3.fromRGB(220, 240, 255))
	local order = 3
	for _, id in C.order do
		rodCard(id, order)
		order += 1
	end
	local best = (d.fishing and d.fishing.best) or 0
	local stats = (d.stats and d.stats.fishCaught) or 0
	local bestText = if best > 0 then `  ·  Best catch: {Config.Rarities[best].name}` else ""
	UIKit.header(list, order, `Peps caught: {stats}{bestText}  ·  Odds are per catch.`, Color3.fromRGB(236, 230, 246))
end

local function openMenu()
	fill()
	panel.Visible = true
	Sound.play("UIClick", { jitter = 0 })
end

-- ================================================================ the pond's life
type Swimmer = { model: Model, size: number, r: number, a: number, speed: number, depth: number, phase: number }
local pondFolder: Folder? = nil
local ripples: { Texture } = {}
local lily: { parts: { BasePart }, rest: { CFrame } } = { parts = {}, rest = {} }
local swimmers: { Swimmer } = {}
local nextLeap = os.clock() + 6

local function fakePep(rarity: number): any
	local r = Config.Rarities[rarity]
	local chain = math.random(r.chainMin, r.chainMax)
	local colors = {}
	for i = 1, chain do
		colors[i] = math.random(1, #Config.BeadColors)
	end
	return { id = "fx" .. math.random(1, 1e6), rarity = rarity, chain = chain, colors = colors, shape = "chain" }
end

local function freeze(model: Model)
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
		end
	end
end

local function fitScale(model: Model, studs: number)
	local size = model:GetExtentsSize()
	model:ScaleTo(math.clamp(studs / math.max(size.X, size.Y, size.Z, 0.5), 0.2, 3))
end

local function setupPond(folder: Folder)
	pondFolder = folder
	local rp = folder:WaitForChild("Ripple", 30)
	if rp then
		for _, t in rp:GetChildren() do
			if t:IsA("Texture") then
				table.insert(ripples, t)
			end
		end
	end
	local scene = folder:WaitForChild("Scene", 30)
	if scene then
		local pivot = origin
		for _, p in scene:GetChildren() do
			if p:IsA("BasePart") and p:GetAttribute("Group") == "Lily" then
				table.insert(lily.parts, p)
				table.insert(lily.rest, pivot:ToObjectSpace(p.CFrame))
			end
		end
	end
	-- Pep silhouettes gliding under the surface
	for i = 1, 6 do
		local m = PepBuilder.build(fakePep(math.random(1, 4)), true)
		freeze(m)
		fitScale(m, 2.2 + math.random() * 1.2)
		for _, p in m:GetDescendants() do
			if p:IsA("BasePart") then
				p.Transparency = math.max(p.Transparency, 0.45)
				p.CastShadow = false
			elseif p:IsA("Decal") or p:IsA("BillboardGui") or p:IsA("ParticleEmitter") then
				p:Destroy()
			end
		end
		m.Parent = fxFolder
		table.insert(swimmers, {
			model = m,
			size = 2,
			r = 5 + math.random() * (C.pondRadius - 9),
			a = math.random() * math.pi * 2,
			speed = (0.12 + math.random() * 0.16) * (if i % 2 == 0 then 1 else -1),
			depth = 1.1 + math.random() * 0.7,
			phase = math.random() * 10,
		})
	end
end

-- a Pep leaps out of the water and dives back in (scenery)
local function leap()
	local a = math.random() * math.pi * 2
	local r = 4 + math.random() * (C.pondRadius - 8)
	local from = origin * Vector3.new(r * math.cos(a), C.waterY - 0.4, r * math.sin(a))
	local dir = Vector3.new(-math.sin(a), 0, math.cos(a)) * (if math.random() < 0.5 then 1 else -1)
	local to = from + dir * (4 + math.random() * 3)
	local m = PepBuilder.build(fakePep(math.random(1, 3)))
	freeze(m)
	fitScale(m, 1.8)
	m.Parent = fxFolder
	splash(from, 0.3)
	Sound.play("SlimeSquelch", { volume = 0.35 })
	task.spawn(function()
		local t0 = os.clock()
		local len = 1.1
		while os.clock() - t0 < len do
			local k = (os.clock() - t0) / len
			local p = from:Lerp(to, k) + Vector3.new(0, 4.2 * math.sin(k * math.pi), 0)
			m:PivotTo(CFrame.lookAt(p, p + dir) * CFrame.Angles(-math.pi * (k - 0.5) * 1.4, 0, 0))
			task.wait()
		end
		splash(to, 0.35)
		Sound.play("SlimeSquelch", { volume = 0.3 })
		m:Destroy()
	end)
end

local function stepPond(dt: number, now: number)
	for _, t in ripples do
		local spd = (t:GetAttribute("Speed") :: number?) or 0.4
		t.OffsetStudsU = (t.OffsetStudsU + spd * dt) % t.StudsPerTileU
		t.OffsetStudsV = (t.OffsetStudsV + spd * 0.6 * dt) % t.StudsPerTileV
	end
	if #lily.parts > 0 then
		local cfs = table.create(#lily.parts)
		for i, r in lily.rest do
			cfs[i] = origin * CFrame.new(0, 0.06 * math.sin(now * 1.3 + i), 0) * r
		end
		Workspace:BulkMoveTo(lily.parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	end
	for _, s in swimmers do
		s.a += s.speed * dt
		local wob = 1.4 * math.sin(now * 0.4 + s.phase)
		local rr = math.clamp(s.r + wob, 3, C.pondRadius - 3)
		local p = origin * Vector3.new(rr * math.cos(s.a), C.waterY - s.depth, rr * math.sin(s.a))
		local fwd = Vector3.new(-math.sin(s.a), 0, math.cos(s.a)) * math.sign(s.speed)
		s.model:PivotTo(CFrame.lookAt(p, p + fwd) * CFrame.Angles(0, 0, 0.15 * math.sin(now * 3 + s.phase)))
	end
	if now > nextLeap then
		nextLeap = now + 5 + math.random() * 7
		leap()
	end
end

-- ================================================================ casting, the line, the bobber
type Cast = {
	userId: number,
	bobber: Model,
	core: BasePart,
	att: Attachment,
	beam: Beam?,
	target: Vector3,
	landAt: number,
	phase: string, -- "fly" | "wait" | "bite" | "reel"
	rod: string,
	bang: BillboardGui?,
}
local casts: { [number]: Cast } = {}

local function rodTip(char: Model?): Attachment?
	local tool = char and char:FindFirstChild(TOOL_NAME)
	local handle = tool and tool:FindFirstChild("Handle")
	local att = handle and handle:FindFirstChild("Tip")
	return if att and att:IsA("Attachment") then att else nil
end

local function makeBobber(): (Model, BasePart)
	local m = Instance.new("Model")
	m.Name = "Bobber"
	local core = Instance.new("Part")
	core.Name = "Core"
	core.Anchored = true
	core.CanCollide = false
	core.CanQuery = false
	core.CanTouch = false
	core.Transparency = 1
	core.Size = Vector3.one * 0.2
	core.Parent = m
	m.PrimaryPart = core
	local kit = ReplicatedStorage:FindFirstChild("Art") and ReplicatedStorage.Art:FindFirstChild("Rods")
	local pv = kit and kit:FindFirstChild("Pivot_Bobber") :: BasePart?
	if kit and pv then
		local base = CFrame.new(pv.Position)
		for _, t in kit:GetChildren() do
			if t:IsA("BasePart") and string.sub(t.Name, 1, 7) == "Bobber_" then
				local p = t:Clone()
				p.Anchored = true
				p.CanCollide = false
				p.CanQuery = false
				p.CanTouch = false
				p.CFrame = base:ToObjectSpace(t.CFrame)
				local colour = string.sub(t.Name, 8)
				p.Color = if colour == "Red" then Color3.fromRGB(240, 70, 100) elseif colour == "Gold" then Color3.fromRGB(240, 190, 80) else Color3.fromRGB(255, 250, 248)
				p.Material = Enum.Material.SmoothPlastic
				p.Parent = m
			end
		end
	end
	if #m:GetChildren() <= 1 then
		-- no art: a little red-and-white ball
		local top = Instance.new("Part")
		top.Shape = Enum.PartType.Ball
		top.Size = Vector3.one * 0.5
		top.Color = Color3.fromRGB(240, 70, 100)
		top.Anchored = true
		top.CanCollide = false
		top.CanQuery = false
		top.Parent = m
	end
	m.Parent = fxFolder
	return m, core
end

local function clearCast(userId: number)
	local c = casts[userId]
	if c then
		casts[userId] = nil
		c.bobber:Destroy()
		c.att:Destroy()
	end
end

-- ---- arm motion: the rod arm winds up, whips the cast, holds, and jerks while reeling
type Arm = { kind: string, t0: number }
local arms: { [Player]: Arm } = {}

local function shoulderOf(char: Model): (Motor6D?, boolean)
	local r15 = char:FindFirstChild("RightUpperArm")
	local m = r15 and r15:FindFirstChild("RightShoulder")
	if m and m:IsA("Motor6D") then
		return m, true
	end
	local torso = char:FindFirstChild("Torso")
	local r6 = torso and torso:FindFirstChild("Right Shoulder")
	if r6 and r6:IsA("Motor6D") then
		return r6, false
	end
	return nil, false
end

local function leftShoulderOf(char: Model): (Motor6D?, boolean)
	local r15 = char:FindFirstChild("LeftUpperArm")
	local m = r15 and r15:FindFirstChild("LeftShoulder")
	if m and m:IsA("Motor6D") then
		return m, true
	end
	local torso = char:FindFirstChild("Torso")
	local r6 = torso and torso:FindFirstChild("Left Shoulder")
	if r6 and r6:IsA("Motor6D") then
		return r6, false
	end
	return nil, false
end

-- the arm's forward-raise angle (radians; 0 = hanging, pi/2 = pointing ahead) for each motion
local function armAngle(a: Arm, now: number): (number, number?)
	local k = now - a.t0
	if a.kind == "cast" then
		if k < 0.3 then
			return 1.4 + 1.6 * math.sin(k / 0.3 * math.pi / 2) -- wind up over the head
		elseif k < 0.45 then
			return 3.0 - 2.2 * ((k - 0.3) / 0.15) -- whip!
		end
		return 0.8 + 0.2 * math.max(0, 1 - (k - 0.45) * 3)
	elseif a.kind == "wait" then
		return 0.9 + 0.03 * math.sin(now * 2)
	elseif a.kind == "reel" then
		return 1.1 + 0.18 * math.sin(now * 18) + 0.1 * math.sin(now * 7)
	elseif a.kind == "cheer" then
		return 2.8 + 0.15 * math.sin(now * 9), 2.8 - 0.15 * math.sin(now * 9)
	end
	return 0
end

local function stepArms(now: number)
	for player, a in arms do
		local char = player.Character
		if not char or not char.Parent then
			arms[player] = nil
			continue
		end
		local right, r15 = shoulderOf(char)
		local ang, left = armAngle(a, now)
		if right then
			right.Transform = if r15 then CFrame.Angles(ang, 0, 0) else CFrame.Angles(0, 0, ang)
		end
		if left then
			local lm, l15 = leftShoulderOf(char)
			if lm then
				lm.Transform = if l15 then CFrame.Angles(left, 0, 0) else CFrame.Angles(0, 0, -left)
			end
		end
	end
end

local function setArm(player: Player?, kind: string?)
	if not player then
		return
	end
	if kind then
		arms[player] = { kind = kind, t0 = os.clock() }
	else
		arms[player] = nil
	end
end

local function lineFor(c: Cast, from: Attachment?)
	if c.beam then
		c.beam:Destroy()
		c.beam = nil
	end
	if not from then
		return
	end
	local rod = C.rods[c.rod]
	local beam = new("Beam", {
		Attachment0 = from,
		Attachment1 = c.att,
		Width0 = 0.05,
		Width1 = 0.05,
		Color = ColorSequence.new(if rod then rod.line else Color3.new(1, 1, 1)),
		LightEmission = 0.5,
		LightInfluence = 0.4,
		Transparency = NumberSequence.new(0.1),
		FaceCamera = true,
		Segments = 16,
		CurveSize0 = -1.2,
		CurveSize1 = 0,
	}, c.core)
	c.beam = beam
end

local function onCast(d: any)
	local player = Players:GetPlayerByUserId(d.userId)
	if not player or typeof(d.target) ~= "Vector3" then
		return
	end
	clearCast(d.userId)
	local char = player.Character
	local tip = rodTip(char)
	local bobber, core = makeBobber()
	local att = new("Attachment", { Name = "Line" }, core)
	local c: Cast = {
		userId = d.userId,
		bobber = bobber,
		core = core,
		att = att,
		beam = nil,
		target = d.target,
		landAt = os.clock() + 0.95,
		phase = "fly",
		rod = d.rod or "twig",
	}
	casts[d.userId] = c
	setArm(player, "cast")
	local start = if tip then tip.WorldPosition else d.target
	bobber:PivotTo(CFrame.new(start))
	lineFor(c, tip)
	if player == me then
		Sound.play("MeteorWhoosh", { volume = 0.4, jitter = 0.05 })
	end
	task.spawn(function()
		task.wait(0.4)
		local t0 = os.clock()
		local len = 0.55
		local from = if tip then tip.WorldPosition else start
		local h = 3 + (d.target - from).Magnitude * 0.18
		while os.clock() - t0 < len and casts[d.userId] == c do
			local k = (os.clock() - t0) / len
			local p = from:Lerp(d.target, k) + Vector3.new(0, h * math.sin(k * math.pi), 0)
			bobber:PivotTo(CFrame.new(p) * CFrame.Angles(0, 0, k * 6))
			task.wait()
		end
		if casts[d.userId] ~= c then
			return
		end
		c.phase = "wait"
		splash(d.target, 0.25)
		Sound.play("SlimeSquelch", { volume = 0.5, jitter = 0.1 })
		setArm(player, "wait")
		if c.beam then
			c.beam.CurveSize0 = -2.0
		end
	end)
end

local function bang(c: Cast, text: string, color: Color3)
	if c.bang then
		c.bang:Destroy()
	end
	local bb = new("BillboardGui", { Size = UDim2.fromOffset(90, 90), StudsOffset = Vector3.new(0, 2.6, 0), AlwaysOnTop = true, LightInfluence = 0 }, c.core)
	local l = UIKit.label(bb, { Size = UDim2.fromScale(1, 1), Text = text, TextColor3 = color })
	UIKit.outline(l, Color3.new(1, 1, 1), 4)
	local sc = new("UIScale", { Scale = 0.2 }, l)
	UIKit.tweenScale(sc, 1, 0.3, Enum.EasingStyle.Back)
	c.bang = bb
end

local function onBite(d: any)
	local c = casts[d.userId]
	if not c then
		return
	end
	c.phase = "bite"
	bang(c, "!", Color3.fromRGB(255, 80, 120))
	splash(c.target, 0.6)
	if d.userId == me.UserId then
		Sound.play("StealAlarm", { volume = 0.35, jitter = 0 })
	end
	Sound.play("SlimeSquelch", { volume = 0.6 })
end

-- the bobber's motion in the water each frame
local function stepCasts(now: number)
	for _, c in casts do
		if c.phase == "wait" then
			-- gentle bob, and an occasional nibble twitch
			local nib = if math.sin(now * 1.7 + c.userId) > 0.97 then -0.25 else 0
			local y = 0.08 * math.sin(now * 2.4) + nib
			c.bobber:PivotTo(CFrame.new(c.target + Vector3.new(0, 0.2 + y, 0)) * CFrame.Angles(0.1 * math.sin(now * 1.3), now * 0.3, 0.1 * math.cos(now * 1.1)))
		elseif c.phase == "bite" or c.phase == "reel" then
			-- yanked under and around by the Pep on the line
			local dart = Vector3.new(0.8 * math.sin(now * 5.3), -0.35 + 0.25 * math.sin(now * 13), 0.8 * math.cos(now * 4.1))
			c.bobber:PivotTo(CFrame.new(c.target + dart) * CFrame.Angles(0.5 * math.sin(now * 9), now * 4, 0.5 * math.cos(now * 8)))
			if c.beam then
				c.beam.CurveSize0 = 0
			end
			if math.random() < 0.06 then
				splash(c.target + Vector3.new(dart.X, 0, dart.Z), 0.15)
			end
		end
	end
end

-- ================================================================ the reel game (local player)
local reelGui: Frame
local reelTitle: TextLabel
local track: Frame
local zoneFrame: Frame
local fishIcon: Frame
local progressFill: Frame
local reelHint: TextLabel
local catcher: TextButton
local holding = false
local reeling = false
local hookAt = 0

type Game = {
	rarity: number,
	golden: boolean,
	zone: number,
	reel: number,
	zonePos: number,
	zoneVel: number,
	fishPos: number,
	fishTarget: number,
	retargetAt: number,
	progress: number,
	t0: number,
	done: boolean,
}
local game_: Game? = nil

local function finishGame(won: boolean)
	local g = game_
	if not g or g.done then
		return
	end
	g.done = true
	task.spawn(function()
		-- never sooner than a real game could take
		local wait = 2.0 - (os.clock() - hookAt)
		if wait > 0 then
			task.wait(wait)
		end
		Remotes.get("Fishing"):FireServer("reel", won)
		task.wait(0.15)
		reelGui.Visible = false
		catcher.Visible = false
		game_ = nil
		reeling = false
		holding = false
	end)
end

local function startGame(d: any)
	local rr = Config.Rarities[d.rarity] or Config.Rarities[1]
	local zone = math.clamp(tonumber(d.zone) or 0.25, 0.1, 0.6)
	game_ = {
		rarity = d.rarity,
		golden = d.golden == true,
		zone = zone,
		reel = math.clamp(tonumber(d.reel) or 0.3, 0.1, 1),
		zonePos = 0.5 - zone / 2,
		zoneVel = 0,
		fishPos = 0.5,
		fishTarget = 0.5,
		retargetAt = 0,
		progress = C.startProgress,
		t0 = os.clock() + 0.7, -- a beat to read the banner before the Pep starts pulling
		done = false,
	}
	hookAt = os.clock()
	reeling = true
	holding = false
	zoneFrame.Size = UDim2.new(zone, 0, 1, 0)
	local golden = if d.golden then "golden " else ""
	reelTitle.Text = `Something {golden}{string.upper(rr.name)} is on the line!`
	reelTitle.TextColor3 = if d.golden then Color3.fromRGB(255, 205, 60) else rr.color
	local dot = fishIcon:FindFirstChild("Dot") :: ImageLabel?
	if dot then
		dot.ImageColor3 = if d.golden then Color3.fromRGB(255, 205, 60) else Color3.new(1, 1, 1):Lerp(rr.color, 0.55)
	end
	local fillJelly = progressFill:FindFirstChild("Jelly") :: ImageLabel?
	if fillJelly then
		fillJelly.ImageColor3 = rr.color:Lerp(Color3.fromRGB(90, 210, 120), 0.4)
	end
	reelHint.Text = if UserInputService.TouchEnabled then "Hold the screen to reel · let go to ease off" else "Hold click / Space to reel · let go to ease off"
	reelGui.Visible = true
	catcher.Visible = true
	local sc = reelGui:FindFirstChildOfClass("UIScale") :: UIScale
	sc.Scale = 0.4
	UIKit.tweenScale(sc, 1, 0.35, Enum.EasingStyle.Back)
	if Feel.fovPulse then
		Feel.fovPulse(-4, 0.25)
	end
	setArm(me, "reel")
	local c = casts[me.UserId]
	if c then
		c.phase = "reel"
	end
end

local function stepGame(dt: number, now: number)
	local g = game_
	if not g or g.done then
		return
	end
	if now < g.t0 then
		return
	end
	-- the zone: pushed right while you hold, drifts back when you let go
	g.zoneVel += (if holding then 2.8 else -2.4) * dt
	g.zoneVel = math.clamp(g.zoneVel, -1.3, 1.3)
	g.zonePos += g.zoneVel * dt
	if g.zonePos < 0 then
		g.zonePos, g.zoneVel = 0, math.max(0, g.zoneVel) * -0.3
	elseif g.zonePos > 1 - g.zone then
		g.zonePos, g.zoneVel = 1 - g.zone, math.min(0, g.zoneVel) * -0.3
	end
	-- the Pep: rarer ones dart faster and change their minds more often
	local r = g.rarity
	local speed = (0.16 + 0.065 * r) * (if g.golden then 1.2 else 1)
	if now > g.retargetAt then
		local reach = 0.25 + 0.06 * r
		g.fishTarget = math.clamp(g.fishPos + (math.random() * 2 - 1) * reach * 2, 0.04, 0.96)
		g.retargetAt = now + (0.5 + math.random() * 1.2) / (1 + 0.12 * r)
		if r >= 5 and math.random() < 0.25 then
			g.fishTarget = if g.fishPos > 0.5 then 0.06 else 0.94 -- a desperate dash
		end
	end
	local delta = g.fishTarget - g.fishPos
	g.fishPos += math.clamp(delta, -speed * dt * 2.2, speed * dt * 2.2)
	local inside = g.fishPos >= g.zonePos and g.fishPos <= g.zonePos + g.zone
	g.progress += (if inside then g.reel else -C.drain) * dt
	-- draw
	zoneFrame.Position = UDim2.fromScale(g.zonePos, 0)
	local zj = zoneFrame:FindFirstChild("ZoneJelly") :: ImageLabel?
	if zj then
		zj.ImageColor3 = if inside then Color3.fromRGB(110, 230, 140) else Color3.fromRGB(255, 160, 170)
	end
	local shake = if inside then (math.random() - 0.5) * 4 else 0
	fishIcon.Position = UDim2.new(g.fishPos, shake, 0.5, shake)
	fishIcon.Rotation = if inside then math.sin(now * 30) * 12 else math.sin(now * 6) * 6
	progressFill.Size = UDim2.fromScale(math.clamp(g.progress, 0, 1), 1)
	if inside and math.random() < dt * 8 then
		Sound.play("TugTap", { volume = 0.2, step = math.floor(g.progress * 12) })
	end
	if g.progress >= 1 then
		finishGame(true)
	elseif g.progress <= 0 or now - g.t0 > C.maxReelSeconds - 2 then
		finishGame(false)
	end
end

-- ================================================================ catch / lost
local catchBanner: Frame
local catchTitle: TextLabel
local catchName: TextLabel
local catchSub: TextLabel

local function onCatch(d: any)
	local player = Players:GetPlayerByUserId(d.userId)
	local c = casts[d.userId]
	local at: Vector3 = if typeof(d.at) == "Vector3" then d.at elseif c then c.target else origin.Position
	if c and c.bang then
		c.bang:Destroy()
		c.bang = nil
	end
	local pep = d.pep
	if type(pep) ~= "table" then
		clearCast(d.userId)
		return
	end
	local rarity: number = pep.rarity or 1
	local rr = Config.Rarities[rarity] or Config.Rarities[1]
	local mine = d.userId == me.UserId
	local hrp = player and player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	-- 1) the water erupts and the Pep bursts out
	splash(at, 1.2)
	Sound.play("SlimeSquelch", { volume = 0.8 })
	local model = PepBuilder.build(pep)
	freeze(model)
	model.Parent = fxFolder
	local size = model:GetExtentsSize()
	local fit = math.clamp(2.6 / math.max(size.X, size.Y, size.Z, 0.5), 0.3, 2.5)
	model:ScaleTo(fit)
	local trailAnchor = anchorPart(at)
	local trail = new("ParticleEmitter", {
		Texture = GFX.flare,
		Color = ColorSequence.new(rr.color, Color3.new(1, 1, 1)),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 0) }),
		Lifetime = NumberRange.new(0.4, 0.8),
		Rate = 40,
		Speed = NumberRange.new(0.5, 1.5),
		LightEmission = 1,
		Rotation = NumberRange.new(0, 360),
	}, trailAnchor)
	local drip = new("ParticleEmitter", {
		Texture = C.fx.splash,
		Color = ColorSequence.new(Color3.fromRGB(230, 250, 255)),
		Size = NumberSequence.new(0.35, 0.1),
		Lifetime = NumberRange.new(0.4, 0.7),
		Rate = 25,
		Speed = NumberRange.new(1, 3),
		Acceleration = Vector3.new(0, -30, 0),
		SpreadAngle = Vector2.new(180, 180),
	}, trailAnchor)
	setArm(player, "cheer")
	clearCast(d.userId)
	if mine then
		reelGui.Visible = false
		catcher.Visible = false
		game_ = nil
		reeling = false
		holding = false
	end
	local over = if hrp then hrp.Position + Vector3.new(0, 5.2, 0) else at + Vector3.new(0, 6, 0)
	task.spawn(function()
		local t0 = os.clock()
		local len = 0.95
		local spin = 0
		while os.clock() - t0 < len do
			local k = (os.clock() - t0) / len
			local e = 1 - (1 - k) ^ 2
			local p = at:Lerp(over, e) + Vector3.new(0, 7 * math.sin(k * math.pi), 0)
			spin += 0.35
			model:PivotTo(CFrame.new(p) * CFrame.Angles(spin, spin * 0.6, 0))
			trailAnchor.CFrame = CFrame.new(p)
			task.wait()
		end
		drip.Enabled = false
		trail.Rate = 8
		-- 2) it hangs over the angler, spinning on god rays: TA-DA
		local holdAt = if hrp then hrp.Position + Vector3.new(0, 5.2, 0) else over
		local raysAnchor, rays = billboard(holdAt, GFX.rays, 9, rr.color:Lerp(Color3.new(1, 1, 1), 0.3), 0.3)
		local _, ring, ringBb = billboard(holdAt, GFX.ring, 2, rr.color, 0)
		tween(ringBb, 0.6, { Size = UDim2.fromScale(14, 14) })
		tween(ring, 0.6, { ImageTransparency = 1 })
		Feel.burst(holdAt, 16 + rarity * 3, { texture = GFX.hex, color = ColorSequence.new(rr.color), speed = NumberRange.new(10, 18), lifetime = NumberRange.new(0.5, 0.9) })
		if rarity >= 4 or pep.golden then
			Feel.confetti(holdAt + Vector3.new(0, 1, 0), 30 + rarity * 8)
		end
		if mine then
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
			catchTitle.Text = string.upper(rr.name) .. " CATCH!"
			catchTitle.TextColor3 = if pep.golden then Color3.fromRGB(255, 205, 60) else rr.color
			catchName.Text = PepMath.displayName(pep)
			local extras = {}
			if pep.golden then
				table.insert(extras, "🌟 GOLDEN!")
			end
			if pep.mut then
				local m = PepMath.mutation(pep.mut)
				table.insert(extras, `{if m and m.icon then m.icon else "✨"} {if m and m.name then m.name else pep.mut} coat!`)
			end
			if d.pad then
				table.insert(extras, `Hopped onto pad {d.pad} in your Lab 🏠`)
			elseif (d.sold or 0) > 0 then
				table.insert(extras, `Lab full: sold for 💰{Format.abbrev(d.sold)}`)
			end
			catchSub.Text = table.concat(extras, "  ·  ")
			catchBanner.Visible = true
			local bs = catchBanner:FindFirstChildOfClass("UIScale") :: UIScale
			bs.Scale = 0.3
			UIKit.tweenScale(bs, 1, 0.4, Enum.EasingStyle.Back)
		else
			Sound.play("ConfettiPop", { volume = 0.4 })
		end
		local st = os.clock()
		local show = if rarity >= 5 then 3.2 else 2.4
		while os.clock() - st < show do
			local yaw = (os.clock() - st) * 2.2
			local cur = (if hrp and hrp.Parent then hrp.Position + Vector3.new(0, 5.2, 0) else holdAt) + Vector3.new(0, 0.2 * math.sin(os.clock() * 3), 0)
			model:PivotTo(CFrame.new(cur) * CFrame.Angles(0, yaw, 0))
			raysAnchor.CFrame = CFrame.new(cur)
			trailAnchor.CFrame = CFrame.new(cur)
			rays.Rotation += 0.8
			task.wait()
		end
		-- 3) poof: off it goes to your Lab
		local endAt = model:GetPivot().Position
		tween(rays, 0.3, { ImageTransparency = 1 })
		Feel.burst(endAt, 14, { color = ColorSequence.new(Color3.new(1, 1, 1)), speed = NumberRange.new(6, 10) })
		Sound.play("Poof", { volume = if mine then 0.7 else 0.35 })
		model:Destroy()
		trail.Enabled = false
		setArm(player, nil)
		task.delay(0.35, function()
			raysAnchor:Destroy()
			if mine then
				catchBanner.Visible = false
			end
		end)
		task.delay(1, function()
			trailAnchor:Destroy()
		end)
	end)
end

local function onLost(d: any)
	local player = Players:GetPlayerByUserId(d.userId)
	local c = casts[d.userId]
	if c then
		-- the line goes slack and the bobber pops free
		splash(c.target, 0.5)
		bang(c, "💨", Color3.fromRGB(150, 150, 170))
		if c.beam then
			c.beam.CurveSize0 = -4
			c.beam.Transparency = NumberSequence.new(0.6)
		end
		c.phase = "lost"
		local bob = c.bobber
		local from = bob:GetPivot().Position
		task.spawn(function()
			local t0 = os.clock()
			while os.clock() - t0 < 0.6 and bob.Parent do
				local k = (os.clock() - t0) / 0.6
				bob:PivotTo(CFrame.new(from + Vector3.new(0, 2.2 * math.sin(k * math.pi), 0)) * CFrame.Angles(k * 8, 0, 0))
				task.wait()
			end
			if casts[d.userId] == c then
				clearCast(d.userId)
			end
		end)
	end
	setArm(player, nil)
	if d.userId == me.UserId then
		Sound.play("UIBack", { jitter = 0 })
		UI.toast("It got away… 💨 Cast again!", "soft")
		reelGui.Visible = false
		catcher.Visible = false
		game_ = nil
		reeling = false
		holding = false
	end
end

local function onCancel(d: any)
	local player = Players:GetPlayerByUserId(d.userId)
	clearCast(d.userId)
	setArm(player, nil)
end

-- ================================================================ aiming a cast (local player)
local function inWater(p: Vector3, margin: number): boolean
	local lp = origin:PointToObjectSpace(p)
	return Vector3.new(lp.X, 0, lp.Z).Magnitude <= C.pondRadius - margin
end

local function aimTarget(): Vector3?
	local root = State.rootPart()
	if not root then
		return nil
	end
	local here = root.Position
	local mouse = me:GetMouse()
	local hit = mouse.Hit.Position
	local water = origin.Y + C.waterY
	local function onWater(p: Vector3): Vector3
		return Vector3.new(p.X, water, p.Z)
	end
	local flatDist = function(p: Vector3): number
		return Vector3.new(p.X - here.X, 0, p.Z - here.Z).Magnitude
	end
	if inWater(hit, 1.5) and flatDist(hit) <= C.castRange.max then
		local p = onWater(hit)
		if flatDist(p) < C.castRange.min then
			local dir = Vector3.new(p.X - here.X, 0, p.Z - here.Z)
			if dir.Magnitude > 0.1 then
				p = onWater(here + dir.Unit * C.castRange.min)
			end
		end
		if inWater(p, 1.5) then
			return p
		end
	end
	-- otherwise cast along the aim (mouse direction, else where you face) as far as the water allows
	local dir = Vector3.new(hit.X - here.X, 0, hit.Z - here.Z)
	if dir.Magnitude < 1 then
		dir = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	end
	dir = dir.Unit
	local best: Vector3? = nil
	for dist = C.castRange.max, C.castRange.min, -1 do
		local p = onWater(here + dir * dist)
		if inWater(p, 1.5) then
			best = p
			break
		end
	end
	return best
end

local function holdingRod(): Tool?
	local char = me.Character
	local tool = char and char:FindFirstChild(TOOL_NAME)
	return if tool and tool:IsA("Tool") then tool else nil
end

local lastCast = 0
local function tryCast()
	if reeling or not holdingRod() or me:GetAttribute("AtPond") ~= true then
		return
	end
	local c = casts[me.UserId]
	if c then
		-- reel in an empty line (before a bite)
		if c.phase == "wait" or c.phase == "fly" then
			Remotes.get("Fishing"):FireServer("reel", false)
		end
		return
	end
	if os.clock() - lastCast < 1 then
		return
	end
	local target = aimTarget()
	if not target then
		UI.toast("Face the water to cast! 🎣", "soft")
		return
	end
	lastCast = os.clock()
	Remotes.get("Fishing"):FireServer("cast", target)
end

-- ================================================================ warp + pond HUD
local veil: Frame
local hud: Frame
local hudHint: TextLabel

local function warpFx(entering: boolean)
	veil.Visible = true
	veil.BackgroundTransparency = 1
	tween(veil, 0.35, { BackgroundTransparency = 0 })
	Sound.play("MutateSparkle", { step = if entering then 9 else 4, jitter = 0 })
	task.delay(0.7, function()
		Sound.play("Poof", { volume = 0.6 })
		tween(veil, 0.6, { BackgroundTransparency = 1 })
		task.delay(0.65, function()
			veil.Visible = false
		end)
		if entering then
			UI.banner("🎣 The Pinktide Pond 🌸", Color3.fromRGB(255, 140, 190), 2.5)
		end
	end)
end

local function stepHud()
	local atPond = me:GetAttribute("AtPond") == true
	hud.Visible = atPond and not reeling
	if not hud.Visible then
		return
	end
	local c = casts[me.UserId]
	if not holdingRod() then
		hudHint.Text = "Take out your Fishing Rod 🎣 (its slot at the bottom)"
	elseif not c then
		hudHint.Text = if UserInputService.TouchEnabled then "Tap the water to cast 🎣" else "Click the water to cast 🎣"
	elseif c.phase == "wait" or c.phase == "fly" then
		hudHint.Text = "Waiting for a bite… 💧 (tap to reel in)"
	else
		hudHint.Text = "!!!"
	end
end

local function buildUI()
	gui = new("ScreenGui", {
		Name = "FishingUI",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 7,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, me:WaitForChild("PlayerGui"))
	panel, list = UIKit.panel(gui, "FishPanel", "🎣 Finn's Bait & Tackle")
	new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, list)
	veil = new("Frame", { Name = "Veil", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(255, 220, 236), BackgroundTransparency = 1, Visible = false, ZIndex = 50 }, gui)

	-- the pond HUD: what to do, and a way home
	hud = new("Frame", { Name = "PondHud", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false }, gui)
	local pill = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 172), -- (under the coin bar)
		Size = UDim2.fromOffset(420, 44),
		BackgroundColor3 = Color3.fromRGB(255, 252, 248),
		BackgroundTransparency = 0.1,
	}, hud)
	new("UISizeConstraint", { MaxSize = Vector2.new(420, 44) }, pill)
	pill.Size = UDim2.new(0.8, 0, 0, 44)
	UIKit.corner(pill, 22)
	UIKit.stroke(pill, Color3.fromRGB(120, 200, 230), 3)
	hudHint = UIKit.label(pill, { Size = UDim2.new(1, -20, 1, -8), Position = UDim2.fromOffset(10, 4), Text = "", TextColor3 = UIKit.INK })
	-- right edge, between the boost button and LOCK (the left column and the thumbstick stay clear)
	local home = UIKit.button(hud, {
		name = "Home",
		size = UDim2.fromOffset(130, 56),
		pos = UDim2.new(1, -16, 0, 316),
		anchor = Vector2.new(1, 0),
		color = UIKit.PINK,
		text = "Home",
		icon = UIKit.ART.house,
		layout = "row",
		onClick = function()
			Remotes.get("Fishing"):FireServer("leave")
		end,
	})
	home.ZIndex = 5
	local rods = UIKit.button(hud, {
		name = "Rods",
		size = UDim2.fromOffset(130, 56),
		pos = UDim2.new(1, -16, 0, 250),
		anchor = Vector2.new(1, 0),
		color = UIKit.BLUE,
		text = "Rods",
		icon = C.rods.starlight.icon,
		layout = "row",
		onClick = openMenu,
	})
	rods.ZIndex = 5

	-- the reel game
	reelGui = new("Frame", {
		Name = "Reel",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -110),
		Size = UDim2.new(0.9, 0, 0, 150),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 20,
	}, gui)
	new("UISizeConstraint", { MaxSize = Vector2.new(600, 150) }, reelGui)
	new("UIScale", { Scale = 1 }, reelGui)
	reelTitle = UIKit.label(reelGui, { Size = UDim2.new(1, 0, 0, 40), Text = "", ZIndex = 21 })
	UIKit.outline(reelTitle, Color3.new(1, 1, 1), 3)
	-- the water track: a blue jelly pill with gloss and ripples, the catch zone a green jelly pill
	-- inside it, and the hooked Pep a rendered bead-fish token tinted by its rarity
	track = new("Frame", { Name = "Track", Position = UDim2.fromOffset(0, 46), Size = UDim2.new(1, 0, 0, 54), BackgroundTransparency = 1, ZIndex = 21 }, reelGui)
	UIKit.shadow(track, 26, 4, 0.35, 0)
	local trackLip = UIKit.jellyBg(track, UIKit.ART.pill, UIKit.PILL_SLICE, Color3.fromRGB(50, 120, 170), 54 / 128, 1)
	trackLip.Position = UDim2.fromOffset(0, 4)
	local water = UIKit.jellyBg(track, UIKit.ART.pill, UIKit.PILL_SLICE, Color3.fromRGB(120, 205, 235), 54 / 128, 1)
	UIKit.gradient(water, Color3.fromRGB(205, 245, 255), Color3.fromRGB(110, 185, 225))
	local ripples = UIKit.stripes(track, 22, 1, 0.16)
	if ripples then
		ripples.Size = UDim2.new(1, -28, 1, -16)
		ripples.Position = UDim2.fromOffset(14, 8)
	end
	zoneFrame = new("Frame", { Name = "Zone", Size = UDim2.new(0.25, 0, 1, 0), BackgroundTransparency = 1, ZIndex = 2 }, track)
	local zoneJelly = UIKit.jellyBg(zoneFrame, UIKit.ART.pill, UIKit.PILL_SLICE, Color3.fromRGB(110, 230, 140), 54 / 128, 1)
	zoneJelly.Name = "ZoneJelly"
	zoneJelly.ImageTransparency = 0.15
	UIKit.gradient(zoneJelly, Color3.new(1, 1, 1), Color3.fromRGB(205, 232, 210))
	fishIcon = new("Frame", { Name = "Pep", AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(66, 66), Position = UDim2.fromScale(0.5, 0.5), BackgroundTransparency = 1, ZIndex = 3 }, track)
	new("ImageLabel", { Name = "Dot", BackgroundTransparency = 1, Image = UIKit.ART.pepfish, Size = UDim2.fromScale(1, 1), ZIndex = 1 }, fishIcon)
	progressFill = UIKit.progress(reelGui, UDim2.new(1, 0, 0, 20), UDim2.fromOffset(0, 104), 0.3, UIKit.GREEN, 21)
	reelHint = UIKit.label(reelGui, { Position = UDim2.fromOffset(0, 124), Size = UDim2.new(1, 0, 0, 24), Text = "", TextColor3 = Color3.new(1, 1, 1), ZIndex = 21 })
	UIKit.outline(reelHint, UIKit.INK, 2)
	-- the whole screen is the reel button while the game runs
	catcher = new("TextButton", { Name = "Hold", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", Visible = false, ZIndex = 19 }, gui)
	catcher.InputBegan:Connect(function(input: InputObject)
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
			holding = true
		end
	end)
	catcher.InputEnded:Connect(function(input: InputObject)
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
			holding = false
		end
	end)

	-- the catch banner
	catchBanner = new("Frame", {
		Name = "Catch",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -40),
		Size = UDim2.new(0.9, 0, 0, 150),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 30,
	}, gui)
	new("UISizeConstraint", { MaxSize = Vector2.new(620, 150) }, catchBanner)
	new("UIScale", { Scale = 1 }, catchBanner)
	catchTitle = UIKit.label(catchBanner, { Size = UDim2.new(1, 0, 0, 64), Text = "", ZIndex = 31 })
	UIKit.outline(catchTitle, Color3.new(1, 1, 1), 4)
	catchName = UIKit.label(catchBanner, { Size = UDim2.new(1, 0, 0, 40), Position = UDim2.fromOffset(0, 64), Text = "", TextColor3 = Color3.new(1, 1, 1), ZIndex = 31 })
	UIKit.outline(catchName, UIKit.INK, 3)
	catchSub = UIKit.label(catchBanner, { Size = UDim2.new(1, 0, 0, 28), Position = UDim2.fromOffset(0, 108), Text = "", TextColor3 = Color3.fromRGB(255, 240, 200), ZIndex = 31 })
	UIKit.outline(catchSub, UIKit.INK, 2.5)

	ContextActionService:BindAction("FishReel", function(_, inputState)
		if not reeling then
			return Enum.ContextActionResult.Pass
		end
		if inputState == Enum.UserInputState.Begin then
			holding = true
		elseif inputState == Enum.UserInputState.End then
			holding = false
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.Space, Enum.KeyCode.ButtonR2, Enum.KeyCode.ButtonA)
end

-- the rod tool: clicking with it casts (or reels in an empty line)
local function watchTool(char: Model)
	char.ChildAdded:Connect(function(child)
		if child:IsA("Tool") and child.Name == TOOL_NAME then
			child.Activated:Connect(tryCast)
		end
	end)
	local t = char:FindFirstChild(TOOL_NAME)
	if t and t:IsA("Tool") then
		t.Activated:Connect(tryCast)
	end
	char.ChildRemoved:Connect(function(child)
		if child:IsA("Tool") and child.Name == TOOL_NAME and casts[me.UserId] and not reeling then
			Remotes.get("Fishing"):FireServer("reel", false)
		end
	end)
end

function FishingController.init(sound: any, feel: any, ui: any)
	Sound = sound
	Feel = feel
	UI = ui
end

function FishingController.start()
	fxFolder = Instance.new("Folder")
	fxFolder.Name = "PondFx"
	fxFolder.Parent = Workspace
	buildUI()
	task.spawn(function()
		local folder = Workspace:WaitForChild("FisherStand", 60)
		local st = folder and folder:WaitForChild("Stand", 30)
		if st and st:IsA("Model") then
			collectStand(st)
		end
		local keeper = folder and folder:WaitForChild("Finn", 30)
		if keeper and keeper:IsA("Model") then
			attachFinn(keeper)
		end
	end)
	task.spawn(function()
		local pond = Workspace:WaitForChild("Pond", 60)
		if pond and pond:IsA("Folder") then
			setupPond(pond)
		end
	end)
	if me.Character then
		watchTool(me.Character)
	end
	me.CharacterAdded:Connect(function(char)
		watchTool(char)
		clearCast(me.UserId)
		reelGui.Visible = false
		catcher.Visible = false
		game_ = nil
		reeling = false
	end)
	Remotes.get("Fx").OnClientEvent:Connect(function(kind: string, d: any)
		if type(d) ~= "table" then
			return
		end
		if kind == "FishMenu" then
			openMenu()
		elseif kind == "FinnTalk" and finn then
			local k = d.kind
			if k == "warp" then
				playGesture(finn, POINT)
				say(finn, C.warpLine)
			elseif k == "sold" then
				playGesture(finn, CHEER)
				say(finn, "A fine rod! May your line always be tight! ✨")
			elseif k == "carry" then
				playGesture(finn, TALK)
				say(finn, C.carryLine)
			else
				playGesture(finn, TALK)
				say(finn, C.lines[math.random(1, #C.lines)])
			end
		elseif kind == "PondWarp" then
			warpFx(d.entering == true)
			if d.entering ~= true then
				panel.Visible = false
			end
		elseif kind == "FishCast" then
			onCast(d)
		elseif kind == "FishBite" then
			onBite(d)
		elseif kind == "FishCatch" then
			onCatch(d)
		elseif kind == "FishLost" then
			onLost(d)
		elseif kind == "FishCancel" then
			onCancel(d)
		end
	end)
	Remotes.get("Fishing").OnClientEvent:Connect(function(kind: string, d: any)
		if kind == "hook" and type(d) == "table" then
			startGame(d)
		end
	end)
	State.changed:Connect(function()
		if panel.Visible then
			fill()
		end
	end)
	me:GetAttributeChangedSignal("AtPond"):Connect(function()
		if me:GetAttribute("AtPond") ~= true then
			clearCast(me.UserId)
			reelGui.Visible = false
			catcher.Visible = false
			game_ = nil
			reeling = false
		end
	end)
	Players.PlayerRemoving:Connect(function(p)
		clearCast(p.UserId)
		arms[p] = nil
	end)
	RunService.Stepped:Connect(function()
		local ok, err = pcall(stepArms, os.clock())
		if not ok then
			warn("[FishingController]", err)
		end
	end)
	RunService.Heartbeat:Connect(function()
		-- walking away from Finn closes the shop (at the pond it stays open)
		if panel.Visible and finn and me:GetAttribute("AtPond") ~= true then
			local root = State.rootPart()
			if not root or (root.Position - finn.root.Position).Magnitude > C.talkRange + 10 then
				panel.Visible = false
			end
		end
	end)
	RunService.RenderStepped:Connect(function(dt)
		local now = os.clock()
		local cam = Workspace.CurrentCamera
		local camPos = if cam then cam.CFrame.Position else Vector3.zero
		local ok, err = pcall(function()
			if finn and (camPos - finn.root.Position).Magnitude < 260 then
				stepFinn(finn, dt, now)
			end
			if (camPos - standAt).Magnitude < 260 then
				stepChime(now)
			end
			if pondFolder and (camPos - origin.Position).Magnitude < 260 then
				stepPond(dt, now)
				stepCasts(now)
			end
			stepGame(dt, now)
			stepHud()
		end)
		if not ok then
			warn("[FishingController]", err)
		end
	end)
end

return FishingController
