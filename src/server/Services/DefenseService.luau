--!strict
-- DefenseService: things you buy (coins) to protect your Lab between Locks.
--  * Alarm — the moment anyone else walks into your Lab you hear a siren and get
--    "🚨 Sam is in your Lab!", wherever you are on the map.
--  * Bubble Turrets (up to 2) — candy cannons on your Lab's front corners. Every few seconds each
--    one bubbles an intruder inside your Lab (short freeze, then immunity), so a raid takes skill
--    and timing. They slow raids down; they never make a Lab impossible to rob (stealing is the
--    game), and they only ever target people inside YOUR Lab.
-- The Lock bubble (MembraneService) is still the "nobody gets in" button.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local Remotes = require(Shared.Util.Remotes)

local DefenseService = {}
local S: any
local fx: RemoteEvent
local immuneUntil: { [Player]: number } = {}
local lastAlarm: { [string]: number } = {} -- "<plot>:<userId>" -> time
local turretReady: { [number]: { number } } = {} -- plot index -> per-turret ready time
local inside: { [string]: boolean } = {} -- "<plot>:<userId>" currently inside

local D = Config.Defense
local TURRET_SPOTS = { Vector3.new(-22.5, 15, -27.5), Vector3.new(22.5, 15, -27.5) }

function DefenseService.init(services)
	S = services
	fx = Remotes.get("Fx")
end

