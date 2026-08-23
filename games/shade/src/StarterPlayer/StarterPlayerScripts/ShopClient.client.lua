--[[
	Nightfall Hollow — hub shop UI (client, system #9 front-end).
	Rojo: ShopClient.client.lua -> LocalScript in StarterPlayer/StarterPlayerScripts.

	A "Butik" button opens a panel listing the upgrades with live Ember balance.
	All purchasing is server-validated via the existing RemoteFunctions
	(NightfallGetShop / NightfallBuyUpgrade); this script only draws and calls.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local getShop = ReplicatedStorage:WaitForChild("NightfallGetShop")
local buyUpgrade = ReplicatedStorage:WaitForChild("NightfallBuyUpgrade")

-- ---------- GUI scaffold ----------
local gui = Instance.new("ScreenGui")
gui.Name = "NightfallShop"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = playerGui

local openBtn = Instance.new("TextButton")
openBtn.Size = UDim2.fromOffset(120, 44)
openBtn.Position = UDim2.new(0, 16, 1, -76) -- bottom-left, clear of the battery HUD
openBtn.BackgroundColor3 = Color3.fromRGB(40, 40, 55)
openBtn.TextColor3 = Color3.fromRGB(255, 210, 90)
openBtn.Font = Enum.Font.GothamBold
openBtn.TextSize = 18
openBtn.Text = "Butik"
openBtn.Parent = gui
local oc = Instance.new("UICorner")
oc.CornerRadius = UDim.new(0, 8)
oc.Parent = openBtn

local panel = Instance.new("Frame")
panel.Size = UDim2.fromOffset(360, 340)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.BackgroundColor3 = Color3.fromRGB(22, 22, 32)
panel.Visible = false
panel.Parent = gui
local pcorner = Instance.new("UICorner")
pcorner.CornerRadius = UDim.new(0, 12)
pcorner.Parent = panel
local pad = Instance.new("UIPadding")
pad.PaddingTop = UDim.new(0, 14)
pad.PaddingBottom = UDim.new(0, 14)
pad.PaddingLeft = UDim.new(0, 14)
pad.PaddingRight = UDim.new(0, 14)
pad.Parent = panel
local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0, 10)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = panel

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, 0, 0, 28)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 22
title.TextColor3 = Color3.fromRGB(255, 210, 90)
title.Text = "BUTIK"
title.LayoutOrder = 1
title.Parent = panel

local emberLbl = Instance.new("TextLabel")
emberLbl.Size = UDim2.new(1, 0, 0, 22)
emberLbl.BackgroundTransparency = 1
emberLbl.Font = Enum.Font.Gotham
emberLbl.TextSize = 16
emberLbl.TextColor3 = Color3.fromRGB(230, 230, 230)
emberLbl.Text = "Ember: 0"
emberLbl.LayoutOrder = 2
emberLbl.Parent = panel

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(1, 0, 0, 28)
closeBtn.BackgroundColor3 = Color3.fromRGB(60, 40, 40)
closeBtn.TextColor3 = Color3.fromRGB(240, 240, 240)
closeBtn.Font = Enum.Font.Gotham
closeBtn.TextSize = 14
closeBtn.Text = "Stäng"
closeBtn.LayoutOrder = 999
closeBtn.Parent = panel
local cc = Instance.new("UICorner")
cc.CornerRadius = UDim.new(0, 6)
cc.Parent = closeBtn

-- ---------- Rows ----------
local rowsById = {}

local function applyState(id, def, owned, ember)
	local row = rowsById[id]
	if not row then
		return
	end
	if owned then
		row.btn.Text = "Ägd"
		row.btn.AutoButtonColor = false
		row.btn.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
	else
		row.btn.Text = "Köp (" .. tostring(def.cost) .. ")"
		row.btn.AutoButtonColor = true
		local afford = ember >= def.cost
		row.btn.BackgroundColor3 = afford and Color3.fromRGB(50, 100, 55)
			or Color3.fromRGB(90, 55, 55)
	end
end

local function refresh()
	local ok, data = pcall(function()
		return getShop:InvokeServer()
	end)
	if not ok or type(data) ~= "table" then
		return
	end
	emberLbl.Text = "Ember: " .. tostring(data.ember or 0)
	for id, def in pairs(data.catalog or {}) do
		applyState(id, def, data.owned and data.owned[id], data.ember or 0)
	end
end

local initial = getShop:InvokeServer()
local order = 3
for id, def in pairs(initial.catalog or {}) do
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, 0, 0, 44)
	row.BackgroundColor3 = Color3.fromRGB(33, 33, 46)
	row.LayoutOrder = order
	row.Parent = panel
	local rc = Instance.new("UICorner")
	rc.CornerRadius = UDim.new(0, 8)
	rc.Parent = row

	local nm = Instance.new("TextLabel")
	nm.Size = UDim2.new(0.55, -8, 1, 0)
	nm.Position = UDim2.fromOffset(10, 0)
	nm.BackgroundTransparency = 1
	nm.Font = Enum.Font.Gotham
	nm.TextSize = 15
	nm.TextXAlignment = Enum.TextXAlignment.Left
	nm.TextColor3 = Color3.fromRGB(240, 240, 240)
	nm.Text = tostring(def.name)
	nm.Parent = row

	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(0.4, -10, 0, 32)
	btn.Position = UDim2.new(0.6, 0, 0.5, -16)
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 14
	btn.TextColor3 = Color3.fromRGB(255, 255, 255)
	btn.BackgroundColor3 = Color3.fromRGB(50, 100, 55)
	btn.Text = "Köp"
	btn.Parent = row
	local bc = Instance.new("UICorner")
	bc.CornerRadius = UDim.new(0, 6)
	bc.Parent = btn

	local buyingId = id
	btn.Activated:Connect(function()
		buyUpgrade:InvokeServer(buyingId)
		refresh()
	end)

	rowsById[id] = { btn = btn }
	order += 1
end

local function toggle()
	panel.Visible = not panel.Visible
	if panel.Visible then
		refresh()
	end
end

openBtn.Activated:Connect(toggle)

-- Also open/close with the B key.
UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then
		return
	end
	if input.KeyCode == Enum.KeyCode.B then
		toggle()
	end
end)
closeBtn.Activated:Connect(function()
	panel.Visible = false
end)

-- Keep the balance current while open (leaderstat drives it live).
local stats = player:FindFirstChild("leaderstats")
if stats then
	local ember = stats:FindFirstChild("Ember")
	if ember then
		ember.Changed:Connect(function()
			if panel.Visible then
				refresh()
			end
		end)
	end
end

refresh()
print("[Shop] Nightfall Hollow shop UI online (client).")
