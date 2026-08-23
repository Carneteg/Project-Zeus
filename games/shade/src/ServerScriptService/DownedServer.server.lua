--!strict
-- ServerScriptService.DownedServer
-- Handles the downed mechanic when the Shade reaches a player.
-- Player falls, can't move, 45s timer starts.
-- On timeout: respawn at TownSquare, lose batteries.
-- Rescue: teammate holds E for 5s with light → player gets up with empty lantern.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local RunService = game:GetService("RunService")

-- ======================== Configuration ========================
local DOWN_DURATION = 45      -- seconds before respawn
local RESCUE_RANGE = 6         -- studs to be near downed player to rescue
local TOWN_SQUARE_POS = Vector3.new(0, 3, 0) -- respawn position (above TownSquare)
-- ===============================================================

-- ======================== RemoteEvents ========================
local downedEvent = ReplicatedStorage:FindFirstChild("DownedEvent")
if not downedEvent then
	downedEvent = Instance.new("RemoteEvent")
	downedEvent.Name = "DownedEvent"
	downedEvent.Parent = ReplicatedStorage
end

local rescueRequest = ReplicatedStorage:FindFirstChild("RescueRequest")
if not rescueRequest then
	rescueRequest = Instance.new("RemoteEvent")
	rescueRequest.Name = "RescueRequest"
	rescueRequest.Parent = ReplicatedStorage
end

-- ======================== BindableEvents ========================
local shadeDownedPlayer = ServerScriptService:FindFirstChild("ShadeDownedPlayer")
if not shadeDownedPlayer then
	shadeDownedPlayer = Instance.new("BindableEvent")
	shadeDownedPlayer.Name = "ShadeDownedPlayer"
	shadeDownedPlayer.Parent = ServerScriptService
end

local clearBatteriesRequest = ServerScriptService:FindFirstChild("ClearBatteriesRequest")
if not clearBatteriesRequest then
	clearBatteriesRequest = Instance.new("BindableEvent")
	clearBatteriesRequest.Name = "ClearBatteriesRequest"
	clearBatteriesRequest.Parent = ServerScriptService
end

-- Stat reporting (to SessionManager)
local statReport = ServerScriptService:FindFirstChild("StatReport")
if not statReport then
	statReport = Instance.new("BindableEvent")
	statReport.Name = "StatReport"
	statReport.Parent = ServerScriptService
end

-- Session reset (from SessionManager)
local sessionReset = ServerScriptService:FindFirstChild("SessionReset")
if not sessionReset then
	sessionReset = Instance.new("BindableEvent")
	sessionReset.Name = "SessionReset"
	sessionReset.Parent = ServerScriptService
end

-- ======================== State tracking ========================
type DownedData = {
	startTime: number,
}
local downedPlayers: {[Player]: DownedData} = {}

-- ======================== Helpers ========================

-- Check if a player has light (lantern with battery > 0)
local function hasLight(player: Player): boolean
	local char = player.Character
	if not char then return false end
	local lantern = char:FindFirstChild("Lantern")
	if not lantern or not lantern:IsA("BasePart") then return false end
	local light = lantern:FindFirstChildOfClass("PointLight")
	if not light then return false end
	return light.Brightness > 0.1
end

-- Down a player (called when Shade reaches them)
local function downPlayer(player: Player)
	if downedPlayers[player] then return end -- already downed

	local char = player.Character
	if not char then return end
	local humanoid = char:FindFirstChildOfClass("Humanoid")
	if not humanoid then return end

	-- Set downed state
	player:SetAttribute("Downed", true)
	player:SetAttribute("InDarkness", false)
	humanoid.WalkSpeed = 0
	humanoid.PlatformStand = true

	-- Start timer
	downedPlayers[player] = {
		startTime = os.clock(),
	}

	-- Notify all clients (plays downed sound, shows UI)
	downedEvent:FireAllClients("downed", player.Name)

	-- Report stat to SessionManager
	statReport:Fire("downed", player)

	print(string.format("[Downed] %s was downed by the Shade", player.Name))
end

-- Rescue a player (called when teammate holds E for 5s with light)
local function rescuePlayer(downedPlayer: Player)
	if not downedPlayers[downedPlayer] then return end

	local char = downedPlayer.Character
	if not char then return end
	local humanoid = char:FindFirstChildOfClass("Humanoid")
	if not humanoid then return end

	-- Clear downed state
	downedPlayer:SetAttribute("Downed", false)
	downedPlayer:SetAttribute("InDarkness", false)
	humanoid.PlatformStand = false
	humanoid.WalkSpeed = 16 -- default walk speed

	downedPlayers[downedPlayer] = nil

	-- Clear batteries (rescued player gets up with empty lantern)
	clearBatteriesRequest:Fire(downedPlayer)

	-- Grace period: player can't be downed for 5 seconds after rescue
	downedPlayer:SetAttribute("RespawnGrace", true)
	task.delay(5, function()
		if downedPlayer and downedPlayer.Parent then
			downedPlayer:SetAttribute("RespawnGrace", false)
		end
	end)

	-- Move Shade away from the rescued player
	local shade = workspace:FindFirstChild("Shade")
	if shade and char then
		local hrp = char:FindFirstChild("HumanoidRootPart")
		if hrp then
			local shadePos = shade:GetPivot().Position
			local flatDist = math.sqrt((shadePos.X - hrp.Position.X)^2 + (shadePos.Z - hrp.Position.Z)^2)
			if flatDist < 20 then
				local awayDir = Vector3.new(shadePos.X - hrp.Position.X, 0, shadePos.Z - hrp.Position.Z)
				if awayDir.Magnitude < 0.1 then
					awayDir = Vector3.new(1, 0, 0)
				end
				shade:PivotTo(CFrame.new(shadePos + awayDir.Unit * 30))
				print("[Downed] Shade pushed away after rescue")
			end
		end
	end

	-- Notify all clients
	downedEvent:FireAllClients("rescued", downedPlayer.Name)

	print(string.format("[Downed] %s was rescued", downedPlayer.Name))
