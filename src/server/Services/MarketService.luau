--!strict
-- MarketService: Lirien the Traveling Merchant, her caravan, and the Starlight Trading Hub.
--  * Her caravan (art/CaravanKit.glb → ReplicatedStorage.Art.Caravan, tools/blender/lirien_kit.py) is parked
--    on the east plaza; Lirien herself is an invisible collider "Root" with a prompt (every client
--    dresses and animates her from ReplicatedStorage.Art.Trader). Riding with her takes you to the hub;
--    a twin caravan and a second Lirien wait in the hub's caravan bay to take you home.
--  * The hub (art/HubKit.glb → ServerStorage.Art.Hub, tools/blender/hub_kit.py) floats far away at
--    Config.Market.origin. Its meshes don't collide; its Col<N>r<deg>_Box meshes become invisible parts.
--  * Stalls (art/MarketStallKit.glb → ServerStorage.Art.MarketStall) ring the crystal fountain. Claim a
--    free one and put up to `perStall` of your Peps on it, each at your own price. The Pep itself moves
--    to the stall's cushion (state "Listed"): it stays yours, earns nothing, can't be stolen, and goes
--    back to a pad when you take it back. When you leave the server it simply leaves with you (it was
--    saved with your Peps and comes back to a pad next time).
--  * Buying: the buyer pays the price, a free pad in their Lab gets the Pep, and the seller gets the
--    price minus the hub fee, wherever they are. Both players are saved right away.
--  * Trade lock: a locked Pep can't be listed (nor traded for coins in the Pep menu, see PepService).
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local Format = require(Shared.Util.Format)
local PepMath = require(Shared.Util.PepMath)
local RateLimiter = require(Shared.Util.RateLimiter)
local Remotes = require(Shared.Util.Remotes)

local MarketService = {}
local S: any
local fx: RemoteEvent
local remote: RemoteEvent
local C = Config.Market
local origin = CFrame.new(C.origin)
local talkLimiter = RateLimiter.new(1, 2)
local actLimiter = RateLimiter.new(4, 8)
local buyLimiter = RateLimiter.new(1, 3)

type Stall = {
	index: number,
	model: Model,
	cf: CFrame,
	spots: { CFrame },
	owner: Player?,
	items: { [number]: string }, -- spot -> pep id
	sign: TextLabel,
	prompt: ProximityPrompt,
	buyPrompts: { ProximityPrompt },
}
local stalls: { Stall } = {}
local stallOf: { [Player]: number } = {}
local inside: { [Player]: boolean } = {}
local warping: { [Player]: boolean } = {}
local plazaKeeper: BasePart? = nil
local hubKeeper: BasePart? = nil
local arriveCf: CFrame = origin * CFrame.new(30, 3.5, -70)
local homeCf: CFrame? = nil

local COLORS: { [string]: Color3 } = {
	Grass = Color3.fromRGB(196, 218, 128),
	Rock = Color3.fromRGB(196, 156, 144),
	Stone = Color3.fromRGB(232, 214, 204),
	Moss = Color3.fromRGB(140, 186, 98),
	Flower = Color3.fromRGB(255, 140, 182),
	Paving = Color3.fromRGB(238, 214, 190),
	Pink = Color3.fromRGB(238, 118, 168),
	Rose = Color3.fromRGB(226, 92, 150),
	Gold = Color3.fromRGB(240, 192, 82),
	Water = Color3.fromRGB(130, 214, 236),
	Crystal = Color3.fromRGB(255, 132, 210),
	Gem = Color3.fromRGB(255, 132, 210),
	Cream = Color3.fromRGB(255, 244, 230),
	White = Color3.fromRGB(255, 252, 248),
	Roof = Color3.fromRGB(232, 112, 158),
	Dark = Color3.fromRGB(120, 70, 80),
	Glass = Color3.fromRGB(200, 236, 255),
	Wood = Color3.fromRGB(178, 122, 86),
	Hay = Color3.fromRGB(240, 210, 120),
	Yellow = Color3.fromRGB(255, 214, 104),
	Leaf = Color3.fromRGB(126, 186, 110),
	Bark = Color3.fromRGB(140, 96, 80),
	Blossom = Color3.fromRGB(255, 166, 200),
	Light = Color3.fromRGB(255, 206, 226),
	Rope = Color3.fromRGB(220, 200, 160),
	Glow = Color3.fromRGB(255, 224, 150),
	Brown = Color3.fromRGB(160, 104, 76),
	Plush = Color3.fromRGB(255, 200, 222),
	Coat = Color3.fromRGB(255, 248, 240),
	Mane = Color3.fromRGB(255, 226, 170),
	Muzzle = Color3.fromRGB(255, 222, 216),
	Blush = Color3.fromRGB(255, 176, 196),
	Leather = Color3.fromRGB(126, 80, 60),
}
local NEON: { [string]: boolean } = { Glow = true }
local GLASS: { [string]: number } = { Glass = 0.45, Water = 0.3, Crystal = 0.05, Gem = 0.05 }

