--!strict
-- Client-side Top 100 ($/s) Global Leaderboard SurfaceGui (parented in PlayerGui and adorneed
-- to workspace.SpawnZone.GlobalLeaderboard.BoardPanel for smooth mouse-wheel/touch scrolling),
-- with cached GetUserThumbnailAsync avatars, live personal best footer, countdown, and gentle
-- 3D golden crown sway animation.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GooberConfig = require(Shared:WaitForChild("GooberConfig"))

type LeaderboardEntry = {
	rank: number,
	userId: number,
	username: string,
	income: number,
}

local GlobalLeaderboard = {}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local function addCorner(parent: Instance, radius: UDim): UICorner
	local c = Instance.new("UICorner")
	c.CornerRadius = radius
	c.Parent = parent
	return c
end

local function addTextStroke(parent: Instance, thickness: number, color: Color3?): UIStroke
	local s = Instance.new("UIStroke")
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	s.Color = color or rgb(14, 16, 22)
	s.Thickness = thickness
	s.LineJoinMode = Enum.LineJoinMode.Round
	s.Parent = parent
	return s
end

local function addBorderStroke(parent: Instance, thickness: number, color: Color3?): UIStroke
	local s = Instance.new("UIStroke")
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Color = color or rgb(14, 16, 22)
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

