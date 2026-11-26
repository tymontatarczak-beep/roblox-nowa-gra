--!strict
-- Server-side 6-level Base / Pen Upgrade ("Upgrade Pen") system:
-- 1) Tracks player BaseLevel (1..6) and MaxGobblers (5..10).
-- 2) Handles RemoteEvent ("UpgradeBase") triggered by clicking the owner's SurfaceGui sign.
-- 3) Smoothly lengthens the plot floor & fences backward (keeping the starter floor color/material intact),
--    recolors fences & arch to the new level theme, refreshes BaseGoobers walk bounds,
--    triggers happy Gobbler celebrations (~2.5s), and broadcasts "BaseUpgraded" for client FX.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BaseUpgradeConfig = require(Shared:WaitForChild("BaseUpgradeConfig"))
local BaseGoobers = require(script.Parent.BaseGoobers)
local Remotes = require(script.Parent.Remotes)

local UPGRADE_ANIM_DURATION = 1.15
local UPGRADE_LOCK_DURATION = 1.65
local CELEBRATE_DURATION = 2.55

local BaseUpgrade = {}

local baseLevels: { [Player]: number } = {}
local upgradingUntil: { [Player]: number } = {}
local initialized = false

local upgradeBaseRemote: RemoteEvent? = nil
local baseUpgradedRemote: RemoteEvent? = nil
local noticeRemote: RemoteEvent? = nil

local function getCashValue(player: Player): NumberValue?
	local leaderstats = player:FindFirstChild("leaderstats")
	local cash = leaderstats and leaderstats:FindFirstChild("Cash")
	if cash and cash:IsA("NumberValue") then
		return cash
	end
	return nil
end

local function findOwnedPlot(player: Player): Model?
	local folder = workspace:FindFirstChild("PlotSpawns")
	if not folder then
		return nil
	end
	local idx = player:GetAttribute("AssignedPlotIndex")
	if type(idx) == "number" then
		local plot = folder:FindFirstChild("Plot_" .. tostring(idx))
		if plot and plot:IsA("Model") and plot:GetAttribute("OwnerUserId") == player.UserId then
			return plot
		end
	end
	for _, child in folder:GetChildren() do
		if child:IsA("Model") and child:GetAttribute("OwnerUserId") == player.UserId then
			return child
		end
	end
	return nil
end

local function makeFencePart(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, canCollide: boolean): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.CanCollide = canCollide
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function recolorSegment(segFolder: Instance?, cfg: BaseUpgradeConfig.BaseLevelConfig, animate: boolean, tweenInfo: TweenInfo)
	if not segFolder then
		return
	end
	for _, desc in segFolder:GetDescendants() do
		if not desc:IsA("BasePart") then
			continue
		end
		if desc.Name == "RailLow" or desc.Name == "RailHigh" then
			if animate then
				TweenService:Create(desc, tweenInfo, { Color = cfg.RailColor }):Play()
			else
				desc.Color = cfg.RailColor
			end
		elseif desc.Name == "FencePost" then
			if animate then
				TweenService:Create(desc, tweenInfo, { Color = cfg.PostColor }):Play()
			else
				desc.Color = cfg.PostColor
			end
		elseif desc.Name == "PostCap" then
			desc.Material = cfg.AccentMaterial
			if animate then
				TweenService:Create(desc, tweenInfo, { Color = cfg.AccentColor }):Play()
			else
				desc.Color = cfg.AccentColor
			end
		end
	end
end

