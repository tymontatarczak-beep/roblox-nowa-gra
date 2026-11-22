--!strict
-- Day timer at the top of the screen: "DAY 1  |  05:00" (red during the last 30 seconds)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DayHud = {}

local WARNING_SECONDS = 30

function DayHud.Init()
	local player = Players.LocalPlayer
	local state = ReplicatedStorage:WaitForChild("GameState")
	local day = state:WaitForChild("CurrentDay") :: IntValue
	local timeLeft = state:WaitForChild("DayTimeLeft") :: IntValue

	local gui = Instance.new("ScreenGui")
	gui.Name = "DayHud"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")

	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Position = UDim2.new(0.5, 0, 0, 12)
	label.Size = UDim2.fromOffset(260, 42)
	label.BackgroundColor3 = Color3.fromRGB(20, 22, 32)
	label.BackgroundTransparency = 0.25
	label.Font = Enum.Font.GothamBlack
	label.TextSize = 24
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Parent = gui
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 10)
	c.Parent = label

	local function refresh()
		local t = math.max(timeLeft.Value, 0)
		label.Text = string.format("DAY %d  |  %02d:%02d", day.Value, t // 60, t % 60)
		label.TextColor3 = if t <= WARNING_SECONDS then Color3.fromRGB(255, 70, 70) else Color3.new(1, 1, 1)
	end
	refresh()
	day.Changed:Connect(refresh)
	timeLeft.Changed:Connect(refresh)
end

return DayHud
