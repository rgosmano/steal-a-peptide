--!strict
-- EvolveService (rebirth): reset coins & Peps, keep Foldex + upgrades, permanent multiplier and a
-- new Lab theme. It's not a menu: the whole Lab lifts off like a rocket in front of the server
-- and lands as the new theme.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local PepMath = require(Shared.Util.PepMath)
local Remotes = require(Shared.Util.Remotes)

local EvolveService = {}
local S: any
local fx: RemoteEvent

function EvolveService.init(services)
	S = services
	fx = Remotes.get("Fx")
end

local function easeInQuad(t: number): number
	return t * t
end
local function easeOutBack(t: number): number
	local c1, c3 = 1.70158, 2.70158
	return 1 + c3 * (t - 1) ^ 3 + c1 * (t - 1) ^ 2
end

local function fly(model: Model, from: CFrame, to: CFrame, duration: number, ease: (number) -> number)
	local t0 = os.clock()
	while true do
		local a = math.clamp((os.clock() - t0) / duration, 0, 1)
		model:PivotTo(from:Lerp(to, ease(a)))
		if a >= 1 then
			break
		end
		RunService.Heartbeat:Wait()
	end
end

function EvolveService.evolve(player: Player)
	local data = S.DataService.get(player)
	local plot = S.PlotService.get(player)
	if not data or not plot or plot.evolving then
		return
	end
	if S.CarryService.carried(player) or S.TugService.inTug(player) then
		S.EconomyService.notify(player, "Put your Pep down first!", "error")
		return
	end
	for _, rec in S.PepService.byOwner(player.UserId) do
		if rec.state ~= "Pad" then
			S.EconomyService.notify(player, "Wait until all your Peps are home!", "error")
			return
		end
	end
	local cost = PepMath.evolveCost(data.evolves)
	if not S.EconomyService.spend(player, cost) then
		S.EconomyService.notify(player, `Evolving needs 💰{cost}`, "error")
		return
	end

	plot.evolving = true
	data.evolves += 1
	S.MetricsService.log(player, "evolve", data.evolves)

	-- Everyone out of the Lab (to the bridge) so they can watch.
	for _, p in Players:GetPlayers() do
		local hrp = S.CarryService.rootPart(p)
		if hrp and S.PlotService.isInside(plot, hrp.Position, 3) and p.Character then
			p.Character:PivotTo(S.PlotService.doorOutside(plot) * CFrame.new(0, 0, -6) * CFrame.Angles(0, math.pi, 0))
		end
	end

	-- Reset: Peps go back to the bead pool, coins reset. Foldex & upgrades stay.
	for _, rec in S.PepService.byOwner(player.UserId) do
		S.PepService.destroy(rec)
	end
	data.peps = {}
	data.coins = 0
	S.EconomyService.addCoins(player, Config.StartCoins)
	data.uncollected = 0
	S.MembraneService.reset(plot)

	fx:FireAllClients("Evolve", { plotIndex = plot.index, phase = "launch", name = player.DisplayName })
	S.FoldexService.callout(`🚀 {player.DisplayName}'s Lab is EVOLVING!`, Color3.fromRGB(255, 150, 60))
	local base = plot.cframe
	local sky = base * CFrame.new(0, 320, 0) * CFrame.Angles(0, math.rad(180), 0)
	fly(plot.model, base, sky, 3, easeInQuad)
	S.PlotService.applyTheme(plot, data.evolves)
	task.wait(1.2)
	fx:FireAllClients("Evolve", { plotIndex = plot.index, phase = "land", name = player.DisplayName })
	fly(plot.model, sky * CFrame.Angles(0, math.rad(180), 0), base, 2, easeOutBack)
	plot.model:PivotTo(base)
	plot.evolving = false

	local theme = Config.Themes[((data.evolves - 1) % #Config.Themes) + 1]
	S.EconomyService.notify(player, `✨ Welcome to your {theme.name} Lab! Coins now ×{PepMath.multiplier(data.evolves)} forever.`, "good")
	S.EconomyService.sync(player)
end

return EvolveService
