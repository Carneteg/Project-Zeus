--[[
	Nightfall Hollow — fortification slice (prototype for "Hold the House").
	Rojo: Fortify.server.lua -> Script in ServerScriptService/Shade.

	A single boardable WINDOW near the town square:
	  - It loses HP over the night (the Shade clawing at it).
	  - Walk up and HOLD the prompt ("Barrikadera") to board it back up.
	  - If HP hits 0 it BREACHES (the pane shatters).
	  - Resets to full each new night (SessionReset).

	Self-contained proof of the fortify loop: attack -> board -> repair ->
	breach. Later this becomes real windows/doors on an actual house, damaged by
	the real Shade and repaired with scavenged materials (see HOUSE_DESIGN.md).
]]

local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")

local MAX_HP = 100
local DECAY_PER_SEC = 6 -- the Shade clawing at the window
local BOARD_HOLD = 1.0 -- seconds to hold the prompt
local BOARD_RESTORE = 25 -- HP restored per board
local WINDOW_POS = Vector3.new(14, 5, 0) -- just east of the town square

-- ---------- Build the window ----------
local window = Instance.new("Part")
window.Name = "FortifyWindow"
window.Size = Vector3.new(6, 6, 1)
window.Anchored = true
window.CanCollide = true
window.Position = WINDOW_POS
window.Color = Color3.fromRGB(70, 50, 35)
window.Material = Enum.Material.WoodPlanks
window.Parent = workspace

local pane = Instance.new("Part")
pane.Name = "Pane"
pane.Size = Vector3.new(4.5, 4.5, 0.4)
pane.Anchored = true
pane.CanCollide = false
pane.Position = WINDOW_POS
pane.Color = Color3.fromRGB(120, 170, 190)
pane.Transparency = 0.55
pane.Material = Enum.Material.Glass
pane.Parent = window

window:SetAttribute("HP", MAX_HP)
window:SetAttribute("Breached", false)

-- ---------- HP billboard ----------
local bb = Instance.new("BillboardGui")
bb.Size = UDim2.fromOffset(170, 34)
bb.StudsOffset = Vector3.new(0, 4.5, 0)
bb.AlwaysOnTop = true
bb.Parent = window

local bg = Instance.new("Frame")
bg.Size = UDim2.fromScale(1, 1)
bg.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
bg.BackgroundTransparency = 0.25
bg.BorderSizePixel = 0
bg.Parent = bb

local bar = Instance.new("Frame")
bar.Size = UDim2.fromScale(1, 1)
bar.BackgroundColor3 = Color3.fromRGB(80, 200, 90)
bar.BorderSizePixel = 0
bar.Parent = bg

local lbl = Instance.new("TextLabel")
lbl.Size = UDim2.fromScale(1, 1)
lbl.BackgroundTransparency = 1
lbl.Font = Enum.Font.GothamBold
lbl.TextSize = 16
lbl.TextColor3 = Color3.new(1, 1, 1)
lbl.Text = "Fönster 100"
lbl.Parent = bg

-- ---------- Prompt to board ----------
local prompt = Instance.new("ProximityPrompt")
prompt.ActionText = "Barrikadera"
prompt.ObjectText = "Fönster"
prompt.HoldDuration = BOARD_HOLD
prompt.MaxActivationDistance = 12
prompt.RequiresLineOfSight = false
prompt.Parent = window

-- ---------- HP logic ----------
local function setHP(hp)
	hp = math.clamp(hp, 0, MAX_HP)
	window:SetAttribute("HP", hp)

	local frac = hp / MAX_HP
	bar.Size = UDim2.fromScale(frac, 1)
	bar.BackgroundColor3 = Color3.fromRGB(
		math.floor(220 * (1 - frac) + 80 * frac),
		math.floor(60 * (1 - frac) + 200 * frac),
		70
	)
	lbl.Text = ("Fönster %d"):format(hp)

	if hp <= 0 and window:GetAttribute("Breached") ~= true then
		window:SetAttribute("Breached", true)
		pane.Transparency = 1
		window.Color = Color3.fromRGB(120, 30, 30)
		lbl.Text = "KROSSAT!"
		print("[Fortify] Fönstret krossades — Skuggan är inne!")
	elseif hp > 0 and window:GetAttribute("Breached") == true then
		window:SetAttribute("Breached", false)
		pane.Transparency = 0.55
		window.Color = Color3.fromRGB(70, 50, 35)
	end
end

prompt.Triggered:Connect(function(player)
	setHP(window:GetAttribute("HP") + BOARD_RESTORE)
	print(
		("[Fortify] %s barrikaderade fönstret (+%d, nu %d)"):format(
			player.Name,
			BOARD_RESTORE,
			window:GetAttribute("HP")
		)
	)
end)

-- Decay over time (the Shade clawing at it).
task.spawn(function()
	while true do
		task.wait(0.5)
		local hp = window:GetAttribute("HP")
		if hp > 0 then
			setHP(hp - DECAY_PER_SEC * 0.5)
		end
	end
end)

-- Reset to full each new night.
local sessionReset = ServerScriptService:FindFirstChild("SessionReset")
if sessionReset then
	sessionReset.Event:Connect(function()
		setHP(MAX_HP)
	end)
end

setHP(MAX_HP)
print("[Fortify] Boardable window online — hold to barricade it (prototype).")
