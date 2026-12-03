--!strict
-- RibosomeService: the machine spits Peps onto the belt; they ride it into the Bead Pool.
-- Burp lever (spawn one now) and server-wide Golden Ribosome events (15 s siren, then a rush).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local Remotes = require(Shared.Util.Remotes)

local RibosomeService = {}
local S: any
local fx: RemoteEvent
local beltPeps: { any } = {}
local rushUntil = 0
local lastBurp = -math.huge

function RibosomeService.init(services)
	S = services
	fx = Remotes.get("Fx")
end

local function beltCFrame(t: number): CFrame
	local a = S.WorldService.belt.start
	local b = S.WorldService.belt.finish
	local dir = (b - a).Unit
	-- face -Z toward the spawn side of the plaza so new players see faces first
	return CFrame.new(a + dir * t)
end

local function chomp()
	local lip = S.WorldService.ribosome.upperLip
	if not lip then
		return
	end
	local base = lip.CFrame
	local up = TweenService:Create(lip, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CFrame = base * CFrame.new(0, 1.8, 0) })
	up:Play()
	up.Completed:Wait()
	TweenService:Create(lip, TweenInfo.new(0.35, Enum.EasingStyle.Bounce, Enum.EasingDirection.Out), { CFrame = base }):Play()
end

local luckMult, luckUntil = 1, 0
local goldenRunning = false

-- Admin "lucky belt": multiplies the belt's luck for a while.
function RibosomeService.setEventLuck(mult: number, seconds: number)
	luckMult, luckUntil = mult, os.clock() + seconds
	Workspace:SetAttribute("EventLuckUntil", Workspace:GetServerTimeNow() + seconds)
end

local function eventLuck(): number
	return if os.clock() < luckUntil then luckMult else 1
end

-- force = ignore the belt cap (golden spawns, admin Pep Rain)
function RibosomeService.spawnPep(luck: number, golden: boolean?, force: boolean?)
	if #beltPeps >= Config.Belt.maxOnBelt and not golden and not force then
		return
	end
	local rarity
	local rng = S.ConfigService.rng
	if golden then
		local roll = rng:NextNumber()
		rarity = if roll < Config.Golden.cosmicChance then 7 elseif roll < Config.Golden.mythicChance then 6 else 5
	else
		rarity = S.ConfigService.rollRarity(luck)
	end
	-- mutations: weather coats a big share of spawns; otherwise a small natural chance
	local mut: string? = nil
	local weather = S.WeatherService.current()
	if weather and rng:NextNumber() < Config.Weather.beltChance then
		mut = weather
	elseif rng:NextNumber() < Config.MutationChance then
		mut = S.ConfigService.rollMutation()
	end
	local data = S.ConfigService.makePep(rarity, golden, mut)
	local rec = S.PepService.create(data, beltCFrame(0), "Belt", 0)
	rec.beltT = 0
	if golden then
		rec.price = 0
		rec.model:SetAttribute("Price", 0)
	end
	table.insert(beltPeps, rec)
	task.spawn(chomp)
	fx:FireAllClients("Spit", { pepId = data.id, rarity = rarity, golden = golden == true, mut = data.mut })
	-- the top tiers are a server-wide moment: everyone gets told, everyone runs
	if rarity >= 7 and not golden then
		local r = Config.Rarities[rarity]
		S.FoldexService.callout(`🚨 A {string.upper(r.name)} PEP IS ON THE BELT! 🚨`, if rarity == 8 then Color3.new(1, 1, 1) else r.color)
		S.FoldexService.rumor(`A {r.name} Pep showed up on the belt!`)
	end
end

function RibosomeService.isRush(): boolean
	return os.clock() < rushUntil
end

local function setSiren(color: Color3)
	for _, light in S.WorldService.ribosome.lights do
		light.Color = color
	end
end

-- Admin "Pep Rain": a burst of extra-lucky Peps pours out of the Ribosome.
function RibosomeService.pepRain(count: number)
	task.spawn(function()
		for _ = 1, count do
			RibosomeService.spawnPep(5 * eventLuck(), false, true)
			task.wait(0.3)
		end
	end)
end

-- One Golden Ribosome event (warning siren -> rush). Safe to call from the timer or an admin.
function RibosomeService.runGolden()
	if goldenRunning then
		return false
	end
	goldenRunning = true
	do
		local endsAt = Workspace:GetServerTimeNow() + Config.Golden.warning
		Workspace:SetAttribute("GoldenAt", endsAt)
		fx:FireAllClients("Golden", { phase = "warn", at = endsAt })
		S.FoldexService.callout("⚠️ GOLDEN RIBOSOME INCOMING! ⚠️", Config.GoldColor)
		for i = 1, Config.Golden.warning * 2 do
			setSiren(if i % 2 == 0 then Config.GoldColor else Color3.new(1, 1, 1))
			task.wait(0.5)
		end
		setSiren(Config.GoldColor)
		rushUntil = os.clock() + Config.Golden.rushDuration
		Workspace:SetAttribute("GoldenRush", true)
		fx:FireAllClients("Golden", { phase = "rush" })
		RibosomeService.spawnPep(1, true)
		task.wait(Config.Golden.rushDuration)
		Workspace:SetAttribute("GoldenRush", false)
		Workspace:SetAttribute("GoldenAt", 0)
		setSiren(Color3.new(1, 1, 1))
		fx:FireAllClients("Golden", { phase = "end" })
	end
	goldenRunning = false
	return true
end

local function goldenLoop()
	while true do
		task.wait(S.ConfigService.rng:NextNumber(Config.Golden.minInterval, Config.Golden.maxInterval))
		RibosomeService.runGolden()
	end
end

function RibosomeService.start()
	-- spawner
	task.spawn(function()
		while true do
			local rush = RibosomeService.isRush()
			task.wait(if rush then Config.Golden.rushInterval else Config.Belt.spawnInterval)
			RibosomeService.spawnPep((if rush then Config.Golden.rushLuck else 1) * eventLuck())
		end
	end)
	task.spawn(goldenLoop)

	-- burp lever
	S.WorldService.lever.Triggered:Connect(function(player: Player)
		local t = os.clock()
		if t - lastBurp < Config.Burp.cooldown then
			S.EconomyService.notify(player, "The Ribosome is still digesting… 😋", "info")
			return
		end
		lastBurp = t
		S.QuestService.bump(player, "burps", 1, true)
		fx:FireAllClients("Burp", { by = player.DisplayName })
		task.delay(0.35, function()
			RibosomeService.spawnPep(Config.Burp.luck)
		end)
	end)

	-- move belt Peps
	local length = (S.WorldService.belt.finish - S.WorldService.belt.start).Magnitude
	RunService.Heartbeat:Connect(function(dt)
		for i = #beltPeps, 1, -1 do
			local rec = beltPeps[i]
			if rec.state ~= "Belt" or S.PepService.get(rec.data.id) ~= rec then
				table.remove(beltPeps, i)
				continue
			end
			rec.beltT = (rec.beltT or 0) + dt * Config.Belt.speed
			if rec.beltT >= length then
				table.remove(beltPeps, i)
				fx:FireAllClients("Poof", { pos = rec.root.Position })
				S.PepService.destroy(rec)
			else
				rec.model:PivotTo(beltCFrame(rec.beltT))
			end
		end
	end)
end

return RibosomeService
