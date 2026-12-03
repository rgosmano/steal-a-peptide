--!strict
-- WorldService: builds the greybox candy-lab world procedurally at server start
-- (plaza, Ribosome machine, belt, 8 Labs with 24 pads each, goo moats + bridges,
-- Folding Chamber, Rumor Board, big screen, traps). Phase 4 art replaces these parts
-- piece by piece; every gameplay service only talks to the references stored here.
local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local PhysicsService = game:GetService("PhysicsService")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared").Config.GameConfig)

export type Plot = {
	index: number,
	model: Model,
	cframe: CFrame, -- Lab floor center at ground level; LookVector points at the plaza (the door side)
	ownerId: number?,
	pads: { BasePart },
	padPeps: { [number]: string },
	collectPlate: BasePart,
	collectLabel: TextLabel,
	membrane: BasePart,
	membraneDeco: { spikes: { BasePart }, eyes: { BasePart }, guard: Model? },
	trapPart: BasePart,
	signLabel: TextLabel,
	alertLabel: TextLabel,
	themeParts: { floor: { BasePart }, wall: { BasePart }, accent: { BasePart } },
	lockedUntil: number,
	cooldownUntil: number,
	evolving: boolean,
	floorParts: { [number]: { BasePart } }, -- story 2 / 3 pieces, hidden until bought
	lifts: { [number]: BasePart }, -- the Lab Lift pad on each story
	liftConsoles: { [number]: BasePart }, -- and its console (with the prompt)
	shield: Model?, -- the visible lock bubble (Art.Shield); nil = the old ellipsoid on the collider
}

local WorldService = {}
WorldService.plots = {} :: { Plot }
WorldService.belt = { start = Vector3.new(-86, 1.5, 0), finish = Vector3.new(86, 1.5, 0) }
WorldService.ribosome = { upperLip = (nil :: any) :: BasePart, lights = {} :: { BasePart }, mouth = Vector3.new(-88, 3, 0) }
WorldService.screenLabels = {} :: { TextLabel }
WorldService.rumorLines = {} :: { TextLabel }
WorldService.chamber = { slots = {} :: { BasePart }, center = Vector3.new(-50, 4.5, -36), dome = (nil :: any) :: BasePart }
WorldService.lever = (nil :: any) :: ProximityPrompt
WorldService.cannons = {} :: { { pos: Vector3, dir: Vector3, part: BasePart } }
WorldService.spawnCFrame = CFrame.new(0, 3, -14)

local VERTICAL = CFrame.Angles(0, 0, math.rad(90))
local SMOOTH = Enum.SurfaceType.Smooth

local function make(class: string, props: { [string]: any }, parent: Instance?): any
	local inst = Instance.new(class)
	for k, v in props do
		(inst :: any)[k] = v
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

local function block(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?): Part
	return make("Part", {
		Name = name,
		Size = size,
		CFrame = cf,
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
		Anchored = true,
		TopSurface = SMOOTH,
		BottomSurface = SMOOTH,
	}, parent)
end

local function ball(parent: Instance, name: string, diameter: number, pos: Vector3, color: Color3, material: Enum.Material?): Part
	local p = block(parent, name, Vector3.one * diameter, CFrame.new(pos), color, material)
	p.Shape = Enum.PartType.Ball
	return p
end

-- Clone a Phase 4 art template (ServerStorage.Art.<kit>.<name>), anchored; nil when it's missing.
local function artClone(kit: string, name: string): MeshPart?
	local a = ServerStorage:FindFirstChild("Art")
	local k = a and a:FindFirstChild(kit)
	local t = k and k:FindFirstChild(name)
	if t and t:IsA("MeshPart") then
		local p = t:Clone()
		p.Anchored = true
		return p
	end
	return nil
end

local function visualOnly(p: BasePart)
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
end

local function disc(parent: Instance, name: string, height: number, diameter: number, cf: CFrame, color: Color3, material: Enum.Material?): Part
	local p = block(parent, name, Vector3.new(height, diameter, diameter), cf * VERTICAL, color, material)
	p.Shape = Enum.PartType.Cylinder
	return p
end

local function surfaceText(part: BasePart, face: Enum.NormalId, text: string, textColor: Color3, ppsOverride: number?): TextLabel
	local gui = make("SurfaceGui", {
		Face = face,
		SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud,
		PixelsPerStud = ppsOverride or 30,
		LightInfluence = 0,
		AlwaysOnTop = false,
	}, part)
	local label = make("TextLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = text,
		TextColor3 = textColor,
		TextScaled = true,
		Font = Enum.Font.FredokaOne,
		TextStrokeTransparency = 0.6,
	}, gui)
	return label
end

local function billboard(adornee: BasePart, text: string, offsetY: number, size: UDim2?, maxDistance: number?): TextLabel
	local gui = make("BillboardGui", {
		Size = size or UDim2.fromOffset(200, 50),
		StudsOffset = Vector3.new(0, offsetY, 0),
		AlwaysOnTop = false,
		MaxDistance = maxDistance or 80,
		LightInfluence = 0,
	}, adornee)
	return make("TextLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = text,
		TextColor3 = Color3.new(1, 1, 1),
		TextScaled = true,
		Font = Enum.Font.FredokaOne,
		TextStrokeTransparency = 0.2,
	}, gui)
end

-- The sign over the collect plate: the rendered candy coin (tools/blender/icon_kit.py, plate_coin)
-- next to the uncollected amount. Returns the amount label (EconomyService writes just the number).
local PLATE_COIN = "rbxassetid://108864045920905"
local function collectBillboard(adornee: BasePart): TextLabel
	local gui = make("BillboardGui", {
		Size = UDim2.fromOffset(200, 64),
		StudsOffset = Vector3.new(0, 5.4, 0), -- above the three floating PlateCoins, not behind them
		AlwaysOnTop = false,
		MaxDistance = 60,
		LightInfluence = 0,
	}, adornee)
	make("ImageLabel", {
		Name = "Coin",
		Size = UDim2.fromOffset(64, 64),
		BackgroundTransparency = 1,
		Image = PLATE_COIN,
		ScaleType = Enum.ScaleType.Fit,
	}, gui)
	return make("TextLabel", {
		Size = UDim2.new(1, -70, 0.85, 0),
		Position = UDim2.new(0, 70, 0.075, 0),
		BackgroundTransparency = 1,
		Text = "0",
		TextColor3 = Color3.new(1, 1, 1),
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		Font = Enum.Font.FredokaOne,
		TextStrokeTransparency = 0.2,
	}, gui)
end

local function tagTrap(part: BasePart, kind: string, ownerId: number?)
	part:SetAttribute("Kind", kind)
	part:SetAttribute("OwnerId", ownerId or 0)
	CollectionService:AddTag(part, "Trap")
end

local function setupCollisionGroups()
	for i = 1, 8 do
		for _, g in { "Membrane" .. i, "LabOwner" .. i } do
			pcall(function()
				PhysicsService:RegisterCollisionGroup(g)
			end)
		end
		PhysicsService:CollisionGroupSetCollidable("Membrane" .. i, "LabOwner" .. i, false)
	end
end

-- Cotton-candy sky (pastel gradient faces generated in Blender; the four sides share one image).
-- Terrain Clouds (DecorService) drift in front of it.
local SKY = {
	side = "rbxassetid://76311774512031",
	up = "rbxassetid://139246131903998",
	down = "rbxassetid://127846016381695",
}

local function ensure(class: string, name: string): any
	local inst = Lighting:FindFirstChild(name)
	if not (inst and inst:IsA(class)) then
		inst = Instance.new(class)
		inst.Name = name
		inst.Parent = Lighting
	end
	return inst
end

