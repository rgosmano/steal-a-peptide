--!strict
-- AnimController: more motion for more actions (game-feel-polish: every action gets a visible
-- reaction on the same frame as its sound). All local tweens on anchored world parts — purely
-- visual, the server never sees them.
--   World:  Ribosome breathes + antenna glows · burp lever yanks · collect plate presses ·
--           banked pad sends out a ring · Folding Chamber dome throbs during a fold ·
--           Candy Tower bell swings · turrets recoil when they fire · a new 2nd floor rises
--           into place · a newly bought turret pops in.
--   You:    your character cheers (heist, tower prize, index milestone, tug win, gift Pep),
--           points (Bubble Wand) and dances (Pep of the Day), using the emotes every Roblox
--           character already has in its Animate script — no uploads needed.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Util.Remotes)

local State = require(script.Parent.Parent.State)

local AnimController = {}
local me = Players.LocalPlayer
local handlers: { [string]: (any) -> () } = {}

local function tween(inst: Instance, t: number, props: { [string]: any }, style: Enum.EasingStyle?, dir: Enum.EasingDirection?, reverses: boolean?): Tween
	local tw = TweenService:Create(inst, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out, 0, reverses == true), props)
	tw:Play()
	return tw
end

local function world(): Instance?
	return Workspace:FindFirstChild("World")
end

local function plotModel(index: number?): Model?
	local w = world()
	local labs = w and w:FindFirstChild("Labs")
	return labs and index and labs:FindFirstChild("Lab" .. index) :: Model?
end

-- ---------- character emotes ----------

local EMOTES = { cheer = 1.6, point = 1.2, dance = 3, wave = 1.6, laugh = 1.6 }

function AnimController.emote(name: string)
	if State.settings.reduceMotion then
		return
	end
	local char = me.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local animate = char and char:FindFirstChild("Animate")
	local folder = animate and animate:FindFirstChild(name)
	local anim = folder and folder:FindFirstChildOfClass("Animation")
	local animator = hum and hum:FindFirstChildOfClass("Animator")
	if not anim or not animator then
		return
	end
	local ok, track = pcall(function()
		return (animator :: Animator):LoadAnimation(anim :: Animation)
	end)
	if ok and track then
		track.Priority = Enum.AnimationPriority.Action
		track:Play(0.1)
		task.delay(EMOTES[name] or 1.5, function()
			track:Stop(0.25)
		end)
	end
end

-- ---------- world reactions ----------

handlers.Burp = function(_d)
	local w = world()
	local handle = w and w:FindFirstChild("LeverHandle") :: BasePart?
	local knob = w and w:FindFirstChild("LeverKnob") :: BasePart?
	if not handle or not knob then
		return
	end
	local base = handle.CFrame
	local pivot = base * CFrame.new(0, -2, 0)
	local yank = pivot * CFrame.Angles(0, 0, math.rad(55)) * CFrame.new(0, 2, 0)
	local knobOff = base:ToObjectSpace(knob.CFrame)
	tween(handle, 0.12, { CFrame = yank }, Enum.EasingStyle.Back)
	tween(knob, 0.12, { CFrame = yank * knobOff }, Enum.EasingStyle.Back)
	task.delay(0.35, function()
		tween(handle, 0.45, { CFrame = base }, Enum.EasingStyle.Elastic)
		tween(knob, 0.45, { CFrame = base * knobOff }, Enum.EasingStyle.Elastic)
	end)
end

handlers.Collect = function(_d)
	local plot = State.myPlot()
	local plate = plot and plot:FindFirstChild("CollectPlate") :: BasePart?
	if not plate then
		return
	end
	local base = plate:GetAttribute("BaseCFrame") :: CFrame?
	if not base then
		base = plate.CFrame
		plate:SetAttribute("BaseCFrame", base)
	end
	plate.CFrame = (base :: CFrame) * CFrame.new(0, -0.3, 0)
	tween(plate, 0.35, { CFrame = base }, Enum.EasingStyle.Back)
	for _, c in (plot :: Instance):GetChildren() do
		if c.Name == "PlateCoin" then
			c:SetAttribute("PopAt", os.clock())
		end
	end
