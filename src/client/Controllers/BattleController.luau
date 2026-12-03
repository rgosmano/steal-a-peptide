--!strict
-- BattleController: everything you see of a Pep battle (BattleService decides it).
--  * The tap race: a bar across the top (pink = left podium, gold = right) that the server moves
--    as both sides tap. Click / tap anywhere, Space or E, or the big TAP button to push it.
--  * The fight on the star: both Peps are built here from their data (copies: nobody's real Pep
--    moves) and fight in code: they hop in, bob on their toes, lunge at each other on every burst
--    of taps, recoil with a flash and a burst of stars when hit, and get pushed across the star as
--    the bar swings. The winner leaps and spins in sparkles; the loser topples over, dizzy.
--  * Waiting alone on a podium? "Fight the Warlock" or "Step down".
--  * Fighters get a camera on the stage; spectators keep theirs. The warp veil for the arena.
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
local UIKit = require(script.Parent.UIKit)

local BattleController = {}
local Sound: any
local UI: any
local me = Players.LocalPlayer
local B = Config.Battle
local new = UIKit.new

local STAR_TEX = "rbxassetid://94605489513462" -- art/fx/fx_wandstar.png
local GLINT_TEX = "rbxassetid://101984527721548" -- art/fx/fx_wandglint.png
local LEFT_COLOR = Color3.fromRGB(255, 105, 175)
local RIGHT_COLOR = Color3.fromRGB(255, 196, 64)
local FIGHTER_SCALE = 1.25
local HOME_X = 5.4

type Fighter = {
	model: Model,
	home: CFrame, -- feet position on the stage, facing the other Pep
	dir: number, -- +1 = faces +X (left side), -1 = faces -X
	attackT: number,
	hitT: number,
	pending: number,
	lastTaps: number,
	enterT: number,
	result: string?, -- "win" | "lose" | "draw"
	resultT: number,
	flash: Highlight,
}

type Match = {
	id: number,
	mySide: number?, -- 1 / 2 when I'm fighting
	phase: string, -- "countdown" | "fight" | "over"
	value: number,
	shown: number, -- the bar eases toward value
	endsAt: number,
	fighters: { Fighter },
	left: any,
	right: any,
}

local match: Match? = nil
local stageOrigin: Vector3? = nil
local tapTimes: { number } = {}
local camSaved = false

-- UI
local gui: ScreenGui
local barFrame: Frame
local leftFill: Frame
local rightFill: Frame
local marker: TextLabel
local leftName: TextLabel
local rightName: TextLabel
local timerLabel: TextLabel
local bigLabel: TextLabel
local tapBtn: TextButton
local hint: TextLabel
local waitPanel: Frame
local veil: Frame

-- ---------------------------------------------------------------- helpers
local function origin(): Vector3?
	if stageOrigin then
		return stageOrigin
	end
	local arena = Workspace:FindFirstChild("Arena")
	local o = arena and arena:GetAttribute("Origin")
	if typeof(o) == "Vector3" then
		stageOrigin = o
	end
	return stageOrigin
end

local function burst(at: Vector3, colors: { Color3 }, count: number, speed: number, size: number)
	local att = Instance.new("Attachment")
	att.WorldPosition = at
	att.Parent = Workspace.Terrain
	for _, col in colors do
		local e = Instance.new("ParticleEmitter")
		e.Texture = STAR_TEX
		e.Color = ColorSequence.new(col)
		e.Size = NumberSequence.new(size, 0)
		e.Lifetime = NumberRange.new(0.35, 0.7)
		e.Speed = NumberRange.new(speed * 0.6, speed)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Drag = 4
		e.LightEmission = 0.9
		e.Rate = 0
		e.Rotation = NumberRange.new(0, 360)
		e.Parent = att
		e:Emit(count)
	end
	task.delay(1.2, function()
		att:Destroy()
	end)
end

local function setBar(v: number)
	local l = math.clamp((1 - v) / 2, 0, 1) -- pink share
	leftFill.Size = UDim2.fromScale(l, 1)
	rightFill.Size = UDim2.fromScale(1 - l, 1)
	marker.Position = UDim2.new(l, 0, 0.5, 0)
end

