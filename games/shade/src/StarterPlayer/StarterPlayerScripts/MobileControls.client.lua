--[[
	Nightfall Hollow — mobile touch controls (client).
	Rojo: MobileControls.client.lua -> LocalScript in StarterPlayerScripts.

	Phone/tablet players have no keyboard, so the key actions need on-screen
	buttons. This adds touch buttons for "use battery" (R) and "give battery" (F)
	via ContextActionService. Shop (B), the battery-give Accept/Decline, and all
	hold-prompts already work on touch; revive (E) gets its own touch button in
	DownedClient where its hold logic lives.

	Runs only on touch devices without a keyboard, so desktop is untouched.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")

-- Mobile only — leave desktop/gamepad handling to the existing key bindings.
if not (UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled) then
	return
end

local player = Players.LocalPlayer

local useBatteryEvent = ReplicatedStorage:WaitForChild("UseBatteryRequest") :: RemoteEvent
local giveBatteryEvent = ReplicatedStorage:WaitForChild("GiveBatteryRequest") :: RemoteEvent

local GIVE_RANGE = 10 -- studs; matches the server's give range

local function onUseBattery(_, inputState: Enum.UserInputState)
	if inputState ~= Enum.UserInputState.Begin then
		return
	end
	useBatteryEvent:FireServer()
end

local function findNearestTeammate(): Player?
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp or not hrp:IsA("BasePart") then
		return nil
	end
	local nearest: Player?, nearestDist = nil, GIVE_RANGE
	for _, other in ipairs(Players:GetPlayers()) do
		if other ~= player then
			local oc = other.Character
			local oh = oc and oc:FindFirstChild("HumanoidRootPart")
			if oh and oh:IsA("BasePart") then
				local d = (hrp.Position - oh.Position).Magnitude
				if d <= nearestDist then
					nearest, nearestDist = other, d
				end
			end
		end
	end
	return nearest
end

local function onGiveBattery(_, inputState: Enum.UserInputState)
	if inputState ~= Enum.UserInputState.Begin then
		return
	end
	local target = findNearestTeammate()
	if target then
		giveBatteryEvent:FireServer(target)
	end
end

-- createTouchButton = true → shows a button on touch devices. The KeyCode is
-- harmless here (no keyboard on these devices) and keeps parity if one appears.
ContextActionService:BindAction("NF_UseBattery", onUseBattery, true, Enum.KeyCode.R)
ContextActionService:SetTitle("NF_UseBattery", "Battery")

ContextActionService:BindAction("NF_GiveBattery", onGiveBattery, true, Enum.KeyCode.F)
ContextActionService:SetTitle("NF_GiveBattery", "Give")

print("[Mobile] Touch controls online (battery / give).")