end

handlers.Bank = function(d)
	if typeof(d.to) ~= "Vector3" then
		return
	end
	-- an expanding candy ring on the pad
	local ring = Instance.new("Part")
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.15, 4, 4)
	ring.CFrame = CFrame.new(d.to - Vector3.new(0, 0.9, 0)) * CFrame.Angles(0, 0, math.rad(90))
	ring.Color = if d.stolen then Color3.fromRGB(255, 120, 120) else Color3.fromRGB(255, 220, 120)
	ring.Material = Enum.Material.Neon
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.Parent = Workspace
	tween(ring, 0.5, { Size = Vector3.new(0.15, 11, 11), Transparency = 1 })
	task.delay(0.55, function()
		ring:Destroy()
	end)
	if d.stolen and d.thiefId == me.UserId then
		AnimController.emote("cheer")
	end
end

local domeBusy = false
handlers.FoldStart = function(_d)
	local w = world()
	local dome = w and w:FindFirstChild("ChamberDome") :: BasePart?
	if not dome or domeBusy then
		return
	end
	domeBusy = true
	local size, color = dome.Size, dome.Color
	tween(dome, 0.25, { Size = size * 1.25, Color = Color3.fromRGB(255, 180, 240) }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, true)
	task.spawn(function()
		for _ = 1, 5 do
			task.wait(0.5)
			tween(dome, 0.25, { Size = size * 1.18 }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, true)
		end
		task.wait(0.6)
		dome.Size, dome.Color = size, color
		domeBusy = false
	end)
end

handlers.FoldReveal = function(d)
	if d.names and table.find(d.names, me.DisplayName) then
		AnimController.emote("cheer")
	end
end

handlers.TowerBell = function(d)
	local w = world()
	local tower = w and w:FindFirstChild("CandyTower")
	local bell = tower and tower:FindFirstChild("Bell") :: BasePart?
	if bell then
		local base = bell:GetAttribute("BaseCFrame") :: CFrame?
		if not base then
			base = bell.CFrame
			bell:SetAttribute("BaseCFrame", base)
		end
		task.spawn(function()
			for i, a in { 25, -20, 14, -8, 4, 0 } do
				tween(bell, 0.12 + i * 0.02, { CFrame = (base :: CFrame) * CFrame.Angles(math.rad(a), 0, 0) }, Enum.EasingStyle.Sine)
				task.wait(0.12 + i * 0.02)
			end
		end)
	end
	if d.by == me.UserId and (d.prize or 0) > 0 then
		AnimController.emote("cheer")
	end
end

handlers.WandShot = function(d)
	if d.shooterId == me.UserId then
		AnimController.emote("point")
	end
	if d.turret and d.plotIndex then
		local plot = plotModel(d.plotIndex)
		local folder = plot and plot:FindFirstChild("Turrets")
		local t = folder and folder:FindFirstChild("Turret" .. d.turret)
		local head = t and t:FindFirstChild("Head") :: BasePart?
		if head then
			local s = head.Size
			head.Size = s * 0.8
			tween(head, 0.3, { Size = s }, Enum.EasingStyle.Back)
		end
	end
end

handlers.TurretBuilt = function(d)
	local plot = plotModel(d.plotIndex)
	local folder = plot and plot:FindFirstChild("Turrets")
	local t = folder and folder:FindFirstChild("Turret" .. tostring(d.turret))
	if not t then
		return
	end
	for _, p in t:GetChildren() do
		if p:IsA("BasePart") then
			local s = p.Size
			p.Size = s * 0.1
			tween(p, 0.45, { Size = s }, Enum.EasingStyle.Back)
		end
	end
end

