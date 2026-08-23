--[[
	Nightfall Hollow — session payout (spec system #7).
	Rojo: SessionManager.server.lua -> Script in ServerScriptService/Shade.

	Awards Ember at the end of a night and persists it via the DataStore
	(system #8). Ember values from KRAVSPEC §4:
	    Survived the night = 100   (Death = 40 — wired when #6 reports deaths)
	    Daily first session bonus = +50   (added in a later pass)

	IMPORTANT — standalone for now:
	This runs its OWN test timer so the earn→save→persist chain works on its
	own and can be verified today. When we wire it to the real day/night
	system (#3), replace the timer loop below with a call to EndSession()
	from your Nightfall/dawn signal. Everything else stays the same.

	All economy is server-side (KRAVSPEC §7: never trust the client).
]]

local Players = game:GetService("Players")
local DataStore = require(script.Parent:WaitForChild("DataStore"))
local Analytics = require(script.Parent:WaitForChild("Analytics"))

local SESSION_SECONDS = 120     -- placeholder night length for testing
local SURVIVE_EMBER = 100

-- Award end-of-night Ember to everyone whose data is loaded, then save.
local function endSession()
	local awarded = 0
	for _, player in ipairs(Players:GetPlayers()) do
		if DataStore.IsLoaded(player) then
			local profile = DataStore.Get(player)
			profile.ember += SURVIVE_EMBER
			awarded += 1
			print(("[Session] %s överlevde natten: +%d Ember (totalt %d)")
				:format(player.Name, SURVIVE_EMBER, profile.ember))
			Analytics.Log(player, "session_end", {
				survived = true,
				ember_earned = SURVIVE_EMBER,
				ember_total = profile.ember,
				level = profile.level,
			})
		end
	end
	if awarded > 0 then
		DataStore.SaveAll(false)   -- persist immediately after payout
		print(("[Session] Natten slut. Betalade ut till %d spelare, sparat.")
			:format(awarded))
	end
end

-- Public hook for the real day/night system (#3) to call instead of the timer.
_G.NightfallEndSession = endSession

-- Standalone test loop. Remove/disable once wired to the real day/night.
task.spawn(function()
	while true do
		task.wait(SESSION_SECONDS)
		endSession()
	end
end)

print("[Session] Nightfall Hollow session payout online (system #7, test timer).")
