--!strict
-- BonusController: the simulator bonuses on every client (server: BonusService).
--   Lucky Wheel   prize pictures on the segments, 24 chase-light bulbs, the spin (same start/end angle
--                 for everyone, eased out over Config seconds), the pointer flapping on each peg with a
--                 tick, a light show + confetti on the win. Its menu lists every prize with its odds.
--   Gumballs      the two plaza machines: a "free gumball / refills in" sign over each, and when one
--                 is used the crank spins, the beads churn and a gumball hops out to the player and pops.
--   Boosts        timer chips under the coin bar (Sugar Rush, Coin Magnet) that count down live.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local Format = require(Shared.Util.Format)
local Remotes = require(Shared.Util.Remotes)
local State = require(script.Parent.Parent.State)
local UIKit = require(script.Parent.UIKit)

local BonusController = {}
local Sound: any
local Feel: any
local UI: any
local me = Players.LocalPlayer
local B = Config.Bonus
local W = B.wheel
local new = UIKit.new

-- ---------------------------------------------------------------- shared helpers
local function prizeIcon(p: any): string
	if p.kind == "coins" then
		return UIKit.ART.coin
	elseif p.kind == "boost" then
		return B.boosts[p.boost].icon
	end
	return Config.Gacha.tiers[p.tier].icon
end

local function prizeName(p: any): string
	if p.kind == "coins" then
		return `{p.seconds // 60} min of coins`
	elseif p.kind == "boost" then
		return `{B.boosts[p.boost].name} · {p.minutes} min`
	end
	return `Free {Config.Gacha.tiers[p.tier].name}`
end

local function prizeShort(p: any): string
	if p.kind == "coins" then
		return `{p.seconds // 60}m 💰`
	elseif p.kind == "boost" then
		return `{p.minutes}m`
	end
	return (string.gsub(Config.Gacha.tiers[p.tier].name, " Capsule", ""))
end

