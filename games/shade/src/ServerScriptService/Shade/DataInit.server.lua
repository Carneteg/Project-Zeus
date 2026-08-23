--[[
	Nightfall Hollow — wires the DataStore module to player lifecycle.
	Rojo: DataInit.server.lua -> Script in ServerScriptService/Shade.

	- On join: load the profile. If load fails (never zero-wipe), kick the
	  player with a clear message instead of starting them fresh.
	- Every 60s: autosave everyone (keeps the lock).
	- On leave: save + release the lock.
	- On server close: save everyone and release locks.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local DataStore = require(script.Parent:WaitForChild("DataStore"))
local Analytics = require(script.Parent:WaitForChild("Analytics"))

local AUTOSAVE_SECONDS = 60

local function onPlayerAdded(player)
	local ok, reason = DataStore.Load(player)
	if not ok then
		if RunService:IsStudio() then
			-- Studio dev fallback: DataStores don't work in an unpublished
			-- place, so use an in-memory profile instead of kicking, so the
			-- gameplay loop is testable. NOT persisted — publish for that.
			DataStore.UseMock(player)
			warn(("[Data] STUDIO-LÄGE: kunde inte nå DataStore (%s) — kör " ..
				"med tillfällig profil i minnet. Framsteg SPARAS INTE förrän " ..
				"spelet publicerats till Roblox."):format(tostring(reason)))
		else
			-- Live game: never start blank (would risk overwriting real
			-- progress). Kick with a clear message.
			player:Kick(
				"Kunde inte ladda dina sparade framsteg (" .. tostring(reason) ..
				"). Inget har gått förlorat — försök ansluta igen om en stund."
			)
			return
		end
	end

	local profile = DataStore.Get(player)
	profile.sessionsPlayed += 1
	DataStore.SyncStats(player)   -- show the Ember counter immediately on join
	print(("[Data] Laddade %s | ember=%d level=%d sessions=%d")
		:format(player.Name, profile.ember, profile.level, profile.sessionsPlayed))

	Analytics.Log(player, "session_start", {
		party_size = #Players:GetPlayers(),
		is_new = profile.sessionsPlayed == 1,
		level = profile.level,
	})
end

Players.PlayerAdded:Connect(onPlayerAdded)
-- Handle players who joined before this script ran.
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, player)
end

Players.PlayerRemoving:Connect(function(player)
	DataStore.Release(player)
end)

-- Periodic autosave.
task.spawn(function()
	while true do
		task.wait(AUTOSAVE_SECONDS)
		DataStore.SaveAll(false)
	end
end)

-- Save everything on shutdown (release locks so the next server can load).
game:BindToClose(function()
	DataStore.SaveAll(true)
	task.wait(2)   -- give writes a moment to flush
end)

print("[Data] Nightfall Hollow persistence online (system #8).")