local function updateSideFence(
	segFolder: Instance?,
	o: CFrame,
	sideX: number,
	half: number,
	floorTop: number,
	extra: number,
	totalLen: number,
	cfg: BaseUpgradeConfig.BaseLevelConfig,
	animate: boolean,
	tweenInfo: TweenInfo
)
	if not segFolder then
		return
	end

	local sideBaseCf = o * CFrame.new(sideX, floorTop, extra / 2) * CFrame.Angles(0, math.pi / 2, 0)
	local railLow = segFolder:FindFirstChild("RailLow")
	if railLow and railLow:IsA("BasePart") then
		local targetSize = Vector3.new(totalLen, 0.5, 0.4)
		local targetCf = sideBaseCf * CFrame.new(0, 1.1, 0)
		if animate then
			TweenService:Create(railLow, tweenInfo, { Size = targetSize, CFrame = targetCf, Color = cfg.RailColor }):Play()
		else
			railLow.Size = targetSize
			railLow.CFrame = targetCf
			railLow.Color = cfg.RailColor
		end
	end

	local railHigh = segFolder:FindFirstChild("RailHigh")
	if railHigh and railHigh:IsA("BasePart") then
		local targetSize = Vector3.new(totalLen, 0.5, 0.4)
		local targetCf = sideBaseCf * CFrame.new(0, 2.3, 0)
		if animate then
			TweenService:Create(railHigh, tweenInfo, { Size = targetSize, CFrame = targetCf, Color = cfg.RailColor }):Play()
		else
			railHigh.Size = targetSize
			railHigh.CFrame = targetCf
			railHigh.Color = cfg.RailColor
		end
	end

	local postsFolder = segFolder:FindFirstChild("Posts")
	if not postsFolder then
		postsFolder = Instance.new("Folder")
		postsFolder.Name = "Posts"
		postsFolder.Parent = segFolder
	end

	local existingPosts: { BasePart } = {}
	local existingCaps: { BasePart } = {}
	for _, child in postsFolder:GetChildren() do
		if child:IsA("BasePart") then
			if child.Name == "FencePost" then
				table.insert(existingPosts, child)
			elseif child.Name == "PostCap" then
				table.insert(existingCaps, child)
			end
		end
	end

	local postCount = math.max(1, math.floor(totalLen / 4)) + 1
	local popInfo = TweenInfo.new(0.85, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

	for i = 1, postCount do
		local t = if postCount > 1 then (i - 1) / (postCount - 1) else 0
		local localZ = -half + totalLen * t
		local postCf = o * CFrame.new(sideX, floorTop + 1.7, localZ) * CFrame.Angles(0, math.pi / 2, 0)
		local capCf = o * CFrame.new(sideX, floorTop + 3.54, localZ) * CFrame.Angles(0, math.pi / 2, 0)

		local post = existingPosts[i]
		if post then
			if animate then
				TweenService:Create(post, tweenInfo, { CFrame = postCf, Color = cfg.PostColor }):Play()
			else
				post.CFrame = postCf
				post.Color = cfg.PostColor
			end
		else
			if animate then
				local startCf = o * CFrame.new(sideX, floorTop - 1.6, localZ) * CFrame.Angles(0, math.pi / 2, 0)
				local newPost = makeFencePart(postsFolder, "FencePost", Vector3.new(0.8, 3.4, 0.8), startCf, cfg.PostColor, Enum.Material.SmoothPlastic, true)
				TweenService:Create(newPost, popInfo, { CFrame = postCf }):Play()
			else
				makeFencePart(postsFolder, "FencePost", Vector3.new(0.8, 3.4, 0.8), postCf, cfg.PostColor, Enum.Material.SmoothPlastic, true)
			end
		end

		local cap = existingCaps[i]
		if cap then
			cap.Material = cfg.AccentMaterial
			if animate then
				TweenService:Create(cap, tweenInfo, { CFrame = capCf, Color = cfg.AccentColor }):Play()
			else
				cap.CFrame = capCf
				cap.Color = cfg.AccentColor
			end
		else
			if animate then
				local startCapCf = o * CFrame.new(sideX, floorTop + 0.24, localZ) * CFrame.Angles(0, math.pi / 2, 0)
				local newCap = makeFencePart(postsFolder, "PostCap", Vector3.new(0.96, 0.28, 0.96), startCapCf, cfg.AccentColor, cfg.AccentMaterial, false)
				TweenService:Create(newCap, popInfo, { CFrame = capCf }):Play()
			else
				makeFencePart(postsFolder, "PostCap", Vector3.new(0.96, 0.28, 0.96), capCf, cfg.AccentColor, cfg.AccentMaterial, false)
			end
		end
	end

	-- Clean up excess posts/caps when resetting a plot down to a lower level
	for i = postCount + 1, #existingPosts do
		existingPosts[i]:Destroy()
	end
	for i = postCount + 1, #existingCaps do
		existingCaps[i]:Destroy()
	end
end

local function updateBackFence(
	segFolder: Instance?,
	o: CFrame,
	half: number,
	floorTop: number,
	extra: number,
	cfg: BaseUpgradeConfig.BaseLevelConfig,
	animate: boolean,
	tweenInfo: TweenInfo
)
	if not segFolder then
		return
	end

	local backZ = half + extra
	local backBaseCf = o * CFrame.new(0, floorTop, backZ)

	local railLow = segFolder:FindFirstChild("RailLow")
	if railLow and railLow:IsA("BasePart") then
		local targetCf = backBaseCf * CFrame.new(0, 1.1, 0)
		if animate then
			TweenService:Create(railLow, tweenInfo, { CFrame = targetCf, Color = cfg.RailColor }):Play()
		else
			railLow.CFrame = targetCf
			railLow.Color = cfg.RailColor
		end
	end

	local railHigh = segFolder:FindFirstChild("RailHigh")
	if railHigh and railHigh:IsA("BasePart") then
		local targetCf = backBaseCf * CFrame.new(0, 2.3, 0)
		if animate then
			TweenService:Create(railHigh, tweenInfo, { CFrame = targetCf, Color = cfg.RailColor }):Play()
		else
			railHigh.CFrame = targetCf
			railHigh.Color = cfg.RailColor
		end
	end

	local postsFolder = segFolder:FindFirstChild("Posts")
	if postsFolder then
		for _, child in postsFolder:GetChildren() do
			if not child:IsA("BasePart") then
				continue
			end
			local localPos = o:PointToObjectSpace(child.Position)
			local targetCf = o * CFrame.new(localPos.X, localPos.Y, backZ)
			if child.Name == "FencePost" then
				if animate then
					TweenService:Create(child, tweenInfo, { CFrame = targetCf, Color = cfg.PostColor }):Play()
				else
					child.CFrame = targetCf
					child.Color = cfg.PostColor
				end
			elseif child.Name == "PostCap" then
				child.Material = cfg.AccentMaterial
				if animate then
					TweenService:Create(child, tweenInfo, { CFrame = targetCf, Color = cfg.AccentColor }):Play()
				else
					child.CFrame = targetCf
					child.Color = cfg.AccentColor
				end
			end
		end
	end
end

-- Applies a pen level's physical length, theme colors, and prompt text to the given Plot_X model.
function BaseUpgrade.ApplyLevelToPlot(plot: Model, level: number, animate: boolean?)
	local cfg = BaseUpgradeConfig.Get(level)
	local originAnchor = plot:FindFirstChild("OriginAnchor")
	local base = plot.PrimaryPart or plot:FindFirstChild("Base")
	if not (originAnchor and originAnchor:IsA("BasePart") and base and base:IsA("BasePart")) then
		return
	end

	local o = originAnchor.CFrame
	local half = BaseUpgradeConfig.BASE_WIDTH * 0.5
	local floorTop = BaseUpgradeConfig.PLOT_FLOOR_TOP
	local extra = cfg.ExtraLength
	local totalLen = BaseUpgradeConfig.BASE_LENGTH + extra
	local doAnim = animate == true
	local tweenInfo = TweenInfo.new(UPGRADE_ANIM_DURATION, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

	-- 1) Floor lengthening only (preserve original starter color & material)
	local targetBaseSize = Vector3.new(BaseUpgradeConfig.BASE_WIDTH, floorTop, totalLen)
	local targetBaseCf = o * CFrame.new(0, floorTop * 0.5, extra * 0.5)
	if doAnim then
		TweenService:Create(base, tweenInfo, {
			Size = targetBaseSize,
			CFrame = targetBaseCf,
		}):Play()
	else
		base.Size = targetBaseSize
		base.CFrame = targetBaseCf
	end

	-- 2) Entrance arch recolor
	for _, name in { "ArchLeft", "ArchRight" } do
		local p = plot:FindFirstChild(name)
		if p and p:IsA("BasePart") then
			if doAnim then
				TweenService:Create(p, tweenInfo, { Color = cfg.PostColor }):Play()
			else
				p.Color = cfg.PostColor
			end
		end
	end
	local archBeam = plot:FindFirstChild("ArchBeam")
	if archBeam and archBeam:IsA("BasePart") then
		if doAnim then
			TweenService:Create(archBeam, tweenInfo, { Color = cfg.RailColor }):Play()
		else
			archBeam.Color = cfg.RailColor
		end
	end
	for _, name in { "ArchCapLeft", "ArchCapRight" } do
		local cap = plot:FindFirstChild(name)
		if cap and cap:IsA("BasePart") then
			cap.Material = cfg.AccentMaterial
			if doAnim then
				TweenService:Create(cap, tweenInfo, { Color = cfg.AccentColor }):Play()
			else
				cap.Color = cfg.AccentColor
			end
		end
	end

	-- 3) Fences: recolor front, lengthen left/right sides, glide back fence rearward
	local fences = plot:FindFirstChild("Fences")
	if fences then
		recolorSegment(fences:FindFirstChild("FrontLeft"), cfg, doAnim, tweenInfo)
		recolorSegment(fences:FindFirstChild("FrontRight"), cfg, doAnim, tweenInfo)
		updateSideFence(fences:FindFirstChild("LeftSide"), o, -half, half, floorTop, extra, totalLen, cfg, doAnim, tweenInfo)
		updateSideFence(fences:FindFirstChild("RightSide"), o, half, half, floorTop, extra, totalLen, cfg, doAnim, tweenInfo)
		updateBackFence(fences:FindFirstChild("BackFence"), o, half, floorTop, extra, cfg, doAnim, tweenInfo)
	end

	plot:SetAttribute("BaseLevel", cfg.Level)
	plot:SetAttribute("MaxGobblers", cfg.MaxGobblers)

	-- Refresh BaseGoobers bounds immediately and once the floor tween finishes
	BaseGoobers.RefreshPlotBounds(plot)
	if doAnim then
		task.delay(UPGRADE_ANIM_DURATION + 0.08, function()
			if plot.Parent then
				BaseGoobers.RefreshPlotBounds(plot)
			end
		end)
	end
