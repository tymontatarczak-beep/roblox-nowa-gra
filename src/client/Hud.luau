--!strict
-- Candy-style bottom-left HUD (mining power + cash, no dark panels) + floating "+X" training popups.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local PickaxeConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PickaxeConfig"))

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
	iconText: string,
	badgeColor: Color3,
	textColor: Color3
): TextLabel
	local row = Instance.new("Frame")
	row.Name = name
	row.LayoutOrder = order
	row.Size = UDim2.fromOffset(320, 48)
	row.BackgroundTransparency = 1
	row.Parent = parent

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 12)
	layout.Parent = row

	local badge = Instance.new("Frame")
	badge.Name = "IconBadge"
	badge.Size = UDim2.fromOffset(44, 44)
	badge.BackgroundColor3 = badgeColor
	badge.BorderSizePixel = 0
	badge.Parent = row

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 14)
	corner.Parent = badge
	addStroke(badge, 3.5)

	local icon = Instance.new("TextLabel")
	icon.Name = "Icon"
	icon.Size = UDim2.fromScale(1, 1)
	icon.BackgroundTransparency = 1
	icon.Font = Enum.Font.FredokaOne
	icon.Text = iconText
	icon.TextSize = 26
	icon.TextColor3 = Color3.new(1, 1, 1)
	icon.Parent = badge

	local valueLabel = Instance.new("TextLabel")
	valueLabel.Name = "Value"
	valueLabel.Size = UDim2.new(1, -56, 1, 0)
	valueLabel.BackgroundTransparency = 1
	valueLabel.Font = Enum.Font.FredokaOne
	valueLabel.TextSize = 36
	valueLabel.TextColor3 = textColor
	valueLabel.TextXAlignment = Enum.TextXAlignment.Left
	valueLabel.TextYAlignment = Enum.TextYAlignment.Center
	valueLabel.Text = ""
	valueLabel.Parent = row
	addStroke(valueLabel, 4)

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
	container.Parent = gui

	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Vertical
	list.VerticalAlignment = Enum.VerticalAlignment.Bottom
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, 8)
	list.Parent = container

	local powerLabel = makeStatRow(
		container,
		"PowerRow",
		1,
		"⛏️",
		Color3.fromRGB(225, 75, 255),
		Color3.fromRGB(255, 115, 250)
	)
	local cashLabel = makeStatRow(
		container,
		"CashRow",
		2,
		"💵",
		Color3.fromRGB(70, 225, 95),
		Color3.fromRGB(120, 255, 105)
	)

	local leaderstats = player:WaitForChild("leaderstats")
	local strength = leaderstats:WaitForChild("Strength") :: NumberValue
	local cash = leaderstats:WaitForChild("Cash") :: NumberValue

	local function getMiningPower(): number
		local pickaxeName = player:GetAttribute("EquippedPickaxe")
		local pickaxe = if type(pickaxeName) == "string" then PickaxeConfig.ByName[pickaxeName] else nil
		local mult = if pickaxe then pickaxe.DamageMult else 1
		return (1 + strength.Value) * mult
	end

	local function refresh()
		powerLabel.Text = abbreviateNumber(getMiningPower())
		cashLabel.Text = "$" .. abbreviateNumber(cash.Value)
	end

	refresh()
	strength.Changed:Connect(refresh)
	cash.Changed:Connect(refresh)
	player:GetAttributeChangedSignal("EquippedPickaxe"):Connect(refresh)

	-- Floating "+X" gain popups during training
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("StrengthGained") :: RemoteEvent
	remote.OnClientEvent:Connect(function(gain: number)
		local popup = Instance.new("TextLabel")
		popup.AnchorPoint = Vector2.new(0.5, 0.5)
		popup.Position = UDim2.new(0.5, math.random(-45, 45), 0.5, -55)
		popup.Size = UDim2.fromOffset(220, 44)
		popup.BackgroundTransparency = 1
		popup.Font = Enum.Font.FredokaOne
		popup.TextSize = 34
		popup.Text = "+" .. abbreviateNumber(gain)
		popup.TextColor3 = Color3.fromRGB(255, 115, 250)
		popup.Parent = gui

		local popupStroke = addStroke(popup, 3.5)

		local info = TweenInfo.new(1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(popup, info, {
			Position = popup.Position - UDim2.fromOffset(0, 75),
			TextTransparency = 1,
		}):Play()
		TweenService:Create(popupStroke, info, {
			Transparency = 1,
		}):Play()

		task.delay(1.05, function()
			popup:Destroy()
		end)
	end)
end

return Hud
