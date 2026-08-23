--!strict
-- ServerScriptService.ShadeAIServer
-- Server-side AI for the Shade entity.
-- Every 0.5s, checks if any player is in darkness (battery dead, no lit lantern within 15 studs).
-- If so, activates and moves toward them at 8 studs/second.
-- When the player returns to light, the Shade retreats a few studs and deactivates.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

-- BindableEvent: fired when Shade reaches a player to down them
local shadeDownedPlayer = ServerScriptService:FindFirstChild("ShadeDownedPlayer")
if not shadeDownedPlayer then
	shadeDownedPlayer = Instance.new("BindableEvent")
	shadeDownedPlayer.Name = "ShadeDownedPlayer"
	shadeDownedPlayer.Parent = ServerScriptService
end

local shade = workspace:FindFirstChild("Shade")
if not shade then
	warn("[ShadeAI] Shade model not found in Workspace")
	return
end

-- ======================== Configuration ========================
local CHECK_INTERVAL = 0.5   -- seconds between darkness checks
local MOVE_SPEED = 8         -- studs per second
local RETREAT_DISTANCE = 5   -- studs to back up when player enters light
local ARRIVAL_THRESHOLD = 0.5 -- distance to consider "arrived" at retreat point
local DOWN_DISTANCE = 3       -- distance to trigger downing
-- ===============================================================

local targetPlayer: Player? = nil
local lastCheckTime = 0
local isRetreating = false
local retreatTargetPos: Vector3? = nil

-- Reset signal from SessionManager
local resetShade = ServerScriptService:FindFirstChild("ResetShade")
if not resetShade then
	resetShade = Instance.new("BindableEvent")
	resetShade.Name = "ResetShade"
	resetShade.Parent = ServerScriptService
end

resetShade.Event:Connect(function()
	targetPlayer = nil
	isRetreating = false
	retreatTargetPos = nil
	shade:SetAttribute("IsActive", false)
	print("[Shade] Reset — returning to idle state")
end)

-- Find a victim in darkness. With several people in the dark, the Shade preys
-- on the MOST ISOLATED one (furthest from any other player) — so sticking
-- together is safety and straggling gets you hunted. Solo play is unchanged.
local function findPlayerInDarkness(): Player?
	local candidates = {}
	for _, player in ipairs(Players:GetPlayers()) do
		if
			player:GetAttribute("InDarkness") == true
			and player:GetAttribute("Downed") ~= true
			and player:GetAttribute("RespawnGrace") ~= true
		then
			local char = player.Character
			local hrp = char and char:FindFirstChild("HumanoidRootPart")
			if hrp and hrp:IsA("BasePart") then
				table.insert(candidates, { player = player, pos = hrp.Position })
			end
		end
	end

	if #candidates == 0 then
		return nil
	end
	if #candidates == 1 then
		return candidates[1].player
	end

	-- Positions of everyone, to measure each candidate's isolation.
	local everyone = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local char = p.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		if hrp and hrp:IsA("BasePart") then
			table.insert(everyone, { player = p, pos = hrp.Position })
		end
	end

	local best: Player? = nil
	local bestScore = -1
	for _, c in ipairs(candidates) do
		local nearest = math.huge
		for _, other in ipairs(everyone) do
			if other.player ~= c.player then
				local d = (other.pos - c.pos).Magnitude
				if d < nearest then
					nearest = d
				end
			end
		end
		if nearest == math.huge then
			nearest = 0
		end
		if nearest > bestScore then
			bestScore = nearest
			best = c.player
		end
	end
	return best
end

-- Get a player's HumanoidRootPart position
local function getPlayerPos(player: Player): Vector3?
	local char = player.Character
	if not char then return nil end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hrp or not hrp:IsA("BasePart") then return nil end
	return hrp.Position
end

-- Move the Shade toward a target position on the XZ plane at MOVE_SPEED
local function moveToward(targetPos: Vector3, dt: number)
	local currentPivot = shade:GetPivot()
	local currentPos = currentPivot.Position
	local direction = Vector3.new(targetPos.X - currentPos.X, 0, targetPos.Z - currentPos.Z)
	local distance = direction.Magnitude
	if distance < 0.1 then return end

	local moveStep = math.min(MOVE_SPEED * dt, distance)
	local moveDir = direction.Unit
	local newPos = currentPos + moveDir * moveStep

	-- Face the direction of movement (keep Y level to not fight the float script)
	shade:PivotTo(CFrame.lookAt(newPos, newPos + moveDir))
end

-- Compute a retreat position: away from the player, RETREAT_DISTANCE studs back
local function computeRetreatPos(playerPos: Vector3): Vector3
	local shadePos = shade:GetPivot().Position
	local awayDir = Vector3.new(shadePos.X - playerPos.X, 0, shadePos.Z - playerPos.Z)
	if awayDir.Magnitude > 0.1 then
		return shadePos + awayDir.Unit * RETREAT_DISTANCE
	else
		-- Fallback: retreat in -Z direction
		return shadePos + Vector3.new(0, 0, -RETREAT_DISTANCE)
	end
