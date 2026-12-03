--!strict
-- OnboardingController: no tutorial walls. A glowing beam + bouncing arrow points at the next
-- thing to do, with a 3-word icon hint (8-year-olds skim): Grab -> Take it home -> Collect.
-- Target: first Grab within 20 s of spawning (spawn is next to the belt; first Pep is free).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local State = require(script.Parent.Parent.State)

local OnboardingController = {}
local UI: any
local me = Players.LocalPlayer
local beam: Beam
local a0: Attachment
local a1: Attachment
local arrowGui: BillboardGui
local target: Vector3? = nil

local function nearestBeltPep(from: Vector3): Vector3?
	local folder = Workspace:FindFirstChild("Peps")
	if not folder then
		return nil
	end
	local best, bestD = nil, math.huge
	for _, m in folder:GetChildren() do
		if m:IsA("Model") and m:GetAttribute("State") == "Belt" and m.PrimaryPart then
			local d = (m.PrimaryPart.Position - from).Magnitude
			if d < bestD then
				best, bestD = m.PrimaryPart.Position, d
			end
		end
	end
	return best
end

local function freePadPos(): Vector3?
	local plot = State.myPlot()
	if not plot then
		return nil
	end
	local used = {}
	local folder = Workspace:FindFirstChild("Peps")
	if folder then
		for _, m in folder:GetChildren() do
			if m:GetAttribute("State") == "Pad" and m:GetAttribute("PlotIndex") == me:GetAttribute("PlotIndex") then
				used[m:GetAttribute("PadIndex") or 0] = true
			end
		end
	end
	-- usable pads are opaque; locked / not-yet-built ones are see-through (incl. the upper floors)
	for k = 1, 48 do
		if not used[k] then
			local pad = plot:FindFirstChild("Pad" .. k, true) :: BasePart?
			if pad and pad.Transparency < 0.5 then
				return pad.Position
			end
		end
	end
	return nil
end

local function decide(): (Vector3?, string?)
	local d = State.data
	local hrp = State.rootPart()
	if not hrp or d.coins == nil then
		return nil, nil
	end
	local carrying = me:GetAttribute("Carrying")
	local grabs = if d.stats then d.stats.grabs else 0
	if carrying then
		if grabs <= 5 or me:GetAttribute("InTug") then
			local peps = Workspace:FindFirstChild("Peps")
			local m = peps and peps:FindFirstChild(carrying)
			if m and m:GetAttribute("OwnerId") == me.UserId and m:GetAttribute("CarrierId") == me.UserId and grabs > 1 then
				-- picked up their own Pep: probably heading to the Folding Chamber
				return Vector3.new(-50, 2, -36), "🌀 Fold it! (or take it home 🏠)"
			end
			return freePadPos(), "🏠 Take it home!"
		end
		return nil, nil
	end
	if not d.firstGrabDone then
		return nearestBeltPep(hrp.Position), "👆 Grab a Pep! It's FREE 🎁"
	end
	if (d.collectCount or 0) == 0 and (d.incomePerSecond or 0) > 0 then
		local plot = State.myPlot()
		local plate = plot and plot:FindFirstChild("CollectPlate") :: BasePart?
		if plate then
			return plate.Position, "💰 Step on the gold plate!"
		end
	end
	if grabs == 1 and (d.coins or 0) >= 20 then
		return nearestBeltPep(hrp.Position), "🧪 Grab another!"
	end
	return nil, nil
end

function OnboardingController.init(ui: any)
	UI = ui
	a1 = Instance.new("Attachment")
	a1.Name = "OnboardTarget"
	a1.Parent = Workspace.Terrain
	beam = Instance.new("Beam")
	beam.Attachment1 = a1
	beam.Width0 = 0.8
	beam.Width1 = 0.4
	beam.FaceCamera = true
	beam.LightEmission = 1
	beam.Color = ColorSequence.new(Color3.fromRGB(255, 120, 200), Color3.fromRGB(255, 230, 120))
	beam.Transparency = NumberSequence.new(0.2, 0.5)
	beam.CurveSize0 = 6
	beam.CurveSize1 = -2
	beam.Segments = 16
	beam.Enabled = false
	beam.Parent = Workspace.Terrain
	arrowGui = Instance.new("BillboardGui")
	arrowGui.Size = UDim2.fromOffset(70, 70)
	arrowGui.AlwaysOnTop = true
	arrowGui.Adornee = a1
	arrowGui.Enabled = false
	local l = Instance.new("TextLabel")
	l.Size = UDim2.fromScale(1, 1)
	l.BackgroundTransparency = 1
	l.Text = "⬇️"
	l.TextScaled = true
	l.Parent = arrowGui
	arrowGui.Parent = me:WaitForChild("PlayerGui")
end

function OnboardingController.start()
	local function onChar(char: Model)
		local hrp = char:WaitForChild("HumanoidRootPart", 10)
		if hrp then
			a0 = Instance.new("Attachment")
			a0.Name = "OnboardFrom"
			a0.Position = Vector3.new(0, -1, 0)
			a0.Parent = hrp
			beam.Attachment0 = a0
		end
	end
	if me.Character then
		task.spawn(onChar, me.Character)
	end
	me.CharacterAdded:Connect(onChar)

	task.spawn(function()
		while true do
			task.wait(0.25)
			local pos, hint = decide()
			target = pos
			UI.setHint(if pos then hint else nil)
			beam.Enabled = pos ~= nil and a0 ~= nil and a0.Parent ~= nil
			arrowGui.Enabled = pos ~= nil
		end
	end)
	RunService.RenderStepped:Connect(function()
		if target then
			a1.WorldPosition = target + Vector3.new(0, 3 + math.abs(math.sin(os.clock() * 4)) * 1.2, 0)
		end
	end)
end

return OnboardingController
