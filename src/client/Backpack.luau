--!strict
-- Custom clean Backpack (Inventory):
--   * Round dark top-left button with a pure-UI white backpack icon (next to Roblox's menu / chat icons).
--   * Click it (or press B / `) to open a centered, semi-transparent inventory window.
--   * Tabs: Gobblers / Orbs. Live "search" filter. Items sorted best-first.
--   * Clicking a tile holds that Gobbler / Orb in front of the character (same path as the hotbar).
-- Zero external assets: only Frame / UICorner / UIStroke / UIGradient / ViewportFrame / FredokaOne.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MeteorConfig = require(Shared:WaitForChild("MeteorConfig"))
local CoreVisuals = require(Shared:WaitForChild("CoreVisuals"))
local GooberConfig = require(Shared:WaitForChild("GooberConfig"))
local InventoryConfig = require(Shared:WaitForChild("InventoryConfig"))
local PotionConfig = require(Shared:WaitForChild("PotionConfig"))
local PickaxeBar = require(script.Parent.PickaxeBar)
local UISounds = require(script.Parent.UISounds)

type Tab = "Gobblers" | "Orbs" | "Items"

type BagItem = {
	Id: string,
	ItemKind: string,
	ZoneIndex: number,
	MeteorId: number,
	MeteorType: string,
	Rarity: MeteorConfig.Rarity,
	Name: string?,
	CashPerSec: number?,
	WeightKg: number?,
}

type Tile = {
	Frame: Frame,
	Stroke: UIStroke,
	Item: BagItem,
	HasViewport: boolean,
}

local Backpack = {}

local WINDOW_BG = Color3.fromRGB(27, 32, 40) -- #1B2028
local BUTTON_BG = Color3.fromRGB(26, 26, 26) -- #1A1A1A
local TILE_BG = Color3.fromRGB(14, 17, 22)
local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)

local function corner(parent: Instance, px: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, px)
	c.Parent = parent
end

local function stroke(parent: Instance, thickness: number, color: Color3, transparency: number?): UIStroke
	local s = Instance.new("UIStroke")
	s.Thickness = thickness
	s.Color = color
	s.Transparency = transparency or 0
	s.LineJoinMode = Enum.LineJoinMode.Round
	s.Parent = parent
	return s
end

local function textStroke(parent: Instance, thickness: number)
	local s = Instance.new("UIStroke")
	s.Thickness = thickness
	s.Color = BLACK
	s.LineJoinMode = Enum.LineJoinMode.Round
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	s.Parent = parent
end

local function newLabel(parent: Instance, name: string, text: string, size: number): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.FredokaOne
	l.Text = text
	l.TextSize = size
	l.TextColor3 = WHITE
	l.Parent = parent
	return l
end

local function colorHex(c: Color3): string
	return string.format("#%02X%02X%02X", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
end

local function frame(parent: Instance, name: string, size: UDim2, pos: UDim2, color: Color3, transparency: number?): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.Size = size
	f.Position = pos
	f.BackgroundColor3 = color
	f.BackgroundTransparency = transparency or 0
	f.BorderSizePixel = 0
	f.Active = false
	f.Parent = parent
	return f
end

-- Clean white backpack built from simple rounded shapes (no assets).
local function buildBackpackIcon(parent: Instance)
	local holder = frame(parent, "BackpackIcon", UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.5, 0.52), WHITE, 1)
	holder.AnchorPoint = Vector2.new(0.5, 0.5)

	-- top handle (white ring)
	local handle = frame(holder, "Handle", UDim2.fromScale(0.34, 0.26), UDim2.fromScale(0.5, 0.06), WHITE, 1)
	handle.AnchorPoint = Vector2.new(0.5, 0)
	corner(handle, 99)
	stroke(handle, 2, WHITE)

	-- body
	local body = frame(holder, "Body", UDim2.fromScale(0.78, 0.74), UDim2.fromScale(0.5, 0.2), WHITE)
	body.AnchorPoint = Vector2.new(0.5, 0)
	corner(body, 7)

	-- front pocket (dark cut-out look)
	local pocket = frame(body, "Pocket", UDim2.fromScale(0.62, 0.34), UDim2.fromScale(0.5, 0.58), BUTTON_BG, 0.15)
	pocket.AnchorPoint = Vector2.new(0.5, 0)
	corner(pocket, 4)

	-- flap line
	local flap = frame(body, "Flap", UDim2.fromScale(0.62, 0.07), UDim2.fromScale(0.5, 0.3), BUTTON_BG, 0.15)
	flap.AnchorPoint = Vector2.new(0.5, 0)
	corner(flap, 3)
end

local function buildOrbIcon(parent: Instance, sizePx: number)
	local orb = frame(parent, "OrbIcon", UDim2.fromOffset(sizePx, sizePx), UDim2.fromScale(0.5, 0.4), WHITE)
	orb.AnchorPoint = Vector2.new(0.5, 0.5)
	corner(orb, 99)
	stroke(orb, 2, BLACK)
	local g = Instance.new("UIGradient")
	g.Rotation = 135
	g.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(164, 252, 255)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(76, 178, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(176, 82, 255)),
	})
	g.Parent = orb
	local shine = frame(orb, "Shine", UDim2.fromScale(0.28, 0.28), UDim2.fromScale(0.2, 0.18), WHITE, 0.35)
	corner(shine, 99)
end

-- Pure-UI candy potion flask icon (used for Items tab & stacked potion tiles)
local function buildPotionIcon(parent: Instance, liquidColor: Color3, baseZ: number)
	local dark = Color3.fromRGB(14, 14, 22)
	local holder = frame(parent, "PotionIcon", UDim2.fromScale(0.84, 0.92), UDim2.fromScale(0.5, 0.5), WHITE, 1)
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Rotation = -8
	holder.ZIndex = baseZ

	local cork = frame(holder, "Cork", UDim2.fromScale(0.32, 0.16), UDim2.fromScale(0.5, 0.02), Color3.fromRGB(212, 146, 82))
	cork.AnchorPoint = Vector2.new(0.5, 0)
	cork.ZIndex = baseZ + 1
	corner(cork, 4)
	stroke(cork, 1.8, dark).ApplyStrokeMode = Enum.ApplyStrokeMode.Border

	local neck = frame(holder, "Neck", UDim2.fromScale(0.42, 0.16), UDim2.fromScale(0.5, 0.16), Color3.fromRGB(230, 246, 255))
	neck.AnchorPoint = Vector2.new(0.5, 0)
	neck.ZIndex = baseZ + 2
	corner(neck, 4)
	stroke(neck, 1.8, dark).ApplyStrokeMode = Enum.ApplyStrokeMode.Border

	local bulb = frame(holder, "Bulb", UDim2.fromScale(0.92, 0.70), UDim2.fromScale(0.5, 0.98), liquidColor)
	bulb.AnchorPoint = Vector2.new(0.5, 1)
	bulb.ClipsDescendants = true
	bulb.ZIndex = baseZ + 1
	corner(bulb, 99)
	stroke(bulb, 2.2, dark).ApplyStrokeMode = Enum.ApplyStrokeMode.Border

	local g = Instance.new("UIGradient")
	g.Rotation = 90
	g.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, liquidColor:Lerp(WHITE, 0.30)),
		ColorSequenceKeypoint.new(1, liquidColor:Lerp(Color3.fromRGB(18, 16, 32), 0.25)),
	})
	g.Parent = bulb

	local shine = frame(bulb, "Shine", UDim2.fromScale(0.24, 0.34), UDim2.fromScale(0.18, 0.18), WHITE, 0.32)
	shine.Rotation = 18
	shine.ZIndex = baseZ + 3
	corner(shine, 99)
end

local function buildCoreViewport(parent: Instance, item: BagItem)
	local viewport = Instance.new("ViewportFrame")
	viewport.Name = "OrbViewport"
	viewport.AnchorPoint = Vector2.new(0.5, 0)
	viewport.Position = UDim2.fromScale(0.5, 0.04)
	viewport.Size = UDim2.fromScale(0.9, 0.58)
	viewport.BackgroundTransparency = 1
	viewport.Active = false
	viewport.Ambient = Color3.fromRGB(228, 232, 244)
	viewport.LightColor = Color3.fromRGB(255, 252, 245)
	viewport.LightDirection = Vector3.new(-1, -1.1, -0.7)
	viewport.ZIndex = 2
	viewport.Parent = parent

	local camera = Instance.new("Camera")
	camera.FieldOfView = 36
	camera.Parent = viewport
	viewport.CurrentCamera = camera

	local model = CoreVisuals.BuildCore(item.ZoneIndex, item.MeteorId, 1, false, item.MeteorType)
	if model then
		model.Parent = viewport
		local bbCFrame, bbSize = model:GetBoundingBox()
		local centerOffset = model:GetPivot():ToObjectSpace(bbCFrame).Position
		model:PivotTo(CFrame.Angles(math.rad(-14), math.rad(28), 0) * CFrame.new(-centerOffset))
		local radius = math.max(0.8, bbSize.Magnitude * 0.5)
		local camDist = (radius / math.sin(math.rad(18))) * 0.84
		camera.CFrame = CFrame.lookAt(Vector3.new(0, camDist * 0.22, camDist), Vector3.new(0, 0, 0))
	end
end

local function buildGooberViewport(parent: Instance, item: BagItem)
	local viewport = Instance.new("ViewportFrame")
	viewport.Name = "GobblerViewport"
	viewport.AnchorPoint = Vector2.new(0.5, 0)
	viewport.Position = UDim2.fromScale(0.5, 0.04)
	viewport.Size = UDim2.fromScale(0.9, 0.58)
	viewport.BackgroundTransparency = 1
	viewport.Active = false
	viewport.Ambient = Color3.fromRGB(234, 238, 248)
	viewport.LightColor = Color3.fromRGB(255, 252, 245)
	viewport.LightDirection = Vector3.new(-0.8, -1.0, 0.9)
	viewport.ZIndex = 2
	viewport.Parent = parent

	local camera = Instance.new("Camera")
	camera.FieldOfView = 36
	camera.Parent = viewport
	viewport.CurrentCamera = camera

	local model = GooberConfig.BuildGoober(item.ZoneIndex, item.MeteorId, 1, false, item.MeteorType)
	model.Parent = viewport
	local bbCFrame, bbSize = model:GetBoundingBox()
	local centerOffset = model:GetPivot():ToObjectSpace(bbCFrame).Position
	model:PivotTo(CFrame.Angles(math.rad(-6), math.rad(18), 0) * CFrame.new(-centerOffset))
	local radius = math.max(0.85, bbSize.Magnitude * 0.5)
	local camDist = (radius / math.sin(math.rad(18))) * 0.86
	camera.CFrame = CFrame.lookAt(Vector3.new(0, camDist * 0.16, -camDist), Vector3.new(0, 0, 0))
end

local function itemName(item: BagItem): string
	local base = item.Name or GooberConfig.GetDisplayName(item.ZoneIndex, item.MeteorId, item.MeteorType)
	if item.ItemKind == "Goober" then
		return (base:gsub("Goober", "Gobbler"))
	end
	if string.find(base, "Orb", 1, true) then
		return base
	end
	local orbName, n = base:gsub("Gobbler", "Orb")
	if n == 0 then
		orbName, n = base:gsub("Goober", "Orb")
	end
	if n == 0 then
		orbName = base .. " Orb"
	end
	return orbName
end

function Backpack.Init()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local inventoryUpdatedRemote = remotes:WaitForChild("InventoryUpdated") :: RemoteEvent
	local requestInventoryRemote = remotes:WaitForChild("RequestInventory") :: RemoteEvent
	local requestPotionInventoryRemote = remotes:WaitForChild("RequestPotionInventory") :: RemoteEvent
	local potionInventorySyncRemote = remotes:WaitForChild("PotionInventorySync") :: RemoteEvent
	local usePotionRemote = remotes:WaitForChild("UsePotion") :: RemoteEvent
	local potionUseResultRemote = remotes:WaitForChild("PotionUseResult") :: RemoteEvent

	-- Replace Roblox's default backpack with ours
	task.spawn(function()
		for _ = 1, 15 do
			local ok = pcall(function()
				StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
			end)
			if ok then
				break
			end
			task.wait(0.2)
		end
	end)

	local gui = Instance.new("ScreenGui")
	gui.Name = "BackpackGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 20
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	-- ===================== Top-left button =====================
	-- Separate Topbar-safe ScreenGui: the button lands 8px right of Roblox's chat/mic bar, vertically centered.
	local topbarGui = Instance.new("ScreenGui")
	topbarGui.Name = "BackpackTopbarGui"
	topbarGui.ScreenInsets = Enum.ScreenInsets.TopbarSafeInsets
	topbarGui.ResetOnSpawn = false
	topbarGui.DisplayOrder = 10
	topbarGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	topbarGui.Parent = playerGui

	local button = Instance.new("TextButton")
	button.Name = "BackpackButton"
	button.Size = UDim2.fromOffset(44, 44)
	button.AnchorPoint = Vector2.new(0, 0.5)
	button.Position = UDim2.new(0, 8, 0.5, 0)
	button.BackgroundColor3 = BUTTON_BG
	button.BackgroundTransparency = 0.25
	button.BorderSizePixel = 0
	button.AutoButtonColor = false
	button.Text = ""
	button.Parent = topbarGui
	local btnCorner = Instance.new("UICorner")
	btnCorner.CornerRadius = UDim.new(1, 0)
	btnCorner.Parent = button
	buildBackpackIcon(button)

	local btnScale = Instance.new("UIScale")
	btnScale.Parent = button
	button.MouseEnter:Connect(function()
		UISounds.PlayHover()
		TweenService:Create(btnScale, TweenInfo.new(0.1), { Scale = 1.08 }):Play()
		button.BackgroundTransparency = 0.12
	end)
	button.MouseLeave:Connect(function()
		TweenService:Create(btnScale, TweenInfo.new(0.1), { Scale = 1 }):Play()
		button.BackgroundTransparency = 0.25
	end)

	-- ===================== Window =====================
	local window = Instance.new("Frame")
	window.Name = "BackpackWindow"
	window.AnchorPoint = Vector2.new(0.5, 0.5)
	window.Position = UDim2.fromScale(0.5, 0.5)
	window.Size = UDim2.fromOffset(780, 480)
	window.BackgroundColor3 = WINDOW_BG
	window.BackgroundTransparency = 0.22
	window.BorderSizePixel = 0
	window.Visible = false
	window.Parent = gui
	corner(window, 14)
	stroke(window, 1.5, WHITE, 0.7)

	local windowScale = Instance.new("UIScale")
	windowScale.Parent = window

	-- Header
	local title = newLabel(window, "Title", "All Items", 30)
	title.Position = UDim2.fromOffset(18, 10)
	title.Size = UDim2.fromOffset(300, 34)
	title.TextXAlignment = Enum.TextXAlignment.Left
	textStroke(title, 2.5)

	local counter = newLabel(window, "Counter", "Gobblers: 0/250", 18)
	counter.Position = UDim2.fromOffset(18, 44)
	counter.Size = UDim2.fromOffset(300, 22)
	counter.TextXAlignment = Enum.TextXAlignment.Left
	counter.TextColor3 = Color3.fromRGB(220, 228, 240)
	textStroke(counter, 2)

	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseButton"
	closeBtn.AnchorPoint = Vector2.new(1, 0)
	closeBtn.Position = UDim2.new(1, -12, 0, 14)
	closeBtn.Size = UDim2.fromOffset(34, 34)
	closeBtn.BackgroundColor3 = BUTTON_BG
	closeBtn.BackgroundTransparency = 0.35
	closeBtn.BorderSizePixel = 0
	closeBtn.AutoButtonColor = true
	closeBtn.Font = Enum.Font.FredokaOne
	closeBtn.Text = "X"
	closeBtn.TextSize = 20
	closeBtn.TextColor3 = WHITE
	closeBtn.Parent = window
	corner(closeBtn, 8)
	stroke(closeBtn, 1.5, WHITE, 0.6)

	local searchBox = Instance.new("TextBox")
	searchBox.Name = "SearchBox"
	searchBox.AnchorPoint = Vector2.new(1, 0)
	searchBox.Position = UDim2.new(1, -54, 0, 14)
	searchBox.Size = UDim2.fromOffset(210, 34)
	searchBox.BackgroundColor3 = BUTTON_BG
	searchBox.BackgroundTransparency = 0.45
	searchBox.BorderSizePixel = 0
	searchBox.ClearTextOnFocus = false
	searchBox.Font = Enum.Font.FredokaOne
	searchBox.PlaceholderText = "search"
	searchBox.PlaceholderColor3 = Color3.fromRGB(170, 178, 190)
	searchBox.Text = ""
	searchBox.TextSize = 18
	searchBox.TextColor3 = WHITE
	searchBox.TextXAlignment = Enum.TextXAlignment.Left
	searchBox.Parent = window
	corner(searchBox, 8)
	stroke(searchBox, 1.5, WHITE, 0.6)
	local searchPad = Instance.new("UIPadding")
	searchPad.PaddingLeft = UDim.new(0, 10)
	searchPad.PaddingRight = UDim.new(0, 10)
	searchPad.Parent = searchBox

	-- Grid
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "ItemGrid"
	scroll.Position = UDim2.fromOffset(14, 76)
	scroll.Size = UDim2.new(1, -28, 1, -90)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 6
	scroll.ScrollBarImageColor3 = WHITE
	scroll.ScrollBarImageTransparency = 0.5
	scroll.CanvasSize = UDim2.fromOffset(0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.Parent = window

	local grid = Instance.new("UIGridLayout")
	grid.CellPadding = UDim2.fromOffset(8, 8)
	grid.CellSize = UDim2.fromOffset(110, 110)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = scroll

	local gridPad = Instance.new("UIPadding")
	gridPad.PaddingTop = UDim.new(0, 4)
	gridPad.PaddingBottom = UDim.new(0, 8)
	gridPad.PaddingLeft = UDim.new(0, 2)
	gridPad.PaddingRight = UDim.new(0, 8)
	gridPad.Parent = scroll

	local emptyLabel = newLabel(window, "EmptyState", "", 20)
	emptyLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	emptyLabel.Position = UDim2.fromScale(0.5, 0.58)
	emptyLabel.Size = UDim2.fromOffset(420, 60)
	emptyLabel.TextWrapped = true
	emptyLabel.TextColor3 = Color3.fromRGB(200, 208, 220)
	emptyLabel.Visible = false
	textStroke(emptyLabel, 2)

	-- Vertical tabs protruding on the left
	local tabs: { [string]: { Button: TextButton, Stroke: UIStroke } } = {}
	local tabDefs: { { Id: Tab, Label: string } } = {
		{ Id = "Gobblers", Label = "Gobblers" },
		{ Id = "Orbs", Label = "Orbs" },
		{ Id = "Items", Label = "Items" },
	}
	for i, def in tabDefs do
		local tb = Instance.new("TextButton")
		tb.Name = def.Id .. "Tab"
		tb.Size = UDim2.fromOffset(70, 72)
		tb.Position = UDim2.fromOffset(-56, 22 + (i - 1) * 80)
		tb.BackgroundColor3 = WINDOW_BG
		tb.BackgroundTransparency = 0.18
		tb.BorderSizePixel = 0
		tb.AutoButtonColor = false
		tb.Text = ""
		tb.Parent = window
		corner(tb, 12)
		local st = stroke(tb, 3, WHITE, 1)
		st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border

		if def.Id == "Gobblers" then
			local paw = newLabel(tb, "Icon", "🐾", 30)
			paw.AnchorPoint = Vector2.new(0.5, 0.5)
			paw.Position = UDim2.fromScale(0.5, 0.36)
			paw.Size = UDim2.fromOffset(40, 36)
		elseif def.Id == "Orbs" then
			buildOrbIcon(tb, 30)
		else
			local flaskHost = frame(tb, "ItemsIconHost", UDim2.fromOffset(32, 34), UDim2.fromScale(0.5, 0.37), WHITE, 1)
			flaskHost.AnchorPoint = Vector2.new(0.5, 0.5)
			buildPotionIcon(flaskHost, Color3.fromRGB(72, 248, 96), 2)
		end
		local lbl = newLabel(tb, "Label", def.Label, 14)
		lbl.AnchorPoint = Vector2.new(0.5, 1)
		lbl.Position = UDim2.new(0.5, 0, 1, -5)
		lbl.Size = UDim2.new(1, -6, 0, 16)
		textStroke(lbl, 2)

		tabs[def.Id] = { Button = tb, Stroke = st }
	end

	-- ===================== State =====================
	local currentTab: Tab = "Gobblers"
	local isOpen = false
	local allItems: { BagItem } = {}
	local potionCounts: { [string]: number } = {
		Speed = 0,
		Strength = 0,
		Cash = 0,
	}
	for _, spec in PotionConfig.Potions do
		local attr = player:GetAttribute("PotionCount_" .. spec.Key)
		if type(attr) == "number" and attr > 0 then
			potionCounts[spec.Key] = math.floor(attr)
		end
	end
	local tiles: { Tile } = {}
	local potionTiles: { GuiObject } = {}
	local lastPotionUseAt = 0
	local dirty = true
	local searchText = ""

	local function isCarrying(): boolean
		return player:GetAttribute("CarriedRockZone") ~= nil
	end

	local function updateHighlights()
		local held = player:GetAttribute("HeldHotbarItemId")
		for _, t in tiles do
			local selected = held ~= nil and t.Item.Id == held
			t.Stroke.Color = if selected then WHITE else MeteorConfig.GetRarityColor(t.Item.Rarity)
			t.Stroke.Thickness = if selected then 3.5 else 1.5
			t.Stroke.Transparency = if selected then 0 else 0.45
		end
	end

	local function updateTabs()
		for id, t in tabs do
			local active = id == currentTab
			t.Stroke.Transparency = if active then 0 else 1
			t.Button.BackgroundTransparency = if active then 0.08 else 0.35
		end
	end

	-- Lazily creates the 3D previews only for tiles near the visible scroll window.
	local function loadVisibleViewports()
		if not isOpen then
			return
		end
		local top = scroll.CanvasPosition.Y - 160
		local bottom = scroll.CanvasPosition.Y + scroll.AbsoluteWindowSize.Y + 160
		local created = 0
		for _, t in tiles do
			if not t.HasViewport then
				local y = t.Frame.AbsolutePosition.Y - scroll.AbsolutePosition.Y + scroll.CanvasPosition.Y
				if y + t.Frame.AbsoluteSize.Y >= top and y <= bottom then
					t.HasViewport = true
					if t.Item.ItemKind == "Goober" then
						buildGooberViewport(t.Frame, t.Item)
					else
						buildCoreViewport(t.Frame, t.Item)
					end
					created += 1
					if created >= 24 then
						break
					end
				end
			end
		end
		if created >= 24 then
			task.defer(loadVisibleViewports)
		end
	end

	local PlatformUI = require(script.Parent.PlatformUI)
	local function layoutGrid()
		local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
		local narrow = vp.X < 700
		local width: number
		local height: number
		if narrow then
			width = math.clamp(vp.X - 110, 260, 700)
			height = math.clamp(vp.Y - 90, 260, 480)
			window.Position = UDim2.new(0.5, 28, 0.5, 0)
		else
			width = math.clamp(vp.X * 0.62, 560, 820)
			height = math.clamp(vp.Y * 0.68, 380, 500)
			window.Position = UDim2.fromScale(0.5, 0.5)
		end
		window.Size = UDim2.fromOffset(width, height)
		windowScale.Scale = PlatformUI.GetModalScale(width + 72, height, 0.85)

		local cols = if vp.X >= 900 then 6 elseif vp.X >= 700 then 5 else 3
		local usable = width - 28 - 2 - 8 - 6 - (cols - 1) * 8
		local cell = math.floor(usable / cols)
		grid.CellSize = UDim2.fromOffset(cell, math.floor(cell * 1.02))

		-- narrow screens: stack search under the counter-friendly smaller size
		searchBox.Size = UDim2.fromOffset(if narrow then 120 else 210, 34)
		title.TextSize = if narrow then 24 else 30
	end

	local function triggerUsePotion(potionKey: PotionConfig.PotionKey)
		if isCarrying() then
			return
		end
		local now = os.clock()
		if (now - lastPotionUseAt) < 0.18 then
			return
		end
		if (potionCounts[potionKey] or 0) <= 0 then
			UISounds.PlayError()
			return
		end
		lastPotionUseAt = now
		usePotionRemote:FireServer(potionKey)
	end

	local function rebuild()
		for _, t in tiles do
			t.Frame:Destroy()
		end
		table.clear(tiles)
		for _, pTile in potionTiles do
			pTile:Destroy()
		end
		table.clear(potionTiles)

		local query = string.lower(searchText)

		if currentTab == "Items" then
			local totalPotions = 0
			for _, spec in PotionConfig.Potions do
				totalPotions += math.max(0, math.floor(potionCounts[spec.Key] or 0))
			end
			counter.Text = string.format("Items: %d Potion%s", totalPotions, if totalPotions == 1 then "" else "s")
			counter.TextColor3 = Color3.fromRGB(220, 228, 240)

			local shown = 0
			for _, spec in PotionConfig.Potions do
				local count = math.max(0, math.floor(potionCounts[spec.Key] or 0))
				if count <= 0 then
					continue
				end
				if query ~= "" then
					local hay = string.lower(spec.DisplayName .. " " .. spec.ShortName .. " " .. spec.Key .. " potion")
					if not string.find(hay, query, 1, true) then
						continue
					end
				end

				shown += 1
				local tile = Instance.new("TextButton")
				tile.Name = "PotionTile_" .. spec.Key
				tile.LayoutOrder = shown
				tile.BackgroundColor3 = WHITE
				tile.BackgroundTransparency = 0.04
				tile.BorderSizePixel = 0
				tile.AutoButtonColor = false
				tile.ClipsDescendants = true
				tile.Text = ""
				tile.Parent = scroll
				corner(tile, 12)
				local tileStroke = stroke(tile, 2.4, Color3.fromRGB(16, 18, 28), 0)
				tileStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border

				local grad = Instance.new("UIGradient")
				grad.Rotation = 90
				grad.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, spec.ColorTop),
					ColorSequenceKeypoint.new(1, spec.ColorBot),
				})
				grad.Parent = tile

				local gloss = frame(tile, "Gloss", UDim2.new(0.92, 0, 0.28, 0), UDim2.new(0.5, 0, 0, 3), WHITE, 0.74)
				gloss.AnchorPoint = Vector2.new(0.5, 0)
				gloss.ZIndex = 2
				corner(gloss, 8)

				-- Stack count badge in top-right corner (e.g. x3, x5)
				local stackBadge = Instance.new("TextLabel")
				stackBadge.Name = "StackBadge"
				stackBadge.AnchorPoint = Vector2.new(1, 0)
				stackBadge.Position = UDim2.new(1, -5, 0, 5)
				stackBadge.Size = UDim2.fromOffset(36, 20)
				stackBadge.BackgroundColor3 = Color3.fromRGB(16, 20, 30)
				stackBadge.BackgroundTransparency = 0.18
				stackBadge.BorderSizePixel = 0
				stackBadge.Font = Enum.Font.FredokaOne
				stackBadge.Text = "x" .. tostring(count)
				stackBadge.TextColor3 = Color3.fromRGB(255, 232, 82)
				stackBadge.TextScaled = true
				stackBadge.ZIndex = 6
				stackBadge.Parent = tile
				corner(stackBadge, 7)
				stroke(stackBadge, 1.8, BLACK, 0).ApplyStrokeMode = Enum.ApplyStrokeMode.Border
				local stackPad = Instance.new("UIPadding")
				stackPad.PaddingLeft = UDim.new(0, 4)
				stackPad.PaddingRight = UDim.new(0, 4)
				stackPad.Parent = stackBadge

				-- Candy flask icon
				local iconHost = frame(tile, "FlaskHost", UDim2.fromScale(0.44, 0.44), UDim2.fromScale(0.5, 0.28), WHITE, 1)
				iconHost.AnchorPoint = Vector2.new(0.5, 0.5)
				iconHost.ZIndex = 3
				buildPotionIcon(iconHost, spec.LiquidColor, 3)

				-- Potion name
				local nameLbl = newLabel(tile, "NameLabel", spec.ShortName, 13)
				nameLbl.AnchorPoint = Vector2.new(0.5, 0.5)
				nameLbl.Position = UDim2.fromScale(0.5, 0.61)
				nameLbl.Size = UDim2.new(1, -8, 0.17, 0)
				nameLbl.TextScaled = true
				nameLbl.ZIndex = 5
				textStroke(nameLbl, 2)
				local nameC = Instance.new("UITextSizeConstraint")
				nameC.MaxTextSize = 14
				nameC.MinTextSize = 9
				nameC.Parent = nameLbl

				-- Candy "Use" button at bottom of tile
				local useBtn = Instance.new("TextButton")
				useBtn.Name = "UseButton"
				useBtn.AnchorPoint = Vector2.new(0.5, 1)
				useBtn.Position = UDim2.new(0.5, 0, 1, -5)
				useBtn.Size = UDim2.new(1, -12, 0.24, 0)
				useBtn.BackgroundColor3 = WHITE
				useBtn.BorderSizePixel = 0
				useBtn.AutoButtonColor = false
				useBtn.Font = Enum.Font.FredokaOne
				useBtn.Text = "Use"
				useBtn.TextColor3 = WHITE
				useBtn.TextScaled = true
				useBtn.ZIndex = 6
				useBtn.Parent = tile
				corner(useBtn, 7)
				stroke(useBtn, 2.0, Color3.fromRGB(14, 24, 16), 0).ApplyStrokeMode = Enum.ApplyStrokeMode.Border
				local useGrad = Instance.new("UIGradient")
				useGrad.Rotation = 90
				useGrad.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, Color3.fromRGB(108, 255, 76)),
					ColorSequenceKeypoint.new(1, Color3.fromRGB(28, 188, 36)),
				})
				useGrad.Parent = useBtn
				textStroke(useBtn, 2)
				local useC = Instance.new("UITextSizeConstraint")
				useC.MaxTextSize = 15
				useC.MinTextSize = 9
				useC.Parent = useBtn

				local potionKey = spec.Key
				tile.MouseEnter:Connect(function()
					UISounds.PlayHover()
				end)
				tile.Activated:Connect(function()
					triggerUsePotion(potionKey)
				end)
				useBtn.Activated:Connect(function()
					triggerUsePotion(potionKey)
				end)

				table.insert(potionTiles, tile)
			end

			emptyLabel.Visible = shown == 0
			if shown == 0 then
				if query ~= "" then
					emptyLabel.Text = "No items match your search."
				else
					emptyLabel.Text = "No Potions yet!\nClaim Playtime Rewards or visit the Shop."
				end
			end

			updateTabs()
			dirty = false
			task.defer(function()
				scroll.CanvasPosition = Vector2.zero
			end)
			return
		end

		local kind = if currentTab == "Gobblers" then "Goober" else "Core"
		local limit = if currentTab == "Gobblers" then InventoryConfig.MaxGobblers else InventoryConfig.MaxOrbs

		local list: { BagItem } = {}
		local total = 0
		for _, it in allItems do
			if it.ItemKind == kind and not PickaxeBar.IsItemHidden(it.Id) then
				total += 1
				table.insert(list, it)
			end
		end
		counter.Text = string.format("%s: %d/%d", currentTab, total, limit)
		counter.TextColor3 = if total >= limit then Color3.fromRGB(255, 120, 120) else Color3.fromRGB(220, 228, 240)

		-- Best first: highest $/s (Gobblers) then heaviest
		table.sort(list, function(a: BagItem, b: BagItem)
			local ca = a.CashPerSec or 0
			local cb = b.CashPerSec or 0
			if ca ~= cb then
				return ca > cb
			end
			local wa = a.WeightKg or 0
			local wb = b.WeightKg or 0
			if wa ~= wb then
				return wa > wb
			end
			return a.Id < b.Id
		end)

		local shown = 0
		for _, it in list do
			local name = itemName(it)
			if query ~= "" and not string.find(string.lower(name), query, 1, true) then
				continue
			end
			shown += 1

			local rarityColor = MeteorConfig.GetRarityColor(it.Rarity)
			local tile = Instance.new("TextButton")
			tile.Name = "Tile_" .. it.Id
			tile.LayoutOrder = shown
			tile.BackgroundColor3 = TILE_BG
			tile.BackgroundTransparency = 0.3
			tile.BorderSizePixel = 0
			tile.AutoButtonColor = false
			tile.Text = ""
			tile.Parent = scroll
			corner(tile, 10)
			local tileStroke = stroke(tile, 1.5, rarityColor, 0.45)
			tileStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border

			local weightText = GooberConfig.FormatWeightCompact(it.WeightKg or 1)
			local lbl = newLabel(tile, "NameLabel", "", 13)
			lbl.RichText = true
			lbl.Text = string.format('<font color="%s">%s</font>\n%s', colorHex(rarityColor:Lerp(WHITE, 0.35)), name, weightText)
			lbl.AnchorPoint = Vector2.new(0.5, 1)
			lbl.Position = UDim2.new(0.5, 0, 1, -3)
			lbl.Size = UDim2.new(1, -6, 0.34, 0)
			lbl.TextScaled = true
			lbl.TextWrapped = true
			lbl.TextYAlignment = Enum.TextYAlignment.Bottom
			lbl.ZIndex = 4
			textStroke(lbl, 1.8)
			local limitC = Instance.new("UITextSizeConstraint")
			limitC.MaxTextSize = 14
			limitC.MinTextSize = 8
			limitC.Parent = lbl

			local item = it
			tile.MouseEnter:Connect(function()
				UISounds.PlayHover()
			end)
			tile.Activated:Connect(function()
				if isCarrying() then
					return
				end
				UISounds.PlayClick()
				if PickaxeBar.SelectItem(item.Id) then
					Backpack.Close()
				end
			end)

			table.insert(tiles, { Frame = tile, Stroke = tileStroke, Item = it, HasViewport = false })
		end

		emptyLabel.Visible = shown == 0
		if shown == 0 then
			if query ~= "" then
				emptyLabel.Text = "No items match your search."
			elseif currentTab == "Gobblers" then
				emptyLabel.Text = "No Gobblers yet!\nHatch an Orb to get one."
			else
				emptyLabel.Text = "No Orbs yet!\nMine a meteor to find one."
			end
		end

		updateHighlights()
		updateTabs()
		dirty = false
		task.defer(function()
			scroll.CanvasPosition = Vector2.zero
			loadVisibleViewports()
		end)
	end

	local modalHandle = PlatformUI.RegisterModal({
		Name = "Backpack",
		Frame = window,
		IsOpen = function()
			return isOpen
		end,
		Close = function()
			Backpack.Close()
		end,
	})

	function Backpack.Open()
		if isCarrying() then
			return
		end
		if not isOpen then
			UISounds.PlayOpen()
		end
		isOpen = true
		layoutGrid()
		window.Visible = true
		rebuild()
		modalHandle.OnOpened()
	end

	function Backpack.Close()
		if isOpen then
			UISounds.PlayClose()
		end
		isOpen = false
		window.Visible = false
		searchBox:ReleaseFocus()
		modalHandle.OnClosed()
	end

	function Backpack.Toggle()
		if isOpen then
			Backpack.Close()
		else
			Backpack.Open()
		end
	end

	-- ===================== Wiring =====================
	button.Activated:Connect(Backpack.Toggle)
	closeBtn.MouseEnter:Connect(function()
		UISounds.PlayHover()
	end)
	closeBtn.Activated:Connect(Backpack.Close)

	for id, t in tabs do
		t.Button.MouseEnter:Connect(function()
			UISounds.PlayHover()
		end)
		t.Button.Activated:Connect(function()
			if currentTab ~= id then
				UISounds.PlayTab()
				currentTab = (id :: any) :: Tab
				rebuild()
			end
		end)
	end

	searchBox:GetPropertyChangedSignal("Text"):Connect(function()
		searchText = searchBox.Text
		if isOpen then
			rebuild()
		end
	end)

	scroll:GetPropertyChangedSignal("CanvasPosition"):Connect(loadVisibleViewports)
	grid:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(loadVisibleViewports)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then
			return
		end
		if input.KeyCode == Enum.KeyCode.B or input.KeyCode == Enum.KeyCode.Backquote then
			Backpack.Toggle()
		end
	end)

	inventoryUpdatedRemote.OnClientEvent:Connect(function(items: any)
		if type(items) == "table" then
			allItems = items :: { BagItem }
			dirty = true
			if isOpen and currentTab ~= "Items" then
				rebuild()
			end
		end
	end)

	potionInventorySyncRemote.OnClientEvent:Connect(function(counts: any)
		if type(counts) == "table" then
			for _, spec in PotionConfig.Potions do
				local raw = counts[spec.Key]
				potionCounts[spec.Key] = if type(raw) == "number" and raw > 0 then math.floor(raw) else 0
			end
			dirty = true
			if isOpen and currentTab == "Items" then
				rebuild()
			end
		end
	end)

	potionUseResultRemote.OnClientEvent:Connect(function(payload: any)
		if type(payload) ~= "table" then
			return
		end
		if payload.Success == true then
			UISounds.PlayPotionDrink()
		else
			UISounds.PlayError()
		end
	end)

	player:GetAttributeChangedSignal("HeldHotbarItemId"):Connect(updateHighlights)
	local function onCarryChanged()
		local carrying = isCarrying()
		button.Visible = not carrying
		if carrying and isOpen then
			Backpack.Close()
		end
	end
	player:GetAttributeChangedSignal("CarriedRockZone"):Connect(onCarryChanged)
	onCarryChanged()

	local cam = workspace.CurrentCamera
	if cam then
		cam:GetPropertyChangedSignal("ViewportSize"):Connect(function()
			if isOpen then
				layoutGrid()
				loadVisibleViewports()
			end
		end)
	end

	updateTabs()
	requestInventoryRemote:FireServer()
	requestPotionInventoryRemote:FireServer()
end

return Backpack