-- ---------------------------------------------------------------- helpers
local function invisible(parent: Instance, name: string, size: Vector3, cf: CFrame): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Anchored = true
	p.Transparency = 1
	p.CanTouch = false
	p.Parent = parent
	return p
end

local function signFace(parent: Instance, cf: CFrame, size: Vector2, text: string, color: Color3): TextLabel
	local sign = invisible(parent, "SignFace", Vector3.new(size.X, size.Y, 0.05), cf * CFrame.new(0, 0, -0.08))
	sign.CanCollide = false
	sign.CanQuery = false
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.PixelsPerStud = 80
	gui.LightInfluence = 0.2
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = color
	label.TextStrokeColor3 = Color3.fromRGB(255, 245, 225)
	label.TextStrokeTransparency = 0
	label.Parent = gui
	gui.Parent = sign
	return label
end

local function styled(t: BasePart, colour: string, cf: CFrame): BasePart
	local p = t:Clone()
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CFrame = cf
	p.Color = COLORS[colour] or p.Color
	p.Material = if NEON[colour] then Enum.Material.Neon elseif GLASS[colour] then Enum.Material.Glass else Enum.Material.SmoothPlastic
	p.Transparency = GLASS[colour] or 0
	p.Reflectance = if colour == "Gold" then 0.15 elseif colour == "Glass" or colour == "Water" then 0.2 else 0
	p.CastShadow = not NEON[colour] and colour ~= "Glass"
	return p
end

-- Builds a kit (named <Group>_<Colour> parts and Pivot_<Name> markers) at `at`. Returns the model and
-- the world position of every pivot.
local function buildKit(kit: Instance, at: CFrame, name: string, parent: Instance): (Model, { [string]: Vector3 })
	local originPart = kit:FindFirstChild("Pivot_Origin") :: BasePart
	local base = CFrame.new(originPart.Position)
	local model = Instance.new("Model")
	model.Name = name
	local pivots: { [string]: Vector3 } = {}
	for _, t in kit:GetChildren() do
		if not t:IsA("BasePart") then
			continue
		end
		local group, colour = string.match(t.Name, "^(%w+)_(%w+)$")
		if not group or not colour then
			continue
		end
		local world = at * base:ToObjectSpace(t.CFrame)
		if group == "Pivot" then
			pivots[colour] = world.Position
			model:SetAttribute("Pivot" .. colour, world.Position)
			continue
		end
		if colour == "Box" then
			-- a collision box: exported unrotated, its yaw is in the name (Col12r45)
			local deg = tonumber(string.match(group, "r(%d+)$")) or 0
			local col = invisible(model, "Collider", t.Size, CFrame.new(world.Position) * at.Rotation * CFrame.Angles(0, math.rad(deg), 0))
			col:SetAttribute("Collider", true)
			continue
		end
		local p = styled(t, colour, world)
		p:SetAttribute("Group", group)
		p.Parent = model
	end
	model.Parent = parent
	return model, pivots
end

local function rootOf(player: Player): BasePart?
	local char = player.Character
	return char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- ---------------------------------------------------------------- Lirien and her caravans
local function buildCaravan(parent: Instance, cf: CFrame, name: string): Model?
	local kit = ReplicatedStorage:FindFirstChild("Art") and ReplicatedStorage.Art:FindFirstChild("Caravan")
	if not kit or not kit:FindFirstChild("Pivot_Origin") then
		warn("[MarketService] ReplicatedStorage.Art.Caravan is missing")
		return nil
	end
	local model = buildKit(kit, cf, name, parent)
	-- solid where you'd bump into it: the wagon body and the ponies
	invisible(model, "Collider", Vector3.new(5.0, 6.0, 7.2), cf * CFrame.new(0, 3.0, 1.2))
	invisible(model, "Collider", Vector3.new(3.4, 4.0, 4.4), cf * CFrame.new(0, 2.0, -5.0))
	model:SetAttribute("Caravan", true)
	return model
end

