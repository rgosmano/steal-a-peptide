--!strict
-- ThriftController: the Thrift Boutique racks, client side (ThriftService decides everything).
--  * Hangers are local: each player sees their own stock on the 12 slots the server publishes
--    (Workspace.Thrift.Slots). Each one is a wooden hanger + the accessory draped on it
--    (ReplicatedStorage.Art.Thrift: Hanger_*, D<Kind>_*), with a little price tag.
--  * Moving the cursor across a rack brushes the clothes: the hanger under the cursor lifts,
--    swings out towards you and twirls, and the ones next to it sway with the cursor's motion.
--    On touch screens a tap does the same.
--  * Clicking / tapping one opens a card with a 3D preview of it on a Pep, its tier and price,
--    and a Buy button. Bought items twirl up in sparkles and leave the rack; restocks drop in.
--  * The chalkboard easel counts down to this player's next restock.
local Lighting = game:GetService("Lighting")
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
local UIKit = require(script.Parent.UIKit)

local ThriftController = {}
local Sound: any
local UI: any
local me = Players.LocalPlayer
local T = Config.Thrift
local new = UIKit.new

local STAR_TEX = "rbxassetid://94605489513462" -- art/fx/fx_wandstar.png

type Hanger = {
	slot: number,
	id: string,
	item: Config.ThriftItem,
	model: Model,
	parts: { BasePart },
	rel: { CFrame },
	anchor: CFrame,
	pitch: number,
	pitchV: number,
	roll: number,
	rollV: number,
	lift: number,
	liftV: number,
	yaw: number,
	hover: number,
	phase: number,
	dying: number?,
}

local hangers: { [number]: Hanger } = {}
local slotCf: { [number]: CFrame } = {}
local stockItems: { any } = {}
local restockAt = 0
local hovered: number? = nil
local selected: number? = nil
local lastMouse: Vector2? = nil
local rackFolder: Folder? = nil
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
local highlight: Highlight
local countdown: TextLabel? = nil

-- UI
local gui: ScreenGui
local card: Frame
local cardTitle: TextLabel
local cardTier: TextLabel
local cardPrice: TextLabel
local buyBtn: TextButton
local preview: ViewportFrame
local previewModel: Model? = nil
local tooltip: Frame
local tipText: TextLabel
local veil: Frame

local function inside(): boolean
	return me:GetAttribute("InThrift") == true
end

-- Indoor light. The shop floats high above the map and Roblox lights it as if it were outdoors:
-- the daytime sky light (OutdoorAmbient + environment light) leaks through the closed walls and
-- washes the room out to white. While you're inside, sky light is off and a warm indoor ambient
-- takes over; everything is put back when you leave. (Lighting is per client, so only you see it.)
local INDOOR_LIGHT: { [string]: any } = {
	OutdoorAmbient = Color3.fromRGB(0, 0, 0),
	EnvironmentDiffuseScale = 0,
	EnvironmentSpecularScale = 0,
	Ambient = Color3.fromRGB(205, 180, 190),
}
local savedLight: { [string]: any }? = nil

local function setIndoorLight(on: boolean)
	local L = Lighting :: any
	if on and not savedLight then
		local saved = {}
		for k, v in INDOOR_LIGHT do
			saved[k] = L[k]
			L[k] = v
		end
		savedLight = saved
	elseif not on and savedLight then
		for k, v in savedLight do
			L[k] = v
		end
		savedLight = nil
	end
end

local function springStep(x: number, v: number, target: number, k: number, c: number, dt: number): (number, number)
	v += (-(x - target) * k - v * c) * dt
	return x + v * dt, v
end

local function rackOf(slot: number): number
	return (slot - 1) // 4
end

-- ---------- hanger building ----------

local function tierOf(item: Config.ThriftItem): any
	return T.tiers[item.tier] or T.tiers.common
end

