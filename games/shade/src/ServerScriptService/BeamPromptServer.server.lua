--!strict
-- ServerScriptService.BeamPromptServer
-- Server-authoritative grab/release system for the Beam.
-- Players grab ends via ProximityPrompt, release with Q (via RemoteEvent).
-- When both ends are held the beam lifts via AlignPosition/AlignOrientation.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

-- RemoteEvents
local beamAction = ReplicatedStorage:FindFirstChild("BeamAction")
local beamUpdate = ReplicatedStorage:FindFirstChild("BeamUpdate")

-- BindableEvent for lantern drop requests
local dropLanternEvent = script.Parent:FindFirstChild("DropLanternRequest")

-- Locate the beam
local village = Workspace:FindFirstChild("Village")
local beam = village and village:FindFirstChild("Beam")
if not beam then
	warn("[BeamPromptServer] Beam not found under Workspace.Village")
	return
end

local endA = beam:FindFirstChild("EndA")
local endB = beam:FindFirstChild("EndB")
if not endA or not endB then
	warn("[BeamPromptServer] EndA or EndB not found on Beam")
	return
end

local promptA = endA:FindFirstChildOfClass("ProximityPrompt")
local promptB = endB:FindFirstChildOfClass("ProximityPrompt")
if not promptA or not promptB then
	warn("[BeamPromptServer] ProximityPrompt not found on EndA or EndB")
	return
end

-- Ensure attributes are numeric (0 = no holder)
if beam:GetAttribute("HolderA") == nil then beam:SetAttribute("HolderA", 0) end
if beam:GetAttribute("HolderB") == nil then beam:SetAttribute("HolderB", 0) end

-- Helper: get holder UserId (0 = no holder)
local function getHolder(slot: string): number
	local val = beam:GetAttribute(slot)
	if val == nil then return 0 end
	return val
end

-- Helper: set holder (0 = no holder)
local function setHolder(slot: string, userId: number)
	beam:SetAttribute(slot, userId)
end

-- Update prompt Enabled based on holder attributes
local function updatePrompts()
	promptA.Enabled = (getHolder("HolderA") == 0)
	promptB.Enabled = (getHolder("HolderB") == 0)
end

-- Broadcast state to all clients so they can update UI
local function broadcastState()
	if beamUpdate then
		beamUpdate:FireAllClients(getHolder("HolderA"), getHolder("HolderB"))
	end
end

-- ======================== Carrying System ========================
local SPEED_MULTIPLIER = 0.7  -- 30% speed reduction while carrying

local isCarrying = false
local carryConnection: RBXScriptConnection? = nil
local alignPos: AlignPosition? = nil
local alignOri: AlignOrientation? = nil
local beamAttachment: Attachment? = nil
local originalWalkSpeeds: {[Player]: number} = {}

-- Get player by UserId
local function getPlayerByUserId(userId: number): Player?
	for _, p in Players:GetPlayers() do
		if p.UserId == userId then return p end
	end
	return nil
end

-- Get character's HumanoidRootPart
local function getHRP(player: Player): BasePart?
	local char = player.Character
	if not char then return nil end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") then
		return hrp
	end
	return nil
end

-- Get character's Humanoid
local function getHumanoid(player: Player): Humanoid?
	local char = player.Character
	if not char then return nil end
	local h = char:FindFirstChildOfClass("Humanoid")
	if h and h:IsA("Humanoid") then
		return h
	end
	return nil
end

