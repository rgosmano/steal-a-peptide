--!strict
-- FoldexService: collection book (shapes discovered), big-screen call-outs, and the plaza
-- Rumor Board that leaks half-recipes ("Rare + ??? -> Bead Dragon") so kids trade secrets.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local PepMath = require(Shared.Util.PepMath)
local Remotes = require(Shared.Util.Remotes)

local FoldexService = {}
local S: any
local announce: RemoteEvent
local recentNews: { string } = {}
local calloutToken = 0

function FoldexService.init(services)
	S = services
	announce = Remotes.get("Announce")
end

-- Returns true if this was the player's first time folding this shape.
function FoldexService.discover(player: Player, shape: string): boolean
	local data = S.DataService.get(player)
	if not data or data.foldex[shape] then
		return false
	end
	data.foldex[shape] = true
	local count = 0
	for _ in data.foldex do
		count += 1
	end
	S.EconomyService.notify(player, `📖 NEW in your Foldex! ({count}/{#Config.Shapes})`, "good")
	return true
end

-- Big screen + top-of-screen banner for everyone.
function FoldexService.callout(text: string, color: Color3?)
	calloutToken += 1
	local token = calloutToken
	for _, label in S.WorldService.screenLabels do
		label.Text = text
		label.TextColor3 = color or Color3.fromRGB(255, 230, 120)
	end
	announce:FireAllClients(text, color)
	task.delay(7, function()
		if token == calloutToken then
			for _, label in S.WorldService.screenLabels do
				label.Text = "STEAL A PEPTIDE"
				label.TextColor3 = Color3.fromRGB(255, 230, 120)
			end
		end
	end)
end

function FoldexService.rumor(news: string)
	table.insert(recentNews, 1, news)
	if #recentNews > 3 then
		table.remove(recentNews)
	end
end

local function recipeHints(): { string }
	local hints = {}
	for key, shapeId in Config.Recipes do
		local lo, hi = string.match(key, "(%d+)-(%d+)")
		local shape = PepMath.shape(shapeId)
		if lo and hi and shape then
			local a = Config.Rarities[tonumber(lo) :: number].name
			local b = Config.Rarities[tonumber(hi) :: number].name
			table.insert(hints, { a = a, b = b, shape = shape })
		end
	end
	local out = {}
	for _, h in hints do
		if S.ConfigService.rng:NextNumber() < 0.5 then
			table.insert(out, `{h.a} + ??? → {h.shape.icon} {h.shape.name}`)
		else
			table.insert(out, `??? + {h.b} → {h.shape.icon} {h.shape.name}`)
		end
	end
	table.insert(out, "Two friends, SAME rarity → ⭐ ???")
	table.insert(out, "I heard Mythics fold into something HUGE…")
	return out
end

function FoldexService.start()
	task.spawn(function()
		while true do
			local hints = recipeHints()
			local lines = S.WorldService.rumorLines
			for i, line in lines do
				if i == #lines and recentNews[1] then
					line.Text = "📣 " .. recentNews[1]
				else
					line.Text = "🤫 " .. hints[S.ConfigService.rng:NextInteger(1, #hints)]
				end
			end
			task.wait(9)
		end
	end)

	Players.PlayerAdded:Connect(function(player)
		task.delay(8, function()
			if player.Parent then
				-- In-game we may only mention the community, never link/handle (CLAUDE.md rule 4).
				if S.MonetizationService.clientPolicy(player).communityText then
					S.EconomyService.notify(player, "Join our Community Server — link on the game's page.", "info")
				end
			end
		end)
	end)
end

return FoldexService
