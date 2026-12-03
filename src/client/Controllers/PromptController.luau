--!strict
-- PromptController: the game's own candy interaction prompts instead of Roblox's grey boxes.
-- Every ProximityPrompt is switched to Style = Custom on this client. When one shows, a billboard pops
-- up over its part: a jelly pill with a rendered candy keycap (E / F / the gamepad button, or a finger
-- on touch screens), the action in bold and the object under it. Holding fills the keycap from the
-- bottom; on touch screens (or with the mouse) press and hold the pill itself.
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local UIKit = require(script.Parent.UIKit)

local PromptController = {}
local me = Players.LocalPlayer
local new = UIKit.new

type Shown = { gui: BillboardGui, scale: UIScale, fill: Frame, conns: { RBXScriptConnection } }
local shown: { [ProximityPrompt]: Shown } = {}

local GAMEPAD: { [string]: string } = { ButtonA = "A", ButtonB = "B", ButtonX = "X", ButtonY = "Y", ButtonR2 = "R2", ButtonL2 = "L2" }

local function keyText(prompt: ProximityPrompt, inputType: Enum.ProximityPromptInputType): string
	if inputType == Enum.ProximityPromptInputType.Touch then
		return "👆"
	elseif inputType == Enum.ProximityPromptInputType.Gamepad then
		local name = prompt.GamepadKeyCode.Name
		return GAMEPAD[name] or name
	end
	local s = UserInputService:GetStringForKeyCode(prompt.KeyboardKeyCode)
	return if s ~= "" then s else prompt.KeyboardKeyCode.Name
end

