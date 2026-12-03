--!strict
-- LabLiftController: the Lab Lift menu. The console prompt in a Lab (server: PlotService) opens a
-- panel listing the Lab's stories: ride to any built one, and in your own Lab build the next one
-- (Roof Deck, then Sky Loft) for coins. Riding plays a beam-up shimmer for everyone nearby.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local Format = require(Shared.Util.Format)
local Remotes = require(Shared.Util.Remotes)
local State = require(script.Parent.Parent.State)
local UIKit = require(script.Parent.UIKit)

local LabLiftController = {}
local me = Players.LocalPlayer
local Sound: any
local Feel: any
local new = UIKit.new
local gui: ScreenGui
local panel: Frame
local list: ScrollingFrame
local veil: Frame
local current = { plotIndex = 0, floor = 1 }

local LIFT_BLUE = Color3.fromRGB(120, 200, 255)

local function console(): BasePart?
	local lab = State.plotModel(current.plotIndex)
	if not lab then
		return nil
	end
	for _, d in lab:GetDescendants() do
		if d.Name == "LiftPrompt" and d:GetAttribute("Floor") == current.floor and d.Parent and d.Parent:IsA("BasePart") then
			return d.Parent :: BasePart
		end
	end
	return nil
end

local function fill()
	for _, c in list:GetChildren() do
		if c:IsA("Frame") then
			c:Destroy()
		end
	end
	local lab = State.plotModel(current.plotIndex)
	if not lab then
		return
	end
	local mine = lab:GetAttribute("OwnerId") == me.UserId
	local coins = (State.data and State.data.coins) or 0
	local here = Config.Floors[current.floor]
	UIKit.header(list, 1, `You're on the {here.name}`, Color3.fromRGB(206, 236, 255))
	for n, f in Config.Floors do
		local built = n == 1 or lab:GetAttribute("Floor" .. n) == true
		local order = n + 1
		if n == current.floor then
			UIKit.card(list, order, f.icon, f.name, "You are here ✨", nil, nil, nil, { check = true })
		elseif built then
			UIKit.card(list, order, f.icon, f.name, f.desc, "Ride", LIFT_BLUE, function()
				Remotes.get("LabLift"):FireServer("ride", n)
				panel.Visible = false
			end, { btnIcon = "" })
		elseif mine then
			local below = n == 2 or lab:GetAttribute("Floor" .. (n - 1)) == true
			if below then
				local afford = coins >= f.price
				UIKit.card(list, order, f.icon, `Build the {f.name}`, `{f.desc} You have 💰{Format.abbrev(coins)}.`, `💰{Format.abbrev(f.price)}`, if afford then UIKit.GREEN else UIKit.GREY, function()
					if afford then
						Remotes.get("LabLift"):FireServer("buy", n)
						panel.Visible = false
					else
						Sound.play("UIBack", { jitter = 0 })
					end
				end, { progress = math.clamp(coins / f.price, 0, 1), progressColor = UIKit.ORANGE })
			else
				UIKit.card(list, order, f.icon, f.name, `Build the {Config.Floors[n - 1].name} first.`, nil, nil, nil, { tint = Color3.fromRGB(236, 232, 242) })
			end
		else
			UIKit.card(list, order, f.icon, f.name, "Not built in this Lab yet.", nil, nil, nil, { tint = Color3.fromRGB(236, 232, 242) })
		end
	end
end

local function open(d: any)
	current.plotIndex = d.plotIndex
	current.floor = d.floor
	fill()
	panel.Visible = true
	Sound.play("UIClick", { jitter = 0 })
end

-- a column of light and sparkles where someone rides the lift
local function shimmer(pos: Vector3, up: boolean)
	Feel.burst(pos + Vector3.new(0, 1, 0), 26, {
		color = ColorSequence.new(Color3.fromRGB(200, 240, 255), Color3.fromRGB(255, 220, 250)),
		size = NumberSequence.new(0.6, 0),
		speed = NumberRange.new(6, 12),
		lifetime = NumberRange.new(0.5, 0.9),
		spread = Vector2.new(25, 25),
		accel = Vector3.new(0, if up then 20 else -10, 0),
	})
	local col = Instance.new("Part")
	col.Anchored = true
	col.CanCollide = false
	col.CanQuery = false
	col.CanTouch = false
	col.CastShadow = false
	col.Shape = Enum.PartType.Cylinder
	col.Material = Enum.Material.Neon
	col.Color = LIFT_BLUE
	col.Transparency = 0.4
	col.Size = Vector3.new(7, 3.6, 3.6)
	col.CFrame = CFrame.new(pos + Vector3.new(0, 3.5, 0)) * CFrame.Angles(0, 0, math.rad(90))
	col.Parent = workspace
	TweenService:Create(col, TweenInfo.new(0.6, Enum.EasingStyle.Quad), { Transparency = 1, Size = Vector3.new(9, 0.4, 0.4) }):Play()
	task.delay(0.7, function()
		col:Destroy()
	end)
end

local function onRide(d: any)
	shimmer(d.from - Vector3.new(0, 3, 0), true)
	task.delay(0.35, function()
		shimmer(d.to, false)
	end)
	if d.userId ~= me.UserId then
		return
	end
	Sound.play("EvolveLaunch", { jitter = 0, volume = 0.5 })
	veil.Visible = true
	veil.BackgroundTransparency = 1
	TweenService:Create(veil, TweenInfo.new(0.3), { BackgroundTransparency = 0.05 }):Play()
	task.delay(0.4, function()
		TweenService:Create(veil, TweenInfo.new(0.45), { BackgroundTransparency = 1 }):Play()
		Sound.play("EvolveLand", { jitter = 0, volume = 0.4 })
		task.delay(0.5, function()
			veil.Visible = false
		end)
	end)
end

function LabLiftController.init(sound: any, feel: any)
	Sound = sound
	Feel = feel
end

function LabLiftController.start()
	gui = new("ScreenGui", {
		Name = "LabLiftUI",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 6,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, me:WaitForChild("PlayerGui"))
	panel, list = UIKit.panel(gui, "LiftPanel", "⬆️ Lab Lift ⬇️")
	new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, list)
	veil = new("Frame", { Name = "Veil", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(225, 245, 255), BackgroundTransparency = 1, Visible = false, ZIndex = 50 }, gui)

	Remotes.get("Fx").OnClientEvent:Connect(function(kind: string, d: any)
		if type(d) ~= "table" then
			return
		end
		if kind == "LiftMenu" then
			open(d)
		elseif kind == "LiftRide" then
			onRide(d)
		end
	end)
	State.changed:Connect(function()
		if panel.Visible then
			fill()
		end
	end)
	-- walking away closes the menu
	RunService.Heartbeat:Connect(function()
		if not panel.Visible then
			return
		end
		local c = console()
		local root = State.rootPart()
		if not c or not root or (root.Position - c.Position).Magnitude > Config.Lift.range + 6 then
			panel.Visible = false
		end
	end)
end

return LabLiftController
