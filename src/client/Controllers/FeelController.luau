--!strict
-- FeelController: turns server Fx events into juice (game-feel-polish skill).
-- Rule: sound, flash, particles and camera fire on the SAME frame for each beat of an action.
-- The server already decided the outcome; nothing here changes gameplay.
--
-- Grab  : 80 ms anticipation squash -> 180 ms ease-out-back hop (stretch 1.2) with a rising
--         boop-bip-BEEP -> land: white flash + 6 sparkles + FOV +2 for 0.1 s + hitstop (Pep only)
--         -> 2 spring wobbles. Rarer = higher pitch + longer hitstop. Steal adds "!" + alarm.
-- Bank  : arc head->pad, big squash, dust ring, pad light-up, "+X/s" pops 140%->100%,
--         thunk + chord in key. Stolen: heist stinger + confetti; the victim hears a soft "aww".
-- Collect: coins fly to the HUD (UIController) with a climbing ting ladder.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local PepMath = require(Shared.Util.PepMath)
local Remotes = require(Shared.Util.Remotes)

local State = require(script.Parent.Parent.State)
local Weather = require(script.Parent.WeatherController)

local FeelController = {}
local Sound: any
local Visual: any
local UI: any
local Toys: any
local me = Players.LocalPlayer
local fxFolder: Folder

local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local FIRE = "rbxasset://textures/particles/fire_main.dds"
local CONFETTI_COLORS = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 90, 160)),
	ColorSequenceKeypoint.new(0.25, Color3.fromRGB(255, 220, 80)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(90, 220, 255)),
	ColorSequenceKeypoint.new(0.75, Color3.fromRGB(140, 255, 120)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(190, 120, 255)),
})

-- ---------- FeelKit primitives ----------

type BurstOpts = {
	texture: string?,
	color: ColorSequence?,
	size: NumberSequence?,
	speed: NumberRange?,
	lifetime: NumberRange?,
	accel: Vector3?,
	spread: Vector2?,
	direction: Enum.NormalId?,
	light: number?,
	transparency: NumberSequence?,
	rotSpeed: NumberRange?,
}

function FeelController.burst(pos: Vector3, count: number, o: BurstOpts?)
	local opts: BurstOpts = o or {}
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.one * 0.2
	p.CFrame = CFrame.new(pos)
	p.Parent = fxFolder
	local e = Instance.new("ParticleEmitter")
	e.Texture = opts.texture or SPARKLE
	e.Color = opts.color or ColorSequence.new(Color3.new(1, 1, 1))
	e.Size = opts.size or NumberSequence.new(0.5, 0)
	e.Speed = opts.speed or NumberRange.new(8, 14)
	e.Lifetime = opts.lifetime or NumberRange.new(0.3, 0.6)
	e.Acceleration = opts.accel or Vector3.zero
	e.SpreadAngle = opts.spread or Vector2.new(180, 180)
	e.EmissionDirection = opts.direction or Enum.NormalId.Top
	e.LightEmission = opts.light or 1
	e.Transparency = opts.transparency or NumberSequence.new(0)
	e.RotSpeed = opts.rotSpeed or NumberRange.new(0)
	e.Rotation = NumberRange.new(0, 360)
	e.Rate = 0
	e.Parent = p
	e:Emit(count)
	task.delay(3, function()
		p:Destroy()
	end)
end

function FeelController.confetti(pos: Vector3, count: number?)
	FeelController.burst(pos, count or 40, {
		color = CONFETTI_COLORS,
		size = NumberSequence.new(0.45),
		speed = NumberRange.new(18, 32),
		lifetime = NumberRange.new(1, 1.6),
		accel = Vector3.new(0, -35, 0),
		spread = Vector2.new(60, 60),
		light = 0.3,
		rotSpeed = NumberRange.new(-300, 300),
	})
end

function FeelController.dustRing(pos: Vector3)
	FeelController.burst(pos, 14, {
		texture = SMOKE,
		color = ColorSequence.new(Color3.fromRGB(255, 245, 235)),
		size = NumberSequence.new(0.8, 2.2),
		speed = NumberRange.new(9, 12),
		lifetime = NumberRange.new(0.35, 0.55),
		spread = Vector2.new(90, 0),
		light = 0,
		transparency = NumberSequence.new(0.3, 1),
	})
end

function FeelController.flash(target: Instance, seconds: number?)
	local h = Instance.new("Highlight")
	h.FillColor = Color3.new(1, 1, 1)
	h.FillTransparency = 0
	h.OutlineTransparency = 1
	h.DepthMode = Enum.HighlightDepthMode.Occluded
	h.Parent = target
	task.delay(seconds or 0.05, function()
		h:Destroy()
	end)
end

