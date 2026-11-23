--!strict
-- Client-only visuals for bases and training stations:
-- 1) Dynamic visibility of Workspace/TrainingStations (own always visible, others' treadmill visible only while IsInUse;
--    UpgradeSign is strictly owner-only and always hidden on other players' stations).
-- 2) Floating circular avatar + bold nickname above every occupied base (no signs on free bases).
-- 3) Client-only "MY BASE" home marker above the LocalPlayer's assigned plot (positioned above the avatar).
local Players = game:GetService("Players")

local BaseVisuals = {}

type PartDefaults = {
	Transparency: number,
	CanCollide: boolean,
	CanQuery: boolean,
	CanTouch: boolean,
}

local partDefaults: { [BasePart]: PartDefaults } = setmetatable({}, { __mode = "k" }) :: any
local watchedStations: { [Model]: boolean } = {}
local watchedPlots: { [Model]: boolean } = {}

local function cachePart(part: BasePart): PartDefaults
	local cached = partDefaults[part]
	if not cached then
		cached = {
			Transparency = part.Transparency,
			CanCollide = part.CanCollide,
			CanQuery = part.CanQuery,
			CanTouch = part.CanTouch,
		}
		partDefaults[part] = cached
	end
	return cached
end

local function applyStationVisibility(station: Model, localUserId: number)
	local ownerId = station:GetAttribute("OwnerUserId")
	local isInUse = station:GetAttribute("IsInUse") == true
	local isUpgrading = station:GetAttribute("IsUpgrading") == true
	local isOwn = ownerId == localUserId
	local visible = isOwn or isInUse
	local upgradeSign = station:FindFirstChild("UpgradeSign")

	for _, desc in station:GetDescendants() do
		local isSignDescendant = upgradeSign ~= nil and desc:IsDescendantOf(upgradeSign)
		local descVisible = if isSignDescendant then isOwn else visible

		if desc:IsA("BasePart") then
			local defaults = cachePart(desc)
			if descVisible then
				desc.Transparency = defaults.Transparency
				desc.CanCollide = defaults.CanCollide
				desc.CanQuery = defaults.CanQuery
				desc.CanTouch = defaults.CanTouch
			else
				desc.Transparency = 1
				desc.CanCollide = false
				desc.CanQuery = false
				desc.CanTouch = false
			end
		elseif desc:IsA("SurfaceGui") or desc:IsA("BillboardGui") then
			desc.Enabled = descVisible
		elseif desc:IsA("PointLight") then
			desc.Enabled = descVisible
		elseif desc:IsA("ProximityPrompt") then
			desc.Enabled = isOwn and not isInUse and not isUpgrading
		elseif desc:IsA("ParticleEmitter") then
			desc.Enabled = false
		end
	end
end

local function watchStation(station: Instance, localUserId: number)
	if not station:IsA("Model") or watchedStations[station] then
		return
	end
	watchedStations[station] = true

	-- Cache defaults before hiding anything
	for _, desc in station:GetDescendants() do
		if desc:IsA("BasePart") then
			cachePart(desc)
		end
	end

	local function refresh()
		applyStationVisibility(station, localUserId)
	end

	station:GetAttributeChangedSignal("OwnerUserId"):Connect(refresh)
	station:GetAttributeChangedSignal("IsInUse"):Connect(refresh)
	station:GetAttributeChangedSignal("IsUpgrading"):Connect(refresh)
	station:GetAttributeChangedSignal("TrainingLevel"):Connect(refresh)
	station.DescendantAdded:Connect(function(desc)
		if desc:IsA("BasePart") then
			cachePart(desc)
		end
		refresh()
	end)

	refresh()
end

local function getPlotAdornee(plot: Model): BasePart?
	local beam = plot:FindFirstChild("ArchBeam")
	if beam and beam:IsA("BasePart") then
		return beam
	end
	if plot.PrimaryPart then
		return plot.PrimaryPart
	end
	local base = plot:FindFirstChild("Base")
	return if base and base:IsA("BasePart") then base else nil
end

