--[[
	Nightfall Hollow — buildable lights / safe rooms (step 4 of the House).
	Rojo: BuildableLights.server.lua -> Script in ServerScriptService/Shade.

	Light = safety, made literal. Each room has a light fixture the team can
	LIGHT (hold the prompt). While lit it casts a safe radius the Shade will not
	hunt into — a room you can regroup, revive, and refuel in. Lights burn fuel
	and go dark on their own, so someone has to keep them tended. They start the
	night dark: the house is yours to reclaim.

	The Shade AI (ShadeAIServer) reads these fixtures (attribute "IsSafeLight" +
	"Lit" + "SafeRadius") to know which players are sheltering in light.
]]

local ServerScriptService = game:GetService("ServerScriptService")

local WALL_HEIGHT = 12
local MAX_FUEL = 90 -- seconds of light per full fuel-up
local FUEL_DECAY = 1.5 -- fuel burned per second (~60s of light)
local SAFE_RADIUS = 12 -- studs the Shade will not hunt into around a lit fixture

-- One fixture per room (North / Middle / South), matching InteriorDoors' layout.
local LIGHT_POINTS = {
	{ name = "LightN", pos = Vector3.new(0, 4, -8) },
	{ name = "LightM", pos = Vector3.new(0, 4, 0) },
	{ name = "LightS", pos = Vector3.new(0, 4, 8) },
}

-- Wait for the House (built by Fortify) so lights live under it.
local house = workspace:FindFirstChild("House")
if not house then
	local t = 0
	while not house and t < 10 do
		task.wait(0.1)
		t += 0.1
		house = workspace:FindFirstChild("House")
	end
end
if not house then
	warn("[Lights] House model never appeared — buildable lights not built")
	return
end

local lightsFolder = Instance.new("Folder")
lightsFolder.Name = "Lights"
lightsFolder.Parent = house

local function createLight(cfg)
	local fixture = Instance.new("Part")
	fixture.Name = cfg.name
	fixture.Anchored = true
	fixture.CanCollide = false
	fixture.Size = Vector3.new(1.2, 3, 1.2)
	fixture.Position = cfg.pos
	fixture.Material = Enum.Material.Metal
	fixture.Color = Color3.fromRGB(40, 40, 45)
	fixture.Parent = lightsFolder

	fixture:SetAttribute("IsSafeLight", true)
	fixture:SetAttribute("Lit", false)
	fixture:SetAttribute("Fuel", 0)
	fixture:SetAttribute("SafeRadius", SAFE_RADIUS)

	local light = Instance.new("PointLight")
	light.Range = 30
	light.Brightness = 0
	light.Color = Color3.fromRGB(255, 240, 200)
	light.Enabled = false
	light.Parent = fixture

	local bulb = Instance.new("Part")
	bulb.Name = "Bulb"
	bulb.Anchored = true
	bulb.CanCollide = false
	bulb.Shape = Enum.PartType.Ball
	bulb.Size = Vector3.new(1.4, 1.4, 1.4)
	bulb.Position = cfg.pos + Vector3.new(0, 1.6, 0)
	bulb.Material = Enum.Material.Neon
	bulb.Color = Color3.fromRGB(80, 80, 90)
	bulb.Parent = fixture

	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(140, 26)
	bb.StudsOffset = Vector3.new(0, 3, 0)
	bb.AlwaysOnTop = true
	bb.Parent = fixture

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
	bg.BackgroundTransparency = 0.3
	bg.BorderSizePixel = 0
	bg.Parent = bb

	local bar = Instance.new("Frame")
	bar.Size = UDim2.fromScale(0, 1)
	bar.BackgroundColor3 = Color3.fromRGB(255, 220, 120)
	bar.BorderSizePixel = 0
	bar.Parent = bg

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 13
	lbl.TextColor3 = Color3.new(1, 1, 1)
	lbl.Text = "Light (dark)"
	lbl.Parent = bg

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Light"
	prompt.ObjectText = "Lamp"
	prompt.HoldDuration = 1.0
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = fixture

	local function render()
		local lit = fixture:GetAttribute("Lit") == true
		local fuel = (fixture:GetAttribute("Fuel") or 0) :: number
		local frac = math.clamp(fuel / MAX_FUEL, 0, 1)
		bar.Size = UDim2.fromScale(frac, 1)
		if lit then
			light.Enabled = true
			light.Brightness = 2
			bulb.Color = Color3.fromRGB(255, 240, 190)
			bulb.Material = Enum.Material.Neon
			lbl.Text = ("Lit  %d%%"):format(math.floor(frac * 100))
			prompt.ActionText = "Refuel"
		else
			light.Enabled = false
			light.Brightness = 0
			bulb.Color = Color3.fromRGB(80, 80, 90)
			lbl.Text = "Light (dark)"
			prompt.ActionText = "Light"
		end
	end

	prompt.Triggered:Connect(function(player)
		fixture:SetAttribute("Fuel", MAX_FUEL)
		fixture:SetAttribute("Lit", true)
		render()
		print(("[Lights] %s lit %s"):format(player.Name, cfg.name))
	end)

	-- Keep visuals in sync when the state is changed elsewhere (e.g. night reset).
	fixture:GetAttributeChangedSignal("Lit"):Connect(render)

	-- Burn fuel while lit; go dark at empty.
	task.spawn(function()
		while true do
			task.wait(1)
			if fixture:GetAttribute("Lit") == true then
				local fuel = (fixture:GetAttribute("Fuel") or 0) :: number
				fuel = math.max(0, fuel - FUEL_DECAY)
				fixture:SetAttribute("Fuel", fuel)
				if fuel <= 0 then
					fixture:SetAttribute("Lit", false)
					print(("[Lights] %s burned out"):format(cfg.name))
				end
				render()
			end
		end
	end)

	render()
end

for _, cfg in ipairs(LIGHT_POINTS) do
	createLight(cfg)
end

-- Reset all lights to dark each new night — the house must be reclaimed.
local sessionReset = ServerScriptService:FindFirstChild("SessionReset")
if sessionReset then
	sessionReset.Event:Connect(function()
		for _, l in ipairs(lightsFolder:GetChildren()) do
			if l:GetAttribute("IsSafeLight") == true then
				l:SetAttribute("Lit", false)
				l:SetAttribute("Fuel", 0)
			end
		end
	end)
end

print("[Lights] Buildable lights online — 3 safe-room fixtures to tend.")