local function buildHanger(slot: number, id: string): Hanger?
	local item = Config.thriftItem(id)
	local kit = PepBuilder.thriftArt()
	local hook = kit and kit:FindFirstChild("Pivot_Hook")
	local anchor = slotCf[slot]
	if not item or not kit or not hook or not hook:IsA("BasePart") or not anchor or not rackFolder then
		return nil
	end
	local model = Instance.new("Model")
	model.Name = "Hanger" .. slot
	model:SetAttribute("Slot", slot)
	local parts: { BasePart } = {}
	local rel: { CFrame } = {}
	local want = "D" .. item.kind
	for _, t in kit:GetChildren() do
		if not t:IsA("BasePart") then
			continue
		end
		local group, colour = string.match(t.Name, "^(%w+)_(%w+)$")
		if not colour or (group ~= "Hanger" and group ~= want) then
			continue
		end
		local p = t:Clone()
		PepBuilder.styleAccPart(p, colour, item)
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = true
		p.CastShadow = true
		p.Parent = model
		table.insert(parts, p)
		table.insert(rel, hook.CFrame:ToObjectSpace(t.CFrame))
	end
	-- a paper price tag on a string, hanging off the hanger's end
	local tier = tierOf(item)
	local tag = Instance.new("Part")
	tag.Name = "Tag"
	tag.Size = Vector3.new(0.95, 0.5, 0.04)
	tag.Color = Color3.fromRGB(255, 248, 238)
	tag.Material = Enum.Material.SmoothPlastic
	tag.Anchored = true
	tag.CanCollide = false
	tag.CanTouch = false
	tag.CanQuery = true
	tag.Parent = model
	local sg = new("SurfaceGui", {
		Face = Enum.NormalId.Front,
		SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud,
		PixelsPerStud = 90,
		LightInfluence = 0.2,
	}, tag)
	new("Frame", { Size = UDim2.new(1, 0, 0.2, 0), BackgroundColor3 = tier.color, BorderSizePixel = 0 }, sg)
	local l = UIKit.label(sg, {
		Size = UDim2.new(0.94, 0, 0.74, 0),
		Position = UDim2.new(0.03, 0, 0.22, 0),
		Text = Format.abbrev(item.cost),
		TextColor3 = Color3.fromRGB(110, 60, 90),
	})
	l.TextScaled = true
	table.insert(parts, tag)
	table.insert(rel, CFrame.new(-0.95, -1.42, -0.34) * CFrame.Angles(0, 0, math.rad(8)))
	local str = Instance.new("Part")
	str.Name = "TagString"
	str.Size = Vector3.new(0.03, 0.32, 0.03)
	str.Color = Color3.fromRGB(240, 120, 170)
	str.Material = Enum.Material.SmoothPlastic
	str.Anchored = true
	str.CanCollide = false
	str.CanTouch = false
	str.CanQuery = false
	str.Parent = model
	table.insert(parts, str)
	table.insert(rel, CFrame.new(-0.98, -1.03, -0.33))
	-- one invisible box around the whole hanger: thin items (heart frames, chains) have holes the
	-- cursor ray slips through as they swing, which made hover flicker on and off every frame
	local lo = Vector3.one * math.huge
	local hi = -lo
	for i, p in parts do
		local half = p.Size / 2
		for _, sx in { -1, 1 } do
			for _, sy in { -1, 1 } do
				for _, sz in { -1, 1 } do
					local c = rel[i] * Vector3.new(half.X * sx, half.Y * sy, half.Z * sz)
					lo = lo:Min(c)
					hi = hi:Max(c)
				end
			end
		end
	end
	local box = Instance.new("Part")
	box.Name = "HitBox"
	-- no wider than the gap to the next hanger on this rack, or hovering an edge grabs the neighbour
	local maxW = math.huge
	for _, o in { slot - 1, slot + 1 } do
		local cf = slotCf[o]
		if cf and rackOf(o) == rackOf(slot) then
			maxW = math.min(maxW, (cf.Position - anchor.Position).Magnitude - 0.1)
		end
	end
	local span = (hi - lo) + Vector3.new(0.1, 0.1, 0.3)
	box.Size = Vector3.new(math.min(span.X, maxW), span.Y, span.Z)
	box.Transparency = 1
	box.Anchored = true
	box.CanCollide = false
	box.CanTouch = false
	box.CanQuery = true
	box.CastShadow = false
	box.Parent = model
	table.insert(parts, box)
	table.insert(rel, CFrame.new((lo + hi) / 2))
	if item.tier == "vintage" then
		local att = Instance.new("Attachment")
		att.Position = Vector3.new(0, -0.5, 0)
		att.Parent = tag
		local e = Instance.new("ParticleEmitter")
		e.Texture = STAR_TEX
		e.Color = ColorSequence.new(Color3.fromRGB(255, 220, 110))
		e.Size = NumberSequence.new(0.35, 0)
		e.Lifetime = NumberRange.new(0.7, 1.1)
		e.Speed = NumberRange.new(0.3, 0.8)
		e.SpreadAngle = Vector2.new(180, 180)
		e.LightEmission = 0.9
		e.Rate = 3
		e.Parent = att
	end
	-- start above the bar (new stock drops in); the clones still sit where the kit was
	for i, p in parts do
		p.CFrame = anchor * CFrame.new(0, 3, 0) * rel[i]
	end
	model.Parent = rackFolder
	local h: Hanger = {
		slot = slot,
		id = id,
		item = item,
		model = model,
		parts = parts,
		rel = rel,
		anchor = anchor,
		pitch = 0,
		pitchV = 0,
		roll = 0,
		rollV = 0,
		lift = 3, -- new stock drops in and bounces
		liftV = 0,
		yaw = 0,
		hover = 0,
		phase = math.random() * 6,
	}
	return h
