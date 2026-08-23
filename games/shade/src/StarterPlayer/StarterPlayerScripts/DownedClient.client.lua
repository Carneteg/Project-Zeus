--!strict
-- StarterPlayer.StarterPlayerScripts.DownedClient
-- Client-side handling for downed mechanic: rescue UI, E key hold, downed sound.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local downedEvent = ReplicatedStorage:WaitForChild("DownedEvent")
local rescueRequest = ReplicatedStorage:WaitForChild("RescueRequest")

local DOWNED_SOUND_ID = "rbxassetid://139827752459348"
local RESCUE_RANGE = 6
local RESCUE_HOLD_TIME = 5

-- Track downed player names
local downedNames: { [string]: boolean } = {}

-- ======================== UI Creation ========================
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "DownedUI"
screenGui.ResetOnSpawn = false
screenGui.Parent = player:WaitForChild("PlayerGui")

-- Downed overlay (shown when THIS player is downed)
local downedLabel = Instance.new("TextLabel")
downedLabel.Size = UDim2.new(0, 500, 0, 80)
downedLabel.Position = UDim2.new(0.5, -250, 0.25, 0)
downedLabel.BackgroundTransparency = 0.4
downedLabel.BackgroundColor3 = Color3.new(0, 0, 0)
downedLabel.TextColor3 = Color3.new(1, 0.3, 0.3)
downedLabel.TextScaled = true
downedLabel.Font = Enum.Font.GothamBold
downedLabel.Text = "You are downed!\nWait for rescue or you will respawn in 45s..."
downedLabel.Visible = false
downedLabel.Parent = screenGui

-- Rescue prompt (shown when near a downed player and have light)
local rescueFrame = Instance.new("Frame")
rescueFrame.Size = UDim2.new(0, 300, 0, 80)
rescueFrame.Position = UDim2.new(0.5, -150, 0.75, 0)
rescueFrame.BackgroundTransparency = 0.4
rescueFrame.BackgroundColor3 = Color3.new(0, 0, 0)
rescueFrame.Visible = false
rescueFrame.Parent = screenGui

local rescueLabel = Instance.new("TextLabel")
rescueLabel.Size = UDim2.new(1, 0, 0, 30)
rescueLabel.Position = UDim2.new(0, 0, 0, 5)
rescueLabel.BackgroundTransparency = 1
rescueLabel.TextColor3 = Color3.new(1, 1, 1)
rescueLabel.TextScaled = true
rescueLabel.Font = Enum.Font.GothamBold
rescueLabel.Text = "Hold E to rescue"
rescueLabel.Parent = rescueFrame

local rescueBarBg = Instance.new("Frame")
rescueBarBg.Size = UDim2.new(0, 280, 0, 20)
rescueBarBg.Position = UDim2.new(0.5, -140, 0, 45)
rescueBarBg.BackgroundColor3 = Color3.new(0.2, 0.2, 0.2)
rescueBarBg.BorderSizePixel = 0
rescueBarBg.Parent = rescueFrame

local rescueBar = Instance.new("Frame")
rescueBar.Size = UDim2.new(0, 0, 0, 20)
rescueBar.Position = UDim2.new(0, 0, 0, 0)
rescueBar.BackgroundColor3 = Color3.new(0.2, 0.8, 0.3)
rescueBar.BorderSizePixel = 0
rescueBar.Parent = rescueBarBg

-- ======================== Sound ========================
local function playDownedSound()
	local sound = Instance.new("Sound")
	sound.SoundId = DOWNED_SOUND_ID
	sound.Volume = 1
	sound.Parent = workspace
	sound:Play()
	-- Catch/"pause" sound plays for at most 3 seconds, then is removed (stops playback).
	game:GetService("Debris"):AddItem(sound, 3)
end

-- ======================== Event handling ========================
downedEvent.OnClientEvent:Connect(function(action: string, playerName: string)
	if action == "downed" then
		downedNames[playerName] = true
		playDownedSound()
		if playerName == player.Name then
			downedLabel.Visible = true
		end
	elseif action == "rescued" or action == "respawned" then
		downedNames[playerName] = nil
		if playerName == player.Name then
			downedLabel.Visible = false
		end
	end
end)

