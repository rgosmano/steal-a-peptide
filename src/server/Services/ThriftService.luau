--!strict
-- ThriftService: Lunette's Thrift Boutique.
--  * Talking to Lunette (MerchantService) warps you into a little shop that floats far above the
--    map (Config.Thrift.origin); the arched door inside warps you back to her stall.
--  * Every player has their OWN rack stock: Config.Thrift.slots one-of-a-kind accessories rolled
--    from what they don't own yet (weighted by tier). What you buy leaves your rack; fresh finds
--    arrive every restockSeconds. Coins only, cosmetic only, prices always shown.
--  * The shop and its props are built here from ServerStorage.Art.ThriftShop (ThriftShopKit,
--    tools/blender/thrift_kit.py). The hangers themselves are client-side (ThriftController), so
--    each player sees their own stock; the server only publishes the 12 slot positions.
--  * SetAcc puts an owned accessory on one of your Peps (Pep menu → Style).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local PepBuilder = require(Shared.Util.PepBuilder)
local RateLimiter = require(Shared.Util.RateLimiter)
local Remotes = require(Shared.Util.Remotes)

local ThriftService = {}
local S: any
local fx: RemoteEvent
local T = Config.Thrift
local buyLimiter = RateLimiter.new(2, 3)
local accLimiter = RateLimiter.new(1.5, 4)
local doorLimiter = RateLimiter.new(0.5, 1)
local rng = Random.new()

type Stock = { items: { string | false }, restockAt: number }
local stock: { [Player]: Stock } = {}
local inside: { [Player]: boolean } = {}
local warping: { [Player]: boolean } = {}
local origin = CFrame.new(T.origin)
local spawnCf = origin * CFrame.lookAt(Vector3.new(0, 3.5, 14.5), Vector3.new(0, 3.5, 0))

-- prop, position (from the floor centre), the way its front faces
local LAYOUT: { { any } } = {
	{ "Door", Vector3.new(0, 0, 19.6), Vector3.new(0, 0, -1) },
	{ "Sign", Vector3.new(0, 11.6, -19.55), Vector3.new(0, 0, 1) },
	{ "Rack", Vector3.new(-13, 0, -2), Vector3.new(0.22, 0, 1), "Cozy Corner" },
	{ "Rack", Vector3.new(0, 0, -6), Vector3.new(0, 0, 1), "Fresh Finds" },
	{ "Rack", Vector3.new(13, 0, -2), Vector3.new(-0.22, 0, 1), "Sparkle Rack" },
	{ "Counter", Vector3.new(-23.4, 0, -11), Vector3.new(1, 0, 0) },
	{ "Shelf", Vector3.new(-8, 0, -19.1), Vector3.new(0, 0, 1) },
	{ "Shelf", Vector3.new(8, 0, -19.1), Vector3.new(0, 0, 1) },
	{ "Fitting", Vector3.new(24.9, 0, -14), Vector3.new(-1, 0, 0) },
	{ "Mirror", Vector3.new(27.1, 0, -1), Vector3.new(-1, 0, 0) },
	{ "Pouf", Vector3.new(22.6, 0, -1), Vector3.new(-1, 0, 0) },
	{ "Dummy", Vector3.new(-9, 0, 11.5), Vector3.new(0.35, 0, 1), { "cape_hero", "specs_round" } },
	{ "Dummy", Vector3.new(9, 0, 11.5), Vector3.new(-0.35, 0, 1), { "scarf_berry", "shades_star" } },
	{ "Bin", Vector3.new(-21, 0, 9), Vector3.new(0.6, 0, 1) },
	{ "Plant", Vector3.new(-25.4, 0, 17.6), Vector3.new(0, 0, 1) },
	{ "Plant", Vector3.new(25.4, 0, 17.6), Vector3.new(0, 0, 1) },
	{ "Plant", Vector3.new(14.5, 0, -18.4), Vector3.new(0, 0, 1) },
	{ "Plant", Vector3.new(-25.4, 0, -18.4), Vector3.new(0, 0, 1) },
	{ "Easel", Vector3.new(6, 0, 9.5), Vector3.new(-0.25, 0, 1) },
	{ "Lamp", Vector3.new(-13, 16, -2), Vector3.new(0, 0, 1) },
	{ "Lamp", Vector3.new(0, 16, -6), Vector3.new(0, 0, 1) },
	{ "Lamp", Vector3.new(13, 16, -2), Vector3.new(0, 0, 1) },
	{ "Lamp", Vector3.new(-19, 16, 9), Vector3.new(0, 0, 1) },
	{ "Lamp", Vector3.new(19, 16, 9), Vector3.new(0, 0, 1) },
	{ "Rug", Vector3.new(0, 0, 5), Vector3.new(0, 0, 1) },
	{ "Window", Vector3.new(-27.8, 0, 2), Vector3.new(1, 0, 0) },
	{ "Window", Vector3.new(27.8, 0, 10), Vector3.new(-1, 0, 0) },
}