local function resolveOwnerName(plot: Model, ownerUserId: number): string
	local attrName = plot:GetAttribute("OwnerDisplayName")
	if type(attrName) == "string" and attrName ~= "" then
		return attrName
	end
	local ownerPlayer = Players:GetPlayerByUserId(ownerUserId)
	if ownerPlayer then
		return ownerPlayer.DisplayName
	end
	return "Player"
end

local function createOwnerAvatarMarker(plot: Model, adornee: BasePart, ownerUserId: number, displayName: string): BillboardGui
	local board = Instance.new("BillboardGui")
	board.Name = "OwnerAvatarMarker"
	board.Adornee = adornee
	board.Size = UDim2.fromOffset(170, 122)
	board.StudsOffsetWorldSpace = if adornee.Name == "ArchBeam" then Vector3.new(0, 5.2, 0) else Vector3.new(0, 14.5, 0)
	board.AlwaysOnTop = false
	board.MaxDistance = 320
	board:SetAttribute("OwnerUserId", ownerUserId)

	-- Outer colorful ring with thick black outline (no dark rectangular background)
	local ring = Instance.new("Frame")
	ring.Name = "AvatarRing"
	ring.AnchorPoint = Vector2.new(0.5, 0)
	ring.Position = UDim2.new(0.5, 0, 0, 4)
	ring.Size = UDim2.fromOffset(80, 80)
	ring.BackgroundColor3 = Color3.fromRGB(255, 224, 84)
	ring.BorderSizePixel = 0
	ring.Parent = board

	local ringCorner = Instance.new("UICorner")
	ringCorner.CornerRadius = UDim.new(1, 0)
	ringCorner.Parent = ring

	local ringStroke = Instance.new("UIStroke")
	ringStroke.Color = Color3.fromRGB(16, 20, 28)
	ringStroke.Thickness = 4.5
	ringStroke.Parent = ring

	local avatar = Instance.new("ImageLabel")
	avatar.Name = "AvatarImage"
	avatar.AnchorPoint = Vector2.new(0.5, 0.5)
	avatar.Position = UDim2.fromScale(0.5, 0.5)
	avatar.Size = UDim2.new(1, -8, 1, -8)
	avatar.BackgroundColor3 = Color3.fromRGB(224, 240, 255)
	avatar.BorderSizePixel = 0
	avatar.ScaleType = Enum.ScaleType.Crop
	avatar.Image = ""
	avatar.Parent = ring

	local avatarCorner = Instance.new("UICorner")
	avatarCorner.CornerRadius = UDim.new(1, 0)
	avatarCorner.Parent = avatar

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "OwnerName"
	nameLabel.Size = UDim2.new(1, 0, 0, 32)
	nameLabel.Position = UDim2.fromOffset(0, 88)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.GothamBlack
	nameLabel.Text = displayName
	nameLabel.TextScaled = true
	nameLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	nameLabel.Parent = board

	local nameStroke = Instance.new("UIStroke")
	nameStroke.Color = Color3.fromRGB(15, 18, 26)
	nameStroke.Thickness = 3.5
	nameStroke.LineJoinMode = Enum.LineJoinMode.Round
	nameStroke.Parent = nameLabel

	board.Parent = adornee

	-- Safely load player headshot asynchronously (skip invalid/negative Studio test IDs cleanly)
	if ownerUserId > 0 then
		task.spawn(function()
			local ok, content, isReady = pcall(
				Players.GetUserThumbnailAsync,
				Players,
				ownerUserId,
				Enum.ThumbnailType.HeadShot,
				Enum.ThumbnailSize.Size150x150
			)
			if ok and isReady and type(content) == "string" and content ~= "" and avatar.Parent and plot:GetAttribute("OwnerUserId") == ownerUserId then
				avatar.Image = content
			end
		end)
	end

	return board
end

