--!strict
-- Server bootstrap: create remotes, require every service, init in order, then start.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Shared = ReplicatedStorage:WaitForChild("Shared")
require(Shared.Util.Remotes).setup()

Players.CharacterAutoLoads = true

local ORDER = {
	"ConfigService",
	"WorldService",
	"MetricsService",
	"DataService",
	"PlotService",
	"PepService",
	"EconomyService",
	"CarryService",
	"StealService",
	"TugService",
	"MembraneService",
	"TrapService",
	"WeatherService",
	"RibosomeService",
	"FoldService",
	"FoldexService",
	"EvolveService",
	"MonetizationService",
	"QuestService",
	"IndexService",
	"WandService",
	"LeaderboardService",
	"SocialService",
	"TowerService",
	"DefenseService",
	"BanditService",
	"WardrobeService",
	"AdminService",
	"DecorService",
	"MerchantService",
	"ThriftService",
	"ArenaService",
	"BattleService",
	"GachaService",
	"BonusService",
	"FishingService",
	"MarketService",
	"SessionService", -- last: starts handling players once everything else is ready
}

local Services: { [string]: any } = {}
local folder = script:WaitForChild("Services")
for _, name in ORDER do
	Services[name] = require(folder:WaitForChild(name) :: ModuleScript)
end
for _, name in ORDER do
	local s = Services[name]
	if s.init then
		s.init(Services)
	end
end
for _, name in ORDER do
	local s = Services[name]
	if s.start then
		s.start()
	end
end
print("[Steal a Peptide] server ready")