local baseFov = 70
local fovBusy = false
function FeelController.fovPulse(delta: number, t: number)
	if State.settings.reduceMotion or fovBusy then
		return
	end
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	fovBusy = true
	local up = TweenService:Create(cam, TweenInfo.new(t * 0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { FieldOfView = baseFov + delta })
	up:Play()
	up.Completed:Once(function()
		local down = TweenService:Create(cam, TweenInfo.new(t * 0.65, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { FieldOfView = baseFov })
		down:Play()
		down.Completed:Once(function()
			fovBusy = false
		end)
	end)
end

function FeelController.shake(amount: number, duration: number)
	if State.settings.reduceMotion then
		return
	end
	local char = me.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum then
		return
	end
	local t0 = os.clock()
	task.spawn(function()
		while os.clock() - t0 < duration do
			local k = 1 - (os.clock() - t0) / duration
			hum.CameraOffset = Vector3.new((math.random() - 0.5) * amount * k, (math.random() - 0.5) * amount * k, 0)
			task.wait()
		end
		hum.CameraOffset = Vector3.zero
	end)
end

local function pepModel(id: string): Model?
	local folder = Workspace:FindFirstChild("Peps")
	return folder and folder:FindFirstChild(id) :: Model?
end

-- ---------- handlers ----------

local handlers: { [string]: (any) -> () } = {}

handlers.Grab = function(d)
	local id = d.pepId
	local rarity = Config.Rarities[d.rarity or 1]
	Visual.feel(id, "grab", d.from, d.rarity)
	local model = pepModel(id)
	local isMe = d.playerId == me.UserId
	local vol = if isMe then 1 else 0.6
	-- boop-bip-BEEP rising (ascending pitch = upward motion); rarer = brighter
	local base = rarity.pitch + (if d.golden then 3 else 0)
	for i, s in { 0, 4, 9 } do
		task.delay(0.08 + (i - 1) * 0.06, function()
			Sound.play("GrabNote", { step = base + s, jitter = 1, at = model and model.PrimaryPart or nil, volume = vol })
		end)
	end
	task.delay(0.26, function()
		local m = pepModel(id)
		if not m or not m.PrimaryPart then
			return
		end
		FeelController.flash(m, 0.05)
		FeelController.burst(m.PrimaryPart.Position + Vector3.new(0, 1.5, 0), 6, { color = ColorSequence.new(rarity.color) })
		if isMe then
			FeelController.fovPulse(2, 0.1)
		end
		Visual.freeze(id, rarity.hitstopMs)
	end)
	if d.steal then
		local victimId = d.victimId
		if victimId then
			local victim = Players:GetPlayerByUserId(victimId)
			local idx = victim and victim:GetAttribute("PlotIndex")
			local plot = idx and State.plotModel(idx)
			local alert = plot and plot:FindFirstChild("Alert")
			local label = alert and alert:FindFirstChildWhichIsA("BillboardGui")
			local text = label and label:FindFirstChildWhichIsA("TextLabel")
			if text then
				text.Text = "❗"
				task.delay(2.5, function()
					text.Text = ""
				end)
			end
			if victimId == me.UserId then
				Sound.play("StealAlarm", { jitter = 0 })
				UI.edgeGlow(Color3.fromRGB(255, 80, 80), 1.2)
			elseif alert then
				Sound.play("StealAlarm", { at = alert :: BasePart, jitter = 0, volume = 0.6 })
			end
		end
	end
end

handlers.Bank = function(d)
	local id = d.pepId
	Visual.feel(id, "bank", d.from)
	task.delay(0.25, function()
		local m = pepModel(id)
		local root = m and m.PrimaryPart
		if not root then
			return
		end
		FeelController.dustRing(root.Position + Vector3.new(0, 0.3, 0))
		Sound.play("BankThunk", { at = root, jitter = 1 })
		Sound.chord("BankChord", 0, { at = root })
		UI.worldPop(root.Position + Vector3.new(0, 4, 0), `+💰{d.income or 0}/s`, Color3.fromRGB(255, 225, 90))
		local idx = m:GetAttribute("PlotIndex")
		local plot = idx and State.plotModel(idx)
		local pad = plot and plot:FindFirstChild("Pad" .. tostring(m:GetAttribute("PadIndex")), true)
		if pad and pad:IsA("BasePart") then
			FeelController.flash(pad, 0.12)
		end
		if d.stolen then
			if d.thiefId == me.UserId then
				Sound.play("HeistComplete", { jitter = 0 })
				Sound.duck(2)
				FeelController.confetti(root.Position + Vector3.new(0, 2, 0), 50)
				UI.banner("🏃 HEIST COMPLETE!", Color3.fromRGB(255, 200, 80))
			else
				FeelController.confetti(root.Position + Vector3.new(0, 2, 0), 25)
			end
		end
	end)
	if d.stolen and d.victimId == me.UserId then
		Sound.play("Aww", { jitter = 0 })
	end
end

handlers.Return = function(d)
	Visual.feel(d.pepId, "pop")
	local m = pepModel(d.pepId)
	if m and m.PrimaryPart then
		FeelController.burst(m.PrimaryPart.Position + Vector3.new(0, 1.5, 0), 10, { color = ColorSequence.new(Color3.fromRGB(255, 200, 240)) })
		Sound.play("PepSqueak", { at = m.PrimaryPart, step = 5 })
	end
end

handlers.Spit = function(d)
	Visual.feel(d.pepId, "pop")
	local m = pepModel(d.pepId)
	if m and m.PrimaryPart then
		Sound.play("PepSqueak", { at = m.PrimaryPart, step = (d.rarity or 1) * 2 })
		if (d.rarity or 1) >= 4 or d.golden then
			local r = Config.Rarities[d.rarity or 1]
			FeelController.burst(
				m.PrimaryPart.Position + Vector3.new(0, 2, 0),
				12,
				{ color = ColorSequence.new(if d.golden then Config.GoldColor else r.color) }
			)
		end
	end
end

handlers.Poof = function(d)
	FeelController.burst(d.pos, 8, {
		texture = SMOKE,
		color = ColorSequence.new(Color3.fromRGB(255, 240, 250)),
		size = NumberSequence.new(1, 2.5),
		speed = NumberRange.new(3, 6),
		lifetime = NumberRange.new(0.4, 0.7),
		light = 0,
		transparency = NumberSequence.new(0.2, 1),
	})
	Sound.play("Poof", { at = d.pos, volume = 0.6 })
end

handlers.Collect = function(d)
	UI.coinBurst(d)
end

handlers.PepOfDay = function(d)
	Visual.dance(d.pepId, 4)
	local m = pepModel(d.pepId)
	if m and m.PrimaryPart then
		UI.worldPop(m.PrimaryPart.Position + Vector3.new(0, 5, 0), "⭐ Pep of the Day!", Color3.fromRGB(255, 220, 90), 3)
		FeelController.burst(m.PrimaryPart.Position + Vector3.new(0, 2, 0), 12, { color = ColorSequence.new(Color3.fromRGB(255, 220, 90)) })
		Sound.play("FoldFanfare", { at = m.PrimaryPart, volume = 0.5, step = 5 })
	end
end

handlers.ChamberInsert = function(d)
	Visual.feel(d.pepId, "pop")
	local m = pepModel(d.pepId)
	if m and m.PrimaryPart then
		Sound.play("PepSqueak", { at = m.PrimaryPart, step = 2 })
	end
end

-- Fold FX (beats match PepVisualController's gather -> unspool -> compress -> implode):
-- light trails on every bead, two orbit rings that tilt, spin up and close in, a core light that
-- builds through the rainbow, rising motes, and a white implode flash at the very end.
local function fxPart(size: Vector3, cf: CFrame, color: Color3, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Size = size
	p.CFrame = cf
	if shape then
		p.Shape = shape
	end
	p.Parent = fxFolder
	return p
end

local function trailBeads(id: string, seconds: number)
	local m = pepModel(id)
	if not m then
		return
	end
	for _, bead in m:GetChildren() do
		if bead:IsA("BasePart") and bead.Name:match("^B%d+$") then
			local a0 = Instance.new("Attachment")
			a0.Position = Vector3.new(0, bead.Size.Y * 0.3, 0)
			a0.Parent = bead
			local a1 = Instance.new("Attachment")
			a1.Position = Vector3.new(0, -bead.Size.Y * 0.3, 0)
			a1.Parent = bead
			local tr = Instance.new("Trail")
			tr.Attachment0, tr.Attachment1 = a0, a1
			tr.Color = ColorSequence.new(bead.Color, Color3.new(1, 1, 1))
			tr.LightEmission = 1
			tr.Lifetime = 0.28
			tr.Transparency = NumberSequence.new(0.15, 1)
			tr.FaceCamera = true
			tr.Parent = bead
			task.delay(seconds, function()
				tr:Destroy()
				a0:Destroy()
				a1:Destroy()
			end)
		end
	end
end

handlers.FoldStart = function(d)
	local T = Config.Fold.showSeconds
	for i, id in d.pepIds do
		Visual.startFold(id, d.center, i)
		trailBeads(id, T + 0.1)
	end
	local near = false
	local hrp = State.rootPart()
	if hrp and (hrp.Position - d.center).Magnitude < 70 then
		near = true
	end
	for i = 0, 9 do
		task.delay(i * (T / 10), function()
			Sound.play("GrabNote", { at = d.center, step = i * 2, jitter = 0, volume = if near then 1 else 0.5 })
		end)
	end

	-- core: light + rising motes
	local core = fxPart(Vector3.one * 0.5, CFrame.new(d.center), Color3.new(1, 1, 1), Enum.PartType.Ball)
	core.Transparency = 1
	local light = Instance.new("PointLight")
	light.Range = 18
	light.Brightness = 0
	light.Shadows = false
	light.Parent = core
	local motes = Instance.new("ParticleEmitter")
	motes.Texture = SPARKLE
	motes.Color = CONFETTI_COLORS
	motes.LightEmission = 1
	motes.Size = NumberSequence.new(0.35, 0)
	motes.Lifetime = NumberRange.new(0.8, 1.3)
	motes.Speed = NumberRange.new(2, 5)
	motes.SpreadAngle = Vector2.new(35, 35)
	motes.EmissionDirection = Enum.NormalId.Top
	motes.Rate = 0
	motes.Parent = core
	-- two orbit rings (flat neon discs read as rings edge-on; thin + tilted)
	local rings = {}
	for k = 1, 2 do
		local r = fxPart(Vector3.new(0.12, 7, 7), CFrame.new(d.center), if k == 1 then Color3.fromRGB(255, 140, 220) else Color3.fromRGB(140, 220, 255), Enum.PartType.Cylinder)
		r.Transparency = 1
		rings[k] = r
	end
	local flash: Part? = nil
	local t0 = os.clock()
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local p = math.clamp((os.clock() - t0) / T, 0, 1)
		local compress = math.clamp((p - 0.6) / 0.26, 0, 1)
		local ringIn = math.clamp((p - 0.15) / 0.2, 0, 1)
		light.Brightness = 1 + 7 * p * p
		light.Color = Color3.fromHSV((os.clock() * 0.6) % 1, 0.45, 1)
		motes.Rate = 12 + 70 * p
		for k, r in rings do
			local spin = (os.clock() - t0) * (2 + 10 * compress) * (if k == 1 then 1 else -1.3)
			local size = 7.5 * (1 - 0.75 * compress)
			r.Size = Vector3.new(0.12, size, size)
			r.Transparency = 1 - 0.65 * ringIn
			r.CFrame = CFrame.new(d.center + Vector3.new(0, 0.5 + compress, 0))
				* CFrame.Angles(math.rad(if k == 1 then 70 else 110), spin, math.rad(90))
		end
		if p >= 0.86 and not flash then
			flash = fxPart(Vector3.one * 0.6, CFrame.new(d.center + Vector3.new(0, 1.6, 0)), Color3.new(1, 1, 1), Enum.PartType.Ball)
			local f = flash :: Part
			TweenService:Create(f, TweenInfo.new(T * 0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = Vector3.one * 5 }):Play()
			Sound.play("GrabNote", { at = d.center, step = 24, jitter = 0 })
		end
		if p >= 1 then
			conn:Disconnect()
			core:Destroy()
			for _, r in rings do
				r:Destroy()
			end
			if flash then
				TweenService:Create(flash, TweenInfo.new(0.35), { Size = Vector3.one * 9, Transparency = 1 }):Play()
				task.delay(0.4, function()
					if flash then
						flash:Destroy()
					end
				end)
			end
		end
	end)
end

-- Reveal: shockwave ring + light pillar + sparkle shower on top of the confetti and banner.
local function revealFx(center: Vector3, color: Color3)
	local floorY = center.Y - 3.3
	local wave = fxPart(Vector3.new(0.2, 3, 3), CFrame.new(center.X, floorY, center.Z) * CFrame.Angles(0, 0, math.rad(90)), color, Enum.PartType.Cylinder)
	wave.Transparency = 0.1
	TweenService:Create(wave, TweenInfo.new(0.7, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), { Size = Vector3.new(0.2, 34, 34), Transparency = 1 }):Play()
	local pillar = fxPart(Vector3.new(60, 3.5, 3.5), CFrame.new(center + Vector3.new(0, 27, 0)) * CFrame.Angles(0, 0, math.rad(90)), color, Enum.PartType.Cylinder)
	pillar.Transparency = 0.25
	TweenService:Create(pillar, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.new(60, 0.2, 0.2), Transparency = 1 }):Play()
	FeelController.burst(center + Vector3.new(0, 2, 0), 40, {
		color = ColorSequence.new(color, Color3.new(1, 1, 1)),
		size = NumberSequence.new(0.6, 0),
		speed = NumberRange.new(10, 22),
		lifetime = NumberRange.new(0.6, 1.1),
		accel = Vector3.new(0, -12, 0),
	})
	task.delay(1, function()
		wave:Destroy()
		pillar:Destroy()
	end)
end

handlers.FoldReveal = function(d)
	for _, id in d.pepIds do
		Visual.feel(id, "pop")
	end
	local shape = PepMath.shape(d.shape)
	local revealed = d.pepIds[1] and pepModel(d.pepIds[1])
	local rarity = revealed and revealed:GetAttribute("Rarity")
	local rc = Config.Rarities[if typeof(rarity) == "number" then rarity else 1]
	revealFx(d.center, if rc then rc.color else Color3.fromRGB(255, 220, 120))
	FeelController.confetti(d.center + Vector3.new(0, 3, 0), 70)
	Sound.play("FoldFanfare", { at = d.center, jitter = 0 })
	local hrp = State.rootPart()
	local mine = table.find(d.names, me.DisplayName) ~= nil
	if (hrp and (hrp.Position - d.center).Magnitude < 70) or mine then
		Sound.duck(3)
		if shape then
			local first = table.find(d.firsts, me.DisplayName) ~= nil
			UI.banner(`{shape.icon} {string.upper(shape.name)}!` .. (if first then "\nNEW!" else ""), Color3.fromRGB(255, 220, 120))
		end
		if mine then
			FeelController.fovPulse(3, 0.2)
		end
	end
end

handlers.Golden = function(d)
	if d.phase == "warn" then
		UI.goldenCountdown(d.at)
		for i = 0, 6 do
			task.delay(i * 2, function()
				Sound.play("GoldenSiren", { jitter = 0, step = if i % 2 == 0 then 0 else 3 })
			end)
		end
	elseif d.phase == "rush" then
		UI.banner("✨ GOLDEN RUSH! ✨", Config.GoldColor)
		UI.edgeGlow(Config.GoldColor, 2)
		Sound.duck(1.5)
		Weather.start("golden") -- golden sky + falling sparkles for the whole rush
	elseif d.phase == "end" then
		Weather.stop("golden")
	end
end

handlers.Evolve = function(d)
	local plot = State.plotModel(d.plotIndex)
	local floor = plot and plot:FindFirstChild("Floor") :: BasePart?
	if d.phase == "launch" then
		Sound.play("EvolveLaunch", { at = floor, jitter = 0 })
		if floor then
			local e = Instance.new("ParticleEmitter")
			e.Texture = FIRE
			e.Color = ColorSequence.new(Color3.fromRGB(255, 170, 60), Color3.fromRGB(255, 80, 40))
			e.Size = NumberSequence.new(6, 1)
			e.Lifetime = NumberRange.new(0.6, 1)
			e.Speed = NumberRange.new(20, 30)
			e.Rate = 120
			e.EmissionDirection = Enum.NormalId.Bottom
			e.SpreadAngle = Vector2.new(25, 25)
			e.LightEmission = 1
			e.Parent = floor
			task.delay(4.5, function()
				e.Enabled = false
				task.delay(1.5, function()
					e:Destroy()
				end)
			end)
		end
		local hrp = State.rootPart()
		if hrp and floor and (hrp.Position - floor.Position).Magnitude < 80 then
			FeelController.shake(0.3, 1.2)
		end
	else
		task.delay(1.9, function()
			Sound.play("EvolveLand", { at = floor, jitter = 0 })
			Sound.chord("BankChord", 0, { at = floor })
			if floor then
				FeelController.dustRing(floor.Position + Vector3.new(0, 1, 0))
				FeelController.confetti(floor.Position + Vector3.new(0, 6, 0), 60)
			end
			if d.plotIndex == me:GetAttribute("PlotIndex") then
				UI.banner("🚀 EVOLVED!", Color3.fromRGB(255, 160, 80))
			end
		end)
	end
end

handlers.MembraneLock = function(d)
	local plot = State.plotModel(d.plotIndex)
	local membrane = plot and plot:FindFirstChild("Membrane") :: BasePart?
	local mesh = membrane and membrane:FindFirstChildOfClass("SpecialMesh")
	if not membrane or not mesh then
		return
	end
	local shield = plot and plot:FindFirstChild("Shield")
	if shield and shield:IsA("Model") then
		-- Art.Shield: the jelly dome springs up out of the Lab floor (it scales about the floor centre)
		if d.on then
			task.spawn(function()
				local t0 = os.clock()
				while os.clock() - t0 < 0.7 and shield.Parent do
					local a = TweenService:GetValue((os.clock() - t0) / 0.7, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out)
					shield:ScaleTo(math.max(0.05, 0.15 + 0.85 * a))
					RunService.RenderStepped:Wait()
				end
				if shield.Parent then
					shield:ScaleTo(1)
				end
			end)
			Sound.play("MembraneBoing", { at = membrane, jitter = 0, step = -2 })
		else
			Sound.play("Poof", { at = membrane, volume = 0.5 })
		end
		return
	end
	if d.on then
		mesh.Scale = Vector3.new(0.15, 0.15, 0.15)
		TweenService:Create(mesh, TweenInfo.new(0.7, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out), { Scale = Vector3.one }):Play()
		Sound.play("MembraneBoing", { at = membrane, jitter = 0, step = -2 })
	else
		mesh.Scale = Vector3.one
		Sound.play("Poof", { at = membrane, volume = 0.5 })
	end
end

handlers.MembraneUpgrade = function(d)
	local plot = State.plotModel(d.plotIndex)
	local membrane = plot and plot:FindFirstChild("Membrane") :: BasePart?
	if membrane then
		FeelController.burst(membrane.Position + Vector3.new(0, 10, -30), 30, { color = CONFETTI_COLORS })
	end
end

handlers.Bounced = function(d)
	Sound.play("MembraneBoing", { jitter = 1 })
	UI.toast("🔵 BOING! That Lab is locked.", "soft")
	Toys.guardNope(d.plotIndex)
end

handlers.TrapCaught = function(d)
	Sound.play("ConfettiPop", { jitter = 1 })
	UI.worldPop(d.pos + Vector3.new(0, 4, 0), `🎉 Got {d.victimName}!`, Color3.fromRGB(140, 255, 140), 2)
end

handlers.Cannon = function(d)
	FeelController.confetti(d.pos, 30)
	Sound.play("ConfettiPop", { at = d.pos, jitter = 1 })
	Toys.cannonKnock(d.pos, d.dir)
end

handlers.TugEnd = function(d)
	FeelController.confetti(d.pos + Vector3.new(0, 3, 0), 40)
	if d.winnerId == me.UserId then
		Sound.play("HeistComplete", { jitter = 0 })
	elseif d.loserId == me.UserId then
		Sound.play("Aww", { jitter = 0 })
	end
end

handlers.Burp = function(d)
	local mouth = Vector3.new(-88, 4, 0)
	Sound.play("Burp", { at = mouth, jitter = 1 })
	FeelController.burst(mouth, 12, {
		texture = SMOKE,
		color = ColorSequence.new(Color3.fromRGB(255, 200, 240)),
		size = NumberSequence.new(1.5, 4),
		speed = NumberRange.new(6, 10),
		lifetime = NumberRange.new(0.6, 1),
		direction = Enum.NormalId.Right,
		spread = Vector2.new(30, 30),
		light = 0,
		transparency = NumberSequence.new(0.2, 1),
	})
	UI.toast(`💨 {d.by} made the Ribosome BURP!`, "info")
end

handlers.MissingYou = function(d)
	for _, id in d.pepIds do
		Visual.excite(id, 4)
		local m = pepModel(id)
		if m and m.PrimaryPart then
			FeelController.burst(m.PrimaryPart.Position + Vector3.new(0, 2, 0), 5, { color = ColorSequence.new(Color3.fromRGB(255, 120, 180)) })
		end
	end
	Visual.feel(d.showOff, "pop")
	Sound.play("FoldFanfare", { volume = 0.5, step = 7, jitter = 0 })
end

handlers.TugStart = function(_d) end

-- ---------- weather ----------

-- The looks themselves (sky, particles, lightning, meteors, rainbows) live in WeatherController.
local function stopWeather()
	Weather.stop()
end

local function startWeather(mut: string)
	Weather.start(mut)
end

handlers.Weather = function(d)
	if d.phase == "warn" then
		UI.banner(`{d.title}\nin {math.max(0, math.ceil(d.at - Workspace:GetServerTimeNow()))}s!`, Color3.fromRGB(200, 240, 255), 3)
		Sound.play("WeatherChime", { jitter = 0 })
		task.delay(0.35, function()
			Sound.play("WeatherChime", { jitter = 0, step = 4 })
		end)
	elseif d.phase == "start" then
		startWeather(d.mut)
		local mut = PepMath.mutation(d.mut)
		UI.banner(`{d.title}!\nPeps turn {if mut then mut.name else "special"}!`, if mut then mut.color else nil, 3)
		if mut then
			UI.edgeGlow(mut.color, 2)
		end
		Sound.duck(2)
		Sound.chord("WeatherChime", 0)
	elseif d.phase == "end" then
		stopWeather()
		UI.toast("The weather cleared up ☀️", "info")
	end
end

-- Admin events with a sky of their own: Coin Party, Pep Rain, Lucky Belt (AdminService fires these).
handlers.EventWeather = function(d)
	if type(d.kind) == "string" then
		Weather.start(d.kind, if type(d.seconds) == "number" then d.seconds else 15)
	end
end

handlers.Mutated = function(d)
	task.wait(0.05) -- the rebuilt model replicates a frame later
	Visual.feel(d.pepId, "pop")
	local m = pepModel(d.pepId)
	local mut = PepMath.mutation(d.mut)
	if m and m.PrimaryPart and mut then
		local pos = m.PrimaryPart.Position + Vector3.new(0, 2, 0)
		FeelController.burst(pos, 18, { color = if mut.id == "rainbow" then CONFETTI_COLORS else ColorSequence.new(mut.color) })
		FeelController.flash(m, 0.08)
		Sound.play("MutateSparkle", { at = m.PrimaryPart })
		if m:GetAttribute("OwnerId") == me.UserId then
			UI.worldPop(pos + Vector3.new(0, 3, 0), `{mut.icon} {mut.name}! ×{mut.mult}`, mut.color, 2.5)
		end
	end
end

handlers.TaskReady = function(_d)
	Sound.chord("TaskDone", 4)
	UI.refreshQuestBadge()
end

handlers.TaskClaimed = function(_d)
	Sound.chord("TaskDone", 7)
	local hrp = State.rootPart()
	if hrp then
		FeelController.confetti(hrp.Position + Vector3.new(0, 3, 0), 30)
	end
end

handlers.GiftOpened = function(_d)
	Sound.chord("GiftOpen", 0)
	UI.edgeGlow(Config.GoldColor, 0.8)
	local hrp = State.rootPart()
	if hrp then
		FeelController.confetti(hrp.Position + Vector3.new(0, 3, 0), 40)
	end
end

-- New hat on: a little pop + sparkle (the model was rebuilt with the new hat)
handlers.HatChanged = function(d)
	task.wait(0.05)
	Visual.feel(d.pepId, "pop")
	local m = pepModel(d.pepId)
	if m and m.PrimaryPart then
		FeelController.burst(m.PrimaryPart.Position + Vector3.new(0, (m:GetAttribute("Height") or 2) + 0.5, 0), 10, { color = CONFETTI_COLORS, speed = NumberRange.new(3, 7) })
		Sound.play("PepSqueak", { at = m.PrimaryPart, step = 6 })
	end
end

-- Feeding: a happy hop, candy hearts and a climbing chirp per level.
handlers.Fed = function(d)
	Visual.feel(d.pepId, "pop")
	local m = pepModel(d.pepId)
	if m and m.PrimaryPart then
		local pos = m.PrimaryPart.Position + Vector3.new(0, 2.5, 0)
		FeelController.burst(pos, 14, { color = ColorSequence.new(Color3.fromRGB(255, 130, 190)), speed = NumberRange.new(4, 9) })
		Sound.chord("PepSqueak", (d.lvl or 2) * 2, { at = m.PrimaryPart })
		if m:GetAttribute("OwnerId") == me.UserId then
			UI.worldPop(pos + Vector3.new(0, 2, 0), `🍬 Lv{d.lvl}!`, Color3.fromRGB(255, 170, 220), 1.6)
		end
	end
end

-- Bead Bandit raids
handlers.Bandit = function(d)
	local mine = d.ownerId == me.UserId
	-- the sky goes dusky while a Bandit is out, and clears the moment the raid is over
	if d.phase == "incoming" then
		Weather.start("bandit", 45)
	elseif d.phase == "caught" or d.phase == "scared" or d.phase == "escaped" then
		Weather.stop("bandit")
	end
	if d.phase == "incoming" then
		if mine then
			UI.banner("🦝 BANDIT INCOMING!\nLock 🔒 or catch it!", Color3.fromRGB(255, 140, 120), 2.5)
			Sound.play("StealAlarm", { jitter = 0, step = -3 })
		end
	elseif d.phase == "grab" then
		if mine then
			UI.banner("🦝 THE BANDIT GRABBED A PEP!\nCATCH IT!", Color3.fromRGB(255, 110, 110), 2.5)
			UI.edgeGlow(Color3.fromRGB(255, 90, 90), 1.5)
		end
		Sound.play("StealAlarm", { jitter = 0, volume = if mine then 1 else 0.4 })
	elseif d.phase == "caught" or d.phase == "scared" then
		if typeof(d.pos) == "Vector3" then
			FeelController.confetti(d.pos + Vector3.new(0, 3, 0), 50)
			FeelController.burst(d.pos + Vector3.new(0, 2, 0), 16, {
				texture = SMOKE,
				color = ColorSequence.new(Color3.fromRGB(230, 220, 255)),
				size = NumberSequence.new(1.2, 3),
				speed = NumberRange.new(4, 8),
				light = 0,
				transparency = NumberSequence.new(0.2, 1),
			})
		end
		Sound.play("HeistComplete", { jitter = 0 })
		if d.by == me.UserId then
			UI.banner(if d.phase == "caught" then "🦝 GOTCHA!" else "🦝 SHOO!", Color3.fromRGB(255, 220, 120), 1.8)
			Sound.duck(1.5)
		end
	elseif d.phase == "escaped" then
		if mine then
			UI.toast("🦝 The Bandit got away… but your Pep wriggled free and hopped home 🏠", "soft")
		end
		Sound.play("Aww", { jitter = 0, volume = if mine then 1 else 0.3 })
	elseif d.phase == "bonked" then
		Sound.play("MembraneBoing", { at = d.pos, step = -2 })
	end
end

handlers.BanditBubbled = function(d)
	local bandit = Workspace:FindFirstChild("BeadBandit") :: Model?
	if not bandit or not bandit.PrimaryPart then
		return
	end
	local art = bandit:GetAttribute("Look") == "art" -- the hooded rogue is taller than the bead one
	local b = Instance.new("Part")
	b.Name = "BanditBubble"
	b.Shape = Enum.PartType.Ball
	b.Size = Vector3.one * (if art then 9.5 else 8)
	b.Color = Color3.fromRGB(170, 230, 255)
	b.Material = Enum.Material.Glass
	b.Transparency = 0.55
	b.Anchored = false
	b.CanCollide = false
	b.CanQuery = false
	b.CanTouch = false
	b.Massless = true
	b.CFrame = bandit.PrimaryPart.CFrame * CFrame.new(0, if art then 3.9 else 2, 0)
	local w = Instance.new("WeldConstraint")
	w.Part0 = bandit.PrimaryPart
	w.Part1 = b
	w.Parent = b
	b.Parent = bandit
	Sound.play("SlimeSquelch", { at = bandit.PrimaryPart, step = 2 })
	task.delay(d.seconds or 2, function()
		if b.Parent then
			local pos = b.Position
			b:Destroy()
			FeelController.burst(pos, 18, { color = ColorSequence.new(Color3.fromRGB(170, 230, 255)), speed = NumberRange.new(10, 18) })
		end
	end)
end

handlers.LoginReward = function(d)
	UI.banner(`📅 DAY {d.day} GIFT!\n{d.what}`, Color3.fromRGB(255, 220, 140), 2.6)
	Sound.chord("GiftOpen", 0)
end

-- Lab Alarm: someone walked into YOUR Lab.
handlers.Alarm = function(d)
	UI.banner(`🚨 {string.upper(d.name or "SOMEONE")} IS IN YOUR LAB! 🚨`, Color3.fromRGB(255, 110, 110), 2.2)
	UI.edgeGlow(Color3.fromRGB(255, 80, 80), 1.2)
	for i = 0, 2 do
		task.delay(i * 0.35, function()
			Sound.play("StealAlarm", { jitter = 0, step = if i % 2 == 0 then 0 else 4 })
		end)
	end
end

-- a new Lab story built (everyone sees the call-out; the owner gets the big moment)
handlers.FloorBuilt = function(d)
	if d.plotIndex == me:GetAttribute("PlotIndex") then
		local f = Config.Floors[d.floor or 2]
		UI.banner(`{f.icon} {string.upper(f.name)}!\n+{f.pads} pads upstairs`, Color3.fromRGB(255, 210, 130), 3)
		Sound.chord("FoldFanfare", 0)
		Sound.duck(2.5)
		FeelController.fovPulse(3, 0.3)
	end
end

-- Candy Tower bell: a ringing chord everyone nearby hears; the ringer gets confetti + FOV pop.
handlers.TowerBell = function(d)
	Sound.chord("FoldFanfare", 7, { at = d.pos })
	task.delay(0.25, function()
		Sound.chord("FoldFanfare", 12, { at = d.pos, volume = 0.8 })
	end)
	FeelController.burst(d.pos, 24, { color = ColorSequence.new(Config.GoldColor), speed = NumberRange.new(10, 20) })
	if d.by == me.UserId then
		FeelController.confetti(d.pos + Vector3.new(0, 2, 0), 60)
		FeelController.fovPulse(3, 0.25)
		if (d.prize or 0) > 0 then
			UI.banner("🔔 TOP OF THE TOWER! 🔔", Color3.fromRGB(255, 150, 210), 2.5)
			Sound.duck(2)
		end
	end
end

handlers.IndexMilestone = function(d)
	UI.banner(`🏅 INDEX {d.found}!\nCoins +{math.floor((d.bonus or 0) * 100 + 0.5)}% forever`, Color3.fromRGB(140, 230, 140), 3)
	Sound.chord("TaskDone", 12)
	Sound.duck(2)
	local hrp = State.rootPart()
	if hrp then
		FeelController.confetti(hrp.Position + Vector3.new(0, 3, 0), 50)
	end
end

-- Bubble Wand: a hit wraps the thief in a wobbling bubble for the freeze time.
local BUBBLE_BLUE = Color3.fromRGB(170, 230, 255)

local function bubbleAround(char: Model, seconds: number)
	local hrp = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hrp then
		return
	end
	local b = Instance.new("Part")
	b.Name = "WandBubble"
	b.Shape = Enum.PartType.Ball
	b.Size = Vector3.one * 7
	b.Color = BUBBLE_BLUE
	b.Material = Enum.Material.Glass
	b.Transparency = 0.55
	b.CanCollide = false
	b.CanQuery = false
	b.CanTouch = false
	b.Massless = true
	b.CFrame = hrp.CFrame
	local w = Instance.new("WeldConstraint")
	w.Part0 = hrp
	w.Part1 = b
	w.Parent = b
	b.Parent = fxFolder
	if not State.settings.reduceMotion then
		TweenService:Create(b, TweenInfo.new(0.35, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Size = Vector3.new(7.6, 6.6, 7.6) }):Play()
	end
	task.delay(seconds, function()
		local pos = b.Position
		b:Destroy()
		FeelController.burst(pos, 20, { color = ColorSequence.new(BUBBLE_BLUE), speed = NumberRange.new(10, 18) })
		Sound.play("Poof", { at = pos, step = 5 })
	end)
end

-- Star wand shot (art/WandKit.blend): the wand winds back and flicks, the star gem flashes, a
-- sparkle ring pops at the tip, then a spinning pink-and-gold DNA helix (ReplicatedStorage.Art.Helix)
-- flies to the target trailing glitter and bursts into stars. Textures: art/fx/fx_wand*.png.
local WAND_PINK = Color3.fromRGB(255, 120, 200)
local WAND_GOLD = Color3.fromRGB(255, 205, 90)
local WAND_FX = {
	star = "rbxassetid://94605489513462",
	glint = "rbxassetid://101984527721548",
	ring = "rbxassetid://71559866930918",
	trail = "rbxassetid://116853904654236",
}
local HELIX_COLORS: { [string]: Color3 } = {
	HelixStrandA = Color3.fromRGB(255, 70, 170),
	HelixStrandB = Color3.fromRGB(255, 185, 40),
	HelixRungs = Color3.fromRGB(255, 225, 245),
}
local HELIX_SCALE = 1.35 -- pastel world: the shot needs to be big and outlined to read
local PINK_GOLD = ColorSequence.new(WAND_PINK, WAND_GOLD)

-- A camera-facing card that grows, spins and fades (rings and star flashes).
local function popCard(pos: Vector3, image: string, color: Color3, from: number, to: number, t: number, spin: number?)
	local a = Instance.new("Attachment")
	a.Parent = Workspace.Terrain
	a.WorldPosition = pos
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromScale(from, from)
	bb.LightInfluence = 0
	bb.Brightness = 2
	bb.Parent = a
	local img = Instance.new("ImageLabel")
	img.BackgroundTransparency = 1
	img.Size = UDim2.fromScale(1, 1)
	img.Image = image
	img.ImageColor3 = color
	img.Rotation = math.random(0, 359)
	img.Parent = bb
	local info = TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(bb, info, { Size = UDim2.fromScale(to, to) }):Play()
	TweenService:Create(img, info, { ImageTransparency = 1, Rotation = img.Rotation + (spin or 0) }):Play()
	task.delay(t + 0.05, function()
		a:Destroy()
	end)
end

-- Pink and gold stars plus white glints flying out of a point.
local function starBurst(pos: Vector3, count: number, speed: number)
	FeelController.burst(pos, count, {
		texture = WAND_FX.star,
		color = PINK_GOLD,
		size = NumberSequence.new(0.9, 0),
		speed = NumberRange.new(speed * 0.5, speed),
		lifetime = NumberRange.new(0.35, 0.7),
		accel = Vector3.new(0, -12, 0),
		rotSpeed = NumberRange.new(-220, 220),
		light = 0.6,
	})
	FeelController.burst(pos, math.ceil(count / 2), {
		texture = WAND_FX.glint,
		size = NumberSequence.new(1.4, 0),
		speed = NumberRange.new(speed * 0.3, speed * 0.8),
		lifetime = NumberRange.new(0.25, 0.5),
	})
end

local function wandTip(tool: Instance?): Vector3?
	local handle = tool and tool:FindFirstChild("Handle")
	local tip = handle and handle:FindFirstChild("Tip")
	return if tip and tip:IsA("Attachment") then tip.WorldPosition else nil
end

-- Wind back, flick forward, wobble home (Tool.Grip; local only, every client plays its own).
local function flickWand(tool: Tool)
	if State.settings.reduceMotion then
		return
	end
	local saved = tool:GetAttribute("BaseGrip")
	local base: CFrame = if typeof(saved) == "CFrame" then saved else tool.Grip
	tool:SetAttribute("BaseGrip", base)
	local back = TweenService:Create(tool, TweenInfo.new(0.07, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Grip = base * CFrame.Angles(-0.55, 0, 0) })
	back:Play()
	back.Completed:Once(function()
		local fwd = TweenService:Create(tool, TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Grip = base * CFrame.Angles(0.5, 0, 0) })
		fwd:Play()
		fwd.Completed:Once(function()
			TweenService:Create(tool, TweenInfo.new(0.45, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out), { Grip = base }):Play()
		end)
	end)
end

-- The star lights up when it fires.
local function flashStar(tool: Instance)
	local gem = tool:FindFirstChild("WandGem")
	if not (gem and gem:IsA("BasePart")) then
		return
	end
	local light = gem:FindFirstChild("TipGlow")
	if light and light:IsA("PointLight") then
		light.Brightness = 6
		TweenService:Create(light, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Brightness = 0 }):Play()
	end
	FeelController.flash(gem, 0.08)
