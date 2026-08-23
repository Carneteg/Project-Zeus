--!strict
-- StarterPlayerScripts.BeamClient
-- Handles Q-key release and "Väntar på hjälp" UI for the beam carrying system.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local beamAction = ReplicatedStorage:FindFirstChild("BeamAction")
local beamUpdate = ReplicatedStorage:FindFirstChild("BeamUpdate")

-- Create UI
local gui = Instance.new("ScreenGui")
gui.Name = "BeamUI"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

local messageLabel = Instance.new("TextLabel")
messageLabel.Name = "WaitingMessage"
messageLabel.Size = UDim2.new(0, 300, 0, 50)
messageLabel.Position = UDim2.new(0.5, -150, 0.8, 0)
messageLabel.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
messageLabel.BackgroundTransparency = 0.3
messageLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
messageLabel.Font = Enum.Font.GothamMedium
messageLabel.TextScaled = true
messageLabel.Text = ""
messageLabel.Visible = false

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 8)
corner.Parent = messageLabel

messageLabel.Parent = gui

-- Track local player holding state
local myUserId = player.UserId
local amHolding = false

-- ProximityPrompt management: disable all prompts while holding beam
local disabledPrompts: {ProximityPrompt} = {}
local descendantConn: RBXScriptConnection? = nil

local function disableAllPrompts()
	disabledPrompts = {}
	for _, desc in game:GetDescendants() do
		if desc:IsA("ProximityPrompt") and desc.Enabled then
			desc.Enabled = false
			table.insert(disabledPrompts, desc)
		end
	end
	descendantConn = game.DescendantAdded:Connect(function(desc)
		if desc:IsA("ProximityPrompt") and desc.Enabled then
			desc.Enabled = false
			table.insert(disabledPrompts, desc)
		end
	end)
end

local function enableAllPrompts()
	if descendantConn then
		descendantConn:Disconnect()
		descendantConn = nil
	end
	for _, prompt in disabledPrompts do
		if prompt and prompt.Parent then
			prompt.Enabled = true
		end
	end
	disabledPrompts = {}
end

-- Update UI from server state
local wasHolding = false

if beamUpdate then
	beamUpdate.OnClientEvent:Connect(function(holderA: number, holderB: number)
		local holdingA = (holderA == myUserId)
		local holdingB = (holderB == myUserId)
		amHolding = holdingA or holdingB

		-- Toggle ProximityPrompts when holding state changes
		if amHolding and not wasHolding then
			disableAllPrompts()
		elseif not amHolding and wasHolding then
			enableAllPrompts()
		end
		wasHolding = amHolding

		if amHolding then
			-- Show "Väntar på hjälp" only if the other end is free
			local otherHeld = holdingA and (holderB ~= 0) or (holderA ~= 0)
			if not otherHeld then
				messageLabel.Text = "Väntar på hjälp"
				messageLabel.Visible = true
			else
				messageLabel.Visible = false
			end
		else
			messageLabel.Visible = false
		end
	end)
end

-- Q key to release
UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then return end
	if input.KeyCode == Enum.KeyCode.Q and amHolding then
		if beamAction then
			beamAction:FireServer()
		end
	end
end)