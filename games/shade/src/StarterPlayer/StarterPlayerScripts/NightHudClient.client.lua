--[[
	Nightfall Hollow — run HUD + night banner (client).
	Rojo: NightHudClient.client.lua -> LocalScript in StarterPlayerScripts.

	Makes the run legible at a glance: a top status line (which night, how many
	Shades are hunting, whether the house has been breached) and a big banner at
	the start of every night. Optional audio cues fire on a new night and on the
	first breach — paste your own asset ids into CUES to enable them.

	Reads only workspace attributes (NightNumber, IsShade, House breaches), so it
	needs no server changes.
]]

local Players = game:GetService("Players")
local Debris = game:GetService("Debris")
local SoundService = game:GetService("SoundService")

local MAX_NIGHTS = 5

-- Audio cues. These reuse sound ids already verified in your place (so they are
-- guaranteed to play); swap in dedicated ids anytime. Leave "" for silence.
local CUES = {
	nightBegin = "rbxassetid://133426190455626", -- low/ominous — "a new night falls"
	breach = "rbxassetid://139827752459348", -- sharp sting — "the house is open!"
}

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- ---------- GUI ----------
local gui = Instance.new("ScreenGui")
gui.Name = "NightfallHUD"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Parent = playerGui

local status = Instance.new("TextLabel")
status.Size = UDim2.new(0, 320, 0, 30)
status.Position = UDim2.new(0.5, -160, 0, 8)
status.BackgroundTransparency = 1
status.Font = Enum.Font.GothamBlack
status.TextSize = 24
status.TextStrokeTransparency = 0.4
status.TextColor3 = Color3.fromRGB(255, 220, 130)
status.Text = "NIGHT 1 / " .. MAX_NIGHTS
status.Parent = gui

local sub = Instance.new("TextLabel")
sub.Size = UDim2.new(0, 380, 0, 20)
sub.Position = UDim2.new(0.5, -190, 0, 38)
sub.BackgroundTransparency = 1
sub.Font = Enum.Font.GothamBold
sub.TextSize = 15
sub.TextStrokeTransparency = 0.5
sub.TextColor3 = Color3.fromRGB(220, 220, 225)
sub.Text = ""
sub.Parent = gui

-- Big centred banner (hidden until a night begins)
local banner = Instance.new("TextLabel")
banner.Size = UDim2.new(1, 0, 0, 70)
banner.Position = UDim2.new(0, 0, 0.34, 0)
banner.BackgroundTransparency = 1
banner.Font = Enum.Font.GothamBlack
banner.TextSize = 60
banner.TextStrokeTransparency = 1
banner.TextColor3 = Color3.fromRGB(240, 240, 245)
banner.TextTransparency = 1
banner.Text = ""
banner.Parent = gui

local bannerSub = Instance.new("TextLabel")
bannerSub.Size = UDim2.new(1, 0, 0, 30)
bannerSub.Position = UDim2.new(0, 0, 0.34, 74)
bannerSub.BackgroundTransparency = 1
bannerSub.Font = Enum.Font.GothamBold
bannerSub.TextSize = 24
bannerSub.TextColor3 = Color3.fromRGB(255, 120, 120)
bannerSub.TextTransparency = 1
bannerSub.Text = ""
bannerSub.Parent = gui

-- ---------- Helpers ----------
local function playCue(id: string)
	if id == "" then
		return
	end
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = 0.7
	s.Parent = SoundService
	s:Play()
	Debris:AddItem(s, 6)
end

local function shadeCount(): number
	local n = 0
	for _, inst in ipairs(workspace:GetChildren()) do
		if inst:GetAttribute("IsShade") == true then
			n += 1
		end
	end
	return n
end

local function breachCount(): number
	local house = workspace:FindFirstChild("House")
	if not house then
		return 0
	end
	local n = 0
	for _, p in ipairs(house:GetChildren()) do
		if p:GetAttribute("Breached") == true then
			n += 1
		end
	end
	return n
end

local bannerToken = 0
local function showBanner(main: string, second: string, danger: boolean)
	bannerToken += 1
	local myToken = bannerToken
	banner.Text = main
	bannerSub.Text = second
	bannerSub.TextColor3 = danger and Color3.fromRGB(255, 90, 90) or Color3.fromRGB(255, 210, 130)
	task.spawn(function()
		-- fade in
		for a = 1, 0, -0.1 do
			if bannerToken ~= myToken then
				return
			end
			banner.TextTransparency = a
			bannerSub.TextTransparency = a
			task.wait(0.03)
		end
		banner.TextTransparency = 0
		bannerSub.TextTransparency = 0
		task.wait(2.2)
		-- fade out
		for a = 0, 1, 0.08 do
			if bannerToken ~= myToken then
				return
			end
			banner.TextTransparency = a
			bannerSub.TextTransparency = a
			task.wait(0.03)
		end
		banner.TextTransparency = 1
		bannerSub.TextTransparency = 1
	end)
end

-- ---------- Live status loop ----------
local lastBreaches = 0
task.spawn(function()
	while true do
		local night = (workspace:GetAttribute("NightNumber") or 1) :: number
		status.Text = ("NIGHT %d / %d"):format(night, MAX_NIGHTS)

		local sc = shadeCount()
		local bc = breachCount()
		if bc > 0 then
			sub.Text = ("%d Shade%s  ·  BREACH — Shade is inside!"):format(sc, sc == 1 and "" or "s")
			sub.TextColor3 = Color3.fromRGB(255, 110, 110)
			if lastBreaches == 0 then
				playCue(CUES.breach)
			end
		else
			sub.Text = ("%d Shade%s  ·  House secure"):format(sc, sc == 1 and "" or "s")
			sub.TextColor3 = Color3.fromRGB(200, 210, 200)
		end
		lastBreaches = bc

		task.wait(0.25)
	end
end)

-- ---------- Night banner on each new night ----------
workspace:GetAttributeChangedSignal("NightNumber"):Connect(function()
	local night = (workspace:GetAttribute("NightNumber") or 1) :: number
	local second
	if night >= MAX_NIGHTS then
		second = "Final night — survive till dawn"
	else
		second = ("%d Shade%s in the dark"):format(night, night == 1 and "" or "s")
	end
	showBanner(("NIGHT %d"):format(night), second, night >= MAX_NIGHTS)
	playCue(CUES.nightBegin)
end)

-- First night banner on spawn.
task.wait(1)
showBanner("NIGHT " .. tostring(workspace:GetAttribute("NightNumber") or 1), "Hold the house", false)

print("[HUD] Nightfall run HUD online (client).")
