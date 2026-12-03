--!strict
-- PepBuilder: assembles a Pep procedurally from (chain length, bead colors, shape, hat).
-- Hundreds of variants from one bead + a face, no mesh uploads needed.
--
-- Structure (the client animation code depends on it):
--   Model (PrimaryPart = Root)
--     Root     invisible anchored part; the server only ever moves this
--       M1..Mn Motor6D Root -> Bn (client animates Motor6D.Transform locally; never replicated)
--     B1..Bn   bead Parts (Block + SpecialMesh Sphere so squash/stretch can be non-uniform)
--     eyes / cheeks / hat parts welded to B1 (the lead bead)
--
-- Theme safety: beads + faces only. No vials, syringes, pills or medical marks (CLAUDE.md rule 1).
--
-- Phase 4 art (ReplicatedStorage.Art.Pep, asset 138015201188239): a gummy bead FileMesh and
-- fold signature pieces (wings, saucer, frill, claws, fins) welded to beads. Without the
-- templates the Pep falls back to plain sphere beads and no fold pieces.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(script.Parent.Parent.Config.GameConfig)
local PepMath = require(script.Parent.PepMath)
local Types = require(script.Parent.Parent.Types)

local PepBuilder = {}

local BEAD = 1.6
local SP = 1.3 -- bead spacing
PepBuilder.BEAD = BEAD

local function normalize(pts: { Vector3 }): { Vector3 }
	local minY = math.huge
	local sum = Vector3.zero
	for _, p in pts do
		minY = math.min(minY, p.Y)
		sum += p
	end
	local c = sum / #pts
	for i, p in pts do
		pts[i] = Vector3.new(p.X - c.X, p.Y - minY, p.Z - c.Z)
	end
	return pts
end

local layouts: { [string]: (n: number) -> { Vector3 } } = {}

layouts.chain = function(n)
	local pts = {}
	local width = (n - 1) * SP
	for i = 1, n do
		local x = -width / 2 + (i - 1) * SP
		pts[i] = Vector3.new(x, math.sin((i - 1) * 0.9) * 0.35, math.cos((i - 1) * 0.9) * 0.35)
	end
	return pts
end

layouts.cloud = function(n)
	local pts = {}
	local R = 0.55 * SP * n ^ (1 / 3) + 0.4
	for i = 1, n do
		local y = 1 - (i - 0.5) / n * 2
		local r = math.sqrt(math.max(0, 1 - y * y))
		local th = i * 2.39996
		pts[i] = Vector3.new(math.cos(th) * r * R * 1.3, y * R * 0.7, math.sin(th) * r * R)
	end
	pts[1] = Vector3.new(0, 0.75 * R, -0.6 * R)
	return pts
end

layouts.crab = function(n)
	local pts = {}
	local body = math.max(1, math.ceil(n * 0.5))
	pts[1] = Vector3.new(0, 1.1, -0.5)
	for i = 2, body do
		pts[i] = Vector3.new((i - 1 - body / 2) * SP, 0, 0.3)
	end
	local rest = n - body
	for j = 1, rest do
		local side = if j % 2 == 1 then -1 else 1
		local k = math.ceil(j / 2)
		pts[body + j] = Vector3.new(side * (body * SP / 2 + k * 1.0), 0.5 + k * 0.7, -0.6 - k * 0.3)
	end
	return pts
end

layouts.jellyfish = function(n)
	local pts = {}
	pts[1] = Vector3.new(0, 2.6, -0.4)
	local ring = math.max(0, math.min(n - 1, math.ceil((n - 1) * 0.55)))
	for j = 1, ring do
		local a = j / ring * math.pi * 2
		pts[1 + j] = Vector3.new(math.cos(a) * 1.3, 1.8, math.sin(a) * 1.3)
	end
	local rest = n - 1 - ring
	for k = 1, rest do
		local a = k / rest * math.pi * 2 + 0.4
		pts[1 + ring + k] = Vector3.new(math.cos(a) * 0.8, 0.5 - (k % 2) * 0.8, math.sin(a) * 0.8)
	end
	return pts
end

layouts.robot = function(n)
	local pts = {}
	local rows = math.ceil((n - 1) / 2)
	pts[1] = Vector3.new(0, rows * SP + 0.3, 0)
	for k = 1, n - 1 do
		local row = math.ceil(k / 2) - 1
		local col = if k % 2 == 1 then -0.7 else 0.7
		pts[k + 1] = Vector3.new(col, row * SP, 0)
	end
	return pts
end

layouts.rocket = function(n)
	local pts = {}
	local stackN = if n >= 5 then n - 2 else n
	for i = 1, stackN do
		pts[i] = Vector3.new(0, (stackN - i) * SP * 0.95, 0)
	end
	if n >= 5 then
		pts[n - 1] = Vector3.new(-1.25, 0.1, 0)
		pts[n] = Vector3.new(1.25, 0.1, 0)
	end
	return pts
end

layouts.dragon = function(n)
	local pts = {}
	local wings = if n >= 6 then 2 else 0
	local bodyN = n - wings
	for i = 1, bodyN do
		local t = i - 1
		pts[i] = Vector3.new(-t * 1.05, math.sin(t * 0.9) * 0.8 + (bodyN - i) * 0.25 + 0.8, 0)
	end
	if wings > 0 then
		local mid = pts[math.max(1, math.ceil(bodyN / 2))]
		pts[bodyN + 1] = mid + Vector3.new(0, 1.6, -0.9)
		pts[bodyN + 2] = mid + Vector3.new(0, 1.6, 0.9)
	end
	return pts
end

layouts.crownsnake = function(n)
	local pts = {}
	for i = 1, n do
		local k = n - i
		local a = k * 0.95
		pts[i] = Vector3.new(math.cos(a) * 1.5, k * 0.4, math.sin(a) * 1.5)
	end
	pts[1] = pts[1] + Vector3.new(0, 0.3, -0.3)
	return pts
end

