--[[
	Nightfall Hollow — persistent player data (spec system #8, highest risk).

	Design goals from KRAVSPEC §7:
	- Session locking: the same profile can't be written by two servers at once.
	- Retry with backoff on every DataStore call.
	- NEVER start a player at zero on a read failure — deny/kick instead.
	- Autosave periodically, not only on leave.

	This is a ModuleScript (Rojo: DataStore.lua -> ModuleScript "DataStore").
	It is driven by DataInit.server.lua, which wires PlayerAdded/Removing and
	BindToClose. Other server systems get a player's data with:
	    local DataStore = require(path.to.DataStore)
	    local profile = DataStore.Get(player)   -- table, or nil if not loaded
	    profile.ember += 100                      -- just mutate; autosave persists

	Requires "Enable Studio Access to API Services" (Game Settings → Security)
	to test in Studio.
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")

local STORE_NAME = "NightfallHollow_PlayerData_v1"
local KEY_PREFIX = "player_"
local LOCK_STALE_SECONDS = 600      -- a lock older than this is considered dead
local MAX_ATTEMPTS = 4
local store = DataStoreService:GetDataStore(STORE_NAME)

-- Default profile for a brand-new player. Keep additive; never remove fields.
local DEFAULT_DATA = {
	ember = 0,
	level = 1,
	sessionsPlayed = 0,
	upgrades = {},        -- e.g. { lantern = 1 }
	createdAt = 0,
	updatedAt = 0,
}

local DataStore = {}

-- In-memory profiles for players currently on this server.
local profiles = {}       -- [userId] = data table
local loaded = {}         -- [userId] = true once successfully loaded
local mock = {}           -- [userId] = true when running on a Studio in-memory
                          -- fallback (unpublished place / DataStore unavailable)

local function keyFor(userId)
	return KEY_PREFIX .. tostring(userId)
end

local function deepCopy(t)
	local c = {}
	for k, v in pairs(t) do
		c[k] = (type(v) == "table") and deepCopy(v) or v
	end
	return c
end

-- Fill in any missing default fields on an existing profile (safe migrations).
local function reconcile(data)
	for k, v in pairs(DEFAULT_DATA) do
		if data[k] == nil then
			data[k] = (type(v) == "table") and deepCopy(v) or v
		end
	end
	return data
end

-- Run a DataStore call with retries + backoff. Returns ok, result.
local function attempt(fn)
	local lastErr
	for i = 1, MAX_ATTEMPTS do
		local ok, res = pcall(fn)
		if ok then
			return true, res
		end
		lastErr = res
		task.wait(2 ^ (i - 1))   -- 1s, 2s, 4s, 8s
	end
	return false, lastErr
end

-- This server's identity, used for the session lock.
local function serverId()
	return game.JobId ~= "" and game.JobId or "studio"
end

-- Mirror a player's Ember into a leaderstat so it shows in the top-right
-- player list and updates live on every save. This makes the economy visible
-- (a real feature) and self-verifying in a playtest.
local function syncStat(userId)
	local player = Players:GetPlayerByUserId(userId)
	if not player then
		return
	end
	local data = profiles[userId]
	if not data then
		return
	end
	local stats = player:FindFirstChild("leaderstats")
	if not stats then
		stats = Instance.new("Folder")
		stats.Name = "leaderstats"
		stats.Parent = player
	end
	local ember = stats:FindFirstChild("Ember")
	if not ember then
		ember = Instance.new("IntValue")
		ember.Name = "Ember"
		ember.Parent = stats
	end
	ember.Value = data.ember or 0
end

-- Public: create/refresh the visible Ember leaderstat for a player.
function DataStore.SyncStats(player)
	syncStat(player.UserId)
end

--[[
	Load with an atomic session lock via UpdateAsync:
	- If no record: create default, stamp our lock.
	- If record locked by a live lock (fresh): refuse (return nil, "locked").
	- If lock is stale or ours: take it and return the data.
	Returns: data table on success, or nil + reason on failure.
]]
local function loadLocked(userId)
	local now = os.time()
	local resultData
	local refused

	local ok, err = attempt(function()
		store:UpdateAsync(keyFor(userId), function(record)
			record = record or { data = deepCopy(DEFAULT_DATA), lock = nil }
			record.data = reconcile(record.data or deepCopy(DEFAULT_DATA))

			local lock = record.lock
			if lock and (now - lock.time) < LOCK_STALE_SECONDS
				and lock.owner ~= serverId() then
				-- Someone else holds a fresh lock.
				refused = true
				return nil   -- abort this write, keep record unchanged
			end

			record.lock = { owner = serverId(), time = now }
			resultData = deepCopy(record.data)
			return record
		end)
	end)

	if not ok then
		return nil, "datastore_error: " .. tostring(err)
	end
	if refused then
		return nil, "locked"
	end
	return resultData
end

-- Save current in-memory data and (optionally) release the lock.
local function saveData(userId, releaseLock)
	local data = profiles[userId]
	if not data then
		return true
	end
	syncStat(userId)   -- keep the visible Ember counter current on every save
	if mock[userId] then
		-- Studio in-memory profile: nothing to persist (no published place).
		return true
	end
	data.updatedAt = os.time()

	local ok, err = attempt(function()
		store:UpdateAsync(keyFor(userId), function(record)
			record = record or {}
			record.data = data
			if releaseLock then
				record.lock = nil
			else
				record.lock = { owner = serverId(), time = os.time() }
			end
			return record
		end)
	end)
	return ok, err
end

-- Public: load a player. Returns true on success; false + reason otherwise.
function DataStore.Load(player)
	local userId = player.UserId

	-- One retry loop for a "locked" state (another server still releasing).
	for i = 1, 3 do
		local data, reason = loadLocked(userId)
		if data then
			if data.createdAt == 0 then
				data.createdAt = os.time()
			end
			profiles[userId] = data
			loaded[userId] = true
			return true
		end
		if reason ~= "locked" then
			return false, reason
		end
		task.wait(3)   -- wait for the other server to release, then retry
	end

	return false, "locked_timeout"
end

--[[
	Studio dev fallback. Roblox DataStores don't work in an UNPUBLISHED place
	(PlaceId 0), so DataStore.Load fails in a fresh Studio file. Rather than
	kick the developer (which is correct for a live game), start an in-memory
	profile so the whole gameplay loop is testable in Studio. Data is NOT
	persisted here (SaveAll is a no-op for mock profiles) — that's the one
	thing that still needs the place published. Caller must gate this to
	RunService:IsStudio(); it never runs in a live server.
]]
function DataStore.UseMock(player)
	local userId = player.UserId
	local data = deepCopy(DEFAULT_DATA)
	data.createdAt = os.time()
	data.updatedAt = os.time()
	profiles[userId] = data
	loaded[userId] = true
	mock[userId] = true
	return data
end

-- Public: is this player's profile a Studio in-memory mock (not persisted)?
function DataStore.IsMock(player)
	return mock[player.UserId] == true
end

-- Public: get a player's data table (mutate it directly). nil if not loaded.
function DataStore.Get(player)
	return profiles[player.UserId]
end

-- Public: is this player's data safely loaded?
function DataStore.IsLoaded(player)
	return loaded[player.UserId] == true
end

-- Public: save + release lock when a player leaves.
function DataStore.Release(player)
	local userId = player.UserId
	if not loaded[userId] then
		return
	end
	saveData(userId, true)
	profiles[userId] = nil
	loaded[userId] = nil
	mock[userId] = nil
end

-- Public: save everyone (autosave / shutdown), keeping the lock.
function DataStore.SaveAll(releaseLock)
	for userId in pairs(profiles) do
		saveData(userId, releaseLock == true)
	end
end

return DataStore
