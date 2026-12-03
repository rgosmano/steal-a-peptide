--!strict
-- MonetizationService: game passes (cosmetic / convenience only — nothing that decides fights),
-- receipt processing with idempotency, and PolicyService checks.
-- The one paid random item is the Prism Capsule (Config.Monetization.Capsules, sold at Professor
-- Posy's stand with its odds shown). It is hidden and refused wherever ArePaidRandomItemsRestricted
-- is true (or unknown). A bought capsule is banked in the save first, then GachaService opens it.
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local PolicyService = game:GetService("PolicyService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local Format = require(Shared.Util.Format)
local PepMath = require(Shared.Util.PepMath)

local MonetizationService = {}
local S: any
local owned: { [Player]: { [string]: boolean } } = {}
local policies: { [Player]: any } = {}

function MonetizationService.init(services)
	S = services
	if Config.Monetization.HasPaidRandomItems then
		warn("[Monetization] Paid random items exist: odds must be shown and PolicyService honored.")
	end
end

function MonetizationService.owns(player: Player, passName: string): boolean
	local o = owned[player]
	return o ~= nil and o[passName] == true
end

function MonetizationService.ownedList(player: Player): { [string]: boolean }
	return owned[player] or {}
end

-- What the client may show. Conservative defaults if PolicyService fails.
function MonetizationService.clientPolicy(player: Player): { paidRandomRestricted: boolean, communityText: boolean }
	local p = policies[player]
	if not p then
		return { paidRandomRestricted = true, communityText = false }
	end
	local links = p.AllowedExternalLinkReferences or {}
	return {
		paidRandomRestricted = p.ArePaidRandomItemsRestricted ~= false,
		communityText = table.find(links, "Discord") ~= nil,
	}
end

function MonetizationService.canSellRandom(player: Player): boolean
	return not MonetizationService.clientPolicy(player).paidRandomRestricted
end

local function applyPass(player: Player, name: string)
	if name == "ExtraPads" then
		S.PlotService.refreshPads(player)
	elseif name == "VIP" then
		MonetizationService.applyVipTag(player)
	elseif name == "RainbowTrail" then
		MonetizationService.applyTrail(player)
	elseif name == "GoldBubble" then
		local plot = S.PlotService.get(player)
		if plot then
			S.MembraneService.applySkin(plot, player)
		end
	end
end

-- Cosmetics that live on the character (re-applied on every spawn by SessionService).
function MonetizationService.applyCosmetics(player: Player)
	MonetizationService.applyVipTag(player)
	MonetizationService.applyTrail(player)
end

function MonetizationService.applyTrail(player: Player)
	if not MonetizationService.owns(player, "RainbowTrail") then
		return
	end
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp or hrp:FindFirstChild("RainbowTrail") then
		return
	end
	local a0 = Instance.new("Attachment")
	a0.Name = "TrailTop"
	a0.Position = Vector3.new(0, 0.8, 0)
	a0.Parent = hrp
	local a1 = Instance.new("Attachment")
	a1.Name = "TrailBottom"
	a1.Position = Vector3.new(0, -1.6, 0)
	a1.Parent = hrp
	local trail = Instance.new("Trail")
	trail.Name = "RainbowTrail"
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = 0.6
	trail.LightEmission = 0.6
	trail.Transparency = NumberSequence.new(0.2, 1)
	trail.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 90, 140)),
		ColorSequenceKeypoint.new(0.25, Color3.fromRGB(255, 210, 80)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(110, 230, 140)),
		ColorSequenceKeypoint.new(0.75, Color3.fromRGB(90, 190, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(190, 120, 255)),
	})
	trail.Parent = hrp
end

-- 2× Coins multiplier for income (1 or 2).
function MonetizationService.incomeMult(player: Player): number
	return if MonetizationService.owns(player, "DoubleCoins") then 2 else 1
end

function MonetizationService.applyVipTag(player: Player)
	if not MonetizationService.owns(player, "VIP") then
		return
	end
	local char = player.Character
	local head = char and char:FindFirstChild("Head")
	if not head or head:FindFirstChild("VipTag") then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "VipTag"
	gui.Size = UDim2.fromOffset(90, 28)
	gui.StudsOffset = Vector3.new(0, 4.2, 0)
	gui.MaxDistance = 60
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = "⭐ VIP"
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.TextColor3 = Color3.fromRGB(255, 215, 60)
	label.TextStrokeTransparency = 0.3
	label.Parent = gui
	gui.Parent = head
end

