--!strict
-- AdminService: "admin abuse" events, the live-ops moments big Roblox games run on weekends.
-- Only admins can trigger them: the experience owner (or, for group games, members ranked
-- Config.Admins.groupRank+), plus Config.Admins.userIds. In Studio everyone counts as admin so
-- you can test. Every event helps the WHOLE server (nobody gets punished), and every one is
-- announced on the big screen so players feel the "everyone ran at once" moment.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local PepMath = require(Shared.Util.PepMath)
local RateLimiter = require(Shared.Util.RateLimiter)
local Remotes = require(Shared.Util.Remotes)

local AdminService = {}
local S: any
local limiter = RateLimiter.new(0.5, 2)
local admins: { [Player]: boolean } = {}

local PURPLE = Color3.fromRGB(200, 140, 255)

function AdminService.init(services)
	S = services
end

local function checkAdmin(player: Player): boolean
	if RunService:IsStudio() then
		return true
	end
	if table.find(Config.Admins.userIds, player.UserId) then
		return true
	end
	if game.CreatorType == Enum.CreatorType.User then
		return player.UserId == game.CreatorId
	end
	local ok, rank = pcall(function()
		return player:GetRankInGroup(game.CreatorId)
	end)
	return ok and type(rank) == "number" and rank >= Config.Admins.groupRank
end

function AdminService.isAdmin(player: Player): boolean
	return admins[player] == true
end

local function announce(text: string)
	S.FoldexService.callout(`⚡ ADMIN EVENT: {text} ⚡`, PURPLE)
	S.FoldexService.rumor(`Admin event: {text}`)
end

-- Every client puts on the sky that goes with an event for a few seconds (WeatherController):
-- "luck" = green sparkles, "coins" = a coin shower, "peprain" = rain clouds.
local function eventWeather(kind: string, seconds: number)
	Remotes.get("Fx"):FireAllClients("EventWeather", { kind = kind, seconds = seconds })
end

-- cmd: "weather" (arg = coat id) | "golden" | "luck" | "coins" | "rain" | "coat" (arg = coat id)
local function run(player: Player, cmd: any, arg: any)
	if not admins[player] or type(cmd) ~= "string" or not limiter:check(player) then
		return
	end
	if arg ~= nil and (type(arg) ~= "string" or #arg > 20) then
		return
	end
	local E = Config.AdminEvents
	if cmd == "weather" then
		if type(arg) ~= "string" or not PepMath.mutation(arg) then
			return
		end
		if S.WeatherService.isActive() then
			S.EconomyService.notify(player, "Weather is already running — wait for it to end.", "error")
			return
		end
		announce(`{Config.Weather.names[arg]}`)
		task.spawn(S.WeatherService.run, arg)
	elseif cmd == "golden" then
		task.spawn(function()
			if not S.RibosomeService.runGolden() then
				S.EconomyService.notify(player, "A Golden Ribosome is already happening!", "error")
			end
		end)
		announce("GOLDEN RIBOSOME")
	elseif cmd == "luck" then
		S.RibosomeService.setEventLuck(E.luckMult, E.luckSeconds)
		announce(`🍀 LUCKY BELT ×{E.luckMult} for {E.luckSeconds // 60} min`)
		eventWeather("luck", 20)
	elseif cmd == "coins" then
		S.EconomyService.setEventCoins(E.coinsMult, E.coinsSeconds)
		announce(`💰 ×{E.coinsMult} COINS for everyone, {E.coinsSeconds // 60} min`)
		eventWeather("coins", 15)
	elseif cmd == "rain" then
		S.RibosomeService.pepRain(E.rainCount)
		announce("🌧️ PEP RAIN")
		eventWeather("peprain", 25)
	elseif cmd == "bandit" then
		if not S.BanditService.spawn(nil) then
			S.EconomyService.notify(player, "No unlocked Lab with Peps right now (or a Bandit is already out).", "error")
			return
		end
		announce("🦝 BEAD BANDIT ON THE LOOSE")
	elseif cmd == "coat" then
		if type(arg) ~= "string" or not PepMath.mutation(arg) then
			return
		end
		local mut = PepMath.mutation(arg) :: any
		local n = S.WeatherService.coatAll(arg)
		announce(`{mut.icon} {string.upper(mut.name)} STORM — {n} Peps changed!`)
	else
		return
	end
	S.MetricsService.log(player, "admin_event", 1, cmd)
end

function AdminService.start()
	Remotes.get("AdminCommand").OnServerEvent:Connect(run)
	local function onAdded(player: Player)
		task.spawn(function()
			local yes = checkAdmin(player)
			if player.Parent then
				admins[player] = yes
				player:SetAttribute("IsAdmin", yes)
			end
		end)
	end
	Players.PlayerAdded:Connect(onAdded)
	for _, p in Players:GetPlayers() do
		onAdded(p)
	end
	Players.PlayerRemoving:Connect(function(player)
		admins[player] = nil
		limiter:clear(player)
	end)
end

return AdminService