end

-- Returns the shot model and its full flying scale.
local function helixModel(): (Model, number)
	local art = ReplicatedStorage:FindFirstChild("Art")
	local kit = art and art:FindFirstChild("Helix")
	if kit and kit:IsA("Model") and kit:FindFirstChild("HelixStrandA") then
		local m = kit:Clone()
		for _, p in m:GetChildren() do
			if p:IsA("BasePart") then
				p.Anchored = true
				p.CanCollide = false
				p.CanQuery = false
				p.CanTouch = false
				p.CastShadow = false
				p.Color = HELIX_COLORS[p.Name] or p.Color
				p.Material = if p.Name == "HelixRungs" then Enum.Material.Neon else Enum.Material.SmoothPlastic
			end
		end
		local outline = Instance.new("Highlight")
		outline.FillTransparency = 1
		outline.OutlineColor = Color3.new(1, 1, 1)
		outline.OutlineTransparency = 0.2
		outline.DepthMode = Enum.HighlightDepthMode.Occluded
		outline.Parent = m
		return m, HELIX_SCALE
	end
	-- no art: the old glass bubble
	local m = Instance.new("Model")
	local ball = Instance.new("Part")
	ball.Shape = Enum.PartType.Ball
	ball.Size = Vector3.one * 1.6
	ball.Color = BUBBLE_BLUE
	ball.Material = Enum.Material.Glass
	ball.Transparency = 0.35
	ball.Anchored = true
	ball.CanCollide = false
	ball.CanQuery = false
	ball.CanTouch = false
	ball.Parent = m
	m.PrimaryPart = ball
	return m, 1
