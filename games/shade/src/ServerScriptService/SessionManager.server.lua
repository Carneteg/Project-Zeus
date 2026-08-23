--!strict
-- ServerScriptService.SessionManager
-- Orchestrates the session cycle: Night → Dawn (results) → reset → new Night.
-- Tracks stats: downs per player, total batteries used.
-- On dawn: shows results screen for 15s, then resets everything for a new session.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

-- ======================== Configuration ========================
local SESSION_DURATION = 90 -- seconds of night 1 (later nights grow by DURATION_STEP); tune after playtest
local RESULTS_DURATION = 15 -- seconds to show results screen
local TOWN_SQUARE_POS = Vector3.new(0, 3, 0)
local SHADE_START_POS = Vector3.new(0, 0, -20)
-- ===============================================================

-- ======================== RemoteEvent ========================
local sessionEvent = ReplicatedStorage:FindFirstChild("SessionEvent")
if not sessionEvent then
	sessionEvent = Instance.new("RemoteEvent")
	sessionEvent.Name = "SessionEvent"
	sessionEvent.Parent = ReplicatedStorage
end

-- ======================== BindableEvents ========================
-- Stat reporting (other scripts fire this to report stats)
local statReport = ServerScriptService:FindFirstChild("StatReport")
if not statReport then
	statReport = Instance.new("BindableEvent")
	statReport.Name = "StatReport"
	statReport.Parent = ServerScriptService
end

-- Reset signals (SessionManager fires these to notify other scripts)
local restoreBatteries = ServerScriptService:FindFirstChild("RestoreBatteries")
if not restoreBatteries then
	restoreBatteries = Instance.new("BindableEvent")
	restoreBatteries.Name = "RestoreBatteries"
	restoreBatteries.Parent = ServerScriptService
end

local resetShade = ServerScriptService:FindFirstChild("ResetShade")
if not resetShade then
	resetShade = Instance.new("BindableEvent")
	resetShade.Name = "ResetShade"
	resetShade.Parent = ServerScriptService
end

local sessionReset = ServerScriptService:FindFirstChild("SessionReset")
if not sessionReset then
	sessionReset = Instance.new("BindableEvent")
	sessionReset.Name = "SessionReset"
	sessionReset.Parent = ServerScriptService
end

-- ======================== Stats tracking ========================
local downCounts: { [Player]: number } = {}
local totalBatteriesUsed = 0

statReport.Event:Connect(function(statType: string, player: Player?, amount: number?)
	if statType == "downed" and player then
		downCounts[player] = (downCounts[player] or 0) + 1
	elseif statType == "batteryUsed" then
		totalBatteriesUsed += 1
	end
end)

Players.PlayerRemoving:Connect(function(player)
	downCounts[player] = nil
end)

-- ======================== Collect stats ========================
local function collectStats()
	local survivors = {}
	local downedStats = {}

	-- Players who were downed at least once
	for player, count in pairs(downCounts) do
		if player.Parent and count > 0 then
			table.insert(downedStats, { name = player.Name, downs = count })
		end
	end

	-- Players not currently downed at session end = survivors
	for _, player in Players:GetPlayers() do
		if player:GetAttribute("Downed") ~= true then
			table.insert(survivors, player.Name)
		end
	end

	return {
		survivors = survivors,
		downedStats = downedStats,
		totalBatteriesUsed = totalBatteriesUsed,
		resultsDuration = RESULTS_DURATION,
	}
end

-- ======================== Reset for new session ========================
local function resetSession()
	-- 1. Clear downed states (DownedServer clears its table)
	sessionReset:Fire()

	-- 2. Restore battery pickups in the world
	restoreBatteries:Fire()

	-- 3. Reset Shade to starting position
	local shade = Workspace:FindFirstChild("Shade")
	if shade then
		shade:PivotTo(CFrame.new(SHADE_START_POS))
		shade:SetAttribute("IsActive", false)
	end
	resetShade:Fire()

	-- 4. Respawn all players at TownSquare with full lantern
	for _, player in Players:GetPlayers() do
		player:SetAttribute("Downed", false)
		player:SetAttribute("InDarkness", false)
		player:SetAttribute("DarknessLocked", false)
		player:SetAttribute("RespawnGrace", true)

		local connection
		connection = player.CharacterAdded:Connect(function(char)
			task.wait(0.3)
			if char and char.Parent then
				char:PivotTo(CFrame.new(TOWN_SQUARE_POS))
			end
			task.delay(5, function()
				if player and player.Parent then
					player:SetAttribute("RespawnGrace", false)
				end
			end)
			connection:Disconnect()
		end)

		player:LoadCharacter()
	end

	-- Wait for characters to load
	task.wait(2)

	-- 5. Clear stats for new session
	downCounts = {}
	totalBatteriesUsed = 0

	print("[Session] Reset complete — new session starting")
end

-- ======================== Run structure (end loop) ========================
local MAX_NIGHTS = 5 -- a run is this many escalating nights
local DURATION_STEP = 15 -- each night is this many seconds longer

