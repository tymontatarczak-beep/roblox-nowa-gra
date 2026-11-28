--!strict
-- Clean, simulator-style bottom-left HUD:
--   * Active Potion Indicators directly in logical HUD spots:
--       - x2 Speed Potion:    compact candy cyan-gold indicator "⚡ 2x Speed (04:59)" cleanly above the HUD stack
--       - x2 Strength Potion: candy blue-gold "⚡ x2 (04:59)" directly above the Strength number
--       - x2 Cash Potion:     candy green-gold "⚡ x2 (04:59)" directly above the Cash number
--     Smoothly fades out when reaching 00:00.
--   * Strength & Cash stat rows (zero boxes behind icons).
--   * Friend Boost (+10% Cash per Roblox friend on server) directly below the Cash number:
--       "👥 Friend Boost: +0%" (soft white/light-gray) or highlighted green-gold when > 0%.
--   * Discreet +$X/s passive earnings readout below.
-- Automatically hides during Carry Mode (when player carries a meteor core).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PotionConfig = require(Shared:WaitForChild("PotionConfig"))
local ShopConfig = require(Shared:WaitForChild("ShopConfig"))
local PlatformUI = require(script.Parent.PlatformUI)

local CUSTOM_ICON_IDS = {
	Strength = "",
	Cash = "",
}

local STAT_FONT_FACE = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy, Enum.FontStyle.Italic)
local STRENGTH_COLOR = Color3.fromRGB(255, 55, 220)
local STRENGTH_MULT_TOP = Color3.fromRGB(255, 246, 122)
local STRENGTH_MULT_BOT = Color3.fromRGB(255, 192, 24)
local CASH_COLOR = Color3.fromRGB(35, 245, 55)
local CPS_COLOR = Color3.fromRGB(85, 255, 100)
local FRIEND_IDLE_COLOR = Color3.fromRGB(220, 226, 236)
local FRIEND_ACTIVE_TOP = Color3.fromRGB(255, 244, 118)
local FRIEND_ACTIVE_BOT = Color3.fromRGB(78, 255, 114)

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

local function addCandyGradient(parent: Instance, topColor: Color3, bottomColor: Color3): UIGradient
	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, topColor),
		ColorSequenceKeypoint.new(1, bottomColor),
	})
	grad.Parent = parent
	return grad
end

type BoostIndicator = {
	Spec: PotionConfig.PotionSpec,
	Row: Frame,
	Label: TextLabel,
	Shadow: TextLabel,
	LabelStroke: UIStroke,
	ShadowStroke: UIStroke,
	TargetVisible: boolean,
	FormatFn: (mmss: string) -> string,
}

local function makeBoostIndicator(
	parent: Instance,
	name: string,
	order: number,
	offsetX: number,
	textSize: number,
	topColor: Color3,
	bottomColor: Color3,
	spec: PotionConfig.PotionSpec,
	formatFn: (mmss: string) -> string
): BoostIndicator
	local row = Instance.new("Frame")
	row.Name = name
	row.LayoutOrder = order
	row.Size = UDim2.fromOffset(420, textSize + 6)
	row.BackgroundTransparency = 1
	row.BorderSizePixel = 0
	row.Visible = false
	row.Parent = parent

	local shadow = Instance.new("TextLabel")
	shadow.Name = "Shadow"
	shadow.Position = UDim2.fromOffset(offsetX + 2, 2)
	shadow.Size = UDim2.new(1, -(offsetX + 2), 1, 0)
	shadow.BackgroundTransparency = 1
	shadow.BorderSizePixel = 0
	shadow.Font = Enum.Font.FredokaOne
	shadow.TextSize = textSize
	shadow.TextColor3 = Color3.new(0, 0, 0)
	shadow.TextTransparency = 1
	shadow.TextXAlignment = Enum.TextXAlignment.Left
	shadow.TextYAlignment = Enum.TextYAlignment.Bottom
	shadow.Text = ""
	shadow.ZIndex = 1
	shadow.Parent = row
	local shadowStroke = addStroke(shadow, 3.2, Color3.new(0, 0, 0), 1)

	local label = Instance.new("TextLabel")
	label.Name = "Value"
	label.Position = UDim2.fromOffset(offsetX, 0)
	label.Size = UDim2.new(1, -offsetX, 1, 0)
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Font = Enum.Font.FredokaOne
	label.TextSize = textSize
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextTransparency = 1
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Bottom
	label.Text = ""
	label.ZIndex = 2
	label.Parent = row
	local labelStroke = addStroke(label, 3.2, Color3.new(0, 0, 0), 1)
	addCandyGradient(label, topColor, bottomColor)

	return {
		Spec = spec,
		Row = row,
		Label = label,
		Shadow = shadow,
		LabelStroke = labelStroke,
		ShadowStroke = shadowStroke,
		TargetVisible = false,
		FormatFn = formatFn,
	}
