--!strict
-- UIKit: the candy design system behind every HUD element. UIController decides WHAT is on
-- screen; this module decides how it looks and feels:
--   * 3D candy buttons (jelly face + darker lip that the face presses down onto, gloss strip,
--     outlined caption, optional rendered icon)
--   * panels (soft shadow, gradient candy border, cream slab, striped ribbon title, dim backdrop)
--   * cards (icon well, lip, optional progress bar / done tick), section pills, toasts
--   * sunburst + sparkle accents
-- Art = Blender renders in art/ui (sources: art/FairKit_and_UI.blend). An id of "" means "not
-- uploaded yet": every helper then quietly skips that image, so the HUD still works without it.
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local UIKit = {}

UIKit.INK = Color3.fromRGB(70, 40, 110)
UIKit.SOFT_INK = Color3.fromRGB(120, 100, 150)
UIKit.CREAM = Color3.fromRGB(255, 248, 240)
UIKit.LILAC = Color3.fromRGB(226, 214, 250)
UIKit.PINK = Color3.fromRGB(255, 110, 180)
UIKit.GREEN = Color3.fromRGB(90, 210, 120)
UIKit.GREY = Color3.fromRGB(160, 155, 175)
UIKit.GOLD = Color3.fromRGB(255, 205, 60)
UIKit.BLUE = Color3.fromRGB(120, 170, 255)
UIKit.ORANGE = Color3.fromRGB(255, 160, 70)
UIKit.PURPLE = Color3.fromRGB(170, 110, 255)
UIKit.FONT = Enum.Font.FredokaOne

UIKit.ART = {
	-- jelly backgrounds (white, tinted with ImageColor3)
	tile = "rbxassetid://113636987588213",
	pill = "rbxassetid://129001575140612",
	panel = "rbxassetid://106168051773998",
	-- accents
	shadow = "rbxassetid://76318708727126",
	gloss = "rbxassetid://89665755479333",
	burst = "rbxassetid://117922946871995",
	sparkle = "rbxassetid://127955359285882",
	stripes = "rbxassetid://77999071399804",
	-- rendered candy icons
	coin = "rbxassetid://106351430363368",
	book = "rbxassetid://101539469672107",
	clip = "rbxassetid://134209558027906",
	bag = "rbxassetid://74861189740654",
	gem = "rbxassetid://118302397089333",
	gear = "rbxassetid://104040669285527",
	lock = "rbxassetid://136617937023662",
	bolt = "rbxassetid://131120430822135",
	close = "rbxassetid://92783984227768",
	star = "rbxassetid://133465074411091",
	pencil = "rbxassetid://119116270289950",
	hat = "rbxassetid://98355041742076",
	candy = "rbxassetid://105096340131857",
	gift = "rbxassetid://121870554687275",
	rocket = "rbxassetid://111457388188450",
	bubble = "rbxassetid://99420308280231",
	note = "rbxassetid://72190475758144",
	speaker = "rbxassetid://107595100830036",
	ticket = "rbxassetid://123416866321062",
	check = "rbxassetid://115511196950409",
	friends = "rbxassetid://94212740907267",
	-- shop / pass / task items
	pad = "rbxassetid://126963426384762",
	bounce = "rbxassetid://106068767498987",
	slime = "rbxassetid://74918659946825",
	sticky = "rbxassetid://132007318299647",
	floor2 = "rbxassetid://112132152554584",
	alarm = "rbxassetid://71139290680746",
	turret = "rbxassetid://72516557727494",
	wand = "rbxassetid://139786593614128",
	rainbow = "rbxassetid://114567247568329",
	bow = "rbxassetid://110086001059444",
	daisy = "rbxassetid://120701081100624",
	beanie = "rbxassetid://109265209291203",
	headphones = "rbxassetid://80011232651878",
	tophat = "rbxassetid://88731457458455",
	propeller = "rbxassetid://91022019360438",
	antenna = "rbxassetid://122842180890881",
	sack = "rbxassetid://75911943084821",
	magnet = "rbxassetid://111906246477429",
	chest = "rbxassetid://123938198484852",
	chat = "rbxassetid://83838749801694",
	bell = "rbxassetid://118231203622094",
	swirl = "rbxassetid://113906568827560",
	house = "rbxassetid://110678348349302",
	style = "rbxassetid://121017235245008", -- art/ui/icon_style.png: a scarf on a hanger
	-- tools/blender/icon_kit.py: task / gift cards, coats and fold shapes that were plain emoji
	egg = "rbxassetid://90649388579665",
	glove = "rbxassetid://74952808465817",
	mask = "rbxassetid://103896705765162",
	rope = "rbxassetid://102397912257561",
	frost = "rbxassetid://109960416190066",
	lava = "rbxassetid://88966666509959",
	galaxy = "rbxassetid://124333609252364",
	cloud = "rbxassetid://135968518718390",
	crab = "rbxassetid://111622207632575",
	jellyfish = "rbxassetid://136942317525750",
	robot = "rbxassetid://77877548498791",
	dragon = "rbxassetid://84232602999692",
	crown = "rbxassetid://133351007709944",
	snail = "rbxassetid://85662116251232",
	butterfly = "rbxassetid://107853374968651",
	octopus = "rbxassetid://134973116287576",
	ufo = "rbxassetid://79482080939856",
	-- tools/blender/icon_kit.py: the Trading Hub, the candy prompts and the reel game
	stall = "rbxassetid://107844363190744",
	caravan = "rbxassetid://77422367482086",
	tag = "rbxassetid://74581888210150",
	unlock = "rbxassetid://136727133002613",
	keycap = "rbxassetid://116638887540121",
	pepfish = "rbxassetid://108332926447693",
}
-- 9-slice centres (pixels in the source renders) so the bevels never stretch
UIKit.TILE_SLICE = Rect.new(72, 72, 184, 184) -- ui_tile.png / ui_gloss.png, 256 x 256
UIKit.PILL_SLICE = Rect.new(64, 30, 448, 98) -- ui_pill.png, 512 x 128
UIKit.PANEL_SLICE = Rect.new(110, 110, 402, 402) -- ui_panel.png, 512 x 512
local SHADOW_SLICE = Rect.new(96, 96, 160, 160) -- ui_shadow.png: body inset 44 px, corner radius 40 px

