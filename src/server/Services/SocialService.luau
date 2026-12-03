--!strict
-- SocialService: showing off.
--  * Buddy Pep — pick one of your Peps (Pep menu → ⭐ Buddy) and a small copy of it bobs along
--    behind you everywhere. The real Pep stays on its pad (so it can still be stolen); the buddy
--    is only a look-alike every client draws from a published appearance (BuddyController).
--  * Titles — an earned title floats over your head ("🦹 Master Thief", "🌀 Fold Wizard"...).
--    Earned by playing only, never sold.
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local RateLimiter = require(Shared.Util.RateLimiter)
local Remotes = require(Shared.Util.Remotes)

local SocialService = {}
local S: any
local buddyLimiter = RateLimiter.new(1, 3)

function SocialService.init(services)
	S = services
end

-- ---------- buddy ----------

local function appearance(rec: any): string
	local d = rec.data
	return HttpService:JSONEncode({
		id = d.id,
		rarity = d.rarity,
		chain = d.chain,
		colors = d.colors,
		shape = d.shape,
		hat = d.hat,
		mut = d.mut,
		golden = d.golden,
	})
end

local function publishBuddy(player: Player)
	local data = S.DataService.get(player)
	local value: string? = nil
	if data and data.buddyId ~= "" then
		local rec = S.PepService.get(data.buddyId)
		-- only while you own it (a stolen buddy disappears until it's back home)
		if rec and rec.ownerId == player.UserId then
			value = appearance(rec)
		end
	end
	if player:GetAttribute("Buddy") ~= value then
		player:SetAttribute("Buddy", value)
	end
	local id = if data then data.buddyId else ""
	if player:GetAttribute("BuddyId") ~= id then
		player:SetAttribute("BuddyId", id)
	end
end

local function setBuddy(player: Player, pepId: any)
	if type(pepId) ~= "string" or #pepId > 40 or not buddyLimiter:check(player) then
		return
	end
	local data = S.DataService.get(player)
	local rec = S.PepService.get(pepId)
	if not data or not rec or rec.ownerId ~= player.UserId then
		return
	end
	if data.buddyId == pepId then
		data.buddyId = ""
		S.EconomyService.notify(player, "Your buddy went back to the Lab 🏠")
	else
		data.buddyId = pepId
		S.EconomyService.notify(player, `⭐ {rec.model:GetAttribute("DisplayName") or "Your Pep"} is your buddy now!`, "good")
	end
	publishBuddy(player)
end

-- ---------- titles ----------

local function statValue(player: Player, data: any, stat: string): number
	if stat == "index" then
		return S.IndexService.found(player)
	elseif stat == "evolves" then
		return data.evolves
	end
	return tonumber(data.stats[stat]) or 0
end

function SocialService.title(player: Player): any?
	local data = S.DataService.get(player)
	if not data then
		return nil
	end
	for _, t in Config.Titles do
		if statValue(player, data, t.stat) >= t.min then
			return t
		end
	end
	return nil
end

local function applyTitle(player: Player)
	local t = SocialService.title(player)
	local head = player.Character and player.Character:FindFirstChild("Head")
	if not t or not head then
		return
	end
	local gui = head:FindFirstChild("TitleTag") :: BillboardGui?
	if not gui then
		local g = Instance.new("BillboardGui")
		g.Name = "TitleTag"
		g.Size = UDim2.fromOffset(170, 30)
		g.StudsOffset = Vector3.new(0, 5.8, 0)
		g.MaxDistance = 70
		g.LightInfluence = 0
		local label = Instance.new("TextLabel")
		label.Name = "Text"
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.TextScaled = true
		label.Font = Enum.Font.FredokaOne
		label.TextStrokeTransparency = 0.25
		label.Parent = g
		g.Parent = head
		gui = g
	end
	local label = (gui :: BillboardGui):FindFirstChild("Text") :: TextLabel
	if label.Text ~= t.text then
		label.Text = t.text
		label.TextColor3 = t.color
		-- a title earned this session is a moment (but not the one you joined with, or a respawn)
		local seen = player:GetAttribute("TitleSeen")
		if seen ~= nil and seen ~= t.text then
			S.EconomyService.notify(player, `🏷️ New title: {t.text}!`, "good")
		end
		player:SetAttribute("TitleSeen", t.text)
	end
end

function SocialService.start()
	Remotes.get("SetBuddy").OnServerEvent:Connect(setBuddy)
	Players.PlayerRemoving:Connect(function(player)
		buddyLimiter:clear(player)
	end)
	task.spawn(function()
		while true do
			task.wait(1)
			for _, p in Players:GetPlayers() do
				if S.DataService.isReady(p) then
					publishBuddy(p)
					applyTitle(p)
				end
			end
		end
	end)
end

return SocialService
