--!strict
-- Unified server-authoritative Player Progress persistence ("PlayerProgress_LAUNCH_V1"):
-- Persists Cash, Strength, BaseLevel, TrainingLevel (Rock), SpeedLevel, OwnedPickaxes,
-- EquippedPickaxeId, Inventory (Orbs + Gobblers + any incubating Orbs on leave), and ActiveGobblers.
-- Saves on Players.PlayerRemoving, periodic auto-save (~75s), and game:BindToClose (with parallel wait).
-- Every DataStoreService call is pcall-protected so Studio never errors when API Services are disabled.
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BaseUpgradeConfig = require(Shared:WaitForChild("BaseUpgradeConfig"))
local GooberConfig = require(Shared:WaitForChild("GooberConfig"))
local MeteorConfig = require(Shared:WaitForChild("MeteorConfig"))
local PickaxeConfig = require(Shared:WaitForChild("PickaxeConfig"))
local SpeedConfig = require(Shared:WaitForChild("SpeedConfig"))
local TrainingConfig = require(Shared:WaitForChild("TrainingConfig"))
local ZoneConfig = require(Shared:WaitForChild("ZoneConfig"))

local BaseGoobers = require(script.Parent.BaseGoobers)
local BaseUpgrade = require(script.Parent.BaseUpgrade)
local CoreInventory = require(script.Parent.CoreInventory)
local DevDataReset = require(script.Parent.DevDataReset)
local Incubator = require(script.Parent.Incubator)
local PotionService = require(script.Parent.PotionService)

local DATASTORE_NAME = "PlayerProgress_LAUNCH_V1"
local AUTO_SAVE_INTERVAL = 75
local MAX_INVENTORY_SAVE = 250
local MAX_ACTIVE_SAVE = 20

type SavedItem = {
	Id: string,
	ItemKind: CoreInventory.ItemKind,
	ZoneIndex: number,
	MeteorId: number,
	MeteorType: string,
	Rarity: MeteorConfig.Rarity,
	SizeLevel: number,
	Name: string?,
	CashPerSec: number?,
}

type PlayerProgressPayload = {
	Version: number,
	Cash: number,
	Strength: number,
	BaseLevel: number,
	TrainingLevel: number,
	SpeedLevel: number,
	OwnedPickaxes: { string },
	EquippedPickaxeId: string,
	Inventory: { SavedItem },
	ActiveGobblers: { SavedItem },
	Potions: { [string]: number }?,
	SavedAt: number,
}

local PlayerDataService = {}

local progressStore: DataStore? = nil
do
	local ok, store = pcall(function()
		return DataStoreService:GetDataStore(DATASTORE_NAME)
	end)
	if ok and store then
		progressStore = store :: DataStore
	end
end

local loadedByUserId: { [number]: boolean } = {}
local loadFailedByUserId: { [number]: boolean } = {}
local savedOnLeaveByUserId: { [number]: boolean } = {}
local initialized = false

local function getStoreKey(userId: number): string
	return "progress_" .. tostring(userId)
end

