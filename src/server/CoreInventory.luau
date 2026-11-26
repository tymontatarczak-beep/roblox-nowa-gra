--!strict
-- Server-authoritative inventory for both Meteor Cores ("Core") and hatched Goobers ("Goober"),
-- plus automatic Safe Zone securing loop (0.2s polling, no .Touched).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MeteorConfig = require(Shared:WaitForChild("MeteorConfig"))
local GooberConfig = require(Shared:WaitForChild("GooberConfig"))
local ZoneConfig = require(Shared:WaitForChild("ZoneConfig"))
local Remotes = require(script.Parent.Remotes)
local RockCarry = require(script.Parent.RockCarry)
local GobblerIndex = require(script.Parent.GobblerIndex)

export type ItemKind = "Core" | "Goober"

export type CoreItem = {
	Id: string,
	ItemKind: ItemKind,
	ZoneIndex: number,
	MeteorId: number,
	MeteorType: string,
	Rarity: MeteorConfig.Rarity,
	SizeLevel: number, -- Server-only secret stat (never displayed to players)
	Name: string?,
	CashPerSec: number?,
}

export type ClientInventoryItem = {
	Id: string,
	ItemKind: ItemKind,
	ZoneIndex: number,
	MeteorId: number,
	MeteorType: string,
	Rarity: MeteorConfig.Rarity,
	Name: string?,
	CashPerSec: number?,
	WeightKg: number,
	SellPrice: number,
}

local InventoryConfig = require(Shared:WaitForChild("InventoryConfig"))
local MAX_GOBBLERS = InventoryConfig.MaxGobblers
local MAX_ORBS = InventoryConfig.MaxOrbs
local SAFE_ZONE_POLL_INTERVAL = 0.2

local CoreInventory = {}

local inventories: { [Player]: { CoreItem } } = {}
local lastSnapshotByUserId: { [number]: { CoreItem } } = {}
local lastFullNotice: { [Player]: number } = {}
local nextItemSeq = 0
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
			ItemKind = item.ItemKind,
			ZoneIndex = item.ZoneIndex,
			MeteorId = item.MeteorId,
			MeteorType = item.MeteorType,
			Rarity = item.Rarity,
			SizeLevel = item.SizeLevel,
			Name = item.Name,
			CashPerSec = item.CashPerSec,
		}
	end
	return copy
end

