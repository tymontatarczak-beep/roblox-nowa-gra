--!strict
-- Client-side mining feedback: meteor shake + white flash on every hit (server drives the mining itself).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local PickaxeSwing = require(script.Parent.PickaxeSwing)

local Mining = {}

local shaking: { [Model]: boolean } = {}

local function shake(meteor: Model)
	if shaking[meteor] then
		return
	end
	shaking[meteor] = true
	local origin = meteor:GetPivot()
	task.spawn(function()
		for _ = 1, 4 do
			if not meteor.Parent then
				break
			end
			meteor:PivotTo(origin * CFrame.new(math.random() * 0.5 - 0.25, 0, math.random() * 0.5 - 0.25))
			task.wait(0.04)
		end
		if meteor.Parent then
			meteor:PivotTo(origin)
		end
		shaking[meteor] = nil
	end)
end

local function flash(meteor: Model)
	local highlight = Instance.new("Highlight")
	highlight.FillColor = Color3.new(1, 1, 1)
	highlight.FillTransparency = 0.3
	highlight.OutlineTransparency = 1
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Parent = meteor
	local tween = TweenService:Create(highlight, TweenInfo.new(0.2), { FillTransparency = 1 })
	tween:Play()
	tween.Completed:Once(function()
		highlight:Destroy()
	end)
end

function Mining.Init()
	PickaxeSwing.Init()
	local hitRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("MeteorHit") :: RemoteEvent
	hitRemote.OnClientEvent:Connect(function(meteor: Instance, miningPlayer: Instance?)
		if typeof(miningPlayer) == "Instance" and miningPlayer:IsA("Player") then
			PickaxeSwing.NotifyHit(miningPlayer)
		end
		if not meteor:IsA("Model") or not meteor.Parent then
			return
		end
		shake(meteor)
		flash(meteor)
	end)
end

return Mining
