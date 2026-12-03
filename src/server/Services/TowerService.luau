--!strict
-- TowerService: the Candy Tower, a spiral obby at the east end of the plaza. Climb the candy
-- platforms around a candy-cane pole, ring the bell on top: once a day it pays a prize, every
-- other time it's just a big satisfying DING everyone hears. Falling only drops you back onto the
-- plaza (low punishment, instant retry).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local Format = require(Shared.Util.Format)
local Remotes = require(Shared.Util.Remotes)

local TowerService = {}
local S: any
local fx: RemoteEvent
local topY = 0
local bellPart: BasePart
local lastRing: { [Player]: number } = {}

local CANDY = {
	Color3.fromRGB(255, 120, 180),
	Color3.fromRGB(120, 220, 255),
	Color3.fromRGB(255, 220, 90),
	Color3.fromRGB(150, 240, 150),
	Color3.fromRGB(200, 150, 255),
	Color3.fromRGB(255, 170, 110),
}

function TowerService.init(services)
	S = services
	fx = Remotes.get("Fx")
end

local function part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- Phase 4 art: ServerStorage.Art.Landmark (asset 87605598361011) + Art.Candy's cane stripe.
-- The step blocks stay as the obby's colliders; cookies are visual only. Falls back to greybox.
local function art(kit: string, name: string): MeshPart?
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

local function visual(p: BasePart)
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
end