local COLORS: { [string]: Color3 } = {
	Wood = Color3.fromRGB(232, 178, 128),
	WoodDark = Color3.fromRGB(176, 114, 88),
	Cream = Color3.fromRGB(255, 246, 236),
	Pink = Color3.fromRGB(240, 96, 156),
	Rose = Color3.fromRGB(255, 165, 198),
	Gold = Color3.fromRGB(245, 192, 72),
	Dark = Color3.fromRGB(70, 36, 44),
	Leaf = Color3.fromRGB(110, 200, 120),
	Sky = Color3.fromRGB(190, 232, 255),
	Mint = Color3.fromRGB(160, 235, 200),
	Butter = Color3.fromRGB(255, 225, 130),
	Lilac = Color3.fromRGB(200, 170, 255),
	Aqua = Color3.fromRGB(125, 215, 255),
	Mirror = Color3.fromRGB(215, 232, 245),
	Glow = Color3.fromRGB(255, 226, 150),
	Foam = Color3.fromRGB(250, 238, 228),
}
-- props you bump into (rugs, lamps, curtains, the sign and windows you don't)
local SOLID: { [string]: boolean } =
	{ Counter = true, Shelf = true, Door = true, Bin = true, Pouf = true, Dummy = true, Rack = true, Mirror = true, Plant = true, Easel = true }

function ThriftService.init(services)
	S = services
	fx = Remotes.get("Fx")
end

-- ---------- building ----------

local function block(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, collide: boolean?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = collide ~= false
	p.CanQuery = collide ~= false
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- A text face on an invisible board (front = the part's LookVector side).
local function textBoard(parent: Instance, name: string, cf: CFrame, size: Vector2, text: string, color: Color3, stroke: Color3?): TextLabel
	local p = block(parent, name, Vector3.new(size.X, size.Y, 0.05), cf * CFrame.new(0, 0, -0.04), Color3.new(1, 1, 1), nil, false)
	p.Transparency = 1
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 60
	gui.LightInfluence = 0.15
	gui.Parent = p
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = color
	label.TextStrokeColor3 = stroke or Color3.fromRGB(255, 245, 230)
	label.TextStrokeTransparency = if stroke then 0 else 1
	label.Parent = gui
	return label
end

local function shell(parent: Instance)
	local W, H, D = T.size.X, T.size.Y, T.size.Z
	local wall = Color3.fromRGB(255, 206, 222)
	local stripe = Color3.fromRGB(255, 232, 240)
	local wood = Color3.fromRGB(236, 190, 145)
	local cream = Color3.fromRGB(255, 246, 236)
	block(parent, "Floor", Vector3.new(W + 2, 1, D + 2), origin * CFrame.new(0, -0.5, 0), Color3.fromRGB(222, 166, 116), Enum.Material.WoodPlanks)
	local ceiling = block(parent, "Ceiling", Vector3.new(W + 2, 1, D + 2), origin * CFrame.new(0, H + 0.5, 0), cream)
	local fill = Instance.new("SurfaceLight")
	fill.Face = Enum.NormalId.Bottom
	fill.Brightness = 0.7 -- softer: with sky light off indoors (ThriftController), 1.6 made hot spots
	fill.Range = 24
	fill.Angle = 120
	fill.Color = Color3.fromRGB(255, 236, 220)
	fill.Parent = ceiling
	for _, z in { -12, -4, 4, 12 } do
		block(parent, "Beam", Vector3.new(W, 0.7, 0.9), origin * CFrame.new(0, H - 0.35, z), wood)
	end
	-- four walls: (centre, length, the way the inside faces)
	local walls = {
		{ Vector3.new(0, 0, -D / 2), W, Vector3.new(0, 0, 1) },
		{ Vector3.new(0, 0, D / 2), W, Vector3.new(0, 0, -1) },
		{ Vector3.new(-W / 2, 0, 0), D, Vector3.new(1, 0, 0) },
		{ Vector3.new(W / 2, 0, 0), D, Vector3.new(-1, 0, 0) },
	}
	for i, w in walls do
		local at: Vector3, len: number, inward: Vector3 = w[1], w[2], w[3]
		-- local frame: X along the wall, -Z = into the room
		local f = origin * CFrame.lookAt(at, at + inward)
		block(parent, "Wall" .. i, Vector3.new(len + 2, H, 1), f * CFrame.new(0, H / 2, 0.5), wall)
		block(parent, "Wainscot", Vector3.new(len, 4.2, 0.3), f * CFrame.new(0, 2.1, -0.15), wood)
		block(parent, "Rail", Vector3.new(len, 0.4, 0.55), f * CFrame.new(0, 4.3, -0.27), cream)
		block(parent, "Baseboard", Vector3.new(len, 0.6, 0.5), f * CFrame.new(0, 0.3, -0.25), Color3.fromRGB(196, 136, 100))
		block(parent, "Crown", Vector3.new(len, 0.6, 0.7), f * CFrame.new(0, H - 0.3, -0.35), cream)
		for x = -len / 2 + 1.5, len / 2 - 1.5, 3 do
			block(parent, "Stripe", Vector3.new(0.9, H - 5.1, 0.06), f * CFrame.new(x, 4.5 + (H - 5.1) / 2, -0.03), stripe, nil, false)
		end
		for x = -len / 2 + 3.5, len / 2 - 3.5, 7 do
			block(parent, "Panel", Vector3.new(5, 2.6, 0.08), f * CFrame.new(x, 2.1, -0.33), Color3.fromRGB(245, 205, 165), nil, false)
		end
	end
end

-- Builds every prop from the kit. Returns world CFrames of the extra pivots, per placement.
local function buildProps(parent: Instance): { any }
	local kit = ServerStorage:FindFirstChild("Art") and (ServerStorage :: any).Art:FindFirstChild("ThriftShop")
	local placed = {}
	if not kit then
		warn("[ThriftService] ServerStorage.Art.ThriftShop is missing; the shop has no props")
		return placed
	end
	local groups: { [string]: { BasePart } } = {}
	local pivots: { [string]: BasePart } = {}
	for _, t in kit:GetChildren() do
		if t:IsA("BasePart") then
			local group, colour = string.match(t.Name, "^(%w+)_(%w+)$")
			if group == "Pivot" and colour then
				pivots[colour] = t
			elseif group then
				groups[group] = groups[group] or {}
				table.insert(groups[group], t)
			end
		end
	end
	for n, entry in LAYOUT do
		local kind: string, pos: Vector3, face: Vector3 = entry[1], entry[2], entry[3]
		local base = pivots[kind]
		if not base or not groups[kind] then
			continue
		end
		local cf = origin * CFrame.lookAt(pos, pos + face)
		local model = Instance.new("Model")
		model.Name = kind .. n
		for _, t in groups[kind] do
			local colour = string.match(t.Name, "_(%w+)$") or ""
			local p = t:Clone()
			p.CFrame = cf * base.CFrame:ToObjectSpace(t.CFrame)
			p.Anchored = true
			p.CanCollide = SOLID[kind] == true and colour ~= "Glow" and colour ~= "Sky"
			p.CanQuery = p.CanCollide
			p.CanTouch = false
			p.CastShadow = colour ~= "Glow" and colour ~= "Sky" and kind ~= "Rug"
			p.Color = COLORS[colour] or p.Color
			p.Material = if colour == "Glow" or colour == "Sky" then Enum.Material.Neon else Enum.Material.SmoothPlastic
			p.Reflectance = if colour == "Gold" then 0.15 elseif colour == "Mirror" then 0.55 else 0
			p.Transparency = if colour == "Sky" then 0.1 else 0
			if colour == "Glow" then
				local light = Instance.new("PointLight")
				light.Color = Color3.fromRGB(255, 214, 160)
				light.Brightness = 0.6
				light.Range = 16
				light.Shadows = false
				light.Parent = p
			end
			p.Parent = model
		end
		local extras: { [string]: CFrame } = {}
		for name, pv in pivots do
			if name ~= kind and string.sub(name, 1, #kind) == kind then
				extras[name] = CFrame.new((cf * base.CFrame:ToObjectSpace(pv.CFrame)).Position) * cf.Rotation
			end
		end
		model.Parent = parent
		table.insert(placed, { kind = kind, extras = extras, cf = cf, arg = entry[4], model = model })
	end
	return placed
end

-- A foam Pep mannequin wearing accessories (the same pieces a real Pep wears, at s = 1.3).
local function dressDummy(model: Model, head: CFrame, accs: { string })
	local bead = Instance.new("Part")
	bead.Name = "HeadAnchor"
	bead.Size = Vector3.one
	bead.Transparency = 1
	bead.Anchored = true
	bead.CanCollide = false
	bead.CanQuery = false
	bead.CanTouch = false
	bead.CFrame = head
	bead.Parent = model
	for _, id in accs do
		PepBuilder.addAccessory(model, bead, id, 1.3)
	end
end

local function build()
	local folder = Instance.new("Folder")
	folder.Name = "Thrift"
	shell(folder)
	local slots = Instance.new("Folder")
	slots.Name = "Slots"
	slots.Parent = folder
	local slotN = 0
	for _, p in buildProps(folder) do
		local ex = p.extras
		if p.kind == "Rack" then
			if ex.RackSign then
				textBoard(p.model, "RackSign", ex.RackSign, Vector2.new(2.3, 0.8), p.arg or "Finds", Color3.fromRGB(205, 60, 125))
			end
			for i = 1, 4 do
				local cf = ex["RackSlot" .. i]
				if cf then
					slotN += 1
					local s = Instance.new("Part")
					s.Name = "Slot" .. slotN
					s.Size = Vector3.new(0.4, 0.4, 0.4)
					s.CFrame = cf
					s.Transparency = 1
					s.Anchored = true
					s.CanCollide = false
					s.CanQuery = false
					s.CanTouch = false
					s:SetAttribute("Slot", slotN)
					s.Parent = slots
				end
			end
		elseif p.kind == "Sign" and ex.SignText then
			textBoard(p.model, "SignText", ex.SignText, Vector2.new(12.6, 2.3), `{Config.Merchant.name}'s Thrift Boutique`, Color3.fromRGB(215, 60, 130))
		elseif p.kind == "Door" and ex.DoorText then
			textBoard(p.model, "DoorText", ex.DoorText, Vector2.new(2.8, 0.75), "To the Plaza", Color3.fromRGB(205, 60, 125))
			local door = block(p.model, "ExitPrompt", Vector3.new(4, 7, 1), p.cf * CFrame.new(0, 3.6, -0.8), Color3.new(1, 1, 1), nil, false)
			door.Transparency = 1
			local prompt = Instance.new("ProximityPrompt")
			prompt.Name = "Exit"
			prompt.ActionText = "Back to the Plaza"
			prompt.ObjectText = "Door"
			prompt.HoldDuration = 0
			prompt.MaxActivationDistance = 9
			prompt.RequiresLineOfSight = false
			prompt.Parent = door
			prompt.Triggered:Connect(function(player: Player)
				if doorLimiter:check(player) then
					ThriftService.leave(player)
				end
			end)
		elseif p.kind == "Easel" then
			if ex.EaselTitle then
				textBoard(p.model, "EaselTitle", ex.EaselTitle, Vector2.new(2.7, 0.7), "Fresh finds in", Color3.fromRGB(255, 255, 255), Color3.fromRGB(200, 60, 120))
			end
			if ex.EaselText then
				-- chalk text; ThriftController writes each player's own restock countdown here
				textBoard(p.model, "Countdown", ex.EaselText, Vector2.new(2.6, 2.5), "✨", Color3.fromRGB(255, 250, 240))
			end
		elseif p.kind == "Bin" and ex.BinText then
			textBoard(p.model, "BinText", ex.BinText, Vector2.new(1.8, 0.7), "Comfy Bin", Color3.fromRGB(205, 60, 125))
		elseif p.kind == "Fitting" and ex.FittingText then
			textBoard(p.model, "FittingText", ex.FittingText, Vector2.new(2.4, 0.85), "Try it on!", Color3.fromRGB(205, 60, 125))
		elseif p.kind == "Dummy" and ex.DummyHead and type(p.arg) == "table" then
			dressDummy(p.model, ex.DummyHead, p.arg)
		end
	end
	folder.Parent = Workspace
	return folder
end

-- ---------- stock ----------

local function roll(player: Player): Stock
	local data = S.DataService.get(player)
	local pool = {}
	for _, item in T.items do
		if not (data and data.accs[item.id]) then
			table.insert(pool, item)
		end
	end
	local items: { string | false } = {}
	for i = 1, T.slots do
		if #pool == 0 then
			items[i] = false
			continue
		end
		local total = 0
		for _, it in pool do
			total += T.tiers[it.tier].weight
		end
		local r = rng:NextNumber() * total
		local pick = #pool
		for k, it in pool do
			r -= T.tiers[it.tier].weight
			if r <= 0 then
				pick = k
				break
			end
		end
		items[i] = pool[pick].id
		table.remove(pool, pick)
	end
	return { items = items, restockAt = Workspace:GetServerTimeNow() + T.restockSeconds }
end

local function sendStock(player: Player)
	local st = stock[player]
	if st then
		fx:FireClient(player, "ThriftStock", { items = st.items, restockAt = st.restockAt })
	end
end

local function freshStock(player: Player): Stock
	local st = stock[player]
	if not st or Workspace:GetServerTimeNow() >= st.restockAt then
		st = roll(player)
		stock[player] = st
	end
	return st
end

local function inShop(player: Player): boolean
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hrp then
		return false
	end
	local p = origin:PointToObjectSpace(hrp.Position)
	return math.abs(p.X) <= T.size.X / 2 + 2 and math.abs(p.Z) <= T.size.Z / 2 + 2 and p.Y > -4 and p.Y < T.size.Y + 4
end

-- ---------- warping ----------

local function warp(player: Player, to: CFrame, entering: boolean)
	if warping[player] then
		return
	end
	local char = player.Character
	if not char or not char:FindFirstChild("HumanoidRootPart") then
		return
	end
	warping[player] = true
	fx:FireClient(player, "ThriftWarp", { entering = entering })
	task.delay(0.45, function()
		warping[player] = nil
		if not player.Parent or player.Character ~= char then
			return
		end
		char:PivotTo(to)
		inside[player] = entering
		player:SetAttribute("InThrift", entering)
		if entering then
			freshStock(player)
			sendStock(player)
		end
	end)
end

function ThriftService.enter(player: Player)
	if inside[player] or player:GetAttribute("Carrying") then
		return
	end
	warp(player, spawnCf * CFrame.new(rng:NextNumber(-3, 3), 0, rng:NextNumber(-1, 1)), true)
end

function ThriftService.leave(player: Player)
	if not inside[player] then
		return
	end
	local back = S.MerchantService.returnCFrame and S.MerchantService.returnCFrame()
	warp(player, back or CFrame.new(0, 6, 0), false)
end

-- ---------- buying / wearing ----------

local function onBuy(player: Player, slot: any)
	if type(slot) ~= "number" or slot ~= slot or slot % 1 ~= 0 or slot < 1 or slot > T.slots then
		return
	end
	if not buyLimiter:check(player) or not inside[player] or not inShop(player) or not S.DataService.isReady(player) then
		return
	end
	local st = stock[player]
	local id = st and st.items[slot]
	local item = Config.thriftItem(id)
	local data = S.DataService.get(player)
	if not st or not item or not data then
		return
	end
	if data.accs[item.id] then
		st.items[slot] = false
		sendStock(player)
		return
	end
	if not S.EconomyService.spend(player, item.cost) then
		S.EconomyService.notify(player, `Need 💰{item.cost} for the {item.name}`, "error")
		fx:FireClient(player, "ThriftNope", { slot = slot })
		return
	end
	data.accs[item.id] = true
	st.items[slot] = false
	fx:FireClient(player, "ThriftBought", { slot = slot, id = item.id })
	S.EconomyService.notify(player, `👗 {item.name} is yours! Tap a Pep → Style to wear it.`, "good")
	S.EconomyService.sync(player)
end

local function setAcc(player: Player, pepId: any, acc: any)
	if type(pepId) ~= "string" or type(acc) ~= "string" or #acc > 24 or not accLimiter:check(player) then
		return
	end
	local data = S.DataService.get(player)
	local rec = S.PepService.get(pepId)
	if not data or not rec or rec.ownerId ~= player.UserId or rec.state ~= "Pad" then
		return
	end
	if acc ~= "" and not data.accs[acc] then
		return
	end
	rec.data.acc = if acc == "" then nil else acc
	local fresh = S.PepService.rebuild(rec)
	if fresh then
		fx:FireAllClients("HatChanged", { pepId = fresh.data.id })
	end
end

function ThriftService.clientAccs(player: Player): { string }
	local data = S.DataService.get(player)
	local out = {}
	if data then
		for _, item in T.items do
			if data.accs[item.id] then
				table.insert(out, item.id)
			end
		end
	end
	return out
end

function ThriftService.isInside(player: Player): boolean
	return inside[player] == true
end

function ThriftService.start()
	build()
	Remotes.get("ThriftBuy").OnServerEvent:Connect(onBuy)
	Remotes.get("SetAcc").OnServerEvent:Connect(setAcc)
	local function onAdded(player: Player)
		player.CharacterAdded:Connect(function()
			-- respawning always puts you back on the map
			inside[player] = nil
			player:SetAttribute("InThrift", nil)
		end)
	end
	Players.PlayerAdded:Connect(onAdded)
	for _, p in Players:GetPlayers() do
		onAdded(p)
	end
	Players.PlayerRemoving:Connect(function(player)
		stock[player] = nil
		inside[player] = nil
		warping[player] = nil
		buyLimiter:clear(player)
		accLimiter:clear(player)
		doorLimiter:clear(player)
	end)
	-- Studio-only test hook: Workspace attribute DebugThrift = "enter" / "leave" / "restock".
	if RunService:IsStudio() then
		Workspace:GetAttributeChangedSignal("DebugThrift"):Connect(function()
			local v = Workspace:GetAttribute("DebugThrift")
			if v == nil then
				return
			end
			for _, p in Players:GetPlayers() do
				if v == "enter" then
					ThriftService.enter(p)
				elseif v == "leave" then
					ThriftService.leave(p)
				elseif v == "restock" and stock[p] then
					stock[p].restockAt = 0
				end
			end
			Workspace:SetAttribute("DebugThrift", nil)
		end)
	end
	-- restocks: anyone in the shop sees fresh finds arrive on the spot
	task.spawn(function()
		while true do
			task.wait(2)
			local now = Workspace:GetServerTimeNow()
			for player, st in stock do
				if now >= st.restockAt and inside[player] then
					freshStock(player)
					sendStock(player)
					S.EconomyService.notify(player, "✨ Fresh finds just arrived on the racks!", "good")
				end
			end
		end
	end)
end

return ThriftService
