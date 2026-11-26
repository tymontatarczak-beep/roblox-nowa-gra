--!strict
-- Unified candy notification system (zero dark background boxes):
-- Dynamic RichText FredokaOne labels with thick black UIStroke, soft drop shadow,
-- elastic Back pop-in (0.35 -> 1.06 -> 1.0), playful +/-4 deg tilt-to-0, 2.1s hold,
-- and smooth upward float-out fade with vertical stacking for concurrent messages.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local CandyNotify = {}

local BASE_Y_SCALE = 0.20
local STACK_STEP_PX = 48
local MAX_VISIBLE = 3
local HOLD_DURATION = 2.1
local FADE_DURATION = 0.36
local FLOAT_UP_PX = 36
local DEDUPE_WINDOW = 0.75

type ActiveEntry = {
	Holder: Frame,
	MainLabel: TextLabel,
	MainStroke: UIStroke,
	ShadowLabel: TextLabel,
	ShadowStroke: UIStroke,
	UiScale: UIScale,
	SlotIndex: number,
	Dismissed: boolean,
}

local rng = Random.new()
local screenGui: ScreenGui? = nil
local activeEntries: { ActiveEntry } = {}
local lastShownByText: { [string]: number } = {}
local initialized = false

local function stripRichTags(text: string): string
	local stripped = string.gsub(text, "<[^>]+>", "")
	return stripped
end

local function ensureGui(): ScreenGui
	if screenGui and screenGui.Parent then
		return screenGui
	end
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local gui = Instance.new("ScreenGui")
	gui.Name = "CandyNotifyGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 80
	gui.Parent = playerGui
	screenGui = gui
	return gui
end

local function targetPositionForSlot(slotIndex: number): UDim2
	return UDim2.new(0.5, 0, BASE_Y_SCALE, slotIndex * STACK_STEP_PX)
end