local function near(player: Player, keeper: BasePart?, range: number): boolean
	local hrp = rootOf(player)
	return hrp ~= nil and keeper ~= nil and (hrp.Position - keeper.Position).Magnitude <= range
end

local function buildKeeper(parent: Instance, feet: CFrame, name: string, action: string, onTrigger: (Player) -> ()): BasePart
	local m = Instance.new("Model")
	m.Name = name
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(2, 7, 1.6)
	root.CFrame = feet * CFrame.new(0, 3.5, 0)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = true
	root.CanTouch = false
	root.Parent = m
	m.PrimaryPart = root
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = action
	prompt.ObjectText = `{C.name} ✨ {C.title}`
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = C.talkRange
	prompt.RequiresLineOfSight = false
	prompt.UIOffset = Vector2.new(0, 40)
	prompt.Parent = root
	prompt.Triggered:Connect(function(player: Player)
		if talkLimiter:check(player) then
			onTrigger(player)
		end
	end)
	m.Parent = parent
	return root
end

-- ---------------------------------------------------------------- warping (by caravan)
local function warp(player: Player, to: CFrame, entering: boolean)
	if warping[player] then
		return
	end
	local char = player.Character
	if not char or not char:FindFirstChild("HumanoidRootPart") then
		return
	end
	warping[player] = true
	fx:FireClient(player, "CaravanRide", { to = if entering then "hub" else "plaza" })
	task.delay(0.45, function()
		warping[player] = nil
		if not player.Parent or player.Character ~= char then
			return
		end
		char:PivotTo(to)
		inside[player] = if entering then true else nil -- (nil, not false: the fall-catch loop walks every key)
		player:SetAttribute("InHub", entering)
	end)
end

function MarketService.enter(player: Player)
	if inside[player] or player:GetAttribute("Carrying") or player:GetAttribute("InArena") or player:GetAttribute("InThrift") or player:GetAttribute("AtPond") then
		return
	end
	warp(player, arriveCf * CFrame.new(math.random(-2, 2), 0, 0), true)
end

function MarketService.leave(player: Player)
	if not inside[player] then
		return
	end
	warp(player, homeCf or CFrame.new(0, 6, 0), false)
end

function MarketService.inside(player: Player): boolean
	return inside[player] == true
end

-- ---------------------------------------------------------------- stalls
local function stallText(st: Stall): string
	return if st.owner then `{st.owner.DisplayName}'s Stall` else "✨ Free Stall ✨"
end

local function listedCount(st: Stall): number
	local n = 0
	for _ in st.items do
		n += 1
	end
	return n
end

local function refreshStall(st: Stall)
	st.sign.Text = stallText(st)
	st.model:SetAttribute("OwnerId", if st.owner then st.owner.UserId else 0)
	st.model:SetAttribute("OwnerName", if st.owner then st.owner.DisplayName else "")
	st.model:SetAttribute("Listed", listedCount(st))
	if st.owner then
		st.prompt.ActionText = "Shop"
		st.prompt.ObjectText = `{st.owner.DisplayName}'s stall`
	else
		st.prompt.ActionText = "Claim stall"
		st.prompt.ObjectText = `Free stall #{st.index}`
	end
	for spot, bp in st.buyPrompts do
		local id = st.items[spot]
		local rec = id and S.PepService.get(id)
		if rec and rec.state == "Listed" then
			bp.Enabled = true
			bp.ActionText = `Buy · 💰{Format.abbrev(rec.model:GetAttribute("ListPrice") or 0)}`
			bp.ObjectText = PepMath.displayName(rec.data)
		else
			bp.Enabled = false
		end
	end
end

-- the record behind a stall spot, if it's still a live listing there
local function listing(st: Stall, spot: number): any
	local id = st.items[spot]
	local rec = id and S.PepService.get(id)
	if rec and rec.state == "Listed" and st.owner and rec.ownerId == st.owner.UserId then
		return rec
	end
	st.items[spot] = nil
	return nil
end

local function spotOf(st: Stall, pepId: string): number?
	for spot, id in st.items do
		if id == pepId then
			return spot
		end
	end
	return nil
end

-- Puts a listed Pep back on one of its owner's pads (nil if their Lab is full).
local function sendHome(rec: any, owner: Player): number?
	local plot = S.PlotService.get(owner)
	local pad = plot and S.PlotService.freePadFor(owner)
	if not plot or not pad then
		return nil
	end
	rec.model:SetAttribute("ListPrice", nil)
	rec.model:SetAttribute("StallIndex", nil)
	rec.model:SetAttribute("Spot", nil)
	rec.model:SetAttribute("PepJson", nil)
	S.PepService.placeOnPad(rec, plot, pad, owner.UserId)
	return pad