local ART = UIKit.ART
local WHITE = Color3.new(1, 1, 1)

-- GameConfig names its items with emoji. Wherever one of these lands in an icon well (shop,
-- Robux shop, tasks, admin, settings) the rendered 3D icon is shown instead, so the config
-- never has to know about art ids. Emoji with no render stay as they are.
local VARIATION = "\239\184\143" -- U+FE0F, the invisible "draw as emoji" mark some emoji carry
local EMOJI_ART: { [string]: string } = {}
for emoji, id in
	{
		["🧪"] = ART.pad,
		["🟣"] = ART.bounce,
		["🟢"] = ART.slime,
		["🟡"] = ART.sticky,
		["🏗"] = ART.floor2,
		["🚨"] = ART.alarm,
		["🪄"] = ART.wand,
		["🌈"] = ART.rainbow,
		["🥳"] = ART.hat,
		["🎀"] = ART.bow,
		["🌼"] = ART.daisy,
		["🧶"] = ART.beanie,
		["🎧"] = ART.headphones,
		["🎩"] = ART.tophat,
		["🚁"] = ART.propeller,
		["📡"] = ART.antenna,
		["💰"] = ART.sack,
		["🧲"] = ART.magnet,
		["🧰"] = ART.chest,
		["💬"] = ART.chat,
		["🔔"] = ART.bell,
		["🌀"] = ART.swirl,
		["🏠"] = ART.house,
		["⭐"] = ART.star,
		["🫧"] = ART.bubble,
		["🪙"] = ART.coin, -- image key only: the 🪙 glyph itself renders blank, so text uses 💰
		["🍬"] = ART.candy,
		["🚀"] = ART.rocket,
		["🎁"] = ART.gift,
		["👫"] = ART.friends,
		["💎"] = ART.gem,
		["⚡"] = ART.bolt,
		["🎟"] = ART.ticket,
		["📖"] = ART.book,
		["📋"] = ART.clip,
		["🐣"] = ART.egg,
		["✋"] = ART.glove,
		["🦹"] = ART.mask,
		["🔗"] = ART.rope, -- the tug-of-war task
		["❄️"] = ART.frost,
		["🌋"] = ART.lava,
		["🌌"] = ART.galaxy,
		["☁️"] = ART.cloud,
		["🦀"] = ART.crab,
		["🎐"] = ART.jellyfish,
		["🤖"] = ART.robot,
		["🐉"] = ART.dragon,
		["👑"] = ART.crown,
		["🐌"] = ART.snail,
		["🦋"] = ART.butterfly,
		["🐙"] = ART.octopus,
		["🛸"] = ART.ufo,
	}
