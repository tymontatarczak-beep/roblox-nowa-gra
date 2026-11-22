--!strict
-- Client mining: pickaxe click -> nearest meteor in range -> MineMeteor; hit shake/flash and floating "-X"
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MeteorConfig = require(Shared:WaitForChild("MeteorConfig"))
local PickaxeConfig = require(Shared:WaitForChild("PickaxeConfig"))

local Mining = {}

local player = Players.LocalPlayer
local lastSwing = 0
local hooked: { [Instance]: boolean } = {}
local shaking: { [Model]: { base: CFrame, untilT: number } } = {}

local function findNearest(): Model?
	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	if not (hrp and hrp:IsA("BasePart")) then
		return nil
	end
	local best: Model? = nil
	local bestDist = MeteorConfig.ClientMineRange
	for _, inst in CollectionService:GetTagged(MeteorConfig.Tag) do
		if inst:IsA("Model") and inst:GetAttribute("Landed") == true then
			local d = MeteorConfig.DistanceTo(inst, hrp.Position)
			if d <= bestDist then
				best = inst
				bestDist = d
			end
		end
	end
	return best
end

local function hookTool(tool: Instance, mineRemote: RemoteEvent)
	if not tool:IsA("Tool") or hooked[tool] or not PickaxeConfig.ByName[tool.Name] then
		return
	end
	hooked[tool] = true
	tool.Activated:Connect(function()
		local now = os.clock()
		if now - lastSwing < MeteorConfig.MineCooldown then
			return
		end
		lastSwing = now
		local meteor = findNearest()
		if meteor then
			mineRemote:FireServer(meteor)
		end
	end)
end

-- Hit feedback ----------------------------------------------------------------

local function shake(meteor: Model)
	local state = shaking[meteor]
	if state then
		state.untilT = os.clock() + 0.18
		return
	end
	state = { base = meteor:GetPivot(), untilT = os.clock() + 0.18 }
	shaking[meteor] = state
	task.spawn(function()
		while os.clock() < state.untilT and meteor.Parent do
			local o = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 0.7
			meteor:PivotTo(state.base + o)
			RunService.Heartbeat:Wait()
		end
		if meteor.Parent then
			meteor:PivotTo(state.base)
		end
		shaking[meteor] = nil
	end)
end

local function flash(meteor: Model)
	local hl = Instance.new("Highlight")
	hl.FillColor = Color3.new(1, 1, 1)
	hl.FillTransparency = 0.2
	hl.OutlineTransparency = 1
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Parent = meteor
	TweenService:Create(hl, TweenInfo.new(0.2), { FillTransparency = 1 }):Play()
	task.delay(0.25, function()
		hl:Destroy()
	end)
end

local function floatingText(meteor: Model, damage: number)
	local body = meteor.PrimaryPart
	if not body then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Adornee = body
	gui.Size = UDim2.fromOffset(140, 40)
	gui.StudsOffsetWorldSpace = Vector3.new(math.random(-20, 20) / 10, body.Size.Y / 2 + 1, math.random(-20, 20) / 10)
	gui.AlwaysOnTop = true
	gui.Parent = body

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.Text = "-" .. MeteorConfig.FormatNumber(damage)
	label.TextColor3 = Color3.fromRGB(255, 90, 80)
	label.TextStrokeTransparency = 0.2
	label.Parent = gui

	local info = TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(gui, info, { StudsOffsetWorldSpace = gui.StudsOffsetWorldSpace + Vector3.new(0, 4, 0) }):Play()
	TweenService:Create(label, info, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	task.delay(0.85, function()
		gui:Destroy()
	end)
end

function Mining.Init()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local mineRemote = remotes:WaitForChild("MineMeteor") :: RemoteEvent
	local hitRemote = remotes:WaitForChild("MeteorHit") :: RemoteEvent

	local function watch(container: Instance)
		for _, child in container:GetChildren() do
			hookTool(child, mineRemote)
		end
		container.ChildAdded:Connect(function(child)
			hookTool(child, mineRemote)
		end)
	end

	local function watchCharacter(character: Model)
		watch(character)
	end
	if player.Character then
		watchCharacter(player.Character)
	end
	player.CharacterAdded:Connect(watchCharacter)

	local backpack = player:FindFirstChildOfClass("Backpack")
	if backpack then
		watch(backpack)
	end
	player.ChildAdded:Connect(function(child)
		if child:IsA("Backpack") then
			watch(child)
		end
	end)

	hitRemote.OnClientEvent:Connect(function(meteor: Instance, damage: number, minerId: number)
		if not meteor:IsA("Model") or not meteor.Parent then
			return
		end
		shake(meteor)
		flash(meteor)
		if minerId == player.UserId then
			floatingText(meteor, damage)
		end
	end)
end

return Mining
