--!strict
-- PlotService: assigns each player a Lab + pads on join; releases it on leave.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local Format = require(Shared.Util.Format)
local PepMath = require(Shared.Util.PepMath)
local RateLimiter = require(Shared.Util.RateLimiter)
local Remotes = require(Shared.Util.Remotes)

local PlotService = {}
local S: any
local plots: { any } = {}
local byUser: { [number]: any } = {}

local LOCKED_COLOR = Color3.fromRGB(190, 185, 200)

function PlotService.init(services)
	S = services
	plots = S.WorldService.plots
end

function PlotService.all(): { any }
	return plots
end

function PlotService.get(player: Player): any
	return byUser[player.UserId]
end

function PlotService.getByUserId(userId: number): any
	return byUser[userId]
end

function PlotService.ownerOf(plot: any): Player?
	if not plot.ownerId then
		return nil
	end
	return Players:GetPlayerByUserId(plot.ownerId)
end

function PlotService.assign(player: Player): any
	if byUser[player.UserId] then
		return byUser[player.UserId]
	end
	for _, plot in plots do
		if plot.ownerId == nil then
			plot.ownerId = player.UserId
			plot.padPeps = {}
			plot.lockedUntil = 0
			plot.cooldownUntil = 0
			plot.evolving = false
			byUser[player.UserId] = plot
			plot.model:SetAttribute("OwnerId", player.UserId)
			plot.signLabel.Text = `{player.DisplayName}'s Lab`
			plot.trapPart:SetAttribute("OwnerId", player.UserId)
			player:SetAttribute("PlotIndex", plot.index)
			return plot
		end
	end
	return nil
end

function PlotService.release(player: Player)
	local plot = byUser[player.UserId]
	if not plot then
		return
	end
	byUser[player.UserId] = nil
	plot.ownerId = nil
	plot.padPeps = {}
	plot.model:SetAttribute("OwnerId", 0)
	plot.model:SetAttribute("LockedUntil", 0)
	plot.model:SetAttribute("MembraneLevel", 1)
	plot.signLabel.Text = "Empty Lab"
	plot.collectLabel.Text = "0"
	S.MembraneService.reset(plot) -- unlocks and hides the bubble (dome or ellipsoid)
	S.TrapService.clearLabTrap(plot)
	S.MembraneService.applyVisual(plot, 1)
	PlotService.applyTheme(plot, 0)
	for _, pad in plot.pads do
		pad.Color = Color3.new(1, 1, 1)
		pad.Transparency = 0
	end
	for n = 2, #Config.Floors do
		PlotService.applyFloor(plot, n, false)
	end
	S.DefenseService.applyVisual(plot, 0)
end

-- Ground-floor pads you can use (1..24, by upgrades + pass).
function PlotService.floor1Count(player: Player): number
	local data = S.DataService.get(player)
	if not data then
		return Config.Pads.base
	end
	return PepMath.padCount(data.padLevel, S.MonetizationService.owns(player, "ExtraPads"))
end

-- Has this player bought story n (1 = the ground floor, always theirs)?
function PlotService.hasFloor(player: Player, n: number): boolean
	if n == 1 then
		return true
	end
	local data = S.DataService.get(player)
	if not data then
		return false
	end
	return if n == 2 then data.floor2 == true elseif n == 3 then data.floor3 == true else false
end

-- Every pad index this player may use: ground floor 1..floor1Count, then 25..36 (Roof Deck) and
-- 37..48 (Sky Loft) for the stories they've bought. Lower floors fill first.
function PlotService.usable(player: Player): { number }
	local out = {}
	for k = 1, PlotService.floor1Count(player) do
		table.insert(out, k)
	end
	for n = 2, #Config.Floors do
		local f = Config.Floors[n]
		if PlotService.hasFloor(player, n) then
			for k = f.firstPad, f.firstPad + f.pads - 1 do
				table.insert(out, k)
			end
		end
	end
	return out
end

function PlotService.isUsable(player: Player, k: number): boolean
	return table.find(PlotService.usable(player), k) ~= nil
end

function PlotService.padCount(player: Player): number
	return #PlotService.usable(player)
end

function PlotService.freePadFor(player: Player): number?
	local plot = byUser[player.UserId]
	if not plot then
		return nil
	end
	for _, k in PlotService.usable(player) do
		if plot.padPeps[k] == nil then
			return k
		end
	end
	return nil
end

