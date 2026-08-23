--!strict
-- ServerScriptService.BatteryPickupServer
-- Handles battery pickup, inventory, and usage.
-- All inventory logic is server-authoritative.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local MAX_BATTERIES = 3

-- Find the village and battery folder
local village = Workspace:FindFirstChild("Village")
local batteryFolder = village and village:FindFirstChild("Batteries")

-- ======================== RemoteEvents ========================
-- BatteryInventoryUpdate: server → client, sends battery count
local inventoryEvent = ReplicatedStorage:FindFirstChild("BatteryInventoryUpdate")
if not inventoryEvent then
	inventoryEvent = Instance.new("RemoteEvent")
	inventoryEvent.Name = "BatteryInventoryUpdate"
	inventoryEvent.Parent = ReplicatedStorage
end

-- UseBatteryRequest: client → server, requests using a battery (R key)
local useBatteryEvent = ReplicatedStorage:FindFirstChild("UseBatteryRequest")
if not useBatteryEvent then
	useBatteryEvent = Instance.new("RemoteEvent")
	useBatteryEvent.Name = "UseBatteryRequest"
	useBatteryEvent.Parent = ReplicatedStorage
end

-- BindableEvent for lantern refill requests (to LanternServer)
local refillLanternEvent = script.Parent:FindFirstChild("RefillLanternRequest")
if not refillLanternEvent then
	refillLanternEvent = Instance.new("BindableEvent")
	refillLanternEvent.Name = "RefillLanternRequest"
	refillLanternEvent.Parent = script.Parent
end

-- BindableEvent for stat reporting (to SessionManager)
local statReport = script.Parent:FindFirstChild("StatReport")
if not statReport then
	statReport = Instance.new("BindableEvent")
	statReport.Name = "StatReport"
	statReport.Parent = script.Parent
end

-- ======================== Battery Giving RemoteEvents ========================
-- GiveBatteryRequest: client → server, giver requests to give battery to target player
local giveBatteryEvent = ReplicatedStorage:FindFirstChild("GiveBatteryRequest")
if not giveBatteryEvent then
	giveBatteryEvent = Instance.new("RemoteEvent")
	giveBatteryEvent.Name = "GiveBatteryRequest"
	giveBatteryEvent.Parent = ReplicatedStorage
end

-- BatteryGivePrompt: server → client, tells receiver to show confirmation GUI
local batteryGivePromptEvent = ReplicatedStorage:FindFirstChild("BatteryGivePrompt")
if not batteryGivePromptEvent then
	batteryGivePromptEvent = Instance.new("RemoteEvent")
	batteryGivePromptEvent.Name = "BatteryGivePrompt"
	batteryGivePromptEvent.Parent = ReplicatedStorage
end

-- BatteryGiveResponse: client → server, receiver's accept/decline response
local batteryGiveResponseEvent = ReplicatedStorage:FindFirstChild("BatteryGiveResponse")
if not batteryGiveResponseEvent then
	batteryGiveResponseEvent = Instance.new("RemoteEvent")
	batteryGiveResponseEvent.Name = "BatteryGiveResponse"
	batteryGiveResponseEvent.Parent = ReplicatedStorage
end

-- ======================== Player inventory ========================
local playerBatteries: { [Player]: number } = {}

-- Track all battery parts for restoration
local allBatteryParts: { BasePart } = {}

-- Pending battery give requests: { [receiverUserId]: {giver: Player, timestamp: number} }
local pendingGiveRequests: { [number]: { giver: Player, timestamp: number } } = {}
local GIVE_RANGE = 10 -- studs

local function getBatteryCount(player: Player): number
	return playerBatteries[player] or 0
end

-- "Deep Pockets" upgrade lets a player carry more batteries.
local POCKETS_BONUS = 2
local function getMaxBatteries(player: Player): number
	return MAX_BATTERIES + (player:GetAttribute("UpgPockets") == true and POCKETS_BONUS or 0)
end

local function hasLantern(player: Player): boolean
	local char = player.Character
	if not char then
		return false
	end
	return char:FindFirstChild("Lantern") ~= nil
end

local function updatePrompts(player: Player)
	local count = getBatteryCount(player)
	local promptsEnabled = count < getMaxBatteries(player)

	if batteryFolder then
		for _, descendant in batteryFolder:GetDescendants() do
			if descendant:IsA("ProximityPrompt") then
				descendant.Enabled = promptsEnabled
			end
		end
	end
end

local function updateInventoryUI(player: Player)
	inventoryEvent:FireClient(player, getBatteryCount(player), getMaxBatteries(player))
