--!strict
-- UIController: mobile-first HUD. Always visible = 3 things only:
--   (1) coin counter (top center)  (2) Lock button (right thumb)  (3) left menu cluster
-- Everything else (shop, Foldex, settings, Pep menu, tug, toasts, banners) opens from those or
-- appears briefly. Icons + numbers over text; every button has hover/press/release + sound.
local GuiService = game:GetService("GuiService")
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

local UIController = {}
local Sound: any
local me = Players.LocalPlayer
local camera = Workspace.CurrentCamera

local UIKit = require(script.Parent.UIKit)

local INK = UIKit.INK
local SOFT_INK = UIKit.SOFT_INK
local LILAC = UIKit.LILAC
local PINK = UIKit.PINK
local GREEN = UIKit.GREEN
local GREY = UIKit.GREY
local GOLD = UIKit.GOLD
local BLUE = UIKit.BLUE
local ORANGE = UIKit.ORANGE
local PURPLE = UIKit.PURPLE
local FONT = UIKit.FONT
local WHITE = Color3.new(1, 1, 1)
local DEEP_INK = Color3.fromRGB(45, 22, 75)
local LIP = Color3.fromRGB(205, 190, 235)

-- builders + art live in UIKit (the candy design system)
local new = UIKit.new
local corner = UIKit.corner
local stroke = UIKit.stroke
local label = UIKit.label
local outline = UIKit.outline
local tweenScale = UIKit.tweenScale
local button = UIKit.button
local jellyBg = UIKit.jellyBg
local card = UIKit.card
local header = UIKit.header
local UI_ART = UIKit.ART
local TILE_SLICE = UIKit.TILE_SLICE
local PILL_SLICE = UIKit.PILL_SLICE

-- A rendered icon when it has been uploaded, otherwise the emoji it replaces.
local function artOr(id: string, emoji: string): string
	return if id ~= "" then id else emoji
end

-- The uploaded render for an emoji icon (UIKit's emoji map), or nil when it is still plain emoji.
local function iconArt(icon: string): string?
	local art = UIKit.artFor(icon)
	return if art ~= icon and string.find(art, "rbxassetid://", 1, true) then art else nil
end

-- A rendered icon filling `parent` (a label that would otherwise show the emoji as text).
local function artImage(parent: GuiObject, image: string, z: number): ImageLabel
	local img = Instance.new("ImageLabel")
	img.Name = "Art"
	img.BackgroundTransparency = 1
	img.Image = image
	img.ScaleType = Enum.ScaleType.Fit
	img.Size = UDim2.new(1, -4, 1, -4)
	img.Position = UDim2.fromOffset(2, 2)
	img.ZIndex = z
	img.Parent = parent
	return img
end

-- Button text: the emoji is only needed while the button has no rendered icon.
local function tag(id: string, emoji: string, text: string): string
	return if id ~= "" then text else `{emoji} {text}`
end

local gui: ScreenGui
local coinFrame: Frame
local coinLabel: TextLabel
local rateLabel: TextLabel
local coinIconScale: UIScale
local lockBtn: TextButton
local putDownBtn: TextButton
local toastList: Frame
local bannerLabel: TextLabel
local bannerScale: UIScale
local bannerFrame: Frame
local bannerBurst: ImageLabel?
local hintFrame: Frame
local calloutLabel: TextLabel
local edgeStroke: UIStroke
local hintLabel: TextLabel
local panels: { [string]: Frame } = {}
local shopList: ScrollingFrame
local foldexGrid: Frame
local foldexHeader: TextLabel
local rarityRow: Frame
local pepMenu: Frame
local tugFrame: Frame

local displayedCoins = 0
local coinHold = 0
local coinHoldExpire = 0
local counterPauseUntil = 0
local bannerToken = 0


-- ---------- toasts / banners / glow ----------

local TOAST_COLORS = {
	info = Color3.fromRGB(255, 255, 255),
	good = Color3.fromRGB(200, 255, 205),
	error = Color3.fromRGB(255, 215, 215),
	alert = Color3.fromRGB(255, 220, 170),
	soft = Color3.fromRGB(230, 220, 255),
}

function UIController.toast(text: string, kind: string?)
	local f = UIKit.toast(toastList, text, TOAST_COLORS[kind or "info"] or TOAST_COLORS.info, -math.floor(os.clock() * 100))
	local older = {}
	for _, c in toastList:GetChildren() do
		if c:IsA("Frame") and c ~= f then
			table.insert(older, c)
		end
	end
	if #older >= 4 then
		older[1]:Destroy()
	end
	task.delay(3.4, function()
		if f.Parent then
			UIKit.dismiss(f)
		end
	end)
end

function UIController.banner(text: string, color: Color3?, seconds: number?)
	bannerToken += 1
	local token = bannerToken
	local c = color or WHITE
	bannerLabel.Text = text
	bannerLabel.TextColor3 = c
	if bannerBurst then
		bannerBurst.ImageColor3 = c:Lerp(WHITE, 0.4)
	end
	bannerFrame.Visible = true
	bannerScale.Scale = 1.4
	tweenScale(bannerScale, 1, 0.3, Enum.EasingStyle.Back)
	task.delay(seconds or 2.2, function()
		if token == bannerToken then
			bannerFrame.Visible = false
		end
	end)
end

function UIController.callout(text: string, color: Color3?)
	calloutLabel.Text = text
	calloutLabel.TextColor3 = color or Color3.fromRGB(255, 235, 140)
	calloutLabel.Visible = true
	local s = calloutLabel:FindFirstChildOfClass("UIScale") :: UIScale
	s.Scale = 1.3
	tweenScale(s, 1, 0.3, Enum.EasingStyle.Back)
	local t = text
	task.delay(4, function()
		if calloutLabel.Text == t then
			calloutLabel.Visible = false
		end
	end)
end

function UIController.edgeGlow(color: Color3, seconds: number)
	edgeStroke.Color = color
	edgeStroke.Transparency = 0.15
	TweenService:Create(edgeStroke, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 1 }):Play()
end

function UIController.goldenCountdown(at: number)
	task.spawn(function()
		while true do
			local left = math.ceil(at - Workspace:GetServerTimeNow())
			if left <= 0 then
				break
			end
			UIController.banner(`⚠️ GOLDEN RIBOSOME IN {left}!`, GOLD, 1.1)
			UIController.edgeGlow(GOLD, 0.9)
			task.wait(1)
		end
	end)
end

function UIController.setHint(text: string?)
	if text then
		hintLabel.Text = text
		hintFrame.Visible = true
	else
		hintFrame.Visible = false
	end
end

