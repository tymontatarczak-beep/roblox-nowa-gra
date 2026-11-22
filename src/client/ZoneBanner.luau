--!strict
-- Top-of-screen zone entry banner with pop-in/fade-out TweenService animation.
-- Displays below DayHud ("DAY X | 05:00") whenever the player enters a new zone.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local MeteorConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MeteorConfig"))

local ZoneBanner = {}

type ZoneBox = {
	Key: string,
	Text: string,
	Color: Color3,
	MinX: number,
	MaxX: number,
	MinZ: number,
	MaxZ: number,
}

local SAFE_ZONE_KEY = "SafeZone"
local SAFE_ZONE_TEXT = "SAFE ZONE 🛡️"
local SAFE_ZONE_COLOR = Color3.fromRGB(130, 255, 165)

local EDGE_DEBOUNCE_SECONDS = 0.8
local HOLD_SECONDS = 2.0
local POLL_INTERVAL = 0.1

local function readZoneBoxes(zonesFolder: Instance): { ZoneBox }
	local boxes: { ZoneBox } = {}
	for _, zoneCfg in MeteorConfig.Zones do
		local zoneModel = zonesFolder:FindFirstChild("Zone_" .. zoneCfg.Index)
		local floor = zoneModel and zoneModel:FindFirstChild("Floor")
		if floor and floor:IsA("BasePart") then
			local pos = floor.Position
			local half = floor.Size / 2
			table.insert(boxes, {
				Key = "Zone_" .. zoneCfg.Index,
				Text = zoneCfg.BannerText,
				Color = zoneCfg.BannerColor,
				MinX = pos.X - half.X,
				MaxX = pos.X + half.X,
				MinZ = pos.Z - half.Z,
				MaxZ = pos.Z + half.Z,
			})
		end
	end
	return boxes
end

local function detectZone(pos: Vector3, boxes: { ZoneBox }): (string, string, Color3)
	for _, box in boxes do
		if pos.X >= box.MinX and pos.X <= box.MaxX and pos.Z >= box.MinZ and pos.Z <= box.MaxZ then
			return box.Key, box.Text, box.Color
		end
	end
	return SAFE_ZONE_KEY, SAFE_ZONE_TEXT, SAFE_ZONE_COLOR
end