end

local function setBoostVisible(ind: BoostIndicator, visible: boolean)
	if ind.TargetVisible == visible then
		return
	end
	ind.TargetVisible = visible
	if visible then
		ind.Row.Visible = true
		local inInfo = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(ind.Label, inInfo, { TextTransparency = 0 }):Play()
		TweenService:Create(ind.LabelStroke, inInfo, { Transparency = 0 }):Play()
		TweenService:Create(ind.Shadow, inInfo, { TextTransparency = 0.25 }):Play()
		TweenService:Create(ind.ShadowStroke, inInfo, { Transparency = 0.25 }):Play()
	else
		local outInfo = TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		local tw = TweenService:Create(ind.Label, outInfo, { TextTransparency = 1 })
		TweenService:Create(ind.LabelStroke, outInfo, { Transparency = 1 }):Play()
		TweenService:Create(ind.Shadow, outInfo, { TextTransparency = 1 }):Play()
		TweenService:Create(ind.ShadowStroke, outInfo, { Transparency = 1 }):Play()
		tw.Completed:Once(function()
			if not ind.TargetVisible then
				ind.Row.Visible = false
			end
		end)
		tw:Play()
	end
end

local function makeStatRow(
	parent: Instance,
	name: string,
	order: number,
	fallbackEmoji: string,
	customIconId: string,
	textColor: Color3
): ((string) -> (), Frame)
	local row = Instance.new("Frame")
	row.Name = name
	row.LayoutOrder = order
	row.AutomaticSize = Enum.AutomaticSize.X
	row.Size = UDim2.fromOffset(0, 52)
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
	valueHolder.AutomaticSize = Enum.AutomaticSize.X
	valueHolder.Size = UDim2.fromOffset(0, 52)
	valueHolder.BackgroundTransparency = 1
	valueHolder.BorderSizePixel = 0
	valueHolder.Parent = row

	local valueShadow = Instance.new("TextLabel")
	valueShadow.Name = "ValueShadow"
	valueShadow.Position = UDim2.fromOffset(2, 4)
	valueShadow.AutomaticSize = Enum.AutomaticSize.X
	valueShadow.Size = UDim2.fromOffset(0, 52)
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
	valueLabel.AutomaticSize = Enum.AutomaticSize.X
	valueLabel.Size = UDim2.fromOffset(0, 52)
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
	end, row
end