-- Shows / hides story n (2 = stairs, deck, rails, its pads and lift; 3 = the loft, its pads and lift).
function PlotService.applyFloor(plot: any, n: number, on: boolean)
	for _, p in plot.floorParts[n] or {} do
		p.Transparency = if on then (p:GetAttribute("BaseTransparency") or 0) else 1
		p.CanCollide = on and p:GetAttribute("Solid") ~= false
		p.CanQuery = on
		for _, g in p:GetDescendants() do
			if g:IsA("SurfaceGui") or g:IsA("BillboardGui") or g:IsA("Light") or g:IsA("ProximityPrompt") then
				g.Enabled = on
			end
		end
	end
	plot.model:SetAttribute("Floor" .. n, on)
end

-- Buying story n at a Lab Lift console (needs the story below it).
function PlotService.buyFloor(player: Player, n: number)
	local data = S.DataService.get(player)
	local plot = byUser[player.UserId]
	local f = Config.Floors[n]
	if not data or not plot or not f or not f.price or PlotService.hasFloor(player, n) then
		return
	end
	if not PlotService.hasFloor(player, n - 1) then
		S.EconomyService.notify(player, `Build the {Config.Floors[n - 1].name} first!`, "error")
		return
	end
	if not S.EconomyService.spend(player, f.price) then
		S.EconomyService.notify(player, `Need 💰{Format.abbrev(f.price)} for the {f.name}`, "error")
		return
	end
	if n == 2 then
		data.floor2 = true
	else
		data.floor3 = true
	end
	PlotService.applyFloor(plot, n, true)
	PlotService.refreshPads(player)
	S.EconomyService.notify(player, `{f.icon} Your Lab grew a {string.upper(f.name)}! +{f.pads} pads. Ride the Lab Lift up!`, "good")
	S.FoldexService.callout(`{f.icon} {player.DisplayName}'s Lab grew a {f.name}!`, Color3.fromRGB(255, 200, 120))
	Remotes.get("Fx"):FireAllClients("FloorBuilt", { plotIndex = plot.index, floor = n })
	S.EconomyService.sync(player)
	S.DataService.save(player, false)
end

-- Riding the Lab Lift: anyone can ride between the stories this Lab has built (thieves too:
-- the loft is no vault). You arrive on that floor's lift pad.
function PlotService.ride(player: Player, plot: any, n: number)
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local lift = plot.lifts[n]
	if not hrp or not lift or (n > 1 and not plot.model:GetAttribute("Floor" .. n)) then
		return
	end
	Remotes.get("Fx"):FireAllClients("LiftRide", { userId = player.UserId, from = hrp.Position, to = lift.Position, floor = n })
	task.delay(0.35, function()
		if player.Character == char and char.Parent then
			char:PivotTo(CFrame.new(lift.Position + Vector3.new(0, 3.2, 0)) * (plot.cframe - plot.cframe.Position) * CFrame.Angles(0, math.pi, 0))
		end
	end)
end

-- The Lab Lift a player is standing at (plot, floor), if any.
function PlotService.liftNear(player: Player): (any, number?)
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hrp then
		return nil, nil
	end
	for _, plot in plots do
		for n, console in plot.liftConsoles do
			if (hrp.Position - console.Position).Magnitude <= Config.Lift.range + 4 and (n == 1 or plot.model:GetAttribute("Floor" .. n)) then
				return plot, n
			end
		end
	end
	return nil, nil
end