handlers.FloorBuilt = function(d)
	local plot = plotModel(d.plotIndex)
	local f2 = plot and plot:FindFirstChild("Floor" .. tostring(d.floor or 2))
	if not f2 then
		return
	end
	-- each piece drops in from above, staggered, like it's being stacked on
	local i = 0
	for _, p in f2:GetChildren() do
		if p:IsA("BasePart") then
			i += 1
			local target = p.CFrame
			p.CFrame = target * CFrame.new(0, 0, 0) + Vector3.new(0, 18, 0)
			task.delay(math.min(i * 0.03, 1.5), function()
				tween(p, 0.4, { CFrame = target }, Enum.EasingStyle.Bounce)
			end)
		end
	end
end

handlers.IndexMilestone = function(_d)
	AnimController.emote("cheer")
end

handlers.GiftOpened = function(_d)
	AnimController.emote("cheer")
end

handlers.PepOfDay = function(d)
	if d.ownerName == me.DisplayName then
		AnimController.emote("dance")
	end
end

-- ---------- idle world motion ----------

local function idleLoop()
	local w = world() or Workspace:WaitForChild("World", 30)
	if not w then
		return
	end
	local ribo = w:WaitForChild("Ribosome", 30)
	local small = ribo and ribo:FindFirstChild("SmallSubunit") :: BasePart?
	local decor = w:WaitForChild("Decor", 30)
	local riboDecor = decor and decor:FindFirstChild("RibosomeDecor")
	local antennaBall = riboDecor and riboDecor:FindFirstChild("AntennaBall") :: BasePart?
	if small then
		-- gentle breathing bob of the top subunit
		local base = small.CFrame
		TweenService:Create(small, TweenInfo.new(1.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { CFrame = base * CFrame.new(0, 0.6, 0) }):Play()
	end
	if antennaBall then
		TweenService:Create(antennaBall, TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Color = Color3.fromRGB(255, 140, 200) }):Play()
	end
end