end

local function removeHanger(slot: number, bought: boolean)
	local h = hangers[slot]
	if not h or h.dying then
		return
	end
	h.dying = os.clock()
	if selected == slot then
		ThriftController.closeCard()
	end
	local center = h.anchor * Vector3.new(0, -1.8, -0.2)
	if bought then
		local att = Instance.new("Attachment")
		att.WorldPosition = center
		att.Parent = Workspace.Terrain
		for k, col in { tierOf(h.item).color, Color3.fromRGB(255, 160, 210) } do
			local e = Instance.new("ParticleEmitter")
			e.Texture = STAR_TEX
			e.Color = ColorSequence.new(col)
			e.Size = NumberSequence.new(if k == 1 then 0.7 else 0.45, 0)
			e.Lifetime = NumberRange.new(0.5, 1.0)
			e.Speed = NumberRange.new(5, 10)
			e.SpreadAngle = Vector2.new(180, 180)
			e.Drag = 3
			e.LightEmission = 0.8
			e.Rate = 0
			e.Parent = att
			e:Emit(18)
		end
		task.delay(1.4, function()
			att:Destroy()
		end)
		Sound.play("MutateSparkle", { at = center, step = 5, volume = 0.8 })
		Sound.ladder("CoinTing", 2, 0.07, { at = center })
		task.delay(0.25, function()
			Sound.play("Poof", { at = center, volume = 0.7 })
		end)
	end
end

local function syncHangers()
	for slot = 1, T.slots do
		local want = stockItems[slot]
		local h = hangers[slot]
		if h and (h.id ~= want) and not h.dying then
			removeHanger(slot, false)
		end
		if want and (not hangers[slot] or hangers[slot].dying) then
			local old = hangers[slot]
			if old then
				old.model:Destroy()
			end
			hangers[slot] = buildHanger(slot, want)
		end
	end
	if rackFolder then
		rayParams.FilterDescendantsInstances = { rackFolder }
	end
end

-- ---------- animation ----------

local function pick(screen: Vector2, viewport: boolean): number?
	local cam = Workspace.CurrentCamera
	if not cam or not rackFolder then
		return nil
	end
	local ray = if viewport then cam:ViewportPointToRay(screen.X, screen.Y) else cam:ScreenPointToRay(screen.X, screen.Y)
	local hit = Workspace:Raycast(ray.Origin, ray.Direction * 90, rayParams)
	if not hit then
		return nil
	end
	local m = hit.Instance:FindFirstAncestorOfClass("Model")
	local slot = m and m:GetAttribute("Slot")
	if type(slot) == "number" and hangers[slot] and not hangers[slot].dying then
		return slot
	end
	return nil