end

-- The glitter trail, sparkles and glow that ride along with the helix.
local function helixCore(): (Part, ParticleEmitter)
	local core = Instance.new("Part")
	core.Name = "HelixCore"
	core.Transparency = 1
	core.Size = Vector3.one * 0.2
	core.Anchored = true
	core.CanCollide = false
	core.CanQuery = false
	core.CanTouch = false
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(-0.9, 0, 0)
	a0.Parent = core
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0.9, 0, 0)
	a1.Parent = core
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Texture = WAND_FX.trail
	trail.TextureMode = Enum.TextureMode.Stretch
	trail.Color = PINK_GOLD
	trail.LightEmission = 1
	trail.LightInfluence = 0
	trail.Transparency = NumberSequence.new(0.05, 1)
	trail.WidthScale = NumberSequence.new(1, 0.25)
	trail.Lifetime = 0.35
	trail.FaceCamera = true
	trail.MinLength = 0.05
	trail.Parent = core
	local spark = Instance.new("ParticleEmitter")
	spark.Texture = WAND_FX.glint
	spark.Color = PINK_GOLD
	spark.Size = NumberSequence.new(0.8, 0)
	spark.Lifetime = NumberRange.new(0.3, 0.6)
	spark.Speed = NumberRange.new(1, 3)
	spark.SpreadAngle = Vector2.new(180, 180)
	spark.Rotation = NumberRange.new(0, 360)
	spark.RotSpeed = NumberRange.new(-200, 200)
	spark.Drag = 3
	spark.LightEmission = 1
	spark.Rate = 50
	spark.Parent = core
	local light = Instance.new("PointLight")
	light.Color = WAND_PINK
	light.Brightness = 2.5
	light.Range = 12
	light.Parent = core
	return core, spark