local function showBig(text: string, color: Color3, seconds: number?)
	bigLabel.Text = text
	bigLabel.TextColor3 = color
	bigLabel.Visible = true
	local s = bigLabel:FindFirstChildOfClass("UIScale")
	if s then
		s.Scale = 1.6
		UIKit.tweenScale(s, 1, 0.25, Enum.EasingStyle.Back)
	end
	if seconds then
		local token = text
		task.delay(seconds, function()
			if bigLabel.Text == token then
				bigLabel.Visible = false
			end
		end)
	end
end

-- ---------------------------------------------------------------- fighters
local function buildFighter(data: any, side: number): Fighter?
	local o = origin()
	if not o or type(data) ~= "table" then
		return nil
	end
	local ok, model = pcall(PepBuilder.build, data)
	if not ok or not model then
		return nil
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
		elseif d:IsA("ProximityPrompt") or d:IsA("BillboardGui") then
			d:Destroy()
		end
	end
	pcall(function()
		model:ScaleTo(FIGHTER_SCALE)
	end)
	-- side 1 stands at +X (left of the screen from the fight camera, like its half of the bar)
	local dir = if side == 1 then -1 else 1
	local pos = o + Vector3.new(-dir * HOME_X, 0.15, 0)
	-- face the other Pep, turned three-quarters toward the fight camera (at -Z) so faces show
	local home = CFrame.lookAt(pos, pos + Vector3.new(dir, 0, -0.85))
	model.Name = "Fighter" .. side
	local flash = Instance.new("Highlight")
	flash.FillColor = Color3.new(1, 1, 1)
	flash.FillTransparency = 1
	flash.OutlineColor = if side == 1 then LEFT_COLOR else RIGHT_COLOR
	flash.OutlineTransparency = 0.2
	flash.DepthMode = Enum.HighlightDepthMode.Occluded
	flash.Parent = model
	model:PivotTo(home * CFrame.new(0, 12, 0))
	model.Parent = Workspace
	return {
		model = model,
		home = home,
		dir = dir,
		attackT = -10,
		hitT = -10,
		pending = 0,
		lastTaps = 0,
		enterT = os.clock(),
		result = nil,
		resultT = 0,
		flash = flash,
	}
end

local function clearFighters(m: Match)
	for _, f in m.fighters do
		if f.model.Parent then
			burst(f.model:GetPivot().Position + Vector3.new(0, 1.5, 0), { Color3.fromRGB(255, 200, 235) }, 10, 6, 0.6)
			f.model:Destroy()
		end
	end
	m.fighters = {}
end

local function animate(m: Match, now: number)
	local shift = m.value * 2.4 -- the winning Pep drives both across the star (side 1 is at +X)
	for i, f in m.fighters do
		local other = m.fighters[3 - i]
		-- start an attack when taps are queued and the last one has played
		if f.pending > 0 and now - f.attackT > 0.16 and m.phase == "fight" then
			f.pending = math.min(f.pending - 1, 3)
			f.attackT = now
			if other then
				local hitAt = now + 0.11
				other.hitT = hitAt
				task.delay(0.11, function()
					if other.model.Parent then
						local mid = (f.model:GetPivot().Position + other.model:GetPivot().Position) / 2 + Vector3.new(0, 1.6, 0)
						burst(mid, { if i == 1 then LEFT_COLOR else RIGHT_COLOR, Color3.fromRGB(255, 240, 200) }, 6, 9, 0.55)
						other.flash.FillTransparency = 0.35
						TweenService:Create(other.flash, TweenInfo.new(0.2), { FillTransparency = 1 }):Play()
						if m.mySide then
							Sound.play("PepSqueak", { step = math.random(0, 6), jitter = 0.5, volume = 0.35 })
						end
					end
				end)
			end
		end
		local enter = math.clamp((now - f.enterT) / 0.7, 0, 1)
		local drop = (1 - enter) ^ 2 * 12 + math.abs(math.sin(enter * math.pi * 2)) * (1 - enter) * 1.5
		local hop = if m.phase == "fight" then 0.35 * math.abs(math.sin(now * 8 + i)) else 0.12 * math.abs(math.sin(now * 3 + i))
		local a = math.clamp((now - f.attackT) / 0.27, 0, 1)
		local lunge = math.sin(a * math.pi) * 1.8
		local h = math.clamp((now - f.hitT) / 0.3, 0, 1)
		local recoil = if now >= f.hitT then math.sin(h * math.pi) * 0.9 else 0
		-- lunges and recoils run along the line between the two Peps (world X)
		local cf = CFrame.new(shift + f.dir * (lunge - recoil), drop + hop, 0) * f.home
		cf = cf * CFrame.Angles(-0.35 * math.sin(a * math.pi) + 0.45 * math.sin(h * math.pi) * (if now >= f.hitT then 1 else 0), 0, 0)
		if f.result then
			local k = now - f.resultT
			if f.result == "win" then
				local jump = math.abs(math.sin(k * 5)) * 2.6 * math.max(0, 1 - k / 3)
				cf = f.home * CFrame.new(0, jump, 0) * CFrame.Angles(0, k * 9 * math.max(0, 1 - k / 2.2), 0)
			elseif f.result == "lose" then
				local fall = math.clamp(k / 0.45, 0, 1)
				cf = f.home * CFrame.new(0, 0.4 * (1 - fall), 0.8 * fall) * CFrame.Angles(-math.pi / 2 * fall, 0, 0.25 * math.sin(k * 6) * fall)
			else
				cf = f.home * CFrame.new(0, 0.3 * math.abs(math.sin(k * 4)), 0)
			end
		end
		f.model:PivotTo(cf)
	end
