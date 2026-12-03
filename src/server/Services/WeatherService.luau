--!strict
-- WeatherService: server-wide weather every 5–8 minutes (Snow Day, Lava Splash, Rainbow Rain,
-- Meteor Shower). For 60 s the sky changes for everyone, belt spawns often wear the weather's
-- mutation coat, and Peps sitting on pads can catch it too. A shared, visible "everyone ran at
-- once" moment (playground-recall-sim) that also gives day-to-day variety. Free, never sold.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local PepMath = require(Shared.Util.PepMath)
local Remotes = require(Shared.Util.Remotes)

local WeatherService = {}
local S: any
local fx: RemoteEvent
local active: string? = nil

function WeatherService.init(services)
	S = services
	fx = Remotes.get("Fx")
end

function WeatherService.current(): string?
	return active
end

-- Coats one pad Pep with a mutation and tells everyone (the owner gets a toast).
local function mutatePadPep(rec: any, mutId: string)
	rec.data.mut = mutId
	local fresh = S.PepService.rebuild(rec)
	if not fresh then
		return
	end
	fx:FireAllClients("Mutated", { pepId = fresh.data.id, mut = mutId })
	local owner = Players:GetPlayerByUserId(fresh.ownerId)
	if owner then
		local mut = PepMath.mutation(mutId)
		if mut then
			S.EconomyService.notify(owner, `{mut.icon} One of your Peps turned {mut.name}! ×{mut.mult} coins`, "good")
		end
		S.EconomyService.sync(owner)
	end
end

-- Coats every un-coated Pep sitting on a pad (admin "Mutation Storm" / Studio test hook).
function WeatherService.coatAll(mutId: string): number
	if not PepMath.mutation(mutId) then
		return 0
	end
	local picks = {}
	for _, rec in S.PepService.all() do
		if rec.state == "Pad" and not rec.data.mut and not rec.data.golden then
			table.insert(picks, rec)
		end
	end
	for _, rec in picks do
		mutatePadPep(rec, mutId)
	end
	return #picks
end

function WeatherService.isActive(): boolean
	return active ~= nil
end

function WeatherService.run(mutId: string)
	local W = Config.Weather
	local title = W.names[mutId] or "WEATHER"
	local startsAt = Workspace:GetServerTimeNow() + W.warning
	fx:FireAllClients("Weather", { phase = "warn", mut = mutId, at = startsAt, title = title })
	S.FoldexService.callout(`{title} is coming!`, (PepMath.mutation(mutId) :: any).color)
	task.wait(W.warning)

	active = mutId
	local endsAt = Workspace:GetServerTimeNow() + W.duration
	Workspace:SetAttribute("Weather", mutId)
	Workspace:SetAttribute("WeatherEnds", endsAt)
	fx:FireAllClients("Weather", { phase = "start", mut = mutId, ends = endsAt, title = title })
	S.FoldexService.rumor(`{title} hit the server!`)

	local elapsed = 0
	while elapsed < W.duration do
		task.wait(W.padTick)
		elapsed += W.padTick
		-- collect first: rebuilding a Pep removes and re-adds its registry entry
		local picks = {}
		for _, rec in S.PepService.all() do
			if rec.state == "Pad" and not rec.data.mut and not rec.data.golden and S.ConfigService.rng:NextNumber() < W.padChance then
				table.insert(picks, rec)
			end
		end
		for _, rec in picks do
			mutatePadPep(rec, mutId)
		end
	end

	active = nil
	Workspace:SetAttribute("Weather", nil)
	Workspace:SetAttribute("WeatherEnds", nil)
	fx:FireAllClients("Weather", { phase = "end", mut = mutId })
end

function WeatherService.start()
	-- Studio-only test hook: set Workspace attribute DebugWeather = "rainbow" (etc.) to trigger now.
	if game:GetService("RunService"):IsStudio() then
		Workspace:GetAttributeChangedSignal("DebugWeather"):Connect(function()
			local id = Workspace:GetAttribute("DebugWeather")
			if type(id) == "string" and PepMath.mutation(id) and not active then
				task.spawn(WeatherService.run, id)
			end
		end)
		-- DebugCoatPads = "galaxy" coats every un-mutated pad Pep right away (tests the rebuild path)
		Workspace:GetAttributeChangedSignal("DebugCoatPads"):Connect(function()
			local id = Workspace:GetAttribute("DebugCoatPads")
			if type(id) == "string" then
				WeatherService.coatAll(id)
			end
		end)
	end
	task.spawn(function()
		while true do
			task.wait(S.ConfigService.rng:NextNumber(Config.Weather.minInterval, Config.Weather.maxInterval))
			-- never stack weather on top of a Golden Ribosome rush; wait it out
			while Workspace:GetAttribute("GoldenRush") == true or (Workspace:GetAttribute("GoldenAt") or 0) > 0 do
				task.wait(5)
			end
			WeatherService.run(S.ConfigService.rollMutation())
		end
	end)
end

return WeatherService