local function isFiniteNumber(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function sanitizeItem(raw: any, forcedKind: CoreInventory.ItemKind?): CoreInventory.CoreItem?
	if type(raw) ~= "table" then
		return nil
	end
	local kind: any = forcedKind or raw.ItemKind
	if kind ~= "Core" and kind ~= "Goober" then
		return nil
	end
	if not isFiniteNumber(raw.ZoneIndex) or not isFiniteNumber(raw.MeteorId) or not isFiniteNumber(raw.SizeLevel) then
		return nil
	end
	if type(raw.MeteorType) ~= "string" or raw.MeteorType == "" then
		return nil
	end
	if type(raw.Rarity) ~= "string" or raw.Rarity == "" then
		return nil
	end

	local zoneIndex = math.max(1, math.floor(raw.ZoneIndex))
	local meteorId = math.max(1, math.floor(raw.MeteorId))
	local sizeLevel = ZoneConfig.ClampSize(raw.SizeLevel)
	local meteorType = raw.MeteorType
	local rarity = raw.Rarity :: MeteorConfig.Rarity

	local displayName: string? = if type(raw.Name) == "string" and raw.Name ~= "" then raw.Name else nil
	local cashPerSec: number? = nil
	if kind == "Goober" then
		displayName = displayName or GooberConfig.GetDisplayName(zoneIndex, meteorId, meteorType)
		cashPerSec = GooberConfig.CalculateCashPerSec(zoneIndex, rarity, sizeLevel, meteorType)
	elseif meteorType == "MagicOrb" then
		displayName = "Magic Orb"
	end

	return {
		Id = if type(raw.Id) == "string" then raw.Id else "",
		ItemKind = kind :: CoreInventory.ItemKind,
		ZoneIndex = zoneIndex,
		MeteorId = meteorId,
		MeteorType = meteorType,
		Rarity = rarity,
		SizeLevel = sizeLevel,
		Name = displayName,
		CashPerSec = cashPerSec,
	}
end

local function serializeItem(item: CoreInventory.CoreItem): SavedItem
	return {
		Id = item.Id,
		ItemKind = item.ItemKind,
		ZoneIndex = item.ZoneIndex,
		MeteorId = item.MeteorId,
		MeteorType = item.MeteorType,
		Rarity = item.Rarity,
		SizeLevel = ZoneConfig.ClampSize(item.SizeLevel),
		Name = item.Name,
		CashPerSec = item.CashPerSec,
	}
end

local function parseOwnedPickaxesCsv(player: Player): { string }
	local result: { string } = {}
	local seen: { [string]: boolean } = {}

	local rawCsv = player:GetAttribute("OwnedPickaxesCsv")
	if type(rawCsv) == "string" and rawCsv ~= "" then
		for token in string.gmatch(rawCsv, "[^,]+") do
			if PickaxeConfig.ById[token] ~= nil and not seen[token] then
				seen[token] = true
				table.insert(result, token)
			end
		end
	end

	local equipped = player:GetAttribute("EquippedPickaxeId")
	if type(equipped) == "string" and PickaxeConfig.ById[equipped] ~= nil and not seen[equipped] then
		seen[equipped] = true
		table.insert(result, equipped)
	end

	if not seen[PickaxeConfig.DefaultId] then
		table.insert(result, PickaxeConfig.DefaultId)
	end

	return result
end

local function buildPayload(player: Player, includeIncubatingOrbs: boolean): PlayerProgressPayload
	local leaderstats = player:FindFirstChild("leaderstats")
	local cashInst = leaderstats and leaderstats:FindFirstChild("Cash")
	local strengthInst = leaderstats and leaderstats:FindFirstChild("Strength")

	local cash = if cashInst and (cashInst:IsA("NumberValue") or cashInst:IsA("IntValue")) and isFiniteNumber(cashInst.Value)
		then math.max(0, math.floor(cashInst.Value))
		else 0
	local strength = if strengthInst
			and (strengthInst:IsA("NumberValue") or strengthInst:IsA("IntValue"))
			and isFiniteNumber(strengthInst.Value)
		then math.max(0, math.floor(strengthInst.Value))
		else 0

	local baseLevel = BaseUpgrade.GetLevel(player)

	local rawTrainingLevel = player:GetAttribute("TrainingLevel")
	local trainingLevel = if isFiniteNumber(rawTrainingLevel)
		then math.clamp(math.floor(rawTrainingLevel :: number), 1, TrainingConfig.MAX_LEVEL)
		else 1

	local speedLevel = SpeedConfig.ClampLevel(player:GetAttribute("SpeedLevel"))

	local ownedPickaxes = parseOwnedPickaxesCsv(player)
	local rawEquipped = player:GetAttribute("EquippedPickaxeId")
	local equippedPickaxeId = if type(rawEquipped) == "string" and PickaxeConfig.ById[rawEquipped] ~= nil
		then rawEquipped
		else PickaxeConfig.DefaultId

	-- Inventory (Orbs + Gobblers)
	local invList: { SavedItem } = {}
	for _, item in CoreInventory.GetAllForSave(player) do
		if #invList >= MAX_INVENTORY_SAVE then
			break
		end
		table.insert(invList, serializeItem(item))
	end

	-- On leave/shutdown, also preserve any Orbs currently incubating on the plot so nothing is lost
	if includeIncubatingOrbs then
		for _, core in Incubator.GetIncubatingCoresForSave(player) do
			if #invList >= MAX_INVENTORY_SAVE then
				break
			end
			table.insert(invList, serializeItem(core))
		end
	end

	-- Active Gobblers currently living on the player's plot
	local activeList: { SavedItem } = {}
	for _, item in BaseGoobers.GetActiveItemsForSave(player) do
		if #activeList >= MAX_ACTIVE_SAVE then
			break
		end
		table.insert(activeList, serializeItem(item))
	end

	return {
		Version = 1,
		Cash = cash,
		Strength = strength,
		BaseLevel = baseLevel,
		TrainingLevel = trainingLevel,
		SpeedLevel = speedLevel,
		OwnedPickaxes = ownedPickaxes,
		EquippedPickaxeId = equippedPickaxeId,
		Inventory = invList,
		ActiveGobblers = activeList,
		Potions = PotionService.GetInventoryForSave(player),
		SavedAt = os.time(),
	}
end

local function savePlayerNow(player: Player, isLeaving: boolean): boolean
	local userId = player.UserId
	if userId <= 0 or not progressStore or DevDataReset.IsSaveSuppressed(userId) then
		return false
	end
	if not loadedByUserId[userId] or loadFailedByUserId[userId] then
		return false
	end
	if isLeaving then
		if savedOnLeaveByUserId[userId] then
			return true
		end
		savedOnLeaveByUserId[userId] = true
	end

	local payload = buildPayload(player, isLeaving)
	local store = progressStore :: DataStore
	local key = getStoreKey(userId)

	local maxAttempts = if isLeaving then 2 else 1
	for attempt = 1, maxAttempts do
		local ok, err = pcall(function()
			store:SetAsync(key, payload)
		end)
		if ok then
			return true
		end
		warn(string.format("[PlayerDataService] Save attempt %d failed for %s (%d): %s", attempt, player.Name, userId, tostring(err)))
		if attempt < maxAttempts then
			task.wait(0.4)
		end
	end

	if isLeaving then
		savedOnLeaveByUserId[userId] = nil
	end
	return false
end

local function loadPlayer(player: Player)
	local userId = player.UserId
	DevDataReset.WaitForPreloadReset(userId)
	if not player.Parent then
		return
	end
	loadedByUserId[userId] = nil
	loadFailedByUserId[userId] = nil
	savedOnLeaveByUserId[userId] = nil

	if userId <= 0 or not progressStore then
		loadedByUserId[userId] = true
		return
	end

	local store = progressStore :: DataStore
	local ok, saved = pcall(function()
		return store:GetAsync(getStoreKey(userId))
	end)

	if not player.Parent then
		return
	end

	if not ok then
		loadFailedByUserId[userId] = true
		warn(string.format("[PlayerDataService] Failed to load progress for %s (%d): %s", player.Name, userId, tostring(saved)))
		return
	end

	loadedByUserId[userId] = true

	if type(saved) ~= "table" then
		return
	end

	-- 1) Cash & Strength
	local leaderstats = player:FindFirstChild("leaderstats") or player:WaitForChild("leaderstats", 10)
	if not player.Parent then
		return
	end
	if leaderstats then
		local cashVal = leaderstats:FindFirstChild("Cash")
		if cashVal and cashVal:IsA("NumberValue") and isFiniteNumber(saved.Cash) and saved.Cash > 0 then
			cashVal.Value += math.floor(saved.Cash)
		end
		local strengthVal = leaderstats:FindFirstChild("Strength")
		if strengthVal and strengthVal:IsA("NumberValue") and isFiniteNumber(saved.Strength) and saved.Strength > 0 then
			strengthVal.Value += math.floor(saved.Strength)
		end
	end

	-- 2) Base / Pen Level (restore BEFORE ActiveGobblers so MaxGobblers matches)
	if isFiniteNumber(saved.BaseLevel) and saved.BaseLevel > 1 then
		BaseUpgrade.RestoreLevel(player, math.clamp(math.floor(saved.BaseLevel), 1, BaseUpgradeConfig.MAX_LEVEL))
	end

	-- 3) Training Rock Level
	if isFiniteNumber(saved.TrainingLevel) and saved.TrainingLevel > 1 then
		local levelToRestore = math.clamp(math.floor(saved.TrainingLevel), 1, TrainingConfig.MAX_LEVEL)
		task.spawn(function()
			local restoreFn = ServerStorage:WaitForChild("RestoreTrainingRockLevel", 5)
			if restoreFn and restoreFn:IsA("BindableFunction") and player.Parent then
				pcall(function()
					restoreFn:Invoke(player, levelToRestore)
				end)
			end
		end)
	end

	-- 4) Owned Pickaxes, Equipped Pickaxe & Walk Speed Level
	task.spawn(function()
		local restoreShopFn = ServerStorage:WaitForChild("RestorePickaxeShopData", 5)
		if restoreShopFn and restoreShopFn:IsA("BindableFunction") and player.Parent then
			pcall(function()
				restoreShopFn:Invoke(player, saved.OwnedPickaxes, saved.EquippedPickaxeId, saved.SpeedLevel)
			end)
		end
	end)

	-- 5) Inventory (Orbs & Gobblers)
	if type(saved.Inventory) == "table" and #saved.Inventory > 0 then
		local invItems: { CoreInventory.CoreItem } = {}
		for _, raw in saved.Inventory do
			local clean = sanitizeItem(raw, nil)
			if clean then
				table.insert(invItems, clean)
			end
		end
		if #invItems > 0 then
			CoreInventory.RestoreLoadedItems(player, invItems)
		end
	end

	-- 6) Active Gobblers on Plot
	if type(saved.ActiveGobblers) == "table" and #saved.ActiveGobblers > 0 then
		local activeItems: { CoreInventory.CoreItem } = {}
		for _, raw in saved.ActiveGobblers do
			local clean = sanitizeItem(raw, "Goober")
			if clean then
				table.insert(activeItems, clean)
			end
		end
		if #activeItems > 0 then
			BaseGoobers.RestoreActiveItems(player, activeItems)
		end
	end

	-- 7) Stackable Potions in Backpack -> Items
	if type(saved.Potions) == "table" then
		PotionService.RestoreInventory(player, saved.Potions)
	end