function PlotService.refreshPads(player: Player)
	local plot = byUser[player.UserId]
	if not plot then
		return
	end
	local usable = {}
	for _, k in PlotService.usable(player) do
		usable[k] = true
	end
	for k, pad in plot.pads do
		if pad:GetAttribute("Floor2") or pad:GetAttribute("Floor3") then
			-- upstairs pads are either fully usable (floor built) or hidden with the floor
			if usable[k] then
				pad.Color = Color3.new(1, 1, 1)
				pad.Transparency = 0
			end
		elseif usable[k] then
			pad.Color = Color3.new(1, 1, 1)
			pad.Transparency = 0
		else
			pad.Color = LOCKED_COLOR
			pad.Transparency = 0.6
		end
	end
	plot.model:SetAttribute("PadCount", #PlotService.usable(player))
end

function PlotService.freePad(plot: any, count: number): number?
	for k = 1, count do
		if plot.padPeps[k] == nil then
			return k
		end
	end
	return nil
end

function PlotService.freePadCount(player: Player): number
	local plot = byUser[player.UserId]
	if not plot then
		return 0
	end
	local n = 0
	for _, k in PlotService.usable(player) do
		if plot.padPeps[k] == nil then
			n += 1
		end
	end
	return n
end

function PlotService.occupy(plot: any, pad: number, pepId: string)
	plot.padPeps[pad] = pepId
end

function PlotService.vacate(plot: any, pad: number?, pepId: string?)
	if pad and (pepId == nil or plot.padPeps[pad] == pepId) then
		plot.padPeps[pad] = nil
	end
end

-- Is a world position inside the Lab's walls (with optional margin, e.g. to include the doorway)?
function PlotService.isInside(plot: any, pos: Vector3, margin: number?): boolean
	local m = margin or 0
	local lp = plot.cframe:PointToObjectSpace(pos)
	return math.abs(lp.X) <= 26 + m and math.abs(lp.Z) <= 30 + m and lp.Y > -6 and lp.Y < 40
end

function PlotService.plotAt(pos: Vector3, margin: number?): any
	for _, plot in plots do
		if PlotService.isInside(plot, pos, margin) then
			return plot
		end
	end
	return nil
end

function PlotService.doorOutside(plot: any): CFrame
	return plot.cframe * CFrame.new(0, 3, -42)
end

function PlotService.padTop(plot: any, pad: number): CFrame
	local p = plot.pads[pad]
	-- pads are rotated cylinders; rebuild an upright frame facing the door
	local pos = p.Position + Vector3.new(0, p.Size.X / 2, 0)
	return CFrame.new(pos) * (plot.cframe - plot.cframe.Position)
end

function PlotService.applyTheme(plot: any, evolves: number)
	local plain = evolves <= 0
	local theme = Config.Themes[((math.max(evolves, 1) - 1) % #Config.Themes) + 1]
	for _, p in plot.themeParts.floor do
		p.Color = if plain then Color3.fromRGB(245, 240, 250) else theme.floor
	end
	for _, p in plot.themeParts.wall do
		p.Color = if plain then Color3.fromRGB(220, 215, 235) else theme.wall
	end
	for _, p in plot.themeParts.accent do
		p.Color = if plain then Color3.fromRGB(200, 190, 220) else theme.accent
	end
	plot.model:SetAttribute("Theme", if plain then "Starter" else theme.name)
end

-- Owners pass through their own membrane: their character joins the matching collision group.
function PlotService.applyCollisionGroup(player: Player)
	local char = player.Character
	if not char then
		return
	end
	local plot = byUser[player.UserId]
	local group = if plot then "LabOwner" .. plot.index else "Default"
	for _, d in char:GetDescendants() do
		if d:IsA("BasePart") then
			d.CollisionGroup = group
		end
	end
end

function PlotService.upgradePads(player: Player)
	local data = S.DataService.get(player)
	if not data then
		return
	end
	local cost = PepMath.padUpgradeCost(data.padLevel)
	if not cost then
		S.EconomyService.notify(player, "Your Lab has all the pads it can get! 🎉")
		return
	end
	if PlotService.floor1Count(player) >= Config.Pads.max then
		S.EconomyService.notify(player, "Your Lab is full size!")
		return
	end
	if not S.EconomyService.spend(player, cost) then
		S.EconomyService.notify(player, `Need 💰{cost}`, "error")
		return
	end
	data.padLevel += 1
	PlotService.refreshPads(player)
	S.EconomyService.notify(player, `+{Config.Pads.perUpgrade} pads! 🧪`, "good")
	S.EconomyService.sync(player)
end

-- The Lab Lift: a console prompt opens the lift menu on that player's screen; the menu sends
-- "ride" / "buy" back through the LabLift remote, checked against the console they stand at.
function PlotService.start()
	local fx = Remotes.get("Fx")
	local limiter = RateLimiter.new(2, 2)
	for _, plot in plots do
		for n, console in plot.liftConsoles do
			local prompt = console:FindFirstChild("LiftPrompt") :: ProximityPrompt?
			if prompt then
				prompt.Triggered:Connect(function(player: Player)
					if not limiter:check(player) then
						return
					end
					fx:FireClient(player, "LiftMenu", { plotIndex = plot.index, floor = n })
				end)
			end
		end
	end
	local actLimiter = RateLimiter.new(1, 2)
	Remotes.get("LabLift").OnServerEvent:Connect(function(player: Player, action: any, floor: any)
		if type(action) ~= "string" or type(floor) ~= "number" or floor ~= floor or not actLimiter:check(player) then
			return
		end
		floor = math.floor(floor)
		if floor < 1 or floor > #Config.Floors or not S.DataService.isReady(player) then
			return
		end
		local plot, at = PlotService.liftNear(player)
		if not plot then
			return
		end
		if action == "ride" and floor ~= at then
			PlotService.ride(player, plot, floor)
		elseif action == "buy" and plot.ownerId == player.UserId then
			PlotService.buyFloor(player, floor)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		limiter:clear(player)
		actLimiter:clear(player)
	end)
end

return PlotService
