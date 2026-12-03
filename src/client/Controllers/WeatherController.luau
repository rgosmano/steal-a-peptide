--!strict
-- WeatherController: what the sky does when something big happens. One "look" at a time:
--   server weather   candy (sugar storm), frost (snow day), lava (embers + geysers), electric
--                    (rain + lightning bolts), rainbow (giant rainbows), galaxy (dusk + meteors)
--   events           golden (Golden Rush), coins (Coin Party), peprain (Pep Rain), luck (Lucky
--                    Belt), bandit (a raid is on)
-- A look tweens the clouds, haze, exposure and a colour grade, hangs "curtains" around the camera
-- (tall camera-facing Beams with a scrolling texture of rain, snow, sprinkles, glows or coins) and
-- may run a special (lightning, meteors, rainbows, geysers). Curtains are Beams rather than
-- ParticleEmitters on purpose: Roblox cuts particle emission to a few percent at low graphics
-- quality, which is what most phones run, and a Beam looks the same at every quality level.
-- Everything is client-side and restores itself. FeelController decides WHEN (it hears the
-- server's Fx events); this module decides HOW it looks.
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local State = require(script.Parent.Parent.State)

local WeatherController = {}

-- FeelController plugs a sound in here.
WeatherController.onThunder = function(_pos: Vector3) end

-- FeelController plugs SoundController in here: one-shot cues, the looped weather bed, ducking.
export type Audio = {
	play: (name: string, opts: any?) -> any,
	ambience: (name: string?) -> (),
	duck: (seconds: number) -> (),
}
WeatherController.audio = {
	play = function(_name: string, _opts: any?): any
		return nil
	end,
	ambience = function(_name: string?) end,
	duck = function(_seconds: number) end,
} :: Audio

-- 256 px tiles that wrap top-to-bottom (art/fx/tile_*.png)
local TEX = {
	rain = "rbxassetid://95846078977791",
	snow = "rbxassetid://72902655297556",
	sprinkle = "rbxassetid://74845915288234",
	dot = "rbxassetid://77120869413994",
	coin = "rbxassetid://74422645977231",
	fire = "rbxasset://textures/particles/fire_main.dds",
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end
local function solid(c: Color3): ColorSequence
	return ColorSequence.new(c)
end
local CANDY = ColorSequence.new({
	ColorSequenceKeypoint.new(0, rgb(255, 90, 160)),
	ColorSequenceKeypoint.new(0.25, rgb(255, 220, 80)),
	ColorSequenceKeypoint.new(0.5, rgb(90, 220, 255)),
	ColorSequenceKeypoint.new(0.75, rgb(140, 255, 120)),
	ColorSequenceKeypoint.new(1, rgb(190, 120, 255)),
})

type Curtain = {
	texture: string,
	color: ColorSequence,
	speed: number, -- studs per second; positive falls, negative rises
	alpha: number, -- Beam transparency (0 = solid)
	glow: number?, -- LightEmission
	count: number?, -- how many sheets hang around the camera (default 9)
	tile: number?, -- studs one texture tile covers (default 30); smaller = finer flakes
}
type Look = {
	tint: Color3,
	sat: number,
	bright: number?,
	exposure: number?, -- added to Lighting.ExposureCompensation
	clouds: { cover: number, density: number, color: Color3 }?,
	haze: { density: number, haze: number, color: Color3 }?,
	sunRays: number?,
	curtains: { Curtain },
	special: string?,
	ambience: string?, -- looped bed while the look lasts (an AudioConfig cue)
	sting: string?, -- one-shot cue when the look begins
}

-- deep blue-grey: pale rain disappears against the pastel world
local RAIN: Curtain = { texture = TEX.rain, color = solid(rgb(92, 112, 178)), speed = 78, alpha = 0.12, count = 12 }

local LOOKS: { [string]: Look } = {
	candy = {
		tint = rgb(255, 224, 240),
		ambience = "AmbWind",
		sting = "StingCandy",
		sat = 0.22,
		clouds = { cover = 0.8, density = 0.6, color = rgb(255, 190, 225) },
		haze = { density = 0.24, haze = 0.8, color = rgb(255, 214, 236) },
		curtains = { { texture = TEX.sprinkle, color = CANDY, speed = 16, alpha = 0.1, tile = 15, count = 12 } },
	},
	frost = {
		tint = rgb(220, 236, 255),
		ambience = "AmbWind",
		sat = -0.12,
		clouds = { cover = 0.85, density = 0.75, color = rgb(240, 246, 255) },
		haze = { density = 0.34, haze = 1.6, color = rgb(232, 242, 255) },
		curtains = { { texture = TEX.snow, color = solid(rgb(255, 255, 255)), speed = 8, alpha = 0.05, count = 12, tile = 18 } },
	},
	lava = {
		tint = rgb(255, 206, 176),
		ambience = "AmbLava",
		sat = 0.1,
		clouds = { cover = 0.9, density = 0.85, color = rgb(150, 80, 70) },
		haze = { density = 0.3, haze = 1.8, color = rgb(255, 160, 110) },
		curtains = {
			{ texture = TEX.dot, color = ColorSequence.new(rgb(255, 70, 30), rgb(255, 200, 80)), speed = -9, alpha = 0.1, glow = 1, count = 8 },
			{ texture = TEX.dot, color = solid(rgb(120, 105, 110)), speed = 5, alpha = 0.35, count = 4 },
		},
		special = "geysers",
	},
	electric = {
		tint = rgb(176, 186, 222),
		ambience = "AmbRainStorm",
		sat = -0.2,
		bright = -0.06,
		exposure = -0.25,
		clouds = { cover = 1, density = 0.95, color = rgb(95, 100, 130) },
		haze = { density = 0.38, haze = 2.2, color = rgb(150, 160, 195) },
		curtains = { RAIN },
		special = "lightning",
	},
	rainbow = {
		tint = rgb(255, 240, 255),
		ambience = "AmbRain",
		sting = "StingRainbow",
		sat = 0.35,
		clouds = { cover = 0.45, density = 0.5, color = rgb(255, 255, 255) },
		curtains = {
			{ texture = TEX.rain, color = CANDY, speed = 58, alpha = 0.35, glow = 0.5, count = 7 },
			{ texture = TEX.dot, color = CANDY, speed = 10, alpha = 0.15, glow = 1, count = 5 },
		},
		special = "rainbow",
	},
	galaxy = {
		tint = rgb(170, 160, 245),
		sting = "StingGalaxy",
		sat = 0.08,
		bright = -0.08,
		exposure = -0.45,
		clouds = { cover = 0.25, density = 0.4, color = rgb(120, 110, 190) },
		haze = { density = 0.3, haze = 1, color = rgb(110, 95, 190) },
		curtains = { { texture = TEX.dot, color = solid(rgb(215, 225, 255)), speed = 1.2, alpha = 0.1, glow = 1 } },
		special = "meteors",
	},
	golden = {
		tint = rgb(255, 238, 180),
		sting = "StingGolden",
		sat = 0.2,
		sunRays = 0.22,
		clouds = { cover = 0.6, density = 0.5, color = rgb(255, 224, 150) },
		curtains = { { texture = TEX.dot, color = solid(rgb(255, 220, 110)), speed = 8, alpha = 0.1, glow = 1 } },
	},
	coins = {
		tint = rgb(255, 244, 205),
		sting = "StingCoins",
		special = "coins",
		sat = 0.12,
		curtains = { { texture = TEX.coin, color = solid(rgb(255, 255, 255)), speed = 24, alpha = 0.02, count = 12, tile = 14 } },
	},
	peprain = {
		tint = rgb(205, 212, 238),
		ambience = "AmbRain",
		sat = -0.08,
		clouds = { cover = 0.95, density = 0.85, color = rgb(170, 175, 205) },
		haze = { density = 0.3, haze = 1.4, color = rgb(190, 198, 225) },
		curtains = { RAIN },
	},
	luck = {
		tint = rgb(220, 255, 226),
		sting = "StingLuck",
		sat = 0.16,
		curtains = { { texture = TEX.dot, color = ColorSequence.new(rgb(255, 235, 120), rgb(120, 255, 150)), speed = -7, alpha = 0.1, glow = 1, count = 8 } },
	},
	bandit = {
		tint = rgb(205, 186, 236),
		sting = "StingBandit",
		sat = -0.05,
		bright = -0.05,
		exposure = -0.3,
		clouds = { cover = 0.9, density = 0.8, color = rgb(120, 95, 160) },
		haze = { density = 0.34, haze = 1.6, color = rgb(150, 125, 190) },
		curtains = {},
	},
}

-- ---------- state ----------

local token = 0
local currentKind: string? = nil
local cc: ColorCorrectionEffect? = nil
local folder: Folder? = nil
local base: { [string]: any }? = nil

local function sky(): (Atmosphere?, Clouds?, SunRaysEffect?)
	return Lighting:FindFirstChildOfClass("Atmosphere"), Workspace.Terrain:FindFirstChildOfClass("Clouds"), Lighting:FindFirstChildOfClass("SunRaysEffect")
end

-- What the sky looked like before any weather (captured once, the first time weather starts).
local function captureBase()
	if base then
		return
	end
	local atmo, clouds, rays = sky()
	base = {
		exposure = Lighting.ExposureCompensation,
		atmoDensity = atmo and atmo.Density,
		atmoHaze = atmo and atmo.Haze,
		atmoColor = atmo and atmo.Color,
		cloudCover = clouds and clouds.Cover,
		cloudDensity = clouds and clouds.Density,
		cloudColor = clouds and clouds.Color,
		rays = rays and rays.Intensity,
	}
end

local function tween(inst: Instance?, seconds: number, props: { [string]: any })
	if inst then
		TweenService:Create(inst, TweenInfo.new(seconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), props):Play()
	end
end

local function applySky(look: Look?, seconds: number)
	local b = base
	if not b then
		return
	end
	local atmo, clouds, rays = sky()
	tween(Lighting, seconds, { ExposureCompensation = b.exposure + (if look and look.exposure then look.exposure else 0) })
	if atmo then
		local h = look and look.haze
		tween(atmo, seconds, { Density = if h then h.density else b.atmoDensity, Haze = if h then h.haze else b.atmoHaze, Color = if h then h.color else b.atmoColor })
	end
	if clouds then
		local c = look and look.clouds
		tween(clouds, seconds, { Cover = if c then c.cover else b.cloudCover, Density = if c then c.density else b.cloudDensity, Color = if c then c.color else b.cloudColor })
	end
	if rays then
		tween(rays, seconds, { Intensity = if look and look.sunRays then look.sunRays else b.rays })
	end
end

-- ---------- curtains ----------

local TILE = 30 -- studs one texture tile covers, across and down
local TOP, BOTTOM = 46, -2 -- world heights a curtain hangs between

-- A Beam's transparency along its length: clear at both ends, `alpha` in the middle.
local function fadeEnds(alpha: number): NumberSequence
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.12, alpha),
		NumberSequenceKeypoint.new(0.85, alpha),
		NumberSequenceKeypoint.new(1, 1),
	})