-- ======================== Rescue logic ========================

-- Check if local player has light
local function hasLight(): boolean
	local char = player.Character
	if not char then
		return false
	end
	local lantern = char:FindFirstChild("Lantern")
	if not lantern or not lantern:IsA("BasePart") then
		return false
	end
	local light = lantern:FindFirstChildOfClass("PointLight")
	if not light then
		return false
	end
	return light.Brightness > 0.1
end

-- Find nearest downed player within range
local function findNearestDowned(): Player?
	local char = player.Character
	if not char then
		return nil
	end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hrp or not hrp:IsA("BasePart") then
		return nil
	end

	local nearest: Player? = nil
	local nearestDist = RESCUE_RANGE

	for _, otherPlayer in ipairs(Players:GetPlayers()) do
		if otherPlayer ~= player and downedNames[otherPlayer.Name] then
			local otherChar = otherPlayer.Character
			if otherChar then
				local otherHrp = otherChar:FindFirstChild("HumanoidRootPart")
				if otherHrp and otherHrp:IsA("BasePart") then
					local dist = (hrp.Position - otherHrp.Position).Magnitude
					if dist <= nearestDist then
						nearest = otherPlayer
						nearestDist = dist
					end
				end
			end
		end
	end

	return nearest
end

-- E key tracking
local isHoldingE = false
local rescueHoldTime = 0
local rescueCooldown = false

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then
		return
	end
	if input.KeyCode == Enum.KeyCode.E then
		isHoldingE = true
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.E then
		isHoldingE = false
		rescueHoldTime = 0
	end
end)

-- Mobile: a touch "Revive" button drives the same hold, bound only while a
-- rescue is actually available so it isn't cluttering the screen otherwise.
local ContextActionService = game:GetService("ContextActionService")
local isMobile = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local reviveBound = false

local function reviveAction(_, inputState: Enum.UserInputState)
	if inputState == Enum.UserInputState.Begin then
		isHoldingE = true
	elseif inputState == Enum.UserInputState.End or inputState == Enum.UserInputState.Cancel then
		isHoldingE = false
		rescueHoldTime = 0
	end
end

local function setReviveButton(active: boolean)
	if not isMobile or active == reviveBound then
		return
	end
	reviveBound = active
	if active then
		ContextActionService:BindAction("NF_Revive", reviveAction, true, Enum.KeyCode.E)
		ContextActionService:SetTitle("NF_Revive", "Revive")
	else
		ContextActionService:UnbindAction("NF_Revive")
		isHoldingE = false
	end
end

if isMobile then
	rescueLabel.Text = "Hold Revive to rescue"
end

-- Main loop
RunService.Heartbeat:Connect(function(dt)
	-- Don't allow rescue if self is downed
	if player:GetAttribute("Downed") == true then
		rescueFrame.Visible = false
		rescueHoldTime = 0
		setReviveButton(false)
		return
	end

	-- Check if near a downed player and has light
	local nearestDowned = findNearestDowned()
	local canRescue = nearestDowned ~= nil and hasLight()
	setReviveButton(canRescue)

	if canRescue then
		rescueFrame.Visible = true

		if isHoldingE and not rescueCooldown then
			rescueHoldTime = math.min(rescueHoldTime + dt, RESCUE_HOLD_TIME)
			rescueBar.Size = UDim2.new(rescueHoldTime / RESCUE_HOLD_TIME, 0, 0, 20)

			if rescueHoldTime >= RESCUE_HOLD_TIME then
				rescueRequest:FireServer(nearestDowned)
				rescueHoldTime = 0
				rescueBar.Size = UDim2.new(0, 0, 0, 20)
				rescueCooldown = true
				task.delay(1, function()
					rescueCooldown = false
				end)
			end
		else
			rescueBar.Size = UDim2.new(rescueHoldTime / RESCUE_HOLD_TIME, 0, 0, 20)
		end
	else
		rescueFrame.Visible = false
		rescueHoldTime = 0
		rescueBar.Size = UDim2.new(0, 0, 0, 20)
	end
end)

print("[DownedClient] Initialized — downed & rescue UI ready.")