end

-- Flies the helix from `from` to `to`, spinning about its own axis, then bursts it.
local function flyHelix(from: Vector3, to: Vector3, arrived: () -> ())
	local m, full = helixModel()
	local core, spark = helixCore()
	local dist = (to - from).Magnitude
	local dir = if dist > 0.01 then (to - from).Unit else Vector3.zAxis
	local t = math.clamp(dist / 70, 0.22, 0.75)
	local look = CFrame.lookAt(Vector3.zero, dir) * CFrame.Angles(-math.pi / 2, 0, 0) -- helix axis along the flight
	local spinRate = if State.settings.reduceMotion then 5 else 16
	local scale = 0.35 * full
	m:ScaleTo(scale)
	m:PivotTo(CFrame.new(from) * look)
	core.CFrame = CFrame.new(from) * look
	m.Parent = fxFolder
	core.Parent = fxFolder
	local t0 = os.clock()
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local age = os.clock() - t0
		local k = math.min(age / t, 1)
		local e = 1 - (1 - k) ^ 1.6
		local pos = from:Lerp(to, e) + Vector3.yAxis * (math.sin(k * math.pi) * math.min(dist * 0.04, 1.5))
		if scale < full then
			scale = math.min(full, (0.35 + age * 6) * full)
			m:ScaleTo(scale)
		end
		m:PivotTo(CFrame.new(pos) * look * CFrame.Angles(0, age * spinRate, 0))
		core.CFrame = CFrame.new(pos) * look
		if k < 1 then
			return
		end
		conn:Disconnect()
		spark.Enabled = false
		-- the helix unzips into light
		for _, p in m:GetChildren() do
			if p:IsA("BasePart") then
				TweenService:Create(p, TweenInfo.new(0.15), { Transparency = 1 }):Play()
			end
		end
		task.spawn(function()
			for i = 1, 5 do
				m:ScaleTo(full * (1 + i * 0.12))
				task.wait()
			end
			m:Destroy()
		end)
		task.delay(0.5, function()
			core:Destroy()
		end)
		arrived()
	end)
