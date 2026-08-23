--[[
	Nightfall Hollow — hub upgrades economy (spec system #9).
	Rojo: Upgrades.server.lua -> Script in ServerScriptService/Shade.

	Spend Ember on three upgrades. ALL validation is server-side (KRAVSPEC §7:
	never trust the client). Costs use the Tier curve from §4.

	Exposes two RemoteFunctions in ReplicatedStorage for the future hub UI:
	    NightfallGetShop()          -> { ember = n, catalog = {...}, owned = {...} }
	    NightfallBuyUpgrade(id)     -> { ok = bool, reason = str, ember = n }

	Testing without UI: type in the chat  /buy lantern   (or pockets/barricade)
	to purchase, then check Ember persists across rejoin. Remove the chat hook
	before publishing.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DataStore = require(script.Parent:WaitForChild("DataStore"))
local Analytics = require(script.Parent:WaitForChild("Analytics"))

-- Catalog: single-purchase upgrades. Costs from KRAVSPEC §4 tiers.
local CATALOG = {
	lantern = { name = "Bättre lykta", cost = 150, tier = 1 },
	pockets = { name = "Deep Pockets", cost = 400, tier = 2 },
	barricade = { name = "Barrikader", cost = 1200, tier = 3 },
}

-- Mirror owned upgrades onto player attributes so any script (Fortify, the
-- lantern, battery carry, etc.) can react without touching the DataStore.
local UPG_ATTR = {
	lantern = "UpgLantern",
	pockets = "UpgPockets",
	barricade = "UpgBarricade",
}

local function applyUpgradeAttributes(player)
	if not DataStore.IsLoaded(player) then
		return
	end
	local profile = DataStore.Get(player)
	local owned = profile.upgrades or {}
	for id, attr in pairs(UPG_ATTR) do
		player:SetAttribute(attr, owned[id] == true)
	end
end

-- Server-side query other scripts can use.
_G.NightfallHasUpgrade = function(player, upgradeId)
	if not player or not DataStore.IsLoaded(player) then
		return false
	end
	local profile = DataStore.Get(player)
	return (profile.upgrades or {})[tostring(upgradeId)] == true
end

-- Attempt a purchase, server-validated. Returns a result table.
local function buy(player, upgradeId)
	local def = CATALOG[upgradeId]
	if not def then
		return { ok = false, reason = "unknown_upgrade" }
	end
	if not DataStore.IsLoaded(player) then
		return { ok = false, reason = "data_not_loaded" }
	end

	local profile = DataStore.Get(player)
	profile.upgrades = profile.upgrades or {}

	if profile.upgrades[upgradeId] then
		return { ok = false, reason = "already_owned", ember = profile.ember }
	end
	if profile.ember < def.cost then
		return { ok = false, reason = "not_enough_ember", ember = profile.ember }
	end

	profile.ember -= def.cost
	profile.upgrades[upgradeId] = true
	DataStore.SaveAll(false) -- persist the purchase immediately
	applyUpgradeAttributes(player) -- effect takes hold immediately

	Analytics.Log(player, "upgrade_purchased", {
		upgrade = upgradeId,
		tier = def.tier,
		ember_spent = def.cost,
		sessions_played = profile.sessionsPlayed,
	})

	print(("[Upgrades] %s köpte '%s' för %d Ember (kvar: %d)"):format(player.Name, def.name, def.cost, profile.ember))
	return { ok = true, ember = profile.ember, upgrade = upgradeId }
end

-- RemoteFunctions for the future hub UI.
local function makeRemote(name)
	local rf = ReplicatedStorage:FindFirstChild(name)
	if not rf then
		rf = Instance.new("RemoteFunction")
		rf.Name = name
		rf.Parent = ReplicatedStorage
	end
	return rf
end

makeRemote("NightfallBuyUpgrade").OnServerInvoke = function(player, upgradeId)
	return buy(player, tostring(upgradeId))
end

-- Server-side API so other server scripts (self-test, future session-end
-- earning hook) can run a purchase. OnServerInvoke can't be read back, so
-- expose the function directly.
_G.NightfallBuy = function(player, upgradeId)
	return buy(player, tostring(upgradeId))
end

makeRemote("NightfallGetShop").OnServerInvoke = function(player)
	local profile = DataStore.IsLoaded(player) and DataStore.Get(player) or nil
	return {
		ember = profile and profile.ember or 0,
		catalog = CATALOG,
		owned = profile and profile.upgrades or {},
	}
end

-- Dev/test chat commands. Remove this whole block before publishing.
--   /grant 500      -> give yourself Ember (Studio only, so the economy is
--                      testable in one sitting; a fresh profile starts at 0).
--   /buy lantern    -> purchase an upgrade (pockets / barricade too).
-- /grant is hard-gated to Studio (RunService:IsStudio) so it can never run
-- in a live game even if this block is shipped by mistake.
local RunService = game:GetService("RunService")

local function handleDevCommand(player, message)
	local amount = message:match("^/grant%s+(%d+)$")
	if amount then
		if not RunService:IsStudio() then
			return -- never grant Ember in a live game
		end
		if not DataStore.IsLoaded(player) then
			print("[Upgrades] /grant ignored: data not loaded yet")
			return
		end
		local profile = DataStore.Get(player)
		profile.ember += tonumber(amount)
		DataStore.SaveAll(false)
		print(("[Upgrades] /grant %s -> %s now has %d Ember (Studio only)"):format(amount, player.Name, profile.ember))
		return
	end

	local id = message:match("^/buy%s+(%w+)$")
	if id then
		local result = buy(player, id)
		print(("[Upgrades] /buy %s -> %s"):format(id, result.ok and "OK" or result.reason))
	end
end

Players.PlayerAdded:Connect(function(player)
	-- Once this player's profile is loaded, publish their upgrade attributes.
	task.spawn(function()
		local t = 0
		while not DataStore.IsLoaded(player) and t < 30 do
			task.wait(0.2)
			t += 0.2
		end
		applyUpgradeAttributes(player)
	end)

	player.Chatted:Connect(function(message)
		handleDevCommand(player, message)
	end)
end)

print("[Upgrades] Nightfall Hollow hub economy online (system #9).")
