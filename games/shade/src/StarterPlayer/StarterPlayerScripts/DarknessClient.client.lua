--!strict
-- StarterPlayerScripts.DarknessClient
-- Client-side darkness effects: vignette, audio muting, breathing sound, ProximityPrompt lock.
-- All logic is server-authoritative; this script just renders effects per-player.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

local player = Players.LocalPlayer
local darknessEvent = ReplicatedStorage:WaitForChild("DarknessEffect") :: RemoteEvent

-- ======================== Build the vignette UI ========================
local playerGui = player:WaitForChild("PlayerGui")

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "DarknessUI"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
screenGui.DisplayOrder = 100
screenGui.Parent = playerGui

-- Horizontal vignette (darkens left/right edges)
local vignetteH = Instance.new("Frame")
vignetteH.Name = "VignetteH"
vignetteH.Size = UDim2.new(1, 0, 1, 0)
vignetteH.Position = UDim2.new(0, 0, 0, 0)
vignetteH.BackgroundColor3 = Color3.new(0, 0, 0)
vignetteH.BackgroundTransparency = 1
vignetteH.BorderSizePixel = 0
vignetteH.ZIndex = 10
vignetteH.Parent = screenGui

local gradH = Instance.new("UIGradient")
gradH.Transparency = NumberSequence.new(1)
gradH.Parent = vignetteH

-- Vertical vignette (darkens top/bottom edges)
local vignetteV = Instance.new("Frame")
vignetteV.Name = "VignetteV"
vignetteV.Size = UDim2.new(1, 0, 1, 0)
vignetteV.Position = UDim2.new(0, 0, 0, 0)
vignetteV.BackgroundColor3 = Color3.new(0, 0, 0)
vignetteV.BackgroundTransparency = 1
vignetteV.BorderSizePixel = 0
vignetteV.ZIndex = 10
vignetteV.Parent = screenGui

local gradV = Instance.new("UIGradient")
gradV.Transparency = NumberSequence.new(1)
gradV.Rotation = 90
gradV.Parent = vignetteV

-- ======================== Breathing sound ========================
local breathingSound = Instance.new("Sound")
breathingSound.Name = "BreathingSound"
breathingSound.SoundId = "rbxassetid://137180766239401"
breathingSound.Volume = 8
breathingSound.Looped = true
breathingSound.Parent = SoundService

-- ======================== Vignette animation ========================
local VIGNETTE_DURATION = 10
local vignetteActive = false
local vignetteStartTime = 0

local function setVignetteIntensity(intensity: number)
	local edgeT = 1 - intensity
	local seq = NumberSequence.new({
		NumberSequenceKeypoint.new(0, edgeT),
		NumberSequenceKeypoint.new(0.3, 1),
		NumberSequenceKeypoint.new(0.7, 1),
		NumberSequenceKeypoint.new(1, edgeT),
	})
	gradH.Transparency = seq
	gradV.Transparency = seq
end

local function startVignette()
	vignetteActive = true
	vignetteStartTime = os.clock()
	setVignetteIntensity(0)
end

local function resetVignette()
	vignetteActive = false
	setVignetteIntensity(0)
end

RunService.RenderStepped:Connect(function()
	if vignetteActive then
		local elapsed = os.clock() - vignetteStartTime
		local intensity = math.clamp(elapsed / VIGNETTE_DURATION, 0, 1)
		setVignetteIntensity(intensity)
	end
end)

-- ======================== Audio management ========================
local mutedSounds: {[Sound]: number} = {}
local isMuted = false

local function muteSound(sound: Sound)
	if sound == breathingSound then return end
	if mutedSounds[sound] ~= nil then return end -- already tracked
	mutedSounds[sound] = sound.Volume
	sound.Volume = 0
end

local function muteAudio()
	if not isMuted then
		isMuted = true
		mutedSounds = {}
		for _, descendant in game:GetDescendants() do
			if descendant:IsA("Sound") then
				muteSound(descendant)
			end
		end
	end
	breathingSound:Play()
end

local function unmuteAudio()
	if isMuted then
		for sound, vol in pairs(mutedSounds) do
			if sound and sound.Parent then
				sound.Volume = vol
			end
		end
		mutedSounds = {}
		isMuted = false
	end
	breathingSound:Stop()
end

-- Catch sounds added during darkness
 game.DescendantAdded:Connect(function(descendant: Instance)
	if isMuted and descendant:IsA("Sound") then
		muteSound(descendant)
	end
end)

-- ======================== ProximityPrompt management ========================
local promptsLocked = false
local disabledPrompts: {[ProximityPrompt]: boolean} = {}

local function lockPrompts()
	promptsLocked = true
	disabledPrompts = {}
	for _, descendant in game:GetDescendants() do
		if descendant:IsA("ProximityPrompt") and descendant.Enabled then
			disabledPrompts[descendant] = true
			descendant.Enabled = false
		end
	end
end

local function unlockPrompts()
	promptsLocked = false
	for prompt in pairs(disabledPrompts) do
		if prompt and prompt.Parent then
			prompt.Enabled = true
		end
	end
	disabledPrompts = {}
end

-- Catch prompts added during darkness
game.DescendantAdded:Connect(function(descendant: Instance)
	if promptsLocked and descendant:IsA("ProximityPrompt") and descendant.Enabled then
		disabledPrompts[descendant] = true
		descendant.Enabled = false
	end
end)

-- Heartbeat: re-disable prompts that server replication may have re-enabled
RunService.Heartbeat:Connect(function()
	if promptsLocked then
		for prompt in pairs(disabledPrompts) do
			if prompt and prompt.Parent and prompt.Enabled then
				prompt.Enabled = false
			end
		end
	end
end)

-- ======================== Darkness event handler ========================
darknessEvent.OnClientEvent:Connect(function(stage: string)
	if stage == "vignette" then
		startVignette()
	elseif stage == "mute" then
		muteAudio()
	elseif stage == "lock" then
		lockPrompts()
	elseif stage == "reset" then
		resetVignette()
		unmuteAudio()
		unlockPrompts()
	end
end)

print("[DarknessClient] Initialized — darkness effect system ready.")