--!strict
-- Client-only visuals for Stage 3A:
-- 1) Dynamic visibility of Workspace/TrainingStations (own always visible, others visible only while IsInUse).
-- 2) Client-only "MY BASE" home marker above the LocalPlayer's assigned plot.
local Players = game:GetService("Players")

local BaseVisuals = {}

type PartDefaults = {
	Transparency: number,
	CanCollide: boolean,
}

local partDefaults: { [BasePart]: PartDefaults } = {}
local watchedStations: { [Model]: boolean } = {}
local watchedPlots: { [Model]: boolean } = {}

local function cachePart(part: BasePart): PartDefaults
	local cached = partDefaults[part]
	if not cached then
		cached = {
			Transparency = part.Transparency,
			CanCollide = part.CanCollide,
		}
		partDefaults[part] = cached
	end
	return cached
end

local function applyStationVisibility(station: Model, localUserId: number)
	local ownerId = station:GetAttribute("OwnerUserId")
	local isInUse = station:GetAttribute("IsInUse") == true
	local isOwn = ownerId == localUserId
	local visible = isOwn or isInUse

	for _, desc in station:GetDescendants() do
		if desc:IsA("BasePart") then
			local defaults = cachePart(desc)
			if visible then
				desc.Transparency = defaults.Transparency
				desc.CanCollide = defaults.CanCollide
			else
				desc.Transparency = 1
				desc.CanCollide = false
			end
		elseif desc:IsA("BillboardGui") then
			desc.Enabled = visible
		elseif desc:IsA("ProximityPrompt") then
			desc.Enabled = isOwn and not isInUse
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
	station.DescendantAdded:Connect(function(desc)
		if desc:IsA("BasePart") then
			cachePart(desc)
		end
		refresh()
	end)

	refresh()
end

local function createMyBaseMarker(adornee: BasePart): BillboardGui
	local board = Instance.new("BillboardGui")
	board.Name = "MyBaseMarker"
	board.Adornee = adornee
	board.Size = UDim2.fromOffset(156, 74)
	board.StudsOffsetWorldSpace = if adornee.Name == "OwnerSign" then Vector3.new(0, 6.2, 0) else Vector3.new(0, 18, 0)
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

local function updatePlotMarker(plot: Model, localUserId: number)
	local isOwn = plot:GetAttribute("OwnerUserId") == localUserId
	local existing = plot:FindFirstChild("MyBaseMarker", true)

	if isOwn then
		if existing then
			return
		end
		local sign = plot:FindFirstChild("OwnerSign")
		local target: BasePart? = if sign and sign:IsA("BasePart")
			then sign
			elseif plot.PrimaryPart then plot.PrimaryPart
			else nil
		if target then
			createMyBaseMarker(target)
		end
	elseif existing then
		existing:Destroy()
	end
end

local function watchPlot(plot: Instance, localUserId: number)
	if not plot:IsA("Model") or watchedPlots[plot] then
		return
	end
	watchedPlots[plot] = true

	local function refresh()
		updatePlotMarker(plot, localUserId)
	end

	plot:GetAttributeChangedSignal("OwnerUserId"):Connect(refresh)
	plot.ChildAdded:Connect(function(child)
		if child.Name == "OwnerSign" or child.Name == "Base" then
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