do
	if id ~= "" then
		EMOJI_ART[(string.gsub(emoji, VARIATION, ""))] = id
	end
end

-- The rendered icon for an emoji, or the string unchanged (an asset id, or an emoji with no art).
function UIKit.artFor(icon: string): string
	return EMOJI_ART[(string.gsub(icon, VARIATION, ""))] or icon
end

-- Set by UIController: plays a named cue, and tells the kit when to hold still.
UIKit.playSound = function(_name: string, _opts: any?) end
UIKit.reduceMotion = function(): boolean
	return false
end

-- Fetch every piece of UI art up front, so icons on hidden screens (Pep menu, tug-of-war,
-- dialogs) are already there the first time those screens open.
function UIKit.preload()
	task.spawn(function()
		local ids = {}
		for _, id in ART do
			if id ~= "" then
				table.insert(ids, id)
			end
		end
		pcall(function()
			game:GetService("ContentProvider"):PreloadAsync(ids)
		end)
	end)
end

-- ---------- primitives ----------

function UIKit.new(class: string, props: { [string]: any }, parent: Instance?): any
	local inst = Instance.new(class)
	for k, v in props do
		(inst :: any)[k] = v
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end
local new = UIKit.new

function UIKit.corner(parent: Instance, r: number?)
	new("UICorner", { CornerRadius = if r then UDim.new(0, r) else UDim.new(0.5, 0) }, parent)
end

function UIKit.stroke(parent: Instance, color: Color3, thick: number)
	new("UIStroke", { Color = color, Thickness = thick, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, parent)
end

function UIKit.label(parent: Instance, props: { [string]: any }): TextLabel
	local l = new("TextLabel", {
		BackgroundTransparency = 1,
		Font = UIKit.FONT,
		TextScaled = true,
		TextColor3 = UIKit.INK,
	}, parent)
	for k, v in props do
		(l :: any)[k] = v
	end
	return l
end

-- Thick cartoon outline around a label's text.
function UIKit.outline(l: TextLabel | TextButton, color: Color3?, thick: number?): UIStroke
	return new("UIStroke", {
		Color = color or UIKit.INK,
		Thickness = thick or 2,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
		LineJoinMode = Enum.LineJoinMode.Round,
	}, l)
end

function UIKit.gradient(parent: Instance, top: Color3, bottom: Color3, rotation: number?): UIGradient
	return new("UIGradient", { Color = ColorSequence.new(top, bottom), Rotation = rotation or 90 }, parent)
end

function UIKit.tweenScale(s: UIScale, target: number, t: number, style: Enum.EasingStyle?)
	TweenService:Create(s, TweenInfo.new(t, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = target }):Play()
end
local tweenScale = UIKit.tweenScale

-- The darker shade used for a button's lip and its caption outline.
function UIKit.shade(c: Color3, k: number?): Color3
	local h, s, v = c:ToHSV()
	return Color3.fromHSV(h, math.min(1, s * 1.15 + 0.05), v * (k or 0.68))
end
local shade = UIKit.shade

-- A tinted 9-sliced jelly image filling `parent`.
function UIKit.jellyBg(parent: GuiObject, image: string, slice: Rect, color: Color3, sliceScale: number, z: number): ImageLabel
	return new("ImageLabel", {
		Name = "Jelly",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Image = image,
		ImageColor3 = color,
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = slice,
		SliceScale = sliceScale,
		ZIndex = z,
	}, parent)
end
local jellyBg = UIKit.jellyBg

-- Soft drop shadow under `parent` (corner radius in px). Sits below the parent's other children.
function UIKit.shadow(parent: GuiObject, radius: number, drop: number?, alpha: number?, z: number?): ImageLabel?
	if ART.shadow == "" then
		return nil
	end
	local s = radius / 40
	local pad = 44 * s
	return new("ImageLabel", {
		Name = "Shadow",
		BackgroundTransparency = 1,
		Image = ART.shadow,
		ImageColor3 = Color3.fromRGB(60, 30, 100),
		ImageTransparency = 1 - (alpha or 0.5),
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = SHADOW_SLICE,
		SliceScale = s,
		Size = UDim2.new(1, pad * 2, 1, pad * 2),
		Position = UDim2.fromOffset(-pad, -pad + (drop or 4)),
		ZIndex = z or 0,
	}, parent)
end

-- White highlight strip along the top edge (use the same sliceScale as the jelly under it).
function UIKit.gloss(parent: GuiObject, sliceScale: number, z: number, alpha: number?): ImageLabel?
	if ART.gloss == "" then
		return nil
	end
	return new("ImageLabel", {
		Name = "Gloss",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Image = ART.gloss,
		ImageTransparency = 1 - (alpha or 1),
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = UIKit.TILE_SLICE,
		SliceScale = sliceScale,
		ZIndex = z,
	}, parent)
end

-- Diagonal candy stripes clipped to a rounded rect (ribbons, progress fills).
function UIKit.stripes(parent: GuiObject, radius: number?, z: number, alpha: number?): ImageLabel?
	if ART.stripes == "" then
		return nil
	end
	local img = new("ImageLabel", {
		Name = "Stripes",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -6, 1, -6),
		Position = UDim2.fromOffset(3, 3),
		Image = ART.stripes,
		ImageTransparency = 1 - (alpha or 1),
		ScaleType = Enum.ScaleType.Tile,
		TileSize = UDim2.fromOffset(36, 36),
		ZIndex = z,
	}, parent)
	UIKit.corner(img, radius)
	return img