function MonetizationService.setupPlayer(player: Player)
	owned[player] = {}
	local ok, info = pcall(function()
		return PolicyService:GetPolicyInfoForPlayerAsync(player)
	end)
	if ok then
		policies[player] = info
	end
	for name, pass in Config.Monetization.GamePasses do
		if pass.id ~= 0 then
			local has = false
			pcall(function()
				has = MarketplaceService:UserOwnsGamePassAsync(player.UserId, pass.id)
			end)
			if has then
				owned[player][name] = true
			end
		end
	end
end

function MonetizationService.promptPass(player: Player, name: string)
	local pass = Config.Monetization.GamePasses[name]
	if not pass then
		return
	end
	if MonetizationService.owns(player, name) then
		S.EconomyService.notify(player, "You already have this! 💖")
		return
	end
	if pass.id == 0 then
		S.EconomyService.notify(player, "Coming soon!")
		return
	end
	MarketplaceService:PromptGamePassPurchase(player, pass.id)
end

function MonetizationService.promptProduct(player: Player, name: string)
	local product = Config.Monetization.Products[name]
	if not product then
		return
	end
	if product.id == 0 then
		S.EconomyService.notify(player, "Coming soon!")
		return
	end
	MarketplaceService:PromptProductPurchase(player, product.id)
end

-- A Robux capsule (paid random item): only where PolicyService allows it, never when unknown.
function MonetizationService.promptCapsule(player: Player, name: string)
	local product = Config.Monetization.Capsules[name]
	if not product or not MonetizationService.canSellRandom(player) then
		return
	end
	if product.id == 0 then
		S.EconomyService.notify(player, "Coming soon!")
		return
	end
	MarketplaceService:PromptProductPurchase(player, product.id)
end

local function productById(id: number): (string?, any)
	for name, p in Config.Monetization.Products do
		if p.id ~= 0 and p.id == id then
			return name, p
		end
	end
	return nil, nil
end

local function capsuleById(id: number): any
	for _, p in Config.Monetization.Capsules do
		if p.id ~= 0 and p.id == id then
			return p
		end
	end
	return nil
end

local function grantPass(player: Player, name: string)
	local pass = Config.Monetization.GamePasses[name]
	owned[player] = owned[player] or {}
	owned[player][name] = true
	applyPass(player, name)
	S.EconomyService.notify(player, `Thank you! {pass.icon} {pass.name} unlocked.`, "good")
	S.EconomyService.sync(player)
end

local function processReceipt(receipt: any): Enum.ProductPurchaseDecision
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	local data = player and S.DataService.get(player)
	if not player or not data then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local purchaseId = tostring(receipt.PurchaseId)
	if table.find(data.receipts, purchaseId) then
		return Enum.ProductPurchaseDecision.PurchaseGranted -- already granted (idempotent)
	end
	local packName, pack = productById(receipt.ProductId)
	local capsule = capsuleById(receipt.ProductId)
	local legacy = Config.Monetization.DevProducts[receipt.ProductId]
	if not pack and not legacy and not capsule then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	if legacy and legacy.random and not MonetizationService.canSellRandom(player) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	if capsule then
		-- banked in the save first (so a full Lab or a crash never loses it), then opened
		data.gacha.bank += 1
		task.defer(function()
			S.GachaService.openBanked(player, capsule.capsule)
		end)
	end
	if pack and packName then
		-- coin packs: fixed formula, same one the shop showed (never random)
		local amount = PepMath.coinPack(S.EconomyService.incomePerSecond(player), pack.minutes, pack.min)
		S.EconomyService.addCoins(player, amount)
		S.EconomyService.notify(player, `Thank you! {pack.icon} +💰{Format.abbrev(amount)}`, "good")
		S.EconomyService.sync(player)
	end
	table.insert(data.receipts, purchaseId)
	while #data.receipts > 50 do
		table.remove(data.receipts, 1)
	end
	S.DataService.save(player, false)
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

function MonetizationService.start()
	MarketplaceService.ProcessReceipt = processReceipt
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player: Player, passId: number, purchased: boolean)
		if not purchased then
			return
		end
		for name, pass in Config.Monetization.GamePasses do
			if pass.id == passId and pass.id ~= 0 then
				grantPass(player, name)
			end
		end
	end)
	-- Studio-only test hook: Workspace attribute DebugGrantPass = "RainbowTrail" grants that pass
	-- to everyone for this session (passes have id 0 until they're created on the dashboard).
	if game:GetService("RunService"):IsStudio() then
		workspace:GetAttributeChangedSignal("DebugGrantPass"):Connect(function()
			local name = workspace:GetAttribute("DebugGrantPass")
			if type(name) == "string" and Config.Monetization.GamePasses[name] then
				for _, p in Players:GetPlayers() do
					grantPass(p, name)
				end
			end
		end)
	end
	Players.PlayerRemoving:Connect(function(player)
		owned[player] = nil
		policies[player] = nil
	end)
end

return MonetizationService
