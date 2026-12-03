--!strict
-- ToyController: client-side physical comedy for YOUR character (you own its physics).
-- Bounce pads launch you, slime makes you slide (not just slow), cannons knock you back,
-- locked membranes boing you off. Server-side slows (sticky, goo) are applied by the server.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local State = require(script.Parent.Parent.State)

local ToyController = {}
local Sound: any
local Feel: any
local me = Players.LocalPlayer
local trapParts: { BasePart } = {}
local lastBounce = 0
local lastKind: string? = nil
local slideVel = Vector3.zero
local lastMembraneBoing = 0

local function refreshTraps()
	trapParts = {}
	for _, p in CollectionService:GetTagged("Trap") do
		if p:IsA("BasePart") then
			table.insert(trapParts, p)
		end
	end
end

local function hrpAndHum(): (BasePart?, Humanoid?)
	local char = me.Character
	if not char then
		return nil, nil
	end
	return char:FindFirstChild("HumanoidRootPart") :: BasePart?, char:FindFirstChildOfClass("Humanoid")
end

function ToyController.cannonKnock(pos: Vector3, dir: Vector3)
	local hrp = hrpAndHum()
	if not hrp then
		return
	end
	local rel = hrp.Position - pos
	local along = rel:Dot(dir)
	local lateral = (rel - dir * along).Magnitude
	if along > 0 and along < 30 and lateral < 9 then
		hrp.AssemblyLinearVelocity = dir * 80 + Vector3.new(0, 45, 0)
		Feel.confetti(hrp.Position, 20)
	end
end

function ToyController.guardNope(plotIndex: number)
	local plot = State.plotModel(plotIndex)
	local guard = plot and plot:FindFirstChild("GuardPep") :: Model?
	if not guard or not guard.PrimaryPart then
		return
	end
	local gui = guard.PrimaryPart:FindFirstChild("Nope") :: BillboardGui?
	if not gui then
		local g = Instance.new("BillboardGui")
		g.Name = "Nope"
		g.Size = UDim2.fromOffset(160, 60)
		g.StudsOffset = Vector3.new(0, 5, 0)
		g.AlwaysOnTop = true
		local l = Instance.new("TextLabel")
		l.Size = UDim2.fromScale(1, 1)
		l.BackgroundTransparency = 1
		l.Text = "NOPE! ✋"
		l.TextScaled = true
		l.Font = Enum.Font.FredokaOne
		l.TextColor3 = Color3.fromRGB(255, 80, 80)
		l.TextStrokeTransparency = 0
		l.Parent = g
		g.Parent = guard.PrimaryPart
		gui = g
	end
	local nope = gui :: BillboardGui
	nope.Enabled = true
	Sound.play("PepSqueak", { at = guard.PrimaryPart, step = -5, jitter = 0 })
	task.delay(1.2, function()
		nope.Enabled = false
	end)
end

local function watchMembranes()
	local world = Workspace:WaitForChild("World")
	local labs = world:WaitForChild("Labs")
	local function hook(lab: Instance)
		local membrane = lab:WaitForChild("Membrane", 10) :: BasePart?
		if not membrane then
			return
		end
		membrane.Touched:Connect(function(hit)
			local char = me.Character
			if not char or not hit:IsDescendantOf(char) or not membrane.CanCollide then
				return
			end
			if lab:GetAttribute("OwnerId") == me.UserId then
				return
			end
			local now = os.clock()
			if now - lastMembraneBoing < 0.6 then
				return
			end
			lastMembraneBoing = now
			local hrp = hrpAndHum()
			if hrp then
				local away = (hrp.Position - membrane.Position) * Vector3.new(1, 0, 1)
				if away.Magnitude < 0.1 then
					away = Vector3.new(0, 0, 1)
				end
				hrp.AssemblyLinearVelocity = away.Unit * 70 + Vector3.new(0, 35, 0)
			end
			Sound.play("MembraneBoing", { jitter = 1 })
			local idx = tonumber(string.match(lab.Name, "%d+"))
			if idx and (lab:GetAttribute("MembraneLevel") or 1) >= 4 then
				ToyController.guardNope(idx)
			end
		end)
	end
	for _, lab in labs:GetChildren() do
		task.spawn(hook, lab)
	end
	labs.ChildAdded:Connect(hook)
end

function ToyController.init(sound: any, feel: any)
	Sound, Feel = sound, feel
end

function ToyController.start()
	refreshTraps()
	CollectionService:GetInstanceAddedSignal("Trap"):Connect(refreshTraps)
	CollectionService:GetInstanceRemovedSignal("Trap"):Connect(refreshTraps)
	task.spawn(watchMembranes)

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include

	RunService.Heartbeat:Connect(function(dt)
		local hrp, hum = hrpAndHum()
		if not hrp or not hum or hum.Health <= 0 then
			return
		end
		params.FilterDescendantsInstances = trapParts
		local hit = Workspace:Raycast(hrp.Position, Vector3.new(0, -4.2, 0), params)
		local kind: string? = nil
		if hit then
			local owner = hit.Instance:GetAttribute("OwnerId") or 0
			if owner == 0 or owner ~= me.UserId then
				kind = hit.Instance:GetAttribute("Kind")
			end
		end
		-- also catch goo (it's below the floor line)
		if not kind and hrp.Position.Y < -1 then
			kind = "goo"
		end

		if kind ~= lastKind then
			if kind == "slime" or kind == "sticky" or kind == "goo" then
				Sound.play("SlimeSquelch", { at = hrp, jitter = 2 })
			end
			if kind == "slime" then
				slideVel = hrp.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
			end
		end
		lastKind = kind

		if kind == "bounce" and os.clock() - lastBounce > 0.5 then
			lastBounce = os.clock()
			local v = hrp.AssemblyLinearVelocity
			hrp.AssemblyLinearVelocity = Vector3.new(v.X * 1.2, 95, v.Z * 1.2)
			Sound.play("MembraneBoing", { at = hrp, jitter = 1, step = 4 })
			Feel.burst(hit and hit.Position or hrp.Position, 8, { color = ColorSequence.new(Color3.fromRGB(200, 120, 255)) })
		elseif kind == "slime" then
			-- slide: momentum carries, steering only nudges
			local v = hrp.AssemblyLinearVelocity
			local wanted = hum.MoveDirection * hum.WalkSpeed * 1.4
			slideVel = slideVel:Lerp(wanted, math.min(1, dt * 1.5))
			if slideVel.Magnitude < 6 and wanted.Magnitude > 0 then
				slideVel = wanted.Unit * 6
			end
			hrp.AssemblyLinearVelocity = Vector3.new(slideVel.X, v.Y, slideVel.Z)
		end
	end)
end

return ToyController
