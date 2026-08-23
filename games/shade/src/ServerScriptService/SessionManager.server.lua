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
local SESSION_DURATION = 30   -- seconds of night gameplay (TEMPORARY for testing)
local RESULTS_DURATION = 15   -- seconds to show results screen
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
local downCounts: {[Player]: number} = {}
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
			table.insert(downedStats, {name = player.Name, downs = count})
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

-- ======================== Main session loop ========================
print("[Session] Session manager started — first night beginning")

while true do
	-- Night phase
	task.wait(SESSION_DURATION)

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

	-- Start new session
	sessionEvent:FireAllClients("newSession")
	resetSession()
	print("[Session] New night beginning")
end