-- ---------- ambient world motion ----------
-- Phase 4 art comes alive: lollipop swirls spin like pinwheels, candy-cane stripes turn like barber
-- poles, pillar caps and fold-slot rings rotate, clouds drift, balloons bob, gumdrops and bounce
-- rims breathe. One batched 30 Hz loop (BulkMoveTo) + looping tweens; client-only, anchored parts.
type Mover = {
	part: BasePart,
	base: CFrame,
	kind: string,
	speed: number,
	phase: number,
	eyeC: Vector3?,
	dir: Vector3?,
	pivot: Vector3?,
	front: Vector3?, -- which way the eye faces (default: the Ribosome's +X)
	rad: number?, -- how far the pupil sits from the eye centre
}

local EYE_FRONT = Vector3.new(1, 0, 0) -- the Ribosome faces +X

local poppers: { { part: BasePart, base: CFrame } } = {}

local function ambient()
	local w = world() or Workspace:WaitForChild("World", 30)
	if not w then
		return
	end
	w:WaitForChild("Decor", 30)
	task.wait(2) -- let the rest of the world finish replicating
	local movers: { Mover } = {}
	local mushrooms: { { part: BasePart, size: Vector3 } } = {}
	local bubbles: { { part: BasePart, base: Vector3, phase: number } } = {}
	local function add(p: Instance, kind: string, speed: number)
		if p:IsA("BasePart") then
			table.insert(movers, { part = p, base = p.CFrame, kind = kind, speed = speed, phase = math.random() * math.pi * 2 })
		end
	end
	local function breathe(p: Instance, scale: Vector3, t: number)
		if p:IsA("BasePart") then
			local info = TweenInfo.new(t * (0.85 + math.random() * 0.3), Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true, math.random() * t)
			TweenService:Create(p, info, { Size = p.Size * scale }):Play()
		end
	end
	for _, d in w:GetDescendants() do
		local n = d.Name
		if n == "Swirl" and d:IsA("MeshPart") then
			add(d, "spinZ", 0.9)
		elseif n == "CaneStripe" then
			add(d, "spinY", 1.4)
		elseif n == "PillarCap" or n == "SlotRing" then
			add(d, "spinY", if n == "SlotRing" then 0.7 else 0.45)
		elseif n == "CloudPuff" then
			add(d, "drift", 1)
		elseif n == "Balloon" or n == "BalloonString" then
			add(d, "bob", 1)
		elseif n == "PoolBead" then
			add(d, "float", 1)
		elseif (n == "Gumdrop" or n == "Shrub") and d:IsA("MeshPart") then
			breathe(d, Vector3.new(1.06, 0.9, 1.06), 1.3)
		elseif n == "BounceRim" then
			breathe(d, Vector3.new(1.04, 1.12, 1.04), 0.7)
		elseif n == "PopperCone" or n == "PopperStripes" then
			table.insert(poppers, { part = d :: BasePart, base = (d :: BasePart).CFrame })
		elseif n == "FountainStar" or n == "ArchStar" then
			add(d, "spinY", 0.8)
		elseif n == "CrankStar" then
			add(d, "spinZ", 1.1)
		elseif n == "RiboKey" then
			add(d, "spinX", 1.6) -- the Ribosome's wind-up key
		elseif n == "BeltGear" then
			add(d, "spinZ", (d:GetAttribute("Spin") :: number?) or 1.2) -- cogs along the conveyor
		elseif n == "BeltDrum" then
			add(d, "spinZ", -3.5)
		elseif (n == "BuntingFlagsA" or n == "BuntingFlagsB") and d:IsA("BasePart") then
			-- pennants rock about the rope they hang from; both colours of a strand share a phase
			local x, z = math.round(d.Position.X), math.round(d.Position.Z)
			table.insert(movers, { part = d, base = d.CFrame, kind = "sway", speed = 1.1, phase = (x * 0.37 + z * 0.21) % (math.pi * 2), rad = d.Size.Y / 2 })
		elseif (n == "LampBulb" or n == "LampCord" or n == "LampShade") and d:IsA("BasePart") then
			-- Lab hanging lamps swing from the ceiling; cord + bulb + shade share a pivot and phase
			local x, z = math.round(d.Position.X), math.round(d.Position.Z)
			local toCeiling = if n == "LampCord" then 0.8 elseif n == "LampShade" then 1.35 else 2
			table.insert(movers, {
				part = d,
				base = d.CFrame,
				kind = "swing",
				speed = 1.3,
				phase = (x * 0.37 + z * 0.21) % (math.pi * 2),
				pivot = Vector3.new(d.Position.X, d.Position.Y + toCeiling, d.Position.Z),
			})
			if n == "LampBulb" then
				local info = TweenInfo.new(1.6 + math.random() * 0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
				TweenService:Create(d, info, { Color = Color3.fromRGB(255, 205, 170) }):Play()
			end
		elseif n == "Lamp" and d:IsA("BasePart") then
			-- plaza lamp globes breathe between warm white and soft pink
			local info = TweenInfo.new(2.2 + math.random(), Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true, math.random() * 2)
			TweenService:Create(d, info, { Color = Color3.fromRGB(255, 200, 225) }):Play()
		elseif (n == "DoorGlow" or n == "DoorGlowTop") and d:IsA("BasePart") then
			local info = TweenInfo.new(1.4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
			TweenService:Create(d, info, { Color = Color3.fromRGB(255, 235, 250) }):Play()
		elseif n == "Cookie" and d:IsA("BasePart") and d.Material == Enum.Material.Neon then
			-- Candy Tower rest stops pulse so climbers can spot them
			local info = TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
			TweenService:Create(d, info, { Color = d.Color:Lerp(Color3.new(1, 1, 1), 0.55) }):Play()
		elseif n == "Roller" and d:IsA("MeshPart") then
			add(d, "spinZ", -3) -- belt rollers turn the way the belt carries Peps (+X)
		elseif n == "SpawnMedallion" then
			add(d, "spinY", 0.25)
		elseif n == "GooBubble" and d:IsA("BasePart") then
			table.insert(bubbles, { part = d, base = d.Position, phase = math.random() * 3 })
		elseif n == "RockCandy" and d:IsA("BasePart") then
			-- rock-candy crystals shimmer toward white and back
			local info = TweenInfo.new(1.6 + math.random(), Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true, math.random() * 2)
			TweenService:Create(d, info, { Color = d.Color:Lerp(Color3.new(1, 1, 1), 0.55) }):Play()
		elseif n == "MushCap" and d:IsA("BasePart") then
			table.insert(mushrooms, { part = d, size = d.Size })
		elseif n == "TankBead" then
			add(d, "float", 1)
		elseif n == "PlateCoin" then
			add(d, "coin", 1)
		elseif n == "Spike" and d:IsA("BasePart") then
			add(d, "float", 1) -- membrane spikes bob (only seen while the Lab is locked)
		elseif n == "GooglyPupil" and d:IsA("BasePart") then
			-- the lock bubble's googly eyes watch whoever comes near
			local lab = d:FindFirstAncestorOfClass("Model")
			local eye: BasePart? = nil
			if lab then
				for _, e in lab:GetChildren() do
					if e.Name == "GooglyEye" and e:IsA("BasePart") and (eye == nil or (e.Position - d.Position).Magnitude < (eye.Position - d.Position).Magnitude) then
						eye = e
					end
				end
			end
			if lab and eye then
				local front = lab:GetPivot().LookVector
				table.insert(movers, { part = d, base = d.CFrame, kind = "gpupil", speed = 0, phase = 0, eyeC = eye.Position, dir = front, front = front, rad = 2.2 })
			end
		elseif n == "BowlGoo" then
			breathe(d, Vector3.new(1.02, 1.6, 1.03), 1.1)
		elseif n == "Tongue" then
			add(d, "wiggle", 1)
		elseif (n == "Iris" or n == "Pupil" or n == "Sparkle") and d:IsA("BasePart") then
			local c = d:GetAttribute("EyeCenter")
			if typeof(c) == "Vector3" then -- only the Ribosome's eyes carry EyeCenter
				table.insert(movers, { part = d, base = d.CFrame, kind = string.lower(n), speed = 0, phase = 0, eyeC = c, dir = EYE_FRONT })
			end
		end
	end

	-- the Ribosome blinks every few seconds (eye whites flash to lid colour, pupils hide)
	local ribo = w:FindFirstChild("Ribosome")
	if ribo then
		local whites, inner = {}, {}
		for _, d in ribo:GetChildren() do
			if d:IsA("BasePart") and d:GetAttribute("EyeCenter") then
				table.insert(if d.Name == "Eye" then whites else inner, d)
			end
		end
		task.spawn(function()
			local LID = Color3.fromRGB(170, 110, 255)
			while ribo.Parent do
				task.wait(2.5 + math.random() * 3)
				for _, e in whites do
					e.Color = LID
				end
				for _, p in inner do
					p.LocalTransparencyModifier = 1
				end
				task.wait(0.12)
				for _, e in whites do
					e.Color = Color3.new(1, 1, 1)
				end
				for _, p in inner do
					p.LocalTransparencyModifier = 0
				end
			end
		end)
	end
	for _, m in movers do
		-- balloons and their strings share a phase so each pair moves as one
		local idx = m.part:GetAttribute("BalloonIndex")
		if typeof(idx) == "number" then
			m.phase = idx * 1.7
		end
	end

	-- Big Screen marquee: a pink pulse chases around the bezel with a gold trailing bulb
	local marquee = w:FindFirstChild("Marquee")
	if marquee then
		local bulbs: { { part: BasePart, idx: number } } = {}
		local maxIdx = 1
		for _, b in marquee:GetChildren() do
			if b:IsA("BasePart") then
				local idx = b:GetAttribute("BulbIndex")
				if typeof(idx) == "number" then
					table.insert(bulbs, { part = b, idx = idx })
					maxIdx = math.max(maxIdx, idx)
				end
			end
		end
		local CREAM_BULB = Color3.fromRGB(255, 236, 210)
		local HOT = Color3.fromRGB(255, 80, 170)
		local GOLD_BULB = Color3.fromRGB(255, 210, 70)
		task.spawn(function()
			local step = 0
			while marquee.Parent do
				step += 1
				local hue = (step * 0.01) % 1
				for _, b in bulbs do
					local d = (b.idx - step) % 6
					b.part.Color = if d == 0 then HOT elseif d == 1 then GOLD_BULB else CREAM_BULB:Lerp(Color3.fromHSV(hue, 0.25, 1), 0.5)
				end
				task.wait(0.11)
			end
		end)
	end

	-- goo moat bubbles: swell up out of the goo, pop (vanish), and come back a moment later
	if #bubbles > 0 then
		task.spawn(function()
			while w.Parent do
				local t = os.clock()
				for _, b in bubbles do
					local c = ((t + b.phase) % 3) / 3 -- 3 s cycle
					local grow = if c < 0.8 then c / 0.8 else 0
					local d = 0.3 + 1.3 * grow
					b.part.Size = Vector3.one * d
					b.part.Position = b.base + Vector3.new(0, d * 0.35, 0)
					b.part.LocalTransparencyModifier = if c < 0.8 then 0 else 1
				end
				task.wait(1 / 20)
			end
		end)
	end

	-- every so often a random gumdrop mushroom squashes and boings back
	if #mushrooms > 0 then
		task.spawn(function()
			while w.Parent do
				task.wait(0.8 + math.random() * 0.9)
				local m = mushrooms[math.random(1, #mushrooms)]
				local squash = TweenService:Create(m.part, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = m.size * Vector3.new(1.18, 0.7, 1.18) })
				squash:Play()
				squash.Completed:Wait()
				TweenService:Create(m.part, TweenInfo.new(0.7, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out), { Size = m.size }):Play()
			end
		end)
	end

	-- belt chevrons light up in a wave rolling toward the Bead Pool (+X), and the six Folding
	-- Chamber posts cycle through the rainbow one after another
	local chevrons: { BasePart } = {}
	local glows: { BasePart } = {}
	for _, d in w:GetDescendants() do
		if d:IsA("BasePart") then
			if d.Name == "Chevron" then
				table.insert(chevrons, d)
			elseif d.Name == "ChamberGlow" then
				table.insert(glows, d)
			end
		end
	end
	if #chevrons > 0 or #glows > 0 then
		local DIM = Color3.fromRGB(255, 200, 120)
		local BRIGHT = Color3.fromRGB(255, 255, 230)
		task.spawn(function()
			while w.Parent do
				local t = os.clock()
				for _, c in chevrons do
					local wave = (math.sin(c.Position.X / 24 * 1.6 - t * 5) + 1) / 2
					c.Color = DIM:Lerp(BRIGHT, wave * wave)
				end
				for i, g in glows do
					g.Color = Color3.fromHSV((t * 0.15 + i / #glows) % 1, 0.55, 1)
				end
				task.wait(0.06)
			end
		end)
	end

	-- Lab defenses: a locked bubble wobbles like jelly (after its pop-in finishes), and turrets sweep
	-- side to side like lookouts. Turrets get bought mid-game, so the list is refreshed every few seconds.
	local labs = w:FindFirstChild("Labs")
	if labs then
		local membranes: { { mesh: SpecialMesh, part: BasePart, changed: number } } = {}
		for _, lab in labs:GetChildren() do
			local mem = lab:FindFirstChild("Membrane")
			local mesh = mem and mem:FindFirstChildOfClass("SpecialMesh")
			if mem and mesh and mem:IsA("BasePart") then
				local entry = { mesh = mesh, part = mem, changed = 0 }
				mem:GetPropertyChangedSignal("Transparency"):Connect(function()
					entry.changed = os.clock()
				end)
				table.insert(membranes, entry)
			end
		end
		-- Art.Shield domes breathe while they're up, and a Rainbow (Lv5) bubble cycles its rib cage
		local shields: { { model: Model, film: BasePart, frame: BasePart?, lab: Instance, changed: number } } = {}
		for _, lab in labs:GetChildren() do
			local sh = lab:FindFirstChild("Shield")
			local film = sh and sh:FindFirstChild("ShieldFilm")
			if sh and sh:IsA("Model") and film and film:IsA("BasePart") then
				local entry = { model = sh, film = film, frame = sh:FindFirstChild("ShieldFrame") :: BasePart?, lab = lab, changed = 0 }
				film:GetPropertyChangedSignal("Transparency"):Connect(function()
					entry.changed = os.clock()
				end)
				table.insert(shields, entry)
			end
		end
		local turretParts: { BasePart } = {}
		local turretBase: { CFrame } = {}
		local turretPivot: { Vector3 } = {}
		local turretPhase: { number } = {}
		local nextScan = 0
		local tAcc = 0
		RunService.Heartbeat:Connect(function(dt)
			tAcc += dt
			if tAcc < 1 / 30 then
				return
			end
			tAcc = 0
			local t = os.clock()
			for _, mb in membranes do
				if mb.part.Transparency < 1 and t - mb.changed > 0.8 then
					mb.mesh.Scale = Vector3.new(1 + 0.012 * math.sin(t * 3.1), 1 + 0.022 * math.sin(t * 3.1 + 1.2), 1 + 0.012 * math.sin(t * 3.1 + 2.4))
				end
			end
			for _, sh in shields do
				if sh.film.Transparency < 1 and t - sh.changed > 0.8 then
					sh.model:ScaleTo(1 + 0.006 * math.sin(t * 2.6))
					if sh.frame and sh.lab:GetAttribute("Rainbow") == true then
						sh.frame.Color = Color3.fromHSV((t * 0.12) % 1, 0.6, 1)
					end
				end
			end
			if t > nextScan then
				nextScan = t + 3
				table.clear(turretParts)
				table.clear(turretBase)
				table.clear(turretPivot)
				table.clear(turretPhase)
				for li, lab in labs:GetChildren() do
					local folder = lab:FindFirstChild("Turrets")
					if folder then
						for ti, turret in folder:GetChildren() do
							local head = turret:FindFirstChild("Head") :: BasePart?
							local barrel = turret:FindFirstChild("Barrel") :: BasePart?
							if head and barrel then
								for _, p in { head, barrel } do
									local stored = p:GetAttribute("ScanBase")
									if typeof(stored) ~= "CFrame" then
										p:SetAttribute("ScanBase", p.CFrame)
										stored = p.CFrame
									end
									table.insert(turretParts, p)
									table.insert(turretBase, stored :: CFrame)
									table.insert(turretPivot, (head:GetAttribute("ScanBase") :: CFrame? or head.CFrame).Position)
									table.insert(turretPhase, li * 1.7 + ti * 2.3)
								end
							end
						end
					end
				end
			end
			if #turretParts > 0 then
				local cfs = table.create(#turretParts)
				for i, p in turretParts do
					local pv = turretPivot[i]
					local yaw = math.sin(t * 0.8 + turretPhase[i]) * 0.6
					cfs[i] = CFrame.new(pv) * CFrame.Angles(0, yaw, 0) * CFrame.new(-pv) * turretBase[i]
				end
				Workspace:BulkMoveTo(turretParts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
			end
		end)
	end

	local parts, cframes = {}, {}
	for i, m in movers do
		parts[i] = m.part
		cframes[i] = m.base
	end
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 1 / 30 then
			return
		end
		acc = 0
		local t = os.clock()
		local ch = me.Character
		local hrp = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
		local look = if hrp then hrp.Position + Vector3.new(0, 2, 0) else nil
		for i, m in movers do
			local k = m.kind
			if m.eyeC then
				-- the Ribosome watches you: aim within the front of the eye, eased
				local c = m.eyeC :: Vector3
				local front = m.front or EYE_FRONT
				local want = if look then (look - c).Unit else front
				want = (want + front * 0.9).Unit
				local d = ((m.dir or front):Lerp(want, 0.18)).Unit
				m.dir = d
				if k == "gpupil" then
					cframes[i] = CFrame.new(c + d * (m.rad or 2.2))
				elseif k == "iris" then
					cframes[i] = CFrame.lookAt(c + d * 2.25, c + d * 10)
				elseif k == "pupil" then
					cframes[i] = CFrame.new(c + d * 2.5)
				else
					cframes[i] = CFrame.new(c + d * 2.95 + Vector3.new(0, 0.3, -0.25))
				end
			elseif k == "coin" then
				-- collect-plate coins spin and bob; a collect pops them up and spins them fast
				local pop = m.part:GetAttribute("PopAt")
				local e = if type(pop) == "number" then t - pop else 99
				local lift = if e < 0.7 then math.sin(e / 0.7 * math.pi) * 2.5 else 0
				local spin = t * (if e < 0.7 then 12 else 2) + m.phase
				cframes[i] = m.base * CFrame.new(0, math.sin(t * 2 + m.phase) * 0.25 + lift, 0) * CFrame.Angles(0, spin % (math.pi * 2), 0)
			elseif k == "swing" then
				local p = m.pivot :: Vector3
				local th = math.sin(t * m.speed + m.phase) * 0.13
				cframes[i] = CFrame.new(p) * CFrame.Angles(th * 0.6, 0, th) * CFrame.new(-p) * m.base
			elseif k == "sway" then
				local h = m.rad or 2
				cframes[i] = m.base * CFrame.new(0, h, 0) * CFrame.Angles(math.sin(t * m.speed + m.phase) * 0.16, 0, 0) * CFrame.new(0, -h, 0)
			elseif k == "wiggle" then
				local s = t * 3.1 + m.phase
				cframes[i] = m.base * CFrame.new(math.sin(s) * 0.12, math.abs(math.sin(s * 0.5)) * 0.08, 0) * CFrame.Angles(0, math.sin(s * 0.7) * 0.1, 0)
			elseif k == "spinX" then
				cframes[i] = m.base * CFrame.Angles((t * m.speed + m.phase) % (math.pi * 2), 0, 0)
			elseif k == "spinZ" then
				cframes[i] = m.base * CFrame.Angles(0, 0, (t * m.speed + m.phase) % (math.pi * 2))
			elseif k == "spinY" then
				cframes[i] = m.base * CFrame.Angles(0, (t * m.speed + m.phase) % (math.pi * 2), 0)
			elseif k == "drift" then
				local a = t * 0.04 + m.phase
				cframes[i] = m.base + Vector3.new(math.sin(a) * 14, math.sin(t * 0.25 + m.phase) * 2, math.cos(a * 0.7) * 9)
			elseif k == "bob" then
				local s = t * 1.3 + m.phase
				cframes[i] = m.base * CFrame.new(math.sin(s * 0.6) * 0.35, math.sin(s) * 0.55, 0) * CFrame.Angles(0, 0, math.sin(s * 0.6) * 0.06)
			else -- float
				cframes[i] = m.base + Vector3.new(0, math.sin(t * 1.6 + m.phase) * 0.35, 0)
			end
		end
		Workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end)
end

-- party poppers kick back each time they fire (TrapService fires "Cannon" every ~6 s)
handlers.Cannon = function(d)
	if typeof(d.pos) ~= "Vector3" or typeof(d.dir) ~= "Vector3" then
		return
	end
	for _, p in poppers do
		if (p.base.Position - d.pos).Magnitude < 12 then
			tween(p.part, 0.07, { CFrame = p.base - d.dir * 0.9 }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, true)
		end
	end
end

function AnimController.init() end

function AnimController.start()
	Remotes.get("Fx").OnClientEvent:Connect(function(kind: string, payload: any)
		local h = handlers[kind]
		if h then
			local ok, err = pcall(h, payload or {})
			if not ok then
				warn("[Anim]", kind, err)
			end
		end
	end)
	Remotes.get("Tug").OnClientEvent:Connect(function(phase: string, d: any)
		if phase == "end" and d and d.won then
			AnimController.emote("cheer")
		end
	end)
	task.spawn(idleLoop)
	task.spawn(ambient)
end

return AnimController