local function build()
	local T = Config.Tower
	local model = Instance.new("Model")
	model.Name = "CandyTower"
	local c = T.center
	-- candy-cane pole (decor; platforms orbit it), stopping just under the top platform
	topY = (T.steps + 1) * T.rise
	local segs = math.floor((topY - 4) / 4) + 1
	local stripe = art("Candy", "CaneStripe")
	if stripe then
		local h = segs * 4
		local pole = part(model, "Pole", Vector3.new(h, 4, 4), CFrame.new(c + Vector3.new(0, h / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color3.new(1, 1, 1))
		pole.Shape = Enum.PartType.Cylinder
		stripe.Name = "PoleStripe"
		stripe.Size = Vector3.new(4.7, h, 4.7)
		stripe.CFrame = CFrame.new(c + Vector3.new(0, h / 2, 0))
		stripe.Color = Color3.fromRGB(255, 90, 120)
		visual(stripe)
		stripe.Parent = model
	else
		for k = 0, segs - 1 do
			local seg = part(
				model,
				"Pole",
				Vector3.new(4, 4, 4),
				CFrame.new(c + Vector3.new(0, 2 + k * 4, 0)) * CFrame.Angles(0, 0, math.rad(90)),
				if k % 2 == 0 then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(255, 90, 120)
			)
			seg.Shape = Enum.PartType.Cylinder
		end
	end
	-- spiral steps (sugar cookies with sprinkles); every 6th is a wider, glowing rest stop
	for i = 1, T.steps do
		local a = math.rad(i * 40)
		local pos = c + Vector3.new(math.cos(a) * T.radius, i * T.rise, math.sin(a) * T.radius)
		local rest = i % 6 == 0
		local w = if rest then 8 else 5
		local color = CANDY[(i - 1) % #CANDY + 1]
		local step = part(model, "Step" .. i, Vector3.new(w, 1, w), CFrame.new(pos), color, if rest then Enum.Material.Neon else nil)
		step:SetAttribute("Kind", "towerStep")
		local cookie = art("Landmark", "CookieStep")
		if cookie then
			step.Transparency = 1 -- still the collider
			cookie.Name = "Cookie"
			cookie.Size = Vector3.new(w * 1.04, 1, w * 1.04)
			cookie.CFrame = CFrame.new(pos) * CFrame.Angles(0, a, 0)
			cookie.Color = color
			cookie.Material = if rest then Enum.Material.Neon else Enum.Material.SmoothPlastic
			visual(cookie)
			cookie.Parent = model
			local sprinkles = art("Landmark", "Sprinkles")
			if sprinkles then
				sprinkles.Size = Vector3.new(w * 0.73, 0.06, w * 0.75)
				sprinkles.CFrame = CFrame.new(pos + Vector3.new(0, 0.53, 0)) * CFrame.Angles(0, a * 2, 0)
				sprinkles.Color = if i % 2 == 0 then Color3.new(1, 1, 1) else Color3.fromRGB(255, 90, 160)
				visual(sprinkles)
				sprinkles.Parent = model
			end
		end
	end
	-- top: a round candy platform (frosted like a cake) with the bell
	local top = part(model, "Top", Vector3.new(1, 14, 14), CFrame.new(c + Vector3.new(0, topY, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(255, 200, 230))
	top.Shape = Enum.PartType.Cylinder
	local frosting = art("Landmark", "TopFrosting")
	if frosting then
		frosting.CFrame = CFrame.new(c + Vector3.new(0, topY - 0.31, 0))
		frosting.Color = Color3.fromRGB(255, 245, 250)
		visual(frosting)
		frosting.Parent = model
	end
	part(model, "BellPost", Vector3.new(0.6, 5, 0.6), CFrame.new(c + Vector3.new(0, topY + 3, 0)), Color3.fromRGB(120, 90, 150))
	local bellMesh = art("Landmark", "TowerBell")
	if bellMesh then
		-- a real flared bell (crown + clapper); AnimController swings it from its base CFrame
		bellMesh.Name = "Bell"
		bellMesh.CFrame = CFrame.new(c + Vector3.new(0, topY + 5.5, 0))
		bellMesh.Color = Config.GoldColor
		bellMesh.Material = Enum.Material.Metal
		bellMesh.Parent = model
		bellPart = bellMesh
	else
		bellPart = part(model, "Bell", Vector3.new(3, 3, 3), CFrame.new(c + Vector3.new(0, topY + 5.5, 0)), Config.GoldColor, Enum.Material.Metal)
		bellPart.Shape = Enum.PartType.Ball
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Ring!"
	prompt.ObjectText = "Candy Tower Bell"
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.HoldDuration = 0
	prompt.Parent = bellPart
	prompt.Triggered:Connect(function(player)
		TowerService.ring(player)
	end)
	-- sign at the bottom
	local sign = part(model, "Sign", Vector3.new(1, 1, 1), CFrame.new(c + Vector3.new(-14, 4, 0)), Color3.new(1, 1, 1))
	sign.Transparency = 1
	sign.CanCollide = false
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(260, 70)
	bb.MaxDistance = 120
	bb.LightInfluence = 0
	bb.Parent = sign
	local l = Instance.new("TextLabel")
	l.Size = UDim2.fromScale(1, 1)
	l.BackgroundTransparency = 1
	l.Text = "🍭 CANDY TOWER\nClimb & ring the bell! 🔔"
	l.TextScaled = true
	l.Font = Enum.Font.FredokaOne
	l.TextColor3 = Color3.fromRGB(255, 120, 190)
	l.TextStrokeTransparency = 0.2
	l.Parent = bb
	model.Parent = Workspace:WaitForChild("World")
end

local function today(): number
	return os.time() // 86400
end

function TowerService.ring(player: Player)
	local hrp = S.CarryService.rootPart(player)
	local data = S.DataService.get(player)
	if not hrp or not data or not S.DataService.isReady(player) then
		return
	end
	-- must really be up there (prompt distance is client-side; re-check on the server)
	if hrp.Position.Y < topY - 4 or (hrp.Position - bellPart.Position).Magnitude > 16 then
		return
	end
	local now = os.clock()
	if now - (lastRing[player] or -math.huge) < 2 then
		return
	end
	lastRing[player] = now
	local prize = 0
	if data.towerDay ~= today() then
		data.towerDay = today()
		prize = math.max(Config.Tower.prizeMin, math.floor(S.EconomyService.incomePerSecond(player) * Config.Tower.prizeSeconds))
		S.EconomyService.addCoins(player, prize)
		S.QuestService.bump(player, "towers", 1, true)
		S.EconomyService.notify(player, `🔔 You climbed the Candy Tower! Prize: 💰{Format.abbrev(prize)}`, "good")
		S.FoldexService.callout(`🔔 {player.DisplayName} rang the Candy Tower bell!`, Color3.fromRGB(255, 150, 210))
		S.EconomyService.sync(player)
	else
		S.EconomyService.notify(player, "🔔 DING! Today's prize is claimed — come back tomorrow for another!", "info")
	end
	fx:FireAllClients("TowerBell", { pos = bellPart.Position, by = player.UserId, prize = prize })
end

function TowerService.start()
	build()
	Players.PlayerRemoving:Connect(function(player)
		lastRing[player] = nil
	end)
end

return TowerService