end

handlers.WandShot = function(d)
	local shooter = if d.shooterId and d.shooterId ~= 0 then Players:GetPlayerByUserId(d.shooterId) else nil
	local tool = shooter and shooter.Character and shooter.Character:FindFirstChild("BubbleWand")
	local from: Vector3 = wandTip(tool) or d.from
	if tool and tool:IsA("Tool") then
		if shooter ~= me then
			flickWand(tool) -- the shooter already flicked when they tapped
		end
		flashStar(tool)
	end
	-- muzzle: a ring and a star flash at the tip, a puff of stars
	popCard(from, WAND_FX.ring, WAND_PINK, 0.6, 5, 0.3)
	popCard(from, WAND_FX.star, Color3.new(1, 1, 1), 3, 0.4, 0.25, 140)
	starBurst(from, 10, 12)
	Sound.play("MembraneBoing", { at = from, step = 7, volume = 0.6 })
	Sound.play("MutateSparkle", { at = from, step = 4, volume = 0.5 })
	flyHelix(from, d.to, function()
		popCard(d.to, WAND_FX.ring, WAND_PINK, 1, 10, 0.4)
		popCard(d.to, WAND_FX.ring, WAND_GOLD, 0.5, 6, 0.3)
		popCard(d.to, WAND_FX.star, Color3.new(1, 1, 1), 4, 0.5, 0.3, -160)
		starBurst(d.to, 22, 18)
		Sound.play("MutateSparkle", { at = d.to, step = 9, volume = 0.6 })
		if d.hitId ~= 0 then
			local victim = Players:GetPlayerByUserId(d.hitId)
			if victim and victim.Character then
				bubbleAround(victim.Character, d.freeze or 2)
				Sound.play("SlimeSquelch", { at = d.to, step = 3 })
				if victim == me then
					FeelController.shake(0.4, 0.3)
					UI.edgeGlow(BUBBLE_BLUE, 1.5)
				end
			end
		else
			Sound.play("Poof", { at = d.to, step = 8, volume = 0.5 })
		end
	end)
