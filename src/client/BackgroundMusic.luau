--!strict
-- Lightweight client-side calm background music player with a candy HUD mute/unmute toggle button.
-- To swap the track, simply replace MUSIC_ID below with any Roblox Audio Asset ID.

local MUSIC_ID = "rbxassetid://1848354536" -- "Relaxed Scene" (Official Roblox APM Music — public, free, chill simulator vibe)
local MUSIC_VOLUME = 0.26 -- Comfortable background level so pickaxe, hatch & UI sounds stay crisp

local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local UISounds = require(script.Parent.UISounds)

local BackgroundMusic = {}

local COLOR_ON_TOP = Color3.fromRGB(108, 224, 255)
local COLOR_ON_BOTTOM = Color3.fromRGB(48, 152, 246)
local COLOR_ON_BEVEL = Color3.fromRGB(24, 92, 168)

local COLOR_OFF_TOP = Color3.fromRGB(255, 134, 154)
local COLOR_OFF_BOTTOM = Color3.fromRGB(212, 68, 96)
local COLOR_OFF_BEVEL = Color3.fromRGB(138, 34, 58)

local function addCorner(parent: Instance, radius: UDim): UICorner
	local c = Instance.new("UICorner")
	c.CornerRadius = radius
	c.Parent = parent
	return c
end

local function addStroke(parent: Instance, thickness: number, color: Color3, borderMode: boolean?): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.LineJoinMode = Enum.LineJoinMode.Round
	if borderMode then
		s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	end
	s.Parent = parent
	return s
end

function BackgroundMusic.Init()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui

	-- Reuse or create the looped background Sound in SoundService (2D playback)
	local existing = SoundService:FindFirstChild("BackgroundMusic")
	if existing then
		existing:Destroy()
	end

	local music = Instance.new("Sound")
	music.Name = "BackgroundMusic"
	music.SoundId = MUSIC_ID
	music.Looped = true
	music.Volume = MUSIC_VOLUME
	music.Parent = SoundService

	pcall(function()
		music:Play()
	end)

	-- =========================================================================
	-- CANDY MUTE / UNMUTE SPEAKER BUTTON (Top-left TopbarSafeInsets, next to Backpack)
	-- Zero collision with Shop, Index, Meteor Shower, Roblox Topbar, or PlayerList.
	-- =========================================================================
	local gui = Instance.new("ScreenGui")
	gui.Name = "BackgroundMusicGui"
	gui.ScreenInsets = Enum.ScreenInsets.TopbarSafeInsets
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	local holder = Instance.new("Frame")
	holder.Name = "MusicToggleHolder"
	holder.AnchorPoint = Vector2.new(0, 0.5)
	holder.Position = UDim2.new(0, 60, 0.5, 0) -- 8px right of the 44px Backpack button (X = 8..52)
	holder.Size = UDim2.fromOffset(44, 46)
	holder.BackgroundTransparency = 1
	holder.BorderSizePixel = 0
	holder.Parent = gui

	local holderScale = Instance.new("UIScale")
	holderScale.Scale = 1
	holderScale.Parent = holder

	-- 3D candy bevel base
	local bevel = Instance.new("Frame")
	bevel.Name = "Bevel"
	bevel.Position = UDim2.fromOffset(0, 4)
	bevel.Size = UDim2.new(1, 0, 1, -4)
	bevel.BackgroundColor3 = COLOR_ON_BEVEL
	bevel.BorderSizePixel = 0
	bevel.ZIndex = 1
	bevel.Parent = holder
	addCorner(bevel, UDim.new(0, 14))
	addStroke(bevel, 2.6, Color3.fromRGB(14, 18, 28), true)

	local btn = Instance.new("TextButton")
	btn.Name = "MusicToggleButton"
	btn.Position = UDim2.fromOffset(0, 0)
	btn.Size = UDim2.new(1, 0, 1, -4)
	btn.BackgroundColor3 = Color3.new(1, 1, 1)
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	btn.Text = ""
	btn.ZIndex = 2
	btn.Parent = holder
	addCorner(btn, UDim.new(0, 14))
	addStroke(btn, 2.6, Color3.fromRGB(14, 18, 28), true)

	local btnGrad = Instance.new("UIGradient")
	btnGrad.Rotation = 90
	btnGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, COLOR_ON_TOP),
		ColorSequenceKeypoint.new(1, COLOR_ON_BOTTOM),
	})
	btnGrad.Parent = btn

	-- Soft candy gloss strip at the top
	local gloss = Instance.new("Frame")
	gloss.Name = "Gloss"
	gloss.AnchorPoint = Vector2.new(0.5, 0)
	gloss.Position = UDim2.new(0.5, 0, 0, 3)
	gloss.Size = UDim2.new(0.82, 0, 0, 10)
	gloss.BackgroundColor3 = Color3.new(1, 1, 1)
	gloss.BackgroundTransparency = 0.72
	gloss.BorderSizePixel = 0
	gloss.ZIndex = 3
	gloss.Parent = btn
	addCorner(gloss, UDim.new(1, 0))

	local iconLabel = Instance.new("TextLabel")
	iconLabel.Name = "SpeakerIcon"
	iconLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	iconLabel.Position = UDim2.fromScale(0.5, 0.5)
	iconLabel.Size = UDim2.fromScale(0.76, 0.76)
	iconLabel.BackgroundTransparency = 1
	iconLabel.Font = Enum.Font.FredokaOne
	iconLabel.Text = "🔊"
	iconLabel.TextScaled = true
	iconLabel.TextColor3 = Color3.new(1, 1, 1)
	iconLabel.ZIndex = 4
	iconLabel.Parent = btn
	addStroke(iconLabel, 2.2, Color3.fromRGB(14, 18, 28))

	local isMuted = false
	local volumeTween: Tween? = nil

	local function applyVisualState()
		if isMuted then
			iconLabel.Text = "🔇"
			bevel.BackgroundColor3 = COLOR_OFF_BEVEL
			btnGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, COLOR_OFF_TOP),
				ColorSequenceKeypoint.new(1, COLOR_OFF_BOTTOM),
			})
		else
			iconLabel.Text = "🔊"
			bevel.BackgroundColor3 = COLOR_ON_BEVEL
			btnGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, COLOR_ON_TOP),
				ColorSequenceKeypoint.new(1, COLOR_ON_BOTTOM),
			})
		end
	end

	btn.MouseEnter:Connect(function()
		UISounds.PlayHover()
		TweenService:Create(holderScale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Scale = 1.08,
		}):Play()
	end)

	btn.MouseLeave:Connect(function()
		TweenService:Create(holderScale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Scale = 1.0,
		}):Play()
		btn.Position = UDim2.fromOffset(0, 0)
	end)

	btn.MouseButton1Down:Connect(function()
		btn.Position = UDim2.fromOffset(0, 3)
	end)

	btn.MouseButton1Up:Connect(function()
		btn.Position = UDim2.fromOffset(0, 0)
	end)

	btn.Activated:Connect(function()
		UISounds.PlayClick()
		isMuted = not isMuted
		applyVisualState()

		if volumeTween then
			volumeTween:Cancel()
		end
		local targetVol = if isMuted then 0 else MUSIC_VOLUME
		if not isMuted and not music.IsPlaying then
			pcall(function()
				music:Play()
			end)
		end
		volumeTween = TweenService:Create(
			music,
			TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Volume = targetVol }
		)
		;(volumeTween :: Tween):Play()
	end)
end

return BackgroundMusic