-- Forward declaration (stopCarrying is referenced in startCarrying's Heartbeat)
local stopCarrying: () -> ()

-- Start carrying: unanchor beam, create constraints, reduce speed
local function startCarrying()
	if isCarrying then return end
	local holderA = getHolder("HolderA")
	local holderB = getHolder("HolderB")
	if holderA == 0 or holderB == 0 then return end

	local playerA = getPlayerByUserId(holderA)
	local playerB = getPlayerByUserId(holderB)
	if not playerA or not playerB then return end

	local hrpA = getHRP(playerA)
	local hrpB = getHRP(playerB)
	if not hrpA or not hrpB then return end

	isCarrying = true

	-- Unanchor and disable collision so beam glides smoothly
	beam.Anchored = false
	beam.CanCollide = false
	beam:SetNetworkOwner(nil)  -- server-authoritative physics

	-- Attachment at beam center
	beamAttachment = Instance.new("Attachment")
	beamAttachment.Name = "CarryAttachment"
	beamAttachment.Parent = beam

	-- AlignPosition (OneAttachment mode) — moves beam to target position
	alignPos = Instance.new("AlignPosition")
	alignPos.Name = "CarryAlignPos"
	alignPos.Mode = Enum.PositionAlignmentMode.OneAttachment
	alignPos.Attachment0 = beamAttachment
	alignPos.MaxForce = 100000
	alignPos.MaxVelocity = 100
	alignPos.Responsiveness = 40
	alignPos.Parent = beam

	-- AlignOrientation (OneAttachment mode) — rotates beam to target orientation
	alignOri = Instance.new("AlignOrientation")
	alignOri.Name = "CarryAlignOri"
	alignOri.Mode = Enum.OrientationAlignmentMode.OneAttachment
	alignOri.Attachment0 = beamAttachment
	alignOri.MaxTorque = 100000
	alignOri.MaxAngularVelocity = 20
	alignOri.Responsiveness = 40
	alignOri.Parent = beam

	-- Reduce WalkSpeed for both carriers
	for _, p in ipairs({playerA, playerB}) do
		local humanoid = getHumanoid(p)
		if humanoid then
			originalWalkSpeeds[p] = humanoid.WalkSpeed
			humanoid.WalkSpeed = humanoid.WalkSpeed * SPEED_MULTIPLIER
		end
	end

	print("[Beam] Carrying started — beam lifted")

	-- Heartbeat: update beam target to midpoint between the two players
	carryConnection = RunService.Heartbeat:Connect(function()
		if not isCarrying then return end

		local pA = getPlayerByUserId(getHolder("HolderA"))
		local pB = getPlayerByUserId(getHolder("HolderB"))
		if not pA or not pB then
			-- A holder disappeared — drop everything
			stopCarrying()
			setHolder("HolderA", 0)
			setHolder("HolderB", 0)
			if pA then pA:SetAttribute("IsHoldingBeam", false) end
			if pB then pB:SetAttribute("IsHoldingBeam", false) end
			updatePrompts()
			broadcastState()
			return
		end

		local hA = getHRP(pA)
		local hB = getHRP(pB)
		if not hA or not hB then return end

		local posA = hA.Position
		local posB = hB.Position
		local midX = (posA.X + posB.X) / 2
		local midZ = (posA.Z + posB.Z) / 2
		local carryY = (posA.Y + posB.Y) / 2 - 0.5  -- hand height
		local midpoint = Vector3.new(midX, carryY, midZ)

		if alignPos then
			alignPos.Position = midpoint
		end
		if alignOri then
			-- +Z points toward player A (EndA holder); lookAt makes -Z face target, so look at B
			alignOri.CFrame = CFrame.lookAt(midpoint, Vector3.new(posB.X, carryY, posB.Z))
		end
	end)
end

-- Stop carrying: remove constraints, let beam fall, restore speed
stopCarrying = function()
	if not isCarrying then return end
	isCarrying = false

	if carryConnection then
		carryConnection:Disconnect()
		carryConnection = nil
	end

	if alignPos then alignPos:Destroy() end
	if alignOri then alignOri:Destroy() end
	if beamAttachment then beamAttachment:Destroy() end
	alignPos = nil
	alignOri = nil
	beamAttachment = nil

	-- Let beam fall to the ground, then re-anchor after settling
	beam.CanCollide = true
	beam.Anchored = false
	task.delay(1.5, function()
		if not isCarrying then
			beam.Anchored = true
		end
	end)

	-- Restore WalkSpeed for both players
	for player, originalSpeed in pairs(originalWalkSpeeds) do
		local humanoid = getHumanoid(player)
		if humanoid then
			humanoid.WalkSpeed = originalSpeed
		end
	end
	originalWalkSpeeds = {}

	print("[Beam] Carrying stopped — beam dropped")
end

-- Release a player's hold on the beam
local function releasePlayer(player: Player)
	local userId = player.UserId
	local holderA = getHolder("HolderA")
	local holderB = getHolder("HolderB")

	local wasHolding = (holderA == userId or holderB == userId)
	if not wasHolding then return end

	if isCarrying then
		-- Carrying was active: drop beam, clear both holders
		local playerA = getPlayerByUserId(holderA)
		local playerB = getPlayerByUserId(holderB)
		stopCarrying()
		setHolder("HolderA", 0)
		setHolder("HolderB", 0)
		if playerA then playerA:SetAttribute("IsHoldingBeam", false) end
		if playerB then playerB:SetAttribute("IsHoldingBeam", false) end
		print(string.format("[Beam] %s released — beam dropped, both holders cleared", player.Name))
	else
		-- Only one end was held: just clear that one
		if holderA == userId then
			setHolder("HolderA", 0)
			print(string.format("[Beam] %s released EndA", player.Name))
		else
			setHolder("HolderB", 0)
			print(string.format("[Beam] %s released EndB", player.Name))
		end
		player:SetAttribute("IsHoldingBeam", false)
	end

	updatePrompts()
	broadcastState()
end

-- Grab an end (server-authoritative validation)
local function grabEnd(player: Player, slot: string, otherSlot: string, endName: string)
	local userId = player.UserId

	if player:GetAttribute("DarknessLocked") == true then
		print(string.format("[Beam] %s is darkness-locked — cannot grab %s", player.Name, endName))
		return
	end

	-- Can't grab if already holding the other end
	if getHolder(otherSlot) == userId then
		print(string.format("[Beam] %s already holds %s", player.Name, otherSlot))
		return
	end

	-- Can't grab if someone else holds this end
	if getHolder(slot) ~= 0 then
		print(string.format("[Beam] %s already held by another player", slot))
		return
	end

	setHolder(slot, userId)
	print(string.format("[Beam] %s grabbed %s", player.Name, endName))

	-- Drop lantern if player has one
	if dropLanternEvent then
		dropLanternEvent:Fire(player)
	end

	-- Mark player as holding beam (client uses this to disable ProximityPrompts)
	player:SetAttribute("IsHoldingBeam", true)

	updatePrompts()
	broadcastState()

	-- If both ends are now held, start carrying
	if getHolder("HolderA") ~= 0 and getHolder("HolderB") ~= 0 then
		startCarrying()
	end
end

-- Prompt triggers → grab
promptA.Triggered:Connect(function(player: Player)
	grabEnd(player, "HolderA", "HolderB", "EndA")
end)

promptB.Triggered:Connect(function(player: Player)
	grabEnd(player, "HolderB", "HolderA", "EndB")
end)

-- Release via RemoteEvent (Q key from client)
if beamAction then
	beamAction.OnServerEvent:Connect(function(player: Player)
		releasePlayer(player)
	end)
end

-- Handle player disconnect
Players.PlayerRemoving:Connect(function(player: Player)
	releasePlayer(player)
end)

-- Handle player death → release
local function onCharacterAdded(player: Player, character: Model)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.Died:Connect(function()
			releasePlayer(player)
		end)
	end
end

for _, player in Players:GetPlayers() do
	player.CharacterAdded:Connect(function(char)
		onCharacterAdded(player, char)
	end)
	if player.Character then
		onCharacterAdded(player, player.Character)
	end
end

Players.PlayerAdded:Connect(function(player: Player)
	player.CharacterAdded:Connect(function(char)
		onCharacterAdded(player, char)
	end)
end)

-- Initial state
updatePrompts()
broadcastState()
print("[BeamPromptServer] Initialized — grab/release/carry system ready.")