end

-- Rainbow Peps shimmer: hue scrolls along the chain (head bead keeps its rarity color).
local function rainbowLoop()
	local peps: Instance? = nil
	while true do
		task.wait(0.08)
		peps = peps or Workspace:FindFirstChild("Peps")
		if not peps or State.settings.reduceMotion then
			continue
		end
		local t = os.clock() * 0.35
		for _, m in peps:GetChildren() do
			if m:GetAttribute("Mutation") == "rainbow" and not m:GetAttribute("Golden") then
				local n = m:GetAttribute("Chain") or 2
				for i = 2, n do
					local b = m:FindFirstChild("B" .. i)
					if b and b:IsA("BasePart") then
						b.Color = Color3.fromHSV((t + (i - 2) / math.max(1, n - 1)) % 1, 0.6, 1)
					end
				end
			end
		end
	end
end

function FeelController.init(sound: any, visual: any, ui: any, toys: any)
	Sound, Visual, UI, Toys = sound, visual, ui, toys
	fxFolder = Instance.new("Folder")
	fxFolder.Name = "ClientFx"
	fxFolder.Parent = Workspace
	Weather.onThunder = function(_pos: Vector3)
		Sound.play("Thunder", { jitter = 1 })
	end
	Weather.audio = { play = Sound.play, ambience = Sound.ambience, duck = Sound.duck }
