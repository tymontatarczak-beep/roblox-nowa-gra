-- Punkt wejścia klienta: HUD + wysyłanie TrainStrength po kliknięciu kilofem
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

require(script.Hud).Init()

local player = Players.LocalPlayer
local trainRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("TrainStrength") :: RemoteEvent

local hooked: { [Tool]: boolean } = {}

local function hookTool(child: Instance)
	if not child:IsA("Tool") or hooked[child] then
		return
	end
	hooked[child] = true
	child.Activated:Connect(function()
		trainRemote:FireServer()
	end)
	child.Destroying:Connect(function()
		hooked[child] = nil
	end)
end

local function watch(container: Instance)
	container.ChildAdded:Connect(hookTool)
	for _, child in container:GetChildren() do
		hookTool(child)
	end
end

watch(player:WaitForChild("Backpack"))
player.CharacterAdded:Connect(watch)
if player.Character then
	watch(player.Character)
end
-- Backpack jest tworzony od nowa przy respawnie
player.ChildAdded:Connect(function(child)
	if child:IsA("Backpack") then
		watch(child)
	end
end)