local function createMyBaseMarker(adornee: BasePart): BillboardGui
	local board = Instance.new("BillboardGui")
	board.Name = "MyBaseMarker"
	board.Adornee = adornee
	board.Size = UDim2.fromOffset(156, 74)
	board.StudsOffsetWorldSpace = if adornee.Name == "ArchBeam" then Vector3.new(0, 12.8, 0) else Vector3.new(0, 22.0, 0)
	board.AlwaysOnTop = true
	board.MaxDistance = 2000

	local icon = Instance.new("TextLabel")
	icon.Name = "HomeIcon"
	icon.Size = UDim2.new(1, 0, 0, 38)
	icon.Position = UDim2.fromOffset(0, 0)
	icon.BackgroundTransparency = 1
	icon.Font = Enum.Font.GothamBlack
	icon.Text = "🏠"
	icon.TextScaled = true
	icon.TextColor3 = Color3.new(1, 1, 1)
	icon.TextStrokeTransparency = 0.2
	icon.Parent = board

	local label = Instance.new("TextLabel")
	label.Name = "Title"
	label.Size = UDim2.new(1, 0, 0, 32)
	label.Position = UDim2.fromOffset(0, 40)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.Text = "MY BASE"
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(255, 230, 90)
	label.TextStrokeColor3 = Color3.fromRGB(15, 18, 26)
	label.TextStrokeTransparency = 0
	label.Parent = board

	board.Parent = adornee
	return board
end

local function updatePlotMarkers(plot: Model, localUserId: number)
	local rawOwner = plot:GetAttribute("OwnerUserId")
	local ownerUserId = if type(rawOwner) == "number" then rawOwner else 0
	local isOccupied = ownerUserId ~= 0
	local isOwn = isOccupied and ownerUserId == localUserId

	local target = getPlotAdornee(plot)

	-- 1) Owner avatar + name billboard (visible to everyone on every occupied base; absent on free bases)
	local existingAvatar = plot:FindFirstChild("OwnerAvatarMarker", true)
	if isOccupied and target then
		local displayName = resolveOwnerName(plot, ownerUserId)
		if existingAvatar and existingAvatar:IsA("BillboardGui") and existingAvatar:GetAttribute("OwnerUserId") == ownerUserId then
			local nameLabel = existingAvatar:FindFirstChild("OwnerName")
			if nameLabel and nameLabel:IsA("TextLabel") then
				nameLabel.Text = displayName
			end
		else
			if existingAvatar then
				existingAvatar:Destroy()
			end
			createOwnerAvatarMarker(plot, target, ownerUserId, displayName)
		end
	elseif existingAvatar then
		existingAvatar:Destroy()
	end

	-- 2) Local-only "MY BASE" home marker positioned cleanly above the avatar
	local existingMyBase = plot:FindFirstChild("MyBaseMarker", true)
	if isOwn and target then
		if not existingMyBase then
			createMyBaseMarker(target)
		end
	elseif existingMyBase then
		existingMyBase:Destroy()
	end
end

local function watchPlot(plot: Instance, localUserId: number)
	if not plot:IsA("Model") or watchedPlots[plot] then
		return
	end
	watchedPlots[plot] = true

	local function refresh()
		updatePlotMarkers(plot, localUserId)
	end

	plot:GetAttributeChangedSignal("OwnerUserId"):Connect(refresh)
	plot:GetAttributeChangedSignal("OwnerDisplayName"):Connect(refresh)
	plot.ChildAdded:Connect(function(child)
		if child.Name == "ArchBeam" or child.Name == "Base" then
			refresh()
		end
	end)

	refresh()
end

function BaseVisuals.Init()
	local localUserId = Players.LocalPlayer.UserId

	task.spawn(function()
		local stationsFolder = workspace:WaitForChild("TrainingStations")
		stationsFolder.ChildAdded:Connect(function(child)
			watchStation(child, localUserId)
		end)
		for _, child in stationsFolder:GetChildren() do
			watchStation(child, localUserId)
		end
	end)

	task.spawn(function()
		local plotsFolder = workspace:WaitForChild("PlotSpawns")
		plotsFolder.ChildAdded:Connect(function(child)
			watchPlot(child, localUserId)
		end)
		for _, child in plotsFolder:GetChildren() do
			watchPlot(child, localUserId)
		end
	end)
end

return BaseVisuals
