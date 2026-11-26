--!strict
-- Candy-style Fuse Machine UI (3 Gobbler slots, inventory picker modal, glowing connecting pipes,
-- central result chamber with 1.5s shake/pulse animation & 3D Orb reveal, dynamic odds preview),
-- proximity pad auto-open/close (5.5 / 8.5 studs), and 60 FPS 3D RoofMysteryOrb animation.
-- ZERO external rbxassetid:// assets — SmoothPlastic, Neon, ViewportFrame, UIGradient, UIStroke, UICorner only.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MeteorConfig = require(Shared:WaitForChild("MeteorConfig"))
local CoreVisuals = require(Shared:WaitForChild("CoreVisuals"))
local GooberConfig = require(Shared:WaitForChild("GooberConfig"))
local ZoneConfig = require(Shared:WaitForChild("ZoneConfig"))
local UISounds = require(script.Parent.UISounds)

type InventoryItem = {
	Id: string,
	ItemKind: "Core" | "Goober",
	ZoneIndex: number,
	MeteorId: number,
	MeteorType: string,
	Rarity: MeteorConfig.Rarity,
	Name: string?,
	CashPerSec: number?,
	WeightKg: number?,
	SellPrice: number?,
}

type FuseResultPayload = {
	Success: boolean,
	Error: string?,
	ItemId: string?,
	ZoneIndex: number?,
	MeteorId: number?,
	MeteorType: string?,
	Rarity: MeteorConfig.Rarity?,
	SizeLevel: number?,
	WeightKg: number?,
	WasLuckyJump: boolean?,
	WasLuckySize: boolean?,
}

type SlotUI = {
	Index: number,
	Frame: Frame,
	BorderStroke: UIStroke,
	EmptyGroup: Frame,
	FilledGroup: Frame,
	Viewport: ViewportFrame,
	Camera: Camera,
	RarityLabel: TextLabel,
	WeightLabel: TextLabel,
	RemoveBtn: TextButton,
	PreviewModel: Model?,
	PreviewCenterOffset: Vector3,
}

type PickerEntry = {
	Model: Model?,
	CenterOffset: Vector3,
}

local FuseMachine = {}

local OPEN_DIST = 5.5
local CLOSE_DIST = 8.5
local FUSE_ANIM_DURATION = 1.5

local RARITY_TO_RANK: { [MeteorConfig.Rarity]: number } = {
	Common = 1,
	Uncommon = 2,
	Rare = 3,
	Epic = 4,
	Legendary = 5,
	Mythic = 6,
	Cosmic = 7,
	Secret = 8,
	Eternal = 9,
}

local RANK_TO_RARITY: { MeteorConfig.Rarity } = {
	"Common",
	"Uncommon",
	"Rare",
	"Epic",
	"Legendary",
	"Mythic",
	"Cosmic",
	"Secret",
	"Eternal",
}

local MAX_RANK = #RANK_TO_RARITY

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local PIPE_OFF_COLOR = rgb(52, 58, 74)
local PIPE_ON_COLOR = rgb(75, 255, 94)
local PIPE_PULSE_COLOR = rgb(255, 118, 245)

local function addCorner(parent: Instance, px: number): UICorner
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, px)
	c.Parent = parent
	return c
end

local function addTextStroke(parent: Instance, thickness: number, color: Color3?): UIStroke
	local s = Instance.new("UIStroke")
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	s.Color = color or rgb(12, 14, 20)
	s.Thickness = thickness
	s.LineJoinMode = Enum.LineJoinMode.Round
	s.Parent = parent
	return s
end

local function addBorderStroke(parent: Instance, thickness: number, color: Color3?): UIStroke
	local s = Instance.new("UIStroke")
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Color = color or rgb(12, 14, 20)
	s.Thickness = thickness
	s.LineJoinMode = Enum.LineJoinMode.Round
	s.Parent = parent
	return s
end

-- Pure-UI diagonal semi-transparent glossy stripes (zero rbxassetid)
local function addDiagonalStripes(parent: Instance, count: number, stripeWidthPx: number, spacingPx: number, transparency: number)
	local holder = Instance.new("Frame")
	holder.Name = "StripeLayer"
	holder.Size = UDim2.fromScale(1, 1)
	holder.BackgroundTransparency = 1
	holder.BorderSizePixel = 0
	holder.ClipsDescendants = true
	holder.ZIndex = 1
	holder.Parent = parent

	for i = 0, count - 1 do
		local strip = Instance.new("Frame")
		strip.Name = "Stripe_" .. tostring(i + 1)
		strip.AnchorPoint = Vector2.new(0.5, 0.5)
		strip.Size = UDim2.new(0, stripeWidthPx, 2.8, 0)
		strip.Position = UDim2.new(0, -40 + i * spacingPx, 0.5, 0)
		strip.Rotation = -24
		strip.BackgroundColor3 = Color3.new(1, 1, 1)
		strip.BackgroundTransparency = transparency
		strip.BorderSizePixel = 0
		strip.ZIndex = 1
		strip.Parent = holder
	end
end

local function getItemWeightKg(item: InventoryItem): number
	if type(item.WeightKg) == "number" and item.WeightKg > 0 then
		return math.round(item.WeightKg)
	end
	return 1
end

local function populateViewport(
	vp: ViewportFrame,
	cam: Camera,
	zoneIndex: number,
	meteorId: number,
	meteorType: string?,
	isGoober: boolean
): (Model?, Vector3)
	for _, child in vp:GetChildren() do
		if child:IsA("Model") then
			child:Destroy()
		end
	end

	local model: Model?
	if isGoober then
		model = GooberConfig.BuildGoober(zoneIndex, meteorId, 1, false, meteorType)
	else
		model = CoreVisuals.BuildCore(zoneIndex, meteorId, 1, false, meteorType)
	end

	if not model then
		return nil, Vector3.zero
	end

	model.Parent = vp
	local bbCFrame, bbSize = model:GetBoundingBox()
	local centerOffset = model:GetPivot():ToObjectSpace(bbCFrame).Position
	local radius = math.max(0.85, bbSize.Magnitude * 0.5)
	local camDist = (radius / math.sin(math.rad(18))) * 0.86

	if isGoober then
		vp.LightDirection = Vector3.new(-0.8, -1.0, 0.9)
		model:PivotTo(CFrame.Angles(math.rad(-6), math.rad(18), 0) * CFrame.new(-centerOffset))
		cam.CFrame = CFrame.lookAt(Vector3.new(0, camDist * 0.16, -camDist), Vector3.new(0, 0, 0))
	else
		vp.LightDirection = Vector3.new(-1, -1.1, -0.7)
		model:PivotTo(CFrame.Angles(math.rad(-14), math.rad(28), 0) * CFrame.new(-centerOffset))
		cam.CFrame = CFrame.lookAt(Vector3.new(0, camDist * 0.22, camDist), Vector3.new(0, 0, 0))
	end

	return model, centerOffset
end