end

-- ---------- motion accents ----------

local spinning: { [GuiObject]: number } = {}
RunService.RenderStepped:Connect(function(dt)
	if UIKit.reduceMotion() then
		return
	end
	for inst, speed in spinning do
		if inst.Parent == nil then
			spinning[inst] = nil
		elseif inst.Visible then
			inst.Rotation = (inst.Rotation + speed * dt) % 360
		end
	end
end)

function UIKit.spin(inst: GuiObject, degPerSecond: number)
	spinning[inst] = degPerSecond
end

-- Slowly turning sunburst, centred on `parent`.
function UIKit.burst(parent: GuiObject, size: UDim2, color: Color3, z: number, alpha: number?): ImageLabel?
	if ART.burst == "" then
		return nil
	end
	local img = new("ImageLabel", {
		Name = "Burst",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = size,
		Image = ART.burst,
		ImageColor3 = color,
		ImageTransparency = 1 - (alpha or 0.8),
		ZIndex = z,
	}, parent)
	new("UIAspectRatioConstraint", { AspectRatio = 1, DominantAxis = Enum.DominantAxis.Width }, img)
	UIKit.spin(img, 24)
	return img
end

-- A little glint that twinkles forever.
function UIKit.sparkle(parent: GuiObject, pos: UDim2, px: number, z: number, delay: number?): ImageLabel?
	if ART.sparkle == "" then
		return nil
	end
	local img = new("ImageLabel", {
		Name = "Sparkle",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = pos,
		Size = UDim2.fromOffset(px, px),
		Image = ART.sparkle,
		ImageTransparency = 1,
		ZIndex = z,
	}, parent)
	task.delay(delay or 0, function()
		if img.Parent then
			TweenService
				:Create(img, TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true, 0.7), { ImageTransparency = 0, Rotation = 45 })
				:Play()
		end
	end)
	return img
end

-- ---------- candy button ----------

export type ButtonProps = {
	size: UDim2,
	pos: UDim2?,
	anchor: Vector2?,
	color: Color3?,
	text: string,
	textColor: Color3?,
	round: number?, -- kept for old call sites; the jelly art sets the corners now
	name: string?,
	onClick: () -> (),
	icon: string?, -- rendered icon id ("" / nil = text only)
	iconScale: number?,
	layout: string?, -- "icon" (icon only) | "stack" (icon over caption) | "row" (icon then caption)
}