end

-- Respawn a player at TownSquare after timeout
local function respawnPlayer(player: Player)
	downedPlayers[player] = nil
	player:SetAttribute("Downed", false)
	player:SetAttribute("InDarkness", false)

	-- Grace period: player can't be downed for 5 seconds after respawn
	player:SetAttribute("RespawnGrace", true)
	task.delay(5, function()
		if player and player.Parent then
			player:SetAttribute("RespawnGrace", false)
		end
	end)

	-- Move Shade away from TownSquare to prevent camping
	local shade = workspace:FindFirstChild("Shade")
	if shade then
		local shadePos = shade:GetPivot().Position
		local flatDist = math.sqrt((shadePos.X - TOWN_SQUARE_POS.X)^2 + (shadePos.Z - TOWN_SQUARE_POS.Z)^2)
		if flatDist < 20 then
			shade:PivotTo(CFrame.new(50, 0, 50))
			print("[Downed] Shade relocated away from TownSquare")
		end
	end

	-- Clear batteries
	clearBatteriesRequest:Fire(player)

	-- Respawn character and move to TownSquare
	local connection
	connection = player.CharacterAdded:Connect(function(char)
		task.wait(0.3) -- wait for character to load
		if char and char.Parent then
			char:PivotTo(CFrame.new(TOWN_SQUARE_POS))
		end
		connection:Disconnect()
	end)

	player:LoadCharacter()

	-- Notify all clients
	downedEvent:FireAllClients("respawned", player.Name)

	print(string.format("[Downed] %s respawned at TownSquare after timeout", player.Name))
end

-- ======================== Event handlers ========================

-- Shade downed a player
shadeDownedPlayer.Event:Connect(function(player: Player)
	downPlayer(player)
end)

-- Rescue request from client
rescueRequest.OnServerEvent:Connect(function(rescuer: Player, downedPlayer: Player)
	-- Validate rescuer is not downed
	if rescuer:GetAttribute("Downed") == true then return end

	-- Validate target is downed
	if not downedPlayers[downedPlayer] then return end

	-- Validate rescuer has light
	if not hasLight(rescuer) then
		print(string.format("[Downed] %s cannot rescue — no light", rescuer.Name))
		return
	end

	-- Validate distance
	local rescuerChar = rescuer.Character
	local downedChar = downedPlayer.Character
	if not rescuerChar or not downedChar then return end

	local rescuerHrp = rescuerChar:FindFirstChild("HumanoidRootPart")
	local downedHrp = downedChar:FindFirstChild("HumanoidRootPart")
	if not rescuerHrp or not downedHrp then return end
	if not rescuerHrp:IsA("BasePart") or not downedHrp:IsA("BasePart") then return end

	local distance = (rescuerHrp.Position - downedHrp.Position).Magnitude
	if distance > RESCUE_RANGE then
		print(string.format("[Downed] %s too far to rescue %s (%.1f studs)", rescuer.Name, downedPlayer.Name, distance))
		return
	end

	-- Rescue the player
	rescuePlayer(downedPlayer)
end)

-- Clean up when player leaves
Players.PlayerRemoving:Connect(function(player)
	downedPlayers[player] = nil
end)

-- Session reset: clear all downed states
sessionReset.Event:Connect(function()
	for player in pairs(downedPlayers) do
		player:SetAttribute("Downed", false)
		player:SetAttribute("InDarkness", false)
		local char = player.Character
		local humanoid = char and char:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.PlatformStand = false
			humanoid.WalkSpeed = 16
		end
	end
downedPlayers = {}
	print("[Downed] Session reset — all downed states cleared")
end)

-- ======================== Timer loop ========================
RunService.Heartbeat:Connect(function()
	local now = os.clock()
	local toRespawn: {Player} = {}

	for player, data in pairs(downedPlayers) do
		if not player.Parent then
			downedPlayers[player] = nil
			continue
		end

		local elapsed = now - data.startTime
		if elapsed >= DOWN_DURATION then
			table.insert(toRespawn, player)
		end
	end

	for _, player in ipairs(toRespawn) do
		respawnPlayer(player)
	end
end)

print("[DownedServer] Initialized — downed & rescue system ready.")