local function setupLighting()
	-- Warm early-afternoon sun; soft, lavender-tinted fill so shadows never go grey or harsh.
	Lighting.ClockTime = 14.5
	Lighting.GeographicLatitude = 30
	-- Toned down 2026-11-13: at Brightness 2 / exposure -0.15 the cream plaza rendered pure white.
	Lighting.Brightness = 1.5
	Lighting.ExposureCompensation = -0.35
	Lighting.Ambient = Color3.fromRGB(125, 112, 150)
	Lighting.OutdoorAmbient = Color3.fromRGB(135, 122, 160)
	Lighting.ColorShift_Top = Color3.fromRGB(255, 230, 240)
	Lighting.ColorShift_Bottom = Color3.fromRGB(230, 205, 255)
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.35
	-- Shading: let the pastel sky light the scene so plastic and candy surfaces pick up its colours.
	Lighting.EnvironmentDiffuseScale = 0.25
	Lighting.EnvironmentSpecularScale = 0.3

	local sky = ensure("Sky", "CandySky")
	sky.SkyboxBk, sky.SkyboxFt, sky.SkyboxLf, sky.SkyboxRt = SKY.side, SKY.side, SKY.side, SKY.side
	sky.SkyboxUp, sky.SkyboxDn = SKY.up, SKY.down
	sky.CelestialBodiesShown = true
	sky.SunAngularSize = 14
	sky.MoonAngularSize = 8
	sky.StarCount = 0

	local atmo = ensure("Atmosphere", "Atmosphere")
	atmo.Density = 0.18 -- light haze for depth; heavier hides the sky gradient
	atmo.Offset = 0.05
	atmo.Color = Color3.fromRGB(245, 220, 245)
	atmo.Decay = Color3.fromRGB(190, 170, 255)
	atmo.Glare = 0.05
	atmo.Haze = 0.25

	local bloom = ensure("BloomEffect", "Bloom")
	bloom.Intensity = 0.3
	bloom.Size = 24
	bloom.Threshold = 1.8 -- only neon glows, not the white floors

	local grade = ensure("ColorCorrectionEffect", "CandyGrade")
	grade.Saturation = 0.15
	grade.Contrast = 0.1
	grade.Brightness = 0
	grade.TintColor = Color3.fromRGB(255, 250, 252)

	local rays = ensure("SunRaysEffect", "SunRays")
	rays.Intensity = 0.04
	rays.Spread = 0.6
end