-- Code that recolours or relabels a button afterwards (`b.BackgroundColor3 = …`, `b.Text = …`)
-- keeps working: the face, lip, outline and caption all follow those two properties.
function UIKit.button(parent: Instance, p: ButtonProps): TextButton
	local color = p.color or UIKit.PINK
	local b: TextButton = new("TextButton", {
		Name = p.name or "Button",
		Size = p.size,
		Position = p.pos or UDim2.new(),
		AnchorPoint = p.anchor or Vector2.zero,
		BackgroundColor3 = color,
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Text = p.text,
		TextTransparency = 1,
		TextColor3 = p.textColor or WHITE,
		TextSize = 14,
		Font = UIKit.FONT,
	}, parent)
	local h = if p.size.Y.Offset > 0 then p.size.Y.Offset else 56
	local side = h
	if p.size.X.Scale == 0 and p.size.X.Offset > 0 then
		side = math.min(side, p.size.X.Offset)
	end
	local k = side / 256
	local lipH = math.clamp(math.floor(side * 0.085 + 0.5), 3, 8)
	local scale = new("UIScale", {}, b)

	UIKit.shadow(b, side * 0.2, lipH + 2, 0.32, 0)
	local lip = jellyBg(b, ART.tile, UIKit.TILE_SLICE, shade(color), k, 1)
	lip.Name = "Lip"
	lip.Position = UDim2.fromOffset(0, lipH)
	local face = new("Frame", { Name = "Face", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 2 }, b)
	local bg = jellyBg(face, ART.tile, UIKit.TILE_SLICE, color, k, 1)
	UIKit.gradient(bg, WHITE, Color3.fromRGB(226, 220, 236))
	UIKit.gloss(face, k, 2, 0.9)

	local icon = if p.icon and p.icon ~= "" then p.icon else nil
	local layout = if not icon then "text" else (p.layout or (if p.text == "" then "icon" else "stack"))
	local caption: TextLabel? = nil
	local outline: UIStroke? = nil
	if icon then
		local s = p.iconScale or (if layout == "icon" then 0.8 elseif layout == "stack" then 0.6 else 0.68)
		-- square icon: sized off the button's short side
		local wide = layout == "row" or p.size.X.Scale > 0 or p.size.X.Offset > h
		new("ImageLabel", {
			Name = "Icon",
			BackgroundTransparency = 1,
			Image = icon,
			ZIndex = 3,
			AnchorPoint = if layout == "row" then Vector2.new(0, 0.5) elseif layout == "stack" then Vector2.new(0.5, 0) else Vector2.new(0.5, 0.5),
			Position = if layout == "row" then UDim2.new(0, 6, 0.5, 0) elseif layout == "stack" then UDim2.new(0.5, 0, 0.05, 0) else UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(s, s),
			SizeConstraint = if wide then Enum.SizeConstraint.RelativeYY else Enum.SizeConstraint.RelativeXX,
		}, face)
	end
	if layout ~= "icon" then
		caption = UIKit.label(face, {
			Name = "Caption",
			Text = p.text,
			TextColor3 = p.textColor or WHITE,
			ZIndex = 4,
			AnchorPoint = if layout == "stack" then Vector2.new(0.5, 1) elseif layout == "row" then Vector2.new(1, 0.5) else Vector2.new(0.5, 0.5),
			Position = if layout == "stack" then UDim2.new(0.5, 0, 0.95, 0) elseif layout == "row" then UDim2.new(1, -10, 0.5, 0) else UDim2.fromScale(0.5, 0.5),
			Size = if layout == "stack" then UDim2.fromScale(0.86, 0.3) elseif layout == "row" then UDim2.new(1, -(h * 0.7 + 18), 0.66, 0) else UDim2.new(1, -14, 0.72, 0),
		})
		new("UITextSizeConstraint", { MaxTextSize = math.max(12, math.floor(h * 0.5)), MinTextSize = 8 }, caption)
		outline = UIKit.outline(caption :: TextLabel, shade(color, 0.5), math.clamp(side * 0.035, 1.5, 3))
	end

	b:GetPropertyChangedSignal("BackgroundColor3"):Connect(function()
		bg.ImageColor3 = b.BackgroundColor3
		lip.ImageColor3 = shade(b.BackgroundColor3)
		if outline then
			outline.Color = shade(b.BackgroundColor3, 0.5)
		end
	end)
	b:GetPropertyChangedSignal("Text"):Connect(function()
		if caption then
			caption.Text = b.Text
		end
	end)

	local function press(down: boolean)
		TweenService:Create(face, TweenInfo.new(0.06, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(0, if down then lipH - 1 else 0) }):Play()
	end
	b.MouseEnter:Connect(function()
		tweenScale(scale, 1.05, 0.08)
		UIKit.playSound("UIHover", { jitter = 0 })
	end)
	b.MouseLeave:Connect(function()
		tweenScale(scale, 1, 0.1)
		press(false)
	end)
	b.MouseButton1Down:Connect(function()
		press(true)
	end)
	b.MouseButton1Up:Connect(function()
		press(false)
	end)
	b.Activated:Connect(function()
		UIKit.playSound("UIClick", { jitter = 1 })
		scale.Scale = 0.93
		tweenScale(scale, 1, 0.22, Enum.EasingStyle.Back)
		press(false)
		p.onClick()
	end)
	return b