-- Full-screen end-of-run message, built into each player's PlayerGui.
local function showEndScreen(won: boolean, night: number)
	for _, player in Players:GetPlayers() do
		local pg = player:FindFirstChildOfClass("PlayerGui")
		if not pg then
			continue
		end
		local old = pg:FindFirstChild("NightfallRunEnd")
		if old then
			old:Destroy()
		end
		local gui = Instance.new("ScreenGui")
		gui.Name = "NightfallRunEnd"
		gui.ResetOnSpawn = false
		gui.IgnoreGuiInset = true

		local frame = Instance.new("Frame")
		frame.Size = UDim2.fromScale(1, 1)
		frame.BackgroundColor3 = won and Color3.fromRGB(10, 25, 12) or Color3.fromRGB(28, 10, 10)
		frame.BackgroundTransparency = 0.2
		frame.BorderSizePixel = 0
		frame.Parent = gui

		local title = Instance.new("TextLabel")
		title.Size = UDim2.new(1, 0, 0, 80)
		title.Position = UDim2.new(0, 0, 0.36, 0)
		title.BackgroundTransparency = 1
		title.Font = Enum.Font.GothamBlack
		title.TextSize = 52
		title.TextColor3 = won and Color3.fromRGB(120, 240, 130) or Color3.fromRGB(240, 90, 90)
		title.Text = won and "YOU SURVIVED" or "THE HOUSE FELL"
		title.Parent = frame

		local sub = Instance.new("TextLabel")
		sub.Size = UDim2.new(1, 0, 0, 40)
		sub.Position = UDim2.new(0, 0, 0.5, 0)
		sub.BackgroundTransparency = 1
		sub.Font = Enum.Font.Gotham
		sub.TextSize = 24
		sub.TextColor3 = Color3.fromRGB(235, 235, 235)
		sub.Text = won and ("You survived all " .. MAX_NIGHTS .. " nights")
			or ("Fell on night " .. night .. " of " .. MAX_NIGHTS)
		sub.Parent = frame

		gui.Parent = pg
		game:GetService("Debris"):AddItem(gui, 8)
	end
end

-- True only if there are players and EVERY one of them is currently downed.
local function allDowned(): boolean
	local players = Players:GetPlayers()
	if #players == 0 then
		return false
	end
	for _, p in players do
		if p:GetAttribute("Downed") ~= true then
			return false
		end
	end
	return true
end

-- ======================== Main session loop ========================
print("[Session] Session manager started — first night beginning")

local nightNumber = 1

while true do
	workspace:SetAttribute("NightNumber", nightNumber)
	print(("[Run] Natt %d av %d"):format(nightNumber, MAX_NIGHTS))

	-- Night phase — length escalates each night; ends early if the house falls.
	local duration = SESSION_DURATION + (nightNumber - 1) * DURATION_STEP
	local elapsed = 0
	local wiped = false
	while elapsed < duration do
		task.wait(1)
		elapsed += 1
		if allDowned() then
			wiped = true
			break
		end
	end

	if wiped then
		-- House overrun — the run is over.
		print(("[Run] Huset föll på natt %d"):format(nightNumber))
		local shade = Workspace:FindFirstChild("Shade")
		if shade then
			shade:SetAttribute("IsActive", false)
		end
		resetShade:Fire()
		showEndScreen(false, nightNumber)
		task.wait(8)
		nightNumber = 1
		sessionEvent:FireAllClients("newSession")
		resetSession()
		print("[Run] Ny körning — försök igen")
	else
		-- Dawn phase (results)
		print("[Session] Dawn arrived — showing results")

		-- Freeze all players during results
		for _, player in Players:GetPlayers() do
			local char = player.Character
			local humanoid = char and char:FindFirstChildOfClass("Humanoid")
			if humanoid then
				humanoid.WalkSpeed = 0
			end
		end

		-- Deactivate Shade
		local shade = Workspace:FindFirstChild("Shade")
		if shade then
			shade:SetAttribute("IsActive", false)
		end
		resetShade:Fire()

		-- Collect and send stats to all clients
		local stats = collectStats()

		-- Nightfall economy: award Ember to survivors at dawn (#7 earning).
		-- Bridged to Shade/Earning via _G; guarded so it's a no-op if absent.
		for _, plr in Players:GetPlayers() do
			if plr:GetAttribute("Downed") ~= true and _G.NightfallAwardEmber then
				_G.NightfallAwardEmber(plr, 100)
			end
		end
		sessionEvent:FireAllClients("results", stats)

		-- Wait for results duration
		task.wait(RESULTS_DURATION)

		if nightNumber >= MAX_NIGHTS then
			-- Survived the whole run — victory.
			print(("[Run] Klarade alla %d nätter — seger!"):format(MAX_NIGHTS))
			showEndScreen(true, nightNumber)
			task.wait(8)
			nightNumber = 1
			sessionEvent:FireAllClients("newSession")
			resetSession()
			print("[Run] Ny körning börjar")
		else
			nightNumber += 1
			sessionEvent:FireAllClients("newSession")
			resetSession()
			print("[Session] New night beginning")
		end
	end
end