local function buildPlot(index: number, cf: CFrame, parent: Instance): Plot
	local model = Instance.new("Model")
	model.Name = "Lab" .. index
	local function L(x: number, y: number, z: number): CFrame
		return cf * CFrame.new(x, y, z)
	end
	local floorColor = Color3.fromRGB(245, 240, 250)
	local wallColor = Color3.fromRGB(220, 215, 235)
	local accentColor = Color3.fromRGB(200, 190, 220)
	local theme = { floor = {} :: { BasePart }, wall = {} :: { BasePart }, accent = {} :: { BasePart } }

	table.insert(theme.floor, block(model, "Floor", Vector3.new(52, 0.4, 60), L(0, 0.2, 0), floorColor))
	table.insert(theme.wall, block(model, "WallBack", Vector3.new(52, 14, 1), L(0, 7, 29.5), wallColor))
	table.insert(theme.wall, block(model, "WallL", Vector3.new(1, 14, 60), L(-25.5, 7, 0), wallColor))
	table.insert(theme.wall, block(model, "WallR", Vector3.new(1, 14, 60), L(25.5, 7, 0), wallColor))
	table.insert(theme.wall, block(model, "WallFrontL", Vector3.new(20, 14, 1), L(-16, 7, -29.5), wallColor))
	table.insert(theme.wall, block(model, "WallFrontR", Vector3.new(20, 14, 1), L(16, 7, -29.5), wallColor))
	table.insert(theme.wall, block(model, "Lintel", Vector3.new(12, 3, 1), L(0, 12.5, -29.5), wallColor))
	table.insert(theme.accent, block(model, "TrimBack", Vector3.new(52.4, 1, 1.4), L(0, 14.5, 29.5), accentColor))
	table.insert(theme.accent, block(model, "TrimL", Vector3.new(1.4, 1, 60.4), L(-25.5, 14.5, 0), accentColor))
	table.insert(theme.accent, block(model, "TrimR", Vector3.new(1.4, 1, 60.4), L(25.5, 14.5, 0), accentColor))
	table.insert(theme.accent, block(model, "TrimFront", Vector3.new(52.4, 1, 1.4), L(0, 14.5, -29.5), accentColor))

	local sign = block(model, "Sign", Vector3.new(18, 4, 0.4), L(0, 17.5, -29.9), Color3.new(1, 1, 1))
	local signLabel = surfaceText(sign, Enum.NormalId.Front, "Empty Lab", Color3.fromRGB(90, 60, 140))
	-- candy frame around the name sign (Art.Landmark bezel); joins the accent theme colours
	local landmarkKit = ServerStorage:FindFirstChild("Art") and ServerStorage.Art:FindFirstChild("Landmark")
	local bezelT = landmarkKit and landmarkKit:FindFirstChild("BoardBezel")
	if bezelT and bezelT:IsA("MeshPart") then
		local frame = bezelT:Clone()
		frame.Name = "SignFrame"
		frame.Anchored = true
		frame.CanCollide = false
		frame.Size = Vector3.new(20.2, 6.2, 0.9)
		frame.CFrame = sign.CFrame
		frame.Color = accentColor
		frame.Parent = model
		table.insert(theme.accent, frame)
	end
	local alert = block(model, "Alert", Vector3.new(4, 4, 0.2), L(0, 22, -29.9), Color3.new(1, 1, 1))
	alert.Transparency = 1
	alert.CanCollide = false
	local alertLabel = billboard(alert, "", 0, UDim2.fromOffset(120, 120), 250)
	alertLabel.TextColor3 = Color3.fromRGB(255, 70, 70)

	-- Pads: 4 columns x 6 rows = 24 spots. Pads beyond the owner's count show as locked.
	local pads: { BasePart } = {}
	for k = 1, 24 do
		local col = (k - 1) % 4
		local row = math.floor((k - 1) / 4)
		local pad = disc(model, "Pad" .. k, 0.6, 6, L(-18 + col * 12, 0.5, -14 + row * 8), Color3.fromRGB(255, 255, 255))
		pad:SetAttribute("PadIndex", k)
		pads[k] = pad
	end

	-- Second story (hidden until bought at the Lab Lift): stairs up the left wall, a roof deck with
	-- rails and 12 more pads (25–36). Third story: the Sky Loft (37–48). Everything starts invisible
	-- + non-solid; PlotService.applyFloor shows a story.
	local f2 = Instance.new("Folder")
	f2.Name = "Floor2"
	f2.Parent = model
	local f3 = Instance.new("Folder")
	f3.Name = "Floor3"
	f3.Parent = model
	local floorParts: { [number]: { BasePart } } = { [2] = {}, [3] = {} }
	local floorFolders: { [number]: Folder } = { [2] = f2, [3] = f3 }
	local function fpart(n: number, p: BasePart, baseTransparency: number?)
		p:SetAttribute("BaseTransparency", baseTransparency or 0)
		p.Transparency = 1
		p.CanCollide = false
		p.CanQuery = false
		p.Parent = floorFolders[n]
		for _, g in p:GetDescendants() do
			if g:IsA("SurfaceGui") or g:IsA("BillboardGui") or g:IsA("Light") or g:IsA("ProximityPrompt") then
				g.Enabled = false
			end
		end
		table.insert(floorParts[n], p)
	end
	local function f2part(p: BasePart, baseTransparency: number?)
		fpart(2, p, baseTransparency)
	end
	local DECK_Y = 14.7 -- deck top surface at y = 15
	local STEPS = 18
	for i = 1, STEPS do
		local depth = 44 / STEPS
		local step = block(f2, "Stair" .. i, Vector3.new(3.4, 0.8, depth + 0.05), L(-23.25, 0.4 + 0.8 * i - 0.4, -22 + (i - 0.5) * depth), accentColor)
		table.insert(theme.accent, step)
		f2part(step)
	end
	local deck = block(f2, "Deck", Vector3.new(46.5, 0.6, 59), L(1.75, DECK_Y, 0), floorColor)
	table.insert(theme.floor, deck)
	f2part(deck)
	local landing = block(f2, "Landing", Vector3.new(3.5, 0.6, 7.5), L(-23.25, DECK_Y, 25.75), floorColor)
	table.insert(theme.floor, landing)
	f2part(landing)
	-- Phase 4 art: licorice-rope rails (the bridge rail, tiled in ~14-stud segments). They go
	-- through fpart like everything else upstairs, so they appear (with collision) with their floor.
	local function addRail(floor: number, size: Vector3, rcf: CFrame)
		local alongX = size.X > size.Z
		local len = if alongX then size.X else size.Z
		local n = math.ceil(len / 14)
		local probe = artClone("Toys", "BridgeRail")
		if probe then
			probe:Destroy()
			for s = 1, n do
				local seg = artClone("Toys", "BridgeRail") :: MeshPart
				local off = -len / 2 + (s - 0.5) * len / n
				seg.Name = "Rail"
				seg.Size = Vector3.new(0.8, 2.87, len / n)
				seg.CFrame = if alongX then rcf * CFrame.new(off, 0.435, 0) * CFrame.Angles(0, math.rad(90), 0) else rcf * CFrame.new(0, 0.435, off)
				seg.Color = wallColor
				table.insert(theme.wall, seg)
				fpart(floor, seg)
			end
		else
			local rail = block(floorFolders[floor], "Rail", size, rcf, wallColor)
			table.insert(theme.wall, rail)
			fpart(floor, rail)
		end
	end
	-- rails: deck edges + along the stairwell
	for _, r in
		{
			{ Vector3.new(52, 2, 0.6), L(0, 16, -29.2) },
			{ Vector3.new(0.6, 2, 60), L(-25.2, 16, 0) },
			{ Vector3.new(0.6, 2, 60), L(25.2, 16, 0) },
			{ Vector3.new(52, 2, 0.6), L(0, 16, 29.2) },
			{ Vector3.new(0.6, 2, 51), L(-21.4, 16, -3.5) },
		}
	do
		addRail(2, r[1], r[2])
	end
	-- plaque on the inner left wall beside the bottom step (faces into the Lab, +X)
	local upSign = block(f2, "UpSign", Vector3.new(0.2, 2.2, 5), L(-24.85, 3.5, -25), Color3.new(1, 1, 1))
	f2part(upSign)
	local upText = surfaceText(upSign, Enum.NormalId.Right, "⬆️ 2ND FLOOR", Color3.fromRGB(90, 60, 140));
	(upText.Parent :: SurfaceGui).Enabled = false -- hidden with the rest of the floor until built
	for k = 25, 36 do
		local n = k - 25
		local col = n % 4
		local row = math.floor(n / 4)
		local pad = disc(f2, "Pad" .. k, 0.6, 6, L(-14 + col * 11, DECK_Y + 0.6, -18 + row * 12), Color3.fromRGB(255, 255, 255))
		pad:SetAttribute("PadIndex", k)
		pad:SetAttribute("Floor2", true)
		f2part(pad)
		pads[k] = pad
	end

	-- Third story: the Sky Loft, a smaller deck up inside the bubble on four candy pillars, reached
	-- by the Lab Lift only. Pads 37–48.
	local LOFT_Y = 24.7 -- loft top surface at y = 25
	local loft = block(f3, "Loft", Vector3.new(34, 0.6, 32), L(0, LOFT_Y, 2), floorColor)
	table.insert(theme.floor, loft)
	fpart(3, loft)
	local loftTrim = block(f3, "LoftTrim", Vector3.new(34.6, 0.7, 32.6), L(0, LOFT_Y - 0.6, 2), accentColor)
	table.insert(theme.accent, loftTrim)
	fpart(3, loftTrim)
	for _, c in { { -16, -13 }, { 16, -13 }, { -16, 17 }, { 16, 17 } } do
		local pillar = disc(f3, "LoftPillar", 9.4, 1.4, L(c[1], DECK_Y + 0.3 + 4.7, c[2]), accentColor)
		table.insert(theme.accent, pillar)
		fpart(3, pillar)
		local cap = ball(f3, "LoftPillarCap", 2.2, L(c[1], DECK_Y + 0.6, c[2]).Position, wallColor)
		table.insert(theme.wall, cap)
		fpart(3, cap)
	end
	for _, r in
		{
			{ Vector3.new(34, 2, 0.6), L(0, LOFT_Y + 1.3, -13.7) },
			{ Vector3.new(34, 2, 0.6), L(0, LOFT_Y + 1.3, 17.7) },
			{ Vector3.new(0.6, 2, 32), L(-16.7, LOFT_Y + 1.3, 2) },
			{ Vector3.new(0.6, 2, 32), L(16.7, LOFT_Y + 1.3, 2) },
		}
	do
		addRail(3, r[1], r[2])
	end
	for k = 37, 48 do
		local n = k - 37
		local col = n % 4
		local row = math.floor(n / 4)
		local pad = disc(f3, "Pad" .. k, 0.6, 6, L(-12 + col * 8, LOFT_Y + 0.6, -4 + row * 9), Color3.fromRGB(255, 255, 255))
		pad:SetAttribute("PadIndex", k)
		pad:SetAttribute("Floor3", true)
		fpart(3, pad)
		pads[k] = pad
	end

	-- The Lab Lift: a glowing pad + a console on every story. The console's prompt opens the lift
	-- menu (ride between built floors; the owner buys new floors there). PlotService handles it.
	local lifts: { [number]: BasePart } = {}
	local liftConsoles: { [number]: BasePart } = {}
	local LIFT_GLOW = Color3.fromRGB(150, 225, 255)
	local function addLift(n: number, floorTop: number, x: number, z: number, cx: number, cz: number)
		local folder: Instance = if n == 1 then model else floorFolders[n]
		local liftPad = disc(folder, "LiftPad", 0.3, 4.6, L(x, floorTop + 0.15, z), LIFT_GLOW, Enum.Material.Neon)
		liftPad.Transparency = 0.15
		local rim = disc(folder, "LiftRim", 0.25, 5.4, L(x, floorTop + 0.1, z), Color3.fromRGB(255, 205, 90))
		local base = L(cx, floorTop + 1.6, cz)
		local console = block(folder, "LiftConsole", Vector3.new(1.8, 3.2, 1.2), CFrame.lookAt(base.Position, L(x, floorTop + 1.6, z).Position), Color3.fromRGB(255, 240, 248))
		local screen = block(console, "LiftScreen", Vector3.new(1.4, 1.1, 0.1), console.CFrame * CFrame.new(0, 0.85, -0.62), Color3.fromRGB(60, 40, 90), Enum.Material.Neon)
		screen.CanCollide = false
		local screenText = surfaceText(screen, Enum.NormalId.Front, "▲ LAB LIFT ▼", Color3.fromRGB(180, 240, 255), 60)
		screenText.TextStrokeTransparency = 1
		make("PointLight", { Color = LIFT_GLOW, Brightness = 1.2, Range = 9 }, liftPad)
		local prompt = make("ProximityPrompt", {
			Name = "LiftPrompt",
			ActionText = "Lab Lift",
			ObjectText = "Ride / build floors",
			HoldDuration = 0,
			MaxActivationDistance = Config.Lift.range,
			RequiresLineOfSight = false,
		}, console)
		prompt:SetAttribute("Floor", n)
		liftPad:SetAttribute("LiftFloor", n)
		if n > 1 then
			screen:SetAttribute("Solid", false)
			fpart(n, liftPad, 0.15)
			fpart(n, rim)
			fpart(n, console)
			fpart(n, screen)
			screen.Parent = console
		end
		lifts[n] = liftPad
		liftConsoles[n] = console
	end
	addLift(1, 0.4, 21.5, -23.5, 23.6, -27.6)
	addLift(2, DECK_Y + 0.3, 21.5, -23.5, 23.6, -27.6)
	addLift(3, LOFT_Y + 0.3, 11.5, -10.2, 14.6, -12.4)
	-- a soft light column marks the lift shaft between the ground floor and the roof deck
	local beam = disc(f2, "LiftBeam", DECK_Y + 0.3, 4.2, L(21.5, (DECK_Y + 0.3) / 2, -23.5), LIFT_GLOW, Enum.Material.Neon)
	beam.CastShadow = false
	beam:SetAttribute("Solid", false)
	fpart(2, beam, 0.85)

	local plate = block(model, "CollectPlate", Vector3.new(6, 0.4, 6), L(14, 0.6, -22), Color3.fromRGB(255, 210, 60), Enum.Material.Neon)
	local collectLabel = collectBillboard(plate)

	local trap = block(model, "TrapSlot", Vector3.new(12, 0.25, 4), L(0, 0.45, -27), Color3.new(1, 1, 1))
	trap.Transparency = 1
	trap.CanTouch = false
	trap.CanCollide = false

	-- Membrane: collision is the box, the visual is an ellipsoid bubble. Owners pass through via
	-- collision groups (server-authoritative); everyone else bounces off.
	local membrane = block(model, "Membrane", Vector3.new(58, 32, 66), L(0, 16, 0), Color3.fromRGB(255, 140, 210))
	membrane.Transparency = 1
	membrane.CanCollide = false
	membrane.CanQuery = false
	membrane.CastShadow = false
	membrane.CollisionGroup = "Membrane" .. index
	make("SpecialMesh", { MeshType = Enum.MeshType.Sphere }, membrane)

	-- Art.Shield (asset 122896119008210): the bubble players actually see. A fluted jelly dome (film)
	-- inside a rib cage (frame) with the same footprint and height as the collision box, so what you
	-- see is what you bounce off. Hidden until the Lab locks: MembraneService shows and tints it, the
	-- clients spring it up out of the floor and make it breathe (FeelController / AnimController).
	local shield: Model? = nil
	local filmT, frameT = artClone("Shield", "ShieldFilm"), artClone("Shield", "ShieldFrame")
	if filmT and frameT then
		local s = Instance.new("Model")
		s.Name = "Shield"
		for _, d in { { part = filmT, y = 16, shown = 0.62, material = Enum.Material.SmoothPlastic }, { part = frameT, y = 16.8, shown = 0.15, material = Enum.Material.Neon } } do
			local p = d.part
			p.CFrame = L(0, d.y, 0)
			p.Color = Color3.fromRGB(255, 140, 210)
			p.Material = d.material
			p.Transparency = 1
			p:SetAttribute("Shown", d.shown) -- its transparency while the Lab is locked
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.CastShadow = false
			p.Parent = s
		end
		s.WorldPivot = cf -- scales from the middle of the Lab floor
		s.Parent = model
		shield = s
	else
		for _, p in { filmT, frameT } do
			if p then
				p:Destroy()
			end
		end
	end

	local spikes: { BasePart } = {}
	-- Phase 4 art: candy-corn spikes leaning out over the door (ServerStorage.Art.Defense, asset 122456272811831)
	local defenseArt = ServerStorage:FindFirstChild("Art") and ServerStorage.Art:FindFirstChild("Defense")
	local spikeT = defenseArt and defenseArt:FindFirstChild("CandySpike")
	for k = 0, 9 do
		-- a row along the dome's front shoulder (or the old ellipsoid's brow when there's no dome)
		local x = if shield then -15 + k * 3.33 else -24 + k * 5.33
		local spikeAt = if shield then L(x, 25.5, -25.8) else L(x, 30 - math.abs(x) * 0.35, -31)
		local sp: BasePart
		if spikeT and spikeT:IsA("MeshPart") then
			sp = spikeT:Clone()
			sp.Name = "Spike"
			sp.Anchored = true
			sp.CFrame = spikeAt * CFrame.Angles(math.rad(-35), 0, math.rad(-x * 1.2)) * CFrame.new(0, 1.1, 0)
			sp.Color = Color3.fromRGB(255, 90, 180)
			sp.Material = Enum.Material.Neon
			sp.Parent = model
		else
			sp = block(
				model,
				"Spike",
				Vector3.new(1.6, 1.6, 1.6),
				spikeAt * CFrame.Angles(math.rad(45), 0, math.rad(45)),
				Color3.fromRGB(255, 90, 180),
				Enum.Material.Neon
			)
		end
		sp.Transparency = 1
		sp.CanCollide = false
		sp.CanQuery = false
		table.insert(spikes, sp)
	end
	local eyes: { BasePart } = {}
	local eyeY, eyeZ = 26, -32
	if shield then
		eyeY, eyeZ = 22, -30.2 -- on the dome's front face, between two ribs
	end
	for _, side in { -1, 1 } do
		local eye = ball(model, "GooglyEye", 5, (L(side * 7, eyeY, eyeZ)).Position, Color3.new(1, 1, 1))
		local pupil = ball(model, "GooglyPupil", 2.4, (L(side * 7, eyeY - 0.6, eyeZ - 2.2)).Position, Color3.fromRGB(20, 20, 30))
		for _, p in { eye, pupil } do
			p.Transparency = 1
			p.CanCollide = false
			p.CanQuery = false
			table.insert(eyes, p)
		end
	end

	-- Bubble tanks (decor)
	for _, side in { -1, 1 } do
		local tank = disc(model, "BubbleTank", 10, 5, L(side * 21, 5.2, 25), Color3.fromRGB(150, 220, 255), Enum.Material.Glass)
		tank.Transparency = 0.45
		make("ParticleEmitter", {
			Texture = "rbxasset://textures/particles/sparkles_main.dds",
			Rate = 3,
			Lifetime = NumberRange.new(2, 3),
			Speed = NumberRange.new(2, 3),
			Size = NumberSequence.new(0.4),
			Color = ColorSequence.new(Color3.fromRGB(220, 250, 255)),
			EmissionDirection = Enum.NormalId.Right, -- cylinder is rotated: +X is world up
			SpreadAngle = Vector2.new(10, 10),
		}, tank)
	end

	-- Phase 4 art (ServerStorage.Art.LabInterior, asset 78860870224016): candy frames on the bubble
	-- tanks with beads bobbing inside, and a gold rim + three floating candy coins over the collect
	-- plate (AnimController spins/bobs them and pops them up on every collect).
	local interior = ServerStorage:FindFirstChild("Art") and ServerStorage.Art:FindFirstChild("LabInterior")
	local function interiorMesh(name: string, icf: CFrame, color: Color3, material: Enum.Material?): MeshPart?
		local t = interior and interior:FindFirstChild(name)
		if not (t and t:IsA("MeshPart")) then
			return nil
		end
		local p = t:Clone()
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CFrame = icf
		p.Color = color
		p.Material = material or Enum.Material.SmoothPlastic
		p.Parent = model
		return p
	end
	local TANK_BEADS = {
		Color3.fromRGB(255, 120, 180),
		Color3.fromRGB(120, 210, 255),
		Color3.fromRGB(255, 215, 90),
		Color3.fromRGB(140, 235, 150),
		Color3.fromRGB(195, 145, 255),
	}
	for _, side in { -1, 1 } do
		if interiorMesh("TankFrame", L(side * 21, 6.2, 25), Color3.fromRGB(255, 150, 210)) then
			for k = 1, 5 do
				local b = ball(model, "TankBead", 1.1, (L(side * 21 + math.cos(k * 1.3) * 1.1, 1.4 + k * 1.6, 25 + math.sin(k * 1.3) * 1.1)).Position, TANK_BEADS[k])
				b.CanCollide = false
				b.CanQuery = false
				b.CanTouch = false
				b.CastShadow = false
			end
		end
	end
	if interiorMesh("CoinRim", L(14, 0.74, -22), Color3.fromRGB(255, 200, 70), Enum.Material.Metal) then
		for k = 1, 3 do
			local coin = interiorMesh("CandyCoin", L(14 + (k - 2) * 1.5, 3.1 + (k % 2) * 0.6, -22), Color3.fromRGB(255, 205, 70), Enum.Material.Metal)
			if coin then
				coin.Name = "PlateCoin"
			end
		end
	end

	model.WorldPivot = cf
	model.Parent = parent

	return {
		index = index,
		model = model,
		cframe = cf,
		ownerId = nil,
		pads = pads,
		padPeps = {},
		collectPlate = plate,
		collectLabel = collectLabel,
		membrane = membrane,
		membraneDeco = { spikes = spikes, eyes = eyes, guard = nil },
		trapPart = trap,
		signLabel = signLabel,
		alertLabel = alertLabel,
		themeParts = theme,
		lockedUntil = 0,
		cooldownUntil = 0,
		evolving = false,
		floorParts = floorParts,
		lifts = lifts,
		liftConsoles = liftConsoles,
		shield = shield,
	}