layouts.star = function(n)
	local order = {}
	for k = 0, 4 do
		local a = math.pi / 2 + k * (math.pi * 2 / 5)
		table.insert(order, Vector3.new(math.cos(a) * 2.3, math.sin(a) * 2.3, 0))
	end
	for k = 0, 4 do
		local a = math.pi / 2 + math.pi / 5 + k * (math.pi * 2 / 5)
		table.insert(order, Vector3.new(math.cos(a) * 1.0, math.sin(a) * 1.0, 0))
	end
	local pts = {}
	for i = 1, n do
		pts[i] = order[((i - 1) % #order) + 1] + Vector3.new(0, 0, math.floor((i - 1) / #order) * 0.8)
	end
	return pts
end

layouts.snail = function(n)
	local pts = {}
	pts[1] = Vector3.new(0, 0.2, -1.6) -- head peeks out the front
	local start = 2
	if n >= 4 then
		pts[2] = Vector3.new(0, 0, -0.4) -- foot
		start = 3
	end
	local shellN = n - start + 1
	for k = 0, shellN - 1 do
		local a = k * 1.15
		local r = 1.7 * (1 - k / (shellN + 1)) + 0.25
		pts[start + k] = Vector3.new(0, 1.9 + math.sin(a) * r, 0.9 + math.cos(a) * r)
	end
	return pts
end

layouts.butterfly = function(n)
	local pts = {}
	pts[1] = Vector3.new(0, 2.5, -0.2)
	local body = math.min(2, n - 1)
	for i = 1, body do
		pts[1 + i] = Vector3.new(0, 2.5 - i * 1.1, 0)
	end
	local wingSlots = { Vector2.new(1.3, 2.3), Vector2.new(2.5, 2.8), Vector2.new(1.2, 0.8), Vector2.new(2.2, 0.3), Vector2.new(3.3, 1.7), Vector2.new(3.4, 3.4) }
	local rest = n - 1 - body
	for j = 1, rest do
		local side = if j % 2 == 1 then -1 else 1
		local slot = wingSlots[((math.ceil(j / 2) - 1) % #wingSlots) + 1]
		pts[1 + body + j] = Vector3.new(side * slot.X, slot.Y, 0.25)
	end
	return pts
end

layouts.octopus = function(n)
	local pts = {}
	pts[1] = Vector3.new(0, 2.3, 0)
	local legs = n - 1
	for j = 1, legs do
		local a = j / math.max(1, legs) * math.pi * 2 + 0.3
		local r = 1.55 + (j % 2) * 0.35
		pts[1 + j] = Vector3.new(math.cos(a) * r, 0.2 + (j % 2) * 0.45, math.sin(a) * r)
	end
	return pts
end

layouts.ufo = function(n)
	local pts = {}
	pts[1] = Vector3.new(0, 1.7, 0) -- the pilot dome
	local ringN = math.min(n - 1, 8)
	for j = 1, ringN do
		local a = j / ringN * math.pi * 2
		pts[1 + j] = Vector3.new(math.cos(a) * 2.3, 0.7, math.sin(a) * 2.3)
	end
	local inner = n - 1 - ringN
	for k = 1, inner do
		local a = k / inner * math.pi * 2 + 0.5
		pts[1 + ringN + k] = Vector3.new(math.cos(a) * 1.0, 0, math.sin(a) * 1.0)
	end
	return pts
end

function PepBuilder.layout(shape: string, n: number): { Vector3 }
	local fn = layouts[shape] or layouts.chain
	return normalize(fn(math.max(1, n)))
end

local function weld(a: BasePart, b: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Part0 = a
	w.Part1 = b
	w.Parent = b
end

local function deco(model: Model, bead: BasePart, shape: Enum.PartType, size: Vector3, color: Color3, offset: CFrame, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Shape = shape
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.Massless = true
	p.Anchored = false
	p.CastShadow = false
	p.CFrame = bead.CFrame * offset
	p.Parent = model
	weld(bead, p)
	return p
end

local VERTICAL = CFrame.Angles(0, 0, math.rad(90)) -- cylinders are X-axis aligned by default

local function pepArt(name: string): MeshPart?
	local art = ReplicatedStorage:FindFirstChild("Art")
	local kit = art and art:FindFirstChild("Pep")
	local t = kit and kit:FindFirstChild(name)
	return if t and t:IsA("MeshPart") then t else nil
end

-- Clone a fold piece, size it, place it (model space; the root sits at the origin) and weld it.
local function piece(model: Model, bead: BasePart, name: string, cf: CFrame, size: Vector3, color: Color3, look: { [string]: any }): MeshPart?
	local template = pepArt(name)
	if not template then
		return nil
	end
	local p = template:Clone()
	p.Name = "FoldPiece"
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = look.material or Enum.Material.SmoothPlastic
	p.Transparency = look.transparency or 0
	p.Reflectance = look.reflectance or 0
	p.Anchored = false
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.Massless = true
	p.CastShadow = false
	p.Parent = model
	weld(bead, p)
	return p
end

-- Like piece(), but rides a Motor6D ("FxMotor") so PepVisualController can animate it on the client:
-- anim = "spinY" | "spinZ" | "flick" (in/out along the piece's Z), speed in rad/s (or flicks/s).
local function motorPiece(model: Model, bead: BasePart, name: string, cf: CFrame, size: Vector3, color: Color3, look: { [string]: any }, anim: string, speed: number, retract: number?): MeshPart?
	local p = piece(model, bead, name, cf, size, color, look)
	if not p then
		return nil
	end
	local w = p:FindFirstChildOfClass("WeldConstraint") -- piece() welds; swap it for a motor
	if w then
		w:Destroy()
	end
	local m = Instance.new("Motor6D")
	m.Name = "FxMotor"
	m.Part0 = bead
	m.Part1 = p
	m.C0 = bead.CFrame:ToObjectSpace(cf)
	m:SetAttribute("Anim", anim)
	m:SetAttribute("Speed", speed)
	if retract then
		m:SetAttribute("Retract", retract)
	end
	m.Parent = bead
	return p
end

local function centroid(beads: { BasePart }, from: number, to: number): (Vector3, number)
	local sum, count = Vector3.zero, 0
	for i = from, to do
		sum += beads[i].Position
		count += 1
	end
	local c = sum / math.max(1, count)
	local r = 0
	for i = from, to do
		r += Vector3.new(beads[i].Position.X - c.X, 0, beads[i].Position.Z - c.Z).Magnitude
	end
	return c, r / math.max(1, count)
end

-- Signature pieces that make the hero folds read at a glance.
local function addFoldPieces(model: Model, beads: { BasePart }, data: Types.PepData, s: number, silhouette: boolean?)
	local n = #beads
	local d = BEAD * s
	local function tint(i: number, toWhite: number): Color3
		if silhouette then
			return Color3.fromRGB(30, 25, 45)
		elseif data.golden then
			return Config.GoldColor
		end
		return beads[math.clamp(i, 1, n)].Color:Lerp(Color3.new(1, 1, 1), toWhite)
	end
	local function look(extra: { [string]: any }?): { [string]: any }
		local l = extra or {}
		if data.golden and not silhouette then
			l.material = Enum.Material.Metal
		end
		if silhouette then
			l.transparency = 0
		end
		return l
	end

	if data.shape == "dragon" and n >= 6 then
		local a, b = beads[n - 1], beads[n]
		for _, w in { a, b } do
			local side = if w == a then (if a.Position.Z < b.Position.Z then -1 else 1) else (if a.Position.Z < b.Position.Z then 1 else -1)
			local size = Vector3.new(3.2, 2.4, 0.2) * s
			local frame = CFrame.fromMatrix(w.Position, Vector3.new(0, 0, side), Vector3.yAxis) * CFrame.Angles(0, 0, math.rad(22))
			piece(model, w, "DragonWing", frame * CFrame.new(size.X / 2 - 0.2 * s, size.Y * 0.15, 0), size, tint(2, 0.3), look({ transparency = 0.05 }))
		end
	elseif data.shape == "butterfly" and n >= 5 then
		local body = math.min(2, n - 1)
		for _, side in { -1, 1 } do
			local minY, maxY, maxX, zs, count, anchor = math.huge, -math.huge, 0, 0, 0, nil :: BasePart?
			for i = 2 + body, n do
				local p = beads[i].Position
				if (p.X < 0 and side < 0) or (p.X >= 0 and side > 0) then
					minY, maxY = math.min(minY, p.Y), math.max(maxY, p.Y)
					maxX = math.max(maxX, math.abs(p.X))
					zs += p.Z
					count += 1
					anchor = anchor or beads[i]
				end
			end
			if anchor and count > 0 then
				local size = Vector3.new(maxX + d * 0.7, (maxY - minY) + d * 1.5, 0.12 * s)
				local center = Vector3.new(side * size.X / 2, (minY + maxY) / 2, zs / count + 0.55 * s)
				local frame = if side > 0 then CFrame.new(center) else CFrame.new(center) * CFrame.Angles(0, math.pi, 0)
				piece(model, anchor, "ButterflyWing", frame, size, tint(1 + body + 1, 0.4), look({ transparency = 0.15 }))
			end
		end
	elseif data.shape == "ufo" and n >= 4 then
		local ringN = math.min(n - 1, 8)
		local c, r = centroid(beads, 2, 1 + ringN)
		local w = 2 * r + d * 0.9
		piece(model, beads[2], "UfoSaucer", CFrame.new(c - Vector3.new(0, 0.2 * s, 0)), Vector3.new(w, 0.75 * s, w), tint(2, 0.55), look({ reflectance = 0.2 }))
	elseif data.shape == "jellyfish" and n >= 4 then
		local ring = math.max(0, math.min(n - 1, math.ceil((n - 1) * 0.55)))
		if ring >= 3 then
			local c, r = centroid(beads, 2, 1 + ring)
			local w = 2 * r + d * 1.2
			piece(model, beads[2], "JellyFrill", CFrame.new(c + Vector3.new(0, 0.15 * s, 0)), Vector3.new(w, 0.55 * s, w), tint(1, 0.5), look({ transparency = 0.2 }))
		end
	elseif data.shape == "crab" and n >= 4 then
		local body = math.max(1, math.ceil(n * 0.5))
		if n - body >= 2 then
			for _, i in { n - 1, n } do
				local p = beads[i].Position
				local side = if p.X < 0 then -1 else 1
				-- tilted up and splayed out so both pincer prongs show from the front
				local cf = CFrame.new(p + Vector3.new(side * 0.25 * s, 0.45 * s, -0.6 * s))
					* CFrame.Angles(0, math.rad(-side * 28), 0)
					* CFrame.Angles(math.rad(35), 0, 0)
				piece(model, beads[i], "CrabClaw", cf, Vector3.new(0.6, 0.49, 1.22) * 1.7 * s, tint(2, 0.05), look())
			end
		end
	elseif data.shape == "star" and n >= 5 then
		-- a glowing star plate behind the beads, slowly turning
		local c = centroid(beads, 1, math.min(n, 10))
		local w = 4.6 * s + d
		local starColor = if silhouette then tint(1, 0) elseif data.golden then Config.GoldColor else Color3.fromRGB(255, 225, 110)
		motorPiece(model, beads[1], "StarPlate", CFrame.new(c + Vector3.new(0, 0, 0.5 * s)), Vector3.new(w, w * 0.95, 0.25 * s), starColor, look({ transparency = 0.2 }), "spinZ", 0.4)
	elseif data.shape == "cloud" and n >= 3 then
		-- a ring of puffs drifting around the body
		local c, r = centroid(beads, 1, n)
		local w = 2 * r + d * 1.6
		motorPiece(model, beads[1], "FoldCloud", CFrame.new(c), Vector3.new(w, d * 0.55, w), tint(2, 0.8), look({ transparency = 0.1 }), "spinY", 0.5)
	elseif data.shape == "octopus" and n >= 4 then
		-- a frilly skirt under the head (the jellyfish frill), slowly turning
		local _, r = centroid(beads, 2, n)
		local w = 2 * r + d * 0.8
		motorPiece(model, beads[1], "JellyFrill", CFrame.new(beads[1].Position - Vector3.new(0, d * 0.55, 0)), Vector3.new(w, 0.6 * s, w), tint(1, 0.35), look({ transparency = 0.15 }), "spinY", 0.35)
	elseif data.shape == "snail" and n >= 3 and not data.hat then
		-- eye stalks on the head (skipped when a hat is worn, so they never clash)
		local t = pepArt("SnailStalks")
		if t then
			piece(model, beads[1], "SnailStalks", beads[1].CFrame * CFrame.new(0, d * 0.38 + 0.47 * s, -0.075 * s), t.Size * s, tint(1, 0.15), look())
		end
	elseif data.shape == "robot" and n >= 5 then
		-- a metal chest panel with three lit buttons over the first body rows
		local c = centroid(beads, math.max(2, n - 3), n) -- the top two body rows, just under the head
		local w = 1.4 * s + d * 0.9
		local h = w * 0.8
		local panelCf = CFrame.new(c + Vector3.new(0, 0, -(d * 0.5 + 0.12 * s)))
		local panel = piece(model, beads[2], "RobotPanel", panelCf, Vector3.new(w, h, 0.3 * s), if silhouette then tint(2, 0) else Color3.fromRGB(225, 230, 245), look({ reflectance = 0.25 }))
		if panel and not silhouette then
			for k, color in { Color3.fromRGB(255, 80, 100), Color3.fromRGB(255, 220, 80), Color3.fromRGB(90, 230, 140) } do
				local x = (k - 2) * 0.28 * w
				local world = panelCf * CFrame.new(x, 0.19 * h, -0.17 * s)
				deco(model, beads[2], Enum.PartType.Ball, Vector3.one * 0.16 * w, color, beads[2].CFrame:ToObjectSpace(world), Enum.Material.Neon)
			end
		end
	elseif data.shape == "crownsnake" and n >= 3 and not silhouette then
		-- a forked tongue that flicks out of the mouth (PepVisualController drives the flick)
		local t = pepArt("ForkTongue")
		if t then
			local size = t.Size * s * 1.2
			local cf = beads[1].CFrame * CFrame.new(0, -0.2 * s, -0.78 * s) * CFrame.new(0, 0, -size.Z / 2)
			motorPiece(model, beads[1], "ForkTongue", cf, size, Color3.fromRGB(255, 60, 100), look(), "flick", 0.45, size.Z * 0.9)
		end
	elseif data.shape == "rocket" and n >= 3 then
		local stackN = if n >= 5 then n - 2 else n
		local bottom = beads[stackN]
		local size = Vector3.new(1.6, 1.9, 0.14) * s
		for k = 0, 3 do
			local a = math.rad(45 + k * 90)
			local cf = CFrame.new(bottom.Position) * CFrame.Angles(0, a, 0) * CFrame.new(d * 0.3 + size.X / 2, size.Y / 2 - d * 0.5, 0)
			piece(model, bottom, "RocketFin", cf, size, tint(1, 0), look())
		end
	end
end

-- Phase 4 art: detailed hat meshes (ReplicatedStorage.Art.Pep, HatKit asset 113385888977791), modelled at
-- s = 1 with their base at y = 0 (the numbers below are each mesh's bounding-box centre). Small
-- accents (pompoms, band, gem) stay parts. The propeller's blades ride a Motor6D ("PropMotor")
-- that PepVisualController spins. Returns false when there's no mesh, so the part hats are used.
local function addHatMesh(model: Model, bead: BasePart, hat: string, s: number): boolean
	if not pepArt("HatParty") then
		return false
	end
	local top = CFrame.new(0, BEAD * s * 0.42, 0)
	local function put(name: string, cf: CFrame, color: Color3, material: Enum.Material?): MeshPart?
		local t = pepArt(name)
		if not t then
			return nil
		end
		local p = t:Clone()
		p.Name = "Hat"
		p.Size = t.Size * s
		p.CFrame = bead.CFrame * cf
		p.Color = color
		p.Material = material or Enum.Material.SmoothPlastic
		p.Anchored = false
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.Massless = true
		p.CastShadow = false
		p.Parent = model
		weld(bead, p)
		return p
	end
	if hat == "party" then
		put("HatParty", top * CFrame.new(0, 0.6 * s, 0), Color3.fromRGB(255, 90, 160))
		deco(model, bead, Enum.PartType.Ball, Vector3.one * 0.32 * s, Color3.new(1, 1, 1), top * CFrame.new(0, 1.25 * s, 0))
	elseif hat == "bow" then
		put("HatBow", top * CFrame.new(0, 0.12 * s, 0), Color3.fromRGB(255, 120, 180))
	elseif hat == "tophat" then
		put("HatTop", top * CFrame.new(0, 0.47 * s, 0), Color3.fromRGB(40, 35, 50))
		deco(model, bead, Enum.PartType.Cylinder, Vector3.new(0.16 * s, 0.93 * s, 0.93 * s), Color3.fromRGB(230, 60, 90), top * CFrame.new(0, 0.2 * s, 0) * VERTICAL)
	elseif hat == "flower" then
		put("HatFlower", top * CFrame.new(0, 0.04 * s, 0), Color3.new(1, 1, 1))
		deco(model, bead, Enum.PartType.Ball, Vector3.one * 0.3 * s, Color3.fromRGB(255, 220, 60), top * CFrame.new(0, 0.1 * s, 0))
	elseif hat == "crown" then
		put("HatCrown", top * CFrame.new(0.04 * s, 0.3 * s, 0), Config.GoldColor, Enum.Material.Metal)
		deco(model, bead, Enum.PartType.Ball, Vector3.one * 0.2 * s, Color3.fromRGB(255, 80, 120), top * CFrame.new(0, 0.12 * s, -0.53 * s), Enum.Material.Neon)
	elseif hat == "beanie" then
		put("HatBeanie", top * CFrame.new(0, 0.2 * s, 0), Color3.fromRGB(140, 215, 255))
		deco(model, bead, Enum.PartType.Ball, Vector3.one * 0.4 * s, Color3.fromRGB(255, 140, 190), top * CFrame.new(0, 0.55 * s, 0))
	elseif hat == "propeller" then
		put("HatPropCap", top * CFrame.new(0, 0.2 * s, -0.07 * s), Color3.fromRGB(255, 90, 90))
		local t = pepArt("HatPropBlades")
		if t then
			local blades = t:Clone()
			blades.Name = "Propeller"
			blades.Size = t.Size * s
			local c0 = top * CFrame.new(0, 0.45 * s, 0)
			blades.CFrame = bead.CFrame * c0
			blades.Color = Color3.fromRGB(255, 220, 80)
			blades.Anchored = false
			blades.CanCollide = false
			blades.CanTouch = false
			blades.CanQuery = false
			blades.Massless = true
			blades.CastShadow = false
			blades.Parent = model
			local motor = Instance.new("Motor6D")
			motor.Name = "PropMotor"
			motor.Part0 = bead
			motor.Part1 = blades
			motor.C0 = c0
			motor.Parent = bead
		end
	elseif hat == "headphones" then
		put("HatPhones", CFrame.new(0, 0.4 * s, 0), Color3.fromRGB(190, 160, 255))
	elseif hat == "halo" then
		local ring = put("HatHalo", top * CFrame.new(0, 0.7 * s, 0), Color3.fromRGB(255, 240, 150), Enum.Material.Neon)
		if ring then
			ring.Transparency = 0.15
		end
	else
		return false -- antenna (and anything new) keeps its part-built look
	end
	return true
end

function PepBuilder.addHat(model: Model, bead: BasePart, hat: string, s: number)
	if addHatMesh(model, bead, hat, s) then
		return
	end
	local top = CFrame.new(0, BEAD * s * 0.42, 0)
	if hat == "party" then
		local colors = { Color3.fromRGB(255, 90, 160), Color3.fromRGB(90, 200, 255), Color3.fromRGB(255, 220, 80) }
		for i = 1, 3 do
			local d = (1.0 - (i - 1) * 0.28) * s
			deco(model, bead, Enum.PartType.Cylinder, Vector3.new(0.3 * s, d, d), colors[i], top * CFrame.new(0, (i - 1) * 0.3 * s + 0.15 * s, 0) * VERTICAL)
		end
		deco(model, bead, Enum.PartType.Ball, Vector3.one * 0.35 * s, Color3.new(1, 1, 1), top * CFrame.new(0, 1.0 * s, 0))
	elseif hat == "bow" then
		local pink = Color3.fromRGB(255, 120, 180)
		deco(model, bead, Enum.PartType.Ball, Vector3.one * 0.55 * s, pink, top * CFrame.new(-0.35 * s, 0.15 * s, 0))
		deco(model, bead, Enum.PartType.Ball, Vector3.one * 0.55 * s, pink, top * CFrame.new(0.35 * s, 0.15 * s, 0))
		deco(model, bead, Enum.PartType.Ball, Vector3.one * 0.3 * s, Color3.fromRGB(255, 70, 140), top * CFrame.new(0, 0.15 * s, 0))
	elseif hat == "tophat" then
		local black = Color3.fromRGB(40, 35, 50)
		deco(model, bead, Enum.PartType.Cylinder, Vector3.new(0.12 * s, 1.5 * s, 1.5 * s), black, top * CFrame.new(0, 0.06 * s, 0) * VERTICAL)
		deco(model, bead, Enum.PartType.Cylinder, Vector3.new(0.9 * s, 0.95 * s, 0.95 * s), black, top * CFrame.new(0, 0.5 * s, 0) * VERTICAL)
		deco(
			model,
			bead,
			Enum.PartType.Cylinder,
			Vector3.new(0.18 * s, 0.98 * s, 0.98 * s),
			Color3.fromRGB(230, 60, 90),
			top * CFrame.new(0, 0.2 * s, 0) * VERTICAL
		)
	elseif hat == "flower" then
		deco(model, bead, Enum.PartType.Ball, Vector3.one * 0.35 * s, Color3.fromRGB(255, 220, 60), top * CFrame.new(0, 0.12 * s, 0))
		for k = 0, 4 do
			local a = k * math.pi * 2 / 5
			deco(
				model,
				bead,
				Enum.PartType.Ball,
				Vector3.one * 0.32 * s,
				Color3.fromRGB(255, 255, 255),
				top * CFrame.new(math.cos(a) * 0.3 * s, 0.1 * s, math.sin(a) * 0.3 * s)
			)
		end
	elseif hat == "crown" then
		local gold = Config.GoldColor
		deco(
			model,
			bead,
			Enum.PartType.Cylinder,
			Vector3.new(0.3 * s, 1.0 * s, 1.0 * s),
			gold,
			top * CFrame.new(0, 0.12 * s, 0) * VERTICAL,
			Enum.Material.Metal
		)
		for k = 0, 4 do
			local a = k * math.pi * 2 / 5
			deco(
				model,
				bead,
				Enum.PartType.Ball,
				Vector3.one * 0.25 * s,
				gold,
				top * CFrame.new(math.cos(a) * 0.42 * s, 0.42 * s, math.sin(a) * 0.42 * s),
				Enum.Material.Metal
			)
		end
		deco(model, bead, Enum.PartType.Ball, Vector3.one * 0.22 * s, Color3.fromRGB(255, 80, 120), top * CFrame.new(0, 0.3 * s, -0.5 * s), Enum.Material.Neon)
	elseif hat == "antenna" then
		for _, side in { -1, 1 } do
			local tilt = CFrame.Angles(0, 0, math.rad(-18 * side))
			deco(model, bead, Enum.PartType.Block, Vector3.new(0.12 * s, 0.9 * s, 0.12 * s), Color3.fromRGB(60, 50, 80), top * CFrame.new(side * 0.25 * s, 0.4 * s, 0) * tilt)
			deco(model, bead, Enum.PartType.Ball, Vector3.one * 0.32 * s, Color3.fromRGB(120, 255, 160), top * CFrame.new(side * 0.42 * s, 0.88 * s, 0), Enum.Material.Neon)
		end
	elseif hat == "beanie" then
		local knit = Color3.fromRGB(140, 215, 255)
		deco(model, bead, Enum.PartType.Ball, Vector3.new(1.15, 0.75, 1.15) * s, knit, top * CFrame.new(0, 0.05 * s, 0))
		deco(model, bead, Enum.PartType.Cylinder, Vector3.new(0.25 * s, 1.18 * s, 1.18 * s), Color3.fromRGB(255, 255, 255), top * CFrame.new(0, -0.12 * s, 0) * VERTICAL)
		deco(model, bead, Enum.PartType.Ball, Vector3.one * 0.42 * s, Color3.fromRGB(255, 140, 190), top * CFrame.new(0, 0.5 * s, 0))
	elseif hat == "propeller" then
		local cap = Color3.fromRGB(255, 90, 90)
		deco(model, bead, Enum.PartType.Ball, Vector3.new(1.05, 0.55, 1.05) * s, cap, top * CFrame.new(0, 0, 0))
		deco(model, bead, Enum.PartType.Block, Vector3.new(0.08, 0.35, 0.08) * s, Color3.fromRGB(90, 90, 110), top * CFrame.new(0, 0.38 * s, 0))
		for k = 0, 1 do
			local blade = deco(
				model,
				bead,
				Enum.PartType.Block,
				Vector3.new(1.3 * s, 0.05 * s, 0.22 * s),
				if k == 0 then Color3.fromRGB(255, 220, 80) else Color3.fromRGB(90, 200, 255),
				top * CFrame.new(0, 0.56 * s, 0) * CFrame.Angles(0, k * math.pi / 2, 0)
			)
			blade.Name = "Propeller"
		end
	elseif hat == "headphones" then
		local band = Color3.fromRGB(190, 160, 255)
		-- a thin disc standing ear-to-ear: only its top arc pokes out above the head, like a band
		deco(
			model,
			bead,
			Enum.PartType.Cylinder,
			Vector3.new(0.14 * s, 1.75 * s, 1.75 * s),
			band,
			CFrame.new(0, 0.1 * s, 0) * CFrame.Angles(0, math.rad(90), 0),
			Enum.Material.SmoothPlastic
		)
		for _, side in { -1, 1 } do
			deco(
				model,
				bead,
				Enum.PartType.Cylinder,
				Vector3.new(0.32 * s, 0.62 * s, 0.62 * s),
				Color3.fromRGB(255, 120, 190),
				CFrame.new(side * 0.85 * s, 0.05 * s, 0)
			)
		end
	elseif hat == "halo" then
		local ring = deco(
			model,
			bead,
			Enum.PartType.Cylinder,
			Vector3.new(0.12 * s, 1.1 * s, 1.1 * s),
			Color3.fromRGB(255, 240, 150),
			top * CFrame.new(0, 0.7 * s, 0) * VERTICAL,
			Enum.Material.Neon
		)
		ring.Transparency = 0.15
	end
end

-- Thrift Boutique accessories (ReplicatedStorage.Art.Thrift, ThriftAccKit asset 72473928429535,
-- tools/blender/thrift_kit.py). <Kind>_<Colour> meshes are modelled around a head bead at s = 1
-- with Pivot_Head at the bead centre; D<Kind>_<Colour> are the same things on a shop hanger.
local thriftKit: Instance? = nil
function PepBuilder.thriftArt(): Instance?
	if not thriftKit or not thriftKit.Parent then
		local art = ReplicatedStorage:FindFirstChild("Art")
		thriftKit = art and art:FindFirstChild("Thrift")
	end
	return thriftKit
end

-- One accessory piece's look from its colour suffix (shared with the shop's hanger displays).
function PepBuilder.styleAccPart(p: BasePart, colour: string, item: Config.ThriftItem)
	p.Material = Enum.Material.SmoothPlastic
	p.Transparency = 0
	p.Reflectance = 0
	if colour == "A" then
		p.Color = item.colors[1]
	elseif colour == "B" then
		p.Color = item.colors[2] or item.colors[1]
	elseif colour == "C" then
		p.Color = item.colors[3] or item.colors[2] or item.colors[1]
	elseif colour == "Gold" then
		p.Color = Config.GoldColor
		p.Material = Enum.Material.Metal
	elseif colour == "Lens" then
		p.Color = item.lens or Color3.fromRGB(60, 40, 80)
		p.Material = Enum.Material.Glass
		p.Transparency = 0.2
		p.Reflectance = 0.15
	elseif colour == "Wood" then
		p.Color = Color3.fromRGB(236, 190, 140)
	end
end

-- Pieces worn around the base of the head.
local NECK_KINDS = { Scarf = true, Bandana = true, Bowtie = true, Collar = true, Lei = true, Pearls = true }

-- Some shapes (cloud, jellyfish, long crownsnakes) tuck a body bead in front of the neck, which
-- swallowed neck pieces whole. Returns how far (studs) to slide them forward so they sit on it.
local function neckNudge(model: Model, head: BasePart, pieces: { { cf: CFrame, size: Vector3 } }): number
	local front = math.huge -- most forward (-Z, the face side) point of the piece, head space
	for _, pc in pieces do
		local h = pc.size / 2
		for _, sx in { -1, 1 } do
			for _, sy in { -1, 1 } do
				for _, sz in { -1, 1 } do
					front = math.min(front, (pc.cf * Vector3.new(h.X * sx, h.Y * sy, h.Z * sz)).Z)
				end
			end
		end
	end
	local r = head.Size.X / 2
	local nudge = 0
	for _, b in model:GetChildren() do
		if b == head or not b:IsA("BasePart") or not string.match(b.Name, "^B%d+$") then
			continue
		end
		local l = head.CFrame:PointToObjectSpace(b.Position)
		-- only beads that reach back into the piece count: a bead floating well ahead of the neck
		-- (the ufo's saucer) would just drag the piece off the neck and still hide it
		local reachesBack = l.Z + b.Size.X / 2 > front
		if l.Y < -0.1 * r and l.Y > -2 * r and math.abs(l.X) < 1.3 * r and l.Z < 0.1 * r and reachesBack then
			nudge = math.max(nudge, front - (l.Z - b.Size.X / 2 - 0.05 * r))
		end
	end
	return math.min(nudge, 1.1 * r)
end

function PepBuilder.addAccessory(model: Model, bead: BasePart, acc: string, s: number)
	local item = Config.thriftItem(acc)
	local kit = PepBuilder.thriftArt()
	local pivot = kit and kit:FindFirstChild("Pivot_Head")
	if not item or not kit or not pivot or not pivot:IsA("BasePart") then
		return
	end
	local base = pivot.CFrame
	local templates: { { t: BasePart, colour: string, cf: CFrame, size: Vector3 } } = {}
	for _, t in kit:GetChildren() do
		if not t:IsA("BasePart") then
			continue
		end
		local group, colour = string.match(t.Name, "^(%w+)_(%w+)$")
		if group ~= item.kind or not colour then
			continue
		end
		local rel = base:ToObjectSpace(t.CFrame)
		table.insert(templates, { t = t, colour = colour, cf = CFrame.new(rel.Position * s) * rel.Rotation, size = t.Size * s })
	end
	local offset = CFrame.identity
	if NECK_KINDS[item.kind] then
		offset = CFrame.new(0, 0, -neckNudge(model, bead, templates))
	end
	for _, tp in templates do
		local t, colour = tp.t, tp.colour
		local p = t:Clone()
		p.Name = "Acc"
		p.Size = tp.size
		p.CFrame = bead.CFrame * offset * tp.cf
		PepBuilder.styleAccPart(p, colour, item)
		p.Anchored = false
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.Massless = true
		p.CastShadow = false
		p.Parent = model
		weld(bead, p)
	end
end

-- Mutation coat: tints every bead except the head (the head keeps rarity color for readability).
-- Rainbow beads get recolored every frame on the client (PepVisual/FeelController hue cycle).
local function applyMutation(model: Model, beads: { BasePart }, mutId: string)
	local mut = PepMath.mutation(mutId)
	if not mut then
		return
	end
	local n = #beads
	for i, bead in beads do
		if i == 1 then
			continue
		end
		if mut.id == "rainbow" then
			bead.Color = Color3.fromHSV(((i - 2) / math.max(1, n - 1)) % 1, 0.65, 1)
			bead.Material = Enum.Material.SmoothPlastic
		elseif mut.id == "lava" then
			bead.Color = bead.Color:Lerp(mut.color, 0.65)
			bead.Material = if i % 2 == 0 then Enum.Material.Neon else Enum.Material.Basalt
		elseif mut.id == "candy" then
			-- peppermint stripes: pink / white beads
			bead.Color = if i % 2 == 0 then Color3.fromRGB(255, 110, 170) else Color3.fromRGB(255, 250, 252)
			bead.Material = Enum.Material.SmoothPlastic
			bead.Reflectance = 0.15
		elseif mut.id == "electric" then
			bead.Color = if i % 2 == 0 then mut.color else bead.Color:Lerp(Color3.fromRGB(120, 200, 255), 0.5)
			bead.Material = if i % 2 == 0 then Enum.Material.Neon else Enum.Material.SmoothPlastic
		else
			bead.Color = bead.Color:Lerp(mut.color, 0.6)
			bead.Material = mut.material
		end
		if mut.id == "galaxy" or mut.id == "frost" then
			bead.Reflectance = 0.25
		end
	end
	local head = beads[1]
	if head then
		local textures = {
			frost = "rbxasset://textures/particles/sparkles_main.dds",
			lava = "rbxasset://textures/particles/fire_main.dds",
			rainbow = "rbxasset://textures/particles/sparkles_main.dds",
			galaxy = "rbxasset://textures/particles/sparkles_main.dds",
			candy = "rbxasset://textures/particles/sparkles_main.dds",
			electric = "rbxasset://textures/particles/sparkles_main.dds",
		}
		local colors = {
			frost = ColorSequence.new(Color3.fromRGB(230, 250, 255)),
			lava = ColorSequence.new(Color3.fromRGB(255, 170, 60), Color3.fromRGB(255, 60, 30)),
			rainbow = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 90, 90)),
				ColorSequenceKeypoint.new(0.33, Color3.fromRGB(255, 230, 90)),
				ColorSequenceKeypoint.new(0.66, Color3.fromRGB(90, 220, 255)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(200, 110, 255)),
			}),
			galaxy = ColorSequence.new(Color3.fromRGB(200, 180, 255), Color3.fromRGB(120, 200, 255)),
			candy = ColorSequence.new(Color3.fromRGB(255, 120, 180), Color3.fromRGB(255, 255, 255)),
			electric = ColorSequence.new(Color3.fromRGB(255, 250, 150), Color3.fromRGB(120, 220, 255)),
		}
		local e = Instance.new("ParticleEmitter")
		e.Name = "MutationFx"
		e.Texture = textures[mut.id]
		e.Color = colors[mut.id]
		e.LightEmission = if mut.id == "frost" then 0.3 else 1
		e.Size = if mut.id == "lava" then NumberSequence.new(0.5, 0) else NumberSequence.new(0.3, 0)
		e.Lifetime = NumberRange.new(0.6, 1.1)
		e.Rate = if mut.id == "lava" or mut.id == "electric" then 7 else 5
		e.Speed = if mut.id == "electric" then NumberRange.new(4, 7) else NumberRange.new(1, 2.5)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Acceleration = if mut.id == "frost" then Vector3.new(0, -3, 0) else Vector3.new(0, 2, 0)
		e.Parent = head
		local light = Instance.new("PointLight")
		light.Name = "MutationLight"
		light.Color = if mut.id == "rainbow" then Color3.fromRGB(255, 200, 255) else mut.color
		light.Range = 7
		light.Brightness = 0.9
		light.Parent = head
	end
	model:SetAttribute("Mutation", mut.id)
end

function PepBuilder.addFace(model: Model, bead: BasePart, s: number)
	local white = Color3.new(1, 1, 1)
	local black = Color3.fromRGB(25, 20, 35)
	for _, side in { -1, 1 } do
		local eye = deco(model, bead, Enum.PartType.Ball, Vector3.one * 0.55 * s, white, CFrame.new(side * 0.32 * s, 0.18 * s, -0.6 * s))
		eye.Name = "Eye"
		local pupil = deco(model, bead, Enum.PartType.Ball, Vector3.one * 0.3 * s, black, CFrame.new(side * 0.32 * s, 0.18 * s, -0.8 * s))
		pupil.Name = "Pupil"
		local cheek =
			deco(model, bead, Enum.PartType.Ball, Vector3.one * 0.28 * s, Color3.fromRGB(255, 150, 180), CFrame.new(side * 0.52 * s, -0.14 * s, -0.6 * s))
		cheek.Name = "Cheek"
	end
	local mouth = deco(model, bead, Enum.PartType.Ball, Vector3.one * 0.16 * s, black, CFrame.new(0, -0.18 * s, -0.78 * s))
	mouth.Name = "Mouth"
end

-- silhouette = true builds an all-dark, faceless version (Foldex "undiscovered" cards).
function PepBuilder.build(data: Types.PepData, silhouette: boolean?): Model
	local model = Instance.new("Model")
	model.Name = data.id
	local s = PepMath.rarityScale(data.rarity)
	local rarity = Config.Rarities[data.rarity] or Config.Rarities[1]

	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.one
	root.Transparency = 1
	root.CanCollide = false
	root.CanTouch = false
	root.CanQuery = false
	root.Massless = true
	root.Anchored = true
	root.CFrame = CFrame.new()
	root.Parent = model
	model.PrimaryPart = root

	local pts = PepBuilder.layout(data.shape, data.chain)
	local beadArt = pepArt("PepBead")
	local maxY = 0
	local beads: { BasePart } = {}
	for i, p in pts do
		local bead = Instance.new("Part")
		bead.Name = "B" .. i
		bead.Size = Vector3.one * BEAD * s
		if silhouette then
			bead.Color = Color3.fromRGB(30, 25, 45)
		elseif data.golden then
			bead.Color = Config.GoldColor
		elseif i == 1 then
			bead.Color = rarity.color -- the head bead shows rarity at a glance
		else
			bead.Color = Config.BeadColors[data.colors[i] or 1] or Config.BeadColors[1]
		end
		bead.Material = if data.golden and not silhouette then Enum.Material.Metal else Enum.Material.SmoothPlastic
		bead.Reflectance = if silhouette then 0 else 0.08
		if data.rarity == 8 and not silhouette and not data.golden then
			-- Secret: inky glass beads with a starlight sheen (the sparkles + light do the rest)
			bead.Color = if i == 1 then rarity.color else Color3.fromRGB(25, 20, 40):Lerp(bead.Color, 0.25)
			bead.Material = Enum.Material.Glass
			bead.Reflectance = 0.35
		end
		bead.TopSurface = Enum.SurfaceType.Smooth
		bead.BottomSurface = Enum.SurfaceType.Smooth
		bead.CanCollide = false
		bead.CanTouch = false
		bead.CanQuery = true
		bead.Massless = true
		bead.Anchored = false
		local mesh = Instance.new("SpecialMesh")
		if beadArt then
			-- FileMesh Scale is in mesh units, so fit it to the bead; the client squashes on top of this
			mesh.MeshType = Enum.MeshType.FileMesh
			mesh.MeshId = beadArt.MeshId
			mesh.Scale = bead.Size / beadArt.Size
		else
			mesh.MeshType = Enum.MeshType.Sphere
		end
		mesh.Parent = bead
		local c0 = CFrame.new(p * s + Vector3.new(0, BEAD * s / 2, 0))
		bead.CFrame = root.CFrame * c0
		bead.Parent = model
		local m = Instance.new("Motor6D")
		m.Name = "M" .. i
		m.Part0 = root
		m.Part1 = bead
		m.C0 = c0
		m.Parent = root
		beads[i] = bead
		maxY = math.max(maxY, c0.Position.Y + BEAD * s / 2)
	end

	addFoldPieces(model, beads, data, s, silhouette)

	local head = beads[1]
	if head and not silhouette then
		PepBuilder.addFace(model, head, s)
		local hat = data.hat
		if data.shape == "crownsnake" then
			hat = "crown"
		end
		if hat then
			PepBuilder.addHat(model, head, hat, s)
		end
		if data.acc then
			PepBuilder.addAccessory(model, head, data.acc, s)
		end
		if data.mut and not data.golden then
			applyMutation(model, beads, data.mut)
		end
		if rarity.glow or data.golden then
			local light = Instance.new("PointLight")
			light.Color = if data.golden then Config.GoldColor elseif data.rarity == 8 then Color3.new(1, 1, 1) else rarity.color
			light.Range = 6 + data.rarity
			light.Brightness = 1.2
			light.Parent = head
		end
		if data.rarity >= 5 or data.golden then
			local sp = Instance.new("ParticleEmitter")
			sp.Name = "Sparkle"
			sp.Texture = "rbxasset://textures/particles/sparkles_main.dds"
			sp.Color = ColorSequence.new(if data.golden then Config.GoldColor elseif data.rarity == 8 then Color3.new(1, 1, 1) else rarity.color)
			sp.LightEmission = 1
			sp.Size = NumberSequence.new(0.35, 0)
			sp.Lifetime = NumberRange.new(0.6, 1)
			sp.Rate = if data.rarity >= 7 then 10 else 4
			sp.Speed = NumberRange.new(1, 2)
			sp.SpreadAngle = Vector2.new(180, 180)
			sp.Parent = head
		end
	end

	model:SetAttribute("PepId", data.id)
	model:SetAttribute("Rarity", data.rarity)
	model:SetAttribute("Chain", data.chain)
	model:SetAttribute("Shape", data.shape)
	model:SetAttribute("Height", maxY)
	model:SetAttribute("Golden", data.golden == true)
	return model
end

return PepBuilder
