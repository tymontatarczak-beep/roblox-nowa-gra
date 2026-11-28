--!strict
-- Compact, candy-styled right-edge HUD with two twin slide-out panels:
-- 1) Vertical 2-button candy dock on the right edge (8px gap):
--    - Top button (Candy Red + glossy Orb icon): opens "Growing Orbs" panel.
--    - Bottom button (Orange-Gold + "🐾"): opens "Active Gobblers" panel.
--    - Opening one panel automatically closes the other (never overlap).
-- 2) Compact "Active Gobblers" panel (304x232 card + compact bottom-right "Equip Best"):
--    - Detached protruding red ">" collapse button 12px to the left.
--    - Glossy peach-orange top bar: "X/Y Active" + "+1 EQUIP [$Price]" (wired to UpgradeBase).
--    - Bright slate-navy interior (#2E3342 -> #232733) with #3A4052 Gobbler cards, 3D ViewportFrame,
--      rarity-colored name, earnings "($X/s)", and candy red 3D "Unequip" button.
-- 3) Twin "Growing Orbs" panel (identical compact size, style, and detached red ">" button):
--    - Top bar: "Growing Orbs" + glossy gold "Grow All" button (Robux placeholder notification).
--    - Live list of incubating Orbs on the player's plot: 3D Orb ViewportFrame, rarity-colored name,
--      smooth live progress bar, and live countdown ("01:12" yellow / "READY!" bright green).
-- ZERO external rbxassetid:// assets — pure UI primitives & ViewportFrame 3D models.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BaseUpgradeConfig = require(Shared:WaitForChild("BaseUpgradeConfig"))
local CoreVisuals = require(Shared:WaitForChild("CoreVisuals"))
local GooberConfig = require(Shared:WaitForChild("GooberConfig"))
local MeteorConfig = require(Shared:WaitForChild("MeteorConfig"))
local CandyNotify = require(script.Parent.CandyNotify)
local UISounds = require(script.Parent.UISounds)

local ActiveGobblersHud = {}

local PANEL_WIDTH = 304
local CARD_HEIGHT = 232
local EQUIP_BEST_HEIGHT = 38
local EQUIP_BEST_GAP = 6
local WRAPPER_HEIGHT = CARD_HEIGHT + EQUIP_BEST_GAP + EQUIP_BEST_HEIGHT

local COLLAPSE_BTN_W = 38
local COLLAPSE_BTN_H = 42
local COLLAPSE_GAP = 12
local CLOSED_X_OFFSET = PANEL_WIDTH + COLLAPSE_GAP + COLLAPSE_BTN_W + 32

local DOCK_Y_SCALE = 0.46
local SHOWER_SPEED_MULT = 30

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local function addCorner(parent: Instance, px: number): UICorner
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, px)
	c.Parent = parent
	return c
end

local function addStroke(parent: Instance, thickness: number, color: Color3?, borderMode: boolean?): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = color or rgb(14, 16, 22)
	s.Thickness = thickness
	s.LineJoinMode = Enum.LineJoinMode.Round
	if borderMode then
		s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	elseif parent:IsA("TextLabel") or parent:IsA("TextButton") then
		s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	else
		s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	end
	s.Parent = parent
	return s
end

local function addGradient(parent: Instance, topColor: Color3, bottomColor: Color3, rotation: number?): UIGradient
	local g = Instance.new("UIGradient")
	g.Rotation = rotation or 90
	g.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, topColor),
		ColorSequenceKeypoint.new(1, bottomColor),
	})
	g.Parent = parent
	return g
end

local function addGloss(parent: Instance, cornerPx: number, transparency: number?): Frame
	local gloss = Instance.new("Frame")
	gloss.Name = "Gloss"
	gloss.AnchorPoint = Vector2.new(0.5, 0)
	gloss.Position = UDim2.new(0.5, 0, 0, 2)
	gloss.Size = UDim2.new(0.92, 0, 0.34, 0)
	gloss.BackgroundColor3 = Color3.new(1, 1, 1)
	gloss.BackgroundTransparency = transparency or 0.74
	gloss.BorderSizePixel = 0
	gloss.Active = false
	gloss.ZIndex = (parent:IsA("GuiObject") and parent.ZIndex or 1) + 1
	gloss.Parent = parent
	addCorner(gloss, cornerPx)
	return gloss
end

local function formatOrbTime(seconds: number): string
	local clamped = math.max(0, math.ceil(seconds))
	local mins = clamped // 60
	local secs = clamped % 60
	return string.format("%02d:%02d", mins, secs)
end

local function buildGooberViewport(
	parent: Instance,
	zoneIndex: number,
	meteorId: number,
	meteorType: string
): ViewportFrame
	local vp = Instance.new("ViewportFrame")
	vp.Name = "GooberViewport"
	vp.Size = UDim2.fromScale(1, 1)
	vp.BackgroundTransparency = 1
	vp.BorderSizePixel = 0
	vp.Active = false
	vp.Ambient = rgb(234, 238, 250)
	vp.LightColor = rgb(255, 252, 244)
	vp.LightDirection = Vector3.new(-0.8, -1.0, 0.9)
	vp.ZIndex = 8
	vp.Parent = parent

	local cam = Instance.new("Camera")
	cam.FieldOfView = 36
	cam.Parent = vp
	vp.CurrentCamera = cam

	local model = GooberConfig.BuildGoober(zoneIndex, meteorId, 1, false, meteorType)
	model.Parent = vp

	local bbCFrame, bbSize = model:GetBoundingBox()
	local centerOffset = model:GetPivot():ToObjectSpace(bbCFrame).Position
	local radius = math.max(0.85, bbSize.Magnitude * 0.5)
	local camDist = (radius / math.sin(math.rad(18))) * 0.88

	-- Front face of Goober models is -Z; frame in a cute 3/4 portrait
	model:PivotTo(CFrame.Angles(math.rad(-6), math.rad(18), 0) * CFrame.new(-centerOffset))
	cam.CFrame = CFrame.lookAt(Vector3.new(0, camDist * 0.16, -camDist), Vector3.new(0, 0, 0))

	return vp
end

local function buildOrbViewport(parent: Instance, zoneIndex: number, meteorId: number, coreType: string?): ViewportFrame
	local vp = Instance.new("ViewportFrame")
	vp.Name = "OrbViewport"
	vp.Size = UDim2.fromScale(1, 1)
	vp.BackgroundTransparency = 1
	vp.BorderSizePixel = 0
	vp.Active = false
	vp.Ambient = rgb(232, 236, 248)
	vp.LightColor = rgb(255, 252, 244)
	vp.LightDirection = Vector3.new(-1.0, -1.1, -0.7)
	vp.ZIndex = 8
	vp.Parent = parent

	local cam = Instance.new("Camera")
	cam.FieldOfView = 36
	cam.Parent = vp
	vp.CurrentCamera = cam

	local model = CoreVisuals.BuildCore(zoneIndex, meteorId, 1, false, coreType)
	if model then
		model.Parent = vp
		local bbCFrame, bbSize = model:GetBoundingBox()
		local centerOffset = model:GetPivot():ToObjectSpace(bbCFrame).Position
		model:PivotTo(CFrame.Angles(math.rad(-14), math.rad(28), 0) * CFrame.new(-centerOffset))

		local radius = math.max(0.8, bbSize.Magnitude * 0.5)
		local camDist = (radius / math.sin(math.rad(18))) * 0.86
		cam.CFrame = CFrame.lookAt(Vector3.new(0, camDist * 0.22, camDist), Vector3.new(0, 0, 0))
	end

	return vp
end

-- Pure-UI glossy candy Orb emblem for the top toggle button (zero external assets)
local function buildCandyOrbIcon(parent: Instance)
	local orb = Instance.new("Frame")
	orb.Name = "OrbIcon"
	orb.AnchorPoint = Vector2.new(0.5, 0.5)
	orb.Position = UDim2.fromScale(0.5, 0.52)
	orb.Size = UDim2.fromOffset(34, 34)
	orb.BackgroundColor3 = Color3.new(1, 1, 1)
	orb.BorderSizePixel = 0
	orb.Active = false
	orb.ZIndex = 8
	orb.Parent = parent

	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(1, 0)
	round.Parent = orb
	addStroke(orb, 3, rgb(18, 12, 26), true)

	local orbGrad = Instance.new("UIGradient")
	orbGrad.Rotation = 135
	orbGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, rgb(164, 252, 255)),
		ColorSequenceKeypoint.new(0.48, rgb(76, 178, 255)),
		ColorSequenceKeypoint.new(1, rgb(176, 82, 255)),
	})
	orbGrad.Parent = orb

	-- Bright luminous inner core
	local innerGlow = Instance.new("Frame")
	innerGlow.Name = "InnerGlow"
	innerGlow.AnchorPoint = Vector2.new(0.5, 0.5)
	innerGlow.Position = UDim2.fromScale(0.46, 0.46)
	innerGlow.Size = UDim2.fromOffset(18, 18)
	innerGlow.BackgroundColor3 = rgb(230, 254, 255)
	innerGlow.BackgroundTransparency = 0.42
	innerGlow.BorderSizePixel = 0
	innerGlow.Active = false
	innerGlow.ZIndex = 9
	innerGlow.Parent = orb
	local glowRound = Instance.new("UICorner")
	glowRound.CornerRadius = UDim.new(1, 0)
	glowRound.Parent = innerGlow

	-- Crisp top-left candy specular shine
	local spec = Instance.new("Frame")
	spec.Name = "Specular"
	spec.AnchorPoint = Vector2.new(0.5, 0.5)
	spec.Position = UDim2.fromScale(0.32, 0.28)
	spec.Size = UDim2.fromOffset(11, 7)
	spec.Rotation = -28
	spec.BackgroundColor3 = Color3.new(1, 1, 1)
	spec.BackgroundTransparency = 0.08
	spec.BorderSizePixel = 0
	spec.Active = false
	spec.ZIndex = 10
	spec.Parent = orb
	local specRound = Instance.new("UICorner")
	specRound.CornerRadius = UDim.new(1, 0)
	specRound.Parent = spec

	-- Small bottom-right rim sparkle
	local sparkle = Instance.new("Frame")
	sparkle.Name = "Sparkle"
	sparkle.AnchorPoint = Vector2.new(0.5, 0.5)
	sparkle.Position = UDim2.fromScale(0.72, 0.72)
	sparkle.Size = UDim2.fromOffset(5, 5)
	sparkle.BackgroundColor3 = rgb(255, 248, 200)
	sparkle.BackgroundTransparency = 0.15
	sparkle.BorderSizePixel = 0
	sparkle.Active = false
	sparkle.ZIndex = 10
	sparkle.Parent = orb
	local spRound = Instance.new("UICorner")
	spRound.CornerRadius = UDim.new(1, 0)
	spRound.Parent = sparkle