end

function FeelController.start()
	local cam = Workspace.CurrentCamera
	if cam then
		baseFov = cam.FieldOfView
	end
	task.spawn(rainbowLoop)
	Weather.resume() -- joined in the middle of weather or a Golden Rush
	-- Bubble Wand: tapping/clicking while holding it sends where you aimed; the server decides.
	local lastShot = -math.huge
	local function hookTool(tool: Instance)
		if not tool:IsA("Tool") or tool.Name ~= "BubbleWand" or tool:GetAttribute("Hooked") then
			return
		end
		tool:SetAttribute("Hooked", true)
		tool.Activated:Connect(function()
			if os.clock() - lastShot < Config.Wand.cooldown then
				UI.toast(`🔵 Wand recharging… {math.ceil(Config.Wand.cooldown - (os.clock() - lastShot))}s`, "info")
				return
			end
			lastShot = os.clock()
			Remotes.get("WandFire"):FireServer(me:GetMouse().Hit.Position)
			flickWand(tool :: Tool) -- right away, so the tap feels instant
		end)
	end
	local function hookCharacter(char: Model)
		for _, c in char:GetChildren() do
			hookTool(c)
		end
		char.ChildAdded:Connect(hookTool)
	end
	if me.Character then
		hookCharacter(me.Character)
	end
	me.CharacterAdded:Connect(hookCharacter)
	-- joined mid-weather: show it right away
	local w = Workspace:GetAttribute("Weather")
	if type(w) == "string" then
		startWeather(w)
	end
	Remotes.get("Fx").OnClientEvent:Connect(function(kind: string, payload: any)
		local h = handlers[kind]
		if h then
			local ok, err = pcall(h, payload or {})
			if not ok then
				warn("[Fx]", kind, err)
			end
		end
	end)
end

return FeelController
