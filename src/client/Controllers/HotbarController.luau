--!strict
-- HotbarController: the game's own tool bar instead of Roblox's grey backpack slots.
-- Jelly slots along the bottom of the screen, one per tool (the Bubble Wand, your fishing rod…), each
-- with its rendered icon, its number key and its name; the tool in your hand glows pink and stands a
-- little bigger. Click / tap a slot or press 1–9 to take a tool out or put it away.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared").Config.GameConfig)
local UIKit = require(script.Parent.UIKit)

local HotbarController = {}
local me = Players.LocalPlayer
local new = UIKit.new

local KEYS = { Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four, Enum.KeyCode.Five, Enum.KeyCode.Six, Enum.KeyCode.Seven, Enum.KeyCode.Eight, Enum.KeyCode.Nine }
local NAMES: { [string]: string } = { BubbleWand = "Wand", ["Fishing Rod"] = "Rod" }

local bar: Frame
local order: { Tool } = {} -- first seen first, so slots don't jump around
local SLOT = 76

local function iconFor(tool: Tool): string
	local own = tool:GetAttribute("Icon")
	if type(own) == "string" and own ~= "" then
		return own
	end
	if tool.Name == "BubbleWand" then
		return UIKit.ART.wand
	end
	local rod = tool:GetAttribute("Rod")
	if type(rod) == "string" and Config.Fishing.rods[rod] then
		return Config.Fishing.rods[rod].icon
	end
	return if tool.TextureId ~= "" then tool.TextureId else UIKit.ART.star
end

local function humanoid(): Humanoid?
	local char = me.Character
	return char and char:FindFirstChildOfClass("Humanoid")
end

local function tools(): { Tool }
	local live = {}
	local backpack = me:FindFirstChildOfClass("Backpack")
	for _, where in { backpack, me.Character } do
		if where then
			for _, t in where:GetChildren() do
				if t:IsA("Tool") then
					live[t] = true
				end
			end
		end
	end
	local kept = {}
	for _, t in order do
		if live[t] then
			table.insert(kept, t)
			live[t] = nil
		end
	end
	for t in live do
		table.insert(kept, t)
	end
	order = kept
	return order
end

local function toggle(tool: Tool)
	local hum = humanoid()
	if not hum or hum.Health <= 0 then
		return
	end
	if tool.Parent == me.Character then
		hum:UnequipTools()
	else
		hum:EquipTool(tool)
	end
	UIKit.playSound("UIClick", { jitter = 0 })
end

local function rebuild()
	for _, c in bar:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	local list = tools()
	bar.Visible = #list > 0
	for i, tool in list do
		local held = tool.Parent == me.Character
		local slot = new("TextButton", {
			Name = "Slot" .. i,
			Size = UDim2.fromOffset(SLOT, SLOT),
			BackgroundTransparency = 1,
			Text = "",
			AutoButtonColor = false,
			LayoutOrder = i,
		}, bar)
		local scale = new("UIScale", { Scale = if held then 1.1 else 1 }, slot)
		UIKit.shadow(slot, 18, 5, 0.35, 0)
		local lip = UIKit.jellyBg(slot, UIKit.ART.tile, UIKit.TILE_SLICE, UIKit.shade(if held then UIKit.PINK else UIKit.LILAC), SLOT / 256, 1)
		lip.Position = UDim2.fromOffset(0, 5)
		local bg = UIKit.jellyBg(slot, UIKit.ART.tile, UIKit.TILE_SLICE, if held then Color3.fromRGB(255, 196, 226) else UIKit.CREAM, SLOT / 256, 2)
		UIKit.gradient(bg, Color3.new(1, 1, 1), Color3.fromRGB(228, 220, 240))
		UIKit.gloss(slot, SLOT / 256, 3, 0.9)
		if held then
			UIKit.burst(slot, UDim2.fromScale(1.5, 1.5), UIKit.PINK, 0, 0.6)
		end
		new("ImageLabel", {
			Name = "Icon",
			BackgroundTransparency = 1,
			Image = iconFor(tool),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.44),
			Size = UDim2.fromScale(0.68, 0.68),
			ZIndex = 4,
		}, slot)
		if i <= #KEYS then
			local num = UIKit.label(slot, { Name = "Key", Position = UDim2.fromOffset(4, 2), Size = UDim2.fromOffset(22, 22), Text = tostring(i), TextColor3 = Color3.new(1, 1, 1), ZIndex = 5 })
			UIKit.outline(num, UIKit.INK, 2)
		end
		local name = UIKit.label(slot, {
			Name = "Name",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -3),
			Size = UDim2.new(1, -8, 0, 18),
			Text = NAMES[tool.Name] or tool.Name,
			TextColor3 = Color3.new(1, 1, 1),
			ZIndex = 5,
		})
		UIKit.outline(name, UIKit.INK, 2)
		slot.MouseEnter:Connect(function()
			TweenService:Create(scale, TweenInfo.new(0.08), { Scale = if held then 1.14 else 1.06 }):Play()
		end)
		slot.MouseLeave:Connect(function()
			TweenService:Create(scale, TweenInfo.new(0.1), { Scale = if held then 1.1 else 1 }):Play()
		end)
		slot.Activated:Connect(function()
			toggle(tool)
		end)
	end
end

local queued = false
local function soon()
	if queued then
		return
	end
	queued = true
	task.defer(function()
		queued = false
		rebuild()
	end)
end

local function watch(container: Instance?)
	if not container then
		return
	end
	container.ChildAdded:Connect(function(c)
		if c:IsA("Tool") then
			soon()
		end
	end)
	container.ChildRemoved:Connect(function(c)
		if c:IsA("Tool") then
			soon()
		end
	end)
end

function HotbarController.init() end

function HotbarController.start()
	-- hide Roblox's own backpack bar (it can refuse very early in the session, so try a few times)
	task.spawn(function()
		for _ = 1, 20 do
			local ok = pcall(function()
				StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
			end)
			if ok then
				break
			end
			task.wait(0.5)
		end
	end)
	local gui = new("ScreenGui", { Name = "Hotbar", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 4, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, me:WaitForChild("PlayerGui"))
	bar = new("Frame", {
		Name = "Bar",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -14),
		Size = UDim2.fromOffset(9 * (SLOT + 12), SLOT + 10),
		BackgroundTransparency = 1,
		Visible = false,
	}, gui)
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Bottom,
		Padding = UDim.new(0, 12),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, bar)
	watch(me:FindFirstChildOfClass("Backpack") or me:WaitForChild("Backpack", 10))
	if me.Character then
		watch(me.Character)
	end
	me.CharacterAdded:Connect(function(char)
		watch(char)
		task.wait(0.5)
		watch(me:FindFirstChildOfClass("Backpack"))
		soon()
	end)
	me.ChildAdded:Connect(function(c)
		if c:IsA("Backpack") then
			watch(c)
			soon()
		end
	end)
	soon()
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed or UserInputService:GetFocusedTextBox() then
			return
		end
		local i = table.find(KEYS, input.KeyCode)
		local list = order
		if i and list[i] then
			toggle(list[i])
		end
	end)
end

return HotbarController