end

local function claim(player: Player, st: Stall)
	if stallOf[player] then
		if stallOf[player] == st.index then
			fx:FireClient(player, "MarketOpen", { stall = st.index, mode = "manage" })
		else
			S.EconomyService.notify(player, `You already have stall #{stallOf[player]} ✨`, "error")
		end
		return
	end
	if st.owner then
		return
	end
	st.owner = player
	stallOf[player] = st.index
	refreshStall(st)
	S.EconomyService.notify(player, `🏪 Stall #{st.index} is yours! Pick Peps to put on sale.`, "good")
	fx:FireAllClients("MarketClaim", { stall = st.index, userId = player.UserId })
	fx:FireClient(player, "MarketOpen", { stall = st.index, mode = "manage" })
end

local function nearStall(player: Player, st: Stall): boolean
	local hrp = rootOf(player)
	return inside[player] == true and hrp ~= nil and (hrp.Position - st.cf.Position).Magnitude <= C.buyRange
end

local function list(player: Player, pepId: any, price: any)
	local idx = stallOf[player]
	local st = idx and stalls[idx]
	if not st or not inside[player] or type(pepId) ~= "string" then
		return
	end
	local p = tonumber(price)
	if not p or p ~= p or p < C.minPrice or p > C.maxPrice then
		S.EconomyService.notify(player, `Pick a price from 💰{Format.abbrev(C.minPrice)} to 💰{Format.abbrev(C.maxPrice)}`, "error")
		return
	end
	p = math.floor(p)
	local rec = S.PepService.get(pepId)
	if not rec or rec.ownerId ~= player.UserId or rec.state ~= "Pad" then
		S.EconomyService.notify(player, "That Pep needs to be on a pad in your Lab first.", "error")
		return
	end
	if rec.data.locked then
		S.EconomyService.notify(player, "🔒 That Pep is trade-locked. Unlock it in its menu first.", "error")
		return
	end
	local spot: number? = nil
	for k = 1, #st.spots do
		if not listing(st, k) then
			spot = k
			break
		end
	end
	if not spot then
		S.EconomyService.notify(player, `Your stall is full ({#st.spots} Peps). Take one back first.`, "error")
		return
	end
	-- off its pad and onto the cushion
	local plot = S.PlotService.all()[rec.plotIndex or 0]
	if plot then
		S.PlotService.vacate(plot, rec.padIndex, rec.data.id)
	end
	rec.plotIndex = nil
	rec.data.pad = nil
	S.PepService.setState(rec, "Listed")
	-- the Pep itself waits out of sight; every client shows a little statue of it on the cushion
	-- (built from PepJson), so a long chain still fits and its name tag stays out of the way
	rec.model:PivotTo(CFrame.new(origin.Position - Vector3.new(0, 600, 0)))
	rec.model:SetAttribute("PepJson", HttpService:JSONEncode(rec.data))
	rec.model:SetAttribute("ListPrice", p)
	rec.model:SetAttribute("StallIndex", st.index)
	rec.model:SetAttribute("Spot", spot)
	st.items[spot] = rec.data.id
	refreshStall(st)
	fx:FireAllClients("MarketListed", { stall = st.index, spot = spot, pepId = rec.data.id, price = p })
	S.EconomyService.notify(player, `🏷️ {PepMath.displayName(rec.data)} is on sale for 💰{Format.abbrev(p)}`, "good")
	S.EconomyService.sync(player)
end

local function unlist(player: Player, pepId: any, quiet: boolean?): boolean
	local idx = stallOf[player]
	local st = idx and stalls[idx]
	if not st or type(pepId) ~= "string" then
		return false
	end
	local spot = spotOf(st, pepId)
	local rec = spot and listing(st, spot)
	if not spot or not rec then
		return false
	end
	local pad = sendHome(rec, player)
	if not pad then
		if not quiet then
			S.EconomyService.notify(player, "Your Lab is full! Make room on a pad first.", "error")
		end
		return false
	end
	st.items[spot] = nil
	refreshStall(st)
	if not quiet then
		fx:FireAllClients("MarketUnlisted", { stall = st.index, spot = spot })
		S.EconomyService.notify(player, `🏠 {PepMath.displayName(rec.data)} went home to pad {pad}`, "good")
	end
	S.EconomyService.sync(player)
	return true
end

