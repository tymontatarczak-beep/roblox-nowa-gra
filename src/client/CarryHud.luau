--!strict
-- "Carrying: <Meteor Name>" panel with a Drop button + short toast notices
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local MeteorConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MeteorConfig"))

local CarryHud = {}

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

function CarryHud.Init()
	local player = Players.LocalPlayer
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local dropRemote = remotes:WaitForChild("DropRock") :: RemoteEvent
	local noticeRemote = remotes:WaitForChild("Notice") :: RemoteEvent

	local gui = Instance.new("ScreenGui")
	gui.Name = "CarryHud"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")

	-- carrying panel
	local panel = Instance.new("Frame")
	panel.AnchorPoint = Vector2.new(0.5, 1)
	panel.Position = UDim2.new(0.5, 0, 1, -110)
	panel.Size = UDim2.fromOffset(300, 54)
	panel.BackgroundColor3 = Color3.fromRGB(25, 28, 40)
	panel.BackgroundTransparency = 0.15
	panel.Visible = false
	panel.Parent = gui
	corner(panel, 12)
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Parent = panel

	local label = Instance.new("TextLabel")
	label.Position = UDim2.fromOffset(14, 0)
	label.Size = UDim2.new(1, -100, 1, 0)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = 18
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.Parent = panel

	local button = Instance.new("TextButton")
	button.AnchorPoint = Vector2.new(1, 0.5)
	button.Position = UDim2.new(1, -10, 0.5, 0)
	button.Size = UDim2.fromOffset(70, 34)
	button.BackgroundColor3 = Color3.fromRGB(200, 60, 60)
	button.Font = Enum.Font.GothamBlack
	button.TextSize = 16
	button.TextColor3 = Color3.new(1, 1, 1)
	button.Text = "Drop"
	button.Parent = panel
	corner(button, 8)
	button.Activated:Connect(function()
		dropRemote:FireServer()
	end)

	local function refresh()
		local tier = player:GetAttribute("CarriedRockTier")
		local cfg = if type(tier) == "number" then MeteorConfig.ByTier[tier] else nil
		panel.Visible = cfg ~= nil
		if cfg then
			label.Text = "Carrying: " .. cfg.Name
			stroke.Color = cfg.AccentColor
		end
	end
	refresh()
	player:GetAttributeChangedSignal("CarriedRockTier"):Connect(refresh)

	-- toast
	local toast = Instance.new("TextLabel")
	toast.AnchorPoint = Vector2.new(0.5, 0)
	toast.Position = UDim2.new(0.5, 0, 0, 90)
	toast.Size = UDim2.fromOffset(520, 44)
	toast.BackgroundColor3 = Color3.fromRGB(25, 28, 40)
	toast.BackgroundTransparency = 1
	toast.TextTransparency = 1
	toast.Font = Enum.Font.GothamBold
	toast.TextSize = 20
	toast.TextColor3 = Color3.fromRGB(255, 200, 80)
	toast.Parent = gui
	corner(toast, 10)

	local token = 0
	noticeRemote.OnClientEvent:Connect(function(message: string)
		token += 1
		local mine = token
		toast.Text = message
		toast.BackgroundTransparency = 0.15
		toast.TextTransparency = 0
		task.delay(2, function()
			if token == mine then
				TweenService:Create(toast, TweenInfo.new(0.4), { BackgroundTransparency = 1, TextTransparency = 1 }):Play()
			end
		end)
	end)
end

return CarryHud