function ZoneBanner.Init()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local gui = Instance.new("ScreenGui")
	gui.Name = "ZoneBannerGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.DisplayOrder = 5
	gui.Parent = playerGui

	local container = Instance.new("Frame")
	container.Name = "BannerContainer"
	container.AnchorPoint = Vector2.new(0.5, 0)
	container.Position = UDim2.new(0.5, 0, 0.12, 0)
	container.Size = UDim2.fromOffset(520, 68)
	container.BackgroundTransparency = 1
	container.Visible = false
	container.Parent = gui

	local uiScale = Instance.new("UIScale")
	uiScale.Scale = 1
	uiScale.Parent = container

	-- Soft drop shadow beneath the main banner text
	local shadow = Instance.new("TextLabel")
	shadow.Name = "Shadow"
	shadow.Size = UDim2.fromScale(1, 1)
	shadow.Position = UDim2.fromOffset(0, 5)
	shadow.BackgroundTransparency = 1
	shadow.Font = Enum.Font.GothamBlack
	shadow.TextSize = 46
	shadow.Text = ""
	shadow.TextColor3 = Color3.fromRGB(10, 14, 22)
	shadow.TextTransparency = 1
	shadow.ZIndex = 1
	shadow.Parent = container

	local shadowStroke = Instance.new("UIStroke")
	shadowStroke.Color = Color3.fromRGB(10, 14, 22)
	shadowStroke.Thickness = 6
	shadowStroke.Transparency = 1
	shadowStroke.LineJoinMode = Enum.LineJoinMode.Round
	shadowStroke.Parent = shadow

	-- Main banner label with thick dark UIStroke
	local label = Instance.new("TextLabel")
	label.Name = "Title"
	label.Size = UDim2.fromScale(1, 1)
	label.Position = UDim2.fromOffset(0, 0)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextSize = 46
	label.Text = ""
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextTransparency = 1
	label.ZIndex = 2
	label.Parent = container

	local mainStroke = Instance.new("UIStroke")
	mainStroke.Color = Color3.fromRGB(18, 22, 32)
	mainStroke.Thickness = 4.5
	mainStroke.Transparency = 1
	mainStroke.LineJoinMode = Enum.LineJoinMode.Round
	mainStroke.Parent = label

	local activeTweens: { Tween } = {}
	local animToken = 0

	local function cancelTweens()
		for _, t in activeTweens do
			t:Cancel()
		end
		table.clear(activeTweens)
	end

	local function playTween(inst: Instance, info: TweenInfo, props: { [string]: any })
		local t = TweenService:Create(inst, info, props)
		table.insert(activeTweens, t)
		t:Play()
	end

	local function showBanner(text: string, color: Color3)
		animToken += 1
		local token = animToken
		cancelTweens()

		label.Text = text
		label.TextColor3 = color
		shadow.Text = text

		-- Pop-in initial state
		container.Position = UDim2.new(0.5, 0, 0.105, 0)
		container.Visible = true
		uiScale.Scale = 0.72
		label.TextTransparency = 1
		mainStroke.Transparency = 1
		shadow.TextTransparency = 1
		shadowStroke.Transparency = 1

		local popInfo = TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		playTween(uiScale, popInfo, { Scale = 1 })
		playTween(container, popInfo, { Position = UDim2.new(0.5, 0, 0.12, 0) })

		local fadeInInfo = TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		playTween(label, fadeInInfo, { TextTransparency = 0 })
		playTween(mainStroke, fadeInInfo, { Transparency = 0 })
		playTween(shadow, fadeInInfo, { TextTransparency = 0.55 })
		playTween(shadowStroke, fadeInInfo, { Transparency = 0.65 })

		task.delay(0.28 + HOLD_SECONDS, function()
			if token ~= animToken then
				return
			end
			cancelTweens()
			local fadeOutInfo = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			playTween(label, fadeOutInfo, { TextTransparency = 1 })
			playTween(mainStroke, fadeOutInfo, { Transparency = 1 })
			playTween(shadow, fadeOutInfo, { TextTransparency = 1 })
			playTween(shadowStroke, fadeOutInfo, { Transparency = 1 })
			playTween(uiScale, fadeOutInfo, { Scale = 0.92 })
			playTween(container, fadeOutInfo, { Position = UDim2.new(0.5, 0, 0.11, 0) })

			task.delay(0.36, function()
				if token == animToken then
					container.Visible = false
				end
			end)
		end)
	end

	task.spawn(function()
		while workspace:GetAttribute("MapReady") ~= true do
			task.wait(0.2)
		end
		local zonesFolder = workspace:WaitForChild("MeteorZones")
		local boxes = readZoneBoxes(zonesFolder)
		zonesFolder.ChildAdded:Connect(function()
			task.defer(function()
				boxes = readZoneBoxes(zonesFolder)
			end)
		end)

		local currentZoneKey: string? = nil
		local lastChangeTime = 0
		local elapsed = 0

		RunService.Heartbeat:Connect(function(dt: number)
			elapsed += dt
			if elapsed < POLL_INTERVAL then
				return
			end
			elapsed = 0

			local character = player.Character
			local hrp = character and character:FindFirstChild("HumanoidRootPart")
			if not (hrp and hrp:IsA("BasePart")) then
				return
			end

			local zoneKey, zoneText, zoneColor = detectZone(hrp.Position, boxes)

			-- Record initial zone on first frame without flashing a banner before the player moves
			if currentZoneKey == nil then
				currentZoneKey = zoneKey
				return
			end

			if zoneKey == currentZoneKey then
				return
			end

			local now = os.clock()
			if now - lastChangeTime < EDGE_DEBOUNCE_SECONDS then
				return
			end

			currentZoneKey = zoneKey
			lastChangeTime = now
			showBanner(zoneText, zoneColor)
		end)
	end)
end

return ZoneBanner