end

-- ---------- slabs, panels, cards ----------

-- Dress an existing Frame as a floating candy slab: shadow, gradient border, cream body.
-- Children the caller adds should use ZIndex >= 3.
function UIKit.slab(frame: Frame, sliceScale: number, top: Color3?, bottom: Color3?)
	frame.BackgroundTransparency = 1
	UIKit.shadow(frame, 110 * sliceScale, 10, 0.5, 0)
	local border = jellyBg(frame, ART.panel, UIKit.PANEL_SLICE, WHITE, sliceScale, 1)
	border.Name = "Border"
	border.Size = UDim2.new(1, 12, 1, 12)
	border.Position = UDim2.fromOffset(-6, -6)
	UIKit.gradient(border, top or UIKit.PINK, bottom or UIKit.PURPLE)
	local body = jellyBg(frame, ART.panel, UIKit.PANEL_SLICE, UIKit.CREAM, sliceScale, 2)
	UIKit.gradient(body, WHITE, Color3.fromRGB(246, 236, 250))
end

local backdrops: { [Instance]: { frame: Frame, panels: { Frame } } } = {}

local function trackBackdrop(gui: Instance, panel: Frame)
	local entry = backdrops[gui]
	if not entry then
		local dim = new("Frame", {
			Name = "Backdrop",
			Size = UDim2.new(1, 0, 1, 400),
			Position = UDim2.fromOffset(0, -200),
			BackgroundColor3 = Color3.fromRGB(45, 22, 75),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Active = false,
			Visible = false,
			ZIndex = 4,
		}, gui)
		entry = { frame = dim, panels = {} }
		backdrops[gui] = entry
	end
	local e = entry :: { frame: Frame, panels: { Frame } }
	table.insert(e.panels, panel)
	panel:GetPropertyChangedSignal("Visible"):Connect(function()
		local any = false
		for _, p in e.panels do
			if p.Visible then
				any = true
			end
		end
		if any and not e.frame.Visible then
			e.frame.BackgroundTransparency = 1
			e.frame.Visible = true
			TweenService:Create(e.frame, TweenInfo.new(0.18), { BackgroundTransparency = 0.62 }):Play()
		elseif not any then
			e.frame.Visible = false
		end
	end)
end

-- A full menu panel: returns the frame and the scrolling list inside it.
function UIKit.panel(gui: Instance, name: string, title: string): (Frame, ScrollingFrame)
	local frame: Frame = new("Frame", {
		Name = name,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.fromScale(0.92, 0.84),
		Visible = false,
		ZIndex = 5,
	}, gui)
	new("UISizeConstraint", { MaxSize = Vector2.new(580, 560) }, frame)
	UIKit.slab(frame, 0.42)
	local ribbon = new("Frame", { Name = "Ribbon", BackgroundTransparency = 1, Size = UDim2.new(1, -76, 0, 50), Position = UDim2.fromOffset(10, 7), ZIndex = 3 }, frame)
	local lip = jellyBg(ribbon, ART.pill, UIKit.PILL_SLICE, shade(UIKit.PINK), 0.42, 1)
	lip.Position = UDim2.fromOffset(0, 4)
	local face = jellyBg(ribbon, ART.pill, UIKit.PILL_SLICE, WHITE, 0.42, 2)
	UIKit.gradient(face, Color3.fromRGB(255, 140, 200), Color3.fromRGB(255, 96, 168))
	UIKit.stripes(ribbon, 20, 3, 0.9)
	UIKit.gloss(ribbon, 50 / 175, 4, 0.85)
	local t = UIKit.label(ribbon, {
		Name = "Title",
		Size = UDim2.new(1, -36, 0, 34),
		Position = UDim2.fromOffset(18, 8),
		Text = title,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = WHITE,
		ZIndex = 5,
	})
	UIKit.outline(t, shade(UIKit.PINK, 0.5), 2.5)
	local close = UIKit.button(frame, {
		name = "Close",
		size = UDim2.fromOffset(50, 50),
		pos = UDim2.new(1, -8, 0, 5),
		anchor = Vector2.new(1, 0),
		color = Color3.fromRGB(255, 236, 246),
		text = "",
		icon = ART.close,
		iconScale = 1.1,
		layout = "icon",
		onClick = function()
			UIKit.playSound("UIBack", { jitter = 0 })
			frame.Visible = false
		end,
	})
	close.ZIndex = 6
	local list = new("ScrollingFrame", {
		Size = UDim2.new(1, -24, 1, -76),
		Position = UDim2.fromOffset(12, 66),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 8,
		ScrollBarImageColor3 = UIKit.PINK,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ZIndex = 6,
	}, frame)
	new("UIPadding", { PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 8), PaddingLeft = UDim.new(0, 2) }, list)
	trackBackdrop(gui, frame)
	return frame, list
