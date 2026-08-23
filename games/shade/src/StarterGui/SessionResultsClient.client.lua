--!strict
-- StarterGui.SessionResultsClient
-- Listens for SessionEvent from the server and displays a results screen.
-- Shows survivors, downed stats, and total batteries used for 15 seconds.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local sessionEvent = ReplicatedStorage:WaitForChild("SessionEvent")

-- ======================== UI Creation ========================
-- Clean up any old SessionResultsGui instances from previous respawns
local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
for _, child in ipairs(playerGui:GetChildren()) do
	if child.Name == "SessionResultsGui" then
		child:Destroy()
	end
end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "SessionResultsGui"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
screenGui.Enabled = false
screenGui.Parent = playerGui

-- Full-screen dark background
local bg = Instance.new("Frame")
bg.Size = UDim2.fromScale(1, 1)
bg.BackgroundColor3 = Color3.fromRGB(10, 10, 15)
bg.BackgroundTransparency = 0.1
bg.BorderSizePixel = 0
bg.Parent = screenGui

-- Centered panel
local panel = Instance.new("Frame")
panel.Size = UDim2.fromOffset(500, 400)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.BackgroundColor3 = Color3.fromRGB(25, 25, 35)
panel.BorderSizePixel = 0
panel.Parent = bg

local panelCorner = Instance.new("UICorner")
panelCorner.CornerRadius = UDim.new(0, 12)
panelCorner.Parent = panel

-- Title
local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, 0, 0, 50)
title.Position = UDim2.fromOffset(0, 20)
title.BackgroundTransparency = 1
title.Text = "Gryning"
title.TextColor3 = Color3.fromRGB(255, 220, 130)
title.TextScaled = true
title.Font = Enum.Font.GothamBold
title.Parent = panel

local titlePadding = Instance.new("UIPadding")
titlePadding.PaddingLeft = UDim.new(0, 20)
titlePadding.PaddingRight = UDim.new(0, 20)
titlePadding.Parent = title

-- Subtitle
local subtitle = Instance.new("TextLabel")
subtitle.Size = UDim2.new(1, 0, 0, 25)
subtitle.Position = UDim2.fromOffset(0, 70)
subtitle.BackgroundTransparency = 1
subtitle.Text = "Natten ar over"
subtitle.TextColor3 = Color3.fromRGB(180, 180, 190)
subtitle.TextScaled = true
subtitle.Font = Enum.Font.Gotham
subtitle.Parent = panel

local subtitlePadding = Instance.new("UIPadding")
subtitlePadding.PaddingLeft = UDim.new(0, 20)
subtitlePadding.PaddingRight = UDim.new(0, 20)
subtitlePadding.Parent = subtitle

-- Scrollable content area
local scroll = Instance.new("ScrollingFrame")
scroll.Size = UDim2.new(1, -40, 1, -120)
scroll.Position = UDim2.fromOffset(20, 105)
scroll.BackgroundTransparency = 1
scroll.BorderSizePixel = 0
scroll.ScrollBarThickness = 4
scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
scroll.Parent = panel

local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0, 12)
layout.Parent = scroll

-- Countdown text at bottom
local countdown = Instance.new("TextLabel")
countdown.Size = UDim2.new(1, 0, 0, 30)
countdown.Position = UDim2.fromOffset(0, 365)
countdown.BackgroundTransparency = 1
countdown.Text = ""
countdown.TextColor3 = Color3.fromRGB(150, 150, 160)
countdown.TextScaled = true
countdown.Font = Enum.Font.Gotham
countdown.Parent = panel

local countdownPadding = Instance.new("UIPadding")
countdownPadding.PaddingLeft = UDim.new(0, 20)
countdownPadding.PaddingRight = UDim.new(0, 20)
countdownPadding.Parent = countdown

-- ======================== Helper: create section header ========================
local function createHeader(text: string, color: Color3)
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 0, 28)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextColor3 = color
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.LayoutOrder = 0
	label.Parent = scroll
	return label
end

-- ======================== Helper: create stat line ========================
local function createLine(text: string, color: Color3)
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 0, 22)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextColor3 = color
	label.TextScaled = true
	label.Font = Enum.Font.Gotham
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Parent = scroll
	return label
end

-- ======================== Show results ========================
local countdownThread: thread? = nil

local function showResults(stats: any)
	-- Clear previous content
	for _, child in scroll:GetChildren() do
		if child:IsA("TextLabel") then
			child:Destroy()
		end
	end

	-- Survivors section
	local survivors = stats.survivors or {}
	createHeader("Overlevare (" .. #survivors .. ")", Color3.fromRGB(80, 220, 100))
	if #survivors == 0 then
		createLine("  Ingen overlevde...", Color3.fromRGB(180, 180, 180))
	else
		for _, name in survivors do
			createLine("  " .. tostring(name), Color3.fromRGB(120, 240, 140))
		end
	end

	-- Downed stats section
	local downedStats = stats.downedStats or {}
	createHeader("Nedslagna", Color3.fromRGB(220, 80, 80))
	if #downedStats == 0 then
		createLine("  Ingen blev nedslagen", Color3.fromRGB(180, 180, 180))
	else
		for _, entry in downedStats do
			createLine("  " .. tostring(entry.name) .. " — " .. tostring(entry.downs) .. " gang(er)", Color3.fromRGB(240, 120, 120))
		end
	end

	-- Batteries used
	createHeader("Batterier anvanda", Color3.fromRGB(240, 200, 80))
	createLine("  Totalt: " .. tostring(stats.totalBatteriesUsed or 0), Color3.fromRGB(255, 220, 100))

	-- Show the GUI
	screenGui.Enabled = true

	-- Countdown timer
	local duration = stats.resultsDuration or 15
	if countdownThread then
		task.cancel(countdownThread)
	end
	countdownThread = task.spawn(function()
		for i = duration, 1, -1 do
			countdown.Text = "Nasta session om " .. tostring(i) .. " sekunder..."
			task.wait(1)
		end
	end)
end

-- ======================== Hide results ========================
local function hideResults()
	screenGui.Enabled = false
	if countdownThread then
		task.cancel(countdownThread)
		countdownThread = nil
	end
end

-- ======================== Event handlers ========================
sessionEvent.OnClientEvent:Connect(function(action: string, stats: any?)
	if action == "results" and stats then
		showResults(stats)
	elseif action == "newSession" then
		hideResults()
	end
end)

print("[SessionResultsClient] Initialized — results UI ready.")