end

-- ---------------------------------------------------------------- camera
local function fightCamera(on: boolean)
	local cam = Workspace.CurrentCamera
	local o = origin()
	if not cam then
		return
	end
	if on and o then
		camSaved = true
		cam.CameraType = Enum.CameraType.Scriptable
		-- far enough back (and aimed high enough) to fit tall Peps like robots and rockets
		local from = o + Vector3.new(0, 10, -25)
		TweenService:Create(cam, TweenInfo.new(0.6, Enum.EasingStyle.Quad), { CFrame = CFrame.lookAt(from, o + Vector3.new(0, 4.2, 0)) }):Play()
	elseif not on and camSaved then
		camSaved = false
		cam.CameraType = Enum.CameraType.Custom
	end
end

-- ---------------------------------------------------------------- tapping
local function tap()
	local m = match
	if not m or m.phase ~= "fight" or not m.mySide then
		return
	end
	local now = os.clock()
	while tapTimes[1] and now - tapTimes[1] > 1 do
		table.remove(tapTimes, 1)
	end
	if #tapTimes >= B.maxTapsPerSecond then
		return
	end
	table.insert(tapTimes, now)
	Remotes.get("BattleTap"):FireServer()
	local f = m.fighters[m.mySide]
	if f then
		f.pending += 1
	end
	Sound.play("UIClick", { step = math.random(0, 4), jitter = 0, volume = 0.3 })
	local s = tapBtn:FindFirstChildOfClass("UIScale")
	if s then
		s.Scale = 0.9
		UIKit.tweenScale(s, 1, 0.12)
	end
end

-- ---------------------------------------------------------------- events
local function endMatch(m: Match)
	if match ~= m then
		return
	end
	clearFighters(m)
	match = nil
	barFrame.Visible = false
	tapBtn.Visible = false
	hint.Visible = false
	bigLabel.Visible = false
	fightCamera(false)
end

local function onStart(d: any)
	if match then
		clearFighters(match)
	end
	waitPanel.Visible = false
	local mySide = if d.left.userId == me.UserId then 1 elseif d.right.userId == me.UserId then 2 else nil
	local m: Match = {
		id = d.id,
		mySide = mySide,
		phase = "countdown",
		value = 0,
		shown = 0,
		endsAt = os.clock() + (d.countdown or 3) + (d.duration or 10),
		fighters = {},
		left = d.left,
		right = d.right,
	}
	match = m
	for i, info in { d.left, d.right } do
		local f = buildFighter(info.pep, i)
		if f then
			m.fighters[i] = f
		end
	end
	leftName.Text = d.left.pepName
	rightName.Text = d.right.pepName
	local whoL, whoR = barFrame:FindFirstChild("WhoL") :: TextLabel?, barFrame:FindFirstChild("WhoR") :: TextLabel?
	if whoL and whoR then
		whoL.Text = d.left.name
		whoR.Text = d.right.name
	end
	setBar(0)
	timerLabel.Text = tostring(d.duration or B.duration)
	barFrame.Visible = true
	if mySide then
		fightCamera(true)
		Sound.play("MutateSparkle", { step = 2, volume = 0.6 })
	end
	task.spawn(function()
		for n = d.countdown or 3, 1, -1 do
			if match ~= m then
				return
			end
			showBig(tostring(n), Color3.fromRGB(255, 255, 255))
			if mySide then
				Sound.play("CoinTing", { step = 3 - n, volume = 0.5 })
			end
			task.wait(1)
		end
	end)
