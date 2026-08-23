--[[
	Nightfall Hollow — interior rooms & closable doors (step 3 of the House).
	Rojo: InteriorDoors.server.lua -> Script in ServerScriptService/Shade.

	Splits the House into three rooms (North / Middle / South) with two interior
	walls, each pierced by a doorway holding a CLOSABLE door. Hold the prompt to
	close a door behind you: it becomes a solid barrier that the Shade has to
	CLAW THROUGH (a few seconds) before it can pass — buying your team time to
	revive, reseal a breach, or relight. Closing it re-arms it to full strength;
	the Shade breaking it bursts it back open. Doors reset open each new night.

	The Shade AI (ShadeAIServer) reads these doors (attribute "IsDoor") to route
	through the doorways and to know which door to break — this script only
	builds them, toggles them, and reacts when their HP runs out.
]]

local ServerScriptService = game:GetService("ServerScriptService")

local HOUSE_CENTER = Vector3.new(0, 0, 0)
local WALL_HEIGHT = 12
local HALF = 12 -- must match Fortify.server.lua's house half-width

local DOOR_WIDTH = 6 -- studs; also the doorway gap in the interior wall
local DOOR_MAX_HP = 60 -- Shade damages this; at 0 the door bursts open
local WALL_Z = { -4, 4 } -- the two interior walls (also the door z-lines)

-- Wait for the House (built by Fortify) so doors live under it.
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
	warn("[Doors] House model never appeared — interior doors not built")
	return
end

local doorsFolder = Instance.new("Folder")
doorsFolder.Name = "Doors"
doorsFolder.Parent = house

-- ---------- Solid interior wall segment ----------
local function wallSeg(name: string, pos: Vector3, size: Vector3)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = true
	p.Size = size
	p.Position = pos
	p.Color = Color3.fromRGB(42, 35, 28)
	p.Material = Enum.Material.WoodPlanks
	p.Parent = house
end

-- ---------- A closable door in a doorway ----------
local function createDoor(name: string, wallZ: number)
	local door = Instance.new("Part")
	door.Name = name
	door.Anchored = true
	door.Size = Vector3.new(DOOR_WIDTH, WALL_HEIGHT, 1)
	door.Position = HOUSE_CENTER + Vector3.new(0, WALL_HEIGHT / 2, wallZ)
	door.Material = Enum.Material.WoodPlanks
	door.Parent = doorsFolder

	door:SetAttribute("IsDoor", true)
	door:SetAttribute("Closed", false)
	door:SetAttribute("HP", DOOR_MAX_HP)
	door:SetAttribute("MaxHP", DOOR_MAX_HP)

	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(150, 30)
	bb.StudsOffset = Vector3.new(0, WALL_HEIGHT / 2 + 1, 0)
	bb.AlwaysOnTop = true
	bb.Parent = door

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
	bg.BackgroundTransparency = 0.3
	bg.BorderSizePixel = 0
	bg.Parent = bb

	local bar = Instance.new("Frame")
	bar.Size = UDim2.fromScale(1, 1)
	bar.BackgroundColor3 = Color3.fromRGB(90, 140, 220)
	bar.BorderSizePixel = 0
	bar.Parent = bg

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 14
	lbl.TextColor3 = Color3.new(1, 1, 1)
	lbl.Text = "Door"
	lbl.Parent = bg

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Close Door"
	prompt.ObjectText = "Door"
	prompt.HoldDuration = 0.4
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = door

	local function render()
		local closed = door:GetAttribute("Closed") == true
		local hp = door:GetAttribute("HP") or 0
		if closed then
			door.CanCollide = true
			door.Transparency = 0
			door.Color = Color3.fromRGB(70, 50, 32)
			local frac = math.clamp(hp / DOOR_MAX_HP, 0, 1)
			bar.Size = UDim2.fromScale(frac, 1)
			bar.BackgroundColor3 = Color3.fromRGB(
				math.floor(220 * (1 - frac) + 90 * frac),
				math.floor(80 * (1 - frac) + 140 * frac),
				math.floor(80 * (1 - frac) + 220 * frac)
			)
			lbl.Text = ("Closed  %d"):format(hp)
			prompt.ActionText = "Open Door"
		else
			door.CanCollide = false
			door.Transparency = 0.65
			door.Color = Color3.fromRGB(60, 60, 70)
			bar.Size = UDim2.fromScale(1, 1)
			bar.BackgroundColor3 = Color3.fromRGB(70, 120, 70)
			lbl.Text = "Open"
			prompt.ActionText = "Close Door"
		end
	end

	local function setClosed(closed: boolean)
		door:SetAttribute("Closed", closed)
		if closed then
			door:SetAttribute("HP", DOOR_MAX_HP) -- closing re-arms the door
		end
		render()
	end

	prompt.Triggered:Connect(function(player)
		local nowClosed = not (door:GetAttribute("Closed") == true)
		setClosed(nowClosed)
		print(("[Doors] %s %s %s"):format(player.Name, nowClosed and "closed" or "opened", name))
	end)

	-- The Shade damages HP; when it runs out, the door bursts open.
	door:GetAttributeChangedSignal("HP"):Connect(function()
		local hp = door:GetAttribute("HP") or 0
		if hp <= 0 and door:GetAttribute("Closed") == true then
			door:SetAttribute("Closed", false)
			print(("[Doors] %s was clawed open by the Shade!"):format(name))
		end
		render()
	end)

	render()
	return door
end

-- ---------- Build two interior walls, each with a central doorway ----------
for i, wz in ipairs(WALL_Z) do
	local gapHalf = DOOR_WIDTH / 2
	local segLen = HALF - gapHalf -- from the gap edge out to the outer wall
	local segCenter = gapHalf + segLen / 2
	wallSeg(
		("IWall%d_L"):format(i),
		HOUSE_CENTER + Vector3.new(-segCenter, WALL_HEIGHT / 2, wz),
		Vector3.new(segLen, WALL_HEIGHT, 1)
	)
	wallSeg(
		("IWall%d_R"):format(i),
		HOUSE_CENTER + Vector3.new(segCenter, WALL_HEIGHT / 2, wz),
		Vector3.new(segLen, WALL_HEIGHT, 1)
	)
	createDoor(("Door%s"):format(i == 1 and "N" or "S"), wz)
end

-- ---------- Reset all doors open + full HP each new night ----------
local sessionReset = ServerScriptService:FindFirstChild("SessionReset")
if sessionReset then
	sessionReset.Event:Connect(function()
		for _, d in ipairs(doorsFolder:GetChildren()) do
			if d:GetAttribute("IsDoor") == true then
				d:SetAttribute("HP", DOOR_MAX_HP)
				d:SetAttribute("Closed", false)
			end
		end
	end)
end

print("[Doors] Interior rooms online — 3 rooms, 2 closable doors.")
