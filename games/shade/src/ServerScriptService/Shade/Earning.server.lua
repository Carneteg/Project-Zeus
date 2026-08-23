--[[
	Nightfall Hollow — Ember earning bridge (system #7, integrated).
	Rojo: Earning.server.lua -> Script in ServerScriptService/Shade.

	Exposes _G.NightfallAwardEmber so the top-level SessionManager (the real
	one, owned by Tobias) can award Ember when a night is survived — without
	duplicating economy logic or running a competing timer. Award -> save ->
	visible Ember counter, plus a session_end analytics event.

	SessionManager calls this at dawn for each survivor:
	    if _G.NightfallAwardEmber then _G.NightfallAwardEmber(player, 100) end
	The call is guarded there, so if this bridge isn't loaded it's a no-op.
]]

local Players = game:GetService("Players")
local DataStore = require(script.Parent:WaitForChild("DataStore"))
local Analytics = require(script.Parent:WaitForChild("Analytics"))

local SURVIVE_EMBER_DEFAULT = 100

_G.NightfallAwardEmber = function(player, amount)
	if typeof(player) ~= "Instance" or not player:IsA("Player") then
		return false
	end
	if not DataStore.IsLoaded(player) then
		return false
	end
	amount = tonumber(amount) or SURVIVE_EMBER_DEFAULT
	local profile = DataStore.Get(player)
	profile.ember += amount
	DataStore.SaveAll(false) -- persists + refreshes the Ember leaderstat
	Analytics.Log(player, "session_end", {
		survived = true,
		ember_earned = amount,
		ember_total = profile.ember,
		level = profile.level,
	})
	print(
		("[Earning] %s överlevde natten: +%d Ember (totalt %d)"):format(
			player.Name,
			amount,
			profile.ember
		)
	)
	return true
end

print("[Earning] Nightfall Hollow earning bridge online (_G.NightfallAwardEmber).")