end

local function initPlayer(player: Player)
	if baseLevels[player] == nil then
		baseLevels[player] = 1
	end
	local cfg = BaseUpgradeConfig.Get(baseLevels[player])
	player:SetAttribute("BaseLevel", cfg.Level)
	player:SetAttribute("MaxGobblers", cfg.MaxGobblers)
end

function BaseUpgrade.GetLevel(player: Player): number
	local cached = baseLevels[player]
	if type(cached) == "number" and cached >= 1 then
		return math.clamp(math.floor(cached), 1, BaseUpgradeConfig.MAX_LEVEL)
	end
	local attr = player:GetAttribute("BaseLevel")
	if type(attr) == "number" and attr >= 1 then
		return math.clamp(math.floor(attr), 1, BaseUpgradeConfig.MAX_LEVEL)
	end
	return 1
end

function BaseUpgrade.RestoreLevel(player: Player, savedLevel: number)
	initPlayer(player)
	local clamped = math.clamp(math.floor(savedLevel), 1, BaseUpgradeConfig.MAX_LEVEL)
	if clamped <= (baseLevels[player] or 1) then
		return
	end
	baseLevels[player] = clamped
	local cfg = BaseUpgradeConfig.Get(clamped)
	player:SetAttribute("BaseLevel", cfg.Level)
	player:SetAttribute("MaxGobblers", cfg.MaxGobblers)

	task.spawn(function()
		for _ = 1, 30 do
			if not player.Parent then
				return
			end
			local plot = findOwnedPlot(player)
			if plot and plot.Parent then
				BaseUpgrade.ApplyLevelToPlot(plot, clamped, false)
				return
			end
			task.wait(0.2)
		end
	end)
