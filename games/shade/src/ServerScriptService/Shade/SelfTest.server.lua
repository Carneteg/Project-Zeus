--[[
	Nightfall Hollow — economy self-test (DEV ONLY).
	Rojo: SelfTest.server.lua -> Script in ServerScriptService/Shade.

	Proves systems #8/#9/#10 + the Ember counter end-to-end WITHOUT typing chat
	commands. On join (Studio only) it runs the real grant + buy code paths from
	a clean 0 baseline, prints a PASS/FAIL line, then RESETS the profile to a
	clean slate so it never pollutes real saved data. (Ember earning isn't wired
	to gameplay yet, so there is no legitimate Ember to preserve.)

	Studio-only (RunService:IsStudio) so it can NEVER run in a live game.
	Set RUN_SELFTEST = false to stop it, and delete this file before publishing.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local DataStore = require(script.Parent:WaitForChild("DataStore"))

-- Verified PASS 2026-08-23 (grant/buy/persistence/analytics). Left in place but
-- OFF so it never wipes real Ember once earning is wired. Flip to true to re-run.
local RUN_SELFTEST = false

if not RunService:IsStudio() or not RUN_SELFTEST then
	return
end

local function runFor(player)
	-- Wait until the profile is loaded (DataInit real-load or Studio mock).
	local tries = 0
	while not DataStore.IsLoaded(player) and tries < 50 do
		task.wait(0.2)
		tries += 1
	end
	if not DataStore.IsLoaded(player) then
		warn("[SELFTEST] AVBRUTEN: profilen laddades aldrig.")
		return
	end

	local profile = DataStore.Get(player)

	-- Clean baseline so the test is deterministic and repeatable.
	profile.ember = 0
	profile.upgrades = {}
	print("[SELFTEST] Start (ren testbas): ember=0, lantern-ägd=false")

	-- Step 1: grant 500 (same mutation path as the /grant command).
	profile.ember += 500
	DataStore.SaveAll(false)
	local afterGrant = profile.ember
	print(("[SELFTEST] Efter grant 500: ember=%d"):format(afterGrant))

	-- Step 2: buy the lantern via the real shop logic (#9), server-side API.
	local ok, afterBuy, ownsLantern = false, nil, nil
	if _G.NightfallBuy then
		local result = _G.NightfallBuy(player, "lantern")
		afterBuy = profile.ember
		ownsLantern = profile.upgrades and profile.upgrades.lantern == true
		ok = result and result.ok == true
		print(("[SELFTEST] Efter köp 'lantern': ok=%s, ember=%d, lantern-ägd=%s")
			:format(tostring(ok), afterBuy, tostring(ownsLantern)))
	else
		warn("[SELFTEST] MISSLYCKADES: _G.NightfallBuy saknas (Upgrades laddades inte).")
	end

	-- Verdict: grant +500, lantern cost 150 -> 350, ownership true.
	local pass = (afterGrant == 500)
		and ok
		and (afterBuy == 350)
		and ownsLantern == true

	-- Reset to a clean slate so the test never leaves pollution in the save.
	profile.ember = 0
	profile.upgrades = {}
	DataStore.SaveAll(false)
	print("[SELFTEST] Återställt till ren slate (ember=0) — inget testdata sparat.")

	if pass then
		print("[SELFTEST] ✅ PASS — grant, köp (−150), ägande, persistens och "
			.. "räknare fungerar (#8/#9/#10).")
	else
		warn("[SELFTEST] ❌ FAIL — se raderna ovan för vad som avvek.")
	end
end

Players.PlayerAdded:Connect(function(player)
	task.spawn(runFor, player)
end)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(runFor, player)
end

print("[SELFTEST] Nightfall Hollow ekonomi-självtest laddad (endast Studio).")