local function closeStall(player: Player)
	local idx = stallOf[player]
	local st = idx and stalls[idx]
	if not st then
		return
	end
	for spot = 1, #st.spots do
		local rec = listing(st, spot)
		if rec and not unlist(player, rec.data.id, true) then
			S.EconomyService.notify(player, "Your Lab is full, so some Peps stay on sale. Make room, then close again.", "error")
			return
		end
	end
	st.owner = nil
	st.items = {}
	stallOf[player] = nil
	refreshStall(st)
	S.EconomyService.notify(player, `🏪 Stall #{st.index} closed. Your Peps are home.`, "good")
	fx:FireAllClients("MarketClosed", { stall = st.index })
end

local function buy(player: Player, stallIndex: any, spot: any, expected: any)
	local st = stalls[tonumber(stallIndex) or 0]
	spot = tonumber(spot)
	if not st or not spot or not buyLimiter:check(player) then
		return
	end
	local seller = st.owner
	local rec = listing(st, spot)
	if not seller or not rec then
		S.EconomyService.notify(player, "That Pep isn't for sale anymore.", "error")
		return
	end
	if seller == player then
		S.EconomyService.notify(player, "That's your own Pep! Use your stall menu to take it back.", "error")
		return
	end
	if not nearStall(player, st) then
		S.EconomyService.notify(player, "Walk up to the stall to buy.", "error")
		return
	end
	local price = rec.model:GetAttribute("ListPrice") :: number
	if type(expected) == "number" and expected ~= price then
		S.EconomyService.notify(player, "The price just changed. Check it and try again.", "error")
		return
	end
	local buyerPlot = S.PlotService.get(player)
	local pad = buyerPlot and S.PlotService.freePadFor(player)
	if not buyerPlot or not pad then
		S.EconomyService.notify(player, "Your Lab is full! Make room on a pad first.", "error")
		return
	end
	if not S.EconomyService.spend(player, price) then
		S.EconomyService.notify(player, `Need 💰{Format.abbrev(price)}`, "error")
		return
	end
	local payout = math.floor(price * (1 - C.fee))
	S.EconomyService.addCoins(seller, payout)
	st.items[spot] = nil
	local from = st.spots[spot].Position
	rec.model:SetAttribute("ListPrice", nil)
	rec.model:SetAttribute("StallIndex", nil)
	rec.model:SetAttribute("Spot", nil)
	rec.model:SetAttribute("PepJson", nil)
	rec.data.locked = nil
	S.PepService.placeOnPad(rec, buyerPlot, pad, player.UserId)
	refreshStall(st)
	local name = PepMath.displayName(rec.data)
	fx:FireAllClients("MarketSold", { stall = st.index, spot = spot, at = from, buyer = player.UserId, seller = seller.UserId, price = price, rarity = rec.data.rarity })
	S.EconomyService.notify(player, `🎉 {name} is yours! It hopped onto pad {pad} in your Lab.`, "good")
	S.EconomyService.notify(seller, `💰 {player.DisplayName} bought your {name}! +💰{Format.abbrev(payout)}`, "good")
	if rec.data.rarity >= 6 or rec.data.golden then
		S.FoldexService.callout(`🏪 {player.DisplayName} bought a {name} at the Starlight Trading Hub!`, Config.Rarities[rec.data.rarity].color)
	end
	pcall(function()
		S.MetricsService.log(player, "market_buy", price, tostring(rec.data.rarity))
		S.MetricsService.log(seller, "market_sell", payout, tostring(rec.data.rarity))
	end)
	S.EconomyService.sync(player)
	S.EconomyService.sync(seller)
	-- both sides at once, so a crash can't leave a Pep in two Labs or the coins in neither
	task.spawn(S.DataService.save, seller, false)
	task.spawn(S.DataService.save, player, false)
end

local function setLock(player: Player, pepId: any, on: any)
	if type(pepId) ~= "string" then
		return
	end
	local rec = S.PepService.get(pepId)
	if not rec or rec.ownerId ~= player.UserId then
		return
	end
	if on == true and rec.state == "Listed" then
		S.EconomyService.notify(player, "Take it off sale first, then lock it.", "error")
		return
	end
	rec.data.locked = if on == true then true else nil
	S.PepService.refresh(rec)
	S.EconomyService.notify(player, if on == true then `🔒 {PepMath.displayName(rec.data)} is trade-locked` else `🔓 {PepMath.displayName(rec.data)} can be traded again`, "good")
end

