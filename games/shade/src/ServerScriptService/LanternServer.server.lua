--!strict
-- ServerScriptService.LanternServer
-- Server-authoritative lantern & battery system.
-- All battery logic runs here; the client only displays the UI bar.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

-- ======================== Configuration ========================
local MAX_BATTERY = 75 -- full-charge seconds; runs low mid-night so the refuel loop bites; tune after playtest
local LANTERN_UPGRADE_MULT = 1.5 -- "Bättre lykta": brighter & wider light for owners
local MAX_RANGE = 25 -- PointLight max range (studs)
local MAX_BRIGHTNESS = 4 -- PointLight max brightness
local FLICKER_THRESHOLD = 20 -- seconds remaining when flickering begins
local MIN_RANGE = 2 -- floor for range during normal dimming
local MIN_BRIGHTNESS = 0.15 -- floor for brightness during normal dimming
-- ===============================================================

-- Get or create the RemoteEvent for client UI updates
local batteryEvent = ReplicatedStorage:FindFirstChild("BatteryUpdate")
if not batteryEvent then
	batteryEvent = Instance.new("RemoteEvent")
	batteryEvent.Name = "BatteryUpdate"
	batteryEvent.Parent = ReplicatedStorage
end

-- RemoteEvent for darkness effects (server → client)
local darknessEvent = ReplicatedStorage:FindFirstChild("DarknessEffect")
if not darknessEvent then
	darknessEvent = Instance.new("RemoteEvent")
	darknessEvent.Name = "DarknessEffect"
	darknessEvent.Parent = ReplicatedStorage
end

-- BindableEvent for lantern drop requests (from BeamPromptServer)
local dropLanternEvent = script.Parent:FindFirstChild("DropLanternRequest")

-- Per-player lantern state
type LanternData = {
	light: PointLight,
	battery: number,
	lastUIUpdate: number,
	flickerState: number,
	flickerTimer: number,
	darknessTime: number,
	darknessStage: number,
	lastProximityCheck: number,
	deathSoundPlayed: boolean,
}

local playerLanterns: { [Player]: LanternData } = {}

-- Find the right hand for both R15 and R6 rigs
local function getRightHand(character: Model): BasePart?
	local hand = character:FindFirstChild("RightHand")
	if hand then
		return hand :: BasePart
	end
	hand = character:FindFirstChild("Right Arm")
	if hand then
		return hand :: BasePart
	end
	return nil
end

-- Create a simple lantern Part with a PointLight, welded to the right hand
local function createLantern(character: Model): (Part?, PointLight?)
	local rightHand = getRightHand(character)
	if not rightHand then
		return nil, nil
	end

	-- Lantern body
	local lantern = Instance.new("Part")
	lantern.Name = "Lantern"
	lantern.Size = Vector3.new(0.4, 0.6, 0.4)
	lantern.CanCollide = false
	lantern.Massless = true
	lantern.Material = Enum.Material.Metal
	lantern.Color = Color3.fromRGB(60, 50, 35)
	lantern.Transparency = 0.1
	lantern.Parent = character

	-- PointLight (warm, flickering horror light)
	local light = Instance.new("PointLight")
	light.Name = "LanternLight"
	light.Range = MAX_RANGE
	light.Brightness = MAX_BRIGHTNESS
	light.Color = Color3.fromRGB(255, 200, 120)
	light.Shadows = true
	light.Parent = lantern

	-- Weld to right hand — held below and slightly forward
	local weld = Instance.new("Weld")
	weld.Name = "LanternWeld"
	weld.Part0 = rightHand
	weld.Part1 = lantern
	weld.C0 = CFrame.new(0, -0.5, -0.3) * CFrame.Angles(math.rad(-15), 0, 0)
	weld.Parent = rightHand

	return lantern, light
end

-- Set up a fresh lantern with full battery for a player's character
local function setupPlayerLantern(player: Player, character: Model)
	task.wait(0.2) -- allow character parts to load
	if not character or not character.Parent then
		return
	end

	local _, light = createLantern(character)
	if not light then
		return
	end

	playerLanterns[player] = {
		light = light,
		battery = MAX_BATTERY,
		lastUIUpdate = 0,
		flickerState = 1,
		flickerTimer = 0,
		darknessTime = 0,
		darknessStage = 0,
		lastProximityCheck = 0,
		deathSoundPlayed = false,
	}
end