end

type ActiveGobblerData = {
	Id: string,
	Name: string,
	Rarity: MeteorConfig.Rarity,
	ZoneIndex: number,
	MeteorId: number,
	MeteorType: string,
	CashPerSec: number,
}

type GrowingOrbData = {
	Orb: Model,
	Token: number,
	ZoneIndex: number,
	MeteorId: number,
	Rarity: MeteorConfig.Rarity,
	Duration: number,
	Remaining: number,
	State: string,
}

type GrowingOrbRowHandle = {
	Orb: Model,
	Duration: number,
	RarityColor: Color3,
	FillBar: Frame,
	FillGradient: UIGradient,
	TimeLabel: TextLabel,
	LastRemaining: number,
	LastSyncClock: number,
	State: string,
	LastText: string,
	WasReady: boolean,
	Conns: { RBXScriptConnection },
}

type PanelShell = {
	Wrapper: Frame,
	Scale: UIScale,
	CollapseBtn: TextButton,
	MainCard: Frame,
	TopBar: Frame,
	ScrollFrame: ScrollingFrame,
	EmptyLabel: TextLabel,
}

type ActivePanelId = "None" | "Gobblers" | "Orbs"

function ActiveGobblersHud.Init()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local upgradeBaseRemote = remotes:WaitForChild("UpgradeBase") :: RemoteEvent
	local unequipRemote = remotes:WaitForChild("UnequipGobblerRequest") :: RemoteEvent
	local equipBestRemote = remotes:WaitForChild("EquipBestRequest") :: RemoteEvent

	local cashValue: NumberValue? = nil
	local ownedPlot: Model? = nil
	local plotWatchConns: { RBXScriptConnection } = {}
	local activeFolderConns: { RBXScriptConnection } = {}
	local orbsFolderConns: { RBXScriptConnection } = {}
	local orbRowHandles: { GrowingOrbRowHandle } = {}
	local currentPhase = "Active"

	local activePanel: ActivePanelId = "None"
	local gobblersRefreshQueued = false
	local orbsRefreshQueued = false

	-- Track Meteor Shower phase for smooth live countdown interpolation
	task.spawn(function()
		local gameState = ReplicatedStorage:WaitForChild("GameState", 30)
		if not gameState then
			return
		end
		local phaseVal = gameState:WaitForChild("Phase", 30)
		if phaseVal and phaseVal:IsA("StringValue") then
			currentPhase = phaseVal.Value
			phaseVal.Changed:Connect(function(newPhase)
				currentPhase = newPhase
			end)
		end
	end)

	local gui = Instance.new("ScreenGui")
	gui.Name = "ActiveGobblersHudGui"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 10
	gui.Parent = playerGui

	-- =========================================================================
	-- A) Right-Edge Vertical 2-Button Candy Dock (Orb on top, Paw below)
	-- =========================================================================
	local dockOpenPos = UDim2.new(1, -12, DOCK_Y_SCALE, 0)
	local dockHiddenPos = UDim2.new(1, 86, DOCK_Y_SCALE, 0)

	local toggleDock = Instance.new("Frame")
	toggleDock.Name = "RightToggleDock"
	toggleDock.AnchorPoint = Vector2.new(1, 0.5)
	toggleDock.Position = dockOpenPos
	toggleDock.Size = UDim2.fromOffset(60, 128)
	toggleDock.BackgroundTransparency = 1
	toggleDock.BorderSizePixel = 0
	toggleDock.ZIndex = 4
	toggleDock.Parent = gui

	local dockScale = Instance.new("UIScale")
	dockScale.Scale = 1
	dockScale.Parent = toggleDock

	local PlatformUI = require(script.Parent.PlatformUI)
	PlatformUI.BindViewportChanged(function(vp: Vector2)
		if PlatformUI.IsMobileLayout() then
			dockOpenPos = UDim2.new(1, -10, 0.34, 0)
			dockHiddenPos = UDim2.new(1, 86, 0.34, 0)
			dockScale.Scale = if vp.X < 720 then 0.74 else 0.82
		else
			dockOpenPos = UDim2.new(1, -12, DOCK_Y_SCALE, 0)
			dockHiddenPos = UDim2.new(1, 86, DOCK_Y_SCALE, 0)
			dockScale.Scale = 1
		end
		if toggleDock.Position.X.Offset < 0 then
			toggleDock.Position = dockOpenPos
		end
	end)

	local dockLayout = Instance.new("UIListLayout")
	dockLayout.FillDirection = Enum.FillDirection.Vertical
	dockLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	dockLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	dockLayout.SortOrder = Enum.SortOrder.LayoutOrder
	dockLayout.Padding = UDim.new(0, 8)
	dockLayout.Parent = toggleDock

	local function createDockButton(
		name: string,
		layoutOrder: number,
		topColor: Color3,
		bottomColor: Color3,
		bevelColor: Color3,
		strokeColor: Color3
	): TextButton
		local holder = Instance.new("Frame")
		holder.Name = name .. "Holder"
		holder.LayoutOrder = layoutOrder
		holder.Size = UDim2.fromOffset(56, 60)
		holder.BackgroundTransparency = 1
		holder.BorderSizePixel = 0
		holder.ZIndex = 4
		holder.Parent = toggleDock

		local bevel = Instance.new("Frame")
		bevel.Name = "Bevel"
		bevel.Position = UDim2.fromOffset(0, 4)
		bevel.Size = UDim2.new(1, 0, 1, -4)
		bevel.BackgroundColor3 = bevelColor
		bevel.BorderSizePixel = 0
		bevel.ZIndex = 4
		bevel.Parent = holder
		addCorner(bevel, 10)
		addStroke(bevel, 3.5, strokeColor, true)

		local btn = Instance.new("TextButton")
		btn.Name = name
		btn.Position = UDim2.fromOffset(0, 0)
		btn.Size = UDim2.new(1, 0, 1, -4)
		btn.BackgroundColor3 = Color3.new(1, 1, 1)
		btn.BorderSizePixel = 0
		btn.AutoButtonColor = false
		btn.Text = ""
		btn.ZIndex = 5
		btn.Parent = holder
		addCorner(btn, 10)
		addStroke(btn, 3.5, strokeColor, true)
		addGradient(btn, topColor, bottomColor, 90)
		addGloss(btn, 7, 0.72)

		local btnScale = Instance.new("UIScale")
		btnScale.Scale = 1
		btnScale.Parent = holder

		btn.MouseEnter:Connect(function()
			UISounds.PlayHover()
			TweenService:Create(btnScale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.07 }):Play()
		end)
		btn.MouseLeave:Connect(function()
			TweenService:Create(btnScale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()
			btn.Position = UDim2.fromOffset(0, 0)
		end)
		btn.MouseButton1Down:Connect(function()
			btn.Position = UDim2.fromOffset(0, 3)
		end)
		btn.MouseButton1Up:Connect(function()
			btn.Position = UDim2.fromOffset(0, 0)
		end)

		return btn
	end

	-- Top button: Vivid candy-red (#FF5B5B -> #D91E2A) with glossy Orb icon -> opens "Growing Orbs"
	local orbsToggleBtn = createDockButton(
		"GrowingOrbsToggle",
		1,
		rgb(255, 91, 91),
		rgb(217, 30, 42),
		rgb(154, 16, 26),
		rgb(24, 12, 16)
	)
	buildCandyOrbIcon(orbsToggleBtn)

	-- Bottom button: Vivid orange-gold (#FFB84D -> #FF7B1C) with "🐾" -> opens "Active Gobblers"
	local gobblersToggleBtn = createDockButton(
		"ActiveGobblersToggle",
		2,
		rgb(255, 184, 77),
		rgb(255, 123, 28),
		rgb(168, 70, 12),
		rgb(28, 14, 8)
	)
	local pawIcon = Instance.new("TextLabel")
	pawIcon.Name = "PawIcon"
	pawIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	pawIcon.Position = UDim2.fromScale(0.5, 0.5)
	pawIcon.Size = UDim2.fromScale(0.74, 0.74)
	pawIcon.BackgroundTransparency = 1
	pawIcon.Font = Enum.Font.FredokaOne
	pawIcon.Text = "🐾"
	pawIcon.TextColor3 = Color3.new(1, 1, 1)
	pawIcon.TextScaled = true
	pawIcon.ZIndex = 8
	pawIcon.Parent = gobblersToggleBtn
	addStroke(pawIcon, 3.2, rgb(14, 12, 18), false)

	-- =========================================================================
	-- B) Shared Twin Panel Shell Builder (compact 304x232 card + detached ">")
	-- =========================================================================
	local openPanelPos = UDim2.new(1, -12, DOCK_Y_SCALE, 0)
	local closedPanelPos = UDim2.new(1, CLOSED_X_OFFSET, DOCK_Y_SCALE, 0)

	local function createTwinPanelShell(wrapperName: string, listName: string, emptyText: string): PanelShell
		local wrapper = Instance.new("Frame")
		wrapper.Name = wrapperName
		wrapper.AnchorPoint = Vector2.new(1, 0.5)
		wrapper.Position = closedPanelPos
		wrapper.Size = UDim2.fromOffset(PANEL_WIDTH, WRAPPER_HEIGHT)
		wrapper.BackgroundTransparency = 1
		wrapper.BorderSizePixel = 0
		wrapper.Visible = false
		wrapper.ZIndex = 4
		wrapper.Parent = gui

		local wrapperScale = Instance.new("UIScale")
		wrapperScale.Scale = 1
		wrapperScale.Parent = wrapper

		-- Detached candy-red square ">" button offset 12px to the left of the panel card
		local collapseHolder = Instance.new("Frame")
		collapseHolder.Name = "CollapseHolder"
		collapseHolder.AnchorPoint = Vector2.new(1, 0.5)
		collapseHolder.Position = UDim2.new(0, -COLLAPSE_GAP, 0, CARD_HEIGHT * 0.5)
		collapseHolder.Size = UDim2.fromOffset(COLLAPSE_BTN_W, COLLAPSE_BTN_H)
		collapseHolder.BackgroundTransparency = 1
		collapseHolder.BorderSizePixel = 0
		collapseHolder.ZIndex = 5
		collapseHolder.Parent = wrapper

		local collapseBevel = Instance.new("Frame")
		collapseBevel.Name = "Bevel"
		collapseBevel.Position = UDim2.fromOffset(0, 4)
		collapseBevel.Size = UDim2.new(1, 0, 1, -4)
		collapseBevel.BackgroundColor3 = rgb(154, 16, 26)
		collapseBevel.BorderSizePixel = 0
		collapseBevel.ZIndex = 5
		collapseBevel.Parent = collapseHolder
		addCorner(collapseBevel, 10)
		addStroke(collapseBevel, 3.5, rgb(14, 16, 22), true)

		local collapseBtn = Instance.new("TextButton")
		collapseBtn.Name = "CollapseButton"
		collapseBtn.Position = UDim2.fromOffset(0, 0)
		collapseBtn.Size = UDim2.new(1, 0, 1, -4)
		collapseBtn.BackgroundColor3 = Color3.new(1, 1, 1)
		collapseBtn.BorderSizePixel = 0
		collapseBtn.AutoButtonColor = false
		collapseBtn.Text = ""
		collapseBtn.ZIndex = 6
		collapseBtn.Parent = collapseHolder
		addCorner(collapseBtn, 10)
		addStroke(collapseBtn, 3.5, rgb(14, 16, 22), true)
		addGradient(collapseBtn, rgb(255, 91, 91), rgb(217, 30, 42), 90)
		addGloss(collapseBtn, 7, 0.72)

		local collapseLbl = Instance.new("TextLabel")
		collapseLbl.Name = "Arrow"
		collapseLbl.Size = UDim2.fromScale(1, 1)
		collapseLbl.BackgroundTransparency = 1
		collapseLbl.Font = Enum.Font.FredokaOne
		collapseLbl.Text = ">"
		collapseLbl.TextColor3 = Color3.new(1, 1, 1)
		collapseLbl.TextSize = 24
		collapseLbl.ZIndex = 8
		collapseLbl.Parent = collapseBtn
		addStroke(collapseLbl, 3.2, rgb(14, 16, 22), false)

		local collapseScale = Instance.new("UIScale")
		collapseScale.Scale = 1
		collapseScale.Parent = collapseHolder
		collapseBtn.MouseEnter:Connect(function()
			UISounds.PlayHover()
			TweenService:Create(collapseScale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.08 }):Play()
		end)
		collapseBtn.MouseLeave:Connect(function()
			TweenService:Create(collapseScale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()
			collapseBtn.Position = UDim2.fromOffset(0, 0)
		end)
		collapseBtn.MouseButton1Down:Connect(function()
			collapseBtn.Position = UDim2.fromOffset(0, 3)
		end)
		collapseBtn.MouseButton1Up:Connect(function()
			collapseBtn.Position = UDim2.fromOffset(0, 0)
		end)

		-- Main Candy Card: brighter slate-navy interior (#2E3342 -> #232733)
		local mainCard = Instance.new("Frame")
		mainCard.Name = "PanelCard"
		mainCard.Position = UDim2.fromOffset(0, 0)
		mainCard.Size = UDim2.fromOffset(PANEL_WIDTH, CARD_HEIGHT)
		mainCard.BackgroundColor3 = Color3.new(1, 1, 1)
		mainCard.BorderSizePixel = 0
		mainCard.ClipsDescendants = true
		mainCard.ZIndex = 5
		mainCard.Parent = wrapper
		addCorner(mainCard, 14)
		addStroke(mainCard, 3.8, rgb(16, 18, 26), true)
		addGradient(mainCard, rgb(46, 51, 66), rgb(35, 39, 51), 90) -- #2E3342 -> #232733

		-- Bright glossy peach-orange Top Bar (#FFD08A -> #FF9B3D)
		local topBar = Instance.new("Frame")
		topBar.Name = "TopBar"
		topBar.Position = UDim2.fromOffset(0, 0)
		topBar.Size = UDim2.new(1, 0, 0, 44)
		topBar.BackgroundColor3 = Color3.new(1, 1, 1)
		topBar.BorderSizePixel = 0
		topBar.ZIndex = 7
		-- Parented to the wrapper (not the clipped, rounded card) so the header is a sharp rectangle: no UICorner at all.
		topBar.Parent = wrapper
		addStroke(topBar, 3, rgb(10, 10, 12), true)
		-- Subtle warm orange (#E09145) -> peach (#F7C88B), slightly diagonal
		addGradient(topBar, rgb(224, 145, 69), rgb(247, 200, 139), 12)

		local topDivider = Instance.new("Frame")
		topDivider.Name = "Divider"
		topDivider.AnchorPoint = Vector2.new(0, 1)
		topDivider.Position = UDim2.fromScale(0, 1)
		topDivider.Size = UDim2.new(1, 0, 0, 3)
		topDivider.BackgroundColor3 = rgb(16, 18, 26)
		topDivider.BorderSizePixel = 0
		topDivider.ZIndex = 8
		topDivider.Parent = topBar

		-- Clean scrollable list directly over the #2E3342 -> #232733 interior
		local scrollFrame = Instance.new("ScrollingFrame")
		scrollFrame.Name = listName
		scrollFrame.Position = UDim2.fromOffset(6, 48)
		scrollFrame.Size = UDim2.new(1, -12, 1, -54)
		scrollFrame.BackgroundTransparency = 1
		scrollFrame.BorderSizePixel = 0
		scrollFrame.ScrollBarThickness = 5
		scrollFrame.ScrollBarImageColor3 = rgb(255, 184, 77)
		scrollFrame.ScrollBarImageTransparency = 0.2
		scrollFrame.CanvasSize = UDim2.fromOffset(0, 0)
		scrollFrame.AutomaticCanvasSize = Enum.AutomaticSize.Y
		scrollFrame.ElasticBehavior = Enum.ElasticBehavior.WhenScrollable
		scrollFrame.ZIndex = 6
		scrollFrame.Parent = mainCard

		local listLayout = Instance.new("UIListLayout")
		listLayout.FillDirection = Enum.FillDirection.Vertical
		listLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
		listLayout.SortOrder = Enum.SortOrder.LayoutOrder
		listLayout.Padding = UDim.new(0, 6)
		listLayout.Parent = scrollFrame

		local listPad = Instance.new("UIPadding")
		listPad.PaddingTop = UDim.new(0, 3)
		listPad.PaddingBottom = UDim.new(0, 5)
		listPad.PaddingLeft = UDim.new(0, 2)
		listPad.PaddingRight = UDim.new(0, 6)
		listPad.Parent = scrollFrame

		local emptyLabel = Instance.new("TextLabel")
		emptyLabel.Name = "EmptyState"
		emptyLabel.AnchorPoint = Vector2.new(0.5, 0.5)
		emptyLabel.Position = UDim2.new(0.5, 0, 0.5, 20)
		emptyLabel.Size = UDim2.new(0.86, 0, 0, 58)
		emptyLabel.BackgroundTransparency = 1
		emptyLabel.Font = Enum.Font.FredokaOne
		emptyLabel.Text = emptyText
		emptyLabel.TextColor3 = rgb(214, 224, 248)
		emptyLabel.TextSize = 16
		emptyLabel.TextWrapped = true
		emptyLabel.Visible = true
		emptyLabel.ZIndex = 7
		emptyLabel.Parent = mainCard
		addStroke(emptyLabel, 2.5, rgb(14, 16, 22), false)

		return {
			Wrapper = wrapper,
			Scale = wrapperScale,
			CollapseBtn = collapseBtn,
			MainCard = mainCard,
			TopBar = topBar,
			ScrollFrame = scrollFrame,
			EmptyLabel = emptyLabel,
		}
	end

	-- =========================================================================
	-- C) Panel 1: "Active Gobblers"
	-- =========================================================================
	local gobblersShell = createTwinPanelShell(
		"ActiveGobblersWrapper",
		"GobblersList",
		"No active Gobblers!\nTap Equip Best below!"
	)

	-- Top bar left: "X/Y Active"
	local activeCountLbl = Instance.new("TextLabel")
	activeCountLbl.Name = "ActiveCountLabel"
	activeCountLbl.AnchorPoint = Vector2.new(0, 0.5)
	activeCountLbl.Position = UDim2.new(0, 10, 0.5, -1)
	activeCountLbl.Size = UDim2.new(0.43, -8, 0, 28)
	activeCountLbl.BackgroundTransparency = 1
	activeCountLbl.Font = Enum.Font.FredokaOne
	activeCountLbl.Text = "0/5 Active"
	activeCountLbl.TextColor3 = Color3.new(1, 1, 1)
	activeCountLbl.TextScaled = true
	activeCountLbl.TextXAlignment = Enum.TextXAlignment.Left
	activeCountLbl.ZIndex = 9
	activeCountLbl.Parent = gobblersShell.TopBar
	addStroke(activeCountLbl, 3.2, rgb(14, 16, 22), false)

	local countTextLimit = Instance.new("UITextSizeConstraint")
	countTextLimit.MaxTextSize = 20
	countTextLimit.MinTextSize = 12
	countTextLimit.Parent = activeCountLbl

	-- Top bar right: "+1 EQUIP [$3.5K]" (wired to UpgradeBase)
	local plusEquipBasePos = UDim2.new(1, -8, 0.5, -1)
	local plusEquipHolder = Instance.new("Frame")
	plusEquipHolder.Name = "PlusEquipHolder"
	plusEquipHolder.AnchorPoint = Vector2.new(1, 0.5)
	plusEquipHolder.Position = plusEquipBasePos
	plusEquipHolder.Size = UDim2.new(0.54, -4, 0, 32)
	plusEquipHolder.BackgroundTransparency = 1
	plusEquipHolder.BorderSizePixel = 0
	plusEquipHolder.ZIndex = 9
	plusEquipHolder.Parent = gobblersShell.TopBar

	local plusEquipBevel = Instance.new("Frame")
	plusEquipBevel.Name = "Bevel"
	plusEquipBevel.Position = UDim2.fromOffset(0, 3)
	plusEquipBevel.Size = UDim2.new(1, 0, 1, -3)
	plusEquipBevel.BackgroundColor3 = rgb(16, 138, 22)
	plusEquipBevel.BorderSizePixel = 0
	plusEquipBevel.ZIndex = 9
	plusEquipBevel.Parent = plusEquipHolder
	addCorner(plusEquipBevel, 8)
	addStroke(plusEquipBevel, 2.8, rgb(14, 16, 22), true)

	local plusEquipBtn = Instance.new("TextButton")
	plusEquipBtn.Name = "PlusEquipButton"
	plusEquipBtn.Position = UDim2.fromOffset(0, 0)
	plusEquipBtn.Size = UDim2.new(1, 0, 1, -3)
	plusEquipBtn.BackgroundColor3 = Color3.new(1, 1, 1)
	plusEquipBtn.BorderSizePixel = 0
	plusEquipBtn.AutoButtonColor = false
	plusEquipBtn.Text = ""
	plusEquipBtn.ZIndex = 10
	plusEquipBtn.Parent = plusEquipHolder
	addCorner(plusEquipBtn, 8)
	addStroke(plusEquipBtn, 2.8, rgb(14, 16, 22), true)
	local plusEquipGrad = addGradient(plusEquipBtn, rgb(99, 255, 71), rgb(34, 201, 30), 90)
	addGloss(plusEquipBtn, 6, 0.72)

	local plusEquipLbl = Instance.new("TextLabel")
	plusEquipLbl.Name = "Label"
	plusEquipLbl.AnchorPoint = Vector2.new(0.5, 0.5)
	plusEquipLbl.Position = UDim2.fromScale(0.5, 0.5)
	plusEquipLbl.Size = UDim2.new(0.92, 0, 0.84, 0)
	plusEquipLbl.BackgroundTransparency = 1
	plusEquipLbl.Font = Enum.Font.FredokaOne
	plusEquipLbl.Text = "+1 EQUIP [$3.5K]"
	plusEquipLbl.TextColor3 = Color3.new(1, 1, 1)
	plusEquipLbl.TextScaled = true
	plusEquipLbl.ZIndex = 12
	plusEquipLbl.Parent = plusEquipBtn
	addStroke(plusEquipLbl, 2.6, rgb(12, 14, 20), false)

	local plusEquipLimit = Instance.new("UITextSizeConstraint")
	plusEquipLimit.MaxTextSize = 15
	plusEquipLimit.MinTextSize = 9
	plusEquipLimit.Parent = plusEquipLbl

	plusEquipBtn.MouseButton1Down:Connect(function()
		plusEquipBtn.Position = UDim2.fromOffset(0, 2)
	end)
	plusEquipBtn.MouseButton1Up:Connect(function()
		plusEquipBtn.Position = UDim2.fromOffset(0, 0)
	end)
	plusEquipBtn.MouseLeave:Connect(function()
		plusEquipBtn.Position = UDim2.fromOffset(0, 0)
	end)

	local plusShaking = false
	local function shakePlusEquip()
		if plusShaking then
			return
		end
		plusShaking = true
		UISounds.PlayError()
		task.spawn(function()
			local offsets = { -6, 6, -4, 4, -2, 0 }
			for _, dx in offsets do
				if not plusEquipHolder.Parent then
					break
				end
				plusEquipHolder.Position = UDim2.new(
					plusEquipBasePos.X.Scale,
					plusEquipBasePos.X.Offset + dx,
					plusEquipBasePos.Y.Scale,
					plusEquipBasePos.Y.Offset
				)
				task.wait(0.035)
			end
			if plusEquipHolder.Parent then
				plusEquipHolder.Position = plusEquipBasePos
			end
			plusShaking = false
		end)
	end

	-- Compact bright-green "Equip Best" button (~55% width, aligned bottom-right under panel card)
	local equipBestHolder = Instance.new("Frame")
	equipBestHolder.Name = "EquipBestHolder"
	equipBestHolder.AnchorPoint = Vector2.new(1, 1)
	equipBestHolder.Position = UDim2.new(1, 0, 1, 0)
	equipBestHolder.Size = UDim2.new(0.55, 0, 0, EQUIP_BEST_HEIGHT)
	equipBestHolder.BackgroundTransparency = 1
	equipBestHolder.BorderSizePixel = 0
	equipBestHolder.ZIndex = 5
	equipBestHolder.Parent = gobblersShell.Wrapper

	local equipBestBevel = Instance.new("Frame")
	equipBestBevel.Name = "Bevel"
	equipBestBevel.Position = UDim2.fromOffset(0, 4)
	equipBestBevel.Size = UDim2.new(1, 0, 1, -4)
	equipBestBevel.BackgroundColor3 = rgb(16, 138, 22)
	equipBestBevel.BorderSizePixel = 0
	equipBestBevel.ZIndex = 5
	equipBestBevel.Parent = equipBestHolder
	addCorner(equipBestBevel, 11)
	addStroke(equipBestBevel, 3.5, rgb(12, 14, 20), true)

	local equipBestBtn = Instance.new("TextButton")
	equipBestBtn.Name = "EquipBestButton"
	equipBestBtn.Position = UDim2.fromOffset(0, 0)
	equipBestBtn.Size = UDim2.new(1, 0, 1, -4)
	equipBestBtn.BackgroundColor3 = Color3.new(1, 1, 1)
	equipBestBtn.BorderSizePixel = 0
	equipBestBtn.AutoButtonColor = false
	equipBestBtn.Text = ""
	equipBestBtn.ZIndex = 6
	equipBestBtn.Parent = equipBestHolder
	addCorner(equipBestBtn, 11)
	addStroke(equipBestBtn, 3.5, rgb(12, 14, 20), true)
	addGradient(equipBestBtn, rgb(99, 255, 71), rgb(34, 201, 30), 90) -- #63FF47 -> #22C91E
	addGloss(equipBestBtn, 8, 0.68)

	local equipBestLbl = Instance.new("TextLabel")
	equipBestLbl.Name = "Label"
	equipBestLbl.AnchorPoint = Vector2.new(0.5, 0.5)
	equipBestLbl.Position = UDim2.fromScale(0.5, 0.5)
	equipBestLbl.Size = UDim2.new(0.90, 0, 0.80, 0)
	equipBestLbl.BackgroundTransparency = 1
	equipBestLbl.Font = Enum.Font.FredokaOne
	equipBestLbl.Text = "Equip Best"
	equipBestLbl.TextColor3 = Color3.new(1, 1, 1)
	equipBestLbl.TextScaled = true
	equipBestLbl.ZIndex = 8
	equipBestLbl.Parent = equipBestBtn
	addStroke(equipBestLbl, 3.2, rgb(12, 14, 20), false)

	local equipBestLimit = Instance.new("UITextSizeConstraint")
	equipBestLimit.MaxTextSize = 20
	equipBestLimit.MinTextSize = 13
	equipBestLimit.Parent = equipBestLbl

	local equipBestScale = Instance.new("UIScale")
	equipBestScale.Scale = 1
	equipBestScale.Parent = equipBestHolder

	equipBestBtn.MouseEnter:Connect(function()
		UISounds.PlayHover()
		TweenService:Create(equipBestScale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.04 }):Play()
	end)
	equipBestBtn.MouseLeave:Connect(function()
		TweenService:Create(equipBestScale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()
		TweenService:Create(equipBestBtn, TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(0, 0) }):Play()
	end)
	equipBestBtn.MouseButton1Down:Connect(function()
		TweenService:Create(equipBestBtn, TweenInfo.new(0.06, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(0, 3) }):Play()
	end)
	equipBestBtn.MouseButton1Up:Connect(function()
		TweenService:Create(equipBestBtn, TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(0, 0) }):Play()
	end)
	equipBestBtn.Activated:Connect(function()
		UISounds.PlayClick()
		equipBestScale.Scale = 0.94
		TweenService:Create(equipBestScale, TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()
		equipBestRemote:FireServer()
	end)

	-- =========================================================================
	-- D) Panel 2: Twin "Growing Orbs" Panel
	-- =========================================================================
	local orbsShell = createTwinPanelShell(
		"GrowingOrbsWrapper",
		"OrbsList",
		"No growing Orbs! Place an Orb in your base!"
	)

	-- Top bar left: "Growing Orbs"
	local growingTitleLbl = Instance.new("TextLabel")
	growingTitleLbl.Name = "GrowingOrbsTitle"
	growingTitleLbl.AnchorPoint = Vector2.new(0, 0.5)
	growingTitleLbl.Position = UDim2.new(0, 10, 0.5, -1)
	growingTitleLbl.Size = UDim2.new(0.58, -8, 0, 28)
	growingTitleLbl.BackgroundTransparency = 1
	growingTitleLbl.Font = Enum.Font.FredokaOne
	growingTitleLbl.Text = "Growing Orbs"
	growingTitleLbl.TextColor3 = Color3.new(1, 1, 1)
	growingTitleLbl.TextScaled = true
	growingTitleLbl.TextXAlignment = Enum.TextXAlignment.Left
	growingTitleLbl.ZIndex = 9
	growingTitleLbl.Parent = orbsShell.TopBar
	addStroke(growingTitleLbl, 3.2, rgb(14, 16, 22), false)

	local growingTitleLimit = Instance.new("UITextSizeConstraint")
	growingTitleLimit.MaxTextSize = 20
	growingTitleLimit.MinTextSize = 12
	growingTitleLimit.Parent = growingTitleLbl

	-- Top bar right: glossy yellow-gold "Grow All" button (Robux placeholder)
	local growAllHolder = Instance.new("Frame")
	growAllHolder.Name = "GrowAllHolder"
	growAllHolder.AnchorPoint = Vector2.new(1, 0.5)
	growAllHolder.Position = UDim2.new(1, -8, 0.5, -1)
	growAllHolder.Size = UDim2.fromOffset(96, 32)
	growAllHolder.BackgroundTransparency = 1
	growAllHolder.BorderSizePixel = 0
	growAllHolder.ZIndex = 9
	growAllHolder.Parent = orbsShell.TopBar

	local growAllBevel = Instance.new("Frame")
	growAllBevel.Name = "Bevel"
	growAllBevel.Position = UDim2.fromOffset(0, 3)
	growAllBevel.Size = UDim2.new(1, 0, 1, -3)
	growAllBevel.BackgroundColor3 = rgb(184, 110, 12)
	growAllBevel.BorderSizePixel = 0
	growAllBevel.ZIndex = 9
	growAllBevel.Parent = growAllHolder
	addCorner(growAllBevel, 8)
	addStroke(growAllBevel, 2.8, rgb(14, 16, 22), true)

	local growAllBtn = Instance.new("TextButton")
	growAllBtn.Name = "GrowAllButton"
	growAllBtn.Position = UDim2.fromOffset(0, 0)
	growAllBtn.Size = UDim2.new(1, 0, 1, -3)
	growAllBtn.BackgroundColor3 = Color3.new(1, 1, 1)
	growAllBtn.BorderSizePixel = 0
	growAllBtn.AutoButtonColor = false
	growAllBtn.Text = ""
	growAllBtn.ZIndex = 10
	growAllBtn.Parent = growAllHolder
	addCorner(growAllBtn, 8)
	addStroke(growAllBtn, 2.8, rgb(14, 16, 22), true)
	addGradient(growAllBtn, rgb(255, 232, 92), rgb(255, 174, 24), 90)
	addGloss(growAllBtn, 6, 0.66)

	local growAllLbl = Instance.new("TextLabel")
	growAllLbl.Name = "Label"
	growAllLbl.AnchorPoint = Vector2.new(0.5, 0.5)
	growAllLbl.Position = UDim2.fromScale(0.5, 0.5)
	growAllLbl.Size = UDim2.new(0.90, 0, 0.84, 0)
	growAllLbl.BackgroundTransparency = 1
	growAllLbl.Font = Enum.Font.FredokaOne
	growAllLbl.Text = "Grow All"
	growAllLbl.TextColor3 = Color3.new(1, 1, 1)
	growAllLbl.TextScaled = true
	growAllLbl.ZIndex = 12
	growAllLbl.Parent = growAllBtn
	addStroke(growAllLbl, 2.6, rgb(12, 14, 20), false)

	local growAllLimit = Instance.new("UITextSizeConstraint")
	growAllLimit.MaxTextSize = 15
	growAllLimit.MinTextSize = 10
	growAllLimit.Parent = growAllLbl

	local growAllScale = Instance.new("UIScale")
	growAllScale.Scale = 1
	growAllScale.Parent = growAllHolder

	growAllBtn.MouseEnter:Connect(function()
		UISounds.PlayHover()
	end)
	growAllBtn.MouseButton1Down:Connect(function()
		growAllBtn.Position = UDim2.fromOffset(0, 2)
	end)
	growAllBtn.MouseButton1Up:Connect(function()
		growAllBtn.Position = UDim2.fromOffset(0, 0)
	end)
	growAllBtn.MouseLeave:Connect(function()
		growAllBtn.Position = UDim2.fromOffset(0, 0)
	end)
	growAllBtn.Activated:Connect(function()
		UISounds.PlayClick()
		growAllScale.Scale = 0.92
		TweenService:Create(growAllScale, TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()
		CandyNotify.Show('✨ <font color="#FFE45E">Grow All Orbs (Robux)</font> — Coming Soon!')
	end)

	-- =========================================================================
	-- E) Responsive Scaling (ensures panels never overlap Meteor Shower timer)
	-- =========================================================================
	local function updateResponsiveScale()
		local cam = workspace.CurrentCamera
		if not cam then
			return
		end
		local vh = cam.ViewportSize.Y
		local s = if vh > 0 and vh < 680 then math.clamp(vh / 680, 0.72, 1.0) else 1.0
		dockScale.Scale = s
		gobblersShell.Scale.Scale = s
		orbsShell.Scale.Scale = s
	end

	local camViewportConn: RBXScriptConnection? = nil
	local function bindCameraViewport()
		if camViewportConn then
			camViewportConn:Disconnect()
			camViewportConn = nil
		end
		local cam = workspace.CurrentCamera
		if cam then
			camViewportConn = cam:GetPropertyChangedSignal("ViewportSize"):Connect(updateResponsiveScale)
			updateResponsiveScale()
		end
	end
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(bindCameraViewport)
	bindCameraViewport()

	-- =========================================================================
	-- F) Mutually-Exclusive Slide Animations (opening one closes the other)
	-- =========================================================================
	local dockTween: Tween? = nil
	local gobblersTween: Tween? = nil
	local orbsTween: Tween? = nil

	local function animateShell(shell: PanelShell, isOpening: boolean, currentTween: Tween?): Tween
		if currentTween then
			currentTween:Cancel()
		end
		if isOpening then
			shell.Wrapper.Visible = true
			local t = TweenService:Create(
				shell.Wrapper,
				TweenInfo.new(0.26, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Position = openPanelPos }
			)
			t:Play()
			return t
		else
			local t = TweenService:Create(
				shell.Wrapper,
				TweenInfo.new(0.20, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ Position = closedPanelPos }
			)
			t.Completed:Once(function(state)
				if state == Enum.PlaybackState.Completed then
					if (shell == gobblersShell and activePanel ~= "Gobblers")
						or (shell == orbsShell and activePanel ~= "Orbs")
					then
						shell.Wrapper.Visible = false
					end
				end
			end)
			t:Play()
			return t
		end
	end

	local updateGrowingOrbRowsLive: () -> ()

	local function setActivePanel(target: ActivePanelId)
		if activePanel == target then
			return
		end
		local prev = activePanel
		activePanel = target

		if dockTween then
			dockTween:Cancel()
		end

		if target == "None" then
			if prev == "Gobblers" then
				gobblersTween = animateShell(gobblersShell, false, gobblersTween)
			elseif prev == "Orbs" then
				orbsTween = animateShell(orbsShell, false, orbsTween)
			end
			dockTween = TweenService:Create(
				toggleDock,
				TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Position = dockOpenPos }
			)
			dockTween:Play()
		elseif target == "Gobblers" then
			if prev == "Orbs" then
				orbsTween = animateShell(orbsShell, false, orbsTween)
			end
			gobblersTween = animateShell(gobblersShell, true, gobblersTween)
			dockTween = TweenService:Create(
				toggleDock,
				TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ Position = dockHiddenPos }
			)
			dockTween:Play()
		elseif target == "Orbs" then
			if prev == "Gobblers" then
				gobblersTween = animateShell(gobblersShell, false, gobblersTween)
			end
			updateGrowingOrbRowsLive()
			orbsTween = animateShell(orbsShell, true, orbsTween)
			dockTween = TweenService:Create(
				toggleDock,
				TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ Position = dockHiddenPos }
			)
			dockTween:Play()
		end
	end

	gobblersToggleBtn.Activated:Connect(function()
		UISounds.PlayClick()
		setActivePanel("Gobblers")
	end)
	orbsToggleBtn.Activated:Connect(function()
		UISounds.PlayClick()
		setActivePanel("Orbs")
	end)
	gobblersShell.CollapseBtn.Activated:Connect(function()
		UISounds.PlayClose()
		setActivePanel("None")
	end)
	orbsShell.CollapseBtn.Activated:Connect(function()
		UISounds.PlayClose()
		setActivePanel("None")
	end)

	-- =========================================================================
	-- G) Active Gobblers Data & UI Refresh
	-- =========================================================================
	local function getBaseLevel(): number
		local raw = player:GetAttribute("BaseLevel")
		if type(raw) == "number" then
			return math.clamp(math.floor(raw), 1, BaseUpgradeConfig.MAX_LEVEL)
		end
		if ownedPlot then
			local pRaw = ownedPlot:GetAttribute("BaseLevel")
			if type(pRaw) == "number" then
				return math.clamp(math.floor(pRaw), 1, BaseUpgradeConfig.MAX_LEVEL)
			end
		end
		return 1
	end

	local function getCurrentCash(): number
		return if cashValue then cashValue.Value else 0
	end

	local function collectActiveGobblers(): { ActiveGobblerData }
		local items: { ActiveGobblerData } = {}
		if not (ownedPlot and ownedPlot.Parent) then
			return items
		end
		local activeFolder = ownedPlot:FindFirstChild("ActiveGoobers")
		if not activeFolder then
			return items
		end

		for _, child in activeFolder:GetChildren() do
			if not child:IsA("Model") then
				continue
			end
			local gooberId = child:GetAttribute("GooberId")
			if type(gooberId) ~= "string" or gooberId == "" then
				continue
			end
			local zoneIndex = child:GetAttribute("ZoneIndex")
			local meteorId = child:GetAttribute("MeteorId")
			local meteorType = child:GetAttribute("MeteorType")
			local rarity = child:GetAttribute("Rarity")
			local cashPerSec = child:GetAttribute("CashPerSec")
			local displayName = child:GetAttribute("GooberName")

			local zIdx = if type(zoneIndex) == "number" then zoneIndex else 1
			local mId = if type(meteorId) == "number" then meteorId else 1
			local mType = if type(meteorType) == "string" then meteorType else "MossStone"
			local rar: MeteorConfig.Rarity = if type(rarity) == "string" then (rarity :: MeteorConfig.Rarity) else "Common"
			local cps = if type(cashPerSec) == "number" then cashPerSec else 1
			local nameStr = if type(displayName) == "string" and displayName ~= ""
				then displayName
				else GooberConfig.GetDisplayName(zIdx, mId, mType)

			table.insert(items, {
				Id = gooberId,
				Name = nameStr,
				Rarity = rar,
				ZoneIndex = zIdx,
				MeteorId = mId,
				MeteorType = mType,
				CashPerSec = cps,
			})
		end

		table.sort(items, function(a: ActiveGobblerData, b: ActiveGobblerData)
			if a.CashPerSec ~= b.CashPerSec then
				return a.CashPerSec > b.CashPerSec
			end
			return a.Id < b.Id
		end)

		return items
	end

	local function refreshHeader(activeCount: number)
		local level = getBaseLevel()
		local maxSlots = BaseUpgradeConfig.GetMaxGobblers(level)
		activeCountLbl.Text = string.format("%d/%d Active", activeCount, maxSlots)

		local nextCfg = BaseUpgradeConfig.GetNext(level)
		if not nextCfg then
			plusEquipLbl.Text = "MAX SLOTS"
			plusEquipGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(255, 226, 89)),
				ColorSequenceKeypoint.new(1, rgb(255, 148, 34)),
			})
			plusEquipBevel.BackgroundColor3 = rgb(166, 92, 10)
			return
		end

		plusEquipLbl.Text = string.format("+1 EQUIP [%s]", BaseUpgradeConfig.FormatCash(nextCfg.Price))
		local canAfford = getCurrentCash() >= nextCfg.Price
		if canAfford then
			plusEquipGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(99, 255, 71)),
				ColorSequenceKeypoint.new(1, rgb(34, 201, 30)),
			})
			plusEquipBevel.BackgroundColor3 = rgb(16, 138, 22)
		else
			plusEquipGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(255, 91, 91)),
				ColorSequenceKeypoint.new(1, rgb(217, 30, 42)),
			})
			plusEquipBevel.BackgroundColor3 = rgb(146, 16, 26)
		end
	end

	local function createRowCard(name: string, order: number): Frame
		local row = Instance.new("Frame")
		row.Name = name
		row.LayoutOrder = order
		row.Size = UDim2.new(1, 0, 0, 54)
		row.BackgroundColor3 = Color3.new(1, 1, 1)
		row.BorderSizePixel = 0
		row.ZIndex = 7
		addCorner(row, 10)
		addStroke(row, 1.6, rgb(104, 114, 144), true)
		addGradient(row, rgb(66, 73, 94), rgb(52, 58, 76), 90) -- crisp #3A4052 candy card
		return row
	end

	local function createGobblerRow(data: ActiveGobblerData, order: number): Frame
		local rarityColor = MeteorConfig.GetRarityColor(data.Rarity)
		local row = createRowCard("Row_" .. data.Id, order)

		-- Left: 44x44 3D ViewportFrame slot
		local iconBox = Instance.new("Frame")
		iconBox.Name = "IconBox"
		iconBox.AnchorPoint = Vector2.new(0, 0.5)
		iconBox.Position = UDim2.new(0, 5, 0.5, 0)
		iconBox.Size = UDim2.fromOffset(44, 44)
		iconBox.BackgroundColor3 = rgb(40, 46, 62)
		iconBox.BorderSizePixel = 0
		iconBox.ZIndex = 7
		iconBox.Parent = row
		addCorner(iconBox, 8)
		addStroke(iconBox, 1.8, rarityColor:Lerp(rgb(28, 32, 46), 0.25), true)

		buildGooberViewport(iconBox, data.ZoneIndex, data.MeteorId, data.MeteorType)

		-- Center: Rarity-colored Name + exact earnings "($X/s)"
		local infoCol = Instance.new("Frame")
		infoCol.Name = "Info"
		infoCol.Position = UDim2.new(0, 56, 0, 5)
		infoCol.Size = UDim2.new(1, -132, 1, -10)
		infoCol.BackgroundTransparency = 1
		infoCol.BorderSizePixel = 0
		infoCol.ZIndex = 8
		infoCol.Parent = row

		local nameLbl = Instance.new("TextLabel")
		nameLbl.Name = "NameLabel"
		nameLbl.Position = UDim2.fromScale(0, 0)
		nameLbl.Size = UDim2.fromScale(1, 0.54)
		nameLbl.BackgroundTransparency = 1
		nameLbl.Font = Enum.Font.FredokaOne
		nameLbl.Text = data.Name
		nameLbl.TextColor3 = rarityColor:Lerp(Color3.new(1, 1, 1), 0.18)
		nameLbl.TextScaled = true
		nameLbl.TextXAlignment = Enum.TextXAlignment.Left
		nameLbl.ZIndex = 8
		nameLbl.Parent = infoCol
		addStroke(nameLbl, 2.4, rgb(12, 14, 20), false)

		local nameLimit = Instance.new("UITextSizeConstraint")
		nameLimit.MaxTextSize = 16
		nameLimit.MinTextSize = 10
		nameLimit.Parent = nameLbl

		local earnLbl = Instance.new("TextLabel")
		earnLbl.Name = "EarningsLabel"
		earnLbl.Position = UDim2.fromScale(0, 0.54)
		earnLbl.Size = UDim2.fromScale(1, 0.44)
		earnLbl.BackgroundTransparency = 1
		earnLbl.Font = Enum.Font.FredokaOne
		earnLbl.Text = "(" .. GooberConfig.FormatCashPerSec(data.CashPerSec) .. ")"
		earnLbl.TextColor3 = rgb(99, 255, 112)
		earnLbl.TextScaled = true
		earnLbl.TextXAlignment = Enum.TextXAlignment.Left
		earnLbl.ZIndex = 8
		earnLbl.Parent = infoCol
		addStroke(earnLbl, 2.2, rgb(12, 14, 20), false)

		local earnLimit = Instance.new("UITextSizeConstraint")
		earnLimit.MaxTextSize = 14
		earnLimit.MinTextSize = 10
		earnLimit.Parent = earnLbl

		-- Right: Neat candy-red 3D "Unequip" button
		local unequipHolder = Instance.new("Frame")
		unequipHolder.Name = "UnequipHolder"
		unequipHolder.AnchorPoint = Vector2.new(1, 0.5)
		unequipHolder.Position = UDim2.new(1, -6, 0.5, 0)
		unequipHolder.Size = UDim2.fromOffset(66, 32)
		unequipHolder.BackgroundTransparency = 1
		unequipHolder.BorderSizePixel = 0
		unequipHolder.ZIndex = 8
		unequipHolder.Parent = row

		local unequipBevel = Instance.new("Frame")
		unequipBevel.Name = "Bevel"
		unequipBevel.Position = UDim2.fromOffset(0, 3)
		unequipBevel.Size = UDim2.new(1, 0, 1, -3)
		unequipBevel.BackgroundColor3 = rgb(146, 16, 26)
		unequipBevel.BorderSizePixel = 0
		unequipBevel.ZIndex = 8
		unequipBevel.Parent = unequipHolder
		addCorner(unequipBevel, 8)
		addStroke(unequipBevel, 2.4, rgb(14, 16, 22), true)

		local unequipBtn = Instance.new("TextButton")
		unequipBtn.Name = "UnequipButton"
		unequipBtn.Position = UDim2.fromOffset(0, 0)
		unequipBtn.Size = UDim2.new(1, 0, 1, -3)
		unequipBtn.BackgroundColor3 = Color3.new(1, 1, 1)
		unequipBtn.BorderSizePixel = 0
		unequipBtn.AutoButtonColor = false
		unequipBtn.Text = ""
		unequipBtn.ZIndex = 9
		unequipBtn.Parent = unequipHolder
		addCorner(unequipBtn, 8)
		addStroke(unequipBtn, 2.4, rgb(14, 16, 22), true)
		addGradient(unequipBtn, rgb(255, 91, 91), rgb(217, 30, 42), 90)
		addGloss(unequipBtn, 5, 0.72)

		local unequipLbl = Instance.new("TextLabel")
		unequipLbl.Name = "Label"
		unequipLbl.Size = UDim2.new(0.90, 0, 0.82, 0)
		unequipLbl.Position = UDim2.new(0.05, 0, 0.09, 0)
		unequipLbl.BackgroundTransparency = 1
		unequipLbl.Font = Enum.Font.FredokaOne
		unequipLbl.Text = "Unequip"
		unequipLbl.TextColor3 = Color3.new(1, 1, 1)
		unequipLbl.TextScaled = true
		unequipLbl.ZIndex = 11
		unequipLbl.Parent = unequipBtn
		addStroke(unequipLbl, 2.2, rgb(14, 16, 22), false)

		local unequipLimit = Instance.new("UITextSizeConstraint")
		unequipLimit.MaxTextSize = 13
		unequipLimit.MinTextSize = 9
		unequipLimit.Parent = unequipLbl

		unequipBtn.MouseButton1Down:Connect(function()
			unequipBtn.Position = UDim2.fromOffset(0, 2)
		end)
		unequipBtn.MouseButton1Up:Connect(function()
			unequipBtn.Position = UDim2.fromOffset(0, 0)
		end)
		unequipBtn.MouseLeave:Connect(function()
			unequipBtn.Position = UDim2.fromOffset(0, 0)
		end)
		unequipBtn.Activated:Connect(function()
			unequipRemote:FireServer(data.Id)
		end)

		return row
	end

	local lastActiveCount = 0

	local function rebuildGobblersList()
		for _, child in gobblersShell.ScrollFrame:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end

		local activeItems = collectActiveGobblers()
		lastActiveCount = #activeItems
		gobblersShell.EmptyLabel.Visible = (#activeItems == 0)

		for idx, item in activeItems do
			local row = createGobblerRow(item, idx)
			row.Parent = gobblersShell.ScrollFrame
		end

		refreshHeader(lastActiveCount)
	end

	local function queueGobblersRefresh()
		if gobblersRefreshQueued then
			return
		end
		gobblersRefreshQueued = true
		task.defer(function()
			gobblersRefreshQueued = false
			rebuildGobblersList()
		end)
	end

	-- "+1 EQUIP" click -> triggers existing server UpgradeBase system
	plusEquipBtn.Activated:Connect(function()
		local level = getBaseLevel()
		local nextCfg = BaseUpgradeConfig.GetNext(level)
		if not nextCfg then
			return
		end
		if ownedPlot and ownedPlot:GetAttribute("IsUpgrading") == true then
			return
		end
		local cash = getCurrentCash()
		if cash < nextCfg.Price then
			shakePlusEquip()
			local missing = math.max(1, math.ceil(nextCfg.Price - cash))
			CandyNotify.Show(
				string.format('💸 Need <font color="#FF5A68">%s</font> more Cash!', BaseUpgradeConfig.FormatCash(missing))
			)
			return
		end
		upgradeBaseRemote:FireServer()
	end)

	-- =========================================================================
	-- H) Growing Orbs Data, Live Progress Bar & Countdown
	-- =========================================================================
	local function clearOrbRowHandles()
		for _, handle in orbRowHandles do
			for _, conn in handle.Conns do
				conn:Disconnect()
			end
		end
		table.clear(orbRowHandles)
	end

	local function collectGrowingOrbs(): { GrowingOrbData }
		local items: { GrowingOrbData } = {}
		if not (ownedPlot and ownedPlot.Parent) then
			return items
		end
		local orbsFolder = ownedPlot:FindFirstChild("IncubatingOrbs")
		if not orbsFolder then
			return items
		end

		for _, child in orbsFolder:GetChildren() do
			if not child:IsA("Model") then
				continue
			end
			local rawZone = child:GetAttribute("CoreZone")
			local rawMeteorId = child:GetAttribute("CoreMeteorId")
			local rawRarity = child:GetAttribute("CoreRarity")
			local rawDuration = child:GetAttribute("Duration")
			local rawRemaining = child:GetAttribute("RemainingTime")
			local rawState = child:GetAttribute("State")
			local rawToken = child:GetAttribute("IncubationToken")

			if type(rawZone) ~= "number" or type(rawMeteorId) ~= "number" then
				continue
			end

			local duration = if type(rawDuration) == "number" then math.max(1, rawDuration) else 10
			local remaining = if type(rawRemaining) == "number" then math.clamp(rawRemaining, 0, duration) else duration
			local state = if type(rawState) == "string" then rawState else "Incubating"
			local rarity: MeteorConfig.Rarity = if type(rawRarity) == "string" then (rawRarity :: MeteorConfig.Rarity) else "Common"
			local token = if type(rawToken) == "number" then rawToken else 0

			table.insert(items, {
				Orb = child,
				Token = token,
				ZoneIndex = rawZone,
				MeteorId = rawMeteorId,
				Rarity = rarity,
				Duration = duration,
				Remaining = if state == "Ready" then 0 else remaining,
				State = state,
			})
		end

		-- Ready orbs first, then soonest-to-hatch first
		table.sort(items, function(a: GrowingOrbData, b: GrowingOrbData)
			local aReady = a.State == "Ready" or a.Remaining <= 0
			local bReady = b.State == "Ready" or b.Remaining <= 0
			if aReady ~= bReady then
				return aReady
			end
			if a.Remaining ~= b.Remaining then
				return a.Remaining < b.Remaining
			end
			return a.Token < b.Token
		end)

		return items
	end

	local function applyOrbHandleDisplay(handle: GrowingOrbRowHandle, nowClock: number)
		local isReady = handle.State == "Ready"
		local remaining = 0
		if not isReady then
			local speedMult = if currentPhase == "Shower" then SHOWER_SPEED_MULT else 1
			local elapsed = math.max(0, nowClock - handle.LastSyncClock) * speedMult
			remaining = math.max(0, handle.LastRemaining - elapsed)
			if remaining <= 0.05 then
				isReady = true
				remaining = 0
			end
		end

		local progress = if isReady then 1 else math.clamp(1 - (remaining / handle.Duration), 0.04, 1)
		handle.FillBar.Size = UDim2.fromScale(progress, 1)

		if isReady then
			if not handle.WasReady then
				handle.WasReady = true
				handle.FillGradient.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, rgb(124, 255, 118)),
					ColorSequenceKeypoint.new(1, rgb(34, 206, 56)),
				})
				handle.TimeLabel.TextColor3 = rgb(99, 255, 112)
			end
			if handle.LastText ~= "READY!" then
				handle.LastText = "READY!"
				handle.TimeLabel.Text = "READY!"
			end
		else
			if handle.WasReady then
				handle.WasReady = false
				handle.FillGradient.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, handle.RarityColor:Lerp(Color3.new(1, 1, 1), 0.28)),
					ColorSequenceKeypoint.new(1, handle.RarityColor),
				})
				handle.TimeLabel.TextColor3 = rgb(255, 224, 72)
			end
			local timeText = formatOrbTime(remaining)
			if handle.LastText ~= timeText then
				handle.LastText = timeText
				handle.TimeLabel.Text = timeText
			end
		end
	end

	updateGrowingOrbRowsLive = function()
		local nowClock = os.clock()
		for _, handle in orbRowHandles do
			if handle.Orb.Parent then
				applyOrbHandleDisplay(handle, nowClock)
			end
		end
	end

	local function createGrowingOrbRow(data: GrowingOrbData, order: number): (Frame, GrowingOrbRowHandle)
		local rarityColor = MeteorConfig.GetRarityColor(data.Rarity)
		local row = createRowCard("OrbRow_" .. tostring(data.Token), order)

		-- Left: 44x44 3D Orb ViewportFrame slot
		local iconBox = Instance.new("Frame")
		iconBox.Name = "IconBox"
		iconBox.AnchorPoint = Vector2.new(0, 0.5)
		iconBox.Position = UDim2.new(0, 5, 0.5, 0)
		iconBox.Size = UDim2.fromOffset(44, 44)
		iconBox.BackgroundColor3 = rgb(40, 46, 62)
		iconBox.BorderSizePixel = 0
		iconBox.ZIndex = 7
		iconBox.Parent = row
		addCorner(iconBox, 8)
		addStroke(iconBox, 1.8, rarityColor:Lerp(rgb(28, 32, 46), 0.25), true)

		buildOrbViewport(iconBox, data.ZoneIndex, data.MeteorId, data.Orb:GetAttribute("CoreType") :: string?)

		-- Center: Orb Name (rarity color) + sleek candy Progress Bar
		local infoCol = Instance.new("Frame")
		infoCol.Name = "Info"
		infoCol.Position = UDim2.new(0, 56, 0, 6)
		infoCol.Size = UDim2.new(1, -128, 1, -12)
		infoCol.BackgroundTransparency = 1
		infoCol.BorderSizePixel = 0
		infoCol.ZIndex = 8
		infoCol.Parent = row

		local isMagicOrb = data.Orb:GetAttribute("CoreType") == "MagicOrb"
		local nameLbl = Instance.new("TextLabel")
		nameLbl.Name = "OrbNameLabel"
		nameLbl.Position = UDim2.fromScale(0, 0)
		nameLbl.Size = UDim2.fromScale(1, 0.54)
		nameLbl.BackgroundTransparency = 1
		nameLbl.Font = Enum.Font.FredokaOne
		nameLbl.Text = if isMagicOrb then "✨ Magic Orb" else (data.Rarity .. " Orb")
		nameLbl.TextColor3 = rarityColor:Lerp(Color3.new(1, 1, 1), 0.18)
		nameLbl.TextScaled = true
		nameLbl.TextXAlignment = Enum.TextXAlignment.Left
		nameLbl.ZIndex = 8
		nameLbl.Parent = infoCol
		addStroke(nameLbl, 2.4, rgb(12, 14, 20), false)

		local nameLimit = Instance.new("UITextSizeConstraint")
		nameLimit.MaxTextSize = 16
		nameLimit.MinTextSize = 10
		nameLimit.Parent = nameLbl

		local barTrack = Instance.new("Frame")
		barTrack.Name = "ProgressTrack"
		barTrack.AnchorPoint = Vector2.new(0, 1)
		barTrack.Position = UDim2.new(0, 0, 1, -2)
		barTrack.Size = UDim2.new(1, 0, 0, 12)
		barTrack.BackgroundColor3 = rgb(30, 34, 46)
		barTrack.BorderSizePixel = 0
		barTrack.ClipsDescendants = true
		barTrack.ZIndex = 8
		barTrack.Parent = infoCol
		addCorner(barTrack, 6)
		addStroke(barTrack, 1.6, rgb(16, 18, 26), true)

		local fillBar = Instance.new("Frame")
		fillBar.Name = "ProgressFill"
		fillBar.Position = UDim2.fromOffset(0, 0)
		fillBar.Size = UDim2.fromScale(0.1, 1)
		fillBar.BackgroundColor3 = Color3.new(1, 1, 1)
		fillBar.BorderSizePixel = 0
		fillBar.ZIndex = 9
		fillBar.Parent = barTrack
		addCorner(fillBar, 6)
		local fillGrad = addGradient(
			fillBar,
			rarityColor:Lerp(Color3.new(1, 1, 1), 0.28),
			rarityColor,
			90
		)
		addGloss(fillBar, 4, 0.70)

		-- Right: Live Countdown ("01:12" yellow or "READY!" bright green)
		local timeLbl = Instance.new("TextLabel")
		timeLbl.Name = "TimerLabel"
		timeLbl.AnchorPoint = Vector2.new(1, 0.5)
		timeLbl.Position = UDim2.new(1, -8, 0.5, 0)
		timeLbl.Size = UDim2.fromOffset(62, 30)
		timeLbl.BackgroundTransparency = 1
		timeLbl.Font = Enum.Font.FredokaOne
		timeLbl.Text = "00:00"
		timeLbl.TextColor3 = rgb(255, 224, 72)
		timeLbl.TextScaled = true
		timeLbl.TextXAlignment = Enum.TextXAlignment.Right
		timeLbl.ZIndex = 8
		timeLbl.Parent = row
		addStroke(timeLbl, 2.6, rgb(12, 14, 20), false)

		local timeLimit = Instance.new("UITextSizeConstraint")
		timeLimit.MaxTextSize = 16
		timeLimit.MinTextSize = 10
		timeLimit.Parent = timeLbl

		local conns: { RBXScriptConnection } = {}
		local handle: GrowingOrbRowHandle = {
			Orb = data.Orb,
			Duration = data.Duration,
			RarityColor = rarityColor,
			FillBar = fillBar,
			FillGradient = fillGrad,
			TimeLabel = timeLbl,
			LastRemaining = data.Remaining,
			LastSyncClock = os.clock(),
			State = data.State,
			LastText = "",
			WasReady = false,
			Conns = conns,
		}

		table.insert(
			conns,
			data.Orb:GetAttributeChangedSignal("RemainingTime"):Connect(function()
				local r = data.Orb:GetAttribute("RemainingTime")
				if type(r) == "number" then
					handle.LastRemaining = math.clamp(r, 0, handle.Duration)
					handle.LastSyncClock = os.clock()
				end
			end)
		)
		table.insert(
			conns,
			data.Orb:GetAttributeChangedSignal("State"):Connect(function()
				local s = data.Orb:GetAttribute("State")
				if type(s) == "string" then
					handle.State = s
				end
				applyOrbHandleDisplay(handle, os.clock())
			end)
		)

		applyOrbHandleDisplay(handle, os.clock())
		return row, handle
	end

	local function rebuildOrbsList()
		clearOrbRowHandles()
		for _, child in orbsShell.ScrollFrame:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end

		local orbItems = collectGrowingOrbs()
		orbsShell.EmptyLabel.Visible = (#orbItems == 0)

		for idx, item in orbItems do
			local row, handle = createGrowingOrbRow(item, idx)
			row.Parent = orbsShell.ScrollFrame
			table.insert(orbRowHandles, handle)
		end
	end

	local function queueOrbsRefresh()
		if orbsRefreshQueued then
			return
		end
		orbsRefreshQueued = true
		task.defer(function()
			orbsRefreshQueued = false
			rebuildOrbsList()
		end)
	end

	-- Smooth live timer & progress bar tick while "Growing Orbs" panel is open
	local lastTickClock = 0
	RunService.Heartbeat:Connect(function()
		if activePanel ~= "Orbs" or #orbRowHandles == 0 then
			return
		end
		local now = os.clock()
		if now - lastTickClock < 0.1 then
			return
		end
		lastTickClock = now
		updateGrowingOrbRowsLive()
	end)

	-- =========================================================================
	-- I) Bind to Owned Plot's ActiveGoobers & IncubatingOrbs Folders
	-- =========================================================================
	local function disconnectList(list: { RBXScriptConnection })
		for _, conn in list do
			conn:Disconnect()
		end
		table.clear(list)
	end

	local function bindActiveFolder(folder: Instance)
		disconnectList(activeFolderConns)
		table.insert(activeFolderConns, folder.ChildAdded:Connect(queueGobblersRefresh))
		table.insert(activeFolderConns, folder.ChildRemoved:Connect(queueGobblersRefresh))
		queueGobblersRefresh()
	end

	local function bindOrbsFolder(folder: Instance)
		disconnectList(orbsFolderConns)
		table.insert(orbsFolderConns, folder.ChildAdded:Connect(queueOrbsRefresh))
		table.insert(orbsFolderConns, folder.ChildRemoved:Connect(queueOrbsRefresh))
		queueOrbsRefresh()
	end

	local function setOwnedPlot(plot: Model?)
		if ownedPlot == plot then
			return
		end
		disconnectList(plotWatchConns)
		disconnectList(activeFolderConns)
		disconnectList(orbsFolderConns)
		ownedPlot = plot
		if plot then
			local activeFolder = plot:FindFirstChild("ActiveGoobers")
			if activeFolder then
				bindActiveFolder(activeFolder)
			end
			local orbsFolder = plot:FindFirstChild("IncubatingOrbs")
			if orbsFolder then
				bindOrbsFolder(orbsFolder)
			end
			table.insert(plotWatchConns, plot.ChildAdded:Connect(function(child)
				if child.Name == "ActiveGoobers" then
					bindActiveFolder(child)
				elseif child.Name == "IncubatingOrbs" then
					bindOrbsFolder(child)
				end
			end))
		end
		queueGobblersRefresh()
		queueOrbsRefresh()
	end

	local function bindPlot(plot: Instance)
		if not plot:IsA("Model") then
			return
		end
		local function checkOwner()
			if plot:GetAttribute("OwnerUserId") == player.UserId then
				setOwnedPlot(plot)
			elseif ownedPlot == plot then
				setOwnedPlot(nil)
			end
		end
		plot:GetAttributeChangedSignal("OwnerUserId"):Connect(checkOwner)
		plot:GetAttributeChangedSignal("BaseLevel"):Connect(function()
			if ownedPlot == plot then
				refreshHeader(lastActiveCount)
			end
		end)
		checkOwner()
	end

	task.spawn(function()
		local plotsFolder = workspace:WaitForChild("PlotSpawns")
		plotsFolder.ChildAdded:Connect(bindPlot)
		for _, child in plotsFolder:GetChildren() do
			bindPlot(child)
		end
	end)

	-- Watch Cash, BaseLevel, MaxGobblers
	task.spawn(function()
		local leaderstats = player:WaitForChild("leaderstats", 30)
		if not leaderstats then
			return
		end
		local cash = leaderstats:WaitForChild("Cash", 30)
		if cash and cash:IsA("NumberValue") then
			cashValue = cash
			cash.Changed:Connect(function()
				refreshHeader(lastActiveCount)
			end)
			refreshHeader(lastActiveCount)
		end
	end)

	player:GetAttributeChangedSignal("BaseLevel"):Connect(function()
		refreshHeader(lastActiveCount)
	end)
	player:GetAttributeChangedSignal("MaxGobblers"):Connect(function()
		refreshHeader(lastActiveCount)
	end)

	refreshHeader(0)
	rebuildOrbsList()
end

return ActiveGobblersHud