local function buildStalls(parent: Instance, pivots: { [string]: Vector3 })
	local kit = ServerStorage:FindFirstChild("Art") and ServerStorage.Art:FindFirstChild("MarketStall")
	if not kit or not kit:FindFirstChild("Pivot_Origin") then
		warn("[MarketService] ServerStorage.Art.MarketStall is missing; no stalls")
		return
	end
	for i = 1, C.stalls do
		local pos, face = pivots["Stall" .. i], pivots["Stall" .. i .. "Face"]
		if not pos or not face then
			continue
		end
		local cf = CFrame.lookAt(pos, Vector3.new(face.X, pos.Y, face.Z))
		local model, piv = buildKit(kit, cf, "Stall" .. i, parent)
		local stripe = C.stripes[(i - 1) % #C.stripes + 1]
		for _, p in model:GetChildren() do
			if p:IsA("BasePart") then
				if string.match(p.Name, "_StripeA$") then
					p.Color = stripe[1]
				elseif string.match(p.Name, "_StripeB$") then
					p.Color = stripe[2]
				end
			end
		end
		invisible(model, "Collider", Vector3.new(9.0, 0.4, 5.2), cf * CFrame.new(0, 0.18, 0))
		invisible(model, "Collider", Vector3.new(8.4, 2.6, 1.8), cf * CFrame.new(0, 1.5, -1.55))
		invisible(model, "Collider", Vector3.new(8.4, 4.8, 0.8), cf * CFrame.new(0, 2.4, 1.9))
		local spots = {}
		for k = 1, C.perStall do
			local sp = piv["Spot" .. k]
			if sp then
				spots[k] = CFrame.new(sp) * cf.Rotation
			end
		end
		local signPos = piv.Sign or (cf * Vector3.new(0, 6.6, -3.4))
		local sign = signFace(model, CFrame.new(signPos) * cf.Rotation, Vector2.new(4.3, 0.95), "✨ Free Stall ✨", Color3.fromRGB(205, 60, 130))
		local front = invisible(model, "Counter", Vector3.new(6, 3, 0.4), cf * CFrame.new(0, 2.4, -2.6))
		front.CanCollide = false
		local prompt = Instance.new("ProximityPrompt")
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 9
		prompt.RequiresLineOfSight = false
		prompt.UIOffset = Vector2.new(0, 30)
		prompt.Parent = front
		local st: Stall = { index = i, model = model, cf = cf, spots = spots, owner = nil, items = {}, sign = sign, prompt = prompt, buyPrompts = {} }
		for k, spCf in spots do
			local holder = invisible(model, "Spot" .. k, Vector3.new(1.6, 1.6, 1.6), spCf * CFrame.new(0, 1, 0))
			holder.CanCollide = false
			holder.CanQuery = false
			local bp = Instance.new("ProximityPrompt")
			bp.Name = "BuyPrompt"
			bp.KeyboardKeyCode = Enum.KeyCode.F
			bp.GamepadKeyCode = Enum.KeyCode.ButtonY
			bp.HoldDuration = 1.0 -- hold to buy: a built-in "are you sure?"
			bp.MaxActivationDistance = 8
			bp.RequiresLineOfSight = false
			bp.Enabled = false
			bp.Parent = holder
			bp.Triggered:Connect(function(player: Player)
				buy(player, i, k, nil)
			end)
			st.buyPrompts[k] = bp
		end
		prompt.Triggered:Connect(function(player: Player)
			if not talkLimiter:check(player) or not nearStall(player, st) then
				return
			end
			if not st.owner then
				claim(player, st)
			elseif st.owner == player then
				fx:FireClient(player, "MarketOpen", { stall = i, mode = "manage" })
			else
				fx:FireClient(player, "MarketOpen", { stall = i, mode = "browse" })
			end
		end)
		model:SetAttribute("StallIndex", i)
		stalls[i] = st
		refreshStall(st)
	end
end

-- ---------------------------------------------------------------- the hub
local function buildHub(parent: Folder): { [string]: Vector3 }
	local kit = ServerStorage:FindFirstChild("Art") and ServerStorage.Art:FindFirstChild("Hub")
	if not kit or not kit:FindFirstChild("Pivot_Origin") then
		warn("[MarketService] ServerStorage.Art.Hub is missing; no Trading Hub")
		return {}
	end
	local model, pivots = buildKit(kit, origin, "City", parent)
	for k, v in pivots do
		parent:SetAttribute("Pivot" .. k, v)
	end
	-- the island floor: its exported box is a square, so swap it for a ring of slabs (no corners to
	-- walk off into the sky)
	for _, c in model:GetChildren() do
		if c:IsA("BasePart") and c:GetAttribute("Collider") and c.Size.X > 150 then
			c:Destroy()
		end
	end
	local R = C.islandRadius
	for k = 0, 35 do
		local a = 2 * math.pi * (k + 0.5) / 36
		invisible(parent, "Ground", Vector3.new(2 * math.pi * R / 36 * 1.08 + 1, 2, R / 2), origin * CFrame.Angles(0, -a, 0) * CFrame.new(0, -1, -R * 0.75))
		invisible(parent, "Ground", Vector3.new(2 * math.pi * (R / 2) / 36 * 1.1 + 1, 2, R / 2 + 1), origin * CFrame.Angles(0, -a, 0) * CFrame.new(0, -1, -R * 0.25))
	end
	-- railings at the far landing of the causeway
	local land = origin * CFrame.new(0, 0, -160)
	invisible(parent, "Rail", Vector3.new(20, 6, 1), land * CFrame.new(0, 3, -8))
	for s = -1, 1, 2 do
		invisible(parent, "Rail", Vector3.new(1, 6, 16), land * CFrame.new(s * 10, 3, 0))
	end
	-- waterfalls off the island's edge, drawn as long scrolling beams with mist
	for i = 1, 8 do
		local top, bot = pivots["Fall" .. i .. "Top"], pivots["Fall" .. i .. "Bot"]
		if not top or not bot then
			continue
		end
		local holder = invisible(parent, "Fall" .. i, Vector3.one * 0.2, CFrame.new(top))
		holder.CanCollide = false
		holder.CanQuery = false
		local a0 = Instance.new("Attachment")
		a0.Parent = holder
		local a1 = Instance.new("Attachment")
		a1.Parent = holder
		a1.WorldPosition = bot
		local beam = Instance.new("Beam")
		beam.Attachment0 = a0
		beam.Attachment1 = a1
		beam.Texture = Config.Fishing.fx.fall
		beam.TextureMode = Enum.TextureMode.Stretch
		beam.TextureSpeed = -0.8
		beam.Width0 = 6
		beam.Width1 = 10
		beam.Color = ColorSequence.new(Color3.fromRGB(225, 250, 255))
		beam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(0.8, 0.3), NumberSequenceKeypoint.new(1, 1) })
		beam.LightEmission = 0.4
		beam.FaceCamera = true
		beam.Segments = 12
		beam.CurveSize0 = 4
		beam.Parent = holder
	end
	-- names over the big buildings
	local centre = origin.Position
	local function sign(key: string, size: Vector2, text: string)
		local p = pivots[key]
		if p then
			signFace(parent, CFrame.lookAt(p, Vector3.new(centre.X, p.Y, centre.Z)), size, text, Color3.fromRGB(205, 60, 130))
		end
	end
	sign("HallSign", Vector2.new(13, 1.6), "Grand Trading Hall")
	sign("InnSign", Vector2.new(5, 1.1), "The Starlit Inn")
	sign("BaySign", Vector2.new(6, 1.2), "Caravan Bay")
	return pivots
