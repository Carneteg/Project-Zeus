--!strict
-- ServerScriptService.ShadeAIServer
-- Server-side AI for a POOL of Shades.
--
-- The number of active Shades scales with the night: night N runs N Shades
-- (so 3 Shades on night 3, 5 Shades on night 5). Shade #1 is the hand-built
-- workspace.Shade; the rest are clones of it, tagged with the "IsShade"
-- attribute so clients (proximity dread) can find them all.
--
-- Each Shade hunts independently: while the house is breached it chases the
-- nearest living player (it's loose inside); otherwise it preys on the most
-- isolated player standing in darkness. Multiple Shades prefer DIFFERENT
-- victims each tick, so a pack spreads across the map instead of dogpiling one
-- person. When a Shade reaches its victim it downs them, then retreats to avoid
-- camping.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

-- BindableEvent: fired when a Shade reaches a player to down them
local shadeDownedPlayer = ServerScriptService:FindFirstChild("ShadeDownedPlayer")
if not shadeDownedPlayer then
	shadeDownedPlayer = Instance.new("BindableEvent")
	shadeDownedPlayer.Name = "ShadeDownedPlayer"
	shadeDownedPlayer.Parent = ServerScriptService
end

local primary = workspace:FindFirstChild("Shade") :: Model?
if not primary then
	warn("[ShadeAI] Shade model not found in Workspace")
	return
end

-- ======================== Configuration ========================
local CHECK_INTERVAL = 0.5 -- seconds between targeting decisions
local MOVE_SPEED = 8 -- studs per second
local RETREAT_DISTANCE = 5 -- studs to back up when a victim reaches light
local ARRIVAL_THRESHOLD = 0.5 -- distance to consider "arrived" at a retreat point
local DOWN_DISTANCE = 3 -- distance to trigger downing
local SHADE_START_POS = Vector3.new(0, 0, -20)
local SPAWN_SPREAD = 8 -- studs between Shades at their start positions
local DOOR_ATTACK_RANGE = 4 -- studs; how close to a closed door before clawing
local DOOR_DPS = 20 -- door HP the Shade removes per second (~3s to break)
local MOVE_SPEED_PER_NIGHT = 0.8 -- extra studs/sec per night (escalation)
-- ===============================================================

-- The Shades get faster each night: base speed plus a per-night bump.
local function currentMoveSpeed(): number
	local night = (workspace:GetAttribute("NightNumber") or 1) :: number
	return MOVE_SPEED + (night - 1) * MOVE_SPEED_PER_NIGHT
end

-- A pristine copy taken before the AI moves anything, used to spawn extras.
local template = primary:Clone() :: Model

type ShadeState = {
	model: Model,
	target: Player?,
	retreating: boolean,
	retreatPos: Vector3?,
}

local states: { ShadeState } = {}

-- ======================== Geometry helpers ========================
local function getPlayerPos(player: Player): Vector3?
	local char = player.Character
	if not char then
		return nil
	end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hrp or not hrp:IsA("BasePart") then
		return nil
	end
	return hrp.Position
end

-- Move a Shade toward a target position on the XZ plane at MOVE_SPEED.
-- Y is left alone so it doesn't fight the float script.
local function moveToward(model: Model, targetPos: Vector3, dt: number)
	local currentPos = model:GetPivot().Position
	local direction = Vector3.new(targetPos.X - currentPos.X, 0, targetPos.Z - currentPos.Z)
	local distance = direction.Magnitude
	if distance < 0.1 then
		return
	end
	local moveStep = math.min(currentMoveSpeed() * dt, distance)
	local moveDir = direction.Unit
	local newPos = currentPos + moveDir * moveStep
	model:PivotTo(CFrame.lookAt(newPos, newPos + moveDir))
end

local function computeRetreatPos(model: Model, playerPos: Vector3): Vector3
	local shadePos = model:GetPivot().Position
	local awayDir = Vector3.new(shadePos.X - playerPos.X, 0, shadePos.Z - playerPos.Z)
	if awayDir.Magnitude > 0.1 then
		return shadePos + awayDir.Unit * RETREAT_DISTANCE
	end
	return shadePos + Vector3.new(0, 0, -RETREAT_DISTANCE)
end

-- Is any house weak point currently breached? A breach = a Shade is loose inside.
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

-- Is a position sheltered inside a lit fixture's safe radius? Lit fixtures
-- (BuildableLights sets "IsSafeLight" + "Lit" + "SafeRadius") are safe rooms the
-- Shade will not hunt into.
local function isInSafeLight(pos: Vector3?): boolean
	if not pos then
		return false
	end
	local house = workspace:FindFirstChild("House")
	local folder = house and house:FindFirstChild("Lights")
	if not folder then
		return false
	end
	for _, l in ipairs(folder:GetChildren()) do
		if l:IsA("BasePart") and l:GetAttribute("IsSafeLight") == true and l:GetAttribute("Lit") == true then
			local r = (l:GetAttribute("SafeRadius") or 12) :: number
			if (Vector3.new(pos.X - l.Position.X, 0, pos.Z - l.Position.Z)).Magnitude <= r then
				return true
			end
		end
	end
	return false
end

-- ======================== Victim selection ========================
-- All selectors prefer a player NOT already claimed by another Shade this tick,
-- falling back to a claimed one only if that's the only victim available.

-- Nearest living, non-downed player to this Shade (used while a breach is open).
local function findNearestPlayer(model: Model, avoid: { [Player]: boolean }): Player?
	local shadePos = model:GetPivot().Position
	local best: Player?, bestDist = nil, math.huge
	local fallback: Player?, fallbackDist = nil, math.huge
	for _, p in ipairs(Players:GetPlayers()) do
		if p:GetAttribute("Downed") ~= true and p:GetAttribute("RespawnGrace") ~= true then
			local pos = getPlayerPos(p)
			if pos and not isInSafeLight(pos) then
				local d = (pos - shadePos).Magnitude
				if avoid[p] then
					if d < fallbackDist then
						fallbackDist, fallback = d, p
					end
				elseif d < bestDist then
					bestDist, best = d, p
				end
			end
		end
	end
	return best or fallback
end

-- Most isolated player in darkness (furthest from any teammate) — straggling
-- gets you hunted, sticking together is safety. Solo play is unaffected.
local function findPlayerInDarkness(avoid: { [Player]: boolean }): Player?
	local candidates = {}
	for _, player in ipairs(Players:GetPlayers()) do
		if
			player:GetAttribute("InDarkness") == true
			and player:GetAttribute("Downed") ~= true
			and player:GetAttribute("RespawnGrace") ~= true
		then
			local pos = getPlayerPos(player)
			if pos and not isInSafeLight(pos) then
				table.insert(candidates, { player = player, pos = pos })
			end
		end
	end
	if #candidates == 0 then
		return nil
	end

	local everyone = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local pos = getPlayerPos(p)
		if pos then
			table.insert(everyone, { player = p, pos = pos })
		end
	end

	local function isolation(c): number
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
		return nearest
	end

	local best: Player?, bestScore = nil, -1
	local fallback: Player?, fallbackScore = nil, -1
	for _, c in ipairs(candidates) do
		local score = isolation(c)
		if avoid[c.player] then
			if score > fallbackScore then
				fallbackScore, fallback = score, c.player
			end
		elseif score > bestScore then
			bestScore, best = score, c.player
		end
	end
	return best or fallback
end

-- Who a Shade goes after: if the house is breached it hunts the nearest person
-- (it's inside); otherwise it preys on an isolated player in darkness.
local function findVictim(model: Model, avoid: { [Player]: boolean }): Player?
	if isBreachOpen() then
		return findNearestPlayer(model, avoid)
	end
	return findPlayerInDarkness(avoid)
end

-- ======================== Interior-door navigation ========================
-- The house is split into rooms by interior walls, each with a doorway holding
-- a door (InteriorDoors sets attribute "IsDoor"; the doorway sits on the wall's
-- Z line). To reach a victim in another room the Shade heads for the doorway;
-- a CLOSED door there must be clawed through first.

-- The interior door on the first wall strictly between fromZ and toZ (nearest to
-- fromZ in the direction of travel), or nil if the victim is in the same room.
local function nextWallDoor(fromZ: number, toZ: number): BasePart?
	local house = workspace:FindFirstChild("House")
	local folder = house and house:FindFirstChild("Doors")
	if not folder then
		return nil
	end
	local best: BasePart?, bestDist = nil, math.huge
	for _, d in ipairs(folder:GetChildren()) do
		if d:IsA("BasePart") and d:GetAttribute("IsDoor") == true then
			local wz = d.Position.Z
			if (fromZ - wz) * (toZ - wz) < 0 then -- wall lies strictly between
				local dist = math.abs(wz - fromZ)
				if dist < bestDist then
					bestDist, best = dist, d
				end
			end
		end
	end
	return best
end

-- Move a Shade toward its victim, respecting interior doors. If a closed door
-- is on the way, claw it (reduce HP) until it bursts; otherwise route through
-- the open doorway, or straight to the victim when they share a room.
local function pursueThroughDoors(model: Model, shadePos: Vector3, victimPos: Vector3, dt: number)
	local door = nextWallDoor(shadePos.Z, victimPos.Z)
	if door then
		local dpos = door.Position
		if door:GetAttribute("Closed") == true then
			local flat = (Vector3.new(dpos.X - shadePos.X, 0, dpos.Z - shadePos.Z)).Magnitude
			if flat <= DOOR_ATTACK_RANGE then
				local hp = (door:GetAttribute("HP") or 0) :: number
				door:SetAttribute("HP", math.max(0, hp - DOOR_DPS * dt)) -- InteriorDoors bursts it at 0
			else
				moveToward(model, dpos, dt) -- close in on the door to claw it
			end
		else
			moveToward(model, dpos, dt) -- head through the open doorway
		end
	else
		moveToward(model, victimPos, dt) -- same room — chase directly
	end
end

-- ======================== Pool management ========================
-- Spread the current Shades along a line around the start position.
local function positionShades()
	local n = #states
	for i, s in ipairs(states) do
		if s.model.Parent then
			local offset = (i - (n + 1) / 2) * SPAWN_SPREAD
			s.model:PivotTo(CFrame.new(SHADE_START_POS + Vector3.new(offset, 0, 0)))
		end
	end
end

local function deactivateAll()
	for _, s in ipairs(states) do
		s.target = nil
		s.retreating = false
		s.retreatPos = nil
		if s.model.Parent then
			s.model:SetAttribute("IsActive", false)
		end
	end
end

-- Grow or shrink the pool to `n` Shades (never below 1; never destroys primary).
local function resizePool(n: number)
	n = math.max(1, math.floor(n))

	while #states < n do
		local index = #states + 1
		local clone = template:Clone() :: Model
		clone.Name = "Shade" .. index
		clone:SetAttribute("IsShade", true)
		clone:SetAttribute("IsActive", false)
		clone:PivotTo(CFrame.new(SHADE_START_POS))
		clone.Parent = workspace
		table.insert(states, { model = clone, target = nil, retreating = false, retreatPos = nil })
	end

	while #states > n and #states > 1 do
		local s = table.remove(states)
		if s and s.model and s.model ~= primary and s.model.Parent then
			s.model:Destroy()
		end
	end

	deactivateAll()
	positionShades()
	print(("[Shade] Pool resized to %d shade(s)"):format(#states))
end

-- ======================== Reset wiring ========================
local resetShade = ServerScriptService:FindFirstChild("ResetShade")
if not resetShade then
	resetShade = Instance.new("BindableEvent")
	resetShade.Name = "ResetShade"
	resetShade.Parent = ServerScriptService
end

resetShade.Event:Connect(function()
	deactivateAll()
	positionShades()
	print("[Shade] Reset — all shades idle")
end)

-- ======================== Startup ========================
primary:SetAttribute("IsShade", true)
table.insert(states, { model = primary, target = nil, retreating = false, retreatPos = nil })
resizePool(workspace:GetAttribute("NightNumber") or 1)

-- Rescale the pool whenever the night changes (SessionManager sets NightNumber).
workspace:GetAttributeChangedSignal("NightNumber"):Connect(function()
	resizePool(workspace:GetAttribute("NightNumber") or 1)
end)

-- ======================== Main loop ========================
local lastCheckTime = 0

RunService.Heartbeat:Connect(function(dt)
	local now = os.clock()
	local doCheck = (now - lastCheckTime >= CHECK_INTERVAL)
	if doCheck then
		lastCheckTime = now
	end

	-- Which players are already spoken for this tick (so shades spread out).
	local claimed: { [Player]: boolean } = {}
	for _, s in ipairs(states) do
		if s.target then
			claimed[s.target] = true
		end
	end

	for _, s in ipairs(states) do
		local model = s.model
		if not model.Parent then
			continue
		end

		-- ---- Targeting decision (every CHECK_INTERVAL) ----
		if doCheck then
			if s.retreating then
				local newTarget = findVictim(model, claimed)
				if newTarget then
					s.retreating = false
					s.retreatPos = nil
					s.target = newTarget
					claimed[newTarget] = true
					model:SetAttribute("IsActive", true)
				end
			elseif s.target then
				local tp = s.target
				local stillValid = tp.Parent ~= nil
					and (isBreachOpen() or tp:GetAttribute("InDarkness") == true)
					and tp:GetAttribute("Downed") ~= true
					and tp:GetAttribute("RespawnGrace") ~= true
					and not isInSafeLight(getPlayerPos(tp))
				if not stillValid then
					local pp = getPlayerPos(tp)
					s.retreatPos = pp and computeRetreatPos(model, pp)
						or (model:GetPivot().Position + Vector3.new(0, 0, -RETREAT_DISTANCE))
					s.retreating = true
					s.target = nil
				end
			else
				local newTarget = findVictim(model, claimed)
				if newTarget then
					s.target = newTarget
					claimed[newTarget] = true
					model:SetAttribute("IsActive", true)
				end
			end
		end

		-- ---- Movement (every frame) ----
		if s.retreating and s.retreatPos then
			moveToward(model, s.retreatPos, dt)
			local cp = model:GetPivot().Position
			local flat = (Vector3.new(s.retreatPos.X - cp.X, 0, s.retreatPos.Z - cp.Z)).Magnitude
			if flat < ARRIVAL_THRESHOLD then
				s.retreating = false
				s.retreatPos = nil
				model:SetAttribute("IsActive", false)
			end
		elseif s.target then
			local pos = getPlayerPos(s.target)
			if pos then
				local sp = model:GetPivot().Position
				local flat = (Vector3.new(pos.X - sp.X, 0, pos.Z - sp.Z)).Magnitude
				if flat <= DOWN_DISTANCE then
					if s.target:GetAttribute("Downed") ~= true then
						shadeDownedPlayer:Fire(s.target)
						print("[Shade] Reached target — player downed")
					end
					s.retreatPos = computeRetreatPos(model, pos)
					s.retreating = true
					s.target = nil
					model:SetAttribute("IsActive", false)
				else
					pursueThroughDoors(model, sp, pos, dt)
				end
			end
		end
	end
end)

print("[ShadeAI] Multi-shade AI online — pool scales with the night.")
