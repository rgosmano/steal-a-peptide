--!strict
-- LeaderboardService: a plaza "TOP LABS" board (richest Labs in this server, live) and a
-- "Steals" leaderstat next to Coins. Showing off is part of the loop: it tells everyone whose
-- Lab is worth raiding, and gives the top player a name on the big board.
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.GameConfig)
local Format = require(Shared.Util.Format)

local LeaderboardService = {}
local S: any
local lines: { TextLabel } = {}
local MEDALS = { "🥇", "🥈", "🥉", "4.", "5." }

function LeaderboardService.init(services)
	S = services
end

-- ---------- all-time board (OrderedDataStore of lifetime coins earned) ----------

local globalLines: { TextLabel } = {}
local nameCache: { [number]: string } = {}

-- Phase 4 art: a rounded candy frame around a board (the Rumor Board's bezel from
-- ServerStorage.Art.Landmark, stretched to fit). Skipped quietly if the template is missing.
local function frameBoard(board: BasePart, color: Color3)
	local art = ServerStorage:FindFirstChild("Art")
	local kit = art and art:FindFirstChild("Landmark")
	local t = kit and kit:FindFirstChild("BoardBezel")
	if t and t:IsA("MeshPart") then
		local f = t:Clone()
		f.Name = board.Name .. "Frame"
		f.Anchored = true
		f.Size = Vector3.new(board.Size.X + 2.2, board.Size.Y + 2.2, 1.4)
		f.CFrame = board.CFrame
		f.Color = color
		f.Parent = board.Parent
	end
end

local function makeBoard(name: string, title: string, pos: Vector3, rows: number, color: Color3): { TextLabel }
	local world = Workspace:WaitForChild("World")
	local board = Instance.new("Part")
	board.Name = name
	board.Anchored = true
	board.Size = Vector3.new(20, 4 + rows * 2.3, 1)
	board.CFrame = CFrame.lookAt(pos, pos + Vector3.new(0, 0, 1))
	board.Color = color
	board.Material = Enum.Material.SmoothPlastic
	board.Parent = world
	frameBoard(board, Color3.fromRGB(255, 150, 210))
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 25
	gui.LightInfluence = 0
	gui.Parent = board
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = gui
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 10)
	pad.PaddingLeft = UDim.new(0, 12)
	pad.PaddingRight = UDim.new(0, 12)
	pad.Parent = gui
	local t = Instance.new("TextLabel")
	t.Size = UDim2.new(1, 0, 0, 56)
	t.BackgroundTransparency = 1
	t.Text = title
	t.TextScaled = true
	t.Font = Enum.Font.FredokaOne
	t.TextColor3 = Color3.fromRGB(255, 225, 120)
	t.LayoutOrder = 0
	t.Parent = gui
	local out = {}
	for i = 1, rows do
		local line = Instance.new("TextLabel")
		line.Size = UDim2.new(1, 0, 0, 48)
		line.BackgroundColor3 = Color3.fromRGB(255, 245, 255)
		line.Text = ""
		line.TextScaled = true
		line.Font = Enum.Font.FredokaOne
		line.TextColor3 = Color3.fromRGB(80, 50, 120)
		line.LayoutOrder = i
		line.Parent = gui
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 8)
		c.Parent = line
		table.insert(out, line)
	end
	return out
end

local function nameOf(userId: number): string
	if nameCache[userId] then
		return nameCache[userId]
	end
	local p = Players:GetPlayerByUserId(userId)
	local name = if p then p.DisplayName else nil
	if not name then
		local ok, n = pcall(function()
			return Players:GetNameFromUserIdAsync(userId)
		end)
		name = if ok and type(n) == "string" then n else "Pep fan"
	end
	nameCache[userId] = name :: string
	return name :: string
end

