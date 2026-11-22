--!strict
-- English HUD: Strength/Cash panel, floating gains, training indicator, pad billboards
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local PAD_TAG = "TrainingPad"

local Hud = {}

local function formatNumber(n: number): string
	local s = tostring(math.floor(n + 0.5))
	local formatted = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if formatted:sub(1, 1) == "," then
		formatted = formatted:sub(2)
	end
	return formatted
end

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function makeLabel(parent: Instance, y: number, color: Color3): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Position = UDim2.new(0, 14, 0, y)
	label.Size = UDim2.new(1, -28, 0, 30)
	label.Font = Enum.Font.GothamBold
	label.TextSize = 22
	label.TextColor3 = color
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Parent = parent
	return label
end

local function attachPadBillboard(pad: Instance)
	if not pad:IsA("BasePart") or pad:FindFirstChild("TrainingZoneLabel") then
		return
	end
	local board = Instance.new("BillboardGui")
	board.Name = "TrainingZoneLabel"
	board.Adornee = pad
	board.Size = UDim2.fromOffset(220, 44)
	board.StudsOffsetWorldSpace = Vector3.new(0, 5, 0)
	board.AlwaysOnTop = true
	board.MaxDistance = 120

	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.GothamBlack
	text.Text = "TRAINING ZONE"
	text.TextScaled = true
	text.TextColor3 = Color3.fromRGB(255, 255, 255)
	text.TextStrokeTransparency = 0
	text.Parent = board
	board.Parent = pad
end

-- Every part tagged "TrainingPad" (one per base) gets a label; no WaitForChild, so no Infinite Yield.
local function setupPadBillboards()
	CollectionService:GetInstanceAddedSignal(PAD_TAG):Connect(attachPadBillboard)
	for _, pad in CollectionService:GetTagged(PAD_TAG) do
		attachPadBillboard(pad)
	end
end

function Hud.Init()
	local player = Players.LocalPlayer
	local gui = Instance.new("ScreenGui")
	gui.Name = "MainHud"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")

	local panel = Instance.new("Frame")
	panel.Position = UDim2.new(0, 16, 0, 16)
	panel.Size = UDim2.fromOffset(220, 84)
	panel.BackgroundColor3 = Color3.fromRGB(25, 28, 40)
	panel.BackgroundTransparency = 0.15
	panel.Parent = gui
	corner(panel, 12)
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(0, 170, 255)
	stroke.Thickness = 2
	stroke.Parent = panel

	local strengthLabel = makeLabel(panel, 8, Color3.fromRGB(255, 255, 255))
	local cashLabel = makeLabel(panel, 44, Color3.fromRGB(120, 255, 130))

	-- Training indicator
	local indicator = Instance.new("TextLabel")
	indicator.Position = UDim2.new(0, 16, 0, 108)
	indicator.Size = UDim2.fromOffset(160, 28)
	indicator.BackgroundColor3 = Color3.fromRGB(0, 150, 255)
	indicator.Font = Enum.Font.GothamBold
	indicator.TextSize = 16
	indicator.Text = "TRAINING ACTIVE"
	indicator.TextColor3 = Color3.new(1, 1, 1)
	indicator.Visible = false
	indicator.Parent = gui
	corner(indicator, 8)

	local leaderstats = player:WaitForChild("leaderstats")
	local strength = leaderstats:WaitForChild("Strength") :: NumberValue
	local cash = leaderstats:WaitForChild("Cash") :: NumberValue

	local function refresh()
		strengthLabel.Text = "Strength: " .. formatNumber(strength.Value)
		cashLabel.Text = "Cash: $" .. formatNumber(cash.Value)
	end
	refresh()
	strength.Changed:Connect(refresh)
	cash.Changed:Connect(refresh)

	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("StrengthGained") :: RemoteEvent
	local lastGain = 0
	remote.OnClientEvent:Connect(function(gain: number)
		lastGain = os.clock()
		indicator.Visible = true

		local popup = Instance.new("TextLabel")
		popup.AnchorPoint = Vector2.new(0.5, 0.5)
		popup.Position = UDim2.new(0.5, math.random(-40, 40), 0.5, -60)
		popup.Size = UDim2.fromOffset(220, 40)
		popup.BackgroundTransparency = 1
		popup.Font = Enum.Font.GothamBlack
		popup.TextSize = 28
		popup.Text = "+" .. formatNumber(gain) .. " Strength"
		popup.TextColor3 = Color3.fromRGB(80, 200, 255)
		popup.TextStrokeTransparency = 0.3
		popup.Parent = gui

		local info = TweenInfo.new(1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(popup, info, {
			Position = popup.Position - UDim2.fromOffset(0, 70),
			TextTransparency = 1,
			TextStrokeTransparency = 1,
		}):Play()
		task.delay(1.05, function()
			popup:Destroy()
		end)
	end)

	task.spawn(function()
		while true do
			task.wait(0.25)
			if indicator.Visible and os.clock() - lastGain > 0.9 then
				indicator.Visible = false
			end
		end
	end)

	setupPadBillboards()
end

return Hud
