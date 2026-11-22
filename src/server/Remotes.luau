--!strict
-- Gets (or creates) a RemoteEvent in ReplicatedStorage/Remotes
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = {}

function Remotes.Get(name: string): RemoteEvent
	local folder = ReplicatedStorage:FindFirstChild("Remotes")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Remotes"
		folder.Parent = ReplicatedStorage
	end
	local remote = (folder :: Instance):FindFirstChild(name)
	if not remote then
		remote = Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = folder
	end
	return remote :: RemoteEvent
end

return Remotes