local function dismissEntry(entry: ActiveEntry)
	if entry.Dismissed then
		return
	end
	entry.Dismissed = true

	for i, e in activeEntries do
		if e == entry then
			table.remove(activeEntries, i)
			break
		end
	end

	local curPos = entry.Holder.Position
	local endPos = UDim2.new(curPos.X.Scale, curPos.X.Offset, curPos.Y.Scale, curPos.Y.Offset - FLOAT_UP_PX)
	local fadeInfo = TweenInfo.new(FADE_DURATION, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

	TweenService:Create(entry.Holder, fadeInfo, { Position = endPos }):Play()
	TweenService:Create(entry.MainLabel, fadeInfo, { TextTransparency = 1 }):Play()
	TweenService:Create(entry.MainStroke, fadeInfo, { Transparency = 1 }):Play()
	TweenService:Create(entry.ShadowLabel, fadeInfo, { TextTransparency = 1 }):Play()
	TweenService:Create(entry.ShadowStroke, fadeInfo, { Transparency = 1 }):Play()

	task.delay(FADE_DURATION + 0.05, function()
		if entry.Holder.Parent then
			entry.Holder:Destroy()
		end
	end)
end

local function shiftExistingEntries()
	local shiftInfo = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	for _, entry in activeEntries do
		if not entry.Dismissed then
			entry.SlotIndex += 1
			TweenService:Create(entry.Holder, shiftInfo, {
				Position = targetPositionForSlot(entry.SlotIndex),
			}):Play()
		end
	end

	-- Gently fade out oldest entries if we exceed MAX_VISIBLE
	while #activeEntries >= MAX_VISIBLE do
		dismissEntry(activeEntries[1])
	end
end

function CandyNotify.Show(richText: string, holdDuration: number?)
	if type(richText) ~= "string" or richText == "" then
		return
	end

	local now = os.clock()
	local prev = lastShownByText[richText]
	if prev and (now - prev) < DEDUPE_WINDOW then
		return
	end
	lastShownByText[richText] = now

	local gui = ensureGui()
	shiftExistingEntries()

	local holder = Instance.new("Frame")
	holder.Name = "CandyToast"
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = targetPositionForSlot(0)
	holder.Size = UDim2.new(0.92, 0, 0, 54)
	holder.BackgroundTransparency = 1
	holder.BorderSizePixel = 0
	holder.Rotation = if rng:NextInteger(0, 1) == 0 then -4 else 4
	holder.Parent = gui

	local uiScale = Instance.new("UIScale")
	uiScale.Scale = 0.35
	uiScale.Parent = holder

	local shadowText = stripRichTags(richText)

	local shadowLabel = Instance.new("TextLabel")
	shadowLabel.Name = "Shadow"
	shadowLabel.Position = UDim2.fromOffset(2, 4)
	shadowLabel.Size = UDim2.fromScale(1, 1)
	shadowLabel.BackgroundTransparency = 1
	shadowLabel.BorderSizePixel = 0
	shadowLabel.Font = Enum.Font.FredokaOne
	shadowLabel.RichText = false
	shadowLabel.Text = shadowText
	shadowLabel.TextSize = 34
	shadowLabel.TextWrapped = true
	shadowLabel.TextColor3 = Color3.fromRGB(10, 12, 18)
	shadowLabel.TextTransparency = 0.35
	shadowLabel.ZIndex = 1
	shadowLabel.Parent = holder

	local shadowStroke = Instance.new("UIStroke")
	shadowStroke.Color = Color3.fromRGB(0, 0, 0)
	shadowStroke.Thickness = 4.2
	shadowStroke.LineJoinMode = Enum.LineJoinMode.Round
	shadowStroke.Transparency = 0.45
	shadowStroke.Parent = shadowLabel

	local mainLabel = Instance.new("TextLabel")
	mainLabel.Name = "Title"
	mainLabel.Position = UDim2.fromOffset(0, 0)
	mainLabel.Size = UDim2.fromScale(1, 1)
	mainLabel.BackgroundTransparency = 1
	mainLabel.BorderSizePixel = 0
	mainLabel.Font = Enum.Font.FredokaOne
	mainLabel.RichText = true
	mainLabel.Text = richText
	mainLabel.TextSize = 34
	mainLabel.TextWrapped = true
	mainLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	mainLabel.TextTransparency = 0
	mainLabel.ZIndex = 2
	mainLabel.Parent = holder

	local mainStroke = Instance.new("UIStroke")
	mainStroke.Color = Color3.fromRGB(12, 14, 22)
	mainStroke.Thickness = 4.2
	mainStroke.LineJoinMode = Enum.LineJoinMode.Round
	mainStroke.Transparency = 0
	mainStroke.Parent = mainLabel

	local entry: ActiveEntry = {
		Holder = holder,
		MainLabel = mainLabel,
		MainStroke = mainStroke,
		ShadowLabel = shadowLabel,
		ShadowStroke = shadowStroke,
		UiScale = uiScale,
		SlotIndex = 0,
		Dismissed = false,
	}
	table.insert(activeEntries, entry)

	-- Springy pop-in: 0.35 -> 1.06 (Back) -> 1.0 + smooth rotation to 0
	local popTween = TweenService:Create(
		uiScale,
		TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Scale = 1.06 }
	)
	popTween.Completed:Once(function()
		if uiScale.Parent and not entry.Dismissed then
			TweenService:Create(
				uiScale,
				TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Scale = 1.0 }
			):Play()
		end
	end)
	popTween:Play()

	TweenService:Create(
		holder,
		TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Rotation = 0 }
	):Play()

	local duration = if type(holdDuration) == "number" and holdDuration > 0 then holdDuration else HOLD_DURATION
	task.delay(duration, function()
		dismissEntry(entry)
	end)
end

function CandyNotify.Init()
	if initialized then
		return
	end
	initialized = true
	ensureGui()

	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local noticeRemote = remotes:WaitForChild("Notice") :: RemoteEvent
	local coreSecuredRemote = remotes:WaitForChild("CoreSecured") :: RemoteEvent

	noticeRemote.OnClientEvent:Connect(function(message: any)
		if type(message) == "string" and message ~= "" then
			CandyNotify.Show(message)
		end
	end)

	coreSecuredRemote.OnClientEvent:Connect(function()
		CandyNotify.Show('✨ <font color="#52FF7A">Orb Secured!</font> Place it on your Plot! 🥚')
	end)
end

return CandyNotify
