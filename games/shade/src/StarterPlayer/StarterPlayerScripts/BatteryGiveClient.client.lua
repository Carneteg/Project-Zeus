--!strict
-- StarterPlayerScripts.BatteryGiveClient
-- Client-side battery giving system: F key to give, confirmation GUI to receive.
-- Works even during darkness lock (uses custom GUI, not ProximityPrompts).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local giveBatteryEvent = ReplicatedStorage:WaitForChild("GiveBatteryRequest") :: RemoteEvent
local batteryGivePromptEvent = ReplicatedStorage:WaitForChild("BatteryGivePrompt") :: RemoteEvent
local batteryGiveResponseEvent = ReplicatedStorage:WaitForChild("BatteryGiveResponse") :: RemoteEvent

local GIVE_RANGE = 10 -- studs, must match server

-- ======================== Helper functions ========================
local function getHRP(p: Player): BasePart?
	local char = p.Character
	if not char then return nil end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") then return hrp end
	return nil
end

-- ======================== Notification GUI ========================
local playerGui = player:WaitForChild("PlayerGui")

local notifGui = Instance.new("ScreenGui")
notifGui.Name = "BatteryGiveNotif"
notifGui.ResetOnSpawn = false
notifGui.DisplayOrder = 200
notifGui.Parent = playerGui

local notifLabel = Instance.new("TextLabel")
notifLabel.Size = UDim2.new(0, 400, 0, 40)
notifLabel.Position = UDim2.new(0.5, -200, 0.85, 0)
notifLabel.BackgroundColor3 = Color3.fromRGB(30, 30, 35)
notifLabel.BackgroundTransparency = 0.2
notifLabel.TextColor3 = Color3.fromRGB(255, 220, 150)
notifLabel.Font = Enum.Font.Gotham
notifLabel.TextSize = 14
notifLabel.Text = ""
notifLabel.Visible = false
notifLabel.Parent = notifGui

local notifTimeout = 0

local function showNotification(text: string, duration: number)
	notifLabel.Text = text
	notifLabel.Visible = true
	notifTimeout = os.clock() + duration
end

-- ======================== Giving: F key + nearest teammate ========================
local function findNearestTeammate(): Player?
	local myHrp = getHRP(player)
	if not myHrp then return nil end

	local nearest = nil
	local nearestDist = GIVE_RANGE

	for _, otherPlayer in Players:GetPlayers() do
		if otherPlayer ~= player then
			local otherHrp = getHRP(otherPlayer)
			if otherHrp then
				local dist = (myHrp.Position - otherHrp.Position).Magnitude
				if dist <= nearestDist then
					nearest = otherPlayer
					nearestDist = dist
				end
			end
		end
	end

	return nearest
end

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then return end
	if input.KeyCode == Enum.KeyCode.F then
		local target = findNearestTeammate()
		if target then
			giveBatteryEvent:FireServer(target)
			showNotification(string.format("Battery offer sent to %s", target.Name), 3)
		else
			showNotification("No teammate nearby to give battery to", 3)
		end
	end
end)

-- ======================== Receiving: Confirmation GUI ========================
local confirmGui = Instance.new("ScreenGui")
confirmGui.Name = "BatteryGiveConfirm"
confirmGui.ResetOnSpawn = false
confirmGui.IgnoreGuiInset = true
confirmGui.DisplayOrder = 200 -- Above darkness vignette (100)
confirmGui.Parent = playerGui

local bgFrame = Instance.new("Frame")
bgFrame.Size = UDim2.new(0, 400, 0, 150)
bgFrame.Position = UDim2.new(0.5, -200, 0.5, -75)
bgFrame.BackgroundColor3 = Color3.fromRGB(30, 30, 35)
bgFrame.BackgroundTransparency = 0.1
bgFrame.BorderSizePixel = 2
bgFrame.BorderColor3 = Color3.fromRGB(255, 200, 120)
bgFrame.Visible = false
bgFrame.Parent = confirmGui

local titleLabel = Instance.new("TextLabel")
titleLabel.Size = UDim2.new(1, -20, 0, 40)
titleLabel.Position = UDim2.new(0, 10, 0, 10)
titleLabel.BackgroundTransparency = 1
titleLabel.TextColor3 = Color3.fromRGB(255, 220, 150)
titleLabel.Font = Enum.Font.GothamBold
titleLabel.TextSize = 18
titleLabel.Text = "Battery Offer"
titleLabel.Parent = bgFrame

local descLabel = Instance.new("TextLabel")
descLabel.Size = UDim2.new(1, -20, 0, 40)
descLabel.Position = UDim2.new(0, 10, 0, 50)
descLabel.BackgroundTransparency = 1
descLabel.TextColor3 = Color3.fromRGB(200, 200, 200)
descLabel.Font = Enum.Font.Gotham
descLabel.TextSize = 16
descLabel.Text = ""
descLabel.Parent = bgFrame

local acceptBtn = Instance.new("TextButton")
acceptBtn.Size = UDim2.new(0.45, 0, 0, 40)
acceptBtn.Position = UDim2.new(0.025, 0, 1, -50)
acceptBtn.BackgroundColor3 = Color3.fromRGB(60, 140, 60)
acceptBtn.TextColor3 = Color3.new(1, 1, 1)
acceptBtn.Font = Enum.Font.GothamBold
acceptBtn.TextSize = 16
acceptBtn.Text = "Accept (Y)"
acceptBtn.Parent = bgFrame

local declineBtn = Instance.new("TextButton")
declineBtn.Size = UDim2.new(0.45, 0, 0, 40)
declineBtn.Position = UDim2.new(0.525, 0, 1, -50)
declineBtn.BackgroundColor3 = Color3.fromRGB(140, 60, 60)
declineBtn.TextColor3 = Color3.new(1, 1, 1)
declineBtn.Font = Enum.Font.GothamBold
declineBtn.TextSize = 16
declineBtn.Text = "Decline (N)"
declineBtn.Parent = bgFrame

local confirmTimeout = 0

local function hideConfirm(accepted: boolean)
	if not bgFrame.Visible then return end
	bgFrame.Visible = false
	batteryGiveResponseEvent:FireServer(accepted)
end

local function showConfirm(giverName: string)
	descLabel.Text = string.format("%s wants to give you a battery", giverName)
	bgFrame.Visible = true
	confirmTimeout = os.clock() + 10
end

acceptBtn.MouseButton1Click:Connect(function()
	hideConfirm(true)
end)

declineBtn.MouseButton1Click:Connect(function()
	hideConfirm(false)
end)

-- Y/N key shortcuts for confirmation
UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if not bgFrame.Visible then return end
	if gameProcessed then return end
	if input.KeyCode == Enum.KeyCode.Y then
		hideConfirm(true)
	elseif input.KeyCode == Enum.KeyCode.N then
		hideConfirm(false)
	end
end)

-- Auto-timeout for confirmation + notification
RunService.Heartbeat:Connect(function()
	if bgFrame.Visible and os.clock() > confirmTimeout then
		hideConfirm(false)
	end
	if notifLabel.Visible and os.clock() > notifTimeout then
		notifLabel.Visible = false
	end
end)

-- Listen for prompt from server
batteryGivePromptEvent.OnClientEvent:Connect(function(giverName: string)
	showConfirm(giverName)
end)

print("[BatteryGiveClient] Initialized — battery giving system ready.")