--!strict
-- StarterPlayerScripts.BatteryClient
-- Client-side battery UI — display ONLY.
-- All battery logic is server-authoritative; this script just renders the bar.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local batteryEvent = ReplicatedStorage:WaitForChild("BatteryUpdate") :: RemoteEvent

-- ======================== Build the UI ========================
local playerGui = player:WaitForChild("PlayerGui")

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "BatteryUI"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
screenGui.Parent = playerGui

-- Outer container — bottom-right corner
local barContainer = Instance.new("Frame")
barContainer.Name = "BarContainer"
barContainer.Size = UDim2.new(0, 200, 0, 24)
barContainer.Position = UDim2.new(1, -230, 1, -50)
barContainer.BackgroundColor3 = Color3.fromRGB(15, 15, 15)
barContainer.BorderSizePixel = 0
barContainer.Parent = screenGui

local containerCorner = Instance.new("UICorner")
containerCorner.CornerRadius = UDim.new(0, 4)
containerCorner.Parent = barContainer

-- Inner fill bar — shrinks proportionally with battery
local fillFrame = Instance.new("Frame")
fillFrame.Name = "Fill"
fillFrame.Size = UDim2.new(1, -6, 1, -6)
fillFrame.Position = UDim2.new(0, 3, 0, 3)
fillFrame.BackgroundColor3 = Color3.fromRGB(80, 255, 80)
fillFrame.BorderSizePixel = 0
fillFrame.Parent = barContainer

local fillCorner = Instance.new("UICorner")
fillCorner.CornerRadius = UDim.new(0, 3)
fillCorner.Parent = fillFrame

-- ======================== Battery inventory count UI ========================
-- Positioned below the battery bar (bar is at Y offset -50, height 24)
local countContainer = Instance.new("Frame")
countContainer.Name = "CountContainer"
countContainer.Size = UDim2.new(0, 200, 0, 24)
countContainer.Position = UDim2.new(1, -230, 1, -80)
countContainer.BackgroundColor3 = Color3.fromRGB(15, 15, 15)
countContainer.BorderSizePixel = 0
countContainer.Parent = screenGui

local countCorner = Instance.new("UICorner")
countCorner.CornerRadius = UDim.new(0, 4)
countCorner.Parent = countContainer

local countLabel = Instance.new("TextLabel")
countLabel.Name = "CountLabel"
countLabel.Size = UDim2.new(1, 0, 1, 0)
countLabel.BackgroundTransparency = 1
countLabel.TextColor3 = Color3.fromRGB(200, 200, 200)
countLabel.Font = Enum.Font.GothamBold
countLabel.TextSize = 14
countLabel.Text = "Batteries: 0/3"
countLabel.Parent = countContainer

-- ======================== Lantern battery bar update handler ========================
batteryEvent.OnClientEvent:Connect(function(proportion: number)
	proportion = math.clamp(proportion, 0, 1)

	-- Scale the fill bar
	fillFrame.Size = UDim2.new(proportion, -6, 1, -6)

	-- Color: green → yellow → red as battery depletes
	if proportion > 0.5 then
		fillFrame.BackgroundColor3 = Color3.fromRGB(80, 255, 80)
	elseif proportion > 0.2 then
		fillFrame.BackgroundColor3 = Color3.fromRGB(255, 200, 50)
	else
		fillFrame.BackgroundColor3 = Color3.fromRGB(255, 60, 60)
	end
end)

-- ======================== Inventory count update handler ========================
local inventoryEvent = ReplicatedStorage:WaitForChild("BatteryInventoryUpdate") :: RemoteEvent
inventoryEvent.OnClientEvent:Connect(function(count: number, max: number?)
	local cap = max or 3
	countLabel.Text = string.format("Batteries: %d/%d", count, cap)
	if count >= cap then
		countLabel.TextColor3 = Color3.fromRGB(80, 255, 80)
	elseif count >= 1 then
		countLabel.TextColor3 = Color3.fromRGB(255, 200, 50)
	else
		countLabel.TextColor3 = Color3.fromRGB(255, 60, 60)
	end
end)

-- ======================== R key to use battery ========================
local useBatteryEvent = ReplicatedStorage:WaitForChild("UseBatteryRequest") :: RemoteEvent
UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if gameProcessed then
		return
	end
	if input.KeyCode == Enum.KeyCode.R then
		useBatteryEvent:FireServer()
	end
end)
