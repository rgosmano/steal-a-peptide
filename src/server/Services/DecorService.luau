--!strict
-- DecorService: turns the greybox into a candy-lab. Everything is still built from parts in code
-- (no uploads, rebuilds identically), kept low-poly and mobile-friendly:
--   plaza: pink clouds, candy-cane lamp posts, lollipop trees + gumdrop bushes, spawn arch,
--          benches, belt chevrons, a livelier Ribosome, floating beads in the Bead Pool,
--          glowing posts around the Folding Chamber.
--   Labs:  corner pillars with caps, windows, neon door frame + welcome mat, wall band,
--          hanging lamps, pad rims, door planters. Lab pieces join the Lab's theme colors, so
--          Evolve re-themes them too.
-- Theme safety (CLAUDE.md rule 1): beads, candy and bubbles only — no vials/beakers/syringes.
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local DecorService = {}
local S: any

local VERTICAL = CFrame.Angles(0, 0, math.rad(90))
local CANDY = {
	Color3.fromRGB(255, 120, 180),
	Color3.fromRGB(120, 210, 255),
	Color3.fromRGB(255, 215, 90),
	Color3.fromRGB(140, 235, 150),
	Color3.fromRGB(195, 145, 255),
	Color3.fromRGB(255, 165, 110),
}

function DecorService.init(services)
	S = services
end

local function part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		p.Shape = shape
	end
	p.Parent = parent
	return p
end

local function ball(parent: Instance, name: string, d: number, pos: Vector3, color: Color3, material: Enum.Material?): Part
	return part(parent, name, Vector3.one * d, CFrame.new(pos), color, material, Enum.PartType.Ball)
end

local function cyl(parent: Instance, name: string, length: number, d: number, cf: CFrame, color: Color3, material: Enum.Material?): Part
	return part(parent, name, Vector3.new(length, d, d), cf * VERTICAL, color, material, Enum.PartType.Cylinder)
end

local function noCollide(p: BasePart)
	p.CanCollide = false
	p.CanQuery = false
	p.CastShadow = false
end

-- Phase 4 art: Blender meshes in ServerStorage.Art.<kit>
--   Candy = asset 75685375899684 (lollipop, swirl, gumdrop, cane stripe)
--   Lab   = asset 106694586386243 (pillar, pillar cap, frosting drip, planter pot)
--   Plaza = asset 113193808153235 (candy bowl, rainbow band, macaron, cloud, balloon)
--   Garden = asset 73927404739441 (rock-candy crystals, gumdrop mushroom cap + stem)
--   LabWall = asset 83230676069375 (candy window frame, flower box)
--   Fair   = asset 85570273923885 (fountain, cupcake, gumball machine, lantern, bunting, pendant
--            shade, door mat, twisted column, puffy star)
-- Returns nil when the template is missing so callers fall back to the greybox parts.
local function artMesh(kitName: string, parent: Instance, name: string, cf: CFrame, color: Color3, material: Enum.Material?): MeshPart?
	local art = ServerStorage:FindFirstChild("Art")
	local kit = art and art:FindFirstChild(kitName)
	local template = kit and kit:FindFirstChild(name)
	if not (template and template:IsA("MeshPart")) then
		return nil
	end
	local p = template:Clone()
	p.Anchored = true
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Parent = parent
	return p
end

local function candyMesh(parent: Instance, name: string, cf: CFrame, color: Color3, material: Enum.Material?): MeshPart?
	return artMesh("Candy", parent, name, cf, color, material)
end

-- ---------- plaza ----------

local function lampPost(parent: Instance, pos: Vector3, lit: boolean)
	local stripe = candyMesh(parent, "CaneStripe", CFrame.new(pos + Vector3.new(0, 4.4, 0)), Color3.fromRGB(255, 90, 130))
	if stripe then
		cyl(parent, "Post", 8.8, 0.9, CFrame.new(pos + Vector3.new(0, 4.4, 0)), Color3.new(1, 1, 1))
	else
		for k = 0, 3 do
			cyl(parent, "Post", 2.2, 0.9, CFrame.new(pos + Vector3.new(0, 1.1 + k * 2.2, 0)), if k % 2 == 0 then Color3.new(1, 1, 1) else Color3.fromRGB(255, 90, 130))
		end
	end
	local lamp = ball(parent, "Lamp", 2.2, pos + Vector3.new(0, 9.6, 0), Color3.fromRGB(255, 245, 210), Enum.Material.Neon)
	noCollide(lamp)
	-- Art.Fair: the globe sits in a candy lantern (ribbed cage + scalloped cap with a finial)
	local cage = artMesh("Fair", parent, "LanternCage", CFrame.new(pos + Vector3.new(0, 9.23, 0)), Color3.fromRGB(255, 250, 240))
	if cage then
		noCollide(cage)
		local cap = artMesh("Fair", parent, "LanternCap", CFrame.new(pos + Vector3.new(0, 11.66, 0)), Color3.fromRGB(255, 120, 180))
		if cap then
			noCollide(cap)
		end
	end
	if lit then
		local light = Instance.new("PointLight")
		light.Range = 18
		light.Brightness = 1.4
		light.Color = Color3.fromRGB(255, 225, 200)
		light.Parent = lamp
	end