-- Client payload strips raw SizeLevel, exposing derived WeightKg and SellPrice for the Sell Shop.
-- ZoneWeightMult is applied ONLY to hatched Goobers; unhatched Orbs (Cores) keep their base 1..10,000 meteor size.
local function cloneListForClient(list: { CoreItem }): { ClientInventoryItem }
	local copy: { ClientInventoryItem } = table.create(#list)
	for i, item in list do
		local weightKg = if item.ItemKind == "Goober"
			then GooberConfig.CalculateWeightKg(item.SizeLevel, item.ZoneIndex)
			else ZoneConfig.ClampSize(item.SizeLevel)
		copy[i] = {
			Id = item.Id,
			ItemKind = item.ItemKind,
			ZoneIndex = item.ZoneIndex,
			MeteorId = item.MeteorId,
			MeteorType = item.MeteorType,
			Rarity = item.Rarity,
			Name = item.Name,
			CashPerSec = item.CashPerSec,
			WeightKg = weightKg,
			SellPrice = GooberConfig.CalculateSellPrice(
				item.ItemKind,
				item.ZoneIndex,
				item.Rarity,
				item.SizeLevel,
				item.CashPerSec,
				item.MeteorType
			),
		}
	end
	return copy
end

function CoreInventory.Sync(player: Player, pendingRevealId: string?)
	if not player.Parent or not inventoryUpdatedRemote then
		return
	end
	inventoryUpdatedRemote:FireClient(player, cloneListForClient(getOrCreateList(player)), pendingRevealId)
end

function CoreInventory.GetAll(player: Player): { CoreItem }
	return cloneList(getOrCreateList(player))
end

-- Race-safe snapshot for DataStore persistence (works even if PlayerRemoving already ran here first).
function CoreInventory.GetAllForSave(player: Player): { CoreItem }
	local live = inventories[player]
	if live then
		return cloneList(live)
	end
	local cached = lastSnapshotByUserId[player.UserId]
	if cached then
		return cloneList(cached)
	end
	return {}
end

-- Restores persisted Cores and Goobers into the player's inventory on join.
function CoreInventory.RestoreLoadedItems(player: Player, items: { CoreItem })
	if not player.Parent then
		return
	end
	local list = getOrCreateList(player)
	local existingIds: { [string]: boolean } = {}
	for _, existing in list do
		existingIds[existing.Id] = true
	end

	for _, raw in items do
		local id = raw.Id
		if type(id) ~= "string" or id == "" or existingIds[id] then
			nextItemSeq += 1
			id = (if raw.ItemKind == "Goober" then "goober_" else "core_") .. tostring(nextItemSeq)
		end
		existingIds[id] = true
		table.insert(list, {
			Id = id,
			ItemKind = raw.ItemKind,
			ZoneIndex = raw.ZoneIndex,
			MeteorId = raw.MeteorId,
			MeteorType = raw.MeteorType,
			Rarity = raw.Rarity,
			SizeLevel = ZoneConfig.ClampSize(raw.SizeLevel),
			Name = raw.Name,
			CashPerSec = raw.CashPerSec,
		})
	end

	CoreInventory.Sync(player)
end

function CoreInventory.GetCount(player: Player): number
	return #getOrCreateList(player)
end

function CoreInventory.GetCountByKind(player: Player, kind: ItemKind): number
	local n = 0
	for _, item in getOrCreateList(player) do
		if item.ItemKind == kind then
			n += 1
		end
	end
	return n
end

function CoreInventory.IsFull(player: Player, kind: ItemKind): boolean
	local limit = if kind == "Goober" then MAX_GOBBLERS else MAX_ORBS
	return CoreInventory.GetCountByKind(player, kind) >= limit
end

function CoreInventory.GetFullMessage(kind: ItemKind): string
	if kind == "Goober" then
		return string.format("🎒 Gobbler inventory full (%d/%d)! Place or sell some Gobblers!", MAX_GOBBLERS, MAX_GOBBLERS)
	end
	return string.format("🎒 Orb inventory full (%d/%d)! Place or sell some Orbs!", MAX_ORBS, MAX_ORBS)
end

function CoreInventory.GetById(player: Player, itemId: string): CoreItem?
	for _, item in getOrCreateList(player) do
		if item.Id == itemId then
			return item
		end
	end
	return nil
end

function CoreInventory.Add(player: Player, zoneIndex: number, meteorId: number, sizeLevel: number): (CoreItem?, string?)
	local list = getOrCreateList(player)
	if CoreInventory.IsFull(player, "Core") then
		return nil, "InventoryFull"
	end

	local cfg = MeteorConfig.Get(zoneIndex, meteorId)
	if not cfg then
		return nil, "InvalidMeteor"
	end

	nextItemSeq += 1
	local item: CoreItem = {
		Id = "core_" .. tostring(nextItemSeq),
		ItemKind = "Core",
		ZoneIndex = zoneIndex,
		MeteorId = meteorId,
		MeteorType = cfg.VisualKey or cfg.GooberName,
		Rarity = cfg.Rarity,
		SizeLevel = ZoneConfig.ClampSize(sizeLevel),
		Name = nil,
		CashPerSec = nil,
	}

	table.insert(list, item)
	CoreInventory.Sync(player)
	return item, nil
end

-- Adds a special Robux Shop Magic Orb directly into the player's Orb inventory (0s hatch cooldown).
function CoreInventory.AddMagicOrb(player: Player, sizeLevel: number, allowOverflow: boolean?): (CoreItem?, string?)
	local list = getOrCreateList(player)
	if not allowOverflow and CoreInventory.IsFull(player, "Core") then
		return nil, "InventoryFull"
	end

	nextItemSeq += 1
	local item: CoreItem = {
		Id = "core_" .. tostring(nextItemSeq),
		ItemKind = "Core",
		ZoneIndex = 2,
		MeteorId = 8,
		MeteorType = "MagicOrb",
		Rarity = "Cosmic",
		SizeLevel = ZoneConfig.ClampSize(sizeLevel),
		Name = "Magic Orb",
		CashPerSec = nil,
	}

	table.insert(list, item)
	CoreInventory.Sync(player)
	return item, nil
end

function CoreInventory.AddGoober(
	player: Player,
	zoneIndex: number,
	meteorId: number,
	sizeLevel: number,
	meteorTypeOverride: string?,
	rarityOverride: MeteorConfig.Rarity?,
	deferReveal: boolean?,
	allowOverflow: boolean?
): (CoreItem?, string?)
	local list = getOrCreateList(player)
	if not allowOverflow and CoreInventory.IsFull(player, "Goober") then
		return nil, "InventoryFull"
	end

	local cfg = MeteorConfig.Get(zoneIndex, meteorId)
	local meteorType = meteorTypeOverride or (if cfg then (cfg.VisualKey or cfg.GooberName) else "MossStone")
	local rarity: MeteorConfig.Rarity = rarityOverride or (if cfg then cfg.Rarity else "Common")
	local clampedSize = ZoneConfig.ClampSize(sizeLevel)
	local displayName = GooberConfig.GetDisplayName(zoneIndex, meteorId, meteorType)
	local cashPerSec = GooberConfig.CalculateCashPerSec(zoneIndex, rarity, clampedSize, meteorType)

	nextItemSeq += 1
	local item: CoreItem = {
		Id = "goober_" .. tostring(nextItemSeq),
		ItemKind = "Goober",
		ZoneIndex = zoneIndex,
		MeteorId = meteorId,
		MeteorType = meteorType,
		Rarity = rarity,
		SizeLevel = clampedSize,
		Name = displayName,
		CashPerSec = cashPerSec,
	}

	table.insert(list, item)
	GobblerIndex.RecordDiscovery(player, meteorType)
	CoreInventory.Sync(player, if deferReveal then item.Id else nil)
	return item, nil
end

function CoreInventory.RemoveById(player: Player, itemId: string): CoreItem?
	local list = getOrCreateList(player)
	for i, item in list do
		if item.Id == itemId then
			table.remove(list, i)
			CoreInventory.Sync(player)
			return item
		end
	end
	return nil
end

-- Removes only if the item exists AND is a Core (prevents placing Goobers on incubator pads).
function CoreInventory.RemoveCoreById(player: Player, coreId: string): CoreItem?
	local list = getOrCreateList(player)
	for i, item in list do
		if item.Id == coreId and item.ItemKind == "Core" then
			table.remove(list, i)
			CoreInventory.Sync(player)
			return item
		end
	end
	return nil
end

-- Removes only if the item exists AND is a Goober (for placing Goobers in base).
function CoreInventory.RemoveGooberById(player: Player, gooberId: string): CoreItem?
	local list = getOrCreateList(player)
	for i, item in list do
		if item.Id == gooberId and item.ItemKind == "Goober" then
			table.remove(list, i)
			CoreInventory.Sync(player)
			return item
		end
	end
	return nil
end

-- Removes multiple deduplicated items matching expectedKind in a single pass and syncs once.
function CoreInventory.RemoveBatchByIds(player: Player, itemIds: { string }, expectedKind: ItemKind): { CoreItem }
	local wantSet: { [string]: boolean } = {}
	for _, id in itemIds do
		if type(id) == "string" and id ~= "" then
			wantSet[id] = true
		end
	end

	local list = getOrCreateList(player)
	local removed: { CoreItem } = {}
	for i = #list, 1, -1 do
		local item = list[i]
		if wantSet[item.Id] and item.ItemKind == expectedKind then
			wantSet[item.Id] = nil
			table.insert(removed, item)
			table.remove(list, i)
		end
	end

	if #removed > 0 then
		CoreInventory.Sync(player)
	end
	return removed
end

-- Restores a previously placed Goober back into inventory, preserving its exact Id and stats.
function CoreInventory.RestoreGoober(player: Player, item: CoreItem): (CoreItem?, string?)
	local list = getOrCreateList(player)
	if CoreInventory.IsFull(player, "Goober") then
		return nil, "InventoryFull"
	end

	local restored: CoreItem = {
		Id = item.Id,
		ItemKind = "Goober",
		ZoneIndex = item.ZoneIndex,
		MeteorId = item.MeteorId,
		MeteorType = item.MeteorType,
		Rarity = item.Rarity,
		SizeLevel = item.SizeLevel,
		Name = item.Name,
		CashPerSec = item.CashPerSec,
	}

	table.insert(list, restored)
	CoreInventory.Sync(player)
	return restored, nil
end

-- Removes the first Core in inventory (skips Goobers).
function CoreInventory.RemoveFirstCore(player: Player): CoreItem?
	local list = getOrCreateList(player)
	for i, item in list do
		if item.ItemKind == "Core" then
			table.remove(list, i)
			CoreInventory.Sync(player)
			return item
		end
	end
	return nil
end

function CoreInventory.RemoveFirst(player: Player): CoreItem?
	return CoreInventory.RemoveFirstCore(player)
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

	if CoreInventory.IsFull(player, "Core") then
		local now = os.clock()
		if now - (lastFullNotice[player] or 0) > 2.5 then
			lastFullNotice[player] = now
			if noticeRemote then
				noticeRemote:FireClient(player, CoreInventory.GetFullMessage("Core"))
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
		lastSnapshotByUserId[player.UserId] = nil
		getOrCreateList(player)
		CoreInventory.Sync(player)
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		local uid = player.UserId
		local live = inventories[player]
		if live then
			lastSnapshotByUserId[uid] = cloneList(live)
			task.delay(15, function()
				if not Players:GetPlayerByUserId(uid) then
					lastSnapshotByUserId[uid] = nil
				end
			end)
		end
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