end

local function handleUpgradeRequest(player: Player, explicitPlot: Model?)
	initPlayer(player)

	local now = os.clock()
	if now < (upgradingUntil[player] or 0) then
		return
	end

	local plot = explicitPlot or findOwnedPlot(player)
	if not plot then
		return
	end
	if plot:GetAttribute("OwnerUserId") ~= player.UserId then
		return
	end
	if plot:GetAttribute("IsUpgrading") == true then
		return
	end

	local currentLevel = baseLevels[player] or 1
	if currentLevel >= BaseUpgradeConfig.MAX_LEVEL then
		return
	end

	local nextCfg = BaseUpgradeConfig.GetNext(currentLevel)
	if not nextCfg then
		return
	end

	local cashVal = getCashValue(player)
	if not cashVal then
		return
	end

	if cashVal.Value < nextCfg.Price then
		local missing = math.max(1, math.ceil(nextCfg.Price - cashVal.Value))
		if noticeRemote then
			noticeRemote:FireClient(
				player,
				string.format('💸 Need <font color="#FF5A68">%s</font> more Cash!', BaseUpgradeConfig.FormatCash(missing))
			)
		end
		return
	end

	cashVal.Value -= nextCfg.Price
	local newLevel = nextCfg.Level
	baseLevels[player] = newLevel
	upgradingUntil[player] = now + UPGRADE_LOCK_DURATION

	player:SetAttribute("BaseLevel", newLevel)
	player:SetAttribute("MaxGobblers", nextCfg.MaxGobblers)
	plot:SetAttribute("IsUpgrading", true)

	-- Smoothly lengthen floor & fences and recolor to the new theme
	BaseUpgrade.ApplyLevelToPlot(plot, newLevel, true)

	-- Broadcast for client building smoke, sparkles, and celebration notification
	if baseUpgradedRemote then
		baseUpgradedRemote:FireAllClients(player, plot, currentLevel, newLevel)
	end

	-- Make all Gobblers currently walking in the pen jump & cheer joyfully for ~2.5s!
	local originAnchor = plot:FindFirstChild("OriginAnchor")
	local cheerPos = if originAnchor and originAnchor:IsA("BasePart")
		then (originAnchor.CFrame * CFrame.new(0, BaseUpgradeConfig.PLOT_FLOOR_TOP, nextCfg.ExtraLength * 0.5)).Position
		elseif plot.PrimaryPart then plot.PrimaryPart.Position
		else Vector3.zero
	BaseGoobers.CelebratePlot(plot, cheerPos, CELEBRATE_DURATION)

	local ownerUserId = player.UserId
	task.delay(UPGRADE_LOCK_DURATION - 0.1, function()
		if plot.Parent and plot:GetAttribute("OwnerUserId") == ownerUserId then
			plot:SetAttribute("IsUpgrading", false)
			BaseGoobers.RefreshPlotBounds(plot)
		end
	end)
end

function BaseUpgrade.Init()
	if initialized then
		return
	end
	initialized = true

	upgradeBaseRemote = Remotes.Get("UpgradeBase")
	baseUpgradedRemote = Remotes.Get("BaseUpgraded")
	noticeRemote = Remotes.Get("Notice")

	Players.PlayerAdded:Connect(initPlayer)
	for _, player in Players:GetPlayers() do
		initPlayer(player)
	end

	Players.PlayerRemoving:Connect(function(player: Player)
		baseLevels[player] = nil
		upgradingUntil[player] = nil
	end)

	if upgradeBaseRemote then
		upgradeBaseRemote.OnServerEvent:Connect(function(player: Player)
			handleUpgradeRequest(player, nil)
		end)
	end
end

return BaseUpgrade