function Hud.Init()
	local player = Players.LocalPlayer
	local gui = Instance.new("ScreenGui")
	gui.Name = "MainHud"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = player:WaitForChild("PlayerGui")

	-- Bottom-left floating stack on Desktop/Console; top-left compact stack on Mobile (clear of thumbstick)
	local container = Instance.new("Frame")
	container.Name = "BottomLeftStats"
	container.AnchorPoint = Vector2.new(0, 1)
	container.Position = UDim2.new(0.015, 0, 1, -20)
	container.AutomaticSize = Enum.AutomaticSize.Y
	container.Size = UDim2.fromOffset(420, 0)
	container.BackgroundTransparency = 1
	container.BorderSizePixel = 0
	container.Parent = gui

	local hudScale = Instance.new("UIScale")
	hudScale.Scale = 1
	hudScale.Parent = container

	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Vertical
	list.VerticalAlignment = Enum.VerticalAlignment.Bottom
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, 2)
	list.Parent = container

	PlatformUI.BindViewportChanged(function(vp: Vector2)
		if PlatformUI.IsMobileLayout() then
			container.AnchorPoint = Vector2.new(0, 0)
			container.Position = UDim2.new(0.015, 0, 0.012, 0)
			list.VerticalAlignment = Enum.VerticalAlignment.Top
			hudScale.Scale = if vp.X < 720 then 0.52 elseif vp.X < 900 then 0.62 else 0.72
		else
			container.AnchorPoint = Vector2.new(0, 1)
			container.Position = UDim2.new(0.015, 0, 1, -20)
			list.VerticalAlignment = Enum.VerticalAlignment.Bottom
			hudScale.Scale = 1
		end
	end)

	local boostIndicators: { BoostIndicator } = {}

	-- 1) Active x2 Speed Potion indicator cleanly above the HUD stack (cyan-gold)
	local speedSpec = PotionConfig.Get("Speed")
	if speedSpec then
		table.insert(
			boostIndicators,
			makeBoostIndicator(
				container,
				"SpeedBoostRow",
				1,
				4,
				20,
				Color3.fromRGB(112, 246, 255),
				Color3.fromRGB(255, 224, 86),
				speedSpec,
				function(mmss: string)
					return string.format("⚡ 2x Speed (%s)", mmss)
				end
			)
		)
	end

	-- 2) Active x2 Strength Potion indicator directly above the Strength number (blue-gold)
	local strengthSpec = PotionConfig.Get("Strength")
	if strengthSpec then
		table.insert(
			boostIndicators,
			makeBoostIndicator(
				container,
				"StrengthBoostRow",
				2,
				62,
				21,
				Color3.fromRGB(98, 214, 255),
				Color3.fromRGB(255, 214, 72),
				strengthSpec,
				function(mmss: string)
					return string.format("⚡ x2 (%s)", mmss)
				end
			)
		)
	end

	-- 3) Strength stat row + candy gold-yellow multiplier suffix e.g. "1.2K (x2)" when mult > 1
	local setStrengthText, strengthRow = makeStatRow(
		container,
		"StrengthRow",
		3,
		"💪",
		CUSTOM_ICON_IDS.Strength,
		STRENGTH_COLOR
	)

	local strengthMultHolder = Instance.new("Frame")
	strengthMultHolder.Name = "StrengthMultHolder"
	strengthMultHolder.LayoutOrder = 3
	strengthMultHolder.AutomaticSize = Enum.AutomaticSize.X
	strengthMultHolder.Size = UDim2.fromOffset(0, 52)
	strengthMultHolder.BackgroundTransparency = 1
	strengthMultHolder.BorderSizePixel = 0
	strengthMultHolder.Visible = false
	strengthMultHolder.Parent = strengthRow

	local strengthMultShadow = Instance.new("TextLabel")
	strengthMultShadow.Name = "MultShadow"
	strengthMultShadow.Position = UDim2.fromOffset(2, 5)
	strengthMultShadow.AutomaticSize = Enum.AutomaticSize.X
	strengthMultShadow.Size = UDim2.fromOffset(0, 52)
	strengthMultShadow.BackgroundTransparency = 1
	strengthMultShadow.BorderSizePixel = 0
	strengthMultShadow.Font = Enum.Font.FredokaOne
	strengthMultShadow.TextSize = 36
	strengthMultShadow.TextColor3 = Color3.new(0, 0, 0)
	strengthMultShadow.TextTransparency = 0.25
	strengthMultShadow.TextXAlignment = Enum.TextXAlignment.Left
	strengthMultShadow.TextYAlignment = Enum.TextYAlignment.Center
	strengthMultShadow.Text = ""
	strengthMultShadow.ZIndex = 1
	strengthMultShadow.Parent = strengthMultHolder
	addStroke(strengthMultShadow, 3.6, Color3.new(0, 0, 0), 0.25)

	local strengthMultLabel = Instance.new("TextLabel")
	strengthMultLabel.Name = "MultValue"
	strengthMultLabel.Position = UDim2.fromOffset(0, 2)
	strengthMultLabel.AutomaticSize = Enum.AutomaticSize.X
	strengthMultLabel.Size = UDim2.fromOffset(0, 52)
	strengthMultLabel.BackgroundTransparency = 1
	strengthMultLabel.BorderSizePixel = 0
	strengthMultLabel.Font = Enum.Font.FredokaOne
	strengthMultLabel.TextSize = 36
	strengthMultLabel.TextColor3 = Color3.new(1, 1, 1)
	strengthMultLabel.TextXAlignment = Enum.TextXAlignment.Left
	strengthMultLabel.TextYAlignment = Enum.TextYAlignment.Center
	strengthMultLabel.Text = ""
	strengthMultLabel.ZIndex = 2
	strengthMultLabel.Parent = strengthMultHolder
	addStroke(strengthMultLabel, 3.6, Color3.new(0, 0, 0))
	addCandyGradient(strengthMultLabel, STRENGTH_MULT_TOP, STRENGTH_MULT_BOT)

	-- 4) Active x2 Cash Potion indicator directly above the Cash number (green-gold)
	local cashSpec = PotionConfig.Get("Cash")
	if cashSpec then
		table.insert(
			boostIndicators,
			makeBoostIndicator(
				container,
				"CashBoostRow",
				4,
				62,
				21,
				Color3.fromRGB(96, 255, 118),
				Color3.fromRGB(255, 224, 72),
				cashSpec,
				function(mmss: string)
					return string.format("⚡ x2 (%s)", mmss)
				end
			)
		)
	end

	-- 5) Cash stat row
	local setCashText = makeStatRow(
		container,
		"CashRow",
		5,
		"💵",
		CUSTOM_ICON_IDS.Cash,
		CASH_COLOR
	)

	-- 6) Friend Boost indicator directly below the Cash number (+10% Cash per Roblox friend on server)
	local friendRow = Instance.new("Frame")
	friendRow.Name = "FriendBoostRow"
	friendRow.LayoutOrder = 6
	friendRow.Size = UDim2.fromOffset(420, 24)
	friendRow.BackgroundTransparency = 1
	friendRow.BorderSizePixel = 0
	friendRow.Parent = container

	local friendShadow = Instance.new("TextLabel")
	friendShadow.Name = "FriendBoostShadow"
	friendShadow.Position = UDim2.fromOffset(64, 1)
	friendShadow.Size = UDim2.new(1, -64, 1, 0)
	friendShadow.BackgroundTransparency = 1
	friendShadow.BorderSizePixel = 0
	friendShadow.Font = Enum.Font.FredokaOne
	friendShadow.TextSize = 18
	friendShadow.TextColor3 = Color3.new(0, 0, 0)
	friendShadow.TextTransparency = 0.25
	friendShadow.TextXAlignment = Enum.TextXAlignment.Left
	friendShadow.TextYAlignment = Enum.TextYAlignment.Center
	friendShadow.Text = "👥 Friend Boost: +0%"
	friendShadow.ZIndex = 1
	friendShadow.Parent = friendRow
	addStroke(friendShadow, 2.8, Color3.new(0, 0, 0), 0.25)

	local friendLabel = Instance.new("TextLabel")
	friendLabel.Name = "FriendBoostValue"
	friendLabel.Position = UDim2.fromOffset(62, -1)
	friendLabel.Size = UDim2.new(1, -62, 1, 0)
	friendLabel.BackgroundTransparency = 1
	friendLabel.BorderSizePixel = 0
	friendLabel.Font = Enum.Font.FredokaOne
	friendLabel.TextSize = 18
	friendLabel.TextColor3 = FRIEND_IDLE_COLOR
	friendLabel.TextXAlignment = Enum.TextXAlignment.Left
	friendLabel.TextYAlignment = Enum.TextYAlignment.Center
	friendLabel.Text = "👥 Friend Boost: +0%"
	friendLabel.ZIndex = 2
	friendLabel.Parent = friendRow
	addStroke(friendLabel, 2.8, Color3.new(0, 0, 0))
	local friendGradient = addCandyGradient(friendLabel, FRIEND_ACTIVE_TOP, FRIEND_ACTIVE_BOT)
	friendGradient.Enabled = false

	-- 7) Discreet bright-green passive earnings indicator below (visible only when CashPerSec > 0)
	local cpsRow = Instance.new("Frame")
	cpsRow.Name = "CashPerSecRow"
	cpsRow.LayoutOrder = 7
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

	local function refreshFriendBoost()
		local rawPct = player:GetAttribute("FriendBoostPercent")
		local pct = if type(rawPct) == "number" and rawPct > 0 then math.floor(rawPct) else 0
		local text = string.format("👥 Friend Boost: +%d%%", pct)
		friendShadow.Text = text
		friendLabel.Text = text
		if pct > 0 then
			friendLabel.TextColor3 = Color3.new(1, 1, 1)
			friendGradient.Enabled = true
		else
			friendGradient.Enabled = false
			friendLabel.TextColor3 = FRIEND_IDLE_COLOR
		end
	end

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

	local function refreshStrengthMult()
		local rawMult = player:GetAttribute("ShopStrengthMult")
		local mult = if type(rawMult) == "number" then math.floor(rawMult + 0.5) else 1
		if mult <= 1 then
			local rawDoubles = player:GetAttribute("ShopStrengthDoubles")
			if type(rawDoubles) == "number" and rawDoubles > 0 then
				mult = ShopConfig.GetStrengthMultiplier(rawDoubles)
			end
		end
		if mult > 1 then
			local text = string.format("(x%d)", mult)
			strengthMultShadow.Text = text
			strengthMultLabel.Text = text
			strengthMultHolder.Visible = true
		else
			strengthMultShadow.Text = ""
			strengthMultLabel.Text = ""
			strengthMultHolder.Visible = false
		end
	end

	refreshFriendBoost()
	player:GetAttributeChangedSignal("FriendBoostPercent"):Connect(refreshFriendBoost)

	refreshCashPerSec()
	player:GetAttributeChangedSignal("CashPerSec"):Connect(refreshCashPerSec)

	-- Live Active Potion Timers update loop (smoothly fades out at 00:00)
	local accum = 0
	RunService.Heartbeat:Connect(function(dt: number)
		accum += dt
		if accum < 0.15 then
			return
		end
		accum = 0

		local now = workspace:GetServerTimeNow()
		for _, ind in boostIndicators do
			local endAt = player:GetAttribute(ind.Spec.EndTimeAttribute)
			local remaining = if type(endAt) == "number" then (endAt - now) else 0
			if remaining > 0.05 then
				local formatted = ind.FormatFn(PotionConfig.FormatMMSS(remaining))
				ind.Shadow.Text = formatted
				ind.Label.Text = formatted
				setBoostVisible(ind, true)
			else
				setBoostVisible(ind, false)
			end
		end
	end)

	local leaderstats = player:WaitForChild("leaderstats")
	local strength = leaderstats:WaitForChild("Strength") :: NumberValue
	local cash = leaderstats:WaitForChild("Cash") :: NumberValue

	local function refresh()
		setStrengthText(abbreviateNumber(strength.Value))
		setCashText("$" .. abbreviateNumber(cash.Value))
	end

	PlatformUI.ApplyTextScaledTree(container)

	refresh()
	refreshStrengthMult()
	strength.Changed:Connect(refresh)
	cash.Changed:Connect(refresh)
	player:GetAttributeChangedSignal("ShopStrengthMult"):Connect(refreshStrengthMult)
	player:GetAttributeChangedSignal("ShopStrengthDoubles"):Connect(refreshStrengthMult)
end

return Hud