local function globalLoop()
	local G = Config.GlobalBoard
	globalLines = makeBoard("AllTimeBoard", "🌍 ALL-TIME TOP LABS", Vector3.new(6, 7 + (G.size - 5) * 1.15, -46), G.size, Color3.fromRGB(60, 90, 150))
	local ok, store = pcall(function()
		return DataStoreService:GetOrderedDataStore(G.storeName)
	end)
	if not ok then
		globalLines[1].Text = "Shows up in the live game 🌍"
		return
	end
	task.wait(10) -- let the first players' data load before the first write/read
	while true do
		-- write everyone here (lifetime earnings only ever go up)
		for _, p in Players:GetPlayers() do
			local data = S.DataService.get(p)
			if data and S.DataService.isReady(p) and not p:GetAttribute("SavingOff") then
				pcall(function()
					(store :: OrderedDataStore):SetAsync(tostring(p.UserId), math.floor(data.earned))
				end)
			end
		end
		local okRead, pages = pcall(function()
			return (store :: OrderedDataStore):GetSortedAsync(false, G.size)
		end)
		if okRead and pages then
			local rows = (pages :: DataStorePages):GetCurrentPage()
			for i, line in globalLines do
				local row = rows[i]
				line.Text = if row then `{i}. {nameOf(tonumber(row.key) or 0)}  💰{Format.abbrev(row.value)}` else "—"
			end
		else
			globalLines[1].Text = "Shows up in the live game 🌍"
		end
		task.wait(G.refresh)
	end
end

local function buildBoard()
	local world = Workspace:WaitForChild("World")
	local pos = Vector3.new(-22, 7, -46)
	local board = Instance.new("Part")
	board.Name = "TopLabsBoard"
	board.Anchored = true
	board.Size = Vector3.new(20, 13, 1)
	board.CFrame = CFrame.lookAt(pos, pos + Vector3.new(0, 0, 1))
	board.Color = Color3.fromRGB(90, 60, 140)
	board.Material = Enum.Material.SmoothPlastic
	board.Parent = world
	frameBoard(board, Color3.fromRGB(255, 205, 90))
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 25
	gui.LightInfluence = 0
	gui.Parent = board
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = gui
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 12)
	pad.PaddingLeft = UDim.new(0, 12)
	pad.PaddingRight = UDim.new(0, 12)
	pad.Parent = gui
	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, 0, 0, 60)
	title.BackgroundTransparency = 1
	title.Text = "🏆 TOP LABS"
	title.TextScaled = true
	title.Font = Enum.Font.FredokaOne
	title.TextColor3 = Color3.fromRGB(255, 225, 120)
	title.LayoutOrder = 0
	title.Parent = gui
	for i = 1, 5 do
		local line = Instance.new("TextLabel")
		line.Size = UDim2.new(1, 0, 0, 48)
		line.BackgroundColor3 = Color3.fromRGB(255, 245, 255)
		line.Text = ""
		line.TextScaled = true
		line.Font = Enum.Font.FredokaOne
		line.TextColor3 = Color3.fromRGB(80, 50, 120)
		line.LayoutOrder = i
		line.Parent = gui
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 8)
		c.Parent = line
		table.insert(lines, line)
	end
end

function LeaderboardService.setupPlayer(player: Player)
	local ls = player:FindFirstChild("leaderstats")
	local data = S.DataService.get(player)
	if not ls or not data or ls:FindFirstChild("Steals") then
		return
	end
	local v = Instance.new("IntValue")
	v.Name = "Steals"
	v.Value = data.stats.steals
	v.Parent = ls
end

local function refresh()
	local rows = {}
	for _, p in Players:GetPlayers() do
		local data = S.DataService.get(p)
		if data and S.DataService.isReady(p) then
			table.insert(rows, { p = p, income = S.EconomyService.incomePerSecond(p), steals = data.stats.steals })
			local ls = p:FindFirstChild("leaderstats")
			local sv = ls and ls:FindFirstChild("Steals")
			if sv then
				(sv :: IntValue).Value = data.stats.steals
			end
		end
	end
	table.sort(rows, function(a, b)
		return a.income > b.income
	end)
	for i, line in lines do
		local r = rows[i]
		local vip = r and S.MonetizationService.owns(r.p, "VIP")
		line.Text = if r then `{MEDALS[i]} {if vip then "⭐" else ""}{r.p.DisplayName}  💰{Format.rate(r.income)}/s  🦹{r.steals}` else "—"
	end
end

function LeaderboardService.start()
	buildBoard()
	task.spawn(globalLoop)
	task.spawn(function()
		while true do
			refresh()
			task.wait(3)
		end
	end)
end

return LeaderboardService