end

-- Hang one kind of curtain: `count` sheets scattered 12 to 42 studs out from the anchor.
local function hang(anchor: Part, c: Curtain, calm: boolean)
	local n = c.count or 9
	if calm then
		n = math.max(3, n // 2)
	end
	for i = 1, n do
		local a = (i / n) * math.pi * 2 + math.random() * 0.6
		local r = 12 + 30 * ((i * 0.618) % 1)
		local tile = c.tile or TILE
		local x, z = math.cos(a) * r, math.sin(a) * r
		local top, bottom = Instance.new("Attachment"), Instance.new("Attachment")
		top.Position = Vector3.new(x, TOP, z)
		bottom.Position = Vector3.new(x, BOTTOM, z)
		top.Parent = anchor
		bottom.Parent = anchor
		local b = Instance.new("Beam")
		-- a Beam's texture travels from Attachment0 to Attachment1: top first for things that fall,
		-- bottom first for things that rise
		b.Attachment0 = if c.speed >= 0 then top else bottom
		b.Attachment1 = if c.speed >= 0 then bottom else top
		b.FaceCamera = true
		b.Segments = 8 -- a 1-segment Beam only samples transparency at its ends, which are faded out
		b.Width0 = tile
		b.Width1 = tile
		b.Texture = c.texture
		b.TextureMode = Enum.TextureMode.Wrap
		-- every sheet a little different, so they never line up or fall in step
		b.TextureLength = tile * (0.85 + 0.3 * math.random())
		b.TextureSpeed = math.abs(c.speed) / tile * (0.85 + 0.3 * math.random())
		b.Color = c.color
		b.Transparency = fadeEnds(1)
		b.LightEmission = c.glow or 0
		b.LightInfluence = 0
		b:SetAttribute("Alpha", c.alpha)
		b.Parent = anchor
	end
end

-- Fade every curtain under `root` in (to its own alpha) or out (to clear) over `seconds`.
local function fadeCurtains(root: Instance, appear: boolean, seconds: number)
	task.spawn(function()
		local steps = 8
		for s = 1, steps do
			local k = if appear then s / steps else 1 - s / steps
			for _, d in root:GetDescendants() do
				if d:IsA("Beam") then
					local alpha = (d:GetAttribute("Alpha") :: number?) or 0.3
					d.Transparency = fadeEnds(1 - (1 - alpha) * k)
				end
			end
			task.wait(seconds / steps)
		end
	end)
end

local function fxPart(size: Vector3, cf: CFrame, color: Color3): Part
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
	p.Parent = folder
	return p
end

-- A point on the ground somewhere around the camera.
local function nearby(radius: number): Vector3
	local cam = Workspace.CurrentCamera
	local c = if cam then cam.CFrame.Position else Vector3.zero
	local a, r = math.random() * math.pi * 2, radius * (0.25 + 0.75 * math.random())
	return Vector3.new(c.X + math.cos(a) * r, 0, c.Z + math.sin(a) * r)
end

-- ---------- specials ----------

local function lightning(my: number)
	while my == token do
		task.wait(2.5 + math.random() * 3.5)
		if my ~= token or not folder then
			break
		end
		local hit = nearby(110)
		local top = hit + Vector3.new((math.random() - 0.5) * 30, 130, (math.random() - 0.5) * 30)
		local parts: { Part } = {}
		local prev = top
		local steps = 9
		for i = 1, steps do
			local a = i / steps
			local jag = if i == steps then 0 else 9 * (1 - a * 0.5)
			local nextPoint = top:Lerp(hit, a) + Vector3.new((math.random() - 0.5) * jag, 0, (math.random() - 0.5) * jag)
			local len = (nextPoint - prev).Magnitude
			table.insert(parts, fxPart(Vector3.new(1.1, 1.1, len), CFrame.lookAt((prev + nextPoint) / 2, nextPoint), rgb(255, 250, 205)))
			if i == 4 then -- one side branch
				local tip = nextPoint + Vector3.new((math.random() - 0.5) * 40, -22, (math.random() - 0.5) * 40)
				table.insert(parts, fxPart(Vector3.new(0.6, 0.6, (tip - nextPoint).Magnitude), CFrame.lookAt((tip + nextPoint) / 2, tip), rgb(255, 250, 205)))
			end
			prev = nextPoint
		end
		local glow = Instance.new("PointLight")
		glow.Color = rgb(255, 245, 200)
		glow.Brightness = 6
		glow.Range = 60
		glow.Parent = parts[#parts]
		if cc then
			cc.Brightness = (LOOKS.electric.bright or 0) + 0.32
			tween(cc, 0.45, { Brightness = LOOKS.electric.bright or 0 })
		end
		WeatherController.onThunder(hit)
		task.delay(0.07, function()
			for _, p in parts do
				p.Transparency = 0.6
			end
		end)
		task.delay(0.12, function()
			for _, p in parts do
				p.Transparency = 0
			end
		end)
		task.delay(0.24, function()
			for _, p in parts do
				p:Destroy()
			end
		end)
	end
end

local function meteors(my: number)
	while my == token do
		task.wait(0.7 + math.random() * 1.1)
		if my ~= token or not folder then
			break
		end
		local cam = Workspace.CurrentCamera
		local c = if cam then cam.CFrame.Position else Vector3.zero
		local from = c + Vector3.new((math.random() - 0.5) * 260, 95 + math.random() * 45, (math.random() - 0.5) * 260)
		local to = from + Vector3.new(-110 - math.random() * 50, -70 - math.random() * 25, 55 * (math.random() - 0.5))
		local rock = fxPart(Vector3.one * 2.4, CFrame.new(from), rgb(205, 222, 255))
		rock.Shape = Enum.PartType.Ball
		local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
		a0.Position = Vector3.new(0, 1, 0)
		a1.Position = Vector3.new(0, -1, 0)
		a0.Parent = rock
		a1.Parent = rock
		local trail = Instance.new("Trail")
		trail.Attachment0 = a0
		trail.Attachment1 = a1
		trail.Lifetime = 0.55
		trail.LightEmission = 1
		trail.Color = ColorSequence.new(rgb(235, 240, 255), rgb(150, 120, 255))
		trail.Transparency = NumberSequence.new(0.1, 1)
		trail.WidthScale = NumberSequence.new(1, 0)
		trail.Parent = rock
		WeatherController.audio.play("MeteorWhoosh", { jitter = 2, volume = 0.6 + math.random() * 0.4 })
		TweenService:Create(rock, TweenInfo.new(1.15, Enum.EasingStyle.Linear), { CFrame = CFrame.new(to) }):Play()
		task.delay(1.15, function()
			rock.Transparency = 1
			task.delay(0.6, function()
				rock:Destroy()
			end)
		end)
	end
end

-- Giant rainbows behind both rows of Labs, borrowed from the spawn arch's bands.
local function rainbows(_my: number)
	local world = Workspace:FindFirstChild("World")
	local decor = world and world:FindFirstChild("Decor")
	if not decor or not folder then
		return
	end
	local bands: { BasePart } = {}
	for _, d in decor:GetChildren() do
		if d.Name == "ArchBand" and d:IsA("BasePart") then
			table.insert(bands, d)
		end
	end
	table.sort(bands, function(a, b)
		return a.Size.X > b.Size.X
	end)
	for _, z in { -168, 168 } do
		for i, band in bands do
			local k = 1 - (i - 1) * 0.1
			local arc = band:Clone()
			arc.Name = "SkyRainbow"
			arc.Size = Vector3.new(280 * k, 140 * k, 5)
			arc.CFrame = CFrame.new(0, 70 * k - 6, z)
			arc.Transparency = 1
			arc.CastShadow = false
			arc.CanCollide = false
			arc.CanQuery = false
			arc.CanTouch = false
			arc.Parent = folder
			tween(arc, 3, { Transparency = 0.3 })
		end
	end
end

local function geysers(my: number)
	while my == token do
		task.wait(1.4 + math.random() * 1.8)
		if my ~= token or not folder then
			break
		end
		local at = nearby(70)
		local vent = Instance.new("Attachment")
		vent.WorldPosition = at + Vector3.new(0, 0.5, 0)
		vent.Parent = Workspace.Terrain
		local e = Instance.new("ParticleEmitter")
		e.Texture = TEX.fire
		e.Color = ColorSequence.new(rgb(255, 210, 90), rgb(255, 70, 30))
		e.Size = NumberSequence.new(2.4, 0.4)
		e.Lifetime = NumberRange.new(0.7, 1.2)
		e.Speed = NumberRange.new(22, 34)
		e.SpreadAngle = Vector2.new(14, 14)
		e.EmissionDirection = Enum.NormalId.Top
		e.Acceleration = Vector3.new(0, -34, 0)
		e.LightEmission = 1
		e.Rate = 0
		e.Parent = vent
		local glow = Instance.new("PointLight")
		glow.Color = rgb(255, 150, 60)
		glow.Brightness = 3
		glow.Range = 26
		glow.Parent = vent
		e:Emit(26)
		WeatherController.audio.play("GeyserBurst", { at = vent.WorldPosition, jitter = 2 })
		tween(glow, 1, { Brightness = 0 })
		task.delay(1.6, function()
			vent:Destroy()
		end)
	end
end

-- Coin Party: coins keep clinking down around you while the shower lasts.
local function coinClinks(my: number)
	while my == token do
		task.wait(0.35 + math.random() * 0.5)
		if my ~= token then
			break
		end
		WeatherController.audio.play("CoinShower", { jitter = 3, volume = 0.6 + math.random() * 0.4 })
	end
end

local SPECIALS: { [string]: (number) -> () } = { lightning = lightning, meteors = meteors, rainbow = rainbows, geysers = geysers, coins = coinClinks }

-- ---------- start / stop ----------

local function clear(seconds: number)
	token += 1
	currentKind = nil
	local oldCc, oldFolder = cc, folder
	cc, folder = nil, nil
	if oldCc then
		tween(oldCc, seconds, { TintColor = Color3.new(1, 1, 1), Saturation = 0, Brightness = 0 })
		task.delay(seconds + 0.1, function()
			oldCc:Destroy()
		end)
	end
	if oldFolder then
		fadeCurtains(oldFolder, false, seconds)
		for _, d in oldFolder:GetDescendants() do
			if d:IsA("BasePart") and d.Name == "SkyRainbow" then
				tween(d, seconds, { Transparency = 1 })
			end
		end
		task.delay(seconds + 0.3, function()
			oldFolder:Destroy()
		end)
	end
end

-- Stops `kind` (or whatever is running when kind is nil). If the server still has weather or a
-- Golden Rush going underneath an event that just ended, that look comes back.
function WeatherController.stop(kind: string?)
	if not currentKind or (kind and kind ~= currentKind) then
		return
	end
	local ended = currentKind
	clear(2.5)
	applySky(nil, 3)
	WeatherController.audio.ambience(nil)
	local under: string? = nil
	if Workspace:GetAttribute("GoldenRush") == true then
		under = "golden"
	elseif type(Workspace:GetAttribute("Weather")) == "string" then
		under = Workspace:GetAttribute("Weather") :: string
	end
	if under and under ~= ended and LOOKS[under] then
		WeatherController.start(under, nil, true)
	end
end

-- Starts a look. `seconds` makes it end by itself (events); weather is ended by the server.
-- `resumed` = picking a look back up (an event ended on top of it, or a late join): no sting.
function WeatherController.start(kind: string, seconds: number?, resumed: boolean?)
	local look = LOOKS[kind]
	if not look then
		return
	end
	captureBase()
	clear(1)
	local my = token
	currentKind = kind
	local calm = State.settings.reduceMotion == true

	local grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "WeatherTint"
	grade.Parent = Lighting
	cc = grade
	tween(grade, 2.5, { TintColor = look.tint, Saturation = look.sat, Brightness = look.bright or 0 })
	applySky(look, 3)
	WeatherController.audio.ambience(look.ambience)
	if look.sting and not resumed then
		WeatherController.audio.play(look.sting, { jitter = 0 })
		WeatherController.audio.duck(3)
	end

	local f = Instance.new("Folder")
	f.Name = "Weather"
	f.Parent = Workspace
	folder = f
	-- the curtains hang from one invisible anchor that keeps up with the camera in jumps, so
	-- walking moves you through the sheets instead of dragging them along
	local anchor = Instance.new("Part")
	anchor.Name = "Anchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	local cam0 = Workspace.CurrentCamera
	local p0 = if cam0 then cam0.CFrame.Position else Vector3.zero
	anchor.CFrame = CFrame.new(p0.X, 0, p0.Z)
	anchor.Parent = f
	for _, c in look.curtains do
		hang(anchor, c, calm)
	end
	fadeCurtains(f, true, 2)
	task.spawn(function()
		while my == token and f.Parent do
			local cam = Workspace.CurrentCamera
			if cam then
				local p = cam.CFrame.Position
				local at = anchor.Position
				if math.abs(p.X - at.X) > 9 or math.abs(p.Z - at.Z) > 9 then
					anchor.CFrame = CFrame.new(p.X, 0, p.Z)
				end
			end
			task.wait(0.2)
		end
	end)
	local special = look.special and SPECIALS[look.special]
	if special and not (calm and look.special ~= "rainbow") then
		task.spawn(special, my)
	end
	if seconds then
		task.delay(seconds, function()
			if my == token then
				WeatherController.stop(kind)
			end
		end)
	end
end

-- For players who join in the middle of something.
function WeatherController.resume()
	if Workspace:GetAttribute("GoldenRush") == true then
		WeatherController.start("golden", nil, true)
	elseif type(Workspace:GetAttribute("Weather")) == "string" then
		WeatherController.start(Workspace:GetAttribute("Weather") :: string, nil, true)
	end
end

return WeatherController
