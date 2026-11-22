--!strict
-- Server-authoritative core inventory + automatic Safe Zone securing loop (0.2s polling, no .Touched).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MeteorConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MeteorConfig"))
local Remotes = require(script.Parent.Remotes)
local RockCarry = require(script.Parent.RockCarry)

export type CoreItem = {
	Id: string,
	ZoneIndex: number,
	MeteorId: number,
	MeteorType: string,
	Rarity: MeteorConfig.Rarity,
	SizeLevel: number,
}

local MAX_CORES = 20
local SAFE_ZONE_POLL_INTERVAL = 0.2

local CoreInventory = {}

local inventories: { [Player]: { CoreItem } } = {}
local lastFullNotice: { [Player]: number } = {}
local nextCoreSeq = 0
local initialized = false

local inventoryUpdatedRemote: RemoteEvent? = nil
local coreSecuredRemote: RemoteEvent? = nil
local noticeRemote: RemoteEvent? = nil

local function getOrCreateList(player: Player): { CoreItem }
	local list = inventories[player]
	if not list then
		list = {}
		inventories[player] = list
	end
	return list
end

local function cloneList(list: { CoreItem }): { CoreItem }
	local copy: { CoreItem } = table.create(#list)
	for i, item in list do
		copy[i] = {
			Id = item.Id,
			ZoneIndex = item.ZoneIndex,
			MeteorId = item.MeteorId,
			MeteorType = item.MeteorType,
			Rarity = item.Rarity,
			SizeLevel = item.SizeLevel,
		}
	end
	return copy
end

function CoreInventory.Sync(player: Player)
	if not player.Parent or not inventoryUpdatedRemote then
		return
	end
	inventoryUpdatedRemote:FireClient(player, cloneList(getOrCreateList(player)))
end

function CoreInventory.GetAll(player: Player): { CoreItem }
	return cloneList(getOrCreateList(player))
end

function CoreInventory.GetCount(player: Player): number
	return #getOrCreateList(player)
end

function CoreInventory.GetById(player: Player, coreId: string): CoreItem?
	for _, item in getOrCreateList(player) do
		if item.Id == coreId then
			return item
		end
	end
	return nil
end

function CoreInventory.Add(player: Player, zoneIndex: number, meteorId: number, sizeLevel: number): (CoreItem?, string?)
	local list = getOrCreateList(player)
	if #list >= MAX_CORES then
		return nil, "InventoryFull"
	end

	local cfg = MeteorConfig.Get(zoneIndex, meteorId)
	if not cfg then
		return nil, "InvalidMeteor"
	end

	nextCoreSeq += 1
	local item: CoreItem = {
		Id = "core_" .. tostring(nextCoreSeq),
		ZoneIndex = zoneIndex,
		MeteorId = meteorId,
		MeteorType = cfg.VisualKey or cfg.GooberName,
		Rarity = cfg.Rarity,
		SizeLevel = math.clamp(math.round(sizeLevel), 1, 1000),
	}

	table.insert(list, item)
	CoreInventory.Sync(player)
	return item, nil
end

function CoreInventory.RemoveById(player: Player, coreId: string): CoreItem?
	local list = getOrCreateList(player)
	for i, item in list do
		if item.Id == coreId then
			table.remove(list, i)
			CoreInventory.Sync(player)
			return item
		end
	end
	return nil
end

function CoreInventory.RemoveFirst(player: Player): CoreItem?
	local list = getOrCreateList(player)
	if #list == 0 then
		return nil
	end
	local item = table.remove(list, 1)
	CoreInventory.Sync(player)
	return item
end

local function readSafeZoneBounds(): (number, number, number, number)
	local spawnFolder = workspace:FindFirstChild("SpawnZone")
	if spawnFolder then
		local minX = spawnFolder:GetAttribute("MinX")
		local maxX = spawnFolder:GetAttribute("MaxX")
		local minZ = spawnFolder:GetAttribute("MinZ")
		local maxZ = spawnFolder:GetAttribute("MaxZ")
		if type(minX) == "number" and type(maxX) == "number" and type(minZ) == "number" and type(maxZ) == "number" then
			return minX, maxX, minZ, maxZ
		end
	end
	return -115, 115, -90, 90
end

local function isInsideBounds(pos: Vector3, minX: number, maxX: number, minZ: number, maxZ: number): boolean
	return pos.X >= minX and pos.X <= maxX and pos.Z >= minZ and pos.Z <= maxZ
end

local function secureCarriedCore(player: Player)
	local rawZone = player:GetAttribute("CarriedRockZone")
	local rawMeteorId = player:GetAttribute("CarriedRockId")
	local rawSizeLevel = player:GetAttribute("CarriedRockSizeLevel")
	if type(rawZone) ~= "number" or type(rawMeteorId) ~= "number" then
		return
	end
	local sizeLevel = if type(rawSizeLevel) == "number" then rawSizeLevel else 1

	local list = getOrCreateList(player)
	if #list >= MAX_CORES then
		local now = os.clock()
		if now - (lastFullNotice[player] or 0) > 2.5 then
			lastFullNotice[player] = now
			if noticeRemote then
				noticeRemote:FireClient(player, "Inventory full! (" .. tostring(MAX_CORES) .. "/" .. tostring(MAX_CORES) .. ")")
			end
		end
		return
	end

	-- End Carry Mode first (removes overhead core, clears CarriedRock* attributes, restores WalkSpeed & HUD)
	RockCarry.Clear(player)

	local added = CoreInventory.Add(player, rawZone, rawMeteorId, sizeLevel)
	if added and coreSecuredRemote and player.Parent then
		coreSecuredRemote:FireClient(player)
	end
end

function CoreInventory.Init()
	if initialized then
		return
	end
	initialized = true

	inventoryUpdatedRemote = Remotes.Get("InventoryUpdated")
	coreSecuredRemote = Remotes.Get("CoreSecured")
	noticeRemote = Remotes.Get("Notice")
	local requestInventoryRemote = Remotes.Get("RequestInventory")

	Players.PlayerAdded:Connect(function(player: Player)
		getOrCreateList(player)
		CoreInventory.Sync(player)
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		inventories[player] = nil
		lastFullNotice[player] = nil
	end)

	for _, player in Players:GetPlayers() do
		getOrCreateList(player)
		CoreInventory.Sync(player)
	end

	requestInventoryRemote.OnServerEvent:Connect(function(player: Player)
		CoreInventory.Sync(player)
	end)

	-- Lightweight 0.2s Safe Zone polling loop for carrying players
	task.spawn(function()
		while workspace:GetAttribute("MapReady") ~= true do
			task.wait(0.1)
		end

		while true do
			task.wait(SAFE_ZONE_POLL_INTERVAL)
			local minX, maxX, minZ, maxZ = readSafeZoneBounds()

			for _, player in Players:GetPlayers() do
				if not RockCarry.IsCarrying(player) then
					continue
				end
				local character = player.Character
				local hrp = character and character:FindFirstChild("HumanoidRootPart")
				local humanoid = character and character:FindFirstChildOfClass("Humanoid")
				if not (hrp and hrp:IsA("BasePart") and humanoid and humanoid.Health > 0) then
					continue
				end
				if isInsideBounds(hrp.Position, minX, maxX, minZ, maxZ) then
					secureCarriedCore(player)
				end
			end
		end
	end)
end

return CoreInventory