local function tween(inst: Instance, t: number, props: { [string]: any }, style: Enum.EasingStyle?): Tween
	local tw = TweenService:Create(inst, TweenInfo.new(t, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

local function hide(prompt: ProximityPrompt)
	local s = shown[prompt]
	if not s then
		return
	end
	shown[prompt] = nil
	for _, c in s.conns do
		c:Disconnect()
	end
	tween(s.scale, 0.12, { Scale = 0 }, Enum.EasingStyle.Quad)
	task.delay(0.13, function()
		s.gui:Destroy()
	end)
end

local function show(prompt: ProximityPrompt, inputType: Enum.ProximityPromptInputType)
	hide(prompt)
	local adornee = prompt.Parent
	if not adornee or not (adornee:IsA("BasePart") or adornee:IsA("Attachment") or adornee:IsA("Model")) then
		return
	end
	local W, H = 260, 76
	local gui = new("BillboardGui", {
		Name = "CandyPrompt",
		Adornee = adornee,
		AlwaysOnTop = true,
		LightInfluence = 0,
		Size = UDim2.fromOffset(W, H),
		StudsOffset = Vector3.new(0, 1.4, 0),
		MaxDistance = prompt.MaxActivationDistance + 30,
		Active = true,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, me:WaitForChild("PlayerGui"))
	local root = new("Frame", { Name = "Pill", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, gui)
	local scale = new("UIScale", { Scale = 0.2 }, root)
	UIKit.shadow(root, 30, 4, 0.35, 0)
	local bg = UIKit.jellyBg(root, UIKit.ART.pill, UIKit.PILL_SLICE, Color3.fromRGB(255, 252, 248), H / 128, 1)
	UIKit.gradient(bg, Color3.new(1, 1, 1), Color3.fromRGB(238, 230, 248))
	-- the candy keycap, with the key on it and the hold fill rising inside
	local cap = new("ImageLabel", {
		Name = "Keycap",
		BackgroundTransparency = 1,
		Image = UIKit.ART.keycap,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 6, 0.5, 0),
		Size = UDim2.fromOffset(H - 6, H - 6),
		ZIndex = 3,
	}, root)
	local well = new("Frame", {
		Name = "Well",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.46),
		Size = UDim2.fromScale(0.6, 0.58),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		ZIndex = 4,
	}, cap)
	UIKit.corner(well, 10)
	local fill = new("Frame", {
		Name = "Fill",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromScale(1, 0),
		BackgroundColor3 = UIKit.PINK,
		BackgroundTransparency = 0.35,
		ZIndex = 4,
	}, well)
	UIKit.corner(fill, 10)
	local key = UIKit.label(cap, {
		Name = "Key",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.45),
		Size = UDim2.fromScale(0.55, 0.5),
		Text = keyText(prompt, inputType),
		TextColor3 = UIKit.INK,
		ZIndex = 5,
	})
	local hasObject = prompt.ObjectText ~= ""
	local action = UIKit.label(root, {
		Name = "Action",
		Position = UDim2.new(0, H + 4, 0, if hasObject then 8 else 0),
		Size = UDim2.new(1, -(H + 16), if hasObject then 0.5 else 1, 0),
		Text = prompt.ActionText,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = UIKit.INK,
		ZIndex = 3,
	})
	new("UITextSizeConstraint", { MaxTextSize = 28 }, action)
	local object = UIKit.label(root, {
		Name = "Object",
		Position = UDim2.new(0, H + 4, 0.56, 0),
		Size = UDim2.new(1, -(H + 16), 0.32, 0),
		Text = prompt.ObjectText,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = UIKit.SOFT_INK,
		Visible = hasObject,
		ZIndex = 3,
	})
	new("UITextSizeConstraint", { MaxTextSize = 18 }, object)
	-- press and hold the pill itself (touch screens, mouse)
	local hit = new("TextButton", { Name = "Hit", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", ZIndex = 6 }, root)
	local conns: { RBXScriptConnection } = {}
	table.insert(conns, hit.InputBegan:Connect(function(input: InputObject)
		local t = input.UserInputType
		if t == Enum.UserInputType.Touch or t == Enum.UserInputType.MouseButton1 then
			prompt:InputHoldBegin()
		end
	end))
	table.insert(conns, hit.InputEnded:Connect(function(input: InputObject)
		local t = input.UserInputType
		if t == Enum.UserInputType.Touch or t == Enum.UserInputType.MouseButton1 then
			prompt:InputHoldEnd()
		end
	end))
	-- keep the words in step with the server (stalls change "Claim stall" → "Shop", prices change…)
	table.insert(conns, prompt:GetPropertyChangedSignal("ActionText"):Connect(function()
		action.Text = prompt.ActionText
	end))
	table.insert(conns, prompt:GetPropertyChangedSignal("ObjectText"):Connect(function()
		object.Text = prompt.ObjectText
		object.Visible = prompt.ObjectText ~= ""
	end))
	shown[prompt] = { gui = gui, scale = scale, fill = fill, conns = conns }
	tween(scale, 0.28, { Scale = 1 }, Enum.EasingStyle.Back)
end

local function claim(d: Instance)
	if d:IsA("ProximityPrompt") then
		d.Style = Enum.ProximityPromptStyle.Custom
	end
end

function PromptController.init() end

function PromptController.start()
	for _, d in Workspace:GetDescendants() do
		claim(d)
	end
	Workspace.DescendantAdded:Connect(claim)
	ProximityPromptService.PromptShown:Connect(function(prompt: ProximityPrompt, inputType: Enum.ProximityPromptInputType)
		if prompt.Style == Enum.ProximityPromptStyle.Custom then
			show(prompt, inputType)
		end
	end)
	ProximityPromptService.PromptHidden:Connect(hide)
	ProximityPromptService.PromptButtonHoldBegan:Connect(function(prompt: ProximityPrompt)
		local s = shown[prompt]
		if s and prompt.HoldDuration > 0 then
			s.fill.Size = UDim2.fromScale(1, 0)
			TweenService:Create(s.fill, TweenInfo.new(prompt.HoldDuration, Enum.EasingStyle.Linear), { Size = UDim2.fromScale(1, 1) }):Play()
		end
	end)
	ProximityPromptService.PromptButtonHoldEnded:Connect(function(prompt: ProximityPrompt)
		local s = shown[prompt]
		if s then
			tween(s.fill, 0.15, { Size = UDim2.fromScale(1, 0) })
		end
	end)
	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt)
		local s = shown[prompt]
		if s then
			s.scale.Scale = 0.88
			tween(s.scale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
			s.fill.Size = UDim2.fromScale(1, 1)
			tween(s.fill, 0.3, { Size = UDim2.fromScale(1, 0) })
		end
	end)
end

return PromptController
