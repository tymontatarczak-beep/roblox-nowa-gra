--!strict
-- Clean, simulator-style bottom-left HUD (Strength + Cash, zero backgrounds/boxes behind icons).
-- Automatically hides during Carry Mode (when player carries a meteor core).
local Players = game:GetService("Players")

local CUSTOM_ICON_IDS = {
	Strength = "",
	Cash = "",
}

local STAT_FONT_FACE = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy, Enum.FontStyle.Italic)
local STRENGTH_COLOR = Color3.fromRGB(255, 55, 220)
local CASH_COLOR = Color3.fromRGB(35, 245, 55)
local CPS_COLOR = Color3.fromRGB(85, 255, 100)

local Hud = {}

local SUFFIXES = { "", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp" }

local function abbreviateNumber(n: number): string
	local absN = math.abs(n)
	if absN < 1000 then
		return tostring(math.floor(n + 0.5))
	end
	local tier = math.min(math.floor(math.log10(absN) / 3), #SUFFIXES - 1)
	local scaled = n / (10 ^ (tier * 3))
	local text = string.format("%.1f", scaled):gsub("%.0$", "")
	return text .. SUFFIXES[tier + 1]
end

local function addStroke(parent: Instance, thickness: number, color: Color3?, transparency: number?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color or Color3.fromRGB(0, 0, 0)
	stroke.Thickness = thickness
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	if transparency then
		stroke.Transparency = transparency
	end
	stroke.Parent = parent
	return stroke
end

local function addGlossGradient(parent: Instance)
	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
		ColorSequenceKeypoint.new(0.55, Color3.fromRGB(248, 248, 248)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(205, 205, 205)),
	})
	grad.Parent = parent
end

local function makeStatRow(
	parent: Instance,
	name: string,
	order: number,
	fallbackEmoji: string,
	customIconId: string,
	textColor: Color3
): (string) -> ()
	local row = Instance.new("Frame")
	row.Name = name
	row.LayoutOrder = order
	row.Size = UDim2.fromOffset(420, 56)
	row.BackgroundTransparency = 1
	row.BorderSizePixel = 0
	row.Parent = parent

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 10)
	layout.Parent = row

	local iconHolder = Instance.new("Frame")
	iconHolder.Name = "IconHolder"
	iconHolder.LayoutOrder = 1
	iconHolder.Size = UDim2.fromOffset(52, 52)
	iconHolder.BackgroundTransparency = 1
	iconHolder.BorderSizePixel = 0
	iconHolder.Parent = row

	if customIconId ~= "" then
		local iconShadow = Instance.new("ImageLabel")
		iconShadow.Name = "IconShadow"
		iconShadow.Position = UDim2.fromOffset(2, 4)
		iconShadow.Size = UDim2.fromScale(1, 1)
		iconShadow.BackgroundTransparency = 1
		iconShadow.BorderSizePixel = 0
		iconShadow.ScaleType = Enum.ScaleType.Fit
		iconShadow.Image = customIconId
		iconShadow.ImageColor3 = Color3.new(0, 0, 0)
		iconShadow.ImageTransparency = 0.28
		iconShadow.ZIndex = 1
		iconShadow.Parent = iconHolder

		local iconImg = Instance.new("ImageLabel")
		iconImg.Name = "Icon"
		iconImg.Position = UDim2.fromOffset(0, 0)
		iconImg.Size = UDim2.fromScale(1, 1)
		iconImg.BackgroundTransparency = 1
		iconImg.BorderSizePixel = 0
		iconImg.ScaleType = Enum.ScaleType.Fit
		iconImg.Image = customIconId
		iconImg.ZIndex = 2
		iconImg.Parent = iconHolder
	else
		local iconShadow = Instance.new("TextLabel")
		iconShadow.Name = "IconShadow"
		iconShadow.Position = UDim2.fromOffset(2, 4)
		iconShadow.Size = UDim2.fromScale(1, 1)
		iconShadow.BackgroundTransparency = 1
		iconShadow.BorderSizePixel = 0
		iconShadow.Font = Enum.Font.FredokaOne
		iconShadow.Text = fallbackEmoji
		iconShadow.TextSize = 44
		iconShadow.TextColor3 = Color3.new(0, 0, 0)
		iconShadow.TextTransparency = 0.25
		iconShadow.ZIndex = 1
		iconShadow.Parent = iconHolder
		addStroke(iconShadow, 3.6, Color3.new(0, 0, 0), 0.25)

		local icon = Instance.new("TextLabel")
		icon.Name = "Icon"
		icon.Position = UDim2.fromOffset(0, 0)
		icon.Size = UDim2.fromScale(1, 1)
		icon.BackgroundTransparency = 1
		icon.BorderSizePixel = 0
		icon.Font = Enum.Font.FredokaOne
		icon.Text = fallbackEmoji
		icon.TextSize = 44
		icon.TextColor3 = Color3.new(1, 1, 1)
		icon.ZIndex = 2
		icon.Parent = iconHolder
		addStroke(icon, 3.6, Color3.new(0, 0, 0))
	end

	local valueHolder = Instance.new("Frame")
	valueHolder.Name = "ValueHolder"
	valueHolder.LayoutOrder = 2
	valueHolder.Size = UDim2.new(1, -64, 1, 0)
	valueHolder.BackgroundTransparency = 1
	valueHolder.BorderSizePixel = 0
	valueHolder.Parent = row

	local valueShadow = Instance.new("TextLabel")
	valueShadow.Name = "ValueShadow"
	valueShadow.Position = UDim2.fromOffset(2, 4)
	valueShadow.Size = UDim2.fromScale(1, 1)
	valueShadow.BackgroundTransparency = 1
	valueShadow.BorderSizePixel = 0
	valueShadow.FontFace = STAT_FONT_FACE
	valueShadow.TextSize = 46
	valueShadow.TextColor3 = Color3.new(0, 0, 0)
	valueShadow.TextTransparency = 0.25
	valueShadow.TextXAlignment = Enum.TextXAlignment.Left
	valueShadow.TextYAlignment = Enum.TextYAlignment.Center
	valueShadow.Text = ""
	valueShadow.ZIndex = 1
	valueShadow.Parent = valueHolder
	addStroke(valueShadow, 3.8, Color3.new(0, 0, 0), 0.25)

	local valueLabel = Instance.new("TextLabel")
	valueLabel.Name = "Value"
	valueLabel.Position = UDim2.fromOffset(0, 0)
	valueLabel.Size = UDim2.fromScale(1, 1)
	valueLabel.BackgroundTransparency = 1
	valueLabel.BorderSizePixel = 0
	valueLabel.FontFace = STAT_FONT_FACE
	valueLabel.TextSize = 46
	valueLabel.TextColor3 = textColor
	valueLabel.TextXAlignment = Enum.TextXAlignment.Left
	valueLabel.TextYAlignment = Enum.TextYAlignment.Center
	valueLabel.Text = ""
	valueLabel.ZIndex = 2
	valueLabel.Parent = valueHolder
	addStroke(valueLabel, 3.8, Color3.new(0, 0, 0))
	addGlossGradient(valueLabel)

	return function(newText: string)
		valueShadow.Text = newText
		valueLabel.Text = newText
	end
