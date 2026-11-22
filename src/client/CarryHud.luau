--!strict
-- Red square DROP button (visible only while carrying a rock) + short toast notices ("Hands full!")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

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

	local button = Instance.new("TextButton")
	button.Name = "DropButton"
	button.AnchorPoint = Vector2.new(0.5, 1)
	button.Position = UDim2.new(0.5, 84, 1, -18)
	button.Size = UDim2.fromOffset(68, 68)
	button.BackgroundColor3 = Color3.fromRGB(215, 45, 45)
	button.AutoButtonColor = true
	button.Font = Enum.Font.GothamBlack
	button.Text = "DROP"
	button.TextSize = 22
	button.TextColor3 = Color3.new(1, 1, 1)
	button.Visible = false
	button.Parent = gui
	corner(button, 14)
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Color = Color3.fromRGB(120, 15, 15)
	stroke.Parent = button
	button.Activated:Connect(function()
		dropRemote:FireServer()
	end)

	local function refresh()
		button.Visible = player:GetAttribute("CarriedRockZone") ~= nil
	end
	refresh()
	player:GetAttributeChangedSignal("CarriedRockZone"):Connect(refresh)

	-- toast
	local toast = Instance.new("TextLabel")
	toast.AnchorPoint = Vector2.new(0.5, 0)
	toast.Position = UDim2.new(0.5, 0, 0, 90)
	toast.Size = UDim2.fromOffset(260, 44)
	toast.BackgroundColor3 = Color3.fromRGB(25, 28, 40)
	toast.BackgroundTransparency = 1
	toast.TextTransparency = 1
	toast.Font = Enum.Font.GothamBold
	toast.TextSize = 22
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
		task.delay(1.5, function()
			if token == mine then
				TweenService:Create(toast, TweenInfo.new(0.4), { BackgroundTransparency = 1, TextTransparency = 1 }):Play()
			end
		end)
	end)
end

return CarryHud
