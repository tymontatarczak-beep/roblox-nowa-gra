--!strict
-- HUD: liczniki Siły i Kasy + pływający napis "+X Siły"
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Hud = {}

local function formatNumber(n: number): string
	local s = tostring(math.floor(n))
	local formatted = s:reverse():gsub("(%d%d%d)", "%1 "):reverse()
	return (formatted:gsub("^ ", ""))
end

local function makeLabel(parent: Instance, text: string, y: number, color: Color3): TextLabel
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, -20, 0, 30)
	label.Position = UDim2.new(0, 10, 0, y)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextSize = 24
	label.TextColor3 = color
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Text = text
	label.Parent = parent

	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 1.5
	stroke.Color = Color3.new(0, 0, 0)
	stroke.Parent = label
	return label
end

local function floatText(gui: ScreenGui, amount: number)
	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Size = UDim2.fromOffset(200, 40)
	label.Position = UDim2.new(0.5, math.random(-40, 40), 0.5, -60)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextSize = 28
	label.TextColor3 = Color3.fromRGB(255, 200, 60)
	label.Text = "+" .. formatNumber(amount) .. " Siły"
	label.Parent = gui

	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Color = Color3.new(0, 0, 0)
	stroke.Parent = label

	local info = TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(label, info, {
		Position = label.Position - UDim2.fromOffset(0, 70),
		TextTransparency = 1,
	}):Play()
	TweenService:Create(stroke, info, { Transparency = 1 }):Play()
	task.delay(0.85, label.Destroy, label)
end

function Hud.Init()
	local player = Players.LocalPlayer

	local gui = Instance.new("ScreenGui")
	gui.Name = "StatsHud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false

	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromOffset(240, 80)
	frame.Position = UDim2.fromOffset(10, 10)
	frame.BackgroundColor3 = Color3.fromRGB(25, 25, 30)
	frame.BackgroundTransparency = 0.25
	frame.BorderSizePixel = 0
	frame.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = frame

	local strengthLabel = makeLabel(frame, "💪 Siła: 0", 5, Color3.fromRGB(255, 200, 60))
	local cashLabel = makeLabel(frame, "💰 Kasa: 0 $", 42, Color3.fromRGB(110, 230, 110))

	gui.Parent = player:WaitForChild("PlayerGui")

	local leaderstats = player:WaitForChild("leaderstats")
	local strength = leaderstats:WaitForChild("Strength") :: NumberValue
	local cash = leaderstats:WaitForChild("Cash") :: NumberValue

	local lastStrength = strength.Value
	strengthLabel.Text = "💪 Siła: " .. formatNumber(strength.Value)
	cashLabel.Text = "💰 Kasa: " .. formatNumber(cash.Value) .. " $"

	strength.Changed:Connect(function(value)
		strengthLabel.Text = "💪 Siła: " .. formatNumber(value)
		local delta = value - lastStrength
		lastStrength = value
		if delta > 0 then
			floatText(gui, delta)
		end
	end)
	cash.Changed:Connect(function(value)
		cashLabel.Text = "💰 Kasa: " .. formatNumber(value) .. " $"
	end)
end

return Hud