end

function WorldService.init(_services)
	setupCollisionGroups()
	setupLighting()

	for _, name in { "Baseplate", "SpawnLocation" } do
		local old = Workspace:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end

	local world = Instance.new("Folder")
	world.Name = "World"
	world.Parent = Workspace
	local cream = Color3.fromRGB(255, 244, 230)

	-- Ground: plaza, goo moats, Lab ring
	block(world, "Plaza", Vector3.new(304, 8, 112), CFrame.new(0, -4, 0), cream)
	for _, z in { -20, 20 } do
		block(world, "Stripe", Vector3.new(304, 0.1, 4), CFrame.new(0, 0.05, z), Color3.fromRGB(255, 220, 235))
	end
	for _, s in { 1, -1 } do
		local goo = block(world, "Goo", Vector3.new(304, 2, 14), CFrame.new(0, -6, s * 63), Color3.fromRGB(150, 230, 90))
		goo.Material = Enum.Material.Glass
		goo.Transparency = 0.15
		-- bubbles that swell and pop on the goo surface (AnimController loops them)
		for k = 1, 18 do
			local b = ball(
				world,
				"GooBubble",
				1,
				Vector3.new(-148 + (k - 0.5) * (296 / 18) + math.sin(k * 7.3) * 4, -5.1, s * 63 + math.cos(k * 3.1) * 5),
				Color3.fromRGB(190, 255, 150),
				Enum.Material.Glass
			)
			b.Transparency = 0.25
			b.CastShadow = false
			visualOnly(b)
		end
		tagTrap(goo, "goo")
		block(world, "LabRing", Vector3.new(304, 8, 72), CFrame.new(0, -4, s * 106), Color3.fromRGB(250, 236, 245))
	end
	for _, w in
		{
			{ Vector3.new(2, 80, 290), CFrame.new(-153, 40, 0) },
			{ Vector3.new(2, 80, 290), CFrame.new(153, 40, 0) },
			{ Vector3.new(310, 80, 2), CFrame.new(0, 40, 143) },
			{ Vector3.new(310, 80, 2), CFrame.new(0, 40, -143) },
		}
	do
		local wall = block(world, "Border", w[1], w[2], Color3.new(1, 1, 1))
		wall.Transparency = 1
	end

	-- Spawn: right next to the belt so the first Grab is < 20 s away
	local spawn = make("SpawnLocation", {
		Name = "PlazaSpawn",
		Size = Vector3.new(12, 1, 12),
		CFrame = CFrame.new(0, 0.5, -14),
		Anchored = true,
		Neutral = true,
		Duration = 0,
		Color = Color3.fromRGB(255, 180, 220),
		Material = Enum.Material.SmoothPlastic,
		TopSurface = SMOOTH,
	}, world)
	spawn:SetAttribute("Kind", "spawn")
	-- Phase 4 art (ServerStorage.Art.Plaza2, asset 123038197459282): a flower medallion on the spawn pad
	-- (turns slowly), candy rollers on the belt (spin), and carts under the party poppers.
	local medallion = artClone("Plaza2", "SpawnMedallion")
	if medallion then
		medallion.Name = "SpawnMedallion"
		medallion.Size = Vector3.new(11.6, 0.42, 11.6)
		medallion.CFrame = CFrame.new(0, 1.21, -14)
		medallion.Color = Color3.fromRGB(255, 205, 230)
		visualOnly(medallion)
		medallion.Parent = world
	end

	-- Belt + Bead Pool
	local beltBed = block(world, "Belt", Vector3.new(172, 2, 9), CFrame.new(0, 0.5, 0), Color3.fromRGB(90, 85, 110))
	local beltRails: { BasePart } = {}
	for _, z in { -4.8, 4.8 } do
		table.insert(beltRails, block(world, "BeltRail", Vector3.new(172, 1.2, 0.6), CFrame.new(0, 2.1, z), Color3.fromRGB(255, 140, 200)))
	end
	-- Art.Belt (asset 126658296151401): a candy conveyor. The bed and the plank rails keep doing
	-- the collision; what you see is a chevron tread scrolling toward the Bead Pool at the Peps'
	-- speed (a Beam, so it costs no script), twisted-licorice ropes on bead posts, a scalloped
	-- apron down each side, a drum at each end, candy cogs turning along the apron and two candy
	-- arches to ride under (AnimController spins the cogs and drums).
	local candyBelt = false
	local railProbe = artClone("Belt", "BeltRail")
	if railProbe then
		railProbe:Destroy()
		candyBelt = true
		beltBed.Color = Color3.fromRGB(92, 74, 128)
		for _, rail in beltRails do
			rail.Transparency = 1
		end
		local SEG = 8.6 -- every belt mesh is one segment long; 20 of them make the 172-stud belt
		local flat = CFrame.Angles(math.rad(90), 0, 0) -- lays the Beam's ribbon flat on the bed
		local treadFrom = make("Attachment", { Name = "TreadFrom", CFrame = CFrame.new(-86, 1.04, 0) * flat }, beltBed)
		local treadTo = make("Attachment", { Name = "TreadTo", CFrame = CFrame.new(86, 1.04, 0) * flat }, beltBed)
		make("Beam", {
			Name = "Tread",
			-- a Beam's texture runs from Attachment0 to Attachment1 (Roblox docs), so the Ribosome end
			-- goes first; laid this way the chevrons also point at the Bead Pool (checked in Studio)
			Attachment0 = treadFrom,
			Attachment1 = treadTo,
			Width0 = 8.7,
			Width1 = 8.7,
			FaceCamera = false,
			Segments = 1,
			Texture = "rbxassetid://116333163207910", -- art/fx/belt_tread_b.png
			TextureMode = Enum.TextureMode.Wrap,
			TextureLength = SEG,
			TextureSpeed = 7 / SEG, -- GameConfig.Belt.speed studs per second
			Transparency = NumberSequence.new(0),
			LightEmission = 0,
			LightInfluence = 1,
		}, beltBed)
		local function beltPiece(name: string, cf: CFrame, color: Color3): MeshPart?
			local p = artClone("Belt", name)
			if p then
				p.CFrame = cf
				p.Color = color
				p.Material = Enum.Material.SmoothPlastic
				visualOnly(p)
				p.Parent = world
			end
			return p
		end
		for i = 0, 19 do
			local x = -86 + (i + 0.5) * SEG
			for _, side in { -1, 1 } do
				local rope = beltPiece("BeltRail", CFrame.new(x, 2.29, side * 4.8), Color3.fromRGB(255, 110, 180))
				if rope then
					rope.Name = "BeltRope"
				end
				beltPiece("BeltApron", CFrame.new(x, 0.87, side * 4.74), Color3.fromRGB(255, 175, 218))
			end
		end
		for _, x in { -86, 86 } do
			beltPiece("BeltDrum", CFrame.new(x, 0.5, 0), Color3.fromRGB(215, 200, 255))
		end
		for k = 1, 6 do
			local x = -86 + (3 * k - 1) * SEG
			for _, side in { -1, 1 } do
				-- the cog's hub is on its local -Z, so the far side is turned round to face outward
				local turn = CFrame.Angles(0, if side == 1 then math.pi else 0, 0)
				local gear = beltPiece("BeltGear", CFrame.new(x, 0.95, side * 5.2) * turn, if k % 2 == 0 then Color3.fromRGB(255, 205, 90) else Color3.fromRGB(140, 235, 170))
				if gear then
					gear:SetAttribute("Spin", side * 1.2)
				end
			end
		end
		for i, x in { -43, 43 } do
			for j, color in { if i == 1 then Color3.fromRGB(120, 210, 255) else Color3.fromRGB(255, 215, 90), Color3.new(1, 1, 1) } do
				local arch = artClone("Plaza", "ArchBand")
				if arch then
					local k = 1 - (j - 1) * 0.14
					arch.Name = "BeltArch"
					arch.Size = Vector3.new(13.4 * k, 7.6 * k, 0.9)
					arch.CFrame = CFrame.new(x, 1.2 + 3.8 * k, 0) * CFrame.Angles(0, math.rad(90), 0)
					arch.Color = color
					visualOnly(arch)
					arch.Parent = world
				end
			end
		end
	end
	for x = -80, if candyBelt then -81 else 80, 8 do -- the old rollers only when there is no tread
		local roller = artClone("Plaza2", "BeltRoller")
		if roller then
			roller.Name = "Roller"
			roller.CFrame = CFrame.new(x, 1.45, 0)
			roller.Color = Color3.fromRGB(255, 170, 215)
			visualOnly(roller)
			roller.Parent = world
		else
			block(world, "Roller", Vector3.new(0.5, 0.1, 8.6), CFrame.new(x, 1.55, 0), Color3.fromRGB(120, 115, 145))
		end
	end
	local pool = block(world, "BeadPool", Vector3.new(8, 4, 12), CFrame.new(92, 2, 0), Color3.fromRGB(110, 220, 210))
	billboard(pool, "🔵 Bead Pool", 4, UDim2.fromOffset(160, 40), 80)
	-- Phase 4 art: a scalloped candy dish full of goo (ServerStorage.Art.Plaza, asset 113193808153235);
	-- the block stays as the billboard anchor and collision.
	local plazaArt = ServerStorage:FindFirstChild("Art") and ServerStorage.Art:FindFirstChild("Plaza")
	local bowlT = plazaArt and plazaArt:FindFirstChild("CandyBowl")
	local gooT = plazaArt and plazaArt:FindFirstChild("BowlGoo")
	if bowlT and gooT then
		local bowl = bowlT:Clone()
		bowl.CFrame = CFrame.new(92, 2.2, 0)
		bowl.Color = Color3.fromRGB(255, 200, 230)
		bowl.Parent = world
		local goo = gooT:Clone()
		goo.CFrame = CFrame.new(92, 3.35, 0.18)
		goo.Color = Color3.fromRGB(110, 220, 210)
		goo.Material = Enum.Material.Glass
		goo.Transparency = 0.2
		goo.Parent = world
		pool.Transparency = 1
	end

	-- Ribosome (hero asset placeholder): big + small subunit, googly eyes, lips that burp
	local ribo = Instance.new("Model")
	ribo.Name = "Ribosome"
	-- Phase 4 art: lumpy Blender meshes (ServerStorage.Art.Ribosome, asset 105179348689535).
	-- Falls back to the greybox balls if the template is missing.
	local artFolder = ServerStorage:FindFirstChild("Art")
	local riboArt = artFolder and artFolder:FindFirstChild("Ribosome")
	local function subunit(name: string, diameter: number, ballPos: Vector3, meshPos: Vector3, color: Color3)
		local template = riboArt and riboArt:FindFirstChild(name)
		if template and template:IsA("MeshPart") then
			local p = template:Clone()
			p.Anchored = true
			p.Color = color
			p.CFrame = CFrame.new(meshPos)
			p.Parent = ribo
		else
			ball(ribo, name, diameter, ballPos, color)
		end
	end
	-- Art.Ribo2 (asset 71046168625666): the Ribosome as a wind-up candy creature. A smooth gumdrop
	-- body and a round-eared head keep the two subunits (and their names, for AnimController), plus
	-- a frilly collar, a belt that carries the siren lights, stubby arms, feet, a name badge and a
	-- wind-up key on its back. Offsets are each mesh's centre from the middle of its base; the kit
	-- faces the other way round, hence the half turn. Old lumpy subunits remain as the fallback.
	local ribo2 = artFolder and artFolder:FindFirstChild("Ribo2")
	local function ribo2Mesh(name: string, offset: Vector3, color: Color3, extra: CFrame?): MeshPart?
		local template = ribo2 and ribo2:FindFirstChild(name)
		if not (template and template:IsA("MeshPart")) then
			return nil
		end
		local p = template:Clone()
		p.Anchored = true
		p.Color = color
		p.Material = Enum.Material.SmoothPlastic
		p.CFrame = CFrame.new(Vector3.new(-104, 0, 0) + offset) * CFrame.Angles(0, math.pi, 0) * (extra or CFrame.identity)
		p.Parent = ribo
		return p
	end
	local bodyPink = Color3.fromRGB(240, 90, 170)
	local newRibo = ribo2Mesh("LargeSubunit", Vector3.new(0, 11.75, 0), bodyPink) ~= nil
	if newRibo then
		ribo2Mesh("SmallSubunit", Vector3.new(2, 28.1, 0), Color3.fromRGB(170, 110, 255))
		for _, d in
			{
				{ "RiboCollar", Vector3.new(0, 21.45, 0), Color3.fromRGB(255, 248, 238) },
				{ "RiboBelt", Vector3.new(0, 14, 0), Color3.fromRGB(255, 200, 230) },
				{ "RiboArm", Vector3.new(7.74, 9.5, -13.35), bodyPink },
				{ "RiboArm", Vector3.new(7.74, 9.5, 13.35), bodyPink, CFrame.Angles(math.pi, 0, 0) }, -- the same arm turned over
				{ "RiboFeet", Vector3.new(11, 1.3, 0), Color3.fromRGB(150, 90, 225) },
				{ "RiboBadge", Vector3.new(11.32, 18, 0), Color3.fromRGB(255, 205, 90) },
				{ "RiboKey", Vector3.new(-17.06, 13, 0), Color3.fromRGB(255, 205, 90) }, -- AnimController winds it
			}
		do
			local p = ribo2Mesh(d[1] :: string, d[2] :: Vector3, d[3] :: Color3, d[4] :: CFrame?)
			if p then
				visualOnly(p)
			end
		end
	else
		subunit("LargeSubunit", 26, Vector3.new(-104, 13, 0), Vector3.new(-104, 11.4, 0), bodyPink)
		subunit("SmallSubunit", 16, Vector3.new(-102, 27, 0), Vector3.new(-102, 26, 0), Color3.fromRGB(170, 110, 255))
	end
	-- Face. Phase 4 art (ServerStorage.Art.RibosomeFace, asset 107258553297988): puffy lips, a mouth with a
	-- tongue, and eyes with iris + pupil + sparkle that the client aims at each player and blinks
	-- (AnimController). Falls back to the greybox face.
	local faceArt = artFolder and artFolder:FindFirstChild("RibosomeFace")
	local function face(name: string, cf: CFrame, color: Color3): MeshPart?
		local t = faceArt and faceArt:FindFirstChild(name)
		if not (t and t:IsA("MeshPart")) then
			return nil
		end
		local p = t:Clone()
		p.Anchored = true
		p.CFrame = cf
		p.Color = color
		p.Parent = ribo
		return p
	end
	local front = Vector3.new(1, 0, 0) -- the Ribosome faces +X, down the belt
	for _, side in { -1, 1 } do
		local eyeC = Vector3.new(-95, 29, side * 4)
		ball(ribo, "Eye", 5, eyeC, Color3.new(1, 1, 1)):SetAttribute("EyeCenter", eyeC)
		local iris = face("Iris", CFrame.lookAt(eyeC + front * 2.25, eyeC + front * 10), Color3.fromRGB(150, 80, 230))
		if iris then
			iris:SetAttribute("EyeCenter", eyeC)
			ball(ribo, "Pupil", 1.25, eyeC + front * 2.5, Color3.fromRGB(20, 15, 30)):SetAttribute("EyeCenter", eyeC)
			local sparkle = ball(ribo, "Sparkle", 0.5, eyeC + front * 2.95 + Vector3.new(0, 0.3, -0.25), Color3.new(1, 1, 1), Enum.Material.Neon)
			sparkle:SetAttribute("EyeCenter", eyeC)
		else
			ball(ribo, "Pupil", 2.4, Vector3.new(-92.9, 29, side * 4), Color3.fromRGB(20, 20, 30))
		end
	end
	local mouth = block(ribo, "Mouth", Vector3.new(4, 8, 8), CFrame.new(-90, 4, 0), Color3.fromRGB(60, 20, 50))
	mouth.Shape = Enum.PartType.Cylinder
	local lipColor = Color3.fromRGB(255, 120, 190)
	local upper = face("PuffyLip", CFrame.new(-89.5, 8.0, 0), lipColor)
	if upper then
		upper.Name = "UpperLip"
		WorldService.ribosome.upperLip = upper -- RibosomeService chomps this on every spawn
		local lower = face("PuffyLip", CFrame.new(-89.5, 1.1, 0) * CFrame.Angles(math.pi, 0, 0), lipColor) :: MeshPart
		lower.Name = "LowerLip"
		if face("MouthCavity", CFrame.new(-90.5, 4.5, 0), Color3.fromRGB(70, 20, 60)) then
			mouth.Transparency = 1
			face("Tongue", CFrame.new(-89.6, 2.6, 0), Color3.fromRGB(255, 110, 150))
		end
	else
		WorldService.ribosome.upperLip = block(ribo, "UpperLip", Vector3.new(5, 1.6, 10), CFrame.new(-89.5, 8.2, 0), lipColor)
		block(ribo, "LowerLip", Vector3.new(5, 1.6, 10), CFrame.new(-89.5, 0.8, 0), lipColor)
	end
	for k = 0, 7 do
		local a = k / 8 * math.pi * 2
		local light =
			ball(ribo, "SirenLight", 2.2, Vector3.new(-104 + math.cos(a) * 13.2, 14, math.sin(a) * 13.2), Color3.fromRGB(255, 255, 255), Enum.Material.Neon)
		table.insert(WorldService.ribosome.lights, light)
	end
	-- the name plate: inside the gold badge on the new body, a plank on the old one
	local riboSign = if newRibo
		then block(ribo, "Sign", Vector3.new(0.2, 3.7, 13.2), CFrame.new(-91.9, 18, 0), Color3.fromRGB(255, 250, 240))
		else block(ribo, "Sign", Vector3.new(1, 4, 20), CFrame.new(-90.5, 18, 0), Color3.new(1, 1, 1))
	surfaceText(riboSign, Enum.NormalId.Right, "RIBOSOME", Color3.fromRGB(200, 60, 140))
	ribo.Parent = world

	-- Burp lever: makes the Ribosome burp out a Pep right now
	block(world, "LeverBase", Vector3.new(2.4, 2, 2.4), CFrame.new(-82, 1, -9), Color3.fromRGB(110, 90, 140))
	-- Phase 4 art: a twisted candy stick + peppermint knob (ServerStorage.Art.LabInterior). Same names,
	-- so AnimController's yank and the prompt/billboard below work unchanged.
	local leverCf = CFrame.new(-82, 4, -9) * CFrame.Angles(0, 0, math.rad(-20))
	local leverArt = artFolder and artFolder:FindFirstChild("LabInterior")
	local stickT = leverArt and leverArt:FindFirstChild("LeverStick")
	local knobT = leverArt and leverArt:FindFirstChild("KnobBall")
	local handle: BasePart
	if stickT and knobT and stickT:IsA("MeshPart") and knobT:IsA("MeshPart") then
		handle = stickT:Clone()
		handle.Name = "LeverHandle"
		handle.Anchored = true
		handle.CFrame = leverCf
		handle.Color = Color3.fromRGB(240, 70, 90)
		handle.Parent = world
		local knob = knobT:Clone()
		knob.Name = "LeverKnob"
		knob.Anchored = true
		knob.CFrame = leverCf * CFrame.new(0, 2.3, 0)
		knob.Color = Color3.fromRGB(255, 245, 250)
		knob.Parent = world
	else
		handle = block(world, "LeverHandle", Vector3.new(0.6, 4, 0.6), leverCf, Color3.fromRGB(240, 70, 90))
		ball(world, "LeverKnob", 1.4, (handle.CFrame * CFrame.new(0, 2, 0)).Position, Color3.fromRGB(255, 80, 100))
	end
	billboard(handle, "PULL ME!", 4, UDim2.fromOffset(120, 34), 50)
	WorldService.lever = make("ProximityPrompt", {
		ActionText = "Burp!",
		ObjectText = "Ribosome",
		MaxActivationDistance = 10,
		RequiresLineOfSight = false,
		HoldDuration = 0,
	}, handle)

	-- Big screen (rare call-outs, discoveries). Two faces so both sides of the plaza can read it.
	local screen = block(world, "BigScreen", Vector3.new(40, 11, 1), CFrame.new(0, 26, 0), Color3.fromRGB(40, 30, 60))
	screen.CanCollide = false
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local l = surfaceText(screen, face, "STEAL A PEPTIDE", Color3.fromRGB(255, 230, 120), 20)
		table.insert(WorldService.screenLabels, l)
	end
	-- Phase 4 art: candy bezel + marquee bulbs on both faces (ServerStorage.Art.Landmark,
	-- asset 87605598361011). AnimController runs a chase pattern through the bulbs.
	local landmarkArt = artFolder and artFolder:FindFirstChild("Landmark")
	local function landmark(name: string, cf: CFrame, color: Color3): MeshPart?
		local t = landmarkArt and landmarkArt:FindFirstChild(name)
		if not (t and t:IsA("MeshPart")) then
			return nil
		end
		local p = t:Clone()
		p.Anchored = true
		p.CanCollide = false
		p.CFrame = cf
		p.Color = color
		p.Parent = world
		return p
	end
	if landmark("ScreenBezel", screen.CFrame, Color3.fromRGB(255, 120, 190)) then
		local bulbs = Instance.new("Folder")
		bulbs.Name = "Marquee"
		local n = 0
		local W, H = 41.3, 12.3
		local function line(from: Vector2, to: Vector2, count: number)
			for k = 0, count - 1 do
				local p2 = from:Lerp(to, k / count)
				for _, z in { -0.85, 0.85 } do
					n += 1
					local b = make("Part", {
						Name = "MarqueeBulb",
						Shape = Enum.PartType.Ball,
						Size = Vector3.one * 0.7,
						CFrame = screen.CFrame * CFrame.new(p2.X, p2.Y, z),
						Color = Color3.fromRGB(255, 240, 200),
						Material = Enum.Material.Neon,
						Anchored = true,
						CanCollide = false,
						CanQuery = false,
						CanTouch = false,
						CastShadow = false,
					}, bulbs)
					b:SetAttribute("BulbIndex", math.ceil(n / 2))
				end
			end
		end
		line(Vector2.new(-W / 2, H / 2), Vector2.new(W / 2, H / 2), 16)
		line(Vector2.new(W / 2, H / 2), Vector2.new(W / 2, -H / 2), 5)
		line(Vector2.new(W / 2, -H / 2), Vector2.new(-W / 2, -H / 2), 16)
		line(Vector2.new(-W / 2, -H / 2), Vector2.new(-W / 2, H / 2), 5)
		bulbs.Parent = world
	end

	-- Folding Chamber. Phase 4 art: Blender meshes (ServerStorage.Art.Chamber, asset 99582888135233),
	-- with the greybox disc + ball as fallback when the template is missing.
	local chamberArt = artFolder and artFolder:FindFirstChild("Chamber")
	local function chamberMesh(name: string, cf: CFrame, color: Color3, material: Enum.Material?): MeshPart?
		local template = chamberArt and chamberArt:FindFirstChild(name)
		if not (template and template:IsA("MeshPart")) then
			return nil
		end
		local p = template:Clone()
		p.Anchored = true
		p.CFrame = cf
		p.Color = color
		p.Material = material or Enum.Material.SmoothPlastic
		p.Parent = world
		return p
	end
	local dome: BasePart
	local meshDome = chamberMesh("ChamberDome", CFrame.new(-50, 4.6, -36), Color3.fromRGB(150, 230, 255), Enum.Material.Glass)
	if meshDome and chamberMesh("ChamberBase", CFrame.new(-50, 0.5, -36), Color3.fromRGB(200, 240, 255)) then
		dome = meshDome
		local rim = chamberMesh("DomeRim", CFrame.new(-50, 1.3, -36), Color3.fromRGB(255, 150, 210)) :: MeshPart
		rim.CanCollide = false
	else
		if meshDome then
			meshDome:Destroy()
		end
		disc(world, "ChamberBase", 1, 26, CFrame.new(-50, 0.5, -36), Color3.fromRGB(200, 240, 255))
		dome = ball(world, "ChamberDome", 8, Vector3.new(-50, 4.5, -36), Color3.fromRGB(150, 230, 255), Enum.Material.Glass)
	end
	dome.Transparency = 0.55
	WorldService.chamber.dome = dome
	billboard(dome, "🌀 FOLDING CHAMBER\nBring 2 Peps!", 7, UDim2.fromOffset(240, 70), 90)
	for i, x in { -58, -42 } do
		local slot = block(
			world,
			"FoldSlot" .. i,
			Vector3.new(4.5, 0.25, 4.5),
			CFrame.new(x, 1.1, -36),
			if i == 1 then Color3.fromRGB(255, 120, 200) else Color3.fromRGB(120, 200, 255),
			Enum.Material.Neon
		)
		slot:SetAttribute("SlotIndex", i)
		local ring = chamberMesh("SlotRing", CFrame.new(x, 1.0, -36), slot.Color:Lerp(Color3.new(0, 0, 0), 0.1))
		if ring then
			ring.CanCollide = false
			ring.CanQuery = false
		end
		billboard(slot, "⬇️", 3, UDim2.fromOffset(60, 60), 50)
		table.insert(WorldService.chamber.slots, slot)
	end

	-- Rumor Board (faces the plaza, +Z)
	local boardPos = Vector3.new(50, 7, -44)
	local board = block(
		world,
		"RumorBoard",
		Vector3.new(22, 13, 1),
		CFrame.lookAt(boardPos, boardPos + Vector3.new(0, 0, 1)),
		Color3.fromRGB(120, 80, 50),
		Enum.Material.Wood
	)
	local bezel = landmark("BoardBezel", board.CFrame, Color3.fromRGB(255, 205, 150)) -- cookie-coloured frame
	if bezel then
		bezel.CanCollide = true
	end
	local gui =
		make("SurfaceGui", { Face = Enum.NormalId.Front, SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud, PixelsPerStud = 25, LightInfluence = 0 }, board)
	make("UIListLayout", { Padding = UDim.new(0, 8), HorizontalAlignment = Enum.HorizontalAlignment.Center }, gui)
	make("UIPadding", { PaddingTop = UDim.new(0, 12), PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }, gui)
	make(
		"TextLabel",
		{
			Size = UDim2.new(1, 0, 0, 60),
			BackgroundTransparency = 1,
			Text = "📌 RUMOR BOARD",
			TextScaled = true,
			Font = Enum.Font.FredokaOne,
			TextColor3 = Color3.fromRGB(255, 240, 200),
			LayoutOrder = 0,
		},
		gui
	)
	for i = 1, 4 do
		local line = make("TextLabel", {
			Size = UDim2.new(1, 0, 0, 52),
			BackgroundColor3 = Color3.fromRGB(255, 250, 225),
			Text = "...",
			TextScaled = true,
			Font = Enum.Font.FredokaOne,
			TextColor3 = Color3.fromRGB(80, 50, 30),
			LayoutOrder = i,
		}, gui)
		make("UICorner", { CornerRadius = UDim.new(0, 8) }, line)
		table.insert(WorldService.rumorLines, line)
	end

	-- Phase 4 art: toy + bridge visuals (ServerStorage.Art.Toys, asset 83962759246686). The trap parts
	-- stay as the touch volumes gameplay reads; the meshes only dress them (no collision, no touch).
	local toyArt = artFolder and artFolder:FindFirstChild("Toys")
	local function toyMesh(name: string, cf: CFrame, color: Color3, material: Enum.Material?): MeshPart?
		local template = toyArt and toyArt:FindFirstChild(name)
		if not (template and template:IsA("MeshPart")) then
			return nil
		end
		local p = template:Clone()
		p.Anchored = true
		p.CFrame = cf
		p.Color = color
		p.Material = material or Enum.Material.SmoothPlastic
		p.Parent = world
		return p
	end
	local function puddle(slab: BasePart, color: Color3)
		local goo = toyMesh("GooPuddle", CFrame.new(slab.Position.X, 0.125, slab.Position.Z), color, Enum.Material.Glass)
		if goo then
			goo.Size = Vector3.new(slab.Size.X * 1.08, 0.25, slab.Size.Z * 1.15)
			goo.Transparency = 0.15
			slab.Transparency = 1 -- still the touch volume
		end
	end

	-- Plaza traps (toys, not weapons)
	for _, p in { Vector3.new(-120, 0.3, -30), Vector3.new(120, 0.3, -30), Vector3.new(-120, 0.3, 30), Vector3.new(120, 0.3, 30) } do
		local pad = disc(world, "BouncePad", 0.6, 8, CFrame.new(p), Color3.fromRGB(190, 90, 255), Enum.Material.Neon)
		tagTrap(pad, "bounce")
		toyMesh("BounceRim", CFrame.new(p.X, 0.5, p.Z), Color3.fromRGB(255, 230, 248)) -- pale so the neon pad pops
	end
	for _, d in { { Vector3.new(70, 0.2, 8), Vector3.new(0, 0.1, 36) }, { Vector3.new(30, 0.2, 14), Vector3.new(100, 0.1, -38) } } do
		local slime = block(world, "Slime", d[1], CFrame.new(d[2]), Color3.fromRGB(120, 240, 140), Enum.Material.Glass)
		slime.Transparency = 0.2
		tagTrap(slime, "slime")
		puddle(slime, Color3.fromRGB(120, 240, 140))
	end
	for _, p in { Vector3.new(-100, 0.1, 36), Vector3.new(60, 0.1, -24) } do
		local gel = block(world, "StickyGel", Vector3.new(12, 0.2, 12), CFrame.new(p), Color3.fromRGB(255, 220, 80), Enum.Material.Glass)
		gel.Transparency = 0.15
		tagTrap(gel, "sticky")
		puddle(gel, Color3.fromRGB(255, 220, 80))
	end
	for _, c in { { Vector3.new(132, 2, 20), Vector3.new(-1, 0, 0) }, { Vector3.new(-132, 2, -22), Vector3.new(1, 0, 0) } } do
		local barrel = block(
			world,
			"ConfettiCannon",
			Vector3.new(6, 3, 3),
			CFrame.lookAt(c[1], c[1] + c[2]) * CFrame.Angles(0, math.rad(90), 0),
			Color3.fromRGB(255, 120, 80)
		)
		barrel.Shape = Enum.PartType.Cylinder
		-- party popper look: the cone's mouth points along the barrel's +X (= the firing direction)
		if toyMesh("PopperCone", barrel.CFrame, Color3.fromRGB(255, 205, 90)) then
			toyMesh("PopperStripes", barrel.CFrame * CFrame.new(-0.081, 0.039, -0.085), Color3.fromRGB(255, 100, 170))
			barrel.Transparency = 1
		end
		local cart = artClone("Plaza2", "PopperCart")
		if cart then
			cart.Name = "CannonBase"
			cart.Size = Vector3.new(4, 1.2, 3.26)
			cart.CFrame = CFrame.new(c[1].X, 0.6, c[1].Z)
			cart.Color = Color3.fromRGB(255, 150, 210)
			cart.Parent = world
		else
			block(world, "CannonBase", Vector3.new(4, 1, 4), CFrame.new(c[1] - Vector3.new(0, 1.5, 0)), Color3.fromRGB(110, 90, 140))
		end
		table.insert(WorldService.cannons, { pos = c[1] + c[2] * 3, dir = c[2], part = barrel })
	end

	-- Labs + bridges
	local labs = Instance.new("Folder")
	labs.Name = "Labs"
	labs.Parent = world
	local xs = { -96, -32, 32, 96 }
	for i = 1, 8 do
		local side = if i <= 4 then 1 else -1
		local x = xs[((i - 1) % 4) + 1]
		local center = Vector3.new(x, 0, side * 100)
		local cf = CFrame.lookAt(center, Vector3.new(x, 0, 0))
		table.insert(WorldService.plots, buildPlot(i, cf, labs))
		-- wafer-cookie deck (box collision, same footprint as the greybox block) + licorice rails
		local deck = toyMesh("WaferDeck", CFrame.new(x, -0.5, side * 63), Color3.fromRGB(240, 200, 150))
		if deck then
			deck.Name = "Bridge"
			for _, rx in { -5.6, 5.6 } do
				toyMesh("BridgeRail", CFrame.new(x + rx, 1.435, side * 63), Color3.fromRGB(255, 90, 140))
			end
		else
			block(world, "Bridge", Vector3.new(12, 1, 14), CFrame.new(x, -0.5, side * 63), Color3.fromRGB(255, 190, 215))
		end
	end
end

return WorldService
