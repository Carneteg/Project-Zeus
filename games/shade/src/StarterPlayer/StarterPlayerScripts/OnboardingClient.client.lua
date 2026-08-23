--[[
	Nightfall Hollow — onboarding / how-to-play (client).
	Rojo: OnboardingClient.client.lua -> LocalScript in StarterPlayerScripts.

	Shows a short "how to play" panel when you join so new players (and your
	daughter's friends) know the rules at a glance, plus a small "?" button in the
	top-right to bring it back any time. Dismiss with the button, Enter, or a
	click. Pure client UI — reads and changes nothing on the server.
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local RULES = {
	"Stay in the LIGHT. In the dark, the Shade hunts you.",
	"Keep your lantern charged — press R to use a battery.",
	"Barricade windows & doors (hold the prompt) to keep it out.",
	"If it breaks in, CLOSE interior doors to slow it down.",
	"Light a room's lamp (hold the prompt) to make a safe room.",
	"Revive downed friends — hold E next to them.",
	"Stick together: the Shade preys on whoever is most alone.",
	"Survive all 5 nights to win. Spend Ember in the Shop (B).",
}

-- ---------- GUI ----------
local gui = Instance.new("ScreenGui")
gui.Name = "NightfallOnboarding"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 200
gui.Parent = playerGui

-- "?" reopen button (top-right, clear of the HUD)
local helpBtn = Instance.new("TextButton")
helpBtn.Size = UDim2.fromOffset(40, 40)
helpBtn.Position = UDim2.new(1, -52, 0, 10)
helpBtn.BackgroundColor3 = Color3.fromRGB(40, 40, 55)
helpBtn.TextColor3 = Color3.fromRGB(255, 210, 90)
helpBtn.Font = Enum.Font.GothamBlack
helpBtn.TextSize = 22
helpBtn.Text = "?"
helpBtn.Parent = gui
local hbc = Instance.new("UICorner")
hbc.CornerRadius = UDim.new(0, 20)
hbc.Parent = helpBtn

-- Dim backdrop
local backdrop = Instance.new("TextButton")
backdrop.Size = UDim2.fromScale(1, 1)
backdrop.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
backdrop.BackgroundTransparency = 0.35
backdrop.AutoButtonColor = false
backdrop.Text = ""
backdrop.Visible = false
backdrop.Parent = gui

local panel = Instance.new("Frame")
panel.Size = UDim2.fromOffset(520, 440)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.BackgroundColor3 = Color3.fromRGB(20, 20, 30)
panel.Parent = backdrop
local pc = Instance.new("UICorner")
pc.CornerRadius = UDim.new(0, 14)
pc.Parent = panel
local pad = Instance.new("UIPadding")
pad.PaddingTop = UDim.new(0, 18)
pad.PaddingBottom = UDim.new(0, 18)
pad.PaddingLeft = UDim.new(0, 22)
pad.PaddingRight = UDim.new(0, 22)
pad.Parent = panel
local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0, 10)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = panel

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, 0, 0, 34)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBlack
title.TextSize = 28
title.TextColor3 = Color3.fromRGB(255, 210, 90)
title.Text = "NIGHTFALL HOLLOW"
title.LayoutOrder = 1
title.Parent = panel

local tagline = Instance.new("TextLabel")
tagline.Size = UDim2.new(1, 0, 0, 22)
tagline.BackgroundTransparency = 1
tagline.Font = Enum.Font.GothamBold
tagline.TextSize = 16
tagline.TextColor3 = Color3.fromRGB(200, 200, 210)
tagline.Text = "Hold the house. Survive the Shade."
tagline.LayoutOrder = 2
tagline.Parent = panel

for i, line in ipairs(RULES) do
	local row = Instance.new("TextLabel")
	row.Size = UDim2.new(1, 0, 0, 26)
	row.BackgroundTransparency = 1
	row.Font = Enum.Font.Gotham
	row.TextSize = 15
	row.TextXAlignment = Enum.TextXAlignment.Left
	row.TextColor3 = Color3.fromRGB(232, 232, 235)
	row.Text = "•  " .. line
	row.LayoutOrder = 2 + i
	row.Parent = panel
end

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(1, 0, 0, 40)
closeBtn.BackgroundColor3 = Color3.fromRGB(50, 100, 55)
closeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 18
closeBtn.Text = "Got it — good luck"
closeBtn.LayoutOrder = 100
closeBtn.Parent = panel
local cbc = Instance.new("UICorner")
cbc.CornerRadius = UDim.new(0, 8)
cbc.Parent = closeBtn

-- ---------- Open / close ----------
local function setOpen(open: boolean)
	backdrop.Visible = open
end

closeBtn.Activated:Connect(function()
	setOpen(false)
end)
backdrop.Activated:Connect(function()
	setOpen(false)
end)
helpBtn.Activated:Connect(function()
	setOpen(true)
end)

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then
		return
	end
	if backdrop.Visible and input.KeyCode == Enum.KeyCode.Return then
		setOpen(false)
	end
end)

-- Show once shortly after joining.
task.wait(1.5)
setOpen(true)

print("[Onboarding] How-to-play ready (client).")
