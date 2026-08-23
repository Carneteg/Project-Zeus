-- ShadeFloatScript: Gentle up-and-down floating animation for the Shade entity

local shade = script.Parent
local isActive = shade:GetAttribute("IsActive")

-- Don't float if not active yet (but still do a subtle idle hover for visual life)
local baseCFrame = shade:GetPivot()
local baseY = baseCFrame.Position.Y

local amplitude = 0.4 -- studs, subtle hover
local speed = 1.2 -- cycles per second, slow and eerie

while true do
	local t = os.clock()
	local offsetY = math.sin(t * speed * math.pi * 2) * amplitude
	
	-- Only float if active, otherwise do a very subtle idle bob
	local currentActive = shade:GetAttribute("IsActive")
	if currentActive then
		-- More pronounced floating when active
		amplitude = 0.8
		speed = 1.5
	else
		amplitude = 0.4
		speed = 1.2
	end
	
	local currentPivot = shade:GetPivot()
	shade:PivotTo(CFrame.new(currentPivot.Position.X, baseY + offsetY, currentPivot.Position.Z) * (currentPivot - currentPivot.Position))
	
	task.wait(0.03)
end