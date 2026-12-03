--!strict
-- PepVisualController: everything that makes Peps feel alive, all client-side.
--  * Personality: look at the nearest player, hop on the belt, idle play on pads (bounce, nap,
--    dance to the 105 BPM music, wave), cry + call the owner when stolen, squeak on your jumps.
--  * Feel curves for Grab / Bank / pops (driven by FeelController), poke-to-react.
--  * Local tags (name, rarity, price/income) and local prompt text ("Buy", "Pick up", "Steal!").
-- Animation only touches Motor6D.Transform and mesh scale, which never replicate, so the
-- server-owned Root CFrame stays authoritative.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local Format = require(Shared.Util.Format)
local PepMath = require(Shared.Util.PepMath)

local State = require(script.Parent.Parent.State)

export type Feel = { kind: string, t0: number, from: Vector3?, rarity: number? }
export type Anim = {
	model: Model,
	root: BasePart,
	motors: { Motor6D },
	base: { CFrame },
	meshes: { SpecialMesh },
	meshBase: { Vector3 }, -- each mesh's resting Scale (1,1,1 for Sphere, bead-fit for the FileMesh bead)
	beads: { BasePart },
	lastScale: Vector3,
	phase: number,
	mode: string,
	modeUntil: number,
	yaw: number,
	feel: Feel?,
	frozenUntil: number,
	danceUntil: number,
	excitedUntil: number,
	foldT0: number?,
	foldCenter: Vector3?, -- the chamber's centre (world); beads wind into a helix around it
	foldStrand: number, -- 1 or 2: which strand of the double helix this Pep becomes
	foldAngle: number, -- accumulated helix spin (integrated so speeding up never jumps)
	prop: Motor6D?, -- propeller-cap blades (PepBuilder's "PropMotor"), spun every frame
	fx: { { motor: Motor6D, anim: string, speed: number, retract: number, phase: number } }, -- fold pieces on FxMotors
	eyes: { BasePart }, -- face parts for blinking (eye whites flash to the head colour, pupils hide)
	pupils: { BasePart },
	nextBlink: number,
	blinkUntil: number,
	eyesClosed: boolean,
	tag: BillboardGui?,
	tagTop: TextLabel?,
	tagBottom: TextLabel?,
	lastVy: number,
	lastYawCarrier: number?,
	napTag: boolean,
}

local PepVisualController = {}
local anims: { [Model]: Anim } = {}
local byId: { [string]: Anim } = {}
local onPoke: ((Model) -> ())? = nil
local Sound: any = nil
local me = Players.LocalPlayer
local camera = Workspace.CurrentCamera

local function clamp01(x: number): number
	return math.clamp(x, 0, 1)
end
local function easeOutBack(t: number): number
	local c1, c3 = 1.70158, 2.70158
	return 1 + c3 * (t - 1) ^ 3 + c1 * (t - 1) ^ 2
end
local function spring(t: number, amp: number, freq: number, decay: number): number
	return amp * math.exp(-decay * t) * math.cos(freq * t)
end

function PepVisualController.get(id: string): Anim?
	return byId[id]
end

function PepVisualController.setPokeHandler(fn: (Model) -> ())
	onPoke = fn
end

function PepVisualController.feel(id: string, kind: string, from: Vector3?, rarity: number?)
	local a = byId[id]
	if a then
		a.feel = { kind = kind, t0 = os.clock(), from = from, rarity = rarity }
	end
end

function PepVisualController.freeze(id: string, ms: number)
	local a = byId[id]
	if a then
		a.frozenUntil = os.clock() + ms / 1000
	end
end

function PepVisualController.dance(id: string, seconds: number)
	local a = byId[id]
	if a then
		a.danceUntil = os.clock() + seconds
	end
end

function PepVisualController.excite(id: string, seconds: number)
	local a = byId[id]
	if a then
		a.excitedUntil = os.clock() + seconds
	end
end

function PepVisualController.startFold(id: string, center: Vector3?, strand: number?)
	local a = byId[id]
	if a then
		a.foldT0 = os.clock()
		a.foldCenter = center
		a.foldStrand = strand or 1
		a.foldAngle = 0
	end
end

-- ---------- tags & prompts ----------

local function plotLocked(plotIndex: number): boolean
	local plot = State.plotModel(plotIndex)
	local t = plot and plot:GetAttribute("LockedUntil")
	return type(t) == "number" and t > Workspace:GetServerTimeNow()
end

local function refreshPrompt(a: Anim)
	local prompt = a.root:FindFirstChild("GrabPrompt") :: ProximityPrompt?
	if not prompt then
		return
	end
	local m = a.model
	local st = m:GetAttribute("State")
	local owner = m:GetAttribute("OwnerId")
	if st == "Belt" then
		local price = m:GetAttribute("Price") or 0
		local free = price == 0 or (Config.FirstPepFree and State.data.firstGrabDone == false)
		prompt.ActionText = if free then "Grab FREE!" else `Buy 💰{Format.abbrev(price)}`
		prompt.HoldDuration = 0
		prompt.Enabled = true
	elseif st == "Pad" then
		if owner == me.UserId then
			prompt.ActionText = "Pick up"
			prompt.HoldDuration = 0
			prompt.Enabled = true
		else
			prompt.ActionText = "Steal!"
			prompt.HoldDuration = 0.4
			prompt.Enabled = not plotLocked(m:GetAttribute("PlotIndex") or 0)
		end
	else
		prompt.Enabled = false
	end
	prompt.ObjectText = m:GetAttribute("DisplayName") or "Pep"
end

local function refreshTag(a: Anim)
	local top, bottom = a.tagTop, a.tagBottom
	if not top or not bottom then
		return
	end
	local m = a.model
	local r = Config.Rarities[m:GetAttribute("Rarity") or 1]
	local st = m:GetAttribute("State")
	local noRewards = State.noRewards()
	local name = m:GetAttribute("DisplayName") or "Pep"
	local mut = PepMath.mutation(m:GetAttribute("Mutation"))
	local icon = if mut then mut.icon .. " " else ""
	local lvl = m:GetAttribute("Level") or 1
	local lvlText = if lvl > 1 then ` · Lv{lvl}` else ""
	top.Text = if noRewards then icon .. name .. lvlText else `{icon}{name} · {r.name}{lvlText}`
	-- Secret's rarity color is inky; its label is white so it stays readable
	top.TextColor3 = if m:GetAttribute("Golden") then Config.GoldColor elseif r.name == "Secret" then Color3.new(1, 1, 1) else r.color
	local calling = m:GetAttribute("CallingFor")
	if st == "Carried" and type(calling) == "string" and calling ~= "" then
		bottom.Text = `HELP {string.upper(calling)}!! 😭`
		bottom.TextColor3 = Color3.fromRGB(255, 90, 90)
		bottom.Visible = true
	elseif noRewards then
		bottom.Visible = a.napTag
		bottom.Text = "💤"
	elseif st == "Belt" then
		local price = m:GetAttribute("Price") or 0
		local free = price == 0 or (Config.FirstPepFree and State.data.firstGrabDone == false)
		bottom.Text = if free then "🎁 FREE" else `💰{Format.abbrev(price)}`
		bottom.TextColor3 = Color3.fromRGB(255, 230, 120)
		bottom.Visible = true
	elseif st == "Pad" then
		bottom.Text = (if a.napTag then "💤 " else "") .. `💰{Format.rate(m:GetAttribute("Income") or 0)}/s`
		bottom.TextColor3 = Color3.fromRGB(255, 230, 120)
		bottom.Visible = true
	else
		bottom.Visible = false
	end
	if a.tag then
		a.tag.Enabled = st ~= "Chamber" or m:GetAttribute("Folding") ~= true
	end
end

local function makeTag(a: Anim)
	local gui = Instance.new("BillboardGui")
	gui.Name = "PepTag"
	gui.Adornee = a.root
	gui.Size = UDim2.fromOffset(170, 46)
	gui.StudsOffset = Vector3.new(0, (a.model:GetAttribute("Height") or 2) + 1.4, 0)
	gui.MaxDistance = 45
	gui.LightInfluence = 0
	gui.ResetOnSpawn = false
	local top = Instance.new("TextLabel")
	top.Size = UDim2.fromScale(1, 0.5)
	top.BackgroundTransparency = 1
	top.TextScaled = true
	top.Font = Enum.Font.FredokaOne
	top.TextStrokeTransparency = 0.2
	top.Parent = gui
	local bottom = top:Clone()
	bottom.Position = UDim2.fromScale(0, 0.5)
	bottom.Parent = gui
	gui.Parent = me:WaitForChild("PlayerGui")
	a.tag, a.tagTop, a.tagBottom = gui, top, bottom
end

-- ---------- registration ----------

local function register(model: Model)
	if anims[model] then
		return
	end
	local root = model:WaitForChild("Root", 10) :: BasePart?
	if not root or not model.Parent then
		return
	end
	local chain = model:GetAttribute("Chain") or 1
	local t0 = os.clock()
	while #root:GetChildren() < chain and os.clock() - t0 < 5 do
		task.wait()
	end
	local a: Anim = {
		model = model,
		root = root,
		motors = {},
		base = {},
		meshes = {},
		meshBase = {},
		beads = {},
		lastScale = Vector3.one,
		phase = math.random() * math.pi * 2,
		mode = "bounce",
		modeUntil = 0,
		yaw = 0,
		feel = nil,
		frozenUntil = 0,
		danceUntil = 0,
		excitedUntil = 0,
		foldT0 = nil,
		foldCenter = nil,
		foldStrand = 1,
		foldAngle = 0,
		prop = nil,
		fx = {},
		eyes = {},
		pupils = {},
		nextBlink = os.clock() + math.random() * 4,
		blinkUntil = 0,
		eyesClosed = false,
		tag = nil,
		tagTop = nil,
		tagBottom = nil,
		lastVy = 0,
		lastYawCarrier = nil,
		napTag = false,
	}
	for i = 1, chain do
		local m = root:FindFirstChild("M" .. i) :: Motor6D?
		local bead = model:FindFirstChild("B" .. i) :: BasePart?
		if m and bead then
			table.insert(a.motors, m)
			table.insert(a.base, m.C0)
			table.insert(a.beads, bead)
			local mesh = bead:FindFirstChildOfClass("SpecialMesh") :: SpecialMesh
			table.insert(a.meshes, mesh)
			table.insert(a.meshBase, if mesh then mesh.Scale else Vector3.one)
		end
	end
	local head = model:FindFirstChild("B1")
	a.prop = head and head:FindFirstChild("PropMotor") :: Motor6D?
	for _, d in model:GetDescendants() do
		if d:IsA("Motor6D") and d.Name == "FxMotor" then
			local anim = d:GetAttribute("Anim")
			local speed = d:GetAttribute("Speed")
			local retract = d:GetAttribute("Retract")
			table.insert(a.fx, {
				motor = d,
				anim = if type(anim) == "string" then anim else "spinY",
				speed = if type(speed) == "number" then speed else 0.5,
				retract = if type(retract) == "number" then retract else 0,
				phase = math.random() * 10,
			})
		end
	end
	for _, c in model:GetChildren() do
		if c:IsA("BasePart") then
			if c.Name == "Eye" then
				table.insert(a.eyes, c)
			elseif c.Name == "Pupil" then
				table.insert(a.pupils, c)
			end
		end
	end
	anims[model] = a
	byId[model.Name] = a
	makeTag(a)
	refreshTag(a)
	refreshPrompt(a)
	model.AttributeChanged:Connect(function()
		task.defer(function()
			refreshTag(a)
			refreshPrompt(a)
		end)
	end)
	model.AncestryChanged:Connect(function(_, parent)
		if not parent then
			anims[model] = nil
			if byId[model.Name] == a then
				byId[model.Name] = nil
			end
			if a.tag then
				a.tag:Destroy()
			end
		end
	end)
end

-- ---------- per-frame animation ----------

local function nearestPlayerPos(from: Vector3, maxDist: number, exclude: number?): Vector3?
	local best, bestD = nil, maxDist
	for _, p in Players:GetPlayers() do
		if p.UserId ~= exclude then
			local char = p.Character
			local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			if hrp then
				local d = (hrp.Position - from).Magnitude
				if d < bestD then
					best, bestD = hrp.Position, d
				end
			end
		end
	end
	return best
end

local MODES = { "bounce", "look", "nap", "dance", "wave", "stretch", "twirl", "ripple", "hop", "signature", "signature" }

-- Each fold shape's own idle (picked as "signature"): returns L and fills extras/scale in place.
-- base = the bead's resting position in the Pep's frame, used to tell legs/wings/claws apart.
local function signatureIdle(shape: string, t: number, n: number, base: { CFrame }, extras: { [number]: CFrame }): (CFrame, Vector3)
	local L, scale = CFrame.identity, Vector3.one
	if shape == "chain" or shape == "crownsnake" then
		-- slither / coil sway: an S-wave travels down the body
		for i = 1, n do
			extras[i] = CFrame.new(0, 0, math.sin(t * 4 - i * 0.8) * 0.4)
		end
		if shape == "crownsnake" then
			L = CFrame.Angles(0, math.sin(t * 1.2) * 0.35, 0)
		end
	elseif shape == "dragon" then
		-- wing beads (the last two) flap; the body undulates
		for i = 1, n do
			extras[i] = CFrame.new(0, math.sin(t * 3 - i * 0.6) * 0.25, 0)
		end
		if n >= 6 then
			local flap = math.sin(t * 7)
			extras[n - 1] = CFrame.new(0, flap * 0.7, -flap * 0.2)
			extras[n] = CFrame.new(0, flap * 0.7, flap * 0.2)
		end
		L = CFrame.new(0, math.abs(math.sin(t * 3.5)) * 0.3, 0)
	elseif shape == "butterfly" then
		-- wings fold forward and back
		local flap = math.sin(t * 6)
		for i = 1, n do
			local x = base[i].Position.X
			if math.abs(x) > 0.5 then
				extras[i] = CFrame.new(-x * 0.25 * (flap + 1) / 2, 0, math.abs(x) * 0.35 * flap)
			end
		end
		L = CFrame.new(0, 0.3 + math.sin(t * 2) * 0.3, 0)
	elseif shape == "jellyfish" then
		-- the ring pulses out and in, and the whole jelly bobs up on each pulse
		local pulse = (math.sin(t * 3) + 1) / 2
		for i = 2, n do
			local p = base[i].Position
			local radial = Vector3.new(p.X, 0, p.Z)
			if radial.Magnitude > 0.1 then
				extras[i] = CFrame.new(radial.Unit * pulse * 0.45 + Vector3.new(0, math.sin(t * 3 + i) * 0.15, 0))
			end
		end
		L = CFrame.new(0, pulse * 0.7, 0)
	elseif shape == "octopus" then
		-- legs wave one after another
		for i = 2, n do
			extras[i] = CFrame.new(0, math.max(0, math.sin(t * 4 - i * 0.9)) * 0.6, 0)
		end
		L = CFrame.new(0, math.sin(t * 2) * 0.15, 0)
	elseif shape == "crab" then
		-- side-steps and snaps the claws (the last two beads)
		L = CFrame.new(math.sin(t * 2.2) * 0.8, math.abs(math.sin(t * 4.4)) * 0.15, 0)
		if n >= 4 then
			local snap = math.max(0, math.sin(t * 8))
			extras[n - 1] = CFrame.new(0, snap * 0.4, 0)
			extras[n] = CFrame.new(0, math.max(0, math.sin(t * 8 + math.pi)) * 0.4, 0)
		end
	elseif shape == "robot" then
		-- marches: left and right columns lift in turn, with a stiff little tick
		for i = 2, n do
			local left = base[i].Position.X < 0
			local lift = math.max(0, math.sin(t * 5 + (if left then 0 else math.pi)))
			extras[i] = CFrame.new(0, lift * 0.3, 0)
		end
		L = CFrame.Angles(0, math.floor(math.sin(t * 1.3) * 3) * 0.12, 0)
	elseif shape == "rocket" then
		-- hovers with an engine rumble
		L = CFrame.new(math.sin(t * 41) * 0.05, 0.8 + math.sin(t * 2) * 0.3, math.cos(t * 37) * 0.05)
	elseif shape == "ufo" then
		L = CFrame.new(0, 0.6 + math.sin(t * 1.8) * 0.35, 0) * CFrame.Angles(0, (t * 2) % (math.pi * 2), math.sin(t * 1.8) * 0.08)
	elseif shape == "star" then
		L = CFrame.new(0, 0.3, 0) * CFrame.Angles(0, 0, math.sin(t * 2.4) * 0.5)
		scale = Vector3.one * (1 + 0.08 * math.sin(t * 7))
	elseif shape == "cloud" then
		-- floats and puffs out
		local puff = (math.sin(t * 1.6) + 1) / 2
		for i = 2, n do
			local p = base[i].Position
			extras[i] = CFrame.new(Vector3.new(p.X, 0, p.Z) * puff * 0.12)
		end
		L = CFrame.new(0, 0.5 + math.sin(t * 1.6) * 0.4, 0)
	elseif shape == "snail" then
		-- a slow slide forward and back; the shell bobs a beat behind
		L = CFrame.new(0, 0, math.sin(t * 0.8) * 0.6)
		for i = 3, n do
			extras[i] = CFrame.new(0, math.sin(t * 1.6 - 0.8) * 0.15, 0)
		end
	else
		L = CFrame.new(0, math.abs(math.sin(t * 3)) * 0.35, 0)
	end
	return L, scale
end

local function step(a: Anim, now: number, dt: number)
	local m = a.model
	local st = m:GetAttribute("State")
	local t = now + a.phase
	local L = CFrame.identity
	local scale = Vector3.one
	local extras: { [number]: CFrame } = {}
	local n = #a.motors
	local lookTarget: Vector3? = nil
	local carrierId = m:GetAttribute("CarrierId") or 0

	if st == "Belt" then
		L = CFrame.new(0, math.abs(math.sin(t * 5)) * 0.5, 0)
		lookTarget = nearestPlayerPos(a.root.Position, 30, nil)
		if math.sin(t * 0.7) > 0.85 and n > 1 then
			extras[n] = CFrame.new(0, 0.7 + math.sin(t * 14) * 0.25, 0) -- wave
		end
	elseif st == "Pad" then
		if now > a.modeUntil then
			a.mode = MODES[math.random(1, #MODES)]
			a.modeUntil = now + 3 + math.random() * 4
		end
		local mode = a.mode
		if now < a.danceUntil then
			mode = "partydance"
		elseif now < a.excitedUntil then
			mode = "excited"
		end
		a.napTag = mode == "nap"
		if mode == "bounce" then
			L = CFrame.new(0, math.abs(math.sin(t * 3)) * 0.35, 0)
			scale = Vector3.new(1, 1 + 0.06 * math.sin(t * 6), 1)
		elseif mode == "nap" then
			L = CFrame.Angles(0, 0, 0.25)
			scale = Vector3.new(1 + 0.03 * math.sin(t * 1.5), 1 - 0.05 * math.sin(t * 1.5), 1)
		elseif mode == "dance" or mode == "partydance" then
			local big = if mode == "partydance" then 2 else 1
			local beat = now * 105 / 60 * math.pi -- in time with the 105 BPM lobby theme
			L = CFrame.new(math.sin(beat) * 0.4 * big, math.abs(math.sin(beat)) * 0.5 * big, 0)
				* CFrame.Angles(0, if big > 1 then beat * 0.5 else 0, math.sin(beat) * 0.2)
			for i = 1, n do
				extras[i] = CFrame.new(0, math.sin(beat + i * 0.7) * 0.3 * big, 0)
			end
		elseif mode == "wave" and n > 1 then
			extras[n] = CFrame.new(0, 0.8 + math.sin(t * 12) * 0.3, 0)
		elseif mode == "excited" then
			L = CFrame.new(0, math.abs(math.sin(t * 9)) * 1.4, 0)
		elseif mode == "stretch" then
			-- a big yoga stretch: tall and thin, then a squashy release
			local s = math.sin(t * 2.2)
			scale = Vector3.new(1 - 0.1 * s, 1 + 0.2 * s, 1 - 0.1 * s)
			L = CFrame.new(0, math.max(0, s) * 0.3, 0)
		elseif mode == "twirl" then
			L = CFrame.new(0, math.abs(math.sin(t * 6)) * 0.3, 0) * CFrame.Angles(0, (t * 3.5) % (math.pi * 2), 0)
		elseif mode == "ripple" then
			for i = 1, n do
				extras[i] = CFrame.new(0, math.sin(t * 6 - i * 0.9) * 0.35, 0)
			end
		elseif mode == "hop" then
			-- hop-hop ... pause, squashing on each landing
			local c = (t * 1.4) % 1
			local h = if c < 0.22 then math.sin(c / 0.22 * math.pi) * 1.0 elseif c < 0.44 then math.sin((c - 0.22) / 0.22 * math.pi) * 0.6 else 0
			L = CFrame.new(0, h, 0)
			local land = if c < 0.44 and h < 0.12 then 1 else 0
			scale = Vector3.new(1 + 0.12 * land, 1 - 0.16 * land, 1 + 0.12 * land)
		elseif mode == "signature" then
			local shape = m:GetAttribute("Shape")
			L, scale = signatureIdle(if type(shape) == "string" then shape else "chain", t, n, a.base, extras)
		end
		if mode ~= "nap" and mode ~= "twirl" and not (mode == "signature" and (m:GetAttribute("Shape") == "ufo")) then
			lookTarget = nearestPlayerPos(a.root.Position, 25, nil)
		end
	elseif st == "Carried" then
		local carrier = Players:GetPlayerByUserId(carrierId)
		local char = carrier and carrier.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if hrp then
			local v = hrp.AssemblyLinearVelocity
			local speed = Vector2.new(v.X, v.Z).Magnitude
			local k = math.min(1, speed / 12)
			local yawRate = hrp.AssemblyAngularVelocity.Y
			local roll = math.clamp(-yawRate * 0.08, -0.45, 0.45) -- clings when you turn fast
			L = CFrame.new(0, math.abs(math.sin(now * 11)) * 0.35 * k, 0) * CFrame.Angles(-0.25 * k, 0, roll)
			if v.Y > 18 and a.lastVy <= 18 and Sound then
				Sound.play("PepSqueak", { at = a.root, step = 3 })
			end
			a.lastVy = v.Y
		end
		local calling = m:GetAttribute("CallingFor")
		if type(calling) == "string" and calling ~= "" then
			L = L * CFrame.new(math.sin(now * 32) * 0.06, 0, 0) -- crying wiggle
			extras[1] = CFrame.Angles(0, 0, math.sin(now * 8) * 0.3)
		end
	elseif st == "Chamber" then
		if m:GetAttribute("Folding") and a.foldT0 then
			-- The fold, protein-style: gather (hop into the dome) -> unspool (beads leave the body and
			-- wind into one strand of a double helix around the chamber, tumbling) -> compress (the
			-- helix spins faster and tightens into a ball) -> implode (shrinks to a point for the flash).
			local e = now - a.foldT0
			local p = clamp01(e / Config.Fold.showSeconds)
			local function smooth(x: number): number
				x = clamp01(x)
				return x * x * (3 - 2 * x)
			end
			local gather = smooth(p / 0.15)
			local unspool = smooth((p - 0.1) / 0.28)
			local compress = smooth((p - 0.6) / 0.26)
			local implode = clamp01((p - 0.86) / 0.14)
			a.foldAngle += dt * (2.2 + 13 * compress * compress)
			L = CFrame.new(0, gather * 1.4, 0) * CFrame.Angles(0, 0, math.sin(now * 24) * 0.12 * gather * (1 - unspool))
			scale = Vector3.one * math.max(0.05, 1 - 0.95 * implode * implode)
			local center = a.foldCenter or a.root.Position
			local radius = 2.6 * (1 - compress) + 0.5
			local height = 5.5 * (1 - compress) + 0.9
			local base = -1.2 + gather * 0.8 + compress * 1.6 -- relative to the dome centre: helix fills the dome
			for i = 1, n do
				local u = if n > 1 then (i - 1) / (n - 1) else 0.5
				local ang = a.foldAngle + u * math.pi * 3 + (if a.foldStrand == 2 then math.pi else 0)
				local helix = center
					+ Vector3.new(math.cos(ang) * radius, base + u * height + math.sin(e * 3 + u * 4) * 0.25 * (1 - compress), math.sin(ang) * radius)
				local home = L * CFrame.new(a.base[i].Position * scale)
				local goal = home.Position:Lerp(a.root.CFrame:PointToObjectSpace(helix), unspool)
				local tumble = CFrame.Angles(e * (3 + i * 0.4) * unspool, e * 2.1 * unspool, 0)
				extras[i] = CFrame.new(home:PointToObjectSpace(goal)) * tumble
			end
		else
			L = CFrame.new(0, math.abs(math.sin(t * 4)) * 0.3, 0)
		end
	end

	-- look-at (rotate whole Pep about its base)
	if lookTarget then
		local lp = a.root.CFrame:PointToObjectSpace(lookTarget)
		local desired = math.clamp(math.atan2(-lp.X, -lp.Z), -1.1, 1.1)
		a.yaw += (desired - a.yaw) * math.min(1, dt * 6)
	else
		a.yaw += (0 - a.yaw) * math.min(1, dt * 3)
	end
	L = L * CFrame.Angles(0, a.yaw, 0)

	-- feel overlays
	local feel = a.feel
	if feel then
		local e = now - feel.t0
		local function arc(fromWorld: Vector3, alpha: number, height: number): CFrame
			local delta = (fromWorld - a.root.Position) * (1 - alpha) + Vector3.new(0, height * math.sin(math.pi * alpha), 0)
			return CFrame.new(a.root.CFrame:VectorToObjectSpace(delta))
		end
		if feel.kind == "grab" and feel.from then
			if e < 0.08 then -- anticipation: squash, pinned where it was
				L = arc(feel.from, 0, 0) * L
				scale = Vector3.new(1.12, 0.8, 1.12)
			elseif e < 0.26 then -- action: hop to the head on an ease-out-back arc, stretched
				local alpha = easeOutBack(clamp01((e - 0.08) / 0.18))
				L = arc(feel.from, math.min(alpha, 1), 3) * L
				scale = Vector3.new(0.9, 1.2, 0.9)
			elseif e < 0.7 then -- follow-through: land squash + two spring wobbles
				local s = spring(e - 0.26, 0.15, 28, 7)
				scale = Vector3.new(1 + s, 1 - s, 1 + s)
			else
				a.feel = nil
			end
		elseif feel.kind == "bank" and feel.from then
			if e < 0.25 then
				local alpha = clamp01(e / 0.25)
				L = arc(feel.from, alpha * alpha * (3 - 2 * alpha), 4) * L
				scale = Vector3.new(0.92, 1.15, 0.92)
			elseif e < 0.8 then
				local s = spring(e - 0.25, 0.3, 24, 6) -- big squash on landing
				scale = Vector3.new(1 + s, 1 - s, 1 + s)
			else
				a.feel = nil
			end
		elseif feel.kind == "pop" then
			if e < 0.45 then
				local k = easeOutBack(clamp01(e / 0.45))
				scale = Vector3.one * math.max(0.01, k)
			else
				a.feel = nil
			end
		elseif feel.kind == "poke" then
			if e < 0.35 then
				local p = e / 0.35
				L = CFrame.new(0, math.sin(math.pi * p) * 1.2, 0) * L
				scale = Vector3.new(0.92, 1.12, 0.92)
			elseif e < 0.65 then
				local s = spring(e - 0.35, 0.18, 26, 8)
				scale = Vector3.new(1 + s, 1 - s, 1 + s)
			else
				a.feel = nil
			end
		else
			a.feel = nil
		end
	end

	-- apply
	for i, motor in a.motors do
		local base = a.base[i]
		local pos = base.Position * scale
		local target = L * CFrame.new(pos)
		local ex = extras[i]
		if ex then
			target = target * ex
		end
		motor.Transform = base:Inverse() * target
	end
	if a.prop then
		a.prop.Transform = CFrame.Angles(0, (now * 16) % (math.pi * 2), 0)
	end
	-- fold pieces: star plates and cloud rings turn; the crown-snake's tongue flicks out and back
	for _, f in a.fx do
		if f.anim == "spinZ" then
			f.motor.Transform = CFrame.Angles(0, 0, (now * f.speed + f.phase) % (math.pi * 2))
		elseif f.anim == "spinY" then
			f.motor.Transform = CFrame.Angles(0, (now * f.speed + f.phase) % (math.pi * 2), 0)
		elseif f.anim == "flick" then
			local cycle = (now * f.speed + f.phase) % 1 -- one flick per 1/speed seconds
			local out = if cycle < 0.18 then math.sin(cycle / 0.18 * math.pi) else 0
			local wiggle = if cycle < 0.18 then math.sin(now * 60) * 0.12 else 0
			f.motor.Transform = CFrame.new(0, 0, f.retract * (1 - out)) * CFrame.Angles(0, wiggle, 0)
		end
	end
	-- blinking: every few seconds, and eyes stay shut while napping
	if #a.eyes > 0 then
		if now >= a.nextBlink then
			a.blinkUntil = now + 0.12
			a.nextBlink = now + 2.5 + math.random() * 4
		end
		local closed = a.napTag or now < a.blinkUntil
		if closed ~= a.eyesClosed then
			a.eyesClosed = closed
			local lid = if a.beads[1] then a.beads[1].Color else Color3.new(1, 1, 1)
			for _, e in a.eyes do
				e.Color = if closed then lid else Color3.new(1, 1, 1)
			end
			for _, p in a.pupils do
				p.LocalTransparencyModifier = if closed then 1 else 0
			end
		end
	end
	if (scale - a.lastScale).Magnitude > 0.001 then
		for i, mesh in a.meshes do
			if mesh then
				mesh.Scale = scale * (a.meshBase[i] or Vector3.one)
			end
		end
		a.lastScale = scale
	end
end

function PepVisualController.init(soundController: any)
	Sound = soundController
end

function PepVisualController.start()
	local folder = Workspace:WaitForChild("Peps")
	for _, m in folder:GetChildren() do
		if m:IsA("Model") then
			task.spawn(register, m)
		end
	end
	folder.ChildAdded:Connect(function(m)
		if m:IsA("Model") then
			task.spawn(register, m)
		end
	end)

	RunService.RenderStepped:Connect(function(dt)
		local now = os.clock()
		local camPos = camera.CFrame.Position
		for _, a in anims do
			if not a.root.Parent or now < a.frozenUntil then
				continue -- hitstop freezes the Pep only, never the player
			end
			if (a.root.Position - camPos).Magnitude > 170 then
				continue
			end
			step(a, now, dt)
		end
	end)

	-- refresh tags/prompts a few times a second (lock timers, first-grab "FREE")
	task.spawn(function()
		while true do
			task.wait(0.5)
			for _, a in anims do
				refreshTag(a)
				refreshPrompt(a)
			end
		end
	end)
	State.changed:Connect(function()
		for _, a in anims do
			refreshPrompt(a)
		end
	end)

	-- poke: tap/click a Pep and it reacts
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		local ray = camera:ScreenPointToRay(input.Position.X, input.Position.Y)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { folder }
		local hit = Workspace:Raycast(ray.Origin, ray.Direction * 80, params)
		if not hit then
			return
		end
		local model = hit.Instance:FindFirstAncestorOfClass("Model")
		if not model or model.Parent ~= folder then
			return
		end
		local a = anims[model]
		if not a then
			return
		end
		a.feel = { kind = "poke", t0 = os.clock() }
		if Sound then
			Sound.play("PepSqueak", { at = a.root, step = math.random(-2, 4) })
		end
		if onPoke then
			onPoke(model)
		end
	end)
end

return PepVisualController