local function part(parent: Instance, name: string, shape: Enum.PartType, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- Clone a Defense-kit mesh (ServerStorage.Art.Defense, asset 122456272811831). With only a name it just
-- reports whether the template exists.
local function art(name: string, parent: Instance?, newName: string?, cf: CFrame?, color: Color3?, material: Enum.Material?): MeshPart?
	local a = ServerStorage:FindFirstChild("Art")
	local kit = a and a:FindFirstChild("Defense")
	local t = kit and kit:FindFirstChild(name)
	if not (t and t:IsA("MeshPart")) then
		return nil
	end
	if not parent then
		return t
	end
	local p = t:Clone()
	p.Name = newName or name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CFrame = cf or CFrame.new()
	p.Color = color or p.Color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Parent = parent
	return p
end

local function turretHead(plot: any, i: number): BasePart?
	local folder = plot.model:FindFirstChild("Turrets")
	local t = folder and folder:FindFirstChild("Turret" .. i)
	return t and t:FindFirstChild("Head") :: BasePart?
end

-- Builds / removes the turret models to match `count`.
function DefenseService.applyVisual(plot: any, count: number)
	local folder = plot.model:FindFirstChild("Turrets")
	if folder then
		folder:Destroy()
	end
	turretReady[plot.index] = {}
	if count <= 0 then
		return
	end
	folder = Instance.new("Folder")
	folder.Name = "Turrets"
	for i = 1, math.min(count, #TURRET_SPOTS) do
		local m = Instance.new("Model")
		m.Name = "Turret" .. i
		local base = plot.cframe * CFrame.new(TURRET_SPOTS[i])
		local barrel: BasePart
		if art("TurretHead") then
			-- Phase 4 art (ServerStorage.Art.Defense): candy pedestal, gumball head with a visor, and
			-- a bubble-wand barrel. AnimController sweeps head + barrel side to side like a lookout.
			art("TurretBase", m, "Base", base, Color3.fromRGB(110, 90, 150))
			art("TurretHead", m, "Head", base * CFrame.new(0, 2.1, 0), Color3.fromRGB(255, 130, 200))
			barrel = art("TurretBarrel", m, "Barrel", base * CFrame.new(0, 1.9, 2.25), Color3.fromRGB(150, 230, 255), Enum.Material.Neon) :: BasePart
		else
			part(m, "Base", Enum.PartType.Cylinder, Vector3.new(1.2, 3.4, 3.4), base * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(110, 90, 150))
			part(m, "Head", Enum.PartType.Ball, Vector3.one * 3, base * CFrame.new(0, 1.9, 0), Color3.fromRGB(255, 130, 200))
			-- barrel points into the Lab (+Z is inward from the front wall)
			barrel = part(
				m,
				"Barrel",
				Enum.PartType.Cylinder,
				Vector3.new(2.2, 1.1, 1.1),
				base * CFrame.new(0, 1.9, 1.6) * CFrame.Angles(0, math.rad(90), 0),
				Color3.fromRGB(150, 230, 255),
				Enum.Material.Neon
			)
		end
		barrel:SetAttribute("Kind", "turretBarrel")
		m.Parent = folder
		turretReady[plot.index][i] = 0
	end
	folder.Parent = plot.model
end

function DefenseService.buy(player: Player, what: string)
	local data = S.DataService.get(player)
	local plot = S.PlotService.get(player)
	if not data or not plot then
		return
	end
	if what == "alarm" then
		if data.alarm then
			S.EconomyService.notify(player, "Your Lab already has an alarm! 🚨")
			return
		end
		if not S.EconomyService.spend(player, D.alarmCost) then
			S.EconomyService.notify(player, `Need 💰{D.alarmCost}`, "error")
			return
		end
		data.alarm = true
		S.EconomyService.notify(player, "🚨 Alarm installed! You'll know the moment someone walks in.", "good")
	elseif what == "turret" then
		local cost = D.turretCosts[data.turrets + 1]
		if not cost then
			S.EconomyService.notify(player, "Your Lab has all the turrets it can hold! 🔵")
			return
		end
		if not S.EconomyService.spend(player, cost) then
			S.EconomyService.notify(player, `Need 💰{cost}`, "error")
			return
		end
		data.turrets += 1
		DefenseService.applyVisual(plot, data.turrets)
		S.EconomyService.notify(player, `🔵 Bubble Turret #{data.turrets} is on guard!`, "good")
		fx:FireAllClients("TurretBuilt", { plotIndex = plot.index, turret = data.turrets })
	else
		return
	end
	S.EconomyService.sync(player)
end

local function tick()
	local now = os.clock()
	for _, plot in S.PlotService.all() do
		local owner = plot.ownerId and Players:GetPlayerByUserId(plot.ownerId)
		local data = owner and S.DataService.get(owner)
		if not owner or not data or plot.evolving then
			continue
		end
		-- who's inside right now?
		local intruders = {}
		for _, p in Players:GetPlayers() do
			local key = `{plot.index}:{p.UserId}`
			local hrp = if p ~= owner then S.CarryService.rootPart(p) else nil
			local isIn = hrp ~= nil and S.PlotService.isInside(plot, hrp.Position)
			if isIn then
				table.insert(intruders, p)
				-- alarm on entry (once per cooldown per intruder)
				if not inside[key] and data.alarm and now - (lastAlarm[key] or -math.huge) > D.alarmCooldown then
					lastAlarm[key] = now
					S.EconomyService.notify(owner, `🚨 {p.DisplayName} is in your Lab!`, "alert")
					fx:FireClient(owner, "Alarm", { name = p.DisplayName, plotIndex = plot.index })
				end
			end
			inside[key] = if isIn then true else nil
		end
		-- turrets also guard against the Bead Bandit (it doesn't need to be carrying yet)
		local ready = turretReady[plot.index]
		local bandit = S.BanditService.current()
		if ready and bandit and bandit.plot == plot and S.PlotService.isInside(plot, bandit.pos) then
			for i, t in ready do
				local head = turretHead(plot, i)
				if now >= t and head and (head.Position - bandit.pos).Magnitude <= D.turretRange and S.BanditService.freeze(D.freeze + 0.5) then
					ready[i] = now + D.turretCooldown
					fx:FireAllClients("WandShot", {
						from = head.Position,
						to = bandit.pos + Vector3.new(0, 2, 0),
						shooterId = 0,
						hitId = 0,
						freeze = D.freeze,
						plotIndex = plot.index,
						turret = i,
					})
					break
				end
			end
		end
		-- turrets fire at the intruder nearest to each turret
		if ready and #intruders > 0 then
			for i, t in ready do
				if now < t then
					continue
				end
				local head = turretHead(plot, i)
				if not head then
					continue
				end
				local best, bestD = nil, D.turretRange
				for _, p in intruders do
					local hrp = S.CarryService.rootPart(p)
					if hrp and (immuneUntil[p] or 0) <= now then
						local d = (hrp.Position - head.Position).Magnitude
						if d < bestD then
							best, bestD = p, d
						end
					end
				end
				if best then
					local hrp = S.CarryService.rootPart(best) :: BasePart
					ready[i] = now + D.turretCooldown
					immuneUntil[best] = now + D.freeze + D.immunity
					S.CarryService.setSlow(best, 0, D.freeze)
					S.EconomyService.notify(best, "🔵 Bubble Turret! This Lab is guarded…", "soft")
					fx:FireAllClients("WandShot", {
						from = head.Position,
						to = hrp.Position,
						shooterId = 0,
						hitId = best.UserId,
						freeze = D.freeze,
						plotIndex = plot.index,
						turret = i,
					})
				end
			end
		end
	end
end

function DefenseService.start()
	Players.PlayerRemoving:Connect(function(player)
		immuneUntil[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(0.25)
			local ok, err = pcall(tick)
			if not ok then
				warn("[DefenseService]", err)
			end
		end
	end)
end

return DefenseService