end

function Hud.Init()
	local player = Players.LocalPlayer
	local gui = Instance.new("ScreenGui")
	gui.Name = "MainHud"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = player:WaitForChild("PlayerGui")

	-- Bottom-left floating stack (AnchorPoint 0, 1; 20px margin from screen edges)
	local container = Instance.new("Frame")
	container.Name = "BottomLeftStats"
	container.AnchorPoint = Vector2.new(0, 1)
	container.Position = UDim2.new(0, 20, 1, -20)
	container.AutomaticSize = Enum.AutomaticSize.Y
	container.Size = UDim2.fromOffset(420, 0)
	container.BackgroundTransparency = 1
	container.BorderSizePixel = 0
	container.Parent = gui

	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Vertical
	list.VerticalAlignment = Enum.VerticalAlignment.Bottom
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, 4)
	list.Parent = container

	local setStrengthText = makeStatRow(
		container,
		"StrengthRow",
		1,
		"💪",
		CUSTOM_ICON_IDS.Strength,
		STRENGTH_COLOR
	)
	local setCashText = makeStatRow(
		container,
		"CashRow",
		2,
		"💵",
		CUSTOM_ICON_IDS.Cash,
		CASH_COLOR
	)

	-- Discreet bright-green passive earnings indicator right below $Cash (visible only when CashPerSec > 0)
	local cpsRow = Instance.new("Frame")
	cpsRow.Name = "CashPerSecRow"
	cpsRow.LayoutOrder = 3
	cpsRow.Size = UDim2.fromOffset(420, 24)
	cpsRow.BackgroundTransparency = 1
	cpsRow.BorderSizePixel = 0
	cpsRow.Visible = false
	cpsRow.Parent = container

	local cpsShadow = Instance.new("TextLabel")
	cpsShadow.Name = "CpsShadow"
	cpsShadow.Position = UDim2.fromOffset(64, -1)
	cpsShadow.Size = UDim2.new(1, -64, 1, 0)
	cpsShadow.BackgroundTransparency = 1
	cpsShadow.BorderSizePixel = 0
	cpsShadow.FontFace = STAT_FONT_FACE
	cpsShadow.TextSize = 22
	cpsShadow.TextColor3 = Color3.new(0, 0, 0)
	cpsShadow.TextTransparency = 0.25
	cpsShadow.TextXAlignment = Enum.TextXAlignment.Left
	cpsShadow.TextYAlignment = Enum.TextYAlignment.Center
	cpsShadow.Text = ""
	cpsShadow.ZIndex = 1
	cpsShadow.Parent = cpsRow
	addStroke(cpsShadow, 3.2, Color3.new(0, 0, 0), 0.25)

	local cpsLabel = Instance.new("TextLabel")
	cpsLabel.Name = "CpsValue"
	cpsLabel.Position = UDim2.fromOffset(62, -3)
	cpsLabel.Size = UDim2.new(1, -62, 1, 0)
	cpsLabel.BackgroundTransparency = 1
	cpsLabel.BorderSizePixel = 0
	cpsLabel.FontFace = STAT_FONT_FACE
	cpsLabel.TextSize = 22
	cpsLabel.TextColor3 = CPS_COLOR
	cpsLabel.TextXAlignment = Enum.TextXAlignment.Left
	cpsLabel.TextYAlignment = Enum.TextYAlignment.Center
	cpsLabel.Text = ""
	cpsLabel.ZIndex = 2
	cpsLabel.Parent = cpsRow
	addStroke(cpsLabel, 3.2, Color3.new(0, 0, 0))
	addGlossGradient(cpsLabel)

	local function refreshCashPerSec()
		local rawCps = player:GetAttribute("CashPerSec")
		local cps = if type(rawCps) == "number" then rawCps else 0
		if cps > 0 then
			local text = "+$" .. abbreviateNumber(cps) .. "/s"
			cpsShadow.Text = text
			cpsLabel.Text = text
			cpsRow.Visible = true
		else
			cpsRow.Visible = false
		end
	end

	-- Carry Mode focus: hide Strength & Cash while carrying a meteor core
	local function refreshCarryVisibility()
		local carrying = player:GetAttribute("CarriedRockId") ~= nil or player:GetAttribute("CarriedRockZone") ~= nil
		container.Visible = not carrying
	end
	refreshCarryVisibility()
	player:GetAttributeChangedSignal("CarriedRockId"):Connect(refreshCarryVisibility)
	player:GetAttributeChangedSignal("CarriedRockZone"):Connect(refreshCarryVisibility)

	refreshCashPerSec()
	player:GetAttributeChangedSignal("CashPerSec"):Connect(refreshCashPerSec)

	local leaderstats = player:WaitForChild("leaderstats")
	local strength = leaderstats:WaitForChild("Strength") :: NumberValue
	local cash = leaderstats:WaitForChild("Cash") :: NumberValue

	local function refresh()
		setStrengthText(abbreviateNumber(strength.Value))
		setCashText("$" .. abbreviateNumber(cash.Value))
	end

	refresh()
	strength.Changed:Connect(refresh)
	cash.Changed:Connect(refresh)
end

return Hud