-- Floating text in the world (e.g. "+15/s" on bank) that pops 140% -> 100% then floats up.
function UIController.worldPop(pos: Vector3, text: string, color: Color3, seconds: number?)
	if State.noRewards() and string.find(text, "💰") then
		return
	end
	local att = Instance.new("Attachment")
	att.WorldPosition = pos
	att.Parent = Workspace.Terrain
	local bb = new("BillboardGui", { Size = UDim2.fromOffset(200, 50), AlwaysOnTop = true, LightInfluence = 0, MaxDistance = 90 }, att)
	bb.Adornee = att
	local l = label(bb, { Size = UDim2.fromScale(1, 1), Text = text, TextColor3 = color, TextStrokeTransparency = 0.1 })
	local s = new("UIScale", { Scale = 1.4 }, l)
	tweenScale(s, 1, 0.25, Enum.EasingStyle.Back)
	local dur = seconds or 1.2
	TweenService:Create(bb, TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { StudsOffset = Vector3.new(0, 2.5, 0) }):Play()
	task.delay(dur * 0.6, function()
		TweenService:Create(l, TweenInfo.new(dur * 0.4), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	end)
	task.delay(dur + 0.1, function()
		att:Destroy()
	end)
end

-- Coins fly from pads to the HUD along curves, 30 ms apart; each ting climbs; counter rolls.
function UIController.coinBurst(d: any)
	if State.noRewards() then
		return
	end
	local amount: number = d.amount or 0
	local sources: { Vector3 } = d.from or {}
	if #sources == 0 then
		sources = { d.plate }
	end
	local count = math.clamp(#sources * 2, 4, 16)
	coinHold += amount
	coinHoldExpire = os.clock() + 2.5
	local inset = GuiService:GetGuiInset()
	local target = coinFrame.AbsolutePosition + Vector2.new(30, coinFrame.AbsoluteSize.Y / 2)
	local chunk = amount / count
	for i = 1, count do
		task.delay((i - 1) * 0.03, function()
			local src = sources[((i - 1) % #sources) + 1]
			local vp, onScreen = camera:WorldToViewportPoint(src + Vector3.new(0, 2, 0))
			local start = if onScreen then Vector2.new(vp.X, vp.Y) - inset else Vector2.new(camera.ViewportSize.X / 2, camera.ViewportSize.Y * 0.7)
			local coin = new("ImageLabel", {
				BackgroundTransparency = 1,
				Image = UI_ART.coin,
				Size = UDim2.fromOffset(40, 40),
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromOffset(start.X, start.Y),
				Rotation = math.random(-30, 30),
				ZIndex = 20,
			}, gui)
			local ctrl = (start + target) / 2 + Vector2.new((math.random() - 0.5) * 200, -120)
			local t0 = os.clock()
			local dur = 0.45 + math.random() * 0.1
			local conn
			conn = RunService.RenderStepped:Connect(function()
				local a = math.clamp((os.clock() - t0) / dur, 0, 1)
				local e = a * a
				local p = start:Lerp(ctrl, e):Lerp(ctrl:Lerp(target, e), e)
				coin.Position = UDim2.fromOffset(p.X, p.Y)
				if a >= 1 then
					conn:Disconnect()
					coin:Destroy()
					coinHold = if i == count then 0 else math.max(0, coinHold - chunk)
					Sound.ladder("CoinTing", 1, 0.4)
					coinIconScale.Scale = 1.35
					tweenScale(coinIconScale, 1, 0.2, Enum.EasingStyle.Back)
					if i == count and d.big then
						counterPauseUntil = os.clock() + 0.1 -- hitstop on the counter
						UIController.edgeGlow(GOLD, 0.8)
						Sound.duck(1)
					end
				end
			end)
		end)
	end
end

-- ---------- panels ----------

local function closePanels()
	for _, p in panels do
		p.Visible = false
	end
end

local function makePanel(name: string, title: string): (Frame, ScrollingFrame)
	local frame, list = UIKit.panel(gui, name, title)
	panels[name] = frame
	return frame, list
end

local function openPanel(name: string)
	local p = panels[name]
	local wasOpen = p.Visible
	closePanels()
	p.Visible = not wasOpen
	if p.Visible then
		local s = p:FindFirstChildOfClass("UIScale") or new("UIScale", {}, p)
		s.Scale = 0.85
		tweenScale(s, 1, 0.2, Enum.EasingStyle.Back)
		if name == "Shop" then
			UIController.fillShop()
		elseif name == "Foldex" then
			UIController.fillFoldex()
		elseif name == "Tasks" then
			UIController.fillQuests()
		elseif name == "Robux" then
			UIController.fillRobux()
		end
	end
end


-- ---------- 💎 Robux shop ----------
-- Prices come live from Roblox (whatever the owner set on the dashboard); id 0 = "Soon".
-- Honest copy only: what you get, the price, no timers, no "last chance".

local robuxList: ScrollingFrame
-- card look for anything already owned / finished: mint well + a tick
local DONE: UIKit.CardOpts = { well = Color3.fromRGB(200, 245, 212), check = true }
local priceCache: { [string]: number | boolean } = {} -- "pass:<id>" / "product:<id>" -> price, false = fetching
local ROBUX_GREEN = Color3.fromRGB(60, 190, 90)

local function livePrice(kind: string, id: number): number?
	local key = `{kind}:{id}`
	local cached = priceCache[key]
	if type(cached) == "number" then
		return cached
	end
	if cached == nil then
		priceCache[key] = false
		task.spawn(function()
			local ok, info = pcall(function()
				return game:GetService("MarketplaceService")
					:GetProductInfo(id, if kind == "pass" then Enum.InfoType.GamePass else Enum.InfoType.Product)
			end)
			if ok and info and type(info.PriceInRobux) == "number" then
				priceCache[key] = info.PriceInRobux
				if panels.Robux and panels.Robux.Visible then
					UIController.fillRobux()
				end
			else
				priceCache[key] = nil -- try again next time the shop opens
			end
		end)
	end
	return nil
end

function UIController.fillRobux()
	for _, c in robuxList:GetChildren() do
		if c:IsA("Frame") or c:IsA("TextLabel") then
			c:Destroy()
		end
	end
	local d = State.data
	local purchase = Remotes.get("Purchase")
	local o = 0
	local function nextOrder(): number
		o += 1
		return o
	end
	header(robuxList, nextOrder(), "⭐ Passes — yours forever", Color3.fromRGB(255, 236, 170))
	local passes = d.passes or {}
	for _, name in Config.Monetization.PassOrder do
		local pass = Config.Monetization.GamePasses[name]
		if passes[name] then
			card(robuxList, nextOrder(), pass.icon, pass.name, "Owned ✓ Thank you!", nil, nil, nil, DONE)
		elseif pass.id == 0 then
			card(robuxList, nextOrder(), pass.icon, pass.name, pass.desc, "Soon", GREY, function()
				UIController.toast("Coming soon!", "info")
			end)
		else
			local price = livePrice("pass", pass.id)
			card(robuxList, nextOrder(), pass.icon, pass.name, pass.desc, if price then `R$ {price}` else "R$ …", ROBUX_GREEN, function()
				purchase:FireServer("pass:" .. name)
			end)
		end
	end
	header(robuxList, nextOrder(), "💰 Coin packs — exact amount shown", Color3.fromRGB(255, 236, 170))
	local perSec = d.incomePerSecond or 0
	for _, name in Config.Monetization.ProductOrder do
		local p = Config.Monetization.Products[name]
		local amount = PepMath.coinPack(perSec, p.minutes, p.min)
		local desc = `+💰{Format.abbrev(amount)} right now`
		if p.id == 0 then
			card(robuxList, nextOrder(), p.icon, p.name, desc, "Soon", GREY, function()
				UIController.toast("Coming soon!", "info")
			end)
		else
			local price = livePrice("product", p.id)
			card(robuxList, nextOrder(), p.icon, p.name, desc, if price then `R$ {price}` else "R$ …", ROBUX_GREEN, function()
				purchase:FireServer("product:" .. name)
			end)
		end
	end
	card(robuxList, nextOrder(), "👫", "Private servers", "Play with just your friends — on the game's page.", nil, nil, nil)
	label(robuxList, {
		Size = UDim2.new(1, 0, 0, 40),
		LayoutOrder = nextOrder(),
		ZIndex = 7,
		TextColor3 = Color3.fromRGB(130, 110, 160),
		Text = "No random boxes, ever. Nothing here wins fights —\nevery Pep can still be stolen and defended the same way.",
	})
end

function UIController.openRobuxShop()
	for _, p in panels do
		p.Visible = false
	end
	local p = panels.Robux
	p.Visible = true
	local s = p:FindFirstChildOfClass("UIScale") or new("UIScale", {}, p)
	s.Scale = 0.85
	tweenScale(s, 1, 0.2, Enum.EasingStyle.Back)
	UIController.fillRobux()
end

-- ---------- Tasks & gifts panel ----------

local questList: ScrollingFrame
local questBadge: Frame
local giftDescs: { [number]: TextLabel } = {}
local giftReadyShown: { [number]: boolean } = {}

local function giftReady(g: any): boolean
	return not g.claimed and Workspace:GetServerTimeNow() >= g.readyAt
end

local function clockText(seconds: number): string
	local s = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", s // 60, s % 60)
end

function UIController.refreshQuestBadge()
	local d = State.data
	local any = false
	for _, g in d.gifts or {} do
		if giftReady(g) then
			any = true
		end
	end
	for _, t in d.tasks or {} do
		if not t.claimed and t.progress >= t.goal then
			any = true
		end
	end
	questBadge.Visible = any
end

function UIController.fillQuests()
	for _, c in questList:GetChildren() do
		if c:IsA("Frame") or c:IsA("TextLabel") then
			c:Destroy()
		end
	end
	table.clear(giftDescs)
	local d = State.data
	local o = 0
	local function nextOrder(): number
		o += 1
		return o
	end
	local boost = d.friendBoost or 0
	card(
		questList,
		nextOrder(),
		artOr(UI_ART.friends, "👫"),
		if boost > 0 then `Friend boost: +{math.floor(boost * 100 + 0.5)}% coins!` else "Play with friends",
		if boost > 0 then "Thanks for playing together!" else "+10% coins for each friend in your server",
		nil,
		nil,
		nil,
		{ well = Color3.fromRGB(255, 214, 232) }
	)
	local login = d.login
	if login and login.count > 0 then
		card(
			questList,
			nextOrder(),
			"📅",
			`Visit day {login.slot}/{login.days}`,
			`Day {login.days} gift is a free Pep! (never resets)`,
			nil,
			nil,
			nil,
			{ well = Color3.fromRGB(255, 236, 170), progress = login.slot / math.max(1, login.days), progressColor = GOLD }
		)
	end
	header(questList, nextOrder(), "🎁 Playtime gifts")
	for i, g in d.gifts or {} do
		local isPep = g.kind == "pep"
		local isSpin = g.kind == "spin"
		local title = if isPep then "A free Pep with a special coat!" elseif isSpin then "A bonus Lucky Wheel spin!" else "A bag of coins"
		local icon = if isPep then "🐣" elseif isSpin then Config.Bonus.icons.spin else artOr(UI_ART.gift, "🎁")
		local f
		if g.claimed then
			f = card(questList, nextOrder(), icon, title, "Opened ✓", nil, nil, nil, DONE)
		elseif giftReady(g) then
			f = card(questList, nextOrder(), icon, title, "Ready!", "Open!", GREEN, function()
				Remotes.get("ClaimGift"):FireServer(i)
			end, { well = Color3.fromRGB(255, 236, 170) })
		else
			f = card(questList, nextOrder(), icon, title, `Opens in {clockText(g.readyAt - Workspace:GetServerTimeNow())}`, nil, nil, nil)
			giftDescs[i] = f:FindFirstChild("Desc") :: TextLabel
		end
		giftReadyShown[i] = giftReady(g)
	end
	header(questList, nextOrder(), "📋 Today's Lab Tasks (same for everyone!)")
	for i, t in d.tasks or {} do
		local reward = if State.noRewards() then "" else `  ·  💰{Format.abbrev(t.reward or 0)}`
		if t.claimed then
			card(questList, nextOrder(), t.icon, t.text, "Done ✓", nil, nil, nil, DONE)
		elseif t.progress >= t.goal then
			card(questList, nextOrder(), t.icon, t.text, `{t.goal}/{t.goal}{reward}`, "Claim!", GREEN, function()
				Remotes.get("ClaimTask"):FireServer(i)
			end, { well = Color3.fromRGB(200, 245, 212), progress = 1 })
		else
			card(questList, nextOrder(), t.icon, t.text, `{t.progress}/{t.goal}{reward}`, nil, nil, nil, { progress = t.progress / math.max(1, t.goal), progressColor = BLUE })
		end
	end
	label(questList, {
		Size = UDim2.new(1, 0, 0, 26),
		LayoutOrder = nextOrder(),
		ZIndex = 7,
		TextColor3 = Color3.fromRGB(130, 110, 160),
		Text = "New tasks every day. Gifts restart each time you play.",
	})
end

local evolveConfirm: Frame

function UIController.fillShop()
	for _, c in shopList:GetChildren() do
		if c:IsA("Frame") then
			c:Destroy()
		end
	end
	local d = State.data
	local purchase = Remotes.get("Purchase")
	local coins = d.coins or 0
	local function canAfford(cost: number?): Color3
		return if cost and coins >= cost then GREEN else GREY
	end
	local o = 0
	local function nextOrder(): number
		o += 1
		return o
	end

	local lvl = d.membraneLevel or 1
	local cur = Config.Membrane.levels[lvl]
	local nxt = Config.Membrane.levels[lvl + 1]
	if nxt then
		card(
			shopList,
			nextOrder(),
			artOr(UI_ART.bubble, "🫧"),
			`Bubble Lv{lvl + 1}: {nxt.name}`,
			`Locks for {nxt.lock}s (now {cur.lock}s)`,
			`💰{Format.abbrev(nxt.cost)}`,
			canAfford(nxt.cost),
			function()
				purchase:FireServer("membrane")
			end
		)
	else
		card(shopList, nextOrder(), "🌈", `Bubble: {cur.name}`, "Your bubble is maxed!", nil, nil, nil, DONE)
	end

	local padCost = d.padUpgradeCost
	if padCost and (d.floor1Pads or d.padCount or 8) < Config.Pads.max then
		card(
			shopList,
			nextOrder(),
			"🧪",
			`+{Config.Pads.perUpgrade} Pads`,
			`Ground floor: {d.floor1Pads or d.padCount or 8}/{Config.Pads.max}`,
			`💰{Format.abbrev(padCost)}`,
			canAfford(padCost),
			function()
				purchase:FireServer("pads")
			end
		)
	end

	for _, kind in Config.TrapOrder do
		local trap = Config.Traps[kind]
		if d.trap == kind then
			card(shopList, nextOrder(), trap.icon, trap.name, "At your door now! ✓", nil, nil, nil, DONE)
		else
			card(
				shopList,
				nextOrder(),
				trap.icon,
				`Door trap: {trap.name}`,
				"Only catches visitors, never you",
				`💰{Format.abbrev(trap.cost)}`,
				canAfford(trap.cost),
				function()
					purchase:FireServer("trap:" .. kind)
				end
			)
		end
	end

	-- extra stories: bought at the Lab Lift console in your Lab (this card just points there)
	for n = 2, #Config.Floors do
		local f = Config.Floors[n]
		local built = if n == 2 then d.floor2 else d.floor3
		local below = n == 2 or d.floor2
		if built then
			card(shopList, nextOrder(), f.icon, f.name, `Built! +{f.pads} pads. Ride the ⬆️ Lab Lift.`, nil, nil, nil, DONE)
		else
			card(
				shopList,
				nextOrder(),
				f.icon,
				`{f.name} (💰{Format.abbrev(f.price)})`,
				if below then `+{f.pads} pads. Build it at the ⬆️ Lab Lift in your Lab.` else `Build the {Config.Floors[n - 1].name} first.`,
				nil,
				nil,
				nil,
				{ progress = math.clamp((d.coins or 0) / f.price, 0, 1), progressColor = ORANGE }
			)
		end
	end

	-- defenses
	local D = Config.Defense
	if d.alarm then
		card(shopList, nextOrder(), "🚨", "Lab Alarm", "Installed ✓ You'll know when someone walks in.", nil, nil, nil, DONE)
	else
		card(shopList, nextOrder(), "🚨", "Lab Alarm", "Siren + warning when anyone enters your Lab", `💰{Format.abbrev(D.alarmCost)}`, canAfford(D.alarmCost), function()
			purchase:FireServer("defense:alarm")
		end)
	end
	local turrets = d.turrets or 0
	local tCost = D.turretCosts[turrets + 1]
	if tCost then
		card(
			shopList,
			nextOrder(),
			UI_ART.turret,
			`Bubble Turret #{turrets + 1}`,
			`Bubbles intruders in your Lab ({D.freeze}s freeze)`,
			`💰{Format.abbrev(tCost)}`,
			canAfford(tCost),
			function()
				purchase:FireServer("defense:turret")
			end
		)
	else
		card(shopList, nextOrder(), UI_ART.turret, "Bubble Turrets", `{turrets}/{#D.turretCosts} on guard ✓`, nil, nil, nil, DONE)
	end

	-- Hat Wardrobe (cosmetic; wear from the Pep menu)
	local owned = {}
	for _, h in d.hats or {} do
		owned[h] = true
	end
	for _, h in Config.HatShop do
		if owned[h.id] then
			card(shopList, nextOrder(), h.icon, h.name, "In your wardrobe ✓ Tap a Pep → 🎩", nil, nil, nil, DONE)
		else
			card(shopList, nextOrder(), h.icon, `Hat: {h.name}`, "Cosmetic — wear it on any of your Peps", `💰{Format.abbrev(h.cost)}`, canAfford(h.cost), function()
				purchase:FireServer("hat:" .. h.id)
			end)
		end
	end

	if d.wand then
		card(shopList, nextOrder(), "🪄", "Bubble Wand", "Yours! Tap it at a thief carrying a Pep.", nil, nil, nil, DONE)
	else
		card(
			shopList,
			nextOrder(),
			"🪄",
			"Bubble Wand",
			"Bubble a thief for 2s so you can catch them",
			`💰{Format.abbrev(Config.Wand.cost)}`,
			canAfford(Config.Wand.cost),
			function()
				purchase:FireServer("wand")
			end
		)
	end

	local evolves = d.evolves or 0
	local cost = d.evolveCost or PepMath.evolveCost(evolves)
	card(
		shopList,
		nextOrder(),
		artOr(UI_ART.rocket, "🚀"),
		`Evolve! (×{PepMath.multiplier(evolves + 1)} coins forever)`,
		"New Lab theme. Coins & Peps reset, Foldex stays.",
		`💰{Format.abbrev(cost)}`,
		canAfford(cost),
		function()
			evolveConfirm.Visible = true
		end
	)

	card(shopList, nextOrder(), UI_ART.gem, "Robux Shop", "2× Coins, pads, cosmetics & coin packs", "Open", Color3.fromRGB(80, 200, 160), function()
		UIController.openRobuxShop()
	end)
	card(shopList, nextOrder(), "👫", "Play with friends", "Private servers are on the game's page.", nil, nil, nil)
	local policy = d.policy
	if policy and policy.communityText then
		card(shopList, nextOrder(), "💬", "Community Server", "Join our Community Server — link on the game's page.", nil, nil, nil)
	end
end

local function recipeText(shapeId: string): string
	if shapeId == "star" then
		return "2 friends + same rarity"
	end
	local keys = {}
	for key, s in Config.Recipes do
		if s == shapeId then
			table.insert(keys, key)
		end
	end
	table.sort(keys)
	local k = keys[1]
	if not k then
		return "?"
	end
	local lo, hi = string.match(k, "(%d+)-(%d+)")
	local a = Config.Rarities[tonumber(lo) :: number].name
	local b = Config.Rarities[tonumber(hi) :: number].name
	return `{a} + {b}`
end

local foldexCards: { [string]: { vp: ViewportFrame, name: TextLabel, recipe: TextLabel, badge: ImageLabel?, discovered: boolean? } } = {}
local indexHeader: TextLabel
local indexCells: { [string]: TextLabel } = {}
local INDEX_GREY = Color3.fromRGB(225, 220, 232)

-- column order of the Pep Index grid: plain first, then coats by strength
local function indexColumns(): { { id: string?, icon: string, color: Color3 } }
	local cols: { { id: string?, icon: string, color: Color3 } } = { { id = nil, icon = "⚪", color = Color3.fromRGB(255, 255, 255) } }
	for _, m in Config.Mutations do
		table.insert(cols, { id = m.id, icon = m.icon, color = m.color })
	end
	return cols
end

local function fillViewport(vp: ViewportFrame, shapeId: string, discovered: boolean)
	for _, c in vp:GetChildren() do
		if c:IsA("Model") or c:IsA("Camera") then
			c:Destroy()
		end
	end
	local data = { id = "fx_" .. shapeId, rarity = 3, chain = 7, colors = { 1, 4, 7, 10, 13, 16, 19 }, shape = shapeId }
	local model = PepBuilder.build(data, not discovered)
	model.Parent = vp
	local cf, size = model:GetBoundingBox()
	local dist = math.max(size.X, size.Y, size.Z) * 1.3 + 3
	local cam = Instance.new("Camera")
	cam.FieldOfView = 40
	cam.CFrame = CFrame.lookAt(cf.Position + Vector3.new(dist * 0.35, size.Y * 0.25, -dist), cf.Position)
	cam.Parent = vp
	vp.CurrentCamera = cam
end

function UIController.fillFoldex()
	local d = State.data
	local found = 0
	for _, shape in Config.Shapes do
		local discovered = d.foldex ~= nil and d.foldex[shape.id] == true
		if discovered then
			found += 1
		end
		local c = foldexCards[shape.id]
		if c and c.discovered ~= discovered then
			fillViewport(c.vp, shape.id, discovered)
			c.discovered = discovered
			-- shapes with a rendered icon wear it as a badge on the stage; the rest keep the emoji
			if c.badge then
				c.badge.Visible = discovered
			end
			c.name.Text = if not discovered then "???" elseif c.badge then shape.name else `{shape.icon} {shape.name}`
			c.recipe.Text = if discovered then recipeText(shape.id) else (if shape.duoOnly then "👫 secret duo fold" else "🤫 find the recipe")
		end
	end
	foldexHeader.Text = `Folds found: {found}/{#Config.Shapes}`
	local idx = d.index or {}
	local idxFound = 0
	for key, cell in indexCells do
		local has = idx[key] == true
		if has then
			idxFound += 1
		end
		cell.BackgroundColor3 = if has then (cell:GetAttribute("FoundColor") :: Color3) else INDEX_GREY
		local art = cell:FindFirstChild("Art") :: ImageLabel?
		if art then
			art.Visible = has
		end
		cell.Text = if not has then "?" elseif art then "" else (cell:GetAttribute("Icon") :: string)
	end
	local bonus = PepMath.indexBonus(idxFound)
	local nextAt = (math.floor(idxFound / Config.Index.milestoneEvery) + 1) * Config.Index.milestoneEvery
	indexHeader.Text = `📗 Pep Index {idxFound}/{PepMath.indexSize()}` .. (if bonus > 0 then `  ·  +{math.floor(bonus * 100 + 0.5)}% coins` else "")
		.. (if nextAt <= PepMath.indexSize() then `  ·  next bonus at {nextAt}` else "  ·  COMPLETE!")
	for i, dot in rarityRow:GetChildren() do
		if dot:IsA("TextLabel") then
			local idx = dot.LayoutOrder
			local has = d.rarities ~= nil and d.rarities[tostring(idx)] == true
			dot.BackgroundColor3 = if has then Config.Rarities[idx].color else Color3.fromRGB(210, 205, 220)
			dot.Text = if has then "" else "?"
		end
		local _ = i
	end
end

-- ---------- Pep menu (tap your own Pep) ----------

local menuPepId: string? = nil
local sellArmedUntil = 0

local function closePepMenu()
	pepMenu.Visible = false
	menuPepId = nil
end

function UIController.openPepMenu(model: Model)
	if model:GetAttribute("OwnerId") ~= me.UserId or model:GetAttribute("State") ~= "Pad" then
		return
	end
	menuPepId = model.Name
	sellArmedUntil = 0
	local data = {
		rarity = model:GetAttribute("Rarity") or 1,
		chain = model:GetAttribute("Chain") or 2,
		shape = model:GetAttribute("Shape") or "chain",
		colors = {},
		id = model.Name,
		golden = model:GetAttribute("Golden"),
		mut = model:GetAttribute("Mutation"),
	}
	local value = PepMath.sellValue(data :: any)
	local title = pepMenu:FindFirstChild("Title") :: TextLabel
	title.Text = model:GetAttribute("DisplayName") or "Pep"
	local sell = pepMenu:FindFirstChild("Sell") :: TextButton
	sell.Text = if State.noRewards() then "Trade" else `Trade {Format.abbrev(value)}` -- the button carries the coin icon
	local feed = pepMenu:FindFirstChild("Feed") :: TextButton
	local lvl = model:GetAttribute("Level") or 1
	local feedCost = model:GetAttribute("FeedCost")
	feed.Text = if type(feedCost) == "number"
		then tag(UI_ART.candy, "🍬", if State.noRewards() then `Feed → Lv{lvl + 1}` else `Feed → Lv{lvl + 1} · {Format.abbrev(feedCost)} coins`)
		else `⭐ Max level (Lv{lvl})`
	feed.BackgroundColor3 = if type(feedCost) == "number" and (State.data.coins or 0) >= feedCost then GREEN else GREY
	local buddy = pepMenu:FindFirstChild("Buddy") :: TextButton
	buddy.Text = tag(UI_ART.star, "⭐", if me:GetAttribute("BuddyId") == model.Name then "Buddy ✓" else "Buddy")
	local box = pepMenu:FindFirstChild("NameBox") :: TextBox
	box.Visible = false
	box.Text = ""
	local lock = pepMenu:FindFirstChild("Lock") :: TextButton?
	if lock then
		local locked = model:GetAttribute("Locked") == true
		local face = lock:FindFirstChild("Face")
		local img = face and face:FindFirstChild("Icon") :: ImageLabel?
		if img then
			img.Image = if locked then UI_ART.lock else UI_ART.unlock
		end
		lock.BackgroundColor3 = if locked then Color3.fromRGB(255, 205, 90) else Color3.fromRGB(236, 230, 246)
	end
	pepMenu.Visible = true
end

-- ---------- tug ----------

local tugRole = "owner"
local tugValue = 0
local tugEndsAt = 0

local function tugTap()
	Remotes.get("TugTap"):FireServer()
	Sound.ladder("TugTap", 1, 0.25)
	local tapBtn = tugFrame:FindFirstChild("Tap") :: TextButton
	local s = tapBtn:FindFirstChildOfClass("UIScale") :: UIScale
	s.Scale = 0.88
	tweenScale(s, 1, 0.12, Enum.EasingStyle.Back)
end

local function renderTug()
	local mine = if tugRole == "owner" then (tugValue + 1) / 2 else (1 - tugValue) / 2
	local bar = tugFrame:FindFirstChild("Bar") :: Frame
	local fill = bar:FindFirstChild("Fill") :: Frame
	TweenService:Create(fill, TweenInfo.new(0.08), { Size = UDim2.fromScale(math.clamp(mine, 0.02, 1), 1) }):Play()
end

-- ---------- build ----------

-- White jelly row with a lavender lip (settings rows; cards get theirs from UIKit.card).
local function rowBg(f: Frame)
	local lip = jellyBg(f, UI_ART.tile, TILE_SLICE, LIP, 0.3, 1)
	lip.Name = "Lip"
	lip.Size = UDim2.new(1, 0, 1, -4)
	lip.Position = UDim2.fromOffset(0, 4)
	local bg = jellyBg(f, UI_ART.tile, TILE_SLICE, WHITE, 0.3, 2)
	bg.Size = UDim2.new(1, 0, 1, -4)
	UIKit.gradient(bg, WHITE, Color3.fromRGB(244, 238, 252))
end

local function build()
	gui = new("ScreenGui", {
		Name = "HUD",
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
	}, me:WaitForChild("PlayerGui"))

	-- (1) coin counter: deep-ink jelly pill in a gold rim, rendered candy coin, two twinkles
	coinFrame = new("Frame", {
		Name = "Coins",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 8),
		Size = UDim2.fromOffset(236, 60),
		BackgroundTransparency = 1,
	}, gui)
	UIKit.shadow(coinFrame, 24, 5, 0.45, 0)
	local rim = jellyBg(coinFrame, UI_ART.pill, PILL_SLICE, WHITE, 60 / 128, 1)
	rim.Name = "Rim"
	rim.Size = UDim2.new(1, 8, 1, 8)
	rim.Position = UDim2.fromOffset(-4, -4)
	UIKit.gradient(rim, Color3.fromRGB(255, 232, 130), Color3.fromRGB(255, 160, 50))
	local pill = jellyBg(coinFrame, UI_ART.pill, PILL_SLICE, WHITE, 60 / 128, 2)
	UIKit.gradient(pill, Color3.fromRGB(104, 66, 158), Color3.fromRGB(62, 34, 104))
	UIKit.gloss(coinFrame, 60 / 175, 3, 0.35)
	local icon = new("ImageLabel", {
		Name = "CoinIcon",
		BackgroundTransparency = 1,
		Image = UI_ART.coin,
		Size = UDim2.fromOffset(56, 56),
		Position = UDim2.new(0, 2, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		ZIndex = 4,
	}, coinFrame)
	coinIconScale = new("UIScale", {}, icon)
	UIKit.sparkle(coinFrame, UDim2.fromOffset(14, 10), 20, 5, 0)
	UIKit.sparkle(coinFrame, UDim2.new(1, -14, 1, -10), 16, 5, 0.9)
	coinLabel = label(coinFrame, {
		Text = "0",
		Size = UDim2.new(1, -76, 0, 32),
		Position = UDim2.fromOffset(62, 4),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = WHITE,
		ZIndex = 4,
	})
	outline(coinLabel, Color3.fromRGB(40, 20, 70), 2)
	rateLabel = label(coinFrame, {
		Text = "+0/s",
		Size = UDim2.new(1, -76, 0, 18),
		Position = UDim2.fromOffset(62, 37),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Color3.fromRGB(255, 230, 150),
		ZIndex = 4,
	})

	-- (2) Lock button, right thumb zone (above the mobile jump button)
	lockBtn = button(gui, {
		name = "Lock",
		size = UDim2.fromOffset(108, 108),
		pos = UDim2.new(1, -24, 1, -200),
		anchor = Vector2.new(1, 1),
		color = PINK,
		text = "LOCK",
		icon = UI_ART.lock,
		iconScale = 0.62,
		layout = "stack",
		onClick = function()
			Remotes.get("RequestLock"):FireServer()
		end,
	})

	-- (2b) Put down: only while you carry a Pep, next to the lock button (Q on a keyboard)
	local keyHint = UserInputService.KeyboardEnabled and not UserInputService.TouchEnabled
	putDownBtn = button(gui, {
		name = "PutDown",
		size = UDim2.fromOffset(100, 100),
		pos = UDim2.new(1, -144, 1, -204),
		anchor = Vector2.new(1, 1),
		color = BLUE,
		text = if keyHint then "PUT DOWN (Q)" else "PUT DOWN",
		icon = UI_ART.pad,
		iconScale = 0.58,
		layout = "stack",
		onClick = function()
			Remotes.get("PutDown"):FireServer()
		end,
	})
	putDownBtn.Visible = false

	-- (3) left cluster
	local left = new(
		"Frame",
		{ Name = "Menu", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 10, 0.45, 0), Size = UDim2.fromOffset(62, 340), BackgroundTransparency = 1 },
		gui
	)
	new("UIListLayout", { Padding = UDim.new(0, 11), SortOrder = Enum.SortOrder.LayoutOrder }, left)
	local colors = { BLUE, Color3.fromRGB(255, 170, 60), GREEN, Color3.fromRGB(80, 200, 160), GREY }
	local menuIcons = { UI_ART.book, UI_ART.clip, UI_ART.bag, UI_ART.gem, UI_ART.gear }
	for i, name in { "Foldex", "Tasks", "Shop", "Robux", "Settings" } do
		local b = button(left, {
			name = name,
			size = UDim2.fromOffset(58, 58),
			color = colors[i],
			text = "",
			icon = menuIcons[i],
			iconScale = 1.18, -- renders carry ~15% margin, so overscale
			layout = "icon",
			onClick = function()
				openPanel(name)
			end,
		})
		b.LayoutOrder = i
		if name == "Tasks" then
			questBadge = new("Frame", {
				Name = "Badge",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.92, 0.1),
				Size = UDim2.fromOffset(22, 22),
				BackgroundColor3 = Color3.fromRGB(255, 60, 80),
				Visible = false,
				ZIndex = 6,
			}, b)
			corner(questBadge)
			stroke(questBadge, WHITE, 2.5)
			UIKit.gradient(questBadge, Color3.fromRGB(255, 150, 160), Color3.fromRGB(255, 50, 80))
			local pulse = new("UIScale", {}, questBadge)
			TweenService:Create(pulse, TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Scale = 1.25 }):Play()
		end
	end

	-- toasts, callouts, banner, hint, edge glow
	toastList = new(
		"Frame",
		{ AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 80), Size = UDim2.new(0.6, 0, 0, 220), BackgroundTransparency = 1, ZIndex = 16 },
		gui
	)
	new("UISizeConstraint", { MaxSize = Vector2.new(460, 220) }, toastList)
	new("UIListLayout", { Padding = UDim.new(0, 9), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center }, toastList)

	calloutLabel = label(gui, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 290),
		Size = UDim2.new(0.8, 0, 0, 40),
		Text = "",
		Visible = false,
		TextColor3 = Color3.fromRGB(255, 235, 140),
		ZIndex = 15,
	})
	outline(calloutLabel, DEEP_INK, 3)
	new("UIScale", {}, calloutLabel)

	bannerFrame = new("Frame", {
		Name = "Banner",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.36),
		Size = UDim2.new(0.8, 0, 0, 96),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 15,
	}, gui)
	bannerBurst = UIKit.burst(bannerFrame, UDim2.fromOffset(320, 320), WHITE, 1, 0.55)
	bannerLabel = label(bannerFrame, { Size = UDim2.fromScale(1, 1), Text = "", TextColor3 = WHITE, ZIndex = 2 })
	outline(bannerLabel, DEEP_INK, 4)
	bannerScale = new("UIScale", {}, bannerFrame)

	hintFrame = new("Frame", {
		Name = "Hint",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -120),
		Size = UDim2.new(0.6, 0, 0, 50),
		BackgroundTransparency = 1,
		Visible = false,
	}, gui)
	new("UISizeConstraint", { MaxSize = Vector2.new(430, 50) }, hintFrame)
	UIKit.shadow(hintFrame, 18, 4, 0.4, 0)
	local hintLip = jellyBg(hintFrame, UI_ART.pill, PILL_SLICE, LIP, 50 / 128, 1)
	hintLip.Position = UDim2.fromOffset(0, 4)
	jellyBg(hintFrame, UI_ART.pill, PILL_SLICE, WHITE, 50 / 128, 2)
	UIKit.gloss(hintFrame, 50 / 175, 3, 0.6)
	hintLabel = label(hintFrame, { Size = UDim2.new(1, -30, 1, -14), Position = UDim2.fromOffset(15, 7), Text = "", ZIndex = 4 })

	local edge = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 1 }, gui)
	edgeStroke = new("UIStroke", { Thickness = 18, Transparency = 1, Color = GOLD, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, edge)

	-- Shop
	local _, list = makePanel("Shop", "🛒 Shop")
	shopList = list
	new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, shopList)

	-- ⚡ Admin events (button only shows for admins; the server re-checks every command)
	local _, alist = makePanel("Admin", "⚡ Admin Events")
	new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, alist)
	local E = Config.AdminEvents
	local o = 0
	local function adminCard(icon: string, title: string, desc: string, cmd: string, arg: string?)
		o += 1
		card(alist, o, icon, title, desc, "Go!", PURPLE, function()
			Remotes.get("AdminCommand"):FireServer(cmd, arg)
		end)
	end
	adminCard("✨", "Golden Ribosome", "Start a Golden rush right now", "golden", nil)
	adminCard("🍀", "Lucky Belt", `Belt luck ×{E.luckMult} for {E.luckSeconds // 60} min`, "luck", nil)
	adminCard("💰", "Coin Party", `Everyone earns ×{E.coinsMult} for {E.coinsSeconds // 60} min`, "coins", nil)
	adminCard("🌧️", "Pep Rain", `{E.rainCount} lucky Peps pour onto the belt`, "rain", nil)
	adminCard("🦝", "Bead Bandit", "Send a Bandit raid at an unlocked Lab now", "bandit", nil)
	for _, id in Config.Weather.order do
		local m = PepMath.mutation(id)
		if m then
			adminCard(m.icon, Config.Weather.names[id], `Start {m.name} weather now`, "weather", id)
		end
	end
	for _, id in Config.Weather.order do
		local m = PepMath.mutation(id)
		if m then
			adminCard(m.icon, `{m.name} Storm`, `Every Pep on every pad turns {m.name} (×{m.mult})`, "coat", id)
		end
	end
	local adminBtn = button(gui, {
		name = "AdminButton",
		size = UDim2.fromOffset(52, 52),
		pos = UDim2.new(1, -12, 0, 72),
		anchor = Vector2.new(1, 0),
		color = PURPLE,
		text = "",
		icon = UI_ART.bolt,
		iconScale = 1.1,
		layout = "icon",
		onClick = function()
			openPanel("Admin")
		end,
	})
	adminBtn.Visible = me:GetAttribute("IsAdmin") == true
	me:GetAttributeChangedSignal("IsAdmin"):Connect(function()
		adminBtn.Visible = me:GetAttribute("IsAdmin") == true
	end)

	-- 💎 Robux shop
	local _, rlist = makePanel("Robux", "💎 Robux Shop")
	robuxList = rlist
	new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, robuxList)

	-- Tasks & gifts
	local _, qlist = makePanel("Tasks", "📋 Tasks & Gifts")
	questList = qlist
	new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, questList)

	-- Evolve confirm (plain, honest copy — no pressure)
	evolveConfirm = new("Frame", {
		Name = "EvolveConfirm",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(410, 250),
		Visible = false,
		ZIndex = 20,
	}, gui)
	UIKit.slab(evolveConfirm, 0.3, ORANGE, PINK)
	local evolveBurst = UIKit.burst(evolveConfirm, UDim2.fromOffset(170, 170), GOLD, 3, 0.75)
	if evolveBurst then
		evolveBurst.Position = UDim2.new(0.5, 0, 0, 46)
	end
	UIKit.well(evolveConfirm, 70, UDim2.new(0.5, -35, 0, 12), Color3.fromRGB(255, 226, 190), artOr(UI_ART.rocket, "🚀"), 4)
	label(evolveConfirm, { Size = UDim2.new(1, -32, 0, 32), Position = UDim2.fromOffset(16, 88), ZIndex = 4, Text = "Launch your Lab?" })
	label(evolveConfirm, {
		Size = UDim2.new(1, -36, 0, 52),
		Position = UDim2.fromOffset(18, 122),
		ZIndex = 4,
		TextColor3 = SOFT_INK,
		Text = "Coins & Peps reset. Your Foldex and upgrades stay.\nCoins earn more forever!",
	})
	button(evolveConfirm, {
		size = UDim2.fromOffset(160, 56),
		pos = UDim2.new(0.5, -8, 1, -22),
		anchor = Vector2.new(1, 1),
		color = ORANGE,
		text = tag(UI_ART.rocket, "🚀", "Launch!"),
		icon = UI_ART.rocket,
		layout = "row",
		onClick = function()
			evolveConfirm.Visible = false
			closePanels()
			Remotes.get("Purchase"):FireServer("evolve")
		end,
	}).ZIndex =
		5
	button(evolveConfirm, {
		size = UDim2.fromOffset(160, 56),
		pos = UDim2.new(0.5, 8, 1, -22),
		anchor = Vector2.new(0, 1),
		color = GREY,
		text = "Not yet",
		onClick = function()
			evolveConfirm.Visible = false
		end,
	}).ZIndex =
		5

	-- Foldex
	local _, flist = makePanel("Foldex", "📖 Foldex")
	new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, flist)
	foldexHeader = header(flist, 1, "Folds found: 0/8"):FindFirstChild("Text") :: TextLabel
	rarityRow = new("Frame", { Size = UDim2.new(1, -8, 0, 46), BackgroundTransparency = 1, LayoutOrder = 2, ZIndex = 7 }, flist)
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 8),
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, rarityRow)
	for i = 1, #Config.Rarities do
		-- a bead per rarity: glossy gradient + white rim
		local dot = label(rarityRow, { Size = UDim2.fromOffset(38, 38), BackgroundTransparency = 0, Text = "?", TextColor3 = WHITE, LayoutOrder = i, ZIndex = 8 })
		corner(dot)
		stroke(dot, WHITE, 3)
		UIKit.gradient(dot, WHITE, Color3.fromRGB(205, 200, 215), 60)
	end
	foldexGrid =
		new("Frame", { Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 3, ZIndex = 7 }, flist)
	new(
		"UIGridLayout",
		{ CellSize = UDim2.fromOffset(124, 166), CellPadding = UDim2.fromOffset(8, 8), HorizontalAlignment = Enum.HorizontalAlignment.Center },
		foldexGrid
	)
	for i, shape in Config.Shapes do
		local c = new("Frame", { BackgroundTransparency = 1, LayoutOrder = i, ZIndex = 8 }, foldexGrid)
		local lip = jellyBg(c, UI_ART.tile, TILE_SLICE, LIP, 0.34, 1)
		lip.Size = UDim2.new(1, 0, 1, -4)
		lip.Position = UDim2.fromOffset(0, 4)
		local bg = jellyBg(c, UI_ART.tile, TILE_SLICE, WHITE, 0.34, 2)
		bg.Size = UDim2.new(1, 0, 1, -4)
		-- pastel stage behind the 3D preview (the gradient sits on its own frame so it never tints the Pep)
		local stage = new("Frame", { Size = UDim2.new(1, -14, 0, 100), Position = UDim2.fromOffset(7, 7), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 3 }, c)
		corner(stage, 14)
		UIKit.gradient(stage, Color3.fromRGB(255, 238, 250), Color3.fromRGB(214, 200, 255))
		local vp = new("ViewportFrame", {
			Size = UDim2.new(1, -14, 0, 100),
			Position = UDim2.fromOffset(7, 7),
			BackgroundTransparency = 1,
			Ambient = Color3.fromRGB(200, 200, 210),
			LightColor = Color3.new(1, 1, 1),
			ZIndex = 4,
		}, c)
		local nm = label(c, { Size = UDim2.new(1, -10, 0, 24), Position = UDim2.fromOffset(5, 110), Text = "???", ZIndex = 5 })
		local rc = label(c, { Size = UDim2.new(1, -10, 0, 20), Position = UDim2.fromOffset(5, 135), Text = "", TextColor3 = SOFT_INK, ZIndex = 5 })
		local art = iconArt(shape.icon)
		local badge: ImageLabel? = nil
		if art then
			local b = new("Frame", { Size = UDim2.fromOffset(34, 34), Position = UDim2.fromOffset(10, 10), BackgroundTransparency = 1, ZIndex = 6 }, c)
			badge = artImage(b, art, 6)
			badge.Visible = false
		end
		foldexCards[shape.id] = { vp = vp, name = nm, recipe = rc, badge = badge, discovered = nil }
	end

	-- Pep Index: one row per rarity, one cell per coat (plain + each mutation)
	indexHeader = header(flist, 4, "📗 Pep Index"):FindFirstChild("Text") :: TextLabel
	local grid = new("Frame", { Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 5, ZIndex = 7 }, flist)
	new("UIListLayout", { Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center }, grid)
	local cols = indexColumns()
	-- header row: which coat each column is (so a "?" tells you what to hunt for)
	local head = new("Frame", { Size = UDim2.new(1, 0, 0, 30), BackgroundTransparency = 1, LayoutOrder = 0, ZIndex = 7 }, grid)
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 5),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
	}, head)
	label(head, { Size = UDim2.fromOffset(80, 28), Text = "", LayoutOrder = 0, ZIndex = 8 })
	for c, col in cols do
		local art = iconArt(col.icon)
		local h = label(head, { Size = UDim2.fromOffset(32, 28), Text = if art then "" else col.icon, LayoutOrder = c, ZIndex = 8 })
		if art then
			artImage(h, art, 9)
		end
	end
	for r, rarity in Config.Rarities do
		local row = new("Frame", { Size = UDim2.new(1, 0, 0, 34), BackgroundTransparency = 1, LayoutOrder = r, ZIndex = 7 }, grid)
		new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			Padding = UDim.new(0, 5),
			SortOrder = Enum.SortOrder.LayoutOrder,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
		}, row)
		local rl = label(row, {
			Size = UDim2.fromOffset(80, 28),
			Text = rarity.name,
			TextColor3 = if rarity.name == "Secret" then INK else rarity.color,
			LayoutOrder = 0,
			ZIndex = 8,
		})
		outline(rl, if rarity.name == "Secret" then WHITE else UIKit.shade(rarity.color, 0.45), 1.5)
		for c, col in cols do
			local cell = label(row, {
				Size = UDim2.fromOffset(32, 30),
				BackgroundTransparency = 0,
				BackgroundColor3 = INDEX_GREY,
				Text = "?",
				LayoutOrder = c,
				ZIndex = 8,
			})
			corner(cell, 10)
			stroke(cell, WHITE, 2)
			cell:SetAttribute("FoundColor", if col.id then col.color:Lerp(rarity.color, 0.35) else rarity.color:Lerp(Color3.new(1, 1, 1), 0.3))
			cell:SetAttribute("Icon", col.icon)
			local art = iconArt(col.icon)
			if art then
				artImage(cell, art, 9).Visible = false -- shown once this coat is found
			end
			indexCells[PepMath.indexKey(r, col.id)] = cell
		end
	end

	-- Settings
	local _, slist = makePanel("Settings", "⚙️ Settings")
	new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, slist)
	local function settingRow(order: number, icon: string, text: string, get: () -> string, onClick: () -> ())
		local f = new("Frame", { Size = UDim2.new(1, -8, 0, 78), BackgroundTransparency = 1, LayoutOrder = order, ZIndex = 7 }, slist)
		rowBg(f)
		UIKit.well(f, 52, UDim2.fromOffset(11, 11), LILAC, icon, 3)
		label(f, { Size = UDim2.new(1, -240, 0, 36), Position = UDim2.fromOffset(74, 19), Text = text, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 4 })
		local b: TextButton
		-- the button wears its state: grey = off, blue = low, green = on
		local function paint()
			local v = get()
			b.Text = v
			b.BackgroundColor3 = if v == "Off" then GREY elseif v == "Low" then BLUE else GREEN
		end
		b = button(f, {
			size = UDim2.fromOffset(140, 52),
			pos = UDim2.new(1, -10, 0.5, -5),
			anchor = Vector2.new(1, 0.5),
			color = GREEN,
			text = get(),
			onClick = function()
				onClick()
				paint()
				State.settingsChanged:Fire()
			end,
		})
		b.ZIndex = 5
		paint()
	end
	settingRow(1, artOr(UI_ART.note, "🎵"), "Music", function()
		return if State.settings.music <= 0 then "Off" elseif State.settings.music < 0.5 then "Low" else "High"
	end, function()
		State.settings.music = if State.settings.music <= 0 then 0.3 elseif State.settings.music < 0.5 then 0.7 else 0
	end)
	settingRow(2, artOr(UI_ART.speaker, "🔊"), "Sounds", function()
		return if State.settings.sfx then "On" else "Off"
	end, function()
		State.settings.sfx = not State.settings.sfx
	end)
	settingRow(3, "🌀", "Reduce motion", function()
		return if State.settings.reduceMotion then "On" else "Off"
	end, function()
		State.settings.reduceMotion = not State.settings.reduceMotion
	end)
	-- 🎟️ codes: type + redeem (the server checks everything)
	do
		local f = new("Frame", { Size = UDim2.new(1, -8, 0, 78), BackgroundTransparency = 1, LayoutOrder = 4, ZIndex = 7 }, slist)
		rowBg(f)
		UIKit.well(f, 52, UDim2.fromOffset(11, 11), Color3.fromRGB(255, 236, 170), artOr(UI_ART.ticket, "🎟️"), 3)
		local box = new("TextBox", {
			Size = UDim2.new(1, -240, 0, 46),
			Position = UDim2.fromOffset(74, 14),
			PlaceholderText = "Type a code…",
			PlaceholderColor3 = Color3.fromRGB(175, 160, 200),
			Text = "",
			Font = FONT,
			TextScaled = true,
			TextColor3 = INK,
			BackgroundColor3 = Color3.fromRGB(246, 240, 255),
			ClearTextOnFocus = false,
			ZIndex = 4,
		}, f)
		corner(box, 14)
		stroke(box, LIP, 2)
		new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6) }, box)
		local function send()
			if #box.Text > 0 then
				Remotes.get("RedeemCode"):FireServer(string.sub(box.Text, 1, 24))
				box.Text = ""
			end
		end
		button(f, {
			size = UDim2.fromOffset(140, 52),
			pos = UDim2.new(1, -10, 0.5, -5),
			anchor = Vector2.new(1, 0.5),
			color = GREEN,
			text = "Redeem",
			onClick = send,
		}).ZIndex =
			5
		box.FocusLost:Connect(function(enter)
			if enter then
				send()
			end
		end)
	end

	-- Pep menu
	pepMenu = new("Frame", {
		Name = "PepMenu",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -28),
		Size = UDim2.fromOffset(440, 196),
		Visible = false,
		ZIndex = 12,
	}, gui)
	UIKit.slab(pepMenu, 0.28)
	label(pepMenu, {
		Name = "Title",
		Size = UDim2.new(1, -138, 0, 34),
		Position = UDim2.fromOffset(18, 12),
		Text = "Pep",
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 4,
	})
	button(pepMenu, {
		size = UDim2.fromOffset(44, 44),
		pos = UDim2.new(1, -12, 0, 8),
		anchor = Vector2.new(1, 0),
		color = Color3.fromRGB(255, 236, 246),
		text = "",
		icon = UI_ART.close,
		iconScale = 1.1,
		layout = "icon",
		onClick = closePepMenu,
	}).ZIndex =
		5
	-- trade lock: a locked Pep can't be put on sale at the Trading Hub or traded for coins
	button(pepMenu, {
		name = "Lock",
		size = UDim2.fromOffset(44, 44),
		pos = UDim2.new(1, -62, 0, 8),
		anchor = Vector2.new(1, 0),
		color = Color3.fromRGB(236, 230, 246),
		text = "",
		icon = UI_ART.unlock,
		iconScale = 0.9,
		layout = "icon",
		onClick = function()
			local id = menuPepId
			local peps = Workspace:FindFirstChild("Peps")
			local m = id and peps and peps:FindFirstChild(id)
			if not id or not m then
				return
			end
			Remotes.get("Market"):FireServer("lock", id, m:GetAttribute("Locked") ~= true)
			task.delay(0.4, function()
				if menuPepId == id and m.Parent then
					UIController.openPepMenu(m :: Model)
				end
			end)
		end,
	}).ZIndex =
		5
	local nameBox = new("TextBox", {
		Name = "NameBox",
		Size = UDim2.new(1, -228, 0, 50),
		Position = UDim2.fromOffset(14, 122),
		PlaceholderText = "Type a name…",
		PlaceholderColor3 = Color3.fromRGB(175, 160, 200),
		Text = "",
		Font = FONT,
		TextScaled = true,
		TextColor3 = INK,
		BackgroundColor3 = WHITE,
		Visible = false,
		ClearTextOnFocus = false,
		ZIndex = 8,
	}, pepMenu)
	corner(nameBox, 14)
	stroke(nameBox, PINK, 3)
	new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6) }, nameBox)
	button(pepMenu, {
		name = "Style",
		size = UDim2.fromOffset(92, 50),
		pos = UDim2.new(1, -14, 0, 122),
		anchor = Vector2.new(1, 0),
		color = Color3.fromRGB(255, 130, 190),
		text = tag(UI_ART.style, "👗", "Style"),
		icon = UI_ART.style,
		layout = "row",
		onClick = function()
			if not menuPepId then
				return
			end
			local peps = Workspace:FindFirstChild("Peps")
			local m = peps and peps:FindFirstChild(menuPepId)
			if not m then
				return
			end
			-- cycle: nothing -> every accessory you've thrifted -> nothing
			local options = { "" }
			for _, a in State.data.accs or {} do
				table.insert(options, a)
			end
			if #options <= 1 then
				UIController.toast(`👗 Find accessories at {Config.Merchant.name}'s Thrift Boutique (talk to her on the plaza)!`, "info")
				return
			end
			local cur = m:GetAttribute("Acc") or ""
			local i = table.find(options, cur) or 1
			local nextAcc = options[(i % #options) + 1]
			local item = Config.thriftItem(nextAcc)
			UIController.toast(if item then `👗 {item.name}` else "👗 No accessory", "info")
			Remotes.get("SetAcc"):FireServer(menuPepId, nextAcc)
		end,
	}).ZIndex =
		5
	button(pepMenu, {
		name = "Hat",
		size = UDim2.fromOffset(92, 50),
		pos = UDim2.new(1, -114, 0, 122),
		anchor = Vector2.new(1, 0),
		color = Color3.fromRGB(190, 140, 255),
		text = tag(UI_ART.hat, "🎩", "Hat"),
		icon = UI_ART.hat,
		layout = "row",
		onClick = function()
			if not menuPepId then
				return
			end
			local peps = Workspace:FindFirstChild("Peps")
			local m = peps and peps:FindFirstChild(menuPepId)
			if not m then
				return
			end
			-- cycle: no hat -> the hat it was born with -> every hat in your wardrobe -> no hat
			local options = { "" }
			local born = m:GetAttribute("BornHat")
			if type(born) == "string" and born ~= "" then
				table.insert(options, born)
			end
			for _, h in State.data.hats or {} do
				if not table.find(options, h) then
					table.insert(options, h)
				end
			end
			if #options <= 1 then
				UIController.toast("🎩 Buy hats in the 🛒 Shop's Hat Wardrobe!", "info")
				return
			end
			local cur = m:GetAttribute("Hat") or ""
			local i = table.find(options, cur) or 1
			local nextHat = options[(i % #options) + 1]
			Remotes.get("SetHat"):FireServer(menuPepId, nextHat)
		end,
	}).ZIndex =
		5
	button(pepMenu, {
		name = "Feed",
		size = UDim2.new(1, -228, 0, 50),
		pos = UDim2.fromOffset(14, 122),
		color = GREEN,
		text = tag(UI_ART.candy, "🍬", "Feed"),
		icon = UI_ART.candy,
		layout = "row",
		onClick = function()
			if menuPepId then
				Remotes.get("FeedPep"):FireServer(menuPepId)
				-- refresh the menu once the server has applied the new level
				local id = menuPepId
				task.delay(0.4, function()
					local peps = Workspace:FindFirstChild("Peps")
					local m = peps and peps:FindFirstChild(id)
					if m and menuPepId == id then
						UIController.openPepMenu(m :: Model)
					end
				end)
			end
		end,
	}).ZIndex =
		5
	button(pepMenu, {
		name = "Buddy",
		size = UDim2.fromOffset(124, 52),
		pos = UDim2.new(0.5, 0, 0, 58),
		anchor = Vector2.new(0.5, 0),
		color = Color3.fromRGB(255, 200, 80),
		text = tag(UI_ART.star, "⭐", "Buddy"),
		icon = UI_ART.star,
		layout = "row",
		onClick = function()
			if menuPepId then
				Remotes.get("SetBuddy"):FireServer(menuPepId)
				closePepMenu()
			end
		end,
	}).ZIndex =
		5
	button(pepMenu, {
		name = "Name",
		size = UDim2.fromOffset(124, 52),
		pos = UDim2.fromOffset(14, 58),
		color = BLUE,
		text = tag(UI_ART.pencil, "✏️", "Name"),
		icon = UI_ART.pencil,
		layout = "row",
		onClick = function()
			if nameBox.Visible and menuPepId and #nameBox.Text > 0 then
				Remotes.get("RenamePep"):FireServer(menuPepId, string.sub(nameBox.Text, 1, Config.MaxPepNameLength))
				closePepMenu()
			else
				nameBox.Visible = true
				nameBox:CaptureFocus()
			end
		end,
	}).ZIndex =
		5
	button(pepMenu, {
		name = "Sell",
		size = UDim2.fromOffset(124, 52),
		pos = UDim2.new(1, -14, 0, 58),
		anchor = Vector2.new(1, 0),
		color = Color3.fromRGB(255, 170, 80),
		text = "Trade",
		icon = UI_ART.coin,
		layout = "row",
		onClick = function()
			if not menuPepId then
				return
			end
			if os.clock() < sellArmedUntil then
				Remotes.get("SellPep"):FireServer(menuPepId)
				closePepMenu()
			else
				sellArmedUntil = os.clock() + 3
				local sell = pepMenu:FindFirstChild("Sell") :: TextButton
				sell.Text = "Tap again ✔"
			end
		end,
	}).ZIndex =
		5
	nameBox.FocusLost:Connect(function(enter)
		if enter and menuPepId and #nameBox.Text > 0 then
			Remotes.get("RenamePep"):FireServer(menuPepId, string.sub(nameBox.Text, 1, Config.MaxPepNameLength))
			closePepMenu()
		end
	end)

	-- Tug-of-war overlay
	tugFrame = new("Frame", {
		Name = "Tug",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -10),
		Size = UDim2.new(0.9, 0, 0, 306),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 30,
	}, gui)
	new("UISizeConstraint", { MaxSize = Vector2.new(640, 306) }, tugFrame)
	local tugTitle = label(tugFrame, { Name = "Title", Size = UDim2.new(1, 0, 0, 44), Text = "TUG-OF-WAR!", TextColor3 = WHITE, ZIndex = 3 })
	outline(tugTitle, DEEP_INK, 3.5)
	-- the rope: red = them, striped green = you, with a marker riding the front line
	local bar = new("Frame", { Name = "Bar", Size = UDim2.new(1, 0, 0, 40), Position = UDim2.fromOffset(0, 52), BackgroundTransparency = 1, ZIndex = 2 }, tugFrame)
	UIKit.shadow(bar, 16, 5, 0.45, 0)
	local barRim = jellyBg(bar, UI_ART.pill, PILL_SLICE, WHITE, 40 / 128, 1)
	barRim.Size = UDim2.new(1, 8, 1, 8)
	barRim.Position = UDim2.fromOffset(-4, -4)
	local track = jellyBg(bar, UI_ART.pill, PILL_SLICE, Color3.fromRGB(255, 90, 90), 40 / 128, 2)
	UIKit.gradient(track, WHITE, Color3.fromRGB(225, 200, 200))
	local fill = new("Frame", { Name = "Fill", Size = UDim2.fromScale(0.5, 1), BackgroundTransparency = 1, ZIndex = 3 }, bar)
	local fillBg = jellyBg(fill, UI_ART.pill, PILL_SLICE, GREEN, 40 / 128, 1)
	UIKit.gradient(fillBg, WHITE, Color3.fromRGB(210, 225, 210))
	UIKit.stripes(fill, 18, 2, 0.9)
	new("ImageLabel", {
		Name = "Marker",
		BackgroundTransparency = 1,
		Image = if UI_ART.star ~= "" then UI_ART.star else UI_ART.coin,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(52, 52),
		ZIndex = 4,
	}, fill)
	UIKit.gloss(bar, 40 / 175, 4, 0.5)
	local timer = label(tugFrame, {
		Name = "Timer",
		Size = UDim2.new(1, 0, 0, 30),
		Position = UDim2.fromOffset(0, 100),
		Text = "5",
		TextColor3 = WHITE,
		ZIndex = 3,
	})
	outline(timer, DEEP_INK, 3)
	local tapBurst = UIKit.burst(tugFrame, UDim2.fromOffset(270, 270), Color3.fromRGB(255, 215, 130), 1, 0.7)
	if tapBurst then
		tapBurst.Position = UDim2.new(0.5, 0, 1, -92)
	end
	local tap = button(tugFrame, {
		name = "Tap",
		size = UDim2.fromOffset(164, 164),
		pos = UDim2.new(0.5, 0, 1, -12),
		anchor = Vector2.new(0.5, 1),
		color = Color3.fromRGB(255, 120, 60),
		text = "TAP!\nTAP!",
		onClick = tugTap,
	})
	tap.ZIndex = 3
end

-- ---------- update loops ----------

local function refreshLock()
	local plot = State.myPlot()
	if not plot then
		return
	end
	local now = Workspace:GetServerTimeNow()
	local lockedUntil = plot:GetAttribute("LockedUntil") or 0
	local cooldownUntil = plot:GetAttribute("CooldownUntil") or 0
	if lockedUntil > now then
		lockBtn.BackgroundColor3 = GREEN
		lockBtn.Text = `{math.ceil(lockedUntil - now)}s`
	elseif cooldownUntil > now then
		lockBtn.BackgroundColor3 = GREY
		lockBtn.Text = `⏳ {math.ceil(cooldownUntil - now)}`
	else
		lockBtn.BackgroundColor3 = PINK
		lockBtn.Text = "LOCK"
	end
end

function UIController.init(sound: any)
	Sound = sound
	UIKit.playSound = function(name: string, opts: any?)
		sound.play(name, opts)
	end
	UIKit.reduceMotion = function(): boolean
		return State.settings.reduceMotion == true
	end
	UIKit.preload()
	build()
end

function UIController.start()
	Remotes.get("Notify").OnClientEvent:Connect(function(text: string, kind: string?)
		UIController.toast(text, kind)
		if kind == "error" then
			Sound.play("UIBack", { jitter = 0 })
		end
	end)
	Remotes.get("Announce").OnClientEvent:Connect(function(text: string, color: Color3?)
		UIController.callout(text, color)
	end)

	State.changed:Connect(function(d)
		rateLabel.Text = `+{Format.rate(d.incomePerSecond or 0)}/s`
			.. (if (d.multiplier or 1) > 1 then `  ×{d.multiplier}` else "")
			.. (if (d.friendBoost or 0) > 0 then `  👫+{math.floor(d.friendBoost * 100 + 0.5)}%` else "")
			.. (if (d.indexBonus or 0) > 0 then `  📗+{math.floor(d.indexBonus * 100 + 0.5)}%` else "")
			.. (if (d.groupBonus or 0) > 0 then `  👥+{math.floor(d.groupBonus * 100 + 0.5)}%` else "")
		if panels.Shop.Visible then
			UIController.fillShop()
		end
		if panels.Foldex.Visible then
			UIController.fillFoldex()
		end
		if panels.Tasks.Visible then
			UIController.fillQuests()
		end
		if panels.Robux.Visible then
			UIController.fillRobux()
		end
		UIController.refreshQuestBadge()
	end)

	Remotes.get("Tug").OnClientEvent:Connect(function(phase: string, d: any)
		if phase == "start" then
			tugRole = d.role
			tugValue = 0
			tugEndsAt = os.clock() + (d.duration or 5)
			me:SetAttribute("InTug", true)
			local title = tugFrame:FindFirstChild("Title") :: TextLabel
			title.Text = if d.role == "owner" then `PULL YOUR PEP BACK FROM {string.upper(d.opponent)}!` else `{string.upper(d.opponent)} CAUGHT YOU! PULL!`
			tugFrame.Visible = true
			closePanels()
			closePepMenu()
			renderTug()
		elseif phase == "update" then
			tugValue = d.value or 0
			renderTug()
		elseif phase == "end" then
			me:SetAttribute("InTug", false)
			local title = tugFrame:FindFirstChild("Title") :: TextLabel
			title.Text = if d.won then "YOU WON! 💪" else "aww… next time!"
			task.delay(1.2, function()
				tugFrame.Visible = false
			end)
		end
	end)
	-- the PUT DOWN button shows only while you carry a Pep inside your own Lab; Q / gamepad Y press it
	-- (the server checks the same thing: outside your Lab you walk the Pep home)
	local function canPutDown(): boolean
		return me:GetAttribute("Carrying") ~= nil and State.inMyLab()
	end
	local function refreshCarry()
		putDownBtn.Visible = canPutDown()
	end
	me:GetAttributeChangedSignal("Carrying"):Connect(refreshCarry)
	refreshCarry()
	task.spawn(function()
		while true do
			task.wait(0.25)
			if me:GetAttribute("Carrying") ~= nil or putDownBtn.Visible then
				refreshCarry()
			end
		end
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or not canPutDown() or tugFrame.Visible then
			return
		end
		if input.KeyCode == Enum.KeyCode.Q or input.KeyCode == Enum.KeyCode.ButtonY then
			Sound.play("UIClick", { jitter = 0 })
			Remotes.get("PutDown"):FireServer()
		end
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not tugFrame.Visible or processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.E or input.KeyCode == Enum.KeyCode.ButtonA then
			tugTap()
		end
	end)

	-- counter roll + lock + pep menu auto-close
	RunService.RenderStepped:Connect(function(dt)
		local noRewards = State.noRewards()
		coinFrame.Visible = not noRewards
		if os.clock() > coinHoldExpire then
			coinHold = 0
		end
		local target = math.max(0, (State.data.coins or 0) - coinHold)
		if os.clock() >= counterPauseUntil then
			local diff = target - displayedCoins
			if math.abs(diff) < 1 then
				displayedCoins = target
			else
				displayedCoins += diff * math.min(1, dt * 10)
			end
		end
		coinLabel.Text = Format.abbrev(displayedCoins)
		if tugFrame.Visible then
			local timer = tugFrame:FindFirstChild("Timer") :: TextLabel
			timer.Text = tostring(math.max(0, math.ceil(tugEndsAt - os.clock())))
		end
	end)
	-- gift timers tick once a second; a gift that just became ready re-fills the panel + badge
	task.spawn(function()
		while true do
			task.wait(1)
			local gifts = State.data.gifts or {}
			local flipped = false
			for i, g in gifts do
				if giftReady(g) and not giftReadyShown[i] then
					giftReadyShown[i] = true
					flipped = true
				end
			end
			if flipped then
				UIController.refreshQuestBadge()
				Sound.play("GiftOpen", { jitter = 0, volume = 0.5, step = 7 })
				UIController.toast("🎁 A playtime gift is ready! Open it in 📋", "good")
			end
			if panels.Tasks.Visible then
				if flipped then
					UIController.fillQuests()
				else
					for i, l in giftDescs do
						local g = gifts[i]
						if g and l.Parent then
							l.Text = `Opens in {clockText(g.readyAt - Workspace:GetServerTimeNow())}`
						end
					end
				end
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(0.2)
			refreshLock()
			if menuPepId then
				local peps = Workspace:FindFirstChild("Peps")
				local m = peps and peps:FindFirstChild(menuPepId)
				local hrp = State.rootPart()
				if not m or not m.PrimaryPart or not hrp or (m.PrimaryPart.Position - hrp.Position).Magnitude > 30 or m:GetAttribute("State") ~= "Pad" then
					closePepMenu()
				end
			end
			if pepMenu.Visible and os.clock() > sellArmedUntil and sellArmedUntil > 0 then
				sellArmedUntil = 0
				local peps = Workspace:FindFirstChild("Peps")
				local m = peps and menuPepId and peps:FindFirstChild(menuPepId)
				if m then
					UIController.openPepMenu(m :: Model)
				end
			end
		end
	end)
end

return UIController
