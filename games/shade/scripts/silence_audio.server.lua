-- Shade — silence all background audio.
-- Place as a Script in ServerScriptService and run once (playtest).
-- Temporary: the game has no intended audio yet, so we stop everything.
-- When sound design is added later, replace this with targeted control
-- instead of silencing everything.

local SoundService = game:GetService("SoundService")
local StarterPlayer = game:GetService("StarterPlayer")

local function silence(root)
	for _, obj in ipairs(root:GetDescendants()) do
		if obj:IsA("Sound") then
			obj:Stop()
			obj.Playing = false
			obj.Looped = false
			obj.Volume = 0
		end
	end
end

silence(workspace)
silence(SoundService)
silence(StarterPlayer)

print("Shade: all background audio silenced.")