end

function PlayerDataService.SaveNow(player: Player): boolean
	return savePlayerNow(player, false)
end

function PlayerDataService.Init()
	if initialized then
		return
	end
	initialized = true

	DevDataReset.RegisterCacheReset("PlayerDataService", function(userId: number)
		loadedByUserId[userId] = nil
		loadFailedByUserId[userId] = nil
		savedOnLeaveByUserId[userId] = nil
	end)

	Players.PlayerAdded:Connect(function(player: Player)
		task.spawn(loadPlayer, player)
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(loadPlayer, player)
	end

	Players.PlayerRemoving:Connect(function(player: Player)
		local uid = player.UserId
		savePlayerNow(player, true)
		loadedByUserId[uid] = nil
		loadFailedByUserId[uid] = nil
	end)

	-- Periodic auto-save (~75s) for all loaded online players
	task.spawn(function()
		while true do
			task.wait(AUTO_SAVE_INTERVAL)
			for _, player in Players:GetPlayers() do
				if loadedByUserId[player.UserId] and not loadFailedByUserId[player.UserId] then
					task.spawn(savePlayerNow, player, false)
				end
			end
		end
	end)

	-- Full parallel save on server shutdown / Studio Play stop
	game:BindToClose(function()
		local playersToSave: { Player } = {}
		for _, player in Players:GetPlayers() do
			local uid = player.UserId
			if loadedByUserId[uid] and not loadFailedByUserId[uid] and not savedOnLeaveByUserId[uid] then
				table.insert(playersToSave, player)
			end
		end
		if #playersToSave == 0 then
			return
		end

		local remaining = #playersToSave
		for _, player in playersToSave do
			task.spawn(function()
				savePlayerNow(player, true)
				remaining -= 1
			end)
		end

		local deadline = os.clock() + 6.0
		while remaining > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

return PlayerDataService