end

local function onFight(d: any)
	local m = match
	if not m or d.id ~= m.id then
		return
	end
	m.phase = "fight"
	m.endsAt = os.clock() + (d.endsIn or B.duration)
	showBig("FIGHT!", Color3.fromRGB(255, 220, 90), 0.8)
	if m.mySide then
		tapBtn.Visible = true
		hint.Visible = true
		Sound.play("Poof", { volume = 0.6 })
	end
end

local function onUpdate(d: any)
	local m = match
	if not m or d.id ~= m.id or type(d.taps) ~= "table" then
		return
	end
	m.value = tonumber(d.value) or m.value
	timerLabel.Text = tostring(math.ceil(tonumber(d.left) or 0))
	for i, f in m.fighters do
		local t = tonumber(d.taps[i]) or 0
		if i ~= m.mySide then -- my own taps already animated as I made them
			f.pending += math.max(0, t - f.lastTaps)
		end
		f.lastTaps = t
	end
end

local function onEnd(d: any)
	local m = match
	if not m or d.id ~= m.id then
		return
	end
	m.phase = "over"
	m.value = tonumber(d.value) or m.value
	tapBtn.Visible = false
	hint.Visible = false
	local now = os.clock()
	for i, f in m.fighters do
		f.result = if d.winner == 0 then "draw" elseif d.winner == i then "win" else "lose"
		f.resultT = now
		if f.result == "win" then
			burst(f.model:GetPivot().Position + Vector3.new(0, 2, 0), { Color3.fromRGB(255, 220, 110), Color3.fromRGB(255, 150, 210) }, 26, 14, 0.9)
		end
	end
	local winnerInfo = if d.winner == 1 then m.left elseif d.winner == 2 then m.right else nil
	if d.winner == 0 then
		showBig("DRAW!", Color3.fromRGB(255, 255, 255))
	elseif winnerInfo then
		showBig(`{winnerInfo.pepName} WINS!`, if d.winner == 1 then LEFT_COLOR else RIGHT_COLOR)
	end
	if m.mySide then
		local won = d.winner == m.mySide
		if won then
			Sound.play("MutateSparkle", { step = 7, volume = 0.8 })
			Sound.ladder("CoinTing", 3, 0.08, {})
		end
		local prize = type(d.prizes) == "table" and tonumber(d.prizes[m.mySide]) or 0
		if d.forfeit then
			UI.toast("The battle was called off", "info")
		elseif won and prize and prize > 0 then
			UI.banner(`🏆 Victory! +💰{Format.abbrev(prize)}`, Color3.fromRGB(255, 190, 70), 2.5)
		end
	end
	task.delay(3.4, function()
		endMatch(m)
	end)
end