local function clock(s: number): string
	s = math.max(0, math.floor(s))
	if s >= 3600 then
		return string.format("%d:%02d:%02d", s // 3600, (s % 3600) // 60, s % 60)
	end
	return string.format("%d:%02d", s // 60, s % 60)
end

local function serverOffset(): number
	local b = State.data and State.data.bonus
	return if b and b._localAt then b.now - b._localAt else 0
end

-- ---------------------------------------------------------------- the wheel
type Rigid = { parts: { BasePart }, rest: { CFrame }, pivot: CFrame }
local stand: Model? = nil
local wheel: Rigid? = nil
local pointer: Rigid? = nil
local front = Vector3.new(0, 0, -1)
local viewRight = Vector3.new(1, 0, 0)
local bulbs: { BasePart } = {}
local phi = 0
local spinning = false
local celebrateUntil = 0
local lastPeg = 0
local flap = 0

local BULB_COLORS = { Color3.fromRGB(255, 120, 190), Color3.fromRGB(255, 220, 110), Color3.fromRGB(140, 230, 200), Color3.fromRGB(190, 160, 255) }

local function rigid(model: Model, group: string, pivotPos: Vector3): Rigid
	local pivot = CFrame.new(pivotPos)
	local parts, rest = {}, {}
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") and p:GetAttribute("Group") == group then
			table.insert(parts, p)
			table.insert(rest, pivot:ToObjectSpace(p.CFrame))
		end
	end
	return { parts = parts, rest = rest, pivot = pivot }
end

local function place(r: Rigid, motion: CFrame)
	local cfs = table.create(#r.parts)
	for i, rest in r.rest do
		cfs[i] = r.pivot * motion * rest
	end
	Workspace:BulkMoveTo(r.parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
end

local function dressPrizeCards(model: Model)
	for _, card in model:GetChildren() do
		local i = card:GetAttribute("Prize")
		if not card:IsA("BasePart") or type(i) ~= "number" then
			continue
		end
		local p = W.prizes[i]
		local gui = new("SurfaceGui", { Face = Enum.NormalId.Front, PixelsPerStud = 120, LightInfluence = 0.3, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, card)
		new("ImageLabel", { BackgroundTransparency = 1, Size = UDim2.fromScale(0.78, 0.66), Position = UDim2.fromScale(0.11, 0.02), Image = prizeIcon(p), ScaleType = Enum.ScaleType.Fit }, gui)
		local t = UIKit.label(gui, { Size = UDim2.fromScale(1, 0.34), Position = UDim2.fromScale(0, 0.66), Text = prizeShort(p), TextColor3 = Color3.fromRGB(110, 50, 120) })
		UIKit.outline(t, Color3.new(1, 1, 1), 2)
	end
end

local function buildBulbs(center: Vector3)
	local folder = Instance.new("Folder")
	folder.Name = "WheelBulbs"
	folder.Parent = Workspace
	for k = 0, 23 do
		local a = 2 * math.pi * k / 24
		local b = Instance.new("Part")
		b.Name = "Bulb"
		b.Shape = Enum.PartType.Ball
		b.Size = Vector3.one * 0.36
		b.Material = Enum.Material.Neon
		b.Anchored = true
		b.CanCollide = false
		b.CanQuery = false
		b.CanTouch = false
		b.CastShadow = false
		b.CFrame = CFrame.new(center + (viewRight * math.sin(a) + Vector3.yAxis * math.cos(a)) * W.bulbRadius + front * 0.12)
		b.Parent = folder
		bulbs[k + 1] = b
	end
end

local function stepWheel(now: number, dt: number)
	if not wheel or not pointer then
		return
	end
	place(wheel, CFrame.fromAxisAngle(front, phi))
	-- the pointer flaps when a peg passes under it (pegs sit between segments)
	local step = 2 * math.pi / #W.prizes
	local peg = math.floor((phi + step / 2) / step)
	if peg ~= lastPeg then
		lastPeg = peg
		if spinning then
			flap = 1
			Sound.play("TugTap", { jitter = 0, step = 6, volume = 0.25 })
		end
	end
	flap = math.max(0, flap - dt * 6)
	place(pointer, CFrame.fromAxisAngle(front, -0.45 * flap))
	-- bulbs: a lazy two-colour wink, a fast chase while spinning, everything flashing on a win
	for i, b in bulbs do
		local c: Color3
		if now < celebrateUntil then
			c = if math.floor(now * 8) % 2 == 0 then BULB_COLORS[(i % 4) + 1] else Color3.new(1, 1, 1)
		elseif spinning then
			local head = math.floor(now * 30) % 24
			c = if (i - head) % 6 == 0 then Color3.new(1, 1, 1) else BULB_COLORS[((i + math.floor(now * 4)) % 4) + 1]
		else
			c = BULB_COLORS[(((i + math.floor(now * 1.5)) % 2) * 2) + 1]
		end
		b.Color = c
	end
end

local function attachWheel(model: Model)
	stand = model
	local f = model:GetAttribute("Front")
	if typeof(f) == "Vector3" then
		front = f
		viewRight = -CFrame.lookAt(Vector3.zero, f).RightVector
	end
	local wc, pc, bc = model:GetAttribute("PivotWheel"), model:GetAttribute("PivotPointer"), model:GetAttribute("PivotBulbs")
	if typeof(wc) ~= "Vector3" or typeof(pc) ~= "Vector3" then
		return
	end
	wheel = rigid(model, "Wheel", wc)
	pointer = rigid(model, "Pointer", pc)
	local start = model:GetAttribute("Phi")
	phi = if type(start) == "number" then start else 0
	dressPrizeCards(model)
	buildBulbs(if typeof(bc) == "Vector3" then bc else wc)
end

local function onSpin(d: any)
	if not wheel then
		return
	end
	spinning = true
	local from, to, seconds = d.from, d.to, d.seconds
	phi = from
	local t0 = os.clock()
	task.spawn(function()
		while true do
			local k = math.clamp((os.clock() - t0) / seconds, 0, 1)
			-- quint ease-out: a fast start, a long nail-biting slowdown
			phi = from + (to - from) * (1 - (1 - k) ^ 5)
			if k >= 1 then
				break
			end
			RunService.Heartbeat:Wait()
		end
		spinning = false
	end)
	if d.userId == me.UserId then
		Sound.play("WeatherChime", { jitter = 0, volume = 0.5 })
	end
end

local function onWin(d: any)
	celebrateUntil = os.clock() + 2.5
	local wc = stand and stand:GetAttribute("PivotWheel")
	if typeof(wc) == "Vector3" then
		Feel.confetti(wc + front * 1.5, 50)
	end
	if d.userId == me.UserId then
		local p = W.prizes[d.index]
		Sound.chord("FoldFanfare", if p and p.kind == "capsule" then 7 else 0)
		UI.banner(`🎡 {d.text}!`, Color3.fromRGB(255, 150, 210), 2.5)
	end
end

-- ---------------------------------------------------------------- the wheel menu
local gui: ScreenGui
local panel: Frame
local list: ScrollingFrame

local function fillMenu()
	for _, c in list:GetChildren() do
		if c:IsA("Frame") then
			c:Destroy()
		end
	end
	local b = (State.data and State.data.bonus) or {}
	local total = 0
	for _, p in W.prizes do
		total += p.weight
	end
	local spinsText, canSpin
	if b.freeSpin then
		spinsText, canSpin = "Your free spin for today is ready!", true
	elseif (b.spins or 0) > 0 then
		spinsText, canSpin = `You have {b.spins} bonus spin{if b.spins == 1 then "" else "s"}.`, true
	else
		local nextFree = (math.floor((os.time() + serverOffset()) / 86400) + 1) * 86400 - (os.time() + serverOffset())
		spinsText, canSpin = `Next free spin in {clock(nextFree)}. Playtime gifts give bonus spins too!`, false
	end
	UIKit.card(list, 1, B.icons.spin, "Spin the wheel!", spinsText, if canSpin then "SPIN!" else "Later", if canSpin then UIKit.GREEN else UIKit.GREY, function()
		if canSpin then
			Remotes.get("Bonus"):FireServer("spin")
			panel.Visible = false
		else
			Sound.play("UIBack", { jitter = 0 })
		end
	end, { well = Color3.fromRGB(255, 230, 245) })
	UIKit.header(list, 2, "Prizes and their odds (every spin)", Color3.fromRGB(255, 226, 240))
	for i, p in W.prizes do
		local pct = p.weight / total * 100
		UIKit.card(list, 2 + i, prizeIcon(p), prizeName(p), `{string.format(if pct >= 1 then "%g" else "%.1f", math.floor(pct * 10 + 0.5) / 10)}% chance`, nil, nil, nil)
	end
end

-- ---------------------------------------------------------------- gumball machines
type Machine = { id: string, folder: Instance, base: BasePart, crank: BasePart?, beads: { BasePart }, sign: TextLabel, color: Color3 }
local machines: { [string]: Machine } = {}

local function attachMachine(f: Instance)
	local id = f:GetAttribute("Dispenser")
	local base = f:FindFirstChild("GumballBase")
	if type(id) ~= "string" or not base or not base:IsA("BasePart") or machines[id] then
		return
	end
	local beads = {}
	for _, c in f:GetChildren() do
		if c:IsA("BasePart") and string.sub(c.Name, 1, 11) == "BeadCluster" then
			table.insert(beads, c)
		end
	end
	local bb = new("BillboardGui", { Size = UDim2.fromOffset(200, 50), StudsOffset = Vector3.new(0, 9.5, 0), MaxDistance = 70, LightInfluence = 0, AlwaysOnTop = false }, base)
	local sign = UIKit.label(bb, { Size = UDim2.fromScale(1, 1), Text = "", TextColor3 = Color3.new(1, 1, 1) })
	UIKit.outline(sign, Color3.fromRGB(190, 60, 130), 3)
	machines[id] = { id = id, folder = f, base = base, crank = f:FindFirstChild("CrankStar") :: BasePart?, beads = beads, sign = sign, color = base.Color }
end

local function updateSigns()
	local b = State.data and State.data.bonus
	local now = os.time() + serverOffset()
	for id, m in machines do
		local readyAt = b and b.dispense and b.dispense[id] or 0
		if now >= readyAt then
			m.sign.Text = "🍬 FREE GUMBALL!"
			m.sign.TextColor3 = Color3.fromRGB(255, 240, 120)
		else
			m.sign.Text = `refills in {clock(readyAt - now)}`
			m.sign.TextColor3 = Color3.new(1, 1, 1)
		end
	end
end

local function makeGumball(color: Color3): Model?
	local art = ReplicatedStorage:FindFirstChild("Art")
	local kit = art and art:FindFirstChild("Wheel")
	local pv = kit and kit:FindFirstChild("Pivot_Gumball") :: BasePart?
	if not kit or not pv then
		return nil
	end
	local m = Instance.new("Model")
	local core = Instance.new("Part")
	core.Name = "Core"
	core.Transparency = 1
	core.Anchored = true
	core.CanCollide = false
	core.Size = Vector3.one * 0.2
	core.CFrame = CFrame.identity
	core.Parent = m
	m.PrimaryPart = core
	for _, t in kit:GetChildren() do
		if t:IsA("BasePart") and string.sub(t.Name, 1, 8) == "Gumball_" then
			local p = t:Clone()
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.CFrame = CFrame.new(pv.Position):ToObjectSpace(t.CFrame)
			p.Color = if t.Name == "Gumball_Shell" then color else Color3.new(1, 1, 1)
			p.Parent = m
		end
	end
	m.Parent = Workspace
	return m
end

local function onGumball(d: any)
	local m = machines[d.machine]
	if not m then
		return
	end
	-- the crank turns twice and the beads churn
	local crankRest = m.crank and m.crank.CFrame
	local beadRest = {}
	for i, b in m.beads do
		beadRest[i] = b.CFrame
	end
	local t0 = os.clock()
	task.spawn(function()
		while os.clock() - t0 < 1.1 do
			local k = (os.clock() - t0) / 1.1
			if m.crank and crankRest then
				m.crank.CFrame = crankRest * CFrame.Angles(0, 0, -k * 4 * math.pi)
			end
			for i, b in m.beads do
				b.CFrame = beadRest[i] * CFrame.new(0, 0.12 * math.abs(math.sin(k * 30 + i)), 0) * CFrame.Angles(0, math.sin(k * 20 + i) * 0.3, 0)
			end
			RunService.Heartbeat:Wait()
		end
		if m.crank and crankRest then
			m.crank.CFrame = crankRest
		end
		for i, b in m.beads do
			b.CFrame = beadRest[i]
		end
	end)
	Sound.play("TugTap", { jitter = 0, step = 2, volume = 0.4 })
	-- a gumball rolls out of the chute and hops to whoever got it
	local who = Players:GetPlayerByUserId(d.userId)
	local root = who and who.Character and who.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	task.delay(0.8, function()
		local ball = makeGumball(m.color)
		if not ball then
			return
		end
		local from = (m.base.CFrame * CFrame.new(0, 0.4, 2.6)).Position
		local to = if root then root.Position + Vector3.new(0, 1.2, 0) else from + Vector3.new(0, 0, 4)
		local t1 = os.clock()
		Sound.play("Poof", { jitter = 0 })
		while os.clock() - t1 < 0.65 do
			local k = (os.clock() - t1) / 0.65
			local p = from:Lerp(to, k) + Vector3.new(0, 3.2 * math.sin(k * math.pi), 0)
			ball:PivotTo(CFrame.new(p) * CFrame.Angles(k * 10, k * 4, 0))
			RunService.Heartbeat:Wait()
		end
		ball:Destroy()
		Feel.burst(to, 24, { color = ColorSequence.new(m.color, Color3.new(1, 1, 1)), speed = NumberRange.new(8, 14) })
		Sound.play("ConfettiPop", { jitter = 0, volume = 0.6 })
		if d.userId == me.UserId then
			UI.worldPop(to + Vector3.new(0, 2, 0), `+💰{Format.abbrev(d.amount)}`, Color3.fromRGB(255, 220, 90), 1.6)
			if d.sugar then
				Feel.burst(to, 18, { color = ColorSequence.new(Color3.fromRGB(255, 120, 190)), speed = NumberRange.new(6, 10) })
			end
		end
	end)
end

-- ---------------------------------------------------------------- boost chips
local chipBar: Frame
local chips: { [string]: { frame: Frame, text: TextLabel, scale: UIScale } } = {}

local function chipFor(id: string)
	if chips[id] then
		return chips[id]
	end
	local def = B.boosts[id]
	local f: Frame = new("Frame", { Name = id, Size = UDim2.fromOffset(150, 44), BackgroundColor3 = Color3.fromRGB(255, 250, 252), Visible = false }, chipBar)
	UIKit.corner(f, 22)
	UIKit.stroke(f, def.color, 3)
	local s = new("UIScale", { Scale = 1 }, f)
	new("ImageLabel", { BackgroundTransparency = 1, Size = UDim2.fromOffset(44, 44), Position = UDim2.fromOffset(-2, -2), Image = def.icon }, f)
	local t = UIKit.label(f, { Size = UDim2.new(1, -50, 1, -10), Position = UDim2.fromOffset(44, 5), Text = "", TextXAlignment = Enum.TextXAlignment.Left })
	chips[id] = { frame = f, text = t, scale = s }
	return chips[id]
end

local function updateChips()
	local now = Workspace:GetServerTimeNow()
	for id in B.boosts do
		local ends = me:GetAttribute("BoostEnds_" .. id)
		local c = chipFor(id)
		if type(ends) == "number" and ends > now then
			c.frame.Visible = true
			c.text.Text = `{if id == "sugar" then "x2 💰" else "🧲 Auto"} {clock(ends - now)}`
		else
			c.frame.Visible = false
		end
	end
end

-- ---------------------------------------------------------------- lifecycle
function BonusController.init(sound: any, feel: any, ui: any)
	Sound = sound
	Feel = feel
	UI = ui
end

function BonusController.start()
	gui = new("ScreenGui", { Name = "BonusUI", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 6, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, me:WaitForChild("PlayerGui"))
	panel, list = UIKit.panel(gui, "WheelPanel", "🎡 Lucky Wheel")
	new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, list)
	chipBar = new("Frame", { Name = "Boosts", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 168), Size = UDim2.fromOffset(320, 44), BackgroundTransparency = 1 }, gui)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 8) }, chipBar)

	task.spawn(function()
		local folder = Workspace:WaitForChild("LuckyWheel", 60)
		local st = folder and folder:WaitForChild("Stand", 30)
		if st and st:IsA("Model") then
			attachWheel(st)
		end
	end)
	task.spawn(function()
		-- the machines get their Dispenser attribute from the server once it hooks them up
		for _ = 1, 60 do
			for _, f in Workspace:GetDescendants() do
				if f.Name == "GumballMachine" then
					attachMachine(f)
				end
			end
			if machines.L and machines.R then
				break
			end
			task.wait(1)
		end
	end)
	Remotes.get("Fx").OnClientEvent:Connect(function(kind: string, d: any)
		if type(d) ~= "table" then
			return
		end
		if kind == "WheelMenu" then
			fillMenu()
			panel.Visible = true
			Sound.play("UIClick", { jitter = 0 })
		elseif kind == "WheelSpin" then
			onSpin(d)
		elseif kind == "WheelWin" then
			onWin(d)
		elseif kind == "Gumball" then
			onGumball(d)
		elseif kind == "BoostAdded" then
			local c = chipFor(d.id)
			c.scale.Scale = 1.4
			UIKit.tweenScale(c.scale, 1, 0.4, Enum.EasingStyle.Back)
			Sound.play("MutateSparkle", { jitter = 0, volume = 0.5 })
		end
	end)
	State.changed:Connect(function(snap)
		if snap and snap.bonus then
			snap.bonus._localAt = os.time()
		end
		if panel.Visible then
			fillMenu()
		end
		updateSigns()
	end)
	task.spawn(function()
		while true do
			updateChips()
			updateSigns()
			task.wait(0.5)
		end
	end)
	RunService.Heartbeat:Connect(function()
		if panel.Visible and stand then
			local root = State.rootPart()
			local wc = stand:GetAttribute("PivotWheel")
			if not root or typeof(wc) ~= "Vector3" or (root.Position - wc).Magnitude > W.talkRange + 14 then
				panel.Visible = false
			end
		end
	end)
	RunService.RenderStepped:Connect(function(dt)
		local cam = Workspace.CurrentCamera
		local wc = stand and stand:GetAttribute("PivotWheel")
		if cam and typeof(wc) == "Vector3" and (cam.CFrame.Position - wc).Magnitude < 300 then
			local ok, err = pcall(stepWheel, os.clock(), dt)
			if not ok then
				warn("[BonusController]", err)
			end
		end
	end)
end

return BonusController