function GlobalLeaderboard.Init()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local leaderboardUpdatedRemote = remotes:WaitForChild("LeaderboardUpdated") :: RemoteEvent
	local requestLeaderboardRemote = remotes:WaitForChild("RequestLeaderboard") :: RemoteEvent

	-- Cache for player headshot thumbnails keyed by userId
	local thumbnailCache: { [number]: string } = {}
	local thumbnailPending: { [number]: { ImageLabel } } = {}

	local function applyAvatar(imageLabel: ImageLabel, userId: number)
		if userId <= 0 then
			return
		end

		local cached = thumbnailCache[userId]
		if cached then
			imageLabel.Image = cached
			return
		end

		local pendingList = thumbnailPending[userId]
		if pendingList then
			table.insert(pendingList, imageLabel)
			return
		end

		local list: { ImageLabel } = { imageLabel }
		thumbnailPending[userId] = list

		task.spawn(function()
			local ok, content, isReady = pcall(
				Players.GetUserThumbnailAsync,
				Players,
				userId,
				Enum.ThumbnailType.HeadShot,
				Enum.ThumbnailSize.Size100x100
			)
			local targets = thumbnailPending[userId]
			thumbnailPending[userId] = nil

			if ok and isReady and type(content) == "string" and content ~= "" then
				thumbnailCache[userId] = content
				if targets then
					for _, lbl in targets do
						if lbl.Parent then
							lbl.Image = content
						end
					end
				end
			end
		end)
	end

	-- SurfaceGui in PlayerGui (adorneed to BoardPanel) so ScrollingFrame scrolling is smooth & responsive
	local surfaceGui = Instance.new("SurfaceGui")
	surfaceGui.Name = "GlobalLeaderboardSurfaceGui"
	surfaceGui.Face = Enum.NormalId.Front
	surfaceGui.AlwaysOnTop = false
	surfaceGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	surfaceGui.PixelsPerStud = 50
	surfaceGui.Active = true
	surfaceGui.ResetOnSpawn = false
	surfaceGui.LightInfluence = 0.08
	surfaceGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	surfaceGui.Parent = playerGui

	-- Root container
	local root = Instance.new("Frame")
	root.Name = "Root"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundColor3 = rgb(24, 26, 36)
	root.BorderSizePixel = 0
	root.ClipsDescendants = true
	root.Parent = surfaceGui

	-- =========================================================================
	-- TOP HEADER BAR: Gold-orange gradient (#FFD93D -> #FF8C00) + diagonal stripes
	-- =========================================================================
	local header = Instance.new("Frame")
	header.Name = "HeaderBar"
	header.Size = UDim2.new(1, 0, 0, 114)
	header.Position = UDim2.fromOffset(0, 0)
	header.BackgroundColor3 = Color3.new(1, 1, 1)
	header.BorderSizePixel = 0
	header.ClipsDescendants = true
	header.ZIndex = 3
	header.Parent = root

	local headerGrad = Instance.new("UIGradient")
	headerGrad.Rotation = 90
	headerGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, rgb(255, 217, 61)), -- #FFD93D
		ColorSequenceKeypoint.new(1, rgb(255, 140, 0)), -- #FF8C00
	})
	headerGrad.Parent = header

	addDiagonalStripes(header, 18, 28, 58, 0.80)

	local headerTitle = Instance.new("TextLabel")
	headerTitle.Name = "Title"
	headerTitle.Size = UDim2.new(0.94, 0, 0.78, 0)
	headerTitle.Position = UDim2.new(0.03, 0, 0.09, 0)
	headerTitle.BackgroundTransparency = 1
	headerTitle.Font = Enum.Font.FredokaOne
	headerTitle.Text = "🏆 TOP 100 INCOME/s"
	headerTitle.TextColor3 = Color3.new(1, 1, 1)
	headerTitle.TextScaled = true
	headerTitle.ZIndex = 5
	headerTitle.Parent = header
	addTextStroke(headerTitle, 5.5, rgb(14, 16, 22))

	local titleConstraint = Instance.new("UITextSizeConstraint")
	titleConstraint.MaxTextSize = 54
	titleConstraint.MinTextSize = 26
	titleConstraint.Parent = headerTitle

	local headerDivider = Instance.new("Frame")
	headerDivider.Name = "HeaderDivider"
	headerDivider.AnchorPoint = Vector2.new(0, 1)
	headerDivider.Position = UDim2.fromScale(0, 1)
	headerDivider.Size = UDim2.new(1, 0, 0, 6)
	headerDivider.BackgroundColor3 = rgb(14, 16, 22)
	headerDivider.BorderSizePixel = 0
	headerDivider.ZIndex = 6
	headerDivider.Parent = header

	-- =========================================================================
	-- SCROLLABLE TOP 100 LIST (ScrollingFrame with thick gold scrollbar)
	-- =========================================================================
	local scrollFrame = Instance.new("ScrollingFrame")
	scrollFrame.Name = "LeaderboardScroll"
	scrollFrame.Position = UDim2.fromOffset(0, 114)
	scrollFrame.Size = UDim2.new(1, 0, 1, -194)
	scrollFrame.BackgroundTransparency = 1
	scrollFrame.BorderSizePixel = 0
	scrollFrame.Active = true
	scrollFrame.ScrollingEnabled = true
	scrollFrame.ScrollingDirection = Enum.ScrollingDirection.Y
	scrollFrame.ElasticBehavior = Enum.ElasticBehavior.WhenScrollable
	scrollFrame.ScrollBarThickness = 20
	scrollFrame.ScrollBarImageColor3 = rgb(255, 214, 62)
	scrollFrame.ScrollBarImageTransparency = 0
	scrollFrame.VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar
	scrollFrame.CanvasSize = UDim2.fromOffset(0, 0)
	scrollFrame.ZIndex = 3
	scrollFrame.Parent = root

	local listPad = Instance.new("UIPadding")
	listPad.PaddingLeft = UDim.new(0, 16)
	listPad.PaddingRight = UDim.new(0, 12)
	listPad.PaddingTop = UDim.new(0, 14)
	listPad.PaddingBottom = UDim.new(0, 14)
	listPad.Parent = scrollFrame

	local listLayout = Instance.new("UIListLayout")
	listLayout.FillDirection = Enum.FillDirection.Vertical
	listLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Padding = UDim.new(0, 10)
	listLayout.Parent = scrollFrame

	listLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		scrollFrame.CanvasSize = UDim2.fromOffset(0, listLayout.AbsoluteContentSize.Y + 28)
	end)

	local emptyState = Instance.new("TextLabel")
	emptyState.Name = "EmptyState"
	emptyState.AnchorPoint = Vector2.new(0.5, 0.5)
	emptyState.Position = UDim2.fromScale(0.5, 0.52)
	emptyState.Size = UDim2.new(0.86, 0, 0, 64)
	emptyState.BackgroundTransparency = 1
	emptyState.Font = Enum.Font.FredokaOne
	emptyState.Text = "Loading Top 100..."
	emptyState.TextColor3 = rgb(200, 208, 226)
	emptyState.TextScaled = true
	emptyState.ZIndex = 4
	emptyState.Parent = root
	addTextStroke(emptyState, 3.5, rgb(14, 16, 22))

	-- =========================================================================
	-- FIXED BOTTOM BAR: "Your Best: $X/s" + "Updates in Xs"
	-- =========================================================================
	local bottomBar = Instance.new("Frame")
	bottomBar.Name = "BottomBar"
	bottomBar.AnchorPoint = Vector2.new(0, 1)
	bottomBar.Position = UDim2.fromScale(0, 1)
	bottomBar.Size = UDim2.new(1, 0, 0, 80)
	bottomBar.BackgroundColor3 = rgb(18, 20, 28)
	bottomBar.BorderSizePixel = 0
	bottomBar.ZIndex = 5
	bottomBar.Parent = root

	local bottomDivider = Instance.new("Frame")
	bottomDivider.Name = "BottomDivider"
	bottomDivider.Size = UDim2.new(1, 0, 0, 5)
	bottomDivider.Position = UDim2.fromOffset(0, 0)
	bottomDivider.BackgroundColor3 = rgb(14, 16, 22)
	bottomDivider.BorderSizePixel = 0
	bottomDivider.ZIndex = 6
	bottomDivider.Parent = bottomBar

	local yourBestLbl = Instance.new("TextLabel")
	yourBestLbl.Name = "YourBest"
	yourBestLbl.Position = UDim2.new(0, 18, 0, 8)
	yourBestLbl.Size = UDim2.new(0.58, -18, 1, -12)
	yourBestLbl.BackgroundTransparency = 1
	yourBestLbl.Font = Enum.Font.FredokaOne
	yourBestLbl.RichText = true
	yourBestLbl.Text = 'Your Best: <font color="#56FF70">$0/s</font>'
	yourBestLbl.TextColor3 = Color3.new(1, 1, 1)
	yourBestLbl.TextScaled = true
	yourBestLbl.TextXAlignment = Enum.TextXAlignment.Left
	yourBestLbl.ZIndex = 6
	yourBestLbl.Parent = bottomBar
	addTextStroke(yourBestLbl, 3.2, rgb(14, 16, 22))

	local yourBestConstraint = Instance.new("UITextSizeConstraint")
	yourBestConstraint.MaxTextSize = 30
	yourBestConstraint.MinTextSize = 16
	yourBestConstraint.Parent = yourBestLbl

	local updateLbl = Instance.new("TextLabel")
	updateLbl.Name = "UpdateCountdown"
	updateLbl.AnchorPoint = Vector2.new(1, 0)
	updateLbl.Position = UDim2.new(1, -18, 0, 8)
	updateLbl.Size = UDim2.new(0.40, -18, 1, -12)
	updateLbl.BackgroundTransparency = 1
	updateLbl.Font = Enum.Font.FredokaOne
	updateLbl.Text = "Updates every 60s"
	updateLbl.TextColor3 = rgb(255, 224, 102)
	updateLbl.TextScaled = true
	updateLbl.TextXAlignment = Enum.TextXAlignment.Right
	updateLbl.ZIndex = 6
	updateLbl.Parent = bottomBar
	addTextStroke(updateLbl, 3.0, rgb(14, 16, 22))

	local updateConstraint = Instance.new("UITextSizeConstraint")
	updateConstraint.MaxTextSize = 26
	updateConstraint.MinTextSize = 14
	updateConstraint.Parent = updateLbl

	-- =========================================================================
	-- ROW BUILDER & REFRESH LOGIC
	-- =========================================================================
	local currentRows: { Frame } = {}
	local nextUpdateAt = os.clock() + 60

	local function updateYourBestLabel()
		local bestAttr = player:GetAttribute("BestCashPerSec")
		local liveAttr = player:GetAttribute("CashPerSec")
		local bestVal = if type(bestAttr) == "number" then math.floor(bestAttr) else 0
		local liveVal = if type(liveAttr) == "number" then math.floor(liveAttr) else 0
		local shown = math.max(bestVal, liveVal)
		yourBestLbl.Text = string.format('Your Best: <font color="#56FF70">%s</font>', GooberConfig.FormatCashPerSec(shown))
	end

	player:GetAttributeChangedSignal("BestCashPerSec"):Connect(updateYourBestLabel)
	player:GetAttributeChangedSignal("CashPerSec"):Connect(updateYourBestLabel)
	updateYourBestLabel()

	local function createRow(entry: LeaderboardEntry): Frame
		local rank = entry.rank
		local isLocal = entry.userId == player.UserId

		local row = Instance.new("Frame")
		row.Name = "Row_" .. tostring(rank)
		row.LayoutOrder = rank
		row.Size = UDim2.new(1, 0, 0, 76)
		row.BorderSizePixel = 0
		row.ZIndex = 4
		addCorner(row, UDim.new(0, 14))

		local strokeColor = if isLocal then rgb(76, 240, 255) else rgb(14, 16, 22)
		local strokeThick = if isLocal then 4.5 else 4.0
		addBorderStroke(row, strokeThick, strokeColor)

		local badgeColor: Color3
		local rankText: string
		if rank == 1 then
			row.BackgroundColor3 = Color3.new(1, 1, 1)
			local g = Instance.new("UIGradient")
			g.Rotation = 0
			g.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(255, 222, 74)),
				ColorSequenceKeypoint.new(1, rgb(232, 152, 20)),
			})
			g.Parent = row
			badgeColor = rgb(255, 184, 16)
			rankText = "👑 #1"
		elseif rank == 2 then
			row.BackgroundColor3 = Color3.new(1, 1, 1)
			local g = Instance.new("UIGradient")
			g.Rotation = 0
			g.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(216, 226, 242)),
				ColorSequenceKeypoint.new(1, rgb(148, 162, 188)),
			})
			g.Parent = row
			badgeColor = rgb(164, 178, 204)
			rankText = "🥈 #2"
		elseif rank == 3 then
			row.BackgroundColor3 = Color3.new(1, 1, 1)
			local g = Instance.new("UIGradient")
			g.Rotation = 0
			g.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(232, 154, 88)),
				ColorSequenceKeypoint.new(1, rgb(174, 96, 42)),
			})
			g.Parent = row
			badgeColor = rgb(198, 114, 48)
			rankText = "🥉 #3"
		else
			row.BackgroundColor3 = rgb(34, 37, 46) -- #22252E
			badgeColor = rgb(48, 52, 66)
			rankText = "#" .. tostring(rank)
		end

		-- 1. Rank badge
		local badge = Instance.new("Frame")
		badge.Name = "RankBadge"
		badge.Position = UDim2.new(0, 10, 0.5, -27)
		badge.Size = UDim2.fromOffset(108, 54)
		badge.BackgroundColor3 = badgeColor
		badge.BorderSizePixel = 0
		badge.ZIndex = 5
		badge.Parent = row
		addCorner(badge, UDim.new(0, 11))
		addBorderStroke(badge, 3, rgb(14, 16, 22))

		local rankLbl = Instance.new("TextLabel")
		rankLbl.Name = "RankText"
		rankLbl.Size = UDim2.new(0.90, 0, 0.84, 0)
		rankLbl.Position = UDim2.new(0.05, 0, 0.08, 0)
		rankLbl.BackgroundTransparency = 1
		rankLbl.Font = Enum.Font.FredokaOne
		rankLbl.Text = rankText
		rankLbl.TextColor3 = Color3.new(1, 1, 1)
		rankLbl.TextScaled = true
		rankLbl.ZIndex = 6
		rankLbl.Parent = badge
		addTextStroke(rankLbl, 3, rgb(14, 16, 22))

		local rankConstraint = Instance.new("UITextSizeConstraint")
		rankConstraint.MaxTextSize = 30
		rankConstraint.MinTextSize = 16
		rankConstraint.Parent = rankLbl

		-- 2. Circular player avatar headshot
		local avatarFrame = Instance.new("Frame")
		avatarFrame.Name = "AvatarFrame"
		avatarFrame.Position = UDim2.new(0, 128, 0.5, -28)
		avatarFrame.Size = UDim2.fromOffset(56, 56)
		avatarFrame.BackgroundColor3 = rgb(44, 48, 64)
		avatarFrame.BorderSizePixel = 0
		avatarFrame.ZIndex = 5
		avatarFrame.Parent = row
		addCorner(avatarFrame, UDim.new(1, 0))
		addBorderStroke(avatarFrame, 3, rgb(14, 16, 22))

		local avatarImg = Instance.new("ImageLabel")
		avatarImg.Name = "AvatarImage"
		avatarImg.Size = UDim2.fromScale(1, 1)
		avatarImg.BackgroundTransparency = 1
		avatarImg.Image = ""
		avatarImg.ScaleType = Enum.ScaleType.Crop
		avatarImg.ZIndex = 6
		avatarImg.Parent = avatarFrame
		addCorner(avatarImg, UDim.new(1, 0))

		applyAvatar(avatarImg, entry.userId)

		-- 3. Player username
		local nameLbl = Instance.new("TextLabel")
		nameLbl.Name = "Username"
		nameLbl.Position = UDim2.new(0, 196, 0, 0)
		nameLbl.Size = UDim2.new(1, -396, 1, 0)
		nameLbl.BackgroundTransparency = 1
		nameLbl.Font = Enum.Font.FredokaOne
		nameLbl.Text = entry.username
		nameLbl.TextColor3 = Color3.new(1, 1, 1)
		nameLbl.TextSize = 30
		nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
		nameLbl.TextXAlignment = Enum.TextXAlignment.Left
		nameLbl.ZIndex = 5
		nameLbl.Parent = row
		addTextStroke(nameLbl, 3.2, rgb(14, 16, 22))

		-- 4. Income per second ($/s)
		local incomeLbl = Instance.new("TextLabel")
		incomeLbl.Name = "Income"
		incomeLbl.AnchorPoint = Vector2.new(1, 0.5)
		incomeLbl.Position = UDim2.new(1, -14, 0.5, 0)
		incomeLbl.Size = UDim2.fromOffset(182, 54)
		incomeLbl.BackgroundTransparency = 1
		incomeLbl.Font = Enum.Font.FredokaOne
		incomeLbl.Text = GooberConfig.FormatCashPerSec(entry.income)
		incomeLbl.TextColor3 = rgb(86, 255, 112)
		incomeLbl.TextScaled = true
		incomeLbl.TextXAlignment = Enum.TextXAlignment.Right
		incomeLbl.ZIndex = 5
		incomeLbl.Parent = row
		addTextStroke(incomeLbl, 3.5, rgb(14, 16, 22))

		local incomeConstraint = Instance.new("UITextSizeConstraint")
		incomeConstraint.MaxTextSize = 34
		incomeConstraint.MinTextSize = 18
		incomeConstraint.Parent = incomeLbl

		return row
	end

	local function renderEntries(entries: { LeaderboardEntry })
		for _, oldRow in currentRows do
			if oldRow.Parent then
				oldRow:Destroy()
			end
		end
		table.clear(currentRows)

		if #entries == 0 then
			emptyState.Text = "No players ranked yet!"
			emptyState.Visible = true
			scrollFrame.CanvasSize = UDim2.fromOffset(0, 0)
			return
		end

		emptyState.Visible = false
		for _, entry in entries do
			local row = createRow(entry)
			row.Parent = scrollFrame
			table.insert(currentRows, row)
		end

		scrollFrame.CanvasSize = UDim2.fromOffset(0, listLayout.AbsoluteContentSize.Y + 28)
	end

	leaderboardUpdatedRemote.OnClientEvent:Connect(function(rawEntries: any, secondsUntilNext: any)
		if type(secondsUntilNext) == "number" and secondsUntilNext > 0 then
			nextUpdateAt = os.clock() + secondsUntilNext
		else
			nextUpdateAt = os.clock() + 60
		end

		if type(rawEntries) ~= "table" then
			return
		end
		renderEntries(rawEntries :: { LeaderboardEntry })
		updateYourBestLabel()
	end)

	-- Request initial snapshot so late-loading clients never see an empty board
	requestLeaderboardRemote:FireServer()

	-- =========================================================================
	-- ADORNEE RESOLUTION, COUNTDOWN TIMER & 3D GOLDEN CROWN SWAY
	-- =========================================================================
	local crownModel: Model? = nil
	local crownBasePivot: CFrame? = nil

	local function resolveBoardRefs()
		if surfaceGui.Adornee and (surfaceGui.Adornee :: Instance).Parent and crownModel and crownModel.Parent then
			return
		end
		local spawnZone = workspace:FindFirstChild("SpawnZone")
		local board = spawnZone and spawnZone:FindFirstChild("GlobalLeaderboard")
		if not (board and board:IsA("Model")) then
			return
		end

		local panel = board:FindFirstChild("BoardPanel")
		if panel and panel:IsA("BasePart") then
			surfaceGui.Adornee = panel
		end

		local crown = board:FindFirstChild("TopCrown")
		if crown and crown:IsA("Model") and crown ~= crownModel then
			crownModel = crown
			crownBasePivot = crown:GetPivot()
		end
	end

	local startTime = os.clock()
	local lastShownSecond = -1
	RunService.RenderStepped:Connect(function()
		local elapsed = os.clock() - startTime
		resolveBoardRefs()

		-- Gentle swaying & subtle bob on the 3D golden crown
		if crownModel and crownModel.Parent and crownBasePivot then
			local bobY = math.sin(elapsed * 2.0) * 0.22
			local swayZ = math.sin(elapsed * 1.45) * math.rad(7.5)
			local swayY = math.sin(elapsed * 0.9) * math.rad(5.0)
			crownModel:PivotTo(crownBasePivot * CFrame.new(0, bobY, 0) * CFrame.Angles(0, swayY, swayZ))
		end

		-- Update countdown label once per second
		local secsLeft = math.max(0, math.ceil(nextUpdateAt - os.clock()))
		if secsLeft ~= lastShownSecond then
			lastShownSecond = secsLeft
			if secsLeft <= 0 then
				updateLbl.Text = "Updating..."
			else
				updateLbl.Text = string.format("Updates in %ds", secsLeft)
			end
		end
	end)
end

return GlobalLeaderboard
