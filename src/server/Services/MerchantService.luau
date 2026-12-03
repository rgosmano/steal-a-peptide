--!strict
-- MerchantService: Lunette the Trinket Merchant and her market stall on the east plaza.
-- The stall (art/StallKit.glb → ServerStorage.Art.Stall) is built here once. Lunette herself is
-- an invisible collider "Root" with a Talk prompt; every client dresses and animates her
-- (MerchantController, art/MerchantKit.glb → ReplicatedStorage.Art.Merchant) and animates the
-- stall's lanterns and orrery. Talking to her sends you to her Thrift Boutique (ThriftService):
-- she curtsies, says her line, and you vanish in a puff of sparkles. Carrying a Pep? She asks you
-- to put it down first (no escaping with a stolen Pep).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local RateLimiter = require(Shared.Util.RateLimiter)
local Remotes = require(Shared.Util.Remotes)

local MerchantService = {}
local S: any
local fx: RemoteEvent
local talkLimiter = RateLimiter.new(0.4, 1)
local C = Config.Merchant
local backCf: CFrame? = nil -- where the Thrift Boutique door drops you: in front of her stall

local STALL_COLORS: { [string]: Color3 } = {
	Wood = Color3.fromRGB(232, 178, 128),
	WoodDark = Color3.fromRGB(176, 114, 88),
	Pink = Color3.fromRGB(240, 96, 156),
	Cream = Color3.fromRGB(255, 246, 236),
	Gold = Color3.fromRGB(245, 192, 72),
	Gem = Color3.fromRGB(255, 100, 180),
	Amethyst = Color3.fromRGB(190, 125, 255),
	Aqua = Color3.fromRGB(125, 215, 255),
	Brown = Color3.fromRGB(120, 70, 55),
	Purple = Color3.fromRGB(155, 78, 160),
	Glow = Color3.fromRGB(255, 226, 150),
	Glass = Color3.fromRGB(225, 242, 255),
	Plush = Color3.fromRGB(255, 226, 236),
	Dark = Color3.fromRGB(70, 36, 44),
}
-- big structural pieces players bump into; props, trim and lanterns don't collide
local SOLID: { [string]: boolean } = { Wood = true, WoodDark = true, Cream = true, Pink = true }

function MerchantService.init(services)
	S = services
	fx = Remotes.get("Fx")
end

function MerchantService.returnCFrame(): CFrame?
	return backCf
end

local function stallFrame(): CFrame
	local at = C.stallAt
	local hit = Workspace:Raycast(at + Vector3.new(0, 30, 0), Vector3.new(0, -60, 0))
	local ground = if hit then hit.Position.Y else at.Y
	local pos = Vector3.new(at.X, ground, at.Z)
	return CFrame.lookAt(pos, Vector3.new(C.faceToward.X, ground, C.faceToward.Z))
end