-- ---------------------------------------------------------------- UI
local function buildUI()
	gui = new("ScreenGui", { Name = "BattleUI", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 7, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, me:WaitForChild("PlayerGui"))
	veil = new("Frame", { Name = "Veil", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 50 }, gui)
	UIKit.gradient(veil, Color3.fromRGB(255, 236, 200), Color3.fromRGB(255, 150, 210))

	-- the tap-race bar (below the coin counter at the top of the HUD)
	barFrame = new("Frame", { Name = "Bar", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 142), Size = UDim2.fromOffset(620, 110), BackgroundTransparency = 1, Visible = false, ZIndex = 5 }, gui)
	new("UISizeConstraint", { MaxSize = Vector2.new(620, 110) }, barFrame)
	barFrame.Size = UDim2.new(0.92, 0, 0, 110)
	-- each side: the Pep's name big, the player's name small under it
	leftName = UIKit.label(barFrame, { Size = UDim2.new(0.45, 0, 0, 30), Position = UDim2.fromOffset(0, 0), Text = "", TextColor3 = LEFT_COLOR, ZIndex = 6 })
	leftName.TextXAlignment = Enum.TextXAlignment.Left
	UIKit.outline(leftName, Color3.fromRGB(110, 40, 80), 2)
	rightName = UIKit.label(barFrame, { Size = UDim2.new(0.45, 0, 0, 30), Position = UDim2.new(0.55, 0, 0, 0), Text = "", TextColor3 = RIGHT_COLOR, ZIndex = 6 })
	rightName.TextXAlignment = Enum.TextXAlignment.Right
	UIKit.outline(rightName, Color3.fromRGB(110, 70, 30), 2)
	for _, side in { "L", "R" } do
		local who = UIKit.label(barFrame, {
			Name = "Who" .. side,
			Size = UDim2.new(0.45, 0, 0, 18),
			Position = if side == "L" then UDim2.fromOffset(2, 30) else UDim2.new(0.55, -2, 0, 30),
			Text = "",
			TextColor3 = Color3.new(1, 1, 1),
			ZIndex = 6,
		})
		who.TextXAlignment = if side == "L" then Enum.TextXAlignment.Left else Enum.TextXAlignment.Right
		UIKit.outline(who, Color3.fromRGB(80, 50, 110), 1.5)
	end
	local track = new("Frame", { Name = "Track", Position = UDim2.fromOffset(0, 50), Size = UDim2.new(1, 0, 0, 34), BackgroundColor3 = Color3.fromRGB(80, 50, 110), ZIndex = 6 }, barFrame)
	UIKit.corner(track, 17)
	UIKit.stroke(track, Color3.new(1, 1, 1), 3)
	local clip = new("Frame", { Size = UDim2.new(1, -6, 1, -6), Position = UDim2.fromOffset(3, 3), BackgroundTransparency = 1, ClipsDescendants = true, ZIndex = 7 }, track)
	UIKit.corner(clip, 14)
	leftFill = new("Frame", { Size = UDim2.fromScale(0.5, 1), BackgroundColor3 = LEFT_COLOR, BorderSizePixel = 0, ZIndex = 7 }, clip)
	UIKit.gradient(leftFill, Color3.fromRGB(255, 160, 210), LEFT_COLOR, 90)
	rightFill = new("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromScale(0.5, 1), BackgroundColor3 = RIGHT_COLOR, BorderSizePixel = 0, ZIndex = 7 }, clip)
	UIKit.gradient(rightFill, Color3.fromRGB(255, 230, 140), RIGHT_COLOR, 90)
	marker = UIKit.label(track, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(52, 52), Text = "✨", ZIndex = 9 })
	timerLabel = UIKit.label(barFrame, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 86), Size = UDim2.fromOffset(80, 26), Text = "", TextColor3 = Color3.new(1, 1, 1), ZIndex = 6 })
	UIKit.outline(timerLabel, Color3.fromRGB(80, 50, 110), 2)

	bigLabel = UIKit.label(gui, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.38), Size = UDim2.fromOffset(520, 110), Text = "", Visible = false, ZIndex = 20 })
	UIKit.outline(bigLabel, Color3.fromRGB(90, 40, 110), 4)
	new("UIScale", {}, bigLabel)

	tapBtn = UIKit.button(gui, {
		name = "Tap",
		size = UDim2.fromOffset(170, 170),
		pos = UDim2.new(0.5, 0, 1, -30),
		anchor = Vector2.new(0.5, 1),
		color = UIKit.PINK,
		text = "TAP!",
		onClick = tap,
	})
	tapBtn.Visible = false
	tapBtn.ZIndex = 10
	if not tapBtn:FindFirstChildOfClass("UIScale") then
		new("UIScale", {}, tapBtn)
	end
	hint = UIKit.label(gui, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -210), Size = UDim2.fromOffset(460, 34), Text = "Tap anywhere as fast as you can!", TextColor3 = Color3.new(1, 1, 1), Visible = false, ZIndex = 10 })
	UIKit.outline(hint, Color3.fromRGB(90, 40, 110), 2)

	-- waiting on a podium
	waitPanel = new("Frame", { Name = "Wait", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -40), Size = UDim2.fromOffset(440, 168), Visible = false, ZIndex = 12 }, gui)
	UIKit.slab(waitPanel, 0.28, UIKit.PINK, UIKit.GOLD)
	local wl = UIKit.label(waitPanel, { Size = UDim2.new(1, -30, 0, 44), Position = UDim2.fromOffset(15, 16), Text = "Waiting for a challenger…", ZIndex = 14 })
	wl.Name = "Text"
	UIKit.button(waitPanel, {
		size = UDim2.fromOffset(250, 60),
		pos = UDim2.fromOffset(20, 84),
		color = UIKit.GOLD,
		text = "Fight the Warlock",
		onClick = function()
			Remotes.get("BattleAction"):FireServer("warlock")
		end,
	}).ZIndex = 14
	UIKit.button(waitPanel, {
		size = UDim2.fromOffset(140, 60),
		pos = UDim2.fromOffset(282, 84),
		color = UIKit.GREY,
		text = "Step down",
		onClick = function()
			waitPanel.Visible = false
			Remotes.get("BattleAction"):FireServer("leave")
		end,
	}).ZIndex = 14
