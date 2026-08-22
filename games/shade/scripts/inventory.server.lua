-- Shade — list every script in the place and where it lives.
-- Paste as a Script in ServerScriptService, press Play, then copy the Output.
-- This just tells Claude the layout; it changes nothing in the game.

local services = {
	"Workspace", "ServerScriptService", "ServerStorage",
	"ReplicatedStorage", "ReplicatedFirst",
	"StarterPlayer", "StarterGui", "StarterPack", "Lighting",
}

print("===== SHADE SCRIPT INVENTORY =====")
for _, name in ipairs(services) do
	local svc = game:FindFirstChild(name)
	if svc then
		for _, obj in ipairs(svc:GetDescendants()) do
			if obj:IsA("LuaSourceContainer") then
				print(obj.ClassName .. "  |  " .. obj:GetFullName())
			end
		end
	end
end
print("===== END =====")