-- Builds the stall from the kit. Returns the folder and where Lunette stands (world CFrame of
-- the point between her feet, facing out of the stall), or nil without the kit.
local function buildStall(parent: Instance, at: CFrame): CFrame?
	local art = ServerStorage:FindFirstChild("Art")
	local kit = art and art:FindFirstChild("Stall")
	local originPart = kit and kit:FindFirstChild("Pivot_Origin")
	if not kit or not originPart or not originPart:IsA("BasePart") then
		return nil
	end
	local base = CFrame.new(originPart.Position)
	local stall = Instance.new("Model")
	stall.Name = "Stall"
	local keeper = at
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
			if colour == "Keeper" then
				keeper = CFrame.new(world.Position) * at.Rotation
			elseif colour == "Sign" then
				-- the shop name, painted on the sign board
				local sign = Instance.new("Part")
				sign.Name = "SignFace"
				sign.Size = Vector3.new(4, 0.85, 0.05)
				sign.CFrame = CFrame.new(world.Position) * at.Rotation * CFrame.new(0, 0, -0.01)
				sign.Transparency = 1
				sign.Anchored = true
				sign.CanCollide = false
				sign.CanQuery = false
				sign.CanTouch = false
				local gui = Instance.new("SurfaceGui")
				gui.Face = Enum.NormalId.Front
				gui.PixelsPerStud = 60
				gui.LightInfluence = 0.2
				local label = Instance.new("TextLabel")
				label.Size = UDim2.fromScale(1, 1)
				label.BackgroundTransparency = 1
				label.Text = `{C.name}'s Trinkets` -- the board has gold stars either side already
				label.Font = Enum.Font.FredokaOne
				label.TextScaled = true
				label.TextColor3 = Color3.fromRGB(200, 50, 120)
				label.TextStrokeColor3 = Color3.fromRGB(255, 240, 210)
				label.TextStrokeTransparency = 0
				label.Parent = gui
				gui.Parent = sign
				sign.Parent = stall
			else
				-- joints the client animates around (lanterns, orrery rings)
				stall:SetAttribute("Pivot" .. colour, world.Position)
			end
			continue
		end
		local p = t:Clone()
		p.Anchored = true
		p.CanCollide = group == "Stall" and SOLID[colour] == true
		p.CanQuery = p.CanCollide
		p.CanTouch = false
		p.CastShadow = colour ~= "Glass" and colour ~= "Glow"
		p.Color = STALL_COLORS[colour] or p.Color
		p.Material = if colour == "Glow" then Enum.Material.Neon
			elseif colour == "Glass" or colour == "Gem" or colour == "Amethyst" or colour == "Aqua" then Enum.Material.Glass
			else Enum.Material.SmoothPlastic
		p.Transparency = if colour == "Glass" then 0.55 else 0
		p.Reflectance = if colour == "Gold" then 0.15 elseif colour == "Glass" then 0.2 else 0
		p.CFrame = world
		p:SetAttribute("Group", group)
		if colour == "Glow" then
			local light = Instance.new("PointLight")
			light.Color = Color3.fromRGB(255, 210, 150)
			light.Brightness = 1.6
			light.Range = 14
			light.Parent = p
		end
		p.Parent = stall
	end
	stall.Parent = parent
	return keeper
end

-- Lunette: an invisible collider the size of her, with the Talk prompt.
local function buildKeeper(parent: Instance, feet: CFrame)
	local m = Instance.new("Model")
	m.Name = "Keeper"
	m:SetAttribute("Look", "art")
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(1.8, 6.6, 1.4)
	root.CFrame = feet * CFrame.new(0, 3.3, 0)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = true
	root.CanTouch = false
	root.Parent = m
	m.PrimaryPart = root
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Thrift Shop"
	prompt.ObjectText = `{C.name} ✨ {C.title}`
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = C.talkRange
	prompt.RequiresLineOfSight = false
	prompt.UIOffset = Vector2.new(0, 40)
	prompt.Parent = root
	prompt.Triggered:Connect(function(player: Player)
		if not talkLimiter:check(player) then
			return
		end
		local char = player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not hrp or (hrp.Position - root.Position).Magnitude > C.talkRange + 6 then
			return
		end
		if player:GetAttribute("Carrying") then
			fx:FireAllClients("MerchantTalk", { userId = player.UserId, carry = true })
			return
		end
		fx:FireAllClients("MerchantTalk", { userId = player.UserId, warp = true })
		task.delay(Config.Thrift.warpDelay, function()
			if player.Parent and not player:GetAttribute("Carrying") then
				S.ThriftService.enter(player)
			end
		end)
	end)
	m.Parent = parent
	-- a few steps in front of her, facing out over the plaza
	backCf = CFrame.new(feet.Position + feet.LookVector * 8 + Vector3.new(0, 3.5, 0)) * feet.Rotation
end

function MerchantService.start()
	local folder = Instance.new("Folder")
	folder.Name = "Merchant"
	folder.Parent = Workspace
	local at = stallFrame()
	local feet = buildStall(folder, at)
	local art = ReplicatedStorage:FindFirstChild("Art")
	if feet and art and art:FindFirstChild("Merchant") then
		buildKeeper(folder, feet)
	end
	Players.PlayerRemoving:Connect(function(player)
		talkLimiter:clear(player)
	end)
end

return MerchantService
