--!strict
-- TrapService: physical-comedy toys. Bounce/slide physics run on each player's own client
-- (they own their character's physics); the server handles slows (sticky gel, goo), the confetti
-- cannons' timing, Lab door traps, and tells the trap owner when their trap caught someone.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local Remotes = require(Shared.Util.Remotes)

local TrapService = {}
local S: any
local fx: RemoteEvent
local hitCooldown: { [string]: number } = {}

local TRAP_LOOK = {
	bounce = { color = Color3.fromRGB(190, 90, 255), transparency = 0 },
	slime = { color = Color3.fromRGB(120, 240, 140), transparency = 0.2 },
	sticky = { color = Color3.fromRGB(255, 220, 80), transparency = 0.15 },
}

function TrapService.init(services)
	S = services
	fx = Remotes.get("Fx")
end

local function playerFromHit(hit: BasePart): Player?
	local model = hit:FindFirstAncestorOfClass("Model")
	return if model then Players:GetPlayerFromCharacter(model) else nil
end

local function onTrapTouched(part: BasePart, hit: BasePart)
	local player = playerFromHit(hit)
	if not player then
		return
	end
	local kind = part:GetAttribute("Kind")
	local ownerId = part:GetAttribute("OwnerId") or 0
	if ownerId ~= 0 and ownerId == player.UserId then
		return -- your own trap never gets you
	end
	if kind == "sticky" then
		S.CarryService.setSlow(player, 0.45, 2)
	elseif kind == "goo" then
		S.CarryService.setSlow(player, 0.55, 0.6)
	elseif kind == "bounce" and ownerId == 0 then
		local key = "b:" .. player.UserId
		local t = os.clock()
		if (hitCooldown[key] or 0) <= t then
			hitCooldown[key] = t + 1.2
			S.QuestService.bump(player, "bounces", 1, true)
		end
	end
	if ownerId ~= 0 then
		local key = player.UserId .. ":" .. ownerId
		local t = os.clock()
		if (hitCooldown[key] or 0) > t then
			return
		end
		hitCooldown[key] = t + 4
		local owner = Players:GetPlayerByUserId(ownerId)
		local trap = Config.Traps[kind]
		if owner and trap then
			S.EconomyService.notify(owner, `🎉 Your {trap.name} got {player.DisplayName}!`, "good")
			fx:FireClient(owner, "TrapCaught", { kind = kind, victimName = player.DisplayName, pos = part.Position })
		end
	end
end

local function watch(part: Instance)
	if not part:IsA("BasePart") then
		return
	end
	part.Touched:Connect(function(hit)
		onTrapTouched(part, hit)
	end)
end

function TrapService.applyLabTrap(plot: any, kind: string?)
	local part = plot.trapPart
	if not kind or not Config.Traps[kind] then
		TrapService.clearLabTrap(plot)
		return
	end
	local look = TRAP_LOOK[kind]
	part.Color = look.color
	part.Transparency = look.transparency
	part.Material = if kind == "bounce" then Enum.Material.Neon else Enum.Material.Glass
	part.CanTouch = true
	part:SetAttribute("Kind", kind)
	part:SetAttribute("OwnerId", plot.ownerId or 0)
	if not CollectionService:HasTag(part, "Trap") then
		CollectionService:AddTag(part, "Trap")
	end
end

function TrapService.clearLabTrap(plot: any)
	local part = plot.trapPart
	part.Transparency = 1
	part.CanTouch = false
	part:SetAttribute("Kind", nil)
	CollectionService:RemoveTag(part, "Trap")
end

function TrapService.buyLabTrap(player: Player, kind: string)
	local trap = Config.Traps[kind]
	local data = S.DataService.get(player)
	local plot = S.PlotService.get(player)
	if not trap or not data or not plot then
		return
	end
	if data.trap == kind then
		S.EconomyService.notify(player, "You already have that trap at your door!")
		return
	end
	if not S.EconomyService.spend(player, trap.cost) then
		S.EconomyService.notify(player, `Need 💰{trap.cost}`, "error")
		return
	end
	data.trap = kind
	TrapService.applyLabTrap(plot, kind)
	S.EconomyService.notify(player, `{trap.icon} {trap.name} placed at your door!`, "good")
	S.EconomyService.sync(player)
end

function TrapService.start()
	for _, part in CollectionService:GetTagged("Trap") do
		watch(part)
	end
	-- Lab trap slots are tagged later, so watch them up front too.
	for _, plot in S.PlotService.all() do
		watch(plot.trapPart)
	end

	-- Confetti cannons fire every ~6 s; each client knocks back its own character if it's in front.
	task.spawn(function()
		while true do
			task.wait(6)
			for _, c in S.WorldService.cannons do
				fx:FireAllClients("Cannon", { pos = c.pos, dir = c.dir })
			end
		end
	end)
end

return TrapService
