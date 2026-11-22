--!strict
-- Client-side mining feedback: meteor shake + white flash on every hit,
-- plus smooth client-side orbiting shards (SolarRelic) and pulsing cores (AmethystGeode).
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MeteorConfig = require(Shared:WaitForChild("MeteorConfig"))
local RigPoseController = require(script.Parent.RigPoseController)

local Mining = {}

local shaking: { [Model]: boolean } = {}
local activeMeteors: { [Model]: boolean } = {}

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
			meteor:PivotTo(origin * CFrame.new(math.random() * 0.44 - 0.22, 0, math.random() * 0.44 - 0.22))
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

local function trackMeteor(inst: Instance)
	if inst:IsA("Model") then
		activeMeteors[inst] = true
	end
end

local function untrackMeteor(inst: Instance)
	if inst:IsA("Model") then
		activeMeteors[inst] = nil
	end
end

local function updateAmbientEffects(now: number)
	for meteor in activeMeteors do
		if not meteor.Parent then
			activeMeteors[meteor] = nil
			continue
		end
		local body = meteor.PrimaryPart
		if not body then
			continue
		end

		-- Smoothly orbit floating shards (e.g. SolarRelic golden shards)
		local orbitFolder = meteor:FindFirstChild("OrbitShards")
		if orbitFolder then
			local center = body.Position
			for _, shard in orbitFolder:GetChildren() do
				if shard:IsA("BasePart") then
					local radius = shard:GetAttribute("OrbitRadius")
					local speed = shard:GetAttribute("OrbitSpeed")
					local baseAngle = shard:GetAttribute("OrbitAngle")
					local baseHeight = shard:GetAttribute("OrbitHeight")
					local bobAmp = shard:GetAttribute("OrbitBob")
					if type(radius) == "number" and type(speed) == "number" and type(baseAngle) == "number" then
						local h = if type(baseHeight) == "number" then baseHeight else 0.4
						local bob = if type(bobAmp) == "number" then bobAmp else 0.22
						local angle = baseAngle + now * speed
						local yOff = h + math.sin(now * 2.4 + baseAngle) * bob
						local pos = center + Vector3.new(math.cos(angle) * radius, yOff, math.sin(angle) * radius)
						shard.CFrame = CFrame.new(pos) * CFrame.Angles(now * 1.3 + baseAngle, angle + math.pi * 0.5, math.sin(now * 1.7 + baseAngle) * 0.45)
					end
				end
			end
		end

		-- Subtle glow pulse on pulsing cores (e.g. AmethystGeode)
		local core = meteor:FindFirstChild("Core")
		if core then
			local pulsePart = core:FindFirstChild("PulseCorePart")
			if pulsePart and pulsePart:IsA("BasePart") then
				local baseSize = pulsePart:GetAttribute("BaseSize")
				if typeof(baseSize) == "Vector3" then
					local scale = 1 + 0.08 * math.sin(now * 4.2)
					pulsePart.Size = baseSize * scale
				end
			end
		end
	end
end

function Mining.Init()
	RigPoseController.Init()

	for _, inst in CollectionService:GetTagged(MeteorConfig.Tag) do
		trackMeteor(inst)
	end
	CollectionService:GetInstanceAddedSignal(MeteorConfig.Tag):Connect(trackMeteor)
	CollectionService:GetInstanceRemovedSignal(MeteorConfig.Tag):Connect(untrackMeteor)

	RunService.RenderStepped:Connect(function()
		updateAmbientEffects(os.clock())
	end)

	local hitRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("MeteorHit") :: RemoteEvent
	hitRemote.OnClientEvent:Connect(function(meteor: Instance, miningPlayer: Instance?)
		if typeof(miningPlayer) == "Instance" and miningPlayer:IsA("Player") then
			RigPoseController.NotifyHit(miningPlayer)
		end
		if not meteor:IsA("Model") or not meteor.Parent then
			return
		end
		shake(meteor)
		flash(meteor)
	end)
end

return Mining
