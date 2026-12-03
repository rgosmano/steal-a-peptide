--!strict
-- BuddyController: draws every player's Buddy Pep (a small look-alike of one of their Peps) and
-- makes it bob along behind them, facing where they face. Purely visual and local: the server
-- only publishes the appearance as a player attribute ("Buddy", JSON).
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local PepBuilder = require(Shared.Util.PepBuilder)

local State = require(script.Parent.Parent.State)

local BuddyController = {}
type Buddy = { json: string, model: Model, pos: Vector3, phase: number }
local buddies: { [Player]: Buddy } = {}
local folder: Folder

function BuddyController.init()
	folder = Instance.new("Folder")
	folder.Name = "Buddies"
	folder.Parent = Workspace
end

local function remove(player: Player)
	local b = buddies[player]
	if b then
		b.model:Destroy()
		buddies[player] = nil
	end
end

local function build(player: Player, json: string)
	remove(player)
	local ok, d = pcall(function()
		return HttpService:JSONDecode(json)
	end)
	if not ok or type(d) ~= "table" then
		return
	end
	d.id = "buddy_" .. player.UserId
	local okBuild, model = pcall(PepBuilder.build, d)
	if not okBuild then
		return
	end
	model.Name = "Buddy_" .. player.Name
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
		end
	end
	model:ScaleTo(Config.Buddy.scale)
	local start = Vector3.zero
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if hrp then
		start = hrp.Position
	end
	model:PivotTo(CFrame.new(start))
	model.Parent = folder
	buddies[player] = { json = json, model = model, pos = start, phase = math.random() * 6 }
end

local function sync()
	for _, p in Players:GetPlayers() do
		local json = p:GetAttribute("Buddy")
		local b = buddies[p]
		if type(json) ~= "string" then
			remove(p)
		elseif not b or b.json ~= json then
			build(p, json)
		end
	end
	for p in buddies do
		if not p.Parent then
			remove(p)
		end
	end
end

function BuddyController.start()
	task.spawn(function()
		while true do
			sync()
			task.wait(0.5)
		end
	end)
	RunService.RenderStepped:Connect(function(dt)
		local t = os.clock()
		for player, b in buddies do
			local char = player.Character
			local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			if not hrp then
				continue
			end
			-- float just behind the right shoulder; gentle bob (none with Reduce motion)
			local bob = if State.settings.reduceMotion then 0 else math.sin(t * 3 + b.phase) * 0.35
			local target = (hrp.CFrame * CFrame.new(2.8, 1.2 + bob, 2.6)).Position
			b.pos = b.pos:Lerp(target, math.min(1, dt * 7))
			if (b.pos - target).Magnitude > 40 then
				b.pos = target -- teleported / respawned: snap instead of flying across the map
			end
			local look = hrp.CFrame.LookVector
			b.model:PivotTo(CFrame.lookAt(b.pos, b.pos + Vector3.new(look.X, 0, look.Z)))
		end
	end)
end

return BuddyController