-- Drop a player's lantern on the ground (called when grabbing beam)
local function dropLantern(player: Player)
	local char = player.Character
	if not char then
		return
	end

	local lantern = char:FindFirstChild("Lantern")
	if not lantern or not lantern:IsA("BasePart") then
		return
	end

	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hrp then
		return
	end

	-- Find and destroy the weld (parented to right hand)
	local rightHand = getRightHand(char)
	if rightHand then
		local weld = rightHand:FindFirstChild("LanternWeld")
		if weld then
			weld:Destroy()
		end
	end

	-- Raycast down to find ground position
	local rayParams = RaycastParams.new()
	rayParams.FilterDescendantsInstances = { char }
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	local result = workspace:Raycast(hrp.Position, Vector3.new(0, -100, 0), rayParams)

	local groundY = 0.3
	if result then
		groundY = result.Position.Y + 0.3
	end

	-- Detach lantern from character and place on ground
	lantern.CFrame = CFrame.new(hrp.Position.X, groundY, hrp.Position.Z)
	lantern.CanCollide = true
	lantern.Massless = false
	lantern.Anchored = true
	lantern.Parent = workspace

	-- Stop tracking this player's lantern
	playerLanterns[player] = nil

	-- Hide battery UI
	batteryEvent:FireClient(player, 0)

	print(string.format("[Lantern] %s dropped lantern on ground", player.Name))
end

local function onPlayerAdded(player: Player)
	player.CharacterAdded:Connect(function(character)
		setupPlayerLantern(player, character)
	end)
	if player.Character then
		setupPlayerLantern(player, player.Character)
	end
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(function(player)
	playerLanterns[player] = nil
end)

-- Listen for lantern drop requests from BeamPromptServer
if dropLanternEvent then
	dropLanternEvent.Event:Connect(function(player: Player)
		dropLantern(player)
	end)
end

-- Listen for lantern refill requests from BatteryPickupServer
local refillLanternEvent = script.Parent:FindFirstChild("RefillLanternRequest")
if refillLanternEvent then
	refillLanternEvent.Event:Connect(function(player: Player)
		local data = playerLanterns[player]
		if data then
			data.battery = MAX_BATTERY
			data.deathSoundPlayed = false
			print(string.format("[Lantern] %s lantern refilled to 100%%", player.Name))
		end
	end)
end

-- Session reset: send darkness reset to all clients so vignette/breathing clears
local sessionReset = script.Parent:FindFirstChild("SessionReset")
if not sessionReset then
	sessionReset = Instance.new("BindableEvent")
	sessionReset.Name = "SessionReset"
	sessionReset.Parent = script.Parent
end

sessionReset.Event:Connect(function()
	for player in pairs(playerLanterns) do
		if player and player.Parent then
			darknessEvent:FireClient(player, "reset")
		end
	end
	print("[Lantern] Session reset — darkness effects cleared for all players")
end)

-- Handle players already in game
for _, player in Players:GetPlayers() do
	onPlayerAdded(player)
end

-- ======================== Darkness system ========================
local DARKNESS_MUTE_TIME = 10 -- seconds in darkness before audio mutes
local DARKNESS_LOCK_TIME = 20 -- seconds in darkness before prompts lock
local RECOVERY_RANGE = 15 -- studs to a lit lantern for recovery
local PROXIMITY_CHECK_INTERVAL = 0.5 -- seconds between proximity checks

-- Find if player is within range of any lit lantern
local function isNearLitLantern(player: Player): boolean
	local char = player.Character
	if not char then
		return false
	end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hrp or not hrp:IsA("BasePart") then
		return false
	end

	local playerPos = hrp.Position

	for _, descendant in workspace:GetDescendants() do
		if descendant:IsA("BasePart") and descendant.Name == "Lantern" then
			local light = descendant:FindFirstChildOfClass("PointLight")
			if light and light.Brightness > 0.1 then
				local lanternPos = descendant.Position
				local flatDist = math.sqrt((playerPos.X - lanternPos.X) ^ 2 + (playerPos.Z - lanternPos.Z) ^ 2)
				if flatDist <= RECOVERY_RANGE then
					return true
				end
			end
		end
	end

	return false
end

-- Reset darkness state for a player
local function resetDarkness(player: Player, data: LanternData)
	player:SetAttribute("InDarkness", false)
	if data.darknessStage > 0 then
		data.darknessTime = 0
		data.darknessStage = 0
		darknessEvent:FireClient(player, "reset")
		player:SetAttribute("DarknessLocked", false)
		print(string.format("[Lantern] %s darkness effects reset", player.Name))
	end
end

-- =================== Main battery update loop ===================
local lastTime = os.clock()