end

-- Is any house weak point currently breached? (Fortify sets "Breached" on the
-- House model's window/door parts.) A breach = the Shade is loose inside.
local function isBreachOpen(): boolean
	local house = workspace:FindFirstChild("House")
	if not house then
		return false
	end
	for _, part in ipairs(house:GetChildren()) do
		if part:GetAttribute("Breached") == true then
			return true
		end
	end
	return false
end

-- Nearest living, non-downed player to the Shade (used while a breach is open).
local function findNearestPlayer(): Player?
	local shadePos = shade:GetPivot().Position
	local best: Player? = nil
	local bestDist = math.huge
	for _, p in ipairs(Players:GetPlayers()) do
		if p:GetAttribute("Downed") ~= true and p:GetAttribute("RespawnGrace") ~= true then
			local char = p.Character
			local hrp = char and char:FindFirstChild("HumanoidRootPart")
			if hrp and hrp:IsA("BasePart") then
				local d = (hrp.Position - shadePos).Magnitude
				if d < bestDist then
					bestDist = d
					best = p
				end
			end
		end
	end
	return best
end

-- Who the Shade goes after: if the house is breached it hunts the nearest
-- person (it's inside); otherwise it preys on the isolated player in darkness.
local function findVictim(): Player?
	if isBreachOpen() then
		return findNearestPlayer()
	end
	return findPlayerInDarkness()
end

-- ======================== Main loop ========================
RunService.Heartbeat:Connect(function(dt)
	local now = os.clock()

	-- ---- Periodic check every 0.5 seconds ----
	if now - lastCheckTime >= CHECK_INTERVAL then
		lastCheckTime = now

		if isRetreating then
			-- While retreating, check for a new victim (breach or darkness)
			local newTarget = findVictim()
			if newTarget then
				isRetreating = false
				retreatTargetPos = nil
				targetPlayer = newTarget
				shade:SetAttribute("IsActive", true)
				print("[Shade] New target found while retreating — pursuing " .. newTarget.Name)
			end

		elseif targetPlayer then
			-- Check if target is still in darkness
			if targetPlayer.Parent and (isBreachOpen() or targetPlayer:GetAttribute("InDarkness") == true) and targetPlayer:GetAttribute("Downed") ~= true and targetPlayer:GetAttribute("RespawnGrace") ~= true then
				-- Still a valid victim (breach open or in darkness) — keep pursuing
			else
				-- Target entered light — start retreating
				local playerPos = getPlayerPos(targetPlayer)
				if playerPos then
					retreatTargetPos = computeRetreatPos(playerPos)
				else
					retreatTargetPos = shade:GetPivot().Position + Vector3.new(0, 0, -RETREAT_DISTANCE)
				end
				isRetreating = true
				print("[Shade] Target entered light — retreating")
				targetPlayer = nil
			end

		else
			-- Idle — look for a victim (breach → nearest; else isolated-in-dark)
			local newTarget = findVictim()
			if newTarget then
				targetPlayer = newTarget
				shade:SetAttribute("IsActive", true)
				print("[Shade] Activated — pursuing " .. newTarget.Name)
			end
		end
	end

	-- ---- Continuous movement (every frame) ----
	if isRetreating and retreatTargetPos then
		moveToward(retreatTargetPos, dt)

		-- Check if retreat is complete
		local currentPos = shade:GetPivot().Position
		local flatDist = (Vector3.new(retreatTargetPos.X - currentPos.X, 0, retreatTargetPos.Z - currentPos.Z)).Magnitude
		if flatDist < ARRIVAL_THRESHOLD then
			isRetreating = false
			retreatTargetPos = nil
			shade:SetAttribute("IsActive", false)
			print("[Shade] Retreat complete — deactivated")
		end

	elseif targetPlayer then
		local pos = getPlayerPos(targetPlayer)
		if pos then
			-- Check if close enough to down the player
			local shadePos = shade:GetPivot().Position
			local flatDist = (Vector3.new(pos.X - shadePos.X, 0, pos.Z - shadePos.Z)).Magnitude
			if flatDist <= DOWN_DISTANCE then
				-- Only fire the downed event if the player is not already downed
				if targetPlayer:GetAttribute("Downed") ~= true then
					shadeDownedPlayer:Fire(targetPlayer)
					print("[Shade] Reached target — player downed")
				end
				-- Always retreat after reaching the player to prevent camping
				retreatTargetPos = computeRetreatPos(pos)
				isRetreating = true
				targetPlayer = nil
				shade:SetAttribute("IsActive", false)
			else
				moveToward(pos, dt)
			end
		end
	end
end)