--!strict
-- MembraneService: Lock closes your Lab's bubble for N s, then a 30 s cooldown.
-- Blocking is PHYSICAL: the membrane part collides with everyone except the owner (collision
-- groups). Backup: any non-owner found inside a locked Lab is pushed out to the bridge.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local PepBuilder = require(Shared.Util.PepBuilder)
local PepMath = require(Shared.Util.PepMath)
local RateLimiter = require(Shared.Util.RateLimiter)
local Remotes = require(Shared.Util.Remotes)

local MembraneService = {}
local S: any
local fx: RemoteEvent
local lockLimiter = RateLimiter.new(1, 2)

function MembraneService.init(services)
	S = services
	fx = Remotes.get("Fx")
end

local function now(): number
	return Workspace:GetServerTimeNow()
end

function MembraneService.isLocked(plot: any): boolean
	return plot.lockedUntil > now()
end

-- The bubble you can see: the Art.Shield dome when the Lab has one, otherwise the old ellipsoid
-- drawn on the collider itself. (The collider's CanCollide is what actually blocks people.)
local function showBubble(plot: any, on: boolean)
	local shield = plot.shield
	if shield then
		for _, p in shield:GetChildren() do
			if p:IsA("BasePart") then
				p.Transparency = if on then (p:GetAttribute("Shown") or 0.4) else 1
			end
		end
		plot.membrane.Transparency = 1
	else
		plot.membrane.Transparency = if on then 0.62 else 1
	end
end

local function setDecoVisible(plot: any, level: number, visible: boolean)
	for _, sp in plot.membraneDeco.spikes do
		sp.Transparency = if visible and level >= 2 then 0 else 1
	end
	for _, e in plot.membraneDeco.eyes do
		e.Transparency = if visible and level >= 3 then 0 else 1
	end
end

-- Upgrades are visible, not just numbers: spikes -> googly eyes -> guard Pep that yells NOPE -> rainbow.
function MembraneService.applyVisual(plot: any, level: number)
	plot.model:SetAttribute("MembraneLevel", level)
	plot.model:SetAttribute("Rainbow", level >= 5)
	setDecoVisible(plot, level, MembraneService.isLocked(plot))
	if level >= 4 and not plot.membraneDeco.guard then
		local guard = PepBuilder.build({ id = "Guard" .. plot.index, rarity = 3, chain = 3, colors = { 5, 6, 7 }, shape = "chain", hat = "tophat" })
		guard.Name = "GuardPep"
		guard:PivotTo(plot.cframe * CFrame.new(-9, 0.4, -27))
		guard:SetAttribute("Guard", true)
		guard:SetAttribute("State", "Guard")
		guard.Parent = plot.model
		plot.membraneDeco.guard = guard
	elseif level < 4 and plot.membraneDeco.guard then
		plot.membraneDeco.guard:Destroy()
		plot.membraneDeco.guard = nil
	end
end

local function pushOutIntruders(plot: any)
	for _, p in Players:GetPlayers() do
		if p.UserId ~= plot.ownerId then
			local hrp = S.CarryService.rootPart(p)
			if hrp and S.PlotService.isInside(plot, hrp.Position, 3) then
				local char = p.Character
				if char then
					char:PivotTo(S.PlotService.doorOutside(plot) * CFrame.Angles(0, math.pi, 0))
				end
				fx:FireClient(p, "Bounced", { plotIndex = plot.index })
			end
		end
	end
end

-- Golden Bubble pass: purely cosmetic color/material swap of the lock bubble.
function MembraneService.applySkin(plot: any, player: Player)
	local gold = S.MonetizationService.owns(player, "GoldBubble")
	plot.membrane.Color = if gold then Config.GoldColor else Color3.fromRGB(255, 140, 210)
	plot.membrane.Material = if gold then Enum.Material.Glass else Enum.Material.SmoothPlastic
	plot.membrane.Reflectance = if gold then 0.3 else 0
	if plot.shield then
		for _, p in plot.shield:GetChildren() do
			if p:IsA("BasePart") then
				-- the rib cage is a shade deeper than the film so it reads through it
				p.Color = if gold then Config.GoldColor elseif p.Name == "ShieldFrame" then Color3.fromRGB(255, 95, 185) else Color3.fromRGB(255, 150, 215)
			end
		end
	end
end

function MembraneService.lock(player: Player)
	local plot = S.PlotService.get(player)
	local data = S.DataService.get(player)
	if not plot or not data or plot.evolving then
		return
	end
	local t = now()
	if plot.lockedUntil > t then
		return
	end
	if plot.cooldownUntil > t then
		S.EconomyService.notify(player, `Bubble recharging… {math.ceil(plot.cooldownUntil - t)}s`, "error")
		return
	end
	plot.lockedUntil = t + PepMath.lockSeconds(data.membraneLevel)
	plot.cooldownUntil = plot.lockedUntil + Config.Membrane.cooldown
	plot.membrane.CanCollide = true
	showBubble(plot, true)
	MembraneService.applySkin(plot, player)
	plot.model:SetAttribute("LockedUntil", plot.lockedUntil)
	plot.model:SetAttribute("CooldownUntil", plot.cooldownUntil)
	setDecoVisible(plot, data.membraneLevel, true)
	pushOutIntruders(plot)
	fx:FireAllClients("MembraneLock", { plotIndex = plot.index, on = true })
end

local function unlock(plot: any)
	plot.membrane.CanCollide = false
	showBubble(plot, false)
	setDecoVisible(plot, plot.model:GetAttribute("MembraneLevel") or 1, false)
	fx:FireAllClients("MembraneLock", { plotIndex = plot.index, on = false })
end

function MembraneService.upgrade(player: Player)
	local data = S.DataService.get(player)
	local plot = S.PlotService.get(player)
	if not data or not plot then
		return
	end
	local nextLevel = Config.Membrane.levels[data.membraneLevel + 1]
	if not nextLevel then
		S.EconomyService.notify(player, "Your bubble is maxed out! 🌈")
		return
	end
	if not S.EconomyService.spend(player, nextLevel.cost) then
		S.EconomyService.notify(player, `Need 💰{nextLevel.cost}`, "error")
		return
	end
	data.membraneLevel += 1
	MembraneService.applyVisual(plot, data.membraneLevel)
	S.EconomyService.notify(player, `Bubble upgraded: {nextLevel.name}! 🔵`, "good")
	fx:FireAllClients("MembraneUpgrade", { plotIndex = plot.index, level = data.membraneLevel })
	S.EconomyService.sync(player)
end

function MembraneService.reset(plot: any)
	plot.lockedUntil = 0
	plot.cooldownUntil = 0
	plot.model:SetAttribute("LockedUntil", 0)
	plot.model:SetAttribute("CooldownUntil", 0)
	plot.membrane.CanCollide = false
	showBubble(plot, false)
end

function MembraneService.start()
	Remotes.get("RequestLock").OnServerEvent:Connect(function(player: Player)
		if lockLimiter:check(player) and S.DataService.isReady(player) then
			MembraneService.lock(player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		lockLimiter:clear(player)
	end)

	local wasLocked: { [any]: boolean } = {}
	task.spawn(function()
		while true do
			task.wait(0.2)
			for _, plot in S.PlotService.all() do
				local locked = plot.ownerId ~= nil and MembraneService.isLocked(plot)
				if locked then
					pushOutIntruders(plot)
				elseif wasLocked[plot] then
					unlock(plot)
				end
				wasLocked[plot] = locked
			end
		end
	end)
end

return MembraneService
