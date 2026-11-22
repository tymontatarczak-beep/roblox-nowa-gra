--!strict
-- Candy-style bottom-left HUD (Strength + Cash, zero backgrounds/boxes behind icons).
local Players = game:GetService("Players")

local CUSTOM_ICON_IDS = {
	Strength = "",
	Cash = "",
}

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

local function addStroke(parent: Instance, thickness: number, color: Color3?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color or Color3.fromRGB(12, 12, 18)
	stroke.Thickness = thickness
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Parent = parent
	return stroke
end

local function makeStatRow(
	parent: Instance,
	name: string,
	order: number,
	fallbackEmoji: string,
	customIconId: string,
	textColor: Color3
): TextLabel
	local row = Instance.new("Frame")
	row.Name = name
	row.LayoutOrder = order
	row.Size = UDim2.fromOffset(320, 48)
	row.BackgroundTransparency = 1
	row.BorderSizePixel = 0
	row.Parent = parent

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 10)
	layout.Parent = row

	if customIconId ~= "" then
		local iconImg = Instance.new("ImageLabel")
		iconImg.Name = "Icon"
		iconImg.Size = UDim2.fromOffset(44, 44)
		iconImg.BackgroundTransparency = 1
		iconImg.BorderSizePixel = 0
		iconImg.ScaleType = Enum.ScaleType.Fit
		iconImg.Image = customIconId
		iconImg.Parent = row
	else
		local icon = Instance.new("TextLabel")
		icon.Name = "Icon"
		icon.Size = UDim2.fromOffset(44, 44)
		icon.BackgroundTransparency = 1
		icon.BorderSizePixel = 0
		icon.Font = Enum.Font.FredokaOne
		icon.Text = fallbackEmoji
		icon.TextSize = 36
		icon.TextColor3 = Color3.new(1, 1, 1)
		icon.Parent = row
	end

	local valueLabel = Instance.new("TextLabel")
	valueLabel.Name = "Value"
	valueLabel.Size = UDim2.new(1, -54, 1, 0)
	valueLabel.BackgroundTransparency = 1
	valueLabel.BorderSizePixel = 0
	valueLabel.Font = Enum.Font.FredokaOne
	valueLabel.TextSize = 38
	valueLabel.TextColor3 = textColor
	valueLabel.TextXAlignment = Enum.TextXAlignment.Left
	valueLabel.TextYAlignment = Enum.TextYAlignment.Center
	valueLabel.Text = ""
	valueLabel.Parent = row
	addStroke(valueLabel, 4.5)

	return valueLabel
end

function Hud.Init()
	local player = Players.LocalPlayer
	local gui = Instance.new("ScreenGui")
	gui.Name = "MainHud"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")

	-- Bottom-left floating stack (AnchorPoint 0, 1; 20px margin from screen edges)
	local container = Instance.new("Frame")
	container.Name = "BottomLeftStats"
	container.AnchorPoint = Vector2.new(0, 1)
	container.Position = UDim2.new(0, 20, 1, -20)
	container.Size = UDim2.fromOffset(320, 104)
	container.BackgroundTransparency = 1
	container.BorderSizePixel = 0
	container.Parent = gui

	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Vertical
	list.VerticalAlignment = Enum.VerticalAlignment.Bottom
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, 6)
	list.Parent = container

	local strengthLabel = makeStatRow(
		container,
		"StrengthRow",
		1,
		"💪",
		CUSTOM_ICON_IDS.Strength,
		Color3.fromRGB(255, 110, 255)
	)
	local cashLabel = makeStatRow(
		container,
		"CashRow",
		2,
		"💵",
		CUSTOM_ICON_IDS.Cash,
		Color3.fromRGB(115, 255, 95)
	)

	local leaderstats = player:WaitForChild("leaderstats")
	local strength = leaderstats:WaitForChild("Strength") :: NumberValue
	local cash = leaderstats:WaitForChild("Cash") :: NumberValue

	local function refresh()
		strengthLabel.Text = abbreviateNumber(strength.Value)
		cashLabel.Text = "$" .. abbreviateNumber(cash.Value)
	end

	refresh()
	strength.Changed:Connect(refresh)
	cash.Changed:Connect(refresh)
end

return Hud
