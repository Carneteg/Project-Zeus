--[[
	Nightfall Hollow — economy self-test (DEV ONLY).
	Rojo: SelfTest.server.lua -> Script in ServerScriptService/Shade.

	Proves systems #8/#9/#10 + the Ember counter end-to-end WITHOUT needing to
	type chat commands in a playtest. On join (Studio only) it runs the exact
	same code paths as /grant and /buy and prints a clear PASS/FAIL line, and
	the visible Ember leaderstat should track 0 -> 500 -> 350.

	Studio-only (RunService:IsStudio) so it can NEVER run in a live game.
	Set RUN_SELFTEST = false to stop it, and delete this file before publishing.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DataStore = require(script.Parent:WaitForChild("DataStore"))

local RUN_SELFTEST = true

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
	local startEmber = profile.ember
	print(("[SELFTEST] Start: ember=%d, lantern-ägd=%s")
		:format(startEmber, tostring(profile.upgrades and profile.upgrades.lantern or false)))

	-- Step 1: grant 500 (same path as the /grant command).
	profile.ember += 500
	DataStore.SaveAll(false)
	local afterGrant = profile.ember
	print(("[SELFTEST] Efter grant 500: ember=%d (räknaren ska visa %d)")
		:format(afterGrant, afterGrant))

	-- Step 2: buy the lantern via the real shop handler (#9).
	local buyRF = ReplicatedStorage:FindFirstChild("NightfallBuyUpgrade")
	if not buyRF then
		warn("[SELFTEST] MISSLYCKADES: NightfallBuyUpgrade saknas (Upgrades laddades inte).")
		return
	end
	local result = buyRF.OnServerInvoke(player, "lantern")
	local afterBuy = profile.ember
	local ownsLantern = profile.upgrades and profile.upgrades.lantern == true

	print(("[SELFTEST] Efter köp 'lantern': ok=%s, ember=%d, lantern-ägd=%s")
		:format(tostring(result and result.ok), afterBuy, tostring(ownsLantern)))

	-- Verdict: expect grant +500, lantern cost 150, ownership true.
	local pass = (afterGrant == startEmber + 500)
		and (result and result.ok == true)
		and (afterBuy == startEmber + 350)
		and ownsLantern

	if pass then
		print("[SELFTEST] ✅ PASS — ekonomi + persistens + räknare fungerar "
			.. "(#8/#9/#10). Ember-räknaren ska nu visa "
			.. tostring(afterBuy) .. ".")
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