end

-- ---------------------------------------------------------------- remote
local function onAction(player: Player, action: any, a: any, b: any, c: any)
	if type(action) ~= "string" or not actLimiter:check(player) or not S.DataService.isReady(player) then
		return
	end
	if action == "go" then
		if not near(player, plazaKeeper, C.talkRange + 8) then
			return
		end
		if player:GetAttribute("Carrying") then
			fx:FireAllClients("LirienTalk", { userId = player.UserId, kind = "carry", where = "plaza" })
			return
		end
		fx:FireAllClients("LirienTalk", { userId = player.UserId, kind = "warp", where = "plaza" })
		task.delay(C.warpDelay, function()
			if player.Parent then
				MarketService.enter(player)
			end
		end)
	elseif action == "home" then
		if inside[player] then
			fx:FireAllClients("LirienTalk", { userId = player.UserId, kind = "home", where = "hub" })
			MarketService.leave(player)
		end
	elseif action == "list" then
		list(player, a, b)
	elseif action == "unlist" then
		unlist(player, a)
	elseif action == "buy" then
		buy(player, a, b, c)
	elseif action == "lock" then
		setLock(player, a, b)
	elseif action == "close" then
		closeStall(player)
	elseif action == "claim" then
		local st = stalls[tonumber(a) or 0]
		if st and nearStall(player, st) then
			claim(player, st)
		end
	end
end

function MarketService.init(services)
	S = services
	fx = Remotes.get("Fx")
	remote = Remotes.get("Market")
end