end

local function lollipopTree(parent: Instance, pos: Vector3, i: number)
	local color = CANDY[(i - 1) % #CANDY + 1]
	cyl(parent, "Trunk", 7, 1.2, CFrame.new(pos + Vector3.new(0, 3.5, 0)), Color3.fromRGB(255, 250, 240))
	local headCf = CFrame.new(pos + Vector3.new(0, 9.5, 0))
	local head = candyMesh(parent, "LollipopHead", headCf, color)
	if head then
		head.Name = "Candy"
		head.CanCollide = true
		head.CastShadow = true
		local swirl = candyMesh(parent, "LollipopSwirl", headCf, color:Lerp(Color3.new(1, 1, 1), 0.7))
		if swirl then
			swirl.Name = "Swirl"
		end
	else
		ball(parent, "Candy", 6.5, headCf.Position, color)
		local swirl = ball(parent, "Swirl", 4.2, pos + Vector3.new(0, 9.5, -1.4), color:Lerp(Color3.new(1, 1, 1), 0.55))
		noCollide(swirl)
	end
	-- gumdrop bushes at the base
	for k = 0, 2 do
		local a = k * 2.1 + i
		local gColor = CANDY[(i + k) % #CANDY + 1]
		local gPos = pos + Vector3.new(math.cos(a) * 2.2, 0, math.sin(a) * 2.2)
		local gum = candyMesh(parent, "Gumdrop", CFrame.new(gPos + Vector3.new(0, 0.75, 0)) * CFrame.Angles(0, a, 0), gColor, Enum.Material.Glass)
		if not gum then
			ball(parent, "Gumdrop", 1.8, gPos + Vector3.new(0, 0.7, 0), gColor).Material = Enum.Material.Glass
		end
	end
end

-- ---------- candy fair (Art.Fair = art/FairKit.glb) ----------
-- Every prop is assembled from single-colour meshes; the offsets are each mesh's bounding-box
-- centre in the Blender layout (prop base at the origin). The importer maps Blender (x, y, z) to
-- mesh-local (-x, z, y), checked in Studio. Nothing is built if the kit is missing.

local function fairMesh(parent: Instance, name: string, cf: CFrame, color: Color3, scale: number?, material: Enum.Material?): MeshPart?
	local p = artMesh("Fair", parent, name, cf, color, material)
	if p and scale then
		p.Size *= scale
	end
	return p
end

local function deco(p: MeshPart?, name: string?): MeshPart?
	if p then
		noCollide(p)
		if name then
			p.Name = name
		end
	end
	return p
end

local function group(parent: Instance, name: string): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

-- Three-tier candy fountain: scalloped basin, fluted stems, a star on top, droplets arcing down.
local function fountain(parent: Instance, pos: Vector3)
	local f = group(parent, "Fountain")
	local at = CFrame.new(pos)
	local pink, cream = Color3.fromRGB(255, 185, 215), Color3.fromRGB(255, 248, 238)
	local aqua = Color3.fromRGB(110, 220, 235)
	if not fairMesh(f, "FountainBasin", at * CFrame.new(0, 0.93, 0), pink) then
		f:Destroy()
		return
	end
	for _, d in { { 1.22, 1 }, { 6.13, 0.5 } } do -- pool in the basin, and a small one in the middle tier
		local w = fairMesh(f, "FountainWater", at * CFrame.new(0, d[1], 0), aqua, d[2], Enum.Material.Glass)
		if w then
			w.Transparency = 0.25
			w.Reflectance = 0.15
			noCollide(w)
		end
	end
	fairMesh(f, "FountainStem", at * CFrame.new(0, 2.95, 0), cream)
	fairMesh(f, "FountainTier", at * CFrame.new(0, 5.67, 0), Color3.fromRGB(200, 160, 255))
	deco(fairMesh(f, "FountainStem", at * CFrame.new(0, 6.725, 0), cream, 0.5))
	local top = deco(fairMesh(f, "FountainTier", at * CFrame.new(0, 8.135, 0), pink, 0.5))
	deco(fairMesh(f, "PearlRing", at * CFrame.new(0, 1.95, 0), Color3.new(1, 1, 1), 3.3))
	local star = deco(fairMesh(f, "PuffyStar", at * CFrame.new(0, 9.58, 0), Color3.fromRGB(255, 210, 70)), "FountainStar")
	if star then
		star.Reflectance = 0.15
	end
	if top then
		local nozzle = Instance.new("Attachment")
		nozzle.Position = Vector3.new(0, 0.6, 0)
		nozzle.Parent = top
		local drops = Instance.new("ParticleEmitter")
		drops.Name = "Droplets"
		drops.Rate = 26
		drops.Lifetime = NumberRange.new(0.95, 1.1)
		drops.Speed = NumberRange.new(8, 10)
		drops.SpreadAngle = Vector2.new(28, 28)
		drops.EmissionDirection = Enum.NormalId.Top
		drops.Acceleration = Vector3.new(0, -30, 0)
		drops.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0.2) })
		drops.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(0.8, 0.3), NumberSequenceKeypoint.new(1, 1) })
		drops.Color = ColorSequence.new(Color3.fromRGB(200, 245, 255))
		drops.LightEmission = 0.4
		drops.Parent = nozzle
	end