function FuseMachine.Init()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local inventoryUpdatedRemote = remotes:WaitForChild("InventoryUpdated") :: RemoteEvent
	local requestInventoryRemote = remotes:WaitForChild("RequestInventory") :: RemoteEvent
	local fuseRequestRemote = remotes:WaitForChild("FuseGobblersRequest") :: RemoteEvent
	local fuseResultRemote = remotes:WaitForChild("FuseResultEvent") :: RemoteEvent

	local allGoobers: { InventoryItem } = {}
	local slotItemIds: { string? } = { nil, nil, nil }
	local activePickerSlot: number? = nil
	local pickerEntries: { PickerEntry } = {}

	local isOpen = false
	local dismissedUntilExit = false
	local isFusing = false
	local fuseAnimStart = 0
	local hasResult = false
	local resultModel: Model? = nil
	local resultCenterOffset = Vector3.zero
	local activeOpenTween: Tween? = nil

	-- ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = "FuseMachineGui"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 17
	gui.Parent = playerGui

	-- Main centered candy window (~520x560px, responsive via UIScale)
	local window = Instance.new("Frame")
	window.Name = "FuseWindow"
	window.AnchorPoint = Vector2.new(0.5, 0.5)
	window.Position = UDim2.fromScale(0.5, 0.5)
	window.Size = UDim2.fromOffset(520, 560)
	window.BackgroundColor3 = Color3.fromHex("#22252E")
	window.BorderSizePixel = 0
	window.Visible = false
	window.ZIndex = 2
	window.Parent = gui
	addCorner(window, 18)
	addBorderStroke(window, 5, rgb(12, 14, 20))

	local windowScale = Instance.new("UIScale")
	windowScale.Scale = 0.01
	windowScale.Parent = window

	local function getTargetWindowScale(): number
		local cam = workspace.CurrentCamera
		if not cam then
			return 1
		end
		local vp = cam.ViewportSize
		local scaleX = (vp.X * 0.92) / 520
		local scaleY = (vp.Y * 0.88) / 560
		return math.clamp(math.min(scaleX, scaleY, 1.0), 0.55, 1.0)
	end

	-- Inner clip container so header gradient/stripes sit cleanly inside rounded corners
	local innerClip = Instance.new("Frame")
	innerClip.Name = "InnerClip"
	innerClip.Size = UDim2.fromScale(1, 1)
	innerClip.BackgroundTransparency = 1
	innerClip.BorderSizePixel = 0
	innerClip.ClipsDescendants = true
	innerClip.ZIndex = 2
	innerClip.Parent = window
	addCorner(innerClip, 15)

	-- =========================================================================
	-- TOP HEADER BAR (Purple-Pink Gradient + Diagonal Stripes + Title + X)
	-- =========================================================================
	local header = Instance.new("Frame")
	header.Name = "HeaderBar"
	header.Size = UDim2.new(1, 0, 0, 62)
	header.Position = UDim2.fromOffset(0, 0)
	header.BackgroundColor3 = Color3.new(1, 1, 1)
	header.BorderSizePixel = 0
	header.ClipsDescendants = true
	header.ZIndex = 3
	header.Parent = innerClip

	local headerGrad = Instance.new("UIGradient")
	headerGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromHex("#D92BFF")),
		ColorSequenceKeypoint.new(1, Color3.fromHex("#FF3DC8")),
	})
	headerGrad.Rotation = 15
	headerGrad.Parent = header

	addDiagonalStripes(header, 14, 22, 46, 0.84)

	-- Crisp dark divider line under header
	local headerDivider = Instance.new("Frame")
	headerDivider.Name = "HeaderDivider"
	headerDivider.AnchorPoint = Vector2.new(0, 1)
	headerDivider.Position = UDim2.fromScale(0, 1)
	headerDivider.Size = UDim2.new(1, 0, 0, 4)
	headerDivider.BackgroundColor3 = rgb(12, 14, 20)
	headerDivider.BorderSizePixel = 0
	headerDivider.ZIndex = 5
	headerDivider.Parent = header

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "TitleLabel"
	titleLabel.Position = UDim2.fromOffset(18, 6)
	titleLabel.Size = UDim2.new(1, -86, 1, -14)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Font = Enum.Font.FredokaOne
	titleLabel.Text = "Fuse Machine"
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.TextColor3 = Color3.new(1, 1, 1)
	titleLabel.TextScaled = true
	titleLabel.ZIndex = 5
	titleLabel.Parent = header
	addTextStroke(titleLabel, 4.2, rgb(12, 14, 20))

	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseButton"
	closeBtn.AnchorPoint = Vector2.new(1, 0.5)
	closeBtn.Position = UDim2.new(1, -12, 0.5, -1)
	closeBtn.Size = UDim2.fromOffset(42, 42)
	closeBtn.BackgroundColor3 = rgb(245, 58, 68)
	closeBtn.AutoButtonColor = false
	closeBtn.Font = Enum.Font.FredokaOne
	closeBtn.Text = "X"
	closeBtn.TextColor3 = Color3.new(1, 1, 1)
	closeBtn.TextSize = 26
	closeBtn.ZIndex = 6
	closeBtn.Parent = header
	addCorner(closeBtn, 10)
	addBorderStroke(closeBtn, 3.6, rgb(12, 14, 20))
	addTextStroke(closeBtn, 3.0, rgb(12, 14, 20))

	local closeScale = Instance.new("UIScale")
	closeScale.Scale = 1
	closeScale.Parent = closeBtn

	-- =========================================================================
	-- INSTRUCTIONS HEADER (RichText + Black Outline)
	-- =========================================================================
	local instrLine1 = Instance.new("TextLabel")
	instrLine1.Name = "InstructionLine1"
	instrLine1.AnchorPoint = Vector2.new(0.5, 0)
	instrLine1.Position = UDim2.new(0.5, 0, 0, 72)
	instrLine1.Size = UDim2.new(1, -28, 0, 26)
	instrLine1.BackgroundTransparency = 1
	instrLine1.Font = Enum.Font.FredokaOne
	instrLine1.RichText = true
	instrLine1.Text = 'Bring <font color="#FF3B3B">3</font> Gobblers to Fuse'
	instrLine1.TextColor3 = Color3.new(1, 1, 1)
	instrLine1.TextScaled = true
	instrLine1.ZIndex = 4
	instrLine1.Parent = innerClip
	addTextStroke(instrLine1, 3.2, rgb(10, 12, 18))

	local instrLine2 = Instance.new("TextLabel")
	instrLine2.Name = "InstructionLine2"
	instrLine2.AnchorPoint = Vector2.new(0.5, 0)
	instrLine2.Position = UDim2.new(0.5, 0, 0, 100)
	instrLine2.Size = UDim2.new(1, -28, 0, 22)
	instrLine2.BackgroundTransparency = 1
	instrLine2.Font = Enum.Font.FredokaOne
	instrLine2.RichText = true
	instrLine2.Text = '<font color="#4BFF5E">Better Gobblers</font> give more <font color="#4BFF5E">Luck</font> 🍀!'
	instrLine2.TextColor3 = Color3.new(1, 1, 1)
	instrLine2.TextScaled = true
	instrLine2.ZIndex = 4
	instrLine2.Parent = innerClip
	addTextStroke(instrLine2, 2.8, rgb(10, 12, 18))

	-- =========================================================================
	-- 3 GOBBLER SLOTS SIDE-BY-SIDE (Slot 1, Slot 2, Slot 3)
	-- =========================================================================
	local slotsRow = Instance.new("Frame")
	slotsRow.Name = "SlotsRow"
	slotsRow.AnchorPoint = Vector2.new(0.5, 0)
	slotsRow.Position = UDim2.new(0.5, 0, 0, 134)
	slotsRow.Size = UDim2.fromOffset(468, 138)
	slotsRow.BackgroundTransparency = 1
	slotsRow.ZIndex = 4
	slotsRow.Parent = innerClip

	local slotUIs: { SlotUI } = {}
	local slotCenterXs = { 76, 234, 392 } -- inside 468px row -> X in innerClip is +26: 102, 260, 418

	local openPickerForSlot: (slotIndex: number) -> ()
	local clearSlot: (slotIndex: number) -> ()

	for idx = 1, 3 do
		local slotFrame = Instance.new("Frame")
		slotFrame.Name = "Slot_" .. tostring(idx)
		slotFrame.AnchorPoint = Vector2.new(0.5, 0)
		slotFrame.Position = UDim2.fromOffset(slotCenterXs[idx], 0)
		slotFrame.Size = UDim2.fromOffset(142, 138)
		slotFrame.BackgroundColor3 = rgb(24, 27, 36)
		slotFrame.BorderSizePixel = 0
		slotFrame.ZIndex = 5
		slotFrame.Parent = slotsRow
		addCorner(slotFrame, 14)
		local borderStroke = addBorderStroke(slotFrame, 4, rgb(12, 14, 20))

		-- Empty state
		local emptyGroup = Instance.new("Frame")
		emptyGroup.Name = "EmptyGroup"
		emptyGroup.Size = UDim2.fromScale(1, 1)
		emptyGroup.BackgroundTransparency = 1
		emptyGroup.ZIndex = 6
		emptyGroup.Parent = slotFrame

		local emptyLbl = Instance.new("TextLabel")
		emptyLbl.Name = "EmptyLabel"
		emptyLbl.AnchorPoint = Vector2.new(0.5, 0)
		emptyLbl.Position = UDim2.new(0.5, 0, 0, 14)
		emptyLbl.Size = UDim2.new(1, -12, 0, 26)
		emptyLbl.BackgroundTransparency = 1
		emptyLbl.Font = Enum.Font.FredokaOne
		emptyLbl.Text = "Empty"
		emptyLbl.TextColor3 = Color3.new(1, 1, 1)
		emptyLbl.TextScaled = true
		emptyLbl.ZIndex = 7
		emptyLbl.Parent = emptyGroup
		addTextStroke(emptyLbl, 2.8, rgb(10, 12, 18))

		local plusBtn = Instance.new("TextButton")
		plusBtn.Name = "AddButton"
		plusBtn.AnchorPoint = Vector2.new(0.5, 1)
		plusBtn.Position = UDim2.new(0.5, 0, 1, -16)
		plusBtn.Size = UDim2.fromOffset(66, 66)
		plusBtn.BackgroundColor3 = rgb(58, 224, 84)
		plusBtn.AutoButtonColor = false
		plusBtn.Font = Enum.Font.FredokaOne
		plusBtn.Text = "+"
		plusBtn.TextColor3 = Color3.new(1, 1, 1)
		plusBtn.TextSize = 46
		plusBtn.ZIndex = 7
		plusBtn.Parent = emptyGroup
		addCorner(plusBtn, 16)
		addBorderStroke(plusBtn, 3.6, rgb(12, 14, 20))
		addTextStroke(plusBtn, 3.4, rgb(12, 14, 20))

		local plusGrad = Instance.new("UIGradient")
		plusGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, rgb(104, 255, 118)),
			ColorSequenceKeypoint.new(1, rgb(42, 204, 72)),
		})
		plusGrad.Rotation = 90
		plusGrad.Parent = plusBtn

		local plusScale = Instance.new("UIScale")
		plusScale.Scale = 1
		plusScale.Parent = plusBtn

		plusBtn.MouseEnter:Connect(function()
			TweenService:Create(plusScale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.08 }):Play()
		end)
		plusBtn.MouseLeave:Connect(function()
			TweenService:Create(plusScale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()
		end)
		plusBtn.Activated:Connect(function()
			if not isFusing then
				openPickerForSlot(idx)
			end
		end)

		-- Filled state
		local filledGroup = Instance.new("Frame")
		filledGroup.Name = "FilledGroup"
		filledGroup.Size = UDim2.fromScale(1, 1)
		filledGroup.BackgroundTransparency = 1
		filledGroup.Visible = false
		filledGroup.ZIndex = 6
		filledGroup.Parent = slotFrame

		local vp = Instance.new("ViewportFrame")
		vp.Name = "SlotViewport"
		vp.AnchorPoint = Vector2.new(0.5, 0)
		vp.Position = UDim2.new(0.5, 0, 0, 6)
		vp.Size = UDim2.fromOffset(104, 86)
		vp.BackgroundTransparency = 1
		vp.Ambient = rgb(232, 236, 248)
		vp.LightColor = rgb(255, 252, 244)
		vp.ZIndex = 7
		vp.Parent = filledGroup

		local cam = Instance.new("Camera")
		cam.FieldOfView = 36
		cam.Parent = vp
		vp.CurrentCamera = cam

		local rarityLbl = Instance.new("TextLabel")
		rarityLbl.Name = "RarityLabel"
		rarityLbl.AnchorPoint = Vector2.new(0.5, 1)
		rarityLbl.Position = UDim2.new(0.5, 0, 1, -24)
		rarityLbl.Size = UDim2.new(1, -10, 0, 20)
		rarityLbl.BackgroundTransparency = 1
		rarityLbl.Font = Enum.Font.FredokaOne
		rarityLbl.Text = "Common"
		rarityLbl.TextColor3 = Color3.new(1, 1, 1)
		rarityLbl.TextScaled = true
		rarityLbl.ZIndex = 8
		rarityLbl.Parent = filledGroup
		addTextStroke(rarityLbl, 2.5, rgb(10, 12, 18))

		local weightLbl = Instance.new("TextLabel")
		weightLbl.Name = "WeightLabel"
		weightLbl.AnchorPoint = Vector2.new(0.5, 1)
		weightLbl.Position = UDim2.new(0.5, 0, 1, -6)
		weightLbl.Size = UDim2.new(1, -10, 0, 18)
		weightLbl.BackgroundTransparency = 1
		weightLbl.Font = Enum.Font.FredokaOne
		weightLbl.Text = "12Kg"
		weightLbl.TextColor3 = rgb(255, 224, 92)
		weightLbl.TextScaled = true
		weightLbl.ZIndex = 8
		weightLbl.Parent = filledGroup
		addTextStroke(weightLbl, 2.2, rgb(10, 12, 18))

		local removeBtn = Instance.new("TextButton")
		removeBtn.Name = "RemoveBtn"
		removeBtn.AnchorPoint = Vector2.new(1, 0)
		removeBtn.Position = UDim2.new(1, -6, 0, 6)
		removeBtn.Size = UDim2.fromOffset(26, 26)
		removeBtn.BackgroundColor3 = rgb(245, 58, 68)
		removeBtn.AutoButtonColor = false
		removeBtn.Font = Enum.Font.FredokaOne
		removeBtn.Text = "X"
		removeBtn.TextColor3 = Color3.new(1, 1, 1)
		removeBtn.TextSize = 16
		removeBtn.ZIndex = 9
		removeBtn.Parent = filledGroup
		addCorner(removeBtn, 8)
		addBorderStroke(removeBtn, 2.5, rgb(12, 14, 20))
		addTextStroke(removeBtn, 2.0, rgb(12, 14, 20))

		removeBtn.Activated:Connect(function()
			if not isFusing then
				clearSlot(idx)
			end
		end)

		slotUIs[idx] = {
			Index = idx,
			Frame = slotFrame,
			BorderStroke = borderStroke,
			EmptyGroup = emptyGroup,
			FilledGroup = filledGroup,
			Viewport = vp,
			Camera = cam,
			RarityLabel = rarityLbl,
			WeightLabel = weightLbl,
			RemoveBtn = removeBtn,
			PreviewModel = nil,
			PreviewCenterOffset = Vector3.zero,
		}
	end

	-- =========================================================================
	-- CONNECTING PIPES (3 Slots -> Central Result Chamber)
	-- =========================================================================
	local pipesLayer = Instance.new("Frame")
	pipesLayer.Name = "PipesLayer"
	pipesLayer.Position = UDim2.fromOffset(0, 272)
	pipesLayer.Size = UDim2.fromOffset(520, 62)
	pipesLayer.BackgroundTransparency = 1
	pipesLayer.ZIndex = 3
	pipesLayer.Parent = innerClip

	-- Helper to build a dark-bordered pipe segment with an inner neon energy bar
	local function makePipeSegment(name: string, x: number, y: number, w: number, h: number): Frame
		local outer = Instance.new("Frame")
		outer.Name = name
		outer.Position = UDim2.fromOffset(x, y)
		outer.Size = UDim2.fromOffset(w, h)
		outer.BackgroundColor3 = rgb(16, 18, 24)
		outer.BorderSizePixel = 0
		outer.ZIndex = 3
		outer.Parent = pipesLayer
		addCorner(outer, 5)
		addBorderStroke(outer, 2.5, rgb(10, 12, 18))

		local core = Instance.new("Frame")
		core.Name = "EnergyCore"
		core.AnchorPoint = Vector2.new(0.5, 0.5)
		core.Position = UDim2.fromScale(0.5, 0.5)
		core.Size = UDim2.new(1, -6, 1, -6)
		core.BackgroundColor3 = PIPE_OFF_COLOR
		core.BorderSizePixel = 0
		core.ZIndex = 4
		core.Parent = outer
		addCorner(core, 3)

		return core
	end

	local function makePipeJoint(name: string, cx: number, cy: number, size: number): Frame
		local joint = Instance.new("Frame")
		joint.Name = name
		joint.AnchorPoint = Vector2.new(0.5, 0.5)
		joint.Position = UDim2.fromOffset(cx, cy)
		joint.Size = UDim2.fromOffset(size, size)
		joint.BackgroundColor3 = PIPE_OFF_COLOR
		joint.BorderSizePixel = 0
		joint.ZIndex = 5
		joint.Parent = pipesLayer
		addCorner(joint, math.floor(size * 0.5))
		addBorderStroke(joint, 2.5, rgb(10, 12, 18))
		return joint
	end

	-- Slot X centers in 520px window: 26 + {76, 234, 392} = {102, 260, 418}
	local pipeCoresBySlot: { { Frame } } = { {}, {}, {} }

	-- Slot 1 (left, X = 102): vertical drop + horizontal arm to center (X = 260)
	table.insert(pipeCoresBySlot[1], makePipeSegment("Pipe1Vert", 95, 0, 14, 34))
	table.insert(pipeCoresBySlot[1], makePipeSegment("Pipe1Horiz", 95, 22, 165, 14))
	table.insert(pipeCoresBySlot[1], makePipeJoint("Joint1Top", 102, 4, 18))
	table.insert(pipeCoresBySlot[1], makePipeJoint("Joint1Elbow", 102, 29, 16))

	-- Slot 2 (center, X = 260): straight vertical into central chamber
	table.insert(pipeCoresBySlot[2], makePipeSegment("Pipe2Vert", 253, 0, 14, 62))
	table.insert(pipeCoresBySlot[2], makePipeJoint("Joint2Top", 260, 4, 18))

	-- Slot 3 (right, X = 418): vertical drop + horizontal arm to center (X = 260)
	table.insert(pipeCoresBySlot[3], makePipeSegment("Pipe3Vert", 411, 0, 14, 34))
	table.insert(pipeCoresBySlot[3], makePipeSegment("Pipe3Horiz", 260, 22, 165, 14))
	table.insert(pipeCoresBySlot[3], makePipeJoint("Joint3Top", 418, 4, 18))
	table.insert(pipeCoresBySlot[3], makePipeJoint("Joint3Elbow", 418, 29, 16))

	-- Central junction hub + entry nozzle into Result Chamber
	local centerHub = makePipeJoint("CenterHub", 260, 29, 22)
	local centerNozzle = makePipeJoint("CenterNozzle", 260, 58, 20)

	-- =========================================================================
	-- CENTRAL RESULT CHAMBER (Mystery "?" -> 1.5s Shake/Flash -> 3D Orb Reveal)
	-- =========================================================================
	local resultBasePos = UDim2.new(0.5, 0, 0, 330)
	local resultBox = Instance.new("Frame")
	resultBox.Name = "ResultChamber"
	resultBox.AnchorPoint = Vector2.new(0.5, 0)
	resultBox.Position = resultBasePos
	resultBox.Size = UDim2.fromOffset(152, 140)
	resultBox.BackgroundColor3 = rgb(20, 22, 32)
	resultBox.BorderSizePixel = 0
	resultBox.ZIndex = 5
	resultBox.Parent = innerClip
	addCorner(resultBox, 16)
	local resultStroke = addBorderStroke(resultBox, 4.5, rgb(12, 14, 20))

	local resultScale = Instance.new("UIScale")
	resultScale.Scale = 1
	resultScale.Parent = resultBox

	-- Mystery state ("?" + odds caption)
	local mysteryGroup = Instance.new("Frame")
	mysteryGroup.Name = "MysteryGroup"
	mysteryGroup.Size = UDim2.fromScale(1, 1)
	mysteryGroup.BackgroundTransparency = 1
	mysteryGroup.ZIndex = 6
	mysteryGroup.Parent = resultBox

	local mysteryGlow = Instance.new("Frame")
	mysteryGlow.Name = "MysteryGlow"
	mysteryGlow.AnchorPoint = Vector2.new(0.5, 0.5)
	mysteryGlow.Position = UDim2.fromScale(0.5, 0.42)
	mysteryGlow.Size = UDim2.fromOffset(82, 82)
	mysteryGlow.BackgroundColor3 = rgb(44, 34, 68)
	mysteryGlow.BackgroundTransparency = 0.25
	mysteryGlow.BorderSizePixel = 0
	mysteryGlow.ZIndex = 6
	mysteryGlow.Parent = mysteryGroup
	addCorner(mysteryGlow, 41)

	local questionLabel = Instance.new("TextLabel")
	questionLabel.Name = "QuestionMark"
	questionLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	questionLabel.Position = UDim2.fromScale(0.5, 0.42)
	questionLabel.Size = UDim2.fromOffset(96, 86)
	questionLabel.BackgroundTransparency = 1
	questionLabel.Font = Enum.Font.FredokaOne
	questionLabel.Text = "?"
	questionLabel.TextColor3 = rgb(228, 128, 255)
	questionLabel.TextScaled = true
	questionLabel.ZIndex = 7
	questionLabel.Parent = mysteryGroup
	addTextStroke(questionLabel, 4.0, rgb(10, 12, 18))

	local oddsLabel = Instance.new("TextLabel")
	oddsLabel.Name = "OddsCaption"
	oddsLabel.AnchorPoint = Vector2.new(0.5, 1)
	oddsLabel.Position = UDim2.new(0.5, 0, 1, -8)
	oddsLabel.Size = UDim2.new(1, -12, 0, 28)
	oddsLabel.BackgroundTransparency = 1
	oddsLabel.Font = Enum.Font.FredokaOne
	oddsLabel.RichText = true
	oddsLabel.Text = "Add 3 Gobblers"
	oddsLabel.TextColor3 = rgb(198, 206, 224)
	oddsLabel.TextScaled = true
	oddsLabel.TextWrapped = true
	oddsLabel.ZIndex = 7
	oddsLabel.Parent = mysteryGroup
	addTextStroke(oddsLabel, 2.2, rgb(10, 12, 18))

	-- Revealed 3D Orb state
	local revealGroup = Instance.new("Frame")
	revealGroup.Name = "RevealGroup"
	revealGroup.Size = UDim2.fromScale(1, 1)
	revealGroup.BackgroundTransparency = 1
	revealGroup.Visible = false
	revealGroup.ZIndex = 6
	revealGroup.Parent = resultBox

	local revealVp = Instance.new("ViewportFrame")
	revealVp.Name = "ResultOrbViewport"
	revealVp.AnchorPoint = Vector2.new(0.5, 0)
	revealVp.Position = UDim2.new(0.5, 0, 0, 4)
	revealVp.Size = UDim2.fromOffset(108, 90)
	revealVp.BackgroundTransparency = 1
	revealVp.Ambient = rgb(236, 240, 252)
	revealVp.LightColor = rgb(255, 252, 244)
	revealVp.ZIndex = 7
	revealVp.Parent = revealGroup

	local revealCam = Instance.new("Camera")
	revealCam.FieldOfView = 36
	revealCam.Parent = revealVp
	revealVp.CurrentCamera = revealCam

	local revealRarityLbl = Instance.new("TextLabel")
	revealRarityLbl.Name = "RevealRarity"
	revealRarityLbl.AnchorPoint = Vector2.new(0.5, 1)
	revealRarityLbl.Position = UDim2.new(0.5, 0, 1, -24)
	revealRarityLbl.Size = UDim2.new(1, -10, 0, 22)
	revealRarityLbl.BackgroundTransparency = 1
	revealRarityLbl.Font = Enum.Font.FredokaOne
	revealRarityLbl.Text = "Rare Orb"
	revealRarityLbl.TextColor3 = Color3.new(1, 1, 1)
	revealRarityLbl.TextScaled = true
	revealRarityLbl.ZIndex = 8
	revealRarityLbl.Parent = revealGroup
	addTextStroke(revealRarityLbl, 2.8, rgb(10, 12, 18))

	local revealSizeLbl = Instance.new("TextLabel")
	revealSizeLbl.Name = "RevealSize"
	revealSizeLbl.AnchorPoint = Vector2.new(0.5, 1)
	revealSizeLbl.Position = UDim2.new(0.5, 0, 1, -5)
	revealSizeLbl.Size = UDim2.new(1, -10, 0, 19)
	revealSizeLbl.BackgroundTransparency = 1
	revealSizeLbl.Font = Enum.Font.FredokaOne
	revealSizeLbl.Text = "Size 120"
	revealSizeLbl.TextColor3 = rgb(255, 224, 72)
	revealSizeLbl.TextScaled = true
	revealSizeLbl.ZIndex = 8
	revealSizeLbl.Parent = revealGroup
	addTextStroke(revealSizeLbl, 2.4, rgb(10, 12, 18))

	-- White/magenta flash overlay inside result chamber during reveal
	local flashOverlay = Instance.new("Frame")
	flashOverlay.Name = "FlashOverlay"
	flashOverlay.Size = UDim2.fromScale(1, 1)
	flashOverlay.BackgroundColor3 = Color3.new(1, 1, 1)
	flashOverlay.BackgroundTransparency = 1
	flashOverlay.BorderSizePixel = 0
	flashOverlay.ZIndex = 10
	flashOverlay.Parent = resultBox
	addCorner(flashOverlay, 14)

	-- =========================================================================
	-- BOTTOM ACTION BUTTON ("3 Gobblers Left" -> "⚡ FUSE!")
	-- =========================================================================
	local fuseBtn = Instance.new("TextButton")
	fuseBtn.Name = "FuseActionButton"
	fuseBtn.AnchorPoint = Vector2.new(0.5, 1)
	fuseBtn.Position = UDim2.new(0.5, 0, 1, -16)
	fuseBtn.Size = UDim2.fromOffset(320, 56)
	fuseBtn.BackgroundColor3 = rgb(58, 122, 68)
	fuseBtn.AutoButtonColor = false
	fuseBtn.Font = Enum.Font.FredokaOne
	fuseBtn.Text = "3 Gobblers Left"
	fuseBtn.TextColor3 = Color3.new(1, 1, 1)
	fuseBtn.TextSize = 28
	fuseBtn.ZIndex = 6
	fuseBtn.Parent = innerClip
	addCorner(fuseBtn, 16)
	addBorderStroke(fuseBtn, 4.2, rgb(12, 14, 20))
	addTextStroke(fuseBtn, 3.2, rgb(12, 14, 20))

	local fuseBtnGrad = Instance.new("UIGradient")
	fuseBtnGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, rgb(92, 152, 96)),
		ColorSequenceKeypoint.new(1, rgb(52, 108, 60)),
	})
	fuseBtnGrad.Rotation = 90
	fuseBtnGrad.Parent = fuseBtn

	local fuseBtnScale = Instance.new("UIScale")
	fuseBtnScale.Scale = 1
	fuseBtnScale.Parent = fuseBtn

	-- =========================================================================
	-- GOBBLER PICKER OVERLAY PANEL (opens when clicking "+" on any slot)
	-- =========================================================================
	local pickerOverlay = Instance.new("Frame")
	pickerOverlay.Name = "GobblerPickerOverlay"
	pickerOverlay.Size = UDim2.fromScale(1, 1)
	pickerOverlay.BackgroundColor3 = rgb(14, 16, 22)
	pickerOverlay.BackgroundTransparency = 0.14
	pickerOverlay.BorderSizePixel = 0
	pickerOverlay.Visible = false
	pickerOverlay.ZIndex = 20
	pickerOverlay.Parent = innerClip

	local pickerPanel = Instance.new("Frame")
	pickerPanel.Name = "PickerPanel"
	pickerPanel.AnchorPoint = Vector2.new(0.5, 0.5)
	pickerPanel.Position = UDim2.fromScale(0.5, 0.52)
	pickerPanel.Size = UDim2.fromOffset(476, 444)
	pickerPanel.BackgroundColor3 = rgb(30, 34, 44)
	pickerPanel.BorderSizePixel = 0
	pickerPanel.ZIndex = 21
	pickerPanel.Parent = pickerOverlay
	addCorner(pickerPanel, 16)
	addBorderStroke(pickerPanel, 4.2, rgb(12, 14, 20))

	local pickerTitle = Instance.new("TextLabel")
	pickerTitle.Name = "PickerTitle"
	pickerTitle.Position = UDim2.fromOffset(16, 10)
	pickerTitle.Size = UDim2.new(1, -72, 0, 34)
	pickerTitle.BackgroundTransparency = 1
	pickerTitle.Font = Enum.Font.FredokaOne
	pickerTitle.Text = "Select a Gobbler"
	pickerTitle.TextXAlignment = Enum.TextXAlignment.Left
	pickerTitle.TextColor3 = Color3.new(1, 1, 1)
	pickerTitle.TextScaled = true
	pickerTitle.ZIndex = 22
	pickerTitle.Parent = pickerPanel
	addTextStroke(pickerTitle, 3.0, rgb(10, 12, 18))

	local pickerCloseBtn = Instance.new("TextButton")
	pickerCloseBtn.Name = "PickerCloseBtn"
	pickerCloseBtn.AnchorPoint = Vector2.new(1, 0)
	pickerCloseBtn.Position = UDim2.new(1, -10, 0, 10)
	pickerCloseBtn.Size = UDim2.fromOffset(34, 34)
	pickerCloseBtn.BackgroundColor3 = rgb(245, 58, 68)
	pickerCloseBtn.AutoButtonColor = false
	pickerCloseBtn.Font = Enum.Font.FredokaOne
	pickerCloseBtn.Text = "X"
	pickerCloseBtn.TextColor3 = Color3.new(1, 1, 1)
	pickerCloseBtn.TextSize = 20
	pickerCloseBtn.ZIndex = 23
	pickerCloseBtn.Parent = pickerPanel
	addCorner(pickerCloseBtn, 8)
	addBorderStroke(pickerCloseBtn, 3, rgb(12, 14, 20))
	addTextStroke(pickerCloseBtn, 2.4, rgb(12, 14, 20))

	local pickerScroll = Instance.new("ScrollingFrame")
	pickerScroll.Name = "GobblerList"
	pickerScroll.Position = UDim2.fromOffset(12, 52)
	pickerScroll.Size = UDim2.new(1, -24, 1, -64)
	pickerScroll.BackgroundColor3 = rgb(22, 25, 34)
	pickerScroll.BorderSizePixel = 0
	pickerScroll.ScrollBarThickness = 8
	pickerScroll.ScrollBarImageColor3 = rgb(218, 96, 255)
	pickerScroll.CanvasSize = UDim2.fromOffset(0, 0)
	pickerScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	pickerScroll.ZIndex = 22
	pickerScroll.Parent = pickerPanel
	addCorner(pickerScroll, 12)
	addBorderStroke(pickerScroll, 3, rgb(12, 14, 20))

	local pickerPad = Instance.new("UIPadding")
	pickerPad.PaddingTop = UDim.new(0, 10)
	pickerPad.PaddingBottom = UDim.new(0, 10)
	pickerPad.PaddingLeft = UDim.new(0, 10)
	pickerPad.PaddingRight = UDim.new(0, 10)
	pickerPad.Parent = pickerScroll

	local pickerGrid = Instance.new("UIGridLayout")
	pickerGrid.CellSize = UDim2.fromOffset(132, 152)
	pickerGrid.CellPadding = UDim2.fromOffset(10, 10)
	pickerGrid.SortOrder = Enum.SortOrder.LayoutOrder
	pickerGrid.HorizontalAlignment = Enum.HorizontalAlignment.Left
	pickerGrid.Parent = pickerScroll

	local pickerEmptyLbl = Instance.new("TextLabel")
	pickerEmptyLbl.Name = "EmptyMsg"
	pickerEmptyLbl.AnchorPoint = Vector2.new(0.5, 0.5)
	pickerEmptyLbl.Position = UDim2.fromScale(0.5, 0.5)
	pickerEmptyLbl.Size = UDim2.new(1, -24, 0, 56)
	pickerEmptyLbl.BackgroundTransparency = 1
	pickerEmptyLbl.Font = Enum.Font.FredokaOne
	pickerEmptyLbl.Text = "No Gobblers in your bag!\nHatch Orbs on your Plot first."
	pickerEmptyLbl.TextColor3 = rgb(188, 196, 214)
	pickerEmptyLbl.TextSize = 20
	pickerEmptyLbl.TextWrapped = true
	pickerEmptyLbl.Visible = false
	pickerEmptyLbl.ZIndex = 24
	pickerEmptyLbl.Parent = pickerPanel
	addTextStroke(pickerEmptyLbl, 2.5, rgb(10, 12, 18))

	-- =========================================================================
	-- STATE HELPERS & UI REFRESH
	-- =========================================================================
	local function findGooberById(id: string?): InventoryItem?
		if not id then
			return nil
		end
		for _, item in allGoobers do
			if item.Id == id then
				return item
			end
		end
		return nil
	end

	local function isIdSelectedInOtherSlot(id: string, excludeSlot: number?): boolean
		for i = 1, 3 do
			if i ~= excludeSlot and slotItemIds[i] == id then
				return true
			end
		end
		return false
	end

	local function getFilledCount(): number
		local n = 0
		for i = 1, 3 do
			if slotItemIds[i] ~= nil then
				n += 1
			end
		end
		return n
	end

	local function computeOddsPreview(): (string, Color3)
		local ranks: { number } = {}
		for i = 1, 3 do
			local item = findGooberById(slotItemIds[i])
			if item then
				table.insert(ranks, RARITY_TO_RANK[item.Rarity] or 1)
			end
		end

		if #ranks == 0 then
			return "Add 3 Gobblers", rgb(192, 200, 220)
		end

		local sum = 0
		local allMax = (#ranks == 3)
		for _, r in ranks do
			sum += r
			if r < MAX_RANK then
				allMax = false
			end
		end
		local baseRank = math.clamp(math.floor((sum / #ranks) + 0.5), 1, MAX_RANK)
		local likelyRank = math.min(MAX_RANK, baseRank + 1)
		local likelyRarity = RANK_TO_RARITY[likelyRank] or "Rare"
		local col = if likelyRarity == "Eternal"
			then MeteorConfig.GetRarityNeonColor("Eternal")
			elseif likelyRarity == "Secret" then MeteorConfig.GetRarityNeonColor("Secret")
			elseif likelyRarity == "Cosmic" then MeteorConfig.GetRarityNeonColor("Cosmic")
			elseif likelyRarity == "Mythic" then MeteorConfig.GetRarityNeonColor("Mythic")
			else MeteorConfig.GetRarityColor(likelyRarity)
		local hex = string.format("#%02X%02X%02X", math.round(col.R * 255), math.round(col.G * 255), math.round(col.B * 255))

		if allMax then
			return string.format('Guaranteed: <font color="%s">Eternal Orb</font>', hex), col
		end
		return string.format('High chance: <font color="%s">%s Orb</font>', hex, likelyRarity), col
	end

	local function resetResultDisplay()
		hasResult = false
		if resultModel and resultModel.Parent then
			resultModel:Destroy()
		end
		resultModel = nil
		revealGroup.Visible = false
		mysteryGroup.Visible = true
		resultStroke.Color = rgb(12, 14, 20)
	end

	local function refreshAllUI()
		-- Validate that all selected slot IDs still exist in player's bag
		for i = 1, 3 do
			if slotItemIds[i] and not findGooberById(slotItemIds[i]) then
				slotItemIds[i] = nil
			end
		end

		local filledCount = 0
		for i = 1, 3 do
			local slot = slotUIs[i]
			local item = findGooberById(slotItemIds[i])
			local isFilled = item ~= nil
			if isFilled then
				filledCount += 1
			end

			slot.EmptyGroup.Visible = not isFilled
			slot.FilledGroup.Visible = isFilled

			if item then
				local rarityCol = MeteorConfig.GetRarityColor(item.Rarity)
				slot.BorderStroke.Color = rarityCol
				slot.RarityLabel.Text = item.Rarity
				slot.RarityLabel.TextColor3 = rarityCol:Lerp(Color3.new(1, 1, 1), 0.15)
				slot.WeightLabel.Text = ZoneConfig.FormatWeightKg(getItemWeightKg(item))

				if slot.Frame:GetAttribute("RenderedItemId") ~= item.Id then
					slot.Frame:SetAttribute("RenderedItemId", item.Id)
					local m, off = populateViewport(slot.Viewport, slot.Camera, item.ZoneIndex, item.MeteorId, item.MeteorType, true)
					slot.PreviewModel = m
					slot.PreviewCenterOffset = off
				end
			else
				slot.BorderStroke.Color = rgb(12, 14, 20)
				if slot.Frame:GetAttribute("RenderedItemId") ~= nil then
					slot.Frame:SetAttribute("RenderedItemId", nil)
					for _, child in slot.Viewport:GetChildren() do
						if child:IsA("Model") then
							child:Destroy()
						end
					end
					slot.PreviewModel = nil
				end
			end

			-- Light up pipes for each filled slot
			local pipeColor = if isFilled then PIPE_ON_COLOR else PIPE_OFF_COLOR
			for _, seg in pipeCoresBySlot[i] do
				seg.BackgroundColor3 = pipeColor
			end
		end

		local hubColor = if filledCount == 3 then PIPE_ON_COLOR elseif filledCount > 0 then rgb(64, 168, 86) else PIPE_OFF_COLOR
		centerHub.BackgroundColor3 = hubColor
		centerNozzle.BackgroundColor3 = hubColor

		-- Update odds caption in mystery chamber
		local oddsText, oddsCol = computeOddsPreview()
		oddsLabel.Text = oddsText
		questionLabel.TextColor3 = if filledCount == 3 then oddsCol:Lerp(Color3.new(1, 1, 1), 0.2) else rgb(228, 128, 255)

		-- Update bottom action button
		if isFusing then
			fuseBtn.Text = "⚡ FUSING..."
			fuseBtnGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(228, 92, 255)),
				ColorSequenceKeypoint.new(1, rgb(168, 42, 224)),
			})
		elseif filledCount == 3 then
			fuseBtn.Text = "⚡ FUSE!"
			fuseBtnGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(112, 255, 118)),
				ColorSequenceKeypoint.new(1, rgb(36, 206, 68)),
			})
		else
			local left = 3 - filledCount
			fuseBtn.Text = if left == 1 then "1 Gobbler Left" else string.format("%d Gobblers Left", left)
			fuseBtnGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(88, 134, 92)),
				ColorSequenceKeypoint.new(1, rgb(52, 86, 56)),
			})
		end
	end

	local function closePicker()
		activePickerSlot = nil
		pickerOverlay.Visible = false
		table.clear(pickerEntries)
		for _, child in pickerScroll:GetChildren() do
			if child:IsA("TextButton") then
				child:Destroy()
			end
		end
	end

	local function rebuildPickerList()
		table.clear(pickerEntries)
		for _, child in pickerScroll:GetChildren() do
			if child:IsA("TextButton") then
				child:Destroy()
			end
		end

		-- Sort Gobblers by rarity descending, then weight descending
		local sorted: { InventoryItem } = table.clone(allGoobers)
		table.sort(sorted, function(a, b)
			local ra = RARITY_TO_RANK[a.Rarity] or 1
			local rb = RARITY_TO_RANK[b.Rarity] or 1
			if ra ~= rb then
				return ra > rb
			end
			return getItemWeightKg(a) > getItemWeightKg(b)
		end)

		pickerEmptyLbl.Visible = (#sorted == 0)

		for order, item in sorted do
			local alreadyPicked = isIdSelectedInOtherSlot(item.Id, activePickerSlot)
			local rarityCol = MeteorConfig.GetRarityColor(item.Rarity)

			local card = Instance.new("TextButton")
			card.Name = "GobblerCard_" .. item.Id
			card.LayoutOrder = order
			card.BackgroundColor3 = if alreadyPicked then rgb(28, 30, 38) else rgb(38, 42, 56)
			card.AutoButtonColor = false
			card.Text = ""
			card.ZIndex = 23
			card.Parent = pickerScroll
			addCorner(card, 12)
			addBorderStroke(card, 3, if alreadyPicked then rgb(62, 66, 78) else rarityCol)

			local vp = Instance.new("ViewportFrame")
			vp.Name = "CardViewport"
			vp.AnchorPoint = Vector2.new(0.5, 0)
			vp.Position = UDim2.new(0.5, 0, 0, 6)
			vp.Size = UDim2.fromOffset(102, 74)
			vp.BackgroundTransparency = 1
			vp.Ambient = rgb(232, 236, 248)
			vp.LightColor = rgb(255, 252, 244)
			vp.ZIndex = 24
			vp.Parent = card

			local cam = Instance.new("Camera")
			cam.FieldOfView = 36
			cam.Parent = vp
			vp.CurrentCamera = cam

			local m, off = populateViewport(vp, cam, item.ZoneIndex, item.MeteorId, item.MeteorType, true)
			table.insert(pickerEntries, { Model = m, CenterOffset = off })

			local rLbl = Instance.new("TextLabel")
			rLbl.Position = UDim2.fromOffset(6, 82)
			rLbl.Size = UDim2.new(1, -12, 0, 20)
			rLbl.BackgroundTransparency = 1
			rLbl.Font = Enum.Font.FredokaOne
			rLbl.Text = item.Rarity
			rLbl.TextColor3 = rarityCol:Lerp(Color3.new(1, 1, 1), 0.15)
			rLbl.TextScaled = true
			rLbl.ZIndex = 25
			rLbl.Parent = card
			addTextStroke(rLbl, 2.2, rgb(10, 12, 18))

			local cps = item.CashPerSec
				or GooberConfig.CalculateCashPerSec(item.ZoneIndex, item.Rarity, getItemWeightKg(item), item.MeteorType)
			local cpsLbl = Instance.new("TextLabel")
			cpsLbl.Position = UDim2.fromOffset(6, 104)
			cpsLbl.Size = UDim2.new(1, -12, 0, 19)
			cpsLbl.BackgroundTransparency = 1
			cpsLbl.Font = Enum.Font.FredokaOne
			cpsLbl.Text = GooberConfig.FormatCashPerSec(cps)
			cpsLbl.TextColor3 = rgb(92, 255, 118)
			cpsLbl.TextScaled = true
			cpsLbl.ZIndex = 25
			cpsLbl.Parent = card
			addTextStroke(cpsLbl, 2.0, rgb(10, 12, 18))

			local wLbl = Instance.new("TextLabel")
			wLbl.Position = UDim2.fromOffset(6, 125)
			wLbl.Size = UDim2.new(1, -12, 0, 18)
			wLbl.BackgroundTransparency = 1
			wLbl.Font = Enum.Font.FredokaOne
			wLbl.Text = ZoneConfig.FormatWeightKg(getItemWeightKg(item))
			wLbl.TextColor3 = rgb(255, 224, 88)
			wLbl.TextScaled = true
			wLbl.ZIndex = 25
			wLbl.Parent = card
			addTextStroke(wLbl, 2.0, rgb(10, 12, 18))

			if alreadyPicked then
				local dim = Instance.new("Frame")
				dim.Name = "SelectedDim"
				dim.Size = UDim2.fromScale(1, 1)
				dim.BackgroundColor3 = rgb(12, 14, 20)
				dim.BackgroundTransparency = 0.45
				dim.BorderSizePixel = 0
				dim.ZIndex = 26
				dim.Parent = card
				addCorner(dim, 10)

				local tag = Instance.new("TextLabel")
				tag.AnchorPoint = Vector2.new(0.5, 0.5)
				tag.Position = UDim2.fromScale(0.5, 0.5)
				tag.Size = UDim2.new(1, -12, 0, 26)
				tag.BackgroundTransparency = 1
				tag.Font = Enum.Font.FredokaOne
				tag.Text = "Selected"
				tag.TextColor3 = rgb(210, 218, 232)
				tag.TextScaled = true
				tag.ZIndex = 27
				tag.Parent = dim
				addTextStroke(tag, 2.5, rgb(10, 12, 18))
			else
				card.Activated:Connect(function()
					if activePickerSlot and not isFusing then
						if hasResult then
							resetResultDisplay()
						end
						slotItemIds[activePickerSlot] = item.Id
						closePicker()
						refreshAllUI()
					end
				end)
			end
		end
	end

	openPickerForSlot = function(slotIndex: number)
		if hasResult then
			resetResultDisplay()
		end
		activePickerSlot = slotIndex
		pickerTitle.Text = string.format("Select Gobbler (Slot %d)", slotIndex)
		pickerOverlay.Visible = true
		rebuildPickerList()
	end

	clearSlot = function(slotIndex: number)
		slotItemIds[slotIndex] = nil
		refreshAllUI()
	end

	pickerCloseBtn.Activated:Connect(closePicker)

	-- =========================================================================
	-- FUSE ACTION & 1.5s REVEAL ANIMATION
	-- =========================================================================
	local function revealFusedOrb(payload: FuseResultPayload)
		isFusing = false
		resultBox.Position = resultBasePos

		if not payload.Success then
			refreshAllUI()
			return
		end

		local zoneIndex = payload.ZoneIndex or 1
		local meteorId = payload.MeteorId or 1
		local rarity: MeteorConfig.Rarity = payload.Rarity or "Common"
		local sizeLevel = payload.SizeLevel or 1
		local rarityCol = MeteorConfig.GetRarityColor(rarity)

		-- Clear the 3 consumed slots so player is ready for the next fuse
		slotItemIds[1] = nil
		slotItemIds[2] = nil
		slotItemIds[3] = nil

		-- Populate 3D rolled Orb in the central result chamber
		local m, off = populateViewport(revealVp, revealCam, zoneIndex, meteorId, payload.MeteorType, false)
		resultModel = m
		resultCenterOffset = off
		hasResult = true

		mysteryGroup.Visible = false
		revealGroup.Visible = true
		resultStroke.Color = rarityCol
		revealRarityLbl.Text = rarity .. " Orb"
		revealRarityLbl.TextColor3 = rarityCol:Lerp(Color3.new(1, 1, 1), 0.16)
		local weightKg = payload.WeightKg or ZoneConfig.CalculateWeightKg(sizeLevel, zoneIndex)
		revealSizeLbl.Text = ZoneConfig.FormatWeightKg(weightKg)

		-- Bright reveal flash & spring pop
		flashOverlay.BackgroundColor3 = rarityCol:Lerp(Color3.new(1, 1, 1), 0.65)
		flashOverlay.BackgroundTransparency = 0.05
		TweenService:Create(
			flashOverlay,
			TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ BackgroundTransparency = 1 }
		):Play()

		resultScale.Scale = 1.24
		TweenService:Create(
			resultScale,
			TweenInfo.new(0.38, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Scale = 1.0 }
		):Play()

		refreshAllUI()
	end

	fuseBtn.Activated:Connect(function()
		if isFusing or getFilledCount() < 3 then
			return
		end

		local ids: { string } = {}
		for i = 1, 3 do
			local id = slotItemIds[i]
			if not id then
				return
			end
			table.insert(ids, id)
		end

		UISounds.PlayClick()
		resetResultDisplay()
		closePicker()
		isFusing = true
		fuseAnimStart = os.clock()
		refreshAllUI()

		fuseRequestRemote:FireServer(ids)
	end)

	fuseResultRemote.OnClientEvent:Connect(function(payload: any)
		if type(payload) ~= "table" then
			return
		end
		local res = payload :: FuseResultPayload
		if not res.Success then
			isFusing = false
			resultBox.Position = resultBasePos
			refreshAllUI()
			return
		end

		-- Ensure the full 1.5s fusion shake & light-pulse animation finishes before revealing the 3D Orb
		local elapsed = os.clock() - fuseAnimStart
		local waitLeft = math.max(0, FUSE_ANIM_DURATION - elapsed)
		task.delay(waitLeft, function()
			revealFusedOrb(res)
		end)
	end)

	-- =========================================================================
	-- OPEN / CLOSE WINDOW (Back ease scale-in, smooth close)
	-- =========================================================================
	local function openWindow()
		if isOpen then
			return
		end
		isOpen = true
		UISounds.PlayOpen()
		window.Visible = true
		closePicker()
		refreshAllUI()

		if activeOpenTween then
			activeOpenTween:Cancel()
		end
		windowScale.Scale = 0.01
		local t = TweenService:Create(
			windowScale,
			TweenInfo.new(0.26, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Scale = getTargetWindowScale() }
		)
		activeOpenTween = t
		t:Play()
	end

	local function closeWindow(fromCloseButton: boolean)
		if fromCloseButton then
			dismissedUntilExit = true
		end
		if not isOpen then
			return
		end
		isOpen = false
		UISounds.PlayClose()
		closePicker()

		if activeOpenTween then
			activeOpenTween:Cancel()
		end
		local t = TweenService:Create(
			windowScale,
			TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ Scale = 0.01 }
		)
		activeOpenTween = t
		t.Completed:Once(function(state)
			if state == Enum.PlaybackState.Completed and not isOpen then
				window.Visible = false
			end
		end)
		t:Play()
	end

	closeBtn.MouseEnter:Connect(function()
		UISounds.PlayHover()
		TweenService:Create(closeScale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.08 }):Play()
	end)
	closeBtn.MouseLeave:Connect(function()
		TweenService:Create(closeScale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()
	end)
	closeBtn.Activated:Connect(function()
		closeWindow(true)
	end)

	-- Sync live inventory (only unplaced Goobers from player's bag)
	inventoryUpdatedRemote.OnClientEvent:Connect(function(items: any)
		if type(items) ~= "table" then
			return
		end
		local goobers: { InventoryItem } = {}
		for _, raw in items do
			if type(raw) == "table" and raw.ItemKind == "Goober" then
				table.insert(goobers, raw :: InventoryItem)
			end
		end
		allGoobers = goobers

		if isOpen and not isFusing then
			refreshAllUI()
			if pickerOverlay.Visible then
				rebuildPickerList()
			end
		end
	end)
	requestInventoryRemote:FireServer()

	-- =========================================================================
	-- 3D MACHINE ANIMATIONS & PROXIMITY PAD DETECTION (60 FPS)
	-- =========================================================================
	local fusePad: BasePart? = nil
	local roofMysteryOrb: Model? = nil
	local roofOrbBasePivot: CFrame? = nil

	local function resolveMachineRefs()
		if fusePad and fusePad.Parent then
			return
		end
		local spawnZone = workspace:FindFirstChild("SpawnZone")
		local machine = spawnZone and spawnZone:FindFirstChild("FuseMachine")
		if not (machine and machine:IsA("Model")) then
			return
		end
		local pad = machine:FindFirstChild("FuseMachinePad")
		if pad and pad:IsA("BasePart") then
			fusePad = pad
		end
		local orb = machine:FindFirstChild("RoofMysteryOrb")
		if orb and orb:IsA("Model") then
			roofMysteryOrb = orb
			roofOrbBasePivot = orb:GetPivot()
		end
	end

	local startTime = os.clock()
	RunService.RenderStepped:Connect(function()
		local now = os.clock()
		local elapsed = now - startTime
		resolveMachineRefs()

		-- 1. Rotate & bob the 3D Mystery Orb on top of the Fuse Machine in Safe Zone
		if roofMysteryOrb and roofMysteryOrb.Parent and roofOrbBasePivot then
			local bobY = math.sin(elapsed * 2.2) * 0.45
			local spin = CFrame.Angles(math.sin(elapsed * 1.1) * 0.14, elapsed * 1.3, 0)
			roofMysteryOrb:PivotTo(CFrame.new(roofOrbBasePivot.Position + Vector3.new(0, bobY, 0)) * spin)
		end

		-- 2. Animate UI Viewports, pulsing FUSE! button, and 1.5s fusion shake/pulse
		if isOpen then
			for i = 1, 3 do
				local slot = slotUIs[i]
				if slot.PreviewModel and slot.PreviewModel.Parent then
					local sway = math.sin(elapsed * 2.0 + i * 0.9) * math.rad(15)
					slot.PreviewModel:PivotTo(
						CFrame.Angles(math.rad(-6), math.rad(18) + sway, 0) * CFrame.new(-slot.PreviewCenterOffset)
					)
				end
			end

			if pickerOverlay.Visible then
				for i, entry in pickerEntries do
					if entry.Model and entry.Model.Parent then
						local sway = math.sin(elapsed * 1.8 + i * 0.6) * math.rad(13)
						entry.Model:PivotTo(
							CFrame.Angles(math.rad(-6), math.rad(18) + sway, 0) * CFrame.new(-entry.CenterOffset)
						)
					end
				end
			end

			if resultModel and resultModel.Parent then
				resultModel:PivotTo(
					CFrame.Angles(math.rad(-14), elapsed * 1.35, 0) * CFrame.new(-resultCenterOffset)
				)
			end

			if isFusing then
				local progress = math.clamp((now - fuseAnimStart) / FUSE_ANIM_DURATION, 0, 1)
				local intensity = 3 + progress * 8
				local shakeX = math.sin(elapsed * 58) * intensity
				local shakeY = math.cos(elapsed * 67) * (intensity * 0.7)
				resultBox.Position = UDim2.new(0.5, math.round(shakeX), 0, 330 + math.round(shakeY))

				-- Pulse pipes with bright neon energy waves
				local wave = 0.5 + 0.5 * math.sin(elapsed * 18)
				local pulseCol = PIPE_ON_COLOR:Lerp(PIPE_PULSE_COLOR, wave)
				for i = 1, 3 do
					for _, seg in pipeCoresBySlot[i] do
						seg.BackgroundColor3 = pulseCol
					end
				end
				centerHub.BackgroundColor3 = pulseCol
				centerNozzle.BackgroundColor3 = pulseCol
				resultStroke.Color = pulseCol
				flashOverlay.BackgroundColor3 = Color3.new(1, 1, 1)
				flashOverlay.BackgroundTransparency = math.clamp(1 - (progress * 0.55 * wave), 0.35, 1)
				fuseBtnScale.Scale = 1.0
			elseif getFilledCount() == 3 then
				-- Energetic pulse on ready "⚡ FUSE!" button
				fuseBtnScale.Scale = 1.0 + 0.04 * math.sin(elapsed * 6.5)
			else
				fuseBtnScale.Scale = 1.0
			end
		end

		-- 3. Proximity X/Z check for FuseMachinePad
		local pad = fusePad
		if not (pad and pad.Parent) then
			return
		end
		local character = player.Character
		local hrp = character and character:FindFirstChild("HumanoidRootPart")
		if not (hrp and hrp:IsA("BasePart")) then
			return
		end

		-- Do not auto-open while carrying a meteor core
		local carrying = player:GetAttribute("CarriedRockId") ~= nil or player:GetAttribute("CarriedRockZone") ~= nil
		if carrying then
			if isOpen then
				closeWindow(false)
			end
			return
		end

		local dx = hrp.Position.X - pad.Position.X
		local dz = hrp.Position.Z - pad.Position.Z
		local distXZ = math.sqrt(dx * dx + dz * dz)

		if distXZ <= OPEN_DIST then
			if not isOpen and not dismissedUntilExit then
				openWindow()
			end
		elseif distXZ > CLOSE_DIST then
			dismissedUntilExit = false
			if isOpen and not isFusing then
				closeWindow(false)
			end
		end
	end)

	refreshAllUI()
end

return FuseMachine
