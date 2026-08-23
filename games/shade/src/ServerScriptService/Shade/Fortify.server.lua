--[[
	Nightfall Hollow — the House (prototype for "Hold the House").
	Rojo: Fortify.server.lua -> Script in ServerScriptService/Shade.

	Builds a small house around the town square with three WEAK POINTS the Shade
	claws at: two windows and a door. Each has HP, loses it over the night, and
	you HOLD the prompt ("Barrikadera") to board it back up. At 0 HP it BREACHES.
	All reset to full each new night (SessionReset).

	Three points decaying at once means one player can't cover them all — that's
	the co-op hook. Later: real materials to board, the real Shade doing the
	damage, and a lose condition when the house is overrun (see HOUSE_DESIGN.md).
]]

local ServerScriptService = game:GetService("ServerScriptService")

local HOUSE_CENTER = Vector3.new(0, 0, 0)
local WALL_HEIGHT = 12
local HALF = 12 -- interior half-width (24x24 room)

-- ---------- Build the shell ----------
local house = Instance.new("Model")
house.Name = "House"
house.Parent = workspace

local function wall(name, pos, size)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = true
	p.Size = size
	p.Position = pos
	p.Color = Color3.fromRGB(48, 40, 32)
	p.Material = Enum.Material.WoodPlanks
	p.Parent = house
	return p
end

local wallY = HOUSE_CENTER.Y + WALL_HEIGHT / 2
wall("WallN", HOUSE_CENTER + Vector3.new(0, WALL_HEIGHT / 2, -HALF), Vector3.new(HALF * 2, WALL_HEIGHT, 1))
wall("WallS", HOUSE_CENTER + Vector3.new(0, WALL_HEIGHT / 2, HALF), Vector3.new(HALF * 2, WALL_HEIGHT, 1))
wall("WallE", HOUSE_CENTER + Vector3.new(HALF, WALL_HEIGHT / 2, 0), Vector3.new(1, WALL_HEIGHT, HALF * 2))
wall("WallW", HOUSE_CENTER + Vector3.new(-HALF, WALL_HEIGHT / 2, 0), Vector3.new(1, WALL_HEIGHT, HALF * 2))
local _ = wallY

-- ---------- Breach point factory ----------
local function createBreachPoint(cfg)
	local part = Instance.new("Part")
	part.Name = cfg.name
	part.Anchored = true
	part.CanCollide = true
	part.Size = cfg.size
	part.Position = cfg.pos
	part.Material = Enum.Material.WoodPlanks
	part.Color = Color3.fromRGB(90, 65, 40)
	part.Parent = house

	part:SetAttribute("HP", cfg.maxHP)
	part:SetAttribute("Breached", false)

	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(180, 34)
	bb.StudsOffset = Vector3.new(0, cfg.size.Y / 2 + 1.5, 0)
	bb.AlwaysOnTop = true
	bb.Parent = part

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
	bg.BackgroundTransparency = 0.25
	bg.BorderSizePixel = 0
	bg.Parent = bb

	local bar = Instance.new("Frame")
	bar.Size = UDim2.fromScale(1, 1)
	bar.BackgroundColor3 = Color3.fromRGB(80, 200, 90)
	bar.BorderSizePixel = 0
	bar.Parent = bg

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 15
	lbl.TextColor3 = Color3.new(1, 1, 1)
	lbl.Text = cfg.label
	lbl.Parent = bg

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Barricade"
	prompt.ObjectText = cfg.label
	prompt.HoldDuration = 1.0
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = part

	local function setHP(hp)
		hp = math.clamp(hp, 0, cfg.maxHP)
		part:SetAttribute("HP", hp)
		local frac = hp / cfg.maxHP
		bar.Size = UDim2.fromScale(frac, 1)
		bar.BackgroundColor3 =
			Color3.fromRGB(math.floor(220 * (1 - frac) + 80 * frac), math.floor(60 * (1 - frac) + 200 * frac), 70)
		lbl.Text = ("%s %d"):format(cfg.label, hp)

		if hp <= 0 and part:GetAttribute("Breached") ~= true then
			part:SetAttribute("Breached", true)
			part.Transparency = 0.6
			part.Color = Color3.fromRGB(130, 30, 30)
			lbl.Text = cfg.label .. " BREACHED!"
			print(("[Fortify] %s krossades — Skuggan kan ta sig in!"):format(cfg.label))
		elseif hp > 0 and part:GetAttribute("Breached") == true then
			part:SetAttribute("Breached", false)
			part.Transparency = 0
			part.Color = Color3.fromRGB(90, 65, 40)
		end
	end

	prompt.Triggered:Connect(function(player)
		-- "Barrikader" upgrade: owners board up noticeably stronger.
		local amount = cfg.restore
		if player:GetAttribute("UpgBarricade") == true then
			amount = math.floor(amount * 1.6)
		end
		setHP(part:GetAttribute("HP") + amount)
		print(
			("[Fortify] %s barrikaderade %s (+%d, nu %d)"):format(
				player.Name,
				cfg.label,
				amount,
				part:GetAttribute("HP")
			)
		)
	end)

	task.spawn(function()
		while true do
			task.wait(0.5)
			local hp = part:GetAttribute("HP")
			if hp > 0 then
				-- Breach pressure ramps each night (+25% per night past the first).
				local night = workspace:GetAttribute("NightNumber") or 1
				local factor = 1 + 0.25 * (night - 1)
				setHP(hp - cfg.decay * 0.5 * factor)
			end
		end
	end)

	setHP(cfg.maxHP)
	return setHP
end

-- ---------- The three weak points ----------
local resets = {}
table.insert(
	resets,
	createBreachPoint({
		name = "WindowN",
		label = "Window N",
		pos = HOUSE_CENTER + Vector3.new(0, 4, -HALF),
		size = Vector3.new(5, 5, 1.4),
		maxHP = 100,
		decay = 6,
		restore = 25,
	})
)
table.insert(
	resets,
	createBreachPoint({
		name = "WindowE",
		label = "Window E",
		pos = HOUSE_CENTER + Vector3.new(HALF, 4, 0),
		size = Vector3.new(1.4, 5, 5),
		maxHP = 100,
		decay = 6,
		restore = 25,
	})
)
table.insert(
	resets,
	createBreachPoint({
		name = "DoorS",
		label = "Door",
		pos = HOUSE_CENTER + Vector3.new(0, 4, HALF),
		size = Vector3.new(5, 7, 1.4),
		maxHP = 160,
		decay = 8,
		restore = 30,
	})
)

-- Reset the whole house each new night.
local sessionReset = ServerScriptService:FindFirstChild("SessionReset")
if sessionReset then
	sessionReset.Event:Connect(function()
		for _, reset in ipairs(resets) do
			reset(1e9) -- clamped to each point's max
		end
	end)
end

print("[Fortify] House online — 2 windows + a door to hold (prototype).")
