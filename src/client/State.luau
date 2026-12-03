--!strict
-- Client-side mirror of what the server last told us. Read-only for gameplay decisions.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Util.Remotes)
local Signal = require(Shared.Util.Signal)

local State = {}
State.data = {} :: any
State.changed = Signal.new()
State.settings = { reduceMotion = false, music = 0.6, sfx = true }
State.settingsChanged = Signal.new()
State.player = Players.LocalPlayer

function State.init()
	Remotes.get("DataSync").OnClientEvent:Connect(function(snap)
		State.data = snap
		State.changed:Fire(snap)
	end)
end

function State.myPlot(): Model?
	local idx = State.player:GetAttribute("PlotIndex")
	if not idx then
		return nil
	end
	local world = Workspace:FindFirstChild("World")
	local labs = world and world:FindFirstChild("Labs")
	return labs and labs:FindFirstChild("Lab" .. tostring(idx)) :: Model?
end

-- Are you standing inside your own Lab's walls? Same box as PlotService.isInside on the server
-- (the Lab model's pivot is the plot's CFrame).
function State.inMyLab(): boolean
	local lab = State.myPlot()
	local root = State.rootPart()
	if not lab or not root then
		return false
	end
	local lp = lab:GetPivot():PointToObjectSpace(root.Position)
	return math.abs(lp.X) <= 26 and math.abs(lp.Z) <= 30 and lp.Y > -6 and lp.Y < 40
end

function State.plotModel(index: number): Model?
	local world = Workspace:FindFirstChild("World")
	local labs = world and world:FindFirstChild("Labs")
	return labs and labs:FindFirstChild("Lab" .. tostring(index)) :: Model?
end

function State.noRewards(): boolean
	-- kid-playtest-sim switch: hides coins, popups and rarity labels so the bare game can be judged
	return Workspace:GetAttribute("SimNoRewards") == true
end

function State.rootPart(): BasePart?
	local char = State.player.Character
	return char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
end

return State
