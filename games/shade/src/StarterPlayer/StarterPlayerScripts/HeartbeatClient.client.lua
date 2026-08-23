--[[
	Nightfall Hollow — proximity dread (client).
	Rojo: HeartbeatClient.client.lua -> LocalScript in StarterPlayerScripts.

	As the Shade closes in on YOU while it's active, the screen reddens and
	darkens in a heartbeat rhythm that quickens the nearer it gets. Purely a
	local view effect (client-created ColorCorrection, not replicated) so it
	needs no assets. Drop a heartbeat sound id into HEARTBEAT_ID for audio too.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local SoundService = game:GetService("SoundService")

local player = Players.LocalPlayer

local DANGER_RANGE = 45 -- studs; dread starts inside this range
local HEARTBEAT_ID = "" -- optional: paste a looping heartbeat sound asset id

-- Local-only colour grade (client instance → affects only this player's view).
local grade = Instance.new("ColorCorrectionEffect")
grade.Name = "NightfallDread"
grade.TintColor = Color3.new(1, 1, 1)
grade.Brightness = 0
grade.Contrast = 0
grade.Enabled = true
grade.Parent = Lighting

local heartbeat = Instance.new("Sound")
heartbeat.Name = "NightfallHeartbeat"
heartbeat.SoundId = HEARTBEAT_ID
heartbeat.Looped = true
heartbeat.Volume = 0
heartbeat.Parent = SoundService
if HEARTBEAT_ID ~= "" then
	heartbeat:Play()
end

-- Dread comes from the NEAREST active Shade — there may be several (the pool
-- scales with the night), each tagged with the "IsShade" attribute.
local function nearestActiveShadeDist(fromPos: Vector3): number?
	local best: number? = nil
	for _, inst in ipairs(workspace:GetChildren()) do
		if inst:GetAttribute("IsShade") == true and inst:GetAttribute("IsActive") == true then
			local d = (inst:GetPivot().Position - fromPos).Magnitude
			if not best or d < best then
				best = d
			end
		end
	end
	return best
end

RunService.RenderStepped:Connect(function()
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")

	local intensity = 0
	if hrp then
		local dist = nearestActiveShadeDist(hrp.Position)
		if dist then
			intensity = math.clamp(1 - dist / DANGER_RANGE, 0, 1)
		end
	end

	-- Heartbeat rhythm — quicker as intensity rises (~50→140 bpm).
	local bpm = 50 + intensity * 90
	local pulse = 0.5 + 0.5 * math.sin(os.clock() * (bpm / 60) * math.pi * 2)
	local amt = intensity * pulse

	grade.TintColor = Color3.new(1, 1 - 0.35 * amt, 1 - 0.35 * amt)
	grade.Brightness = -0.12 * intensity
	grade.Contrast = 0.18 * intensity

	if HEARTBEAT_ID ~= "" then
		heartbeat.Volume = 0.6 * intensity
		heartbeat.PlaybackSpeed = 0.9 + 0.5 * intensity
	end
end)

print("[Dread] Nightfall proximity dread online (client).")