end

-- Giant cupcake: fluted wrapper, soft-serve swirl, pearl sprinkles, a cherry on top.
local function cupcake(parent: Instance, pos: Vector3, wrapper: Color3, frosting: Color3)
	local f = group(parent, "Cupcake")
	local at = CFrame.new(pos)
	if not fairMesh(f, "CupcakeWrapper", at * CFrame.new(0, 2, 0), wrapper, 1.6) then
		f:Destroy()
		return
	end
	fairMesh(f, "FrostingSwirl", at * CFrame.new(-0.14, 6.74, 0.19), frosting, 1.75)
	deco(fairMesh(f, "PearlRing", at * CFrame.new(0, 4, 0), Color3.fromRGB(255, 220, 110), 1.7))
	local cherry = deco(fairMesh(f, "Cherry", at * CFrame.new(0, 10.05, 0), Color3.fromRGB(240, 50, 80), 1.3))
	if cherry then
		cherry.Reflectance = 0.2
	end
	deco(fairMesh(f, "CherryStem", at * CFrame.new(-0.26, 11.19, 0), Color3.fromRGB(110, 190, 100), 1.3))
end

-- Gumball machine full of beads; `at` faces its star crank along +Z.
local function gumball(parent: Instance, at: CFrame, body: Color3)
	local f = group(parent, "GumballMachine")
	if not fairMesh(f, "GumballBase", at * CFrame.new(0, 2.1, 0), body) then
		f:Destroy()
		return
	end
	fairMesh(f, "GumballCap", at * CFrame.new(0, 8.83, 0), body)
	local globe = ball(f, "Globe", 4.6, (at * CFrame.new(0, 6.2, 0)).Position, Color3.fromRGB(225, 245, 255), Enum.Material.Glass)
	globe.Transparency = 0.55
	globe.Reflectance = 0.1
	globe.CastShadow = false
	for i, c in { { "BeadClusterA", -0.07, 5.76, -0.12 }, { "BeadClusterB", 0.45, 5.52, 0.24 }, { "BeadClusterC", -0.42, 5.73, 0.34 } } do
		deco(fairMesh(f, c[1] :: string, at * CFrame.new(c[2] :: number, c[3] :: number, c[4] :: number), CANDY[(i * 2 - 1) % #CANDY + 1]))
	end
	deco(fairMesh(f, "PuffyStar", at * CFrame.new(0, 3.69, 2.05), Color3.fromRGB(255, 215, 90), 0.55), "CrankStar")
end

-- Pennant bunting hung between two points at the same height (the mesh spans 32 studs on X).
local function bunting(parent: Instance, from: Vector3, to: Vector3, a: Color3, b: Color3)
	local mid = (from + to) / 2
	local span = (to - from).Magnitude
	local at = CFrame.lookAt(mid, to) * CFrame.Angles(0, math.rad(90), 0) -- local X runs along the strand
	local rope = deco(fairMesh(parent, "BuntingRope", at * CFrame.new(0, -1, 0), Color3.new(1, 1, 1)))
	if not rope then
		return
	end
	for _, d in { { "BuntingFlagsA", -1.97, a }, { "BuntingFlagsB", -2.23, b } } do
		local flags = deco(fairMesh(parent, d[1] :: string, at * CFrame.new(0, d[2] :: number, 0), d[3] :: Color3))
		if flags then
			flags.Size = Vector3.new(flags.Size.X * span / 32, flags.Size.Y, flags.Size.Z)
		end
	end
	rope.Size = Vector3.new(span, rope.Size.Y, rope.Size.Z)
end

local function buildFair(folder: Instance)
	local art = ServerStorage:FindFirstChild("Art")
	if not (art and art:FindFirstChild("Fair")) then
		return
	end
	local fair = group(folder, "Fair")
	-- north plaza: fountain between two giant cupcakes
	fountain(fair, Vector3.new(0, 0, 22))
	cupcake(fair, Vector3.new(-52, 0, 27), Color3.fromRGB(140, 205, 255), Color3.fromRGB(255, 190, 220))
	cupcake(fair, Vector3.new(52, 0, 27), Color3.fromRGB(255, 170, 205), Color3.fromRGB(255, 246, 232))
	-- gumball machines either side of the spawn, cranks facing the belt
	gumball(fair, CFrame.new(-22, 0, -22), Color3.fromRGB(255, 95, 130))
	gumball(fair, CFrame.new(22, 0, -22), Color3.fromRGB(120, 180, 255))
	-- bunting strung from lantern finial to lantern finial along and across the belt
	local n = 0
	local function strand(x0: number, z0: number, x1: number, z1: number)
		n += 1
		bunting(fair, Vector3.new(x0, 12.4, z0), Vector3.new(x1, 12.4, z1), CANDY[(n - 1) % #CANDY + 1], CANDY[(n + 1) % #CANDY + 1])
	end
	for _, z in { -11, 11 } do
		strand(-64, z, -32, z)
		strand(32, z, 64, z)
	end
	for _, x in { -64, 64 } do
		strand(x, -11, x, 11)
	end
	-- a star crowning the spawn rainbow
	local star = deco(fairMesh(fair, "PuffyStar", CFrame.new(0, 19.4, -21), Color3.fromRGB(255, 210, 70), 1.8), "ArchStar")
	if star then
		star.Reflectance = 0.15
	end
end

local function nearAny(x: number, z: number, spots: { { number } }): boolean
	for _, s in spots do
		if math.abs(x - s[1]) < s[3] and math.abs(z - s[2]) < s[3] then
			return true
		end
	end
	return false
end

local function buildPlaza(world: Instance)
	local folder = Instance.new("Folder")
	folder.Name = "Decor"
	folder.Parent = world

	-- soft pink clouds (Terrain clouds: no parts at all)
	local terrain = Workspace.Terrain
	if not terrain:FindFirstChildOfClass("Clouds") then
		local clouds = Instance.new("Clouds")
		clouds.Cover = 0.55
		clouds.Density = 0.55
		clouds.Color = Color3.fromRGB(255, 225, 240)
		clouds.Parent = terrain
	end

	-- candy-cane lamp posts along the belt (every other one actually lights, for performance)
	local n = 0
	for _, x in { -64, -32, 32, 64 } do
		for _, z in { -11, 11 } do
			n += 1
			lampPost(folder, Vector3.new(x, 0, z), n % 2 == 1)
		end
	end

	-- lollipop trees along both plaza edges, skipping bridges, boards, chamber, tower, cannons
	local keepClear = {
		{ 32, 48, 10 },
		{ -32, 48, 10 },
		{ 96, 48, 10 },
		{ -96, 48, 10 },
		{ 32, -48, 10 },
		{ -32, -48, 10 },
		{ 96, -48, 10 },
		{ -96, -48, 10 },
		{ 50, -46, 15 },
		{ -22, -46, 14 },
		{ 6, -46, 14 },
		{ -50, -40, 17 },
		{ 136, 0, 20 },
		{ 0, -48, 8 },
	}
	local t = 0
	for x = -136, 136, 17 do
		for _, z in { -49, 49 } do
			if not nearAny(x, z, keepClear) then
				t += 1
				lollipopTree(folder, Vector3.new(x, 0, z), t)
			end
		end
	end

	-- candy garden between the trees: rock-candy crystals and gumdrop mushrooms
	-- (Art.Garden; AnimController shimmers the crystals and gives the mushrooms a boing now and then)
	local function crystal(pos: Vector3, i: number)
		local c = artMesh("Garden", folder, "RockCandy", CFrame.new(pos + Vector3.new(0, 1.42, 0)) * CFrame.Angles(0, i * 1.9, 0), CANDY[i % #CANDY + 1]:Lerp(Color3.new(1, 1, 1), 0.3), Enum.Material.Glass)
		if c then
			c.Size *= 1.4
			c.Transparency = 0.1
			c.Reflectance = 0.2
			noCollide(c)
		end
	end
	local function mushroom(pos: Vector3, i: number, sc: number)
		local k = sc * 1.2
		local stem = artMesh("Garden", folder, "MushStem", CFrame.new(pos + Vector3.new(0, 0.75 * k, 0)), Color3.fromRGB(255, 248, 235))
		local cap = artMesh("Garden", folder, "MushCap", CFrame.new(pos + Vector3.new(0, 1.45 * k + 0.43 * k, 0)) * CFrame.Angles(0, i, 0), CANDY[i % #CANDY + 1])
		for _, p in { stem, cap } do
			if p then
				p.Size *= k
				noCollide(p)
			end
		end
	end
	local g = 0
	for x = -127.5, 127.5, 17 do
		for _, z in { -50, 50 } do
			if not nearAny(x, z, keepClear) then
				g += 1
				local pos = Vector3.new(x + ((g % 3) - 1) * 1.5, 0, z + ((g % 2) * 2 - 1) * 1.2)
				if g % 2 == 0 then
					crystal(pos, g)
				else
					mushroom(pos, g, 1)
					mushroom(pos + Vector3.new(1.7, 0, 0.9), g + 1, 0.65)
				end
			end
		end
	end
	for i, z in { -17, 17 } do
		crystal(Vector3.new(-104, 0, z), i + 3) -- at the Ribosome's feet
	end

	-- spawn arch + welcome sign
	for _, side in { -1, 1 } do
		lampPost(folder, Vector3.new(side * 8, 0, -21), false)
	end
	local beam = part(folder, "ArchBeam", Vector3.new(17, 2.2, 1), CFrame.new(0, 11, -21), Color3.fromRGB(255, 120, 190))
	noCollide(beam)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	gui.LightInfluence = 0
	gui.Parent = beam
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = "🍬 WELCOME TO THE PEP LAB 🍬"
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Parent = gui
	local front = gui:Clone()
	front.Face = Enum.NormalId.Front
	front.Parent = beam

	-- rainbow over the spawn arch: four nested bands springing from the two lamp tops
	local RAINBOW = { Color3.fromRGB(255, 130, 190), Color3.fromRGB(255, 220, 110), Color3.fromRGB(140, 235, 170), Color3.fromRGB(130, 200, 255) }
	for i, color in RAINBOW do
		local k = 1 - (i - 1) * 0.1
		local band = artMesh("Plaza", folder, "ArchBand", CFrame.new(0, 9.6 + 4.225 * k, -21), color)
		if band then
			band.Size = Vector3.new(16.9 * k, 8.45 * k, 0.86)
			noCollide(band)
		end
	end

	-- benches by the spawn: giant macarons on gumdrop feet (greybox benches as fallback)
	for _, x in { -14, 14 } do
		local shellColor = if x < 0 then Color3.fromRGB(255, 170, 210) else Color3.fromRGB(170, 215, 255)
		local bottom = artMesh("Plaza", folder, "MacaronShell", CFrame.new(x, 1.15, -26) * CFrame.Angles(0, 0, math.pi), shellColor)
		if bottom then
			bottom.Size = Vector3.new(6, 0.6, 2.4)
			local cream = artMesh("Plaza", folder, "MacaronCream", CFrame.new(x, 1.6, -26), Color3.fromRGB(255, 250, 240)) :: MeshPart
			cream.Size = Vector3.new(5.7, 0.35, 2.25)
			local top = artMesh("Plaza", folder, "MacaronShell", CFrame.new(x, 2.05, -26), shellColor) :: MeshPart
			top.Size = Vector3.new(6, 0.6, 2.4)
			for _, dx in { -2.3, 2.3 } do
				local foot = candyMesh(folder, "Gumdrop", CFrame.new(x + dx, 0.45, -26), Color3.fromRGB(150, 110, 170))
				if foot then
					foot.Size = Vector3.new(1.3, 0.9, 1.3)
				end
			end
		else
			part(folder, "BenchSeat", Vector3.new(6, 0.6, 2), CFrame.new(x, 1.6, -26), Color3.fromRGB(255, 200, 225))
			part(folder, "BenchBack", Vector3.new(6, 2, 0.5), CFrame.new(x, 2.6, -26.8), Color3.fromRGB(255, 160, 205))
			for _, dx in { -2.5, 2.5 } do
				part(folder, "BenchLeg", Vector3.new(0.5, 1.3, 1.6), CFrame.new(x + dx, 0.65, -26), Color3.fromRGB(150, 110, 170))
			end
		end
	end

	-- puffy clouds ringing the island (the client drifts them; AnimController)
	for k = 0, 9 do
		local a = k / 10 * math.pi * 2 + 0.3
		local r = 200 + (k % 3) * 18
		local cloud = artMesh("Plaza", folder, "CloudPuff", CFrame.new(math.cos(a) * r, 48 + (k % 4) * 9, math.sin(a) * r) * CFrame.Angles(0, -a + math.pi / 2, 0), Color3.fromRGB(255, 244, 252))
		if cloud then
			cloud.Size *= 1.3 + (k % 3) * 0.35
			noCollide(cloud)
		end
	end

	-- candy balloons tied above the four lamp posts nearest the spawn (the client bobs them)
	local n2 = 0
	for _, x in { -32, 32 } do
		for _, z in { -11, 11 } do
			for j = 0, 2 do
				n2 += 1
				local pos = Vector3.new(x + (j - 1) * 1.6, 14.5 + (j % 2) * 1.2, z + (j - 1) * 0.6)
				local balloon = artMesh("Plaza", folder, "Balloon", CFrame.new(pos), CANDY[(n2 - 1) % #CANDY + 1])
				local tether = artMesh("Plaza", folder, "BalloonString", CFrame.new(pos - Vector3.new(0, 3.57, 0)), Color3.fromRGB(255, 255, 255))
				if balloon and tether then
					balloon.Reflectance = 0.1
					noCollide(balloon)
					noCollide(tether)
					tether:SetAttribute("BalloonIndex", n2)
					balloon:SetAttribute("BalloonIndex", n2)
				end
			end
		end
	end

	-- neon chevrons on the belt pointing toward the Bead Pool (+X); the Art.Belt conveyor has a
	-- scrolling chevron tread of its own, so they are left out when that kit is in the place
	local beltArt = ServerStorage:FindFirstChild("Art")
	local candyBelt = beltArt ~= nil and beltArt:FindFirstChild("Belt") ~= nil
	for x = -72, if candyBelt then -73 else 72, 24 do
		for _, side in { -1, 1 } do
			local c = part(
				folder,
				"Chevron",
				Vector3.new(2.6, 0.05, 0.5),
				CFrame.new(x, 1.53, side * 0.9) * CFrame.Angles(0, math.rad(side * 40), 0),
				Color3.fromRGB(255, 220, 120),
				Enum.Material.Neon
			)
			noCollide(c)
		end
	end

	-- a livelier Ribosome: cheeks, brows, antenna, a band around the big subunit
	local ribo = Instance.new("Folder")
	ribo.Name = "RibosomeDecor"
	ribo.Parent = folder
	-- Art.Ribo2 (the wind-up creature, built by WorldService) has a rounder head and its own belt,
	-- so the cheeks and brows sit on that head and the greybox band is left out.
	local riboArt = ServerStorage:FindFirstChild("Art")
	local newRibo = riboArt ~= nil and riboArt:FindFirstChild("Ribo2") ~= nil
	for _, side in { -1, 1 } do
		local cheekAt = if newRibo then Vector3.new(-96.6, 25.1, side * 6.6) else Vector3.new(-92.8, 24.5, side * 7)
		local browAt = if newRibo then CFrame.new(-94.3, 32.4, side * 4.1) else CFrame.new(-93.6, 32.8, side * 4)
		noCollide(ball(ribo, "Cheek", 3.2, cheekAt, Color3.fromRGB(255, 150, 190)))
		noCollide(part(ribo, "Brow", Vector3.new(0.6, 0.8, 4), browAt * CFrame.Angles(math.rad(side * 12), 0, 0), Color3.fromRGB(80, 40, 90)))
	end
	cyl(ribo, "Antenna", 7, 0.5, CFrame.new(-102, 37.5, 0), Color3.fromRGB(170, 110, 255))
	noCollide(ball(ribo, "AntennaBall", 2, Vector3.new(-102, 41.5, 0), Color3.fromRGB(255, 230, 120), Enum.Material.Neon))
	if not newRibo then
		local band = part(ribo, "Band", Vector3.new(2, 27, 27), CFrame.new(-104, 13, 0) * VERTICAL, Color3.fromRGB(255, 200, 230), nil, Enum.PartType.Cylinder)
		noCollide(band)
	end
	noCollide(part(ribo, "MouthGlow", Vector3.new(0.4, 5, 7), CFrame.new(-91.9, 4.4, 0), Color3.fromRGB(255, 120, 170), Enum.Material.Neon))

	-- floating beads bobbing in the Bead Pool (client animates nothing here; static is fine)
	for k = 1, 7 do
		local b = ball(folder, "PoolBead", 1.4, Vector3.new(92 + math.cos(k) * 2.4, 4.4, math.sin(k * 1.7) * 4.6), CANDY[(k - 1) % #CANDY + 1])
		noCollide(b)
	end

	-- glowing posts around the Folding Chamber
	for k = 0, 5 do
		local a = k / 6 * math.pi * 2
		local pos = Vector3.new(-50 + math.cos(a) * 14.5, 0, -36 + math.sin(a) * 14.5)
		-- Art.Fair: twisted candy columns (plain cylinders as the fallback)
		local column = artMesh("Fair", folder, "TwistColumn", CFrame.new(pos + Vector3.new(0, 2, 0)), Color3.fromRGB(230, 240, 255))
		if column then
			column.Name = "ChamberPost"
		else
			cyl(folder, "ChamberPost", 4, 0.8, CFrame.new(pos + Vector3.new(0, 2, 0)), Color3.fromRGB(230, 240, 255))
		end
		noCollide(ball(folder, "ChamberGlow", 1.5, pos + Vector3.new(0, 4.6, 0), CANDY[k + 1], Enum.Material.Neon))
	end

	buildFair(folder)
end

-- ---------- Labs ----------

local function decorateLab(plot: any)
	local folder = Instance.new("Folder")
	folder.Name = "Decor"
	folder.Parent = plot.model
	local function L(x: number, y: number, z: number): CFrame
		return plot.cframe * CFrame.new(x, y, z)
	end
	local accent = plot.themeParts.accent
	local wall = plot.themeParts.wall
	local accentColor = Color3.fromRGB(200, 190, 220)

	-- corner pillars with candy caps
	for _, c in { { -25.5, -29.5 }, { 25.5, -29.5 }, { -25.5, 29.5 }, { 25.5, 29.5 } } do
		local pillar = artMesh("Lab", folder, "LabPillar", L(c[1], 7.5, c[2]), accentColor)
		if pillar then
			pillar.Name = "Pillar"
			local cap = artMesh("Lab", folder, "PillarCap", L(c[1], 16.4, c[2]), Color3.fromRGB(255, 150, 200)) :: MeshPart
			noCollide(cap)
		else
			pillar = cyl(folder, "Pillar", 15, 2.6, L(c[1], 7.5, c[2]), accentColor)
			noCollide(ball(folder, "PillarCap", 3, (L(c[1], 15.6, c[2])).Position, Color3.fromRGB(255, 150, 200)))
		end
		table.insert(accent, pillar :: BasePart)
	end

	-- frosting drips along every roofline (wraps the trim; joins the accent theme color)
	for _, d in
		{
			{ 52.4, L(0, 13.89, 29.5) },
			{ 52.4, L(0, 13.89, -29.5) },
			{ 60.4, L(-25.5, 13.89, 0) * CFrame.Angles(0, math.rad(90), 0) },
			{ 60.4, L(25.5, 13.89, 0) * CFrame.Angles(0, math.rad(90), 0) },
		}
	do
		local drip = artMesh("Lab", folder, "FrostingDrip", d[2], accentColor)
		if drip then
			drip.Size = Vector3.new(d[1], drip.Size.Y, drip.Size.Z)
			noCollide(drip)
			table.insert(accent, drip)
		end
	end

	-- windows on both side walls (glass on both faces so they read from inside and out)
	for _, side in { -1, 1 } do
		for _, z in { -14, 0, 14 } do
			for _, inset in { 0.62, -0.62 } do
				local w = part(folder, "Window", Vector3.new(0.12, 4.5, 6), L(side * (25.5 + inset), 7.5, z), Color3.fromRGB(170, 225, 255), Enum.Material.Glass)
				w.Transparency = 0.25
				noCollide(w)
			end
			-- Phase 4 art (Art.LabWall): a rounded candy frame with cross panes, and a flower box of
			-- gumdrops under the outside of each window (the gumdrops breathe via AnimController)
			local turn = CFrame.Angles(0, math.rad(90), 0)
			local frame = artMesh("LabWall", folder, "CandyWindow", L(side * 25.5, 7.5, z) * turn, accentColor)
			if frame then
				noCollide(frame)
				table.insert(accent, frame)
				local box = artMesh("LabWall", folder, "FlowerBox", L(side * 26.5, 4.25, z) * turn, Color3.fromRGB(255, 255, 255))
				if box then
					noCollide(box)
					table.insert(wall, box)
					for k = -1, 1 do
						local g = candyMesh(folder, "Gumdrop", L(side * 26.5, 5.45, z + k * 1.8) * CFrame.Angles(0, k, 0), CANDY[(k + z) % #CANDY + 1], Enum.Material.Glass)
						if g then
							g.Size *= 0.7
							noCollide(g)
						end
					end
				end
			else
				local sill = part(folder, "Sill", Vector3.new(1.8, 0.4, 6.8), L(side * 25.5, 5.1, z), accentColor)
				noCollide(sill)
				table.insert(accent, sill)
			end
		end
	end

	-- neon door frame + welcome mat
	for _, x in { -6.3, 6.3 } do
		noCollide(part(folder, "DoorGlow", Vector3.new(0.6, 11, 0.6), L(x, 5.5, -30.2), Color3.fromRGB(255, 160, 220), Enum.Material.Neon))
	end
	noCollide(part(folder, "DoorGlowTop", Vector3.new(13.2, 0.6, 0.6), L(0, 11.1, -30.2), Color3.fromRGB(255, 160, 220), Enum.Material.Neon))
	-- a two-tone candy arch over the door (the spawn rainbow's band, squashed to fit under the sign)
	for i, color in { accentColor, Color3.fromRGB(255, 255, 255) } do
		local k = 1 - (i - 1) * 0.12
		local arch = artMesh("Plaza", folder, "ArchBand", L(0, 11 + 1.6 * k, -30.6) * CFrame.Angles(0, math.pi, 0), color)
		if arch then
			arch.Name = "DoorArch"
			arch.Size = Vector3.new(14 * k, 3.2 * k, 0.8)
			noCollide(arch)
			if i == 1 then
				table.insert(accent, arch)
			end
		end
	end
	-- Art.Fair: a scalloped half-round mat with a cream inlay (flat edge against the door)
	local turned = CFrame.Angles(0, math.pi, 0) -- the mesh's flat edge is on its local -Z
	local mat = artMesh("Fair", folder, "DoorMat", L(0, 0.4, -33.07) * turned, Color3.fromRGB(255, 170, 205))
	if mat then
		mat.Name = "WelcomeMat"
		noCollide(mat)
		local inlay = artMesh("Fair", folder, "DoorMatInlay", L(0, 0.49, -32.72) * turned, Color3.fromRGB(255, 246, 250))
		if inlay then
			noCollide(inlay)
		end
	else
		noCollide(part(folder, "WelcomeMat", Vector3.new(9, 0.1, 4), L(0, 0.45, -33), Color3.fromRGB(255, 200, 225)))
	end

	-- wall band around the inside
	for _, b in
		{
			{ Vector3.new(50, 0.8, 0.3), L(0, 4, 28.85) },
			{ Vector3.new(0.3, 0.8, 58), L(-24.85, 4, 0) },
			{ Vector3.new(0.3, 0.8, 58), L(24.85, 4, 0) },
		}
	do
		local band = part(folder, "WallBand", b[1], b[2], accentColor)
		noCollide(band)
		table.insert(accent, band)
	end

	-- hanging lamps (one real light per Lab)
	for i, x in { -10, 10 } do
		noCollide(cyl(folder, "LampCord", 1.6, 0.15, L(x, 13.2, 4), Color3.fromRGB(90, 80, 110)))
		local bulb = ball(folder, "LampBulb", 1.6, (L(x, 12, 4)).Position, Color3.fromRGB(255, 240, 210), Enum.Material.Neon)
		noCollide(bulb)
		-- Art.Fair: a scalloped bell shade over the bulb (swings with it; joins the accent theme)
		local shade = artMesh("Fair", folder, "PendantShade", L(x, 12.65, 4), accentColor)
		if shade then
			shade.Name = "LampShade"
			noCollide(shade)
			table.insert(accent, shade)
		end
		if i == 1 then
			local light = Instance.new("PointLight")
			light.Range = 26
			light.Brightness = 1.1
			light.Color = Color3.fromRGB(255, 230, 220)
			light.Parent = bulb
		end
	end

	-- rims under the ground-floor pads
	for k = 1, 24 do
		local pad = plot.pads[k]
		-- pad cylinders are rotated so local X is world-up; sink the rim so a thin ring shows
		local rim = part(folder, "PadRim", Vector3.new(0.3, 7, 7), pad.CFrame * CFrame.new(-0.15, 0, 0), accentColor, nil, Enum.PartType.Cylinder)
		noCollide(rim)
		table.insert(accent, rim)
	end

	-- planters by the door (gumdrop shrubs in candy pots), on the plaza side of the bridge: the strip
	-- right outside the front wall is the goo moat, where they used to float over nothing
	local PLANTER_Z = -46
	for i, x in { -10, 10 } do
		local pot: BasePart = artMesh("Lab", folder, "PlanterPot", L(x, 1, PLANTER_Z), Color3.fromRGB(255, 255, 255))
			or cyl(folder, "Pot", 2, 3, L(x, 1, PLANTER_Z), Color3.fromRGB(255, 255, 255))
		pot.Name = "Pot"
		table.insert(wall, pot)
		for k = 0, 2 do
			local color = CANDY[(i + k) % #CANDY + 1]
			local cf = L(x + (k - 1) * 0.8, 2.4 + (k % 2) * 0.5, PLANTER_Z) * CFrame.Angles(0, k * 1.3, 0)
			local gum = candyMesh(folder, "Gumdrop", cf, color, Enum.Material.Glass)
			if gum then
				gum.Name = "Shrub"
				gum.Size *= 0.85
			else
				ball(folder, "Shrub", 1.6, (L(x + (k - 1) * 0.8, 2.6 + (k % 2) * 0.6, PLANTER_Z)).Position, color)
			end
		end
	end
end

function DecorService.start()
	local world = Workspace:WaitForChild("World")
	buildPlaza(world)
	for _, plot in S.PlotService.all() do
		decorateLab(plot)
		S.PlotService.applyTheme(plot, 0)
	end
end

return DecorService