function MarketService.start()
	local hub = Instance.new("Folder")
	hub.Name = "TradingHub"
	hub.Parent = Workspace
	hub:SetAttribute("Origin", origin.Position)
	local pivots = buildHub(hub)
	local stallFolder = Instance.new("Folder")
	stallFolder.Name = "Stalls"
	stallFolder.Parent = hub
	buildStalls(stallFolder, pivots)
	if pivots.Arrive then
		arriveCf = CFrame.lookAt(pivots.Arrive + Vector3.new(0, 3.5, 0), Vector3.new(origin.X, pivots.Arrive.Y + 3.5, origin.Z))
	end
	-- the hub's caravan and Lirien, in the caravan bay
	if pivots.CaravanStop and pivots.CaravanFace then
		local cf = CFrame.lookAt(pivots.CaravanStop, Vector3.new(pivots.CaravanFace.X, pivots.CaravanStop.Y, pivots.CaravanFace.Z))
		buildCaravan(hub, cf, "Caravan")
	end
	if pivots.Exit then
		local feet = CFrame.lookAt(pivots.Exit, Vector3.new(origin.X, pivots.Exit.Y, origin.Z))
		hubKeeper = buildKeeper(hub, feet, "Lirien", "Ride home", function(player)
			if inside[player] and near(player, hubKeeper, C.talkRange + 8) then
				fx:FireAllClients("LirienTalk", { userId = player.UserId, kind = "home", where = "hub" })
				task.delay(C.warpDelay, function()
					if player.Parent then
						MarketService.leave(player)
					end
				end)
			end
		end)
	end
	-- the plaza caravan and Lirien
	local plaza = Instance.new("Folder")
	plaza.Name = "LirienCaravan"
	plaza.Parent = Workspace
	local at = C.standAt
	local hit = Workspace:Raycast(at + Vector3.new(0, 30, 0), Vector3.new(0, -60, 0))
	local ground = if hit then hit.Position.Y else at.Y
	local ccf = CFrame.lookAt(Vector3.new(at.X, ground, at.Z), Vector3.new(C.faceToward.X, ground, C.faceToward.Z))
	buildCaravan(plaza, ccf, "Caravan")
	plaza:SetAttribute("CaravanCf", ccf)
	plazaKeeper = buildKeeper(plaza, ccf * CFrame.new(-5.2, 0, -1.0), "Lirien", "Travel", function(player)
		if not near(player, plazaKeeper, C.talkRange + 8) then
			return
		end
		fx:FireAllClients("LirienTalk", { userId = player.UserId, kind = "hello", where = "plaza" })
		fx:FireClient(player, "LirienMenu", {})
	end)
	homeCf = ccf * CFrame.new(-6.5, 3.5, -6.0)

	remote.OnServerEvent:Connect(onAction)
	local function track(player: Player)
		player.CharacterAdded:Connect(function()
			-- respawning always lands you back home
			inside[player] = nil
			player:SetAttribute("InHub", false)
		end)
	end
	for _, p in Players:GetPlayers() do
		track(p)
	end
	Players.PlayerAdded:Connect(track)
	Players.PlayerRemoving:Connect(function(player)
		-- the Peps on sale leave with their owner (SessionService saved them with the rest)
		local idx = stallOf[player]
		local st = idx and stalls[idx]
		if st then
			st.owner = nil
			st.items = {}
			refreshStall(st)
			fx:FireAllClients("MarketClosed", { stall = st.index })
		end
		stallOf[player] = nil
		inside[player] = nil
		warping[player] = nil
		talkLimiter:clear(player)
		actLimiter:clear(player)
		buyLimiter:clear(player)
	end)
	-- anyone who falls off the island is caught and set back down at the caravan bay
	task.spawn(function()
		while true do
			task.wait(1)
			for player in inside do
				local hrp = rootOf(player)
				if hrp and hrp.Position.Y < origin.Y - 25 then
					hrp.Parent:PivotTo(arriveCf)
				end
			end
		end
	end)
	-- Studio-only test hook: Workspace attribute DebugHub = "enter" / "leave"
	if RunService:IsStudio() then
		Workspace:GetAttributeChangedSignal("DebugHub"):Connect(function()
			local v = Workspace:GetAttribute("DebugHub")
			if type(v) ~= "string" then
				return
			end
			Workspace:SetAttribute("DebugHub", nil)
			for _, p in Players:GetPlayers() do
				if v == "enter" then
					MarketService.enter(p)
				elseif v == "leave" then
					MarketService.leave(p)
				end
			end
		end)
	end
end

return MarketService