end

local function setHovered(slot: number?, push: number)
	if slot == hovered then
		return
	end
	local old = hovered
	hovered = slot
	if old and hangers[old] then
		hangers[old].rollV += push * 2.5
	end
	if slot and hangers[slot] then
		local h = hangers[slot]
		h.rollV += push * 3.5
		h.pitchV += 3
		Sound.play("UIHover", { step = math.random(-2, 4), jitter = 0, volume = 0.55 })
		highlight.Adornee = h.model
		highlight.Enabled = true
	else
		highlight.Adornee = nil
		highlight.Enabled = false
	end
end

local function step(dt: number)
	if not inside() or not next(hangers) then
		if hovered then
			setHovered(nil, 0)
		end
		tooltip.Visible = false
		return
	end
	dt = math.min(dt, 1 / 20)
	local t = os.clock()

	-- the cursor brushes through the rack (mouse only; touch picks on tap)
	local mouseDelta = 0
	if UserInputService.MouseEnabled then
		local m = UserInputService:GetMouseLocation()
		if lastMouse then
			mouseDelta = m.X - lastMouse.X
		end
		lastMouse = m
		local slot = pick(m, true)
		setHovered(slot, math.sign(mouseDelta))
		if hovered and hangers[hovered] then
			local h = hangers[hovered]
			local push = math.clamp(mouseDelta * 0.04, -1.5, 1.5)
			h.rollV += push
			for _, other in { hovered - 1, hovered + 1 } do
				local o = hangers[other]
				if o and rackOf(other) == rackOf(hovered) then
					o.rollV += push * 0.45
				end
			end
			tooltip.Visible = selected == nil
			tooltip.Position = UDim2.fromOffset(m.X + 18, m.Y - 46)
			tipText.Text = `{h.item.name}  ·  {Format.abbrev(h.item.cost)} coins`
		else
			tooltip.Visible = false
		end
	end

	local moves: { BasePart } = {}
	local cfs: { CFrame } = {}
	for slot, h in hangers do
		local active = slot == hovered or slot == selected
		h.hover += ((if active then 1 else 0) - h.hover) * (1 - math.exp(-dt * 10))
		local sway = 0.025 * math.sin(t * 1.3 + h.phase)
		h.roll, h.rollV = springStep(h.roll, h.rollV, sway, 55, 4.5, dt)
		h.pitch, h.pitchV = springStep(h.pitch, h.pitchV, 0.24 * h.hover, 45, 5, dt)
		h.lift, h.liftV = springStep(h.lift, h.liftV, 0.3 * h.hover, 90, 9, dt)
		h.roll = math.clamp(h.roll, -0.7, 0.7)
		h.yaw = h.hover * 0.3 * math.sin(t * 2.2 + h.phase)
		local fade = 0
		if h.dying then
			local k = math.clamp((t - h.dying) / 0.7, 0, 1)
			h.lift = 2.5 * k * k
			h.yaw = k * k * math.pi * 3
			fade = k
			if k >= 1 then
				h.model:Destroy()
				hangers[slot] = nil
				continue
			end
		end
		local pose = h.anchor * CFrame.new(0, h.lift, 0) * CFrame.Angles(h.pitch, 0, h.roll) * CFrame.Angles(0, h.yaw, 0)
		for i, p in h.parts do
			table.insert(moves, p)
			table.insert(cfs, pose * h.rel[i])
			if h.dying and p.Name ~= "HitBox" then
				p.Transparency = fade
			end
		end
	end
	if #moves > 0 then
		Workspace:BulkMoveTo(moves, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	end
	if previewModel and card.Visible then
		previewModel:PivotTo(CFrame.Angles(0, math.sin(t * 0.9) * 0.7, 0))
	end
end

-- ---------- buy card ----------

local function buildPreview(item: Config.ThriftItem)
	if previewModel then
		previewModel:Destroy()
	end
	local m = Instance.new("Model")
	local head = Instance.new("Part")
	head.Name = "Head"
	head.Shape = Enum.PartType.Ball
	head.Size = Vector3.one * 1.6
	head.Color = Color3.fromRGB(150, 210, 255)
	head.Material = Enum.Material.SmoothPlastic
	head.Anchored = true
	head.CFrame = CFrame.new()
	head.Parent = m
	m.PrimaryPart = head
	PepBuilder.addFace(m, head, 1)
	PepBuilder.addAccessory(m, head, item.id, 1)
	m.Parent = preview
	previewModel = m
end

function ThriftController.closeCard()
	selected = nil
	card.Visible = false
end

local function refreshBuy()
	local h = selected and hangers[selected]
	if not h then
		return
	end
	local coins = (State.data and State.data.coins) or 0
	if coins >= h.item.cost then
		buyBtn.Text = `Buy  {Format.abbrev(h.item.cost)}`
		buyBtn.BackgroundColor3 = UIKit.GREEN
	else
		buyBtn.Text = `Need {Format.abbrev(h.item.cost)}`
		buyBtn.BackgroundColor3 = UIKit.GREY
	end
end

local function openCard(slot: number)
	local h = hangers[slot]
	if not h then
		return
	end
	selected = slot
	local tier = tierOf(h.item)
	cardTitle.Text = h.item.name
	cardTier.Text = tier.label
	cardTier.BackgroundColor3 = tier.color
	cardPrice.Text = `{Format.abbrev(h.item.cost)} coins`
	buildPreview(h.item)
	refreshBuy()
	tooltip.Visible = false
	card.Visible = true
	local s = card:FindFirstChildOfClass("UIScale")
	if s then
		s.Scale = 0.85
		UIKit.tweenScale(s, 1, 0.25, Enum.EasingStyle.Back)
	end
	h.pitchV += 6
	h.rollV += (math.random() - 0.5) * 4
	Sound.play("PepSqueak", { step = 3, jitter = 1, volume = 0.6 })
end

local function buildUI()
	gui = new("ScreenGui", {
		Name = "ThriftUI",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 6,
		-- UIKit buttons layer their jelly/lip by sibling ZIndex; Global hid them under the card
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, me:WaitForChild("PlayerGui"))
	-- the sparkly veil you warp through
	veil = new("Frame", { Name = "Veil", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 50 }, gui)
	UIKit.gradient(veil, Color3.fromRGB(255, 225, 245), Color3.fromRGB(255, 160, 210))

	tooltip = new("Frame", { Name = "Tip", Size = UDim2.fromOffset(250, 38), BackgroundColor3 = Color3.fromRGB(255, 250, 252), Visible = false, ZIndex = 20 }, gui)
	UIKit.corner(tooltip, 19)
	UIKit.stroke(tooltip, UIKit.PINK, 2.5)
	tipText = UIKit.label(tooltip, { Size = UDim2.new(1, -18, 1, -10), Position = UDim2.fromOffset(9, 5), Text = "", ZIndex = 21 })
	new("UITextSizeConstraint", { MaxTextSize = 20 }, tipText)
	new("UISizeConstraint", { MinSize = Vector2.new(120, 38) }, tooltip)
	tipText.TextXAlignment = Enum.TextXAlignment.Left
	tooltip.AutomaticSize = Enum.AutomaticSize.X

	card = new("Frame", {
		Name = "ThriftCard",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -80), -- clears the Backpack hotbar (Bubble Wand slot)
		Size = UDim2.fromOffset(440, 214),
		Visible = false,
		ZIndex = 12,
	}, gui)
	new("UIScale", {}, card)
	UIKit.slab(card, 0.28, UIKit.PINK, UIKit.GOLD)
	local well = new("Frame", { Name = "Well", Size = UDim2.fromOffset(176, 176), Position = UDim2.fromOffset(16, 19), BackgroundColor3 = Color3.fromRGB(255, 232, 244), ZIndex = 3 }, card)
	UIKit.corner(well, 22)
	UIKit.gradient(well, Color3.fromRGB(255, 245, 252), Color3.fromRGB(255, 214, 236))
	preview = new("ViewportFrame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(200, 190, 210),
		LightColor = Color3.fromRGB(255, 250, 245),
		LightDirection = Vector3.new(-0.4, -1, 0.6),
		ZIndex = 4,
	}, well)
	local cam = Instance.new("Camera")
	cam.FieldOfView = 34
	cam.CFrame = CFrame.lookAt(Vector3.new(1.5, 0.75, -4.2), Vector3.new(0, -0.3, 0))
	cam.Parent = preview
	preview.CurrentCamera = cam
	cardTitle = UIKit.label(card, { Size = UDim2.new(1, -262, 0, 40), Position = UDim2.fromOffset(206, 18), Text = "", ZIndex = 4 })
	cardTitle.TextXAlignment = Enum.TextXAlignment.Left
	cardTier = UIKit.label(card, {
		Size = UDim2.fromOffset(130, 28),
		Position = UDim2.fromOffset(206, 64),
		Text = "",
		TextColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0,
		ZIndex = 4,
	})
	UIKit.corner(cardTier, 14)
	UIKit.outline(cardTier, Color3.fromRGB(90, 60, 120), 1.5)
	new("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4) }, cardTier)
	local coin = new("ImageLabel", { BackgroundTransparency = 1, Image = UIKit.ART.coin, Size = UDim2.fromOffset(34, 34), Position = UDim2.fromOffset(204, 100), ZIndex = 4 }, card)
	coin.Name = "Coin"
	cardPrice = UIKit.label(card, { Size = UDim2.new(1, -262, 0, 32), Position = UDim2.fromOffset(244, 101), Text = "", ZIndex = 4 })
	cardPrice.TextXAlignment = Enum.TextXAlignment.Left
	buyBtn = UIKit.button(card, {
		name = "Buy",
		size = UDim2.fromOffset(218, 56),
		pos = UDim2.fromOffset(206, 144),
		color = UIKit.GREEN,
		text = "Buy",
		icon = UIKit.ART.coin,
		layout = "row",
		onClick = function()
			local h = selected and hangers[selected]
			if not h then
				return
			end
			if ((State.data and State.data.coins) or 0) < h.item.cost then
				UI.toast(`You need {Format.abbrev(h.item.cost)} coins for the {h.item.name}`, "error")
				h.rollV += 5
				return
			end
			Remotes.get("ThriftBuy"):FireServer(h.slot)
		end,
	})
	buyBtn.ZIndex = 5
	UIKit.button(card, {
		size = UDim2.fromOffset(44, 44),
		pos = UDim2.new(1, -10, 0, 10),
		anchor = Vector2.new(1, 0),
		color = Color3.fromRGB(255, 236, 246),
		text = "",
		icon = UIKit.ART.close,
		iconScale = 1.1,
		layout = "icon",
		onClick = ThriftController.closeCard,
	}).ZIndex = 5
end

-- ---------- warp ----------

local function warpFx(entering: boolean)
	veil.Visible = true
	veil.BackgroundTransparency = 1
	TweenService:Create(veil, TweenInfo.new(0.35, Enum.EasingStyle.Quad), { BackgroundTransparency = 0 }):Play()
	Sound.play("MutateSparkle", { step = if entering then 7 else 3, jitter = 0 })
	local root = State.rootPart()
	if root then
		local att = Instance.new("Attachment")
		att.WorldPosition = root.Position
		att.Parent = Workspace.Terrain
		local e = Instance.new("ParticleEmitter")
		e.Texture = STAR_TEX
		e.Color = ColorSequence.new(Color3.fromRGB(255, 150, 210), Color3.fromRGB(255, 220, 120))
		e.Size = NumberSequence.new(0.7, 0)
		e.Lifetime = NumberRange.new(0.5, 0.9)
		e.Speed = NumberRange.new(6, 11)
		e.SpreadAngle = Vector2.new(180, 180)
		e.LightEmission = 0.9
		e.Rate = 0
		e.Parent = att
		e:Emit(30)
		task.delay(1.2, function()
			att:Destroy()
		end)
	end
	task.delay(0.65, function()
		Sound.play("Poof", { volume = 0.6 })
		TweenService:Create(veil, TweenInfo.new(0.6, Enum.EasingStyle.Quad), { BackgroundTransparency = 1 }):Play()
		task.delay(0.65, function()
			veil.Visible = false
		end)
		if entering then
			UI.banner(`✨ {Config.Merchant.name}'s Thrift Boutique ✨`, Color3.fromRGB(255, 120, 190), 2.5)
		else
			ThriftController.closeCard()
		end
	end)
end

-- ---------- start ----------

local function updateCountdown()
	if not countdown then
		local f = Workspace:FindFirstChild("Thrift")
		local part = f and f:FindFirstChild("Countdown", true)
		local l = part and part:FindFirstChild("Text", true)
		if l and l:IsA("TextLabel") then
			countdown = l
		end
	end
	if not countdown then
		return
	end
	local any = false
	for _, v in stockItems do
		if v then
			any = true
		end
	end
	local left = math.max(0, restockAt - Workspace:GetServerTimeNow())
	if restockAt == 0 then
		countdown.Text = "✨"
	elseif not any and #(State.data.accs or {}) >= #T.items then
		countdown.Text = "You own it all! ♡"
	else
		countdown.Text = string.format("%d:%02d", left // 60, left % 60)
	end
end

function ThriftController.init(sound: any, ui: any)
	Sound = sound
	UI = ui
end

function ThriftController.start()
	highlight = Instance.new("Highlight")
	highlight.Name = "ThriftHover"
	highlight.FillColor = Color3.fromRGB(255, 170, 215)
	highlight.FillTransparency = 0.82
	highlight.OutlineColor = Color3.fromRGB(255, 90, 170) -- white vanished against the pastel shop
	highlight.OutlineTransparency = 0.1
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Enabled = false
	highlight.Parent = Workspace
	buildUI()
	local f = Instance.new("Folder")
	f.Name = "ThriftHangers"
	f.Parent = Workspace
	rackFolder = f
	task.spawn(function()
		local shop = Workspace:WaitForChild("Thrift", 60)
		local slots = shop and shop:WaitForChild("Slots", 30)
		if not slots then
			return
		end
		local function add(s: Instance)
			local n = s:GetAttribute("Slot")
			if s:IsA("BasePart") and type(n) == "number" then
				slotCf[n] = s.CFrame
			end
		end
		for _, s in slots:GetChildren() do
			add(s)
		end
		slots.ChildAdded:Connect(add)
		syncHangers()
	end)

	Remotes.get("Fx").OnClientEvent:Connect(function(kind: string, d: any)
		if type(d) ~= "table" then
			return
		end
		if kind == "ThriftStock" then
			stockItems = if type(d.items) == "table" then d.items else {}
			restockAt = tonumber(d.restockAt) or 0
			syncHangers()
		elseif kind == "ThriftBought" then
			if type(d.slot) == "number" then
				stockItems[d.slot] = false
				removeHanger(d.slot, true)
			end
		elseif kind == "ThriftNope" then
			local h = type(d.slot) == "number" and hangers[d.slot]
			if h then
				h.rollV += 6
			end
		elseif kind == "ThriftWarp" then
			warpFx(d.entering == true)
		end
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed or not inside() then
			return
		end
		local t = input.UserInputType
		if t ~= Enum.UserInputType.MouseButton1 and t ~= Enum.UserInputType.Touch then
			return
		end
		local slot = pick(Vector2.new(input.Position.X, input.Position.Y), false)
		if slot then
			openCard(slot)
		end
	end)
	me:GetAttributeChangedSignal("InThrift"):Connect(function()
		setIndoorLight(inside())
		if not inside() then
			ThriftController.closeCard()
		end
	end)
	setIndoorLight(inside())
	State.changed:Connect(refreshBuy)
	RunService.RenderStepped:Connect(step)
	task.spawn(function()
		while true do
			task.wait(0.5)
			if inside() then
				updateCountdown()
			end
		end
	end)
end

return ThriftController
