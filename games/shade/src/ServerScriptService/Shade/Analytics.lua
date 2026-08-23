--[[
	Nightfall Hollow — analytics (spec system #10).
	Rojo: Analytics.lua -> ModuleScript in ServerScriptService/Shade.

	Logs the events from KRAVSPEC §8 (session_start, session_end,
	upgrade_purchased, purchase, death, churn_point). Every event is printed
	as a structured line (so it's visible immediately) AND best-effort sent to
	Roblox AnalyticsService — wrapped in pcall so differences in the API can
	never crash gameplay. Refine the dashboard wiring later; the events fire
	from day one, which is what §8 requires.

	Usage from other server scripts:
	    local Analytics = require(script.Parent:WaitForChild("Analytics"))
	    Analytics.Log(player, "session_end", { duration = 123, survived = true })
]]

local AnalyticsService = game:GetService("AnalyticsService")
local HttpService = game:GetService("HttpService")

local Analytics = {}

function Analytics.Log(player, eventName, fields)
	fields = fields or {}

	-- Always print a structured line so it's visible in Output / logs.
	local ok, encoded = pcall(function()
		return HttpService:JSONEncode(fields)
	end)
	print(("[Analytics] %s | %s | %s")
		:format(
			eventName,
			player and player.Name or "-",
			ok and encoded or "{}"
		))

	-- Best-effort send to Roblox AnalyticsService (never crash on API shape).
	pcall(function()
		if player and AnalyticsService.LogCustomEvent then
			AnalyticsService:LogCustomEvent(player, eventName, 1, fields)
		end
	end)
end

return Analytics