end

local function warpFx(entering: boolean)
	veil.Visible = true
	veil.BackgroundTransparency = 1
	TweenService:Create(veil, TweenInfo.new(0.35, Enum.EasingStyle.Quad), { BackgroundTransparency = 0 }):Play()
	Sound.play("MutateSparkle", { step = if entering then 9 else 4, jitter = 0 })
	task.delay(0.7, function()
		Sound.play("Poof", { volume = 0.6 })
		TweenService:Create(veil, TweenInfo.new(0.6, Enum.EasingStyle.Quad), { BackgroundTransparency = 1 }):Play()
		task.delay(0.65, function()
			veil.Visible = false
		end)
		if entering then
			UI.banner("✨ The Pep Battle Arena ✨", Color3.fromRGB(255, 190, 70), 2.5)
		end
	end)
end

-- ---------------------------------------------------------------- start
function BattleController.init(sound: any, ui: any)
	Sound = sound
	UI = ui
end

function BattleController.start()
	buildUI()
	Remotes.get("Battle").OnClientEvent:Connect(function(phase: string, d: any)
		if type(d) ~= "table" then
			return
		end
		if phase == "wait" then
			waitPanel.Visible = true
		elseif phase == "start" then
			onStart(d)
		elseif phase == "fight" then
			onFight(d)
		elseif phase == "update" then
			onUpdate(d)
		elseif phase == "end" then
			onEnd(d)
		elseif phase == "clear" then
			waitPanel.Visible = false
			local m = match
			if m and m.mySide and (d.id == nil or d.id == m.id) and m.phase == "over" then
				endMatch(m)
			elseif m and m.mySide and d.id == nil then
				endMatch(m)
			end
		end
	end)
	Remotes.get("Fx").OnClientEvent:Connect(function(kind: string, d: any)
		if kind == "ArenaWarp" and type(d) == "table" then
			warpFx(d.entering == true)
		end
	end)
	me:GetAttributeChangedSignal("InArena"):Connect(function()
		if me:GetAttribute("InArena") ~= true then
			waitPanel.Visible = false
			if match then
				endMatch(match)
			end
		end
	end)
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		local m = match
		if not m or not m.mySide or m.phase ~= "fight" then
			return
		end
		local t = input.UserInputType
		local k = input.KeyCode
		if (t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch) and not processed then
			tap()
		elseif k == Enum.KeyCode.Space or k == Enum.KeyCode.E or k == Enum.KeyCode.ButtonA or k == Enum.KeyCode.ButtonR2 then
			tap()
		end
	end)
	RunService.RenderStepped:Connect(function(dt)
		local m = match
		if not m then
			return
		end
		local now = os.clock()
		m.shown += (m.value - m.shown) * math.min(1, dt * 14)
		setBar(m.shown)
		if m.phase == "fight" then
			timerLabel.Text = tostring(math.max(0, math.ceil(m.endsAt - now)))
		end
		local ok, err = pcall(animate, m, now)
		if not ok then
			warn("[BattleController]", err)
		end
	end)
end

return BattleController
