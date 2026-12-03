--!strict
-- SessionService: the ONLY PlayerAdded/PlayerRemoving orchestrator, so join/leave steps run in a
-- fixed order (snapshot data BEFORE destroying Peps, return stolen Peps BEFORE saving, etc.).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local Remotes = require(Shared.Util.Remotes)

local SessionService = {}
local S: any
local joinedAt: { [Player]: number } = {}

function SessionService.init(services)
	S = services
end

function SessionService.sessionSeconds(player: Player): number
	return os.clock() - (joinedAt[player] or os.clock())
end

local function onCharacter(player: Player, char: Model)
	local hum = char:WaitForChild("Humanoid", 10) :: Humanoid?
	S.PlotService.applyCollisionGroup(player)
	char.DescendantAdded:Connect(function(d)
		if d:IsA("BasePart") then
			S.PlotService.applyCollisionGroup(player)
		end
	end)
	if hum then
		hum.Died:Connect(function()
			S.TugService.cancelFor(player)
			S.CarryService.dropHome(player)
		end)
	end
	S.MonetizationService.applyCosmetics(player)
	S.CarryService.refreshSpeed(player)
end

local function onAdded(player: Player)
	joinedAt[player] = os.clock()
	local plot = S.PlotService.assign(player)
	if not plot then
		player:Kick("This server is full — please try another one!")
		return
	end
	player.CharacterAdded:Connect(function(char)
		onCharacter(player, char)
	end)
	player.CharacterRemoving:Connect(function()
		-- respawn/reset without dying: never leave a Pep welded to a destroyed head
		S.TugService.cancelFor(player)
		S.CarryService.dropHome(player)
	end)
	if player.Character then
		task.spawn(onCharacter, player, player.Character)
	end

	S.MonetizationService.setupPlayer(player)
	local data = S.DataService.load(player)
	if not data or not player.Parent then
		return
	end
	S.EconomyService.setupPlayer(player, data)
	S.PlotService.applyFloor(plot, 2, data.floor2)
	S.PlotService.applyFloor(plot, 3, data.floor3)
	S.PlotService.refreshPads(player)
	S.DefenseService.applyVisual(plot, data.turrets)
	S.PlotService.applyTheme(plot, data.evolves)
	S.MembraneService.applyVisual(plot, data.membraneLevel)
	S.TrapService.applyLabTrap(plot, data.trap)

	local lastSeen = data.lastSeen
	S.PepService.restore(player, data)
	S.DataService.markReady(player)
	S.BonusService.setupPlayer(player)
	S.QuestService.dailyVisit(player)
	S.WandService.giveTool(player)
	S.LeaderboardService.setupPlayer(player)
	S.EconomyService.grantOffline(player, data)

	-- Day-2 login: Peps run to the door "missing you"; one shows off a new accessory.
	if lastSeen > 0 and os.time() - lastSeen > Config.Economy.missingYouHours * 3600 then
		local mine = S.PepService.byOwner(player.UserId)
		if #mine > 0 then
			local pick = mine[S.ConfigService.rng:NextInteger(1, #mine)]
			if not pick.data.hat then
				pick.data.hat = Config.Hats[S.ConfigService.rng:NextInteger(1, #Config.Hats - 1)]
				-- rebuild that Pep so the hat appears
				local pad = pick.padIndex
				local d = pick.data
				S.PepService.destroy(pick)
				local rec = S.PepService.create(d, S.PlotService.padTop(plot, pad), "Pad", player.UserId)
				S.PepService.placeOnPad(rec, plot, pad, player.UserId)
				pick = rec
			end
			local ids = {}
			for _, rec in S.PepService.byOwner(player.UserId) do
				table.insert(ids, rec.data.id)
			end
			task.delay(3, function()
				Remotes.get("Fx"):FireClient(player, "MissingYou", { pepIds = ids, showOff = pick.data.id })
				S.EconomyService.notify(player, "Your Peps missed you! 💕 Someone has a new hat…", "good")
			end)
		end
	end

	if player:GetAttribute("SavingOff") then
		S.EconomyService.notify(player, "Saving is off in this test server.", "info")
	end
	S.EconomyService.sync(player)
end

local function onRemoving(player: Player)
	local reason = "left"
	if S.CarryService.carried(player) then
		reason = "left_while_carrying"
	elseif S.StealService.recentlyRobbed(player, 60) then
		reason = "left_after_robbed"
	elseif S.TugService.inTug(player) then
		reason = "left_in_tug"
	end
	S.MetricsService.log(player, "session_end_reason", math.floor(SessionService.sessionSeconds(player)), reason)

	S.TugService.cancelFor(player)
	S.CarryService.dropHome(player) -- own Pep -> pad, stolen Pep -> its owner
	S.DataService.save(player, true) -- snapshot happens synchronously inside
	S.PepService.destroyOwned(player)
	S.PlotService.release(player)
	S.DataService.forget(player)
	joinedAt[player] = nil
end

function SessionService.start()
	Players.PlayerAdded:Connect(onAdded)
	Players.PlayerRemoving:Connect(onRemoving)
	for _, p in Players:GetPlayers() do
		task.spawn(onAdded, p)
	end
end

return SessionService