end

-- Rounded jelly "well" holding an emoji or a rendered icon.
function UIKit.well(parent: GuiObject, px: number, pos: UDim2, color: Color3, icon: string, z: number): Frame
	local w = new("Frame", { Name = "Well", BackgroundTransparency = 1, Size = UDim2.fromOffset(px, px), Position = pos, ZIndex = z }, parent)
	local bg = jellyBg(w, ART.tile, UIKit.TILE_SLICE, color, px / 256, 1)
	UIKit.gradient(bg, WHITE, Color3.fromRGB(232, 226, 242))
	UIKit.gloss(w, px / 256, 2, 0.8)
	icon = UIKit.artFor(icon)
	if string.sub(icon, 1, 13) == "rbxassetid://" then
		new("ImageLabel", {
			Name = "Icon",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.92, 0.92),
			Image = icon,
			ZIndex = 3,
		}, w)
	else
		UIKit.label(w, { Name = "Icon", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.68, 0.68), Text = icon, ZIndex = 3 })
	end
	return w
end

-- Jelly progress bar; returns the fill so callers can tween it.
function UIKit.progress(parent: GuiObject, size: UDim2, pos: UDim2, fraction: number, color: Color3, z: number): Frame
	local h = if size.Y.Offset > 0 then size.Y.Offset else 14
	local track = new("Frame", { Name = "Progress", BackgroundTransparency = 1, Size = size, Position = pos, ZIndex = z }, parent)
	jellyBg(track, ART.pill, UIKit.PILL_SLICE, Color3.fromRGB(214, 202, 238), h / 128, 1)
	local fill = new("Frame", { Name = "Fill", BackgroundTransparency = 1, Size = UDim2.fromScale(math.clamp(fraction, 0.06, 1), 1), ZIndex = 2, ClipsDescendants = false }, track)
	local bg = jellyBg(fill, ART.pill, UIKit.PILL_SLICE, color, h / 128, 1)
	UIKit.gradient(bg, WHITE, Color3.fromRGB(215, 215, 215))
	UIKit.stripes(fill, h / 2, 2, 0.8)
	return fill
end

-- icon wells cycle through these down a list unless a card asks for a colour
local PASTELS = {
	Color3.fromRGB(255, 214, 232),
	Color3.fromRGB(206, 228, 255),
	Color3.fromRGB(255, 238, 180),
	Color3.fromRGB(206, 245, 216),
	Color3.fromRGB(228, 214, 255),
	Color3.fromRGB(255, 222, 198),
}

export type CardOpts = {
	well: Color3?, -- icon well tint
	tint: Color3?, -- card body tint
	progress: number?, -- 0..1 draws a bar under the description
	progressColor: Color3?,
	check: boolean?, -- "done" tick on the icon well
	btnIcon: string?,
}