end

-- ======================== Clear batteries (from DownedServer) ========================
local clearBatteriesEvent = script.Parent:FindFirstChild("ClearBatteriesRequest")
if not clearBatteriesEvent then
	clearBatteriesEvent = Instance.new("BindableEvent")
	clearBatteriesEvent.Name = "ClearBatteriesRequest"
	clearBatteriesEvent.Parent = script.Parent
end

clearBatteriesEvent.Event:Connect(function(player: Player)
	playerBatteries[player] = 0
	updatePrompts(player)
	updateInventoryUI(player)
	print(string.format("[Battery] %s batteries cleared (downed respawn)", player.Name))
end)

-- ======================== Pickup logic ========================
local function onBatteryTriggered(player: Player, prompt: ProximityPrompt)
	local battery = prompt.Parent
	if not battery or not battery:IsA("BasePart") then
		return
	end

	if player:GetAttribute("DarknessLocked") == true then
		print(string.format("[Battery] %s is darkness-locked — cannot pick up %s", player.Name, battery.Name))
		return
	end

	local count = getBatteryCount(player)
	if count >= getMaxBatteries(player) then
		print(string.format("[Battery] %s inventory full — cannot pick up %s", player.Name, battery.Name))
		return
	end

	playerBatteries[player] = count + 1
	battery.Parent = nil

	print(
		string.format(
			"[Battery] %s picked up %s (now carrying %d/%d)",
			player.Name,
			battery.Name,
			playerBatteries[player],
			MAX_BATTERIES
		)
	)

	updatePrompts(player)
	updateInventoryUI(player)
end

local function setupBattery(descendant: Instance)
	if not descendant:IsA("ProximityPrompt") then
		return
	end
	if descendant:GetAttribute("BatterySetupDone") then
		return
	end
	descendant:SetAttribute("BatterySetupDone", true)
	local battery = descendant.Parent
	if not battery or not battery:IsA("BasePart") then
		return
	end
	if not battery.Name:match("^Battery%d+$") then
		return
	end

	descendant.Triggered:Connect(function(player: Player)
		onBatteryTriggered(player, descendant)
	end)
end

-- ======================== Use battery logic (R key) ========================
useBatteryEvent.OnServerEvent:Connect(function(player: Player)
	local count = getBatteryCount(player)
	if count <= 0 then
		print(string.format("[Battery] %s has no batteries to use", player.Name))
		return
	end

	if not hasLantern(player) then
		print(string.format("[Battery] %s has no lantern — cannot use battery", player.Name))
		return
	end

	-- Decrement inventory
	playerBatteries[player] = count - 1

	-- Report stat to SessionManager
	statReport:Fire("batteryUsed")

	-- Request lantern refill
	refillLanternEvent:Fire(player)

	print(
		string.format(
			"[Battery] %s used a battery (now carrying %d/%d)",
			player.Name,
			playerBatteries[player],
			MAX_BATTERIES
		)
	)

	updatePrompts(player)
	updateInventoryUI(player)
end)

-- ======================== Battery giving logic (F key) ========================
giveBatteryEvent.OnServerEvent:Connect(function(giver: Player, targetPlayer: Player)
	-- Validate giver has batteries
	local giverCount = getBatteryCount(giver)
	if giverCount <= 0 then
		print(string.format("[BatteryGive] %s has no batteries to give", giver.Name))
		return
	end

	-- Can't give to yourself
	if targetPlayer == giver then
		return
	end

	-- Validate target exists
	if not targetPlayer or not targetPlayer.Parent then
		return
	end

	-- Check receiver inventory isn't full
	local receiverCount = getBatteryCount(targetPlayer)
	if receiverCount >= getMaxBatteries(targetPlayer) then
		print(string.format("[BatteryGive] %s inventory full — cannot receive", targetPlayer.Name))
		return
	end

	-- Check distance between giver and target
	local giverChar = giver.Character
	local targetChar = targetPlayer.Character
	if not giverChar or not targetChar then
		return
	end

	local giverHrp = giverChar:FindFirstChild("HumanoidRootPart")
	local targetHrp = targetChar:FindFirstChild("HumanoidRootPart")
	if not giverHrp or not targetHrp then
		return
	end
	if not giverHrp:IsA("BasePart") or not targetHrp:IsA("BasePart") then
		return
	end

	local distance = (giverHrp.Position - targetHrp.Position).Magnitude
	if distance > GIVE_RANGE then
		print(string.format("[BatteryGive] %s too far from %s (%.1f studs)", giver.Name, targetPlayer.Name, distance))
		return
	end

	-- Store pending request
	pendingGiveRequests[targetPlayer.UserId] = {
		giver = giver,
		timestamp = os.clock(),
	}

	-- Send prompt to receiver
	batteryGivePromptEvent:FireClient(targetPlayer, giver.Name)

	print(string.format("[BatteryGive] %s offered battery to %s", giver.Name, targetPlayer.Name))
end)