RunService.Heartbeat:Connect(function()
	local now = os.clock()
	local dt = now - lastTime
	lastTime = now

	for player, data in pairs(playerLanterns) do
		-- Clean up if lantern was destroyed (e.g. player died)
		if not data.light or not data.light.Parent then
			if data.darknessStage > 0 then
				darknessEvent:FireClient(player, "reset")
				player:SetAttribute("DarknessLocked", false)
			end
			player:SetAttribute("InDarkness", false)
			playerLanterns[player] = nil
			continue
		end

		-- Drain battery
		data.battery = math.max(0, data.battery - dt)
		local proportion = data.battery / MAX_BATTERY
		-- "Bättre lykta" upgrade brightens and widens this player's light.
		local lanternMul = player:GetAttribute("UpgLantern") == true and LANTERN_UPGRADE_MULT or 1

		if data.battery <= 0 then
			-- Battery dead: complete darkness
			data.light.Brightness = 0
			data.light.Range = 0

			-- Play death sound to nearby players (once per death)
			if not data.deathSoundPlayed then
				data.deathSoundPlayed = true
				local char = player.Character
				if char then
					local hrp = char:FindFirstChild("HumanoidRootPart")
					if hrp and hrp:IsA("BasePart") then
						local deathSound = Instance.new("Sound")
						deathSound.SoundId = "rbxassetid://133426190455626"
						deathSound.Volume = 2
						deathSound.MaxDistance = 100
						deathSound.EmitterSize = 5
						deathSound.RollOffMode = Enum.RollOffMode.InverseTapered
						deathSound.Parent = hrp
						deathSound:Play()
						game:GetService("Debris"):AddItem(deathSound, 5)
						print(
							string.format(
								"[Lantern] %s lantern died — death sound played to nearby players",
								player.Name
							)
						)
					end
				end
			end
		elseif data.battery <= FLICKER_THRESHOLD then
			-- Irregular flickering phase
			data.flickerTimer = data.flickerTimer - dt
			if data.flickerTimer <= 0 then
				local roll = math.random()
				if roll > 0.70 then
					-- bright flicker
					data.flickerState = 0.80 + math.random() * 0.20
				elseif roll > 0.30 then
					-- normal flicker
					data.flickerState = 0.40 + math.random() * 0.30
				elseif roll > 0.10 then
					-- dim flicker
					data.flickerState = 0.15 + math.random() * 0.15
				else
					-- near-darkness dip
					data.flickerState = 0.05
				end
				-- next flicker change in 50–200 ms
				data.flickerTimer = 0.05 + math.random() * 0.15
			end

			local baseBrightness = MAX_BRIGHTNESS * proportion * lanternMul
			local baseRange = MAX_RANGE * proportion * lanternMul
			data.light.Brightness = baseBrightness * data.flickerState
			data.light.Range = baseRange * data.flickerState
		else
			-- Normal proportional dimming — darkness creeps in gradually
			data.light.Brightness = math.max(MIN_BRIGHTNESS, MAX_BRIGHTNESS * proportion) * lanternMul
			data.light.Range = math.max(MIN_RANGE, MAX_RANGE * proportion) * lanternMul
		end

		-- Send battery proportion to client for UI (throttled to 10 Hz)
		if now - data.lastUIUpdate >= 0.1 then
			data.lastUIUpdate = now
			batteryEvent:FireClient(player, proportion)
		end

		-- ======================== Darkness tracking ========================
		if data.battery <= 0 then
			-- Check proximity to lit lanterns FIRST — if near light, don't progress darkness
			if isNearLitLantern(player) then
				resetDarkness(player, data)
				continue
			end

			player:SetAttribute("InDarkness", true)
			data.darknessTime = data.darknessTime + dt

			-- Stage transitions
			if data.darknessTime >= DARKNESS_LOCK_TIME and data.darknessStage < 3 then
				data.darknessStage = 3
				darknessEvent:FireClient(player, "lock")
				player:SetAttribute("DarknessLocked", true)
				print(string.format("[Lantern] %s darkness locked (20s in darkness)", player.Name))
			elseif data.darknessTime >= DARKNESS_MUTE_TIME and data.darknessStage < 2 then
				data.darknessStage = 2
				darknessEvent:FireClient(player, "mute")
				print(string.format("[Lantern] %s audio muted (10s in darkness)", player.Name))
			elseif data.darknessStage < 1 then
				data.darknessStage = 1
				darknessEvent:FireClient(player, "vignette")
				print(string.format("[Lantern] %s vignette starting", player.Name))
			end
		else
			resetDarkness(player, data)
		end
	end
end)