-- A list row: icon well, title, description, optional candy button on the right.
function UIKit.card(
	parent: Instance,
	order: number,
	icon: string,
	title: string,
	desc: string,
	btnText: string?,
	btnColor: Color3?,
	onClick: (() -> ())?,
	opts: CardOpts?
): Frame
	local o: CardOpts = opts or {}
	local f: Frame = new("Frame", { Size = UDim2.new(1, -8, 0, 90), BackgroundTransparency = 1, LayoutOrder = order, ZIndex = 7 }, parent)
	local body = o.tint or WHITE
	local lip = jellyBg(f, ART.tile, UIKit.TILE_SLICE, Color3.fromRGB(205, 190, 235), 86 / 256, 1)
	lip.Name = "Lip"
	lip.Size = UDim2.new(1, 0, 1, -4)
	lip.Position = UDim2.fromOffset(0, 4)
	local bg = jellyBg(f, ART.tile, UIKit.TILE_SLICE, body, 86 / 256, 2)
	bg.Size = UDim2.new(1, 0, 1, -4)
	UIKit.gradient(bg, WHITE, Color3.fromRGB(244, 238, 252))
	local wellColor = o.well or PASTELS[(order - 1) % #PASTELS + 1]
	local well = UIKit.well(f, 62, UDim2.fromOffset(11, 12), wellColor, icon, 3)
	if o.check and ART.check ~= "" then
		new("ImageLabel", { Name = "Check", BackgroundTransparency = 1, Image = ART.check, Size = UDim2.fromOffset(30, 30), Position = UDim2.new(1, -16, 1, -18), ZIndex = 5 }, well)
	end
	local textW = if btnText then -226 else -96
	local hasBar = o.progress ~= nil
	UIKit.label(f, {
		Name = "Title",
		Size = UDim2.new(1, textW, 0, if hasBar then 26 else 30),
		Position = UDim2.fromOffset(84, if hasBar then 7 else 10),
		Text = title,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 4,
	})
	UIKit.label(f, {
		Name = "Desc",
		Size = UDim2.new(1, textW, 0, if hasBar then 22 else 34),
		Position = UDim2.fromOffset(84, if hasBar then 33 else 42),
		Text = desc,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = UIKit.SOFT_INK,
		ZIndex = 4,
	})
	if hasBar then
		UIKit.progress(f, UDim2.new(1, textW - 4, 0, 16), UDim2.fromOffset(84, 60), o.progress :: number, o.progressColor or UIKit.GREEN, 4)
	end
	if btnText and onClick then
		-- a coin price ("💰400K") gets the rendered coin instead of the emoji
		local caption, btnIcon = btnText, o.btnIcon
		local price = string.match(btnText, "^💰(.+)$")
		if price and not btnIcon then
			caption, btnIcon = price, ART.coin
		end
		local b = UIKit.button(f, {
			name = "Btn",
			size = UDim2.fromOffset(128, 58),
			pos = UDim2.new(1, -10, 0.5, -5),
			anchor = Vector2.new(1, 0.5),
			color = btnColor or UIKit.PINK,
			text = caption,
			icon = btnIcon,
			layout = "row",
			onClick = onClick,
		})
		b.ZIndex = 5
	end
	return f
end

-- Section pill inside a list.
function UIKit.header(parent: Instance, order: number, text: string, color: Color3?): Frame
	local f: Frame = new("Frame", { Name = "Header", Size = UDim2.new(1, -8, 0, 36), BackgroundTransparency = 1, LayoutOrder = order, ZIndex = 7 }, parent)
	local bg = jellyBg(f, ART.pill, UIKit.PILL_SLICE, color or UIKit.LILAC, 36 / 128, 1)
	UIKit.gradient(bg, WHITE, Color3.fromRGB(236, 230, 246))
	UIKit.label(f, { Name = "Text", Size = UDim2.new(1, -28, 1, -10), Position = UDim2.fromOffset(14, 5), Text = text, ZIndex = 2 })
	return f
end

-- Toast pill. The caller owns lifetime (see UIKit.dismiss).
function UIKit.toast(list: Instance, text: string, color: Color3, order: number): Frame
	local f: Frame = new("Frame", { Name = "Toast", Size = UDim2.new(1, 0, 0, 40), BackgroundTransparency = 1, LayoutOrder = order }, list)
	UIKit.shadow(f, 16, 4, 0.34, 0)
	local lip = jellyBg(f, ART.pill, UIKit.PILL_SLICE, shade(color, 0.8), 40 / 128, 1)
	lip.Position = UDim2.fromOffset(0, 3)
	jellyBg(f, ART.pill, UIKit.PILL_SLICE, color, 40 / 128, 2)
	UIKit.gloss(f, 40 / 175, 3, 0.7)
	UIKit.label(f, { Name = "Text", Size = UDim2.new(1, -28, 1, -10), Position = UDim2.fromOffset(14, 5), Text = text, ZIndex = 4 })
	local s = new("UIScale", { Scale = 0.5 }, f)
	tweenScale(s, 1, 0.28, Enum.EasingStyle.Back)
	return f
end

-- Shrink an element away, then destroy it.
function UIKit.dismiss(f: GuiObject)
	local s = f:FindFirstChildOfClass("UIScale") or new("UIScale", {}, f)
	TweenService:Create(s, TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Scale = 0 }):Play()
	task.delay(0.22, function()
		f:Destroy()
	end)
end

return UIKit