batteryGiveResponseEvent.OnServerEvent:Connect(function(receiver: Player, accepted: boolean)
	local pending = pendingGiveRequests[receiver.UserId]
	if not pending then
		return
	end

	-- Check timeout (15 seconds)
	if os.clock() - pending.timestamp > 15 then
		pendingGiveRequests[receiver.UserId] = nil
		return
	end

	local giver = pending.giver
	pendingGiveRequests[receiver.UserId] = nil

	if not giver or not giver.Parent then
		return
	end

	if accepted then
		-- Re-validate giver still has batteries
		local giverCount = getBatteryCount(giver)
		if giverCount <= 0 then
			print(string.format("[BatteryGive] %s no longer has batteries", giver.Name))
			return
		end

		-- Re-validate receiver inventory isn't full
		local receiverCount = getBatteryCount(receiver)
		if receiverCount >= getMaxBatteries(receiver) then
			print(string.format("[BatteryGive] %s inventory full", receiver.Name))
			return
		end

		-- Transfer battery
		playerBatteries[giver] = giverCount - 1
		playerBatteries[receiver] = receiverCount + 1

		updatePrompts(giver)
		updatePrompts(receiver)
		updateInventoryUI(giver)
		updateInventoryUI(receiver)

		print(
			string.format(
				"[BatteryGive] %s gave battery to %s (giver: %d, receiver: %d)",
				giver.Name,
				receiver.Name,
				playerBatteries[giver],
				playerBatteries[receiver]
			)
		)
	else
		print(string.format("[BatteryGive] %s declined battery from %s", receiver.Name, giver.Name))
	end
end)

-- ======================== Player lifecycle ========================
local function onPlayerAdded(player: Player)
	playerBatteries[player] = 0
	player.CharacterAdded:Connect(function()
		task.wait(0.5)
		updateInventoryUI(player)
		updatePrompts(player)
	end)
	if player.Character then
		task.wait(0.5)
		updateInventoryUI(player)
		updatePrompts(player)
	end

	player.AttributeChanged:Connect(function(attr: string)
		if attr == "DarknessLocked" then
			updatePrompts(player)
		end
	end)
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(function(player)
	playerBatteries[player] = nil
	-- Clean up pending give requests involving this player
	pendingGiveRequests[player.UserId] = nil
	for receiverId, request in pairs(pendingGiveRequests) do
		if request.giver == player then
			pendingGiveRequests[receiverId] = nil
		end
	end
end)

-- Handle players already in game
for _, player in Players:GetPlayers() do
	onPlayerAdded(player)
end

-- ======================== Session reset (from SessionManager) ========================
local sessionReset = script.Parent:FindFirstChild("SessionReset")
if not sessionReset then
	sessionReset = Instance.new("BindableEvent")
	sessionReset.Name = "SessionReset"
	sessionReset.Parent = script.Parent
end

sessionReset.Event:Connect(function()
	for player in pairs(playerBatteries) do
		playerBatteries[player] = 0
		updatePrompts(player)
		updateInventoryUI(player)
	end
	print("[Battery] Session reset — all player inventories cleared")
end)

-- ======================== Battery restoration (from SessionManager) ========================
local restoreBatteries = script.Parent:FindFirstChild("RestoreBatteries")
if not restoreBatteries then
	restoreBatteries = Instance.new("BindableEvent")
	restoreBatteries.Name = "RestoreBatteries"
	restoreBatteries.Parent = script.Parent
end

restoreBatteries.Event:Connect(function()
	for _, battery in ipairs(allBatteryParts) do
		if battery and battery.Parent == nil then
			battery.Parent = batteryFolder
		end
	end
	print("[Battery] All batteries restored in world")
end)

-- ======================== Initialize batteries ========================
if batteryFolder then
	for _, descendant in batteryFolder:GetDescendants() do
		if descendant:IsA("BasePart") and descendant.Name:match("^Battery%d+$") then
			table.insert(allBatteryParts, descendant)
		end
		setupBattery(descendant)
	end
	batteryFolder.DescendantAdded:Connect(setupBattery)
end

print("[BatteryPickupServer] Initialized — battery pickup & inventory system ready.")
