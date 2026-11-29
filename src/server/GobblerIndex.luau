--!strict
-- Server-authoritative Gobbler Index system:
-- 1) Tracks discovered Gobblers & claimed per-Gobbler rewards (persisted via DataStore, safe in Studio).
-- 2) Automatically unlocks Gobblers via RecordDiscovery() whenever a player hatches/receives one.
-- 3) Validates & awards small Cash + Strength rewards on ClaimGobblerIndexReward (cannot double-claim).
-- 4) Computes completed zones and unlocks per-zone PvP Hammers
--    (EquippedHammerTier / IndexPickaxeAuraZone attributes, selectable per completed zone; 0 = Starter Hammer).
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GobblerIndexConfig = require(Shared:WaitForChild("GobblerIndexConfig"))
local DevDataReset = require(script.Parent.DevDataReset)
local Remotes = require(script.Parent.Remotes)

type PlayerIndexData = {
	Unlocked: { [string]: boolean },
	Claimed: { [string]: boolean },
	SelectedAuraZone: number?,
	Loaded: boolean,
	Dirty: boolean,
}

local DATASTORE_NAME = "GobblerIndex_LAUNCH_V1"
local AUTO_SAVE_INTERVAL = 75

local GobblerIndex = {}

local indexStore: DataStore? = nil
do
	local ok, store = pcall(function()
		return DataStoreService:GetDataStore(DATASTORE_NAME)
	end)
	if ok and store then
		indexStore = store :: DataStore
	end
end

local dataByPlayer: { [Player]: PlayerIndexData } = {}
local claimBusy: { [Player]: boolean } = {}
local saveScheduled: { [Player]: boolean } = {}
local initialized = false

local syncRemote: RemoteEvent? = nil
local requestRemote: RemoteEvent? = nil
local claimRemote: RemoteEvent? = nil
local claimResultRemote: RemoteEvent? = nil
local selectAuraRemote: RemoteEvent? = nil
local noticeRemote: RemoteEvent? = nil

local function getStoreKey(userId: number): string
	return "gobbler_index_" .. tostring(userId)
end

local function createEmptyData(): PlayerIndexData
	return {
		Unlocked = {},
		Claimed = {},
		SelectedAuraZone = nil,
		Loaded = false,
		Dirty = false,
	}
end

local function getOrCreateData(player: Player): PlayerIndexData
	local data = dataByPlayer[player]
	if not data then
		data = createEmptyData()
		dataByPlayer[player] = data
	end
	return data
end

local function computeCompletedZones(unlocked: { [string]: boolean }): ({ [number]: boolean }, number, number)
	local completed: { [number]: boolean } = {}
	local completedCount = 0
	local highestZone = 0

	for _, zoneData in GobblerIndexConfig.GetZones() do
		local allFound = #zoneData.Entries > 0
		for _, entry in zoneData.Entries do
			if not unlocked[entry.Key] then
				allFound = false
				break
			end
		end
		if allFound then
			completed[zoneData.ZoneIndex] = true
			completedCount += 1
			if zoneData.ZoneIndex > highestZone then
				highestZone = zoneData.ZoneIndex
			end
		end
	end

	return completed, completedCount, highestZone
end

local function resolveActiveAuraZone(data: PlayerIndexData, completed: { [number]: boolean }, highestZone: number): number
	if data.SelectedAuraZone ~= nil then
		if data.SelectedAuraZone == 0 then
			return 0
		end
		if completed[data.SelectedAuraZone] then
			return data.SelectedAuraZone
		end
	end
	return highestZone
end

local function applyPlayerAttributes(player: Player, data: PlayerIndexData): ({ [number]: boolean }, number, number)
	local completed, completedCount, highestZone = computeCompletedZones(data.Unlocked)
	local activeHammerTier = resolveActiveAuraZone(data, completed, highestZone)

	player:SetAttribute("IndexCompletedZones", completedCount)
	player:SetAttribute("EquippedHammerTier", activeHammerTier)
	player:SetAttribute("IndexPickaxeAuraZone", activeHammerTier)

	return completed, completedCount, activeHammerTier
end

local function buildSyncPayload(data: PlayerIndexData)
	local completed, completedCount, highestZone = computeCompletedZones(data.Unlocked)
	local activeAuraZone = resolveActiveAuraZone(data, completed, highestZone)

	local unlockedList: { string } = {}
	for key, isUnlocked in data.Unlocked do
		if isUnlocked then
			table.insert(unlockedList, key)
		end
	end

	local claimedList: { string } = {}
	for key, isClaimed in data.Claimed do
		if isClaimed then
			table.insert(claimedList, key)
		end
	end

	local completedList: { number } = {}
	for zoneIdx, isDone in completed do
		if isDone then
			table.insert(completedList, zoneIdx)
		end
	end
	table.sort(completedList)

	return {
		Unlocked = unlockedList,
		Claimed = claimedList,
		CompletedZones = completedList,
		CompletedCount = completedCount,
		ActiveAuraZone = activeAuraZone,
	}
end

local function syncToClient(player: Player)
	if not player.Parent or not syncRemote then
		return
	end
	local data = getOrCreateData(player)
	syncRemote:FireClient(player, buildSyncPayload(data))
end

local function serializeForSave(data: PlayerIndexData): { [string]: any }
	local unlockedList: { string } = {}
	for key, val in data.Unlocked do
		if val then
			table.insert(unlockedList, key)
		end
	end
	local claimedList: { string } = {}
	for key, val in data.Claimed do
		if val then
			table.insert(claimedList, key)
		end
	end
	return {
		Unlocked = unlockedList,
		Claimed = claimedList,
		SelectedAuraZone = data.SelectedAuraZone,
	}
end

local function savePlayerDataNow(player: Player)
	local data = dataByPlayer[player]
	if not data or not data.Dirty or not data.Loaded then
		return
	end
	if player.UserId <= 0 or not indexStore or DevDataReset.IsSaveSuppressed(player.UserId) then
		data.Dirty = false
		return
	end
	data.Dirty = false
	local payload = serializeForSave(data)
	local store = indexStore :: DataStore
	local ok = pcall(function()
		store:SetAsync(getStoreKey(player.UserId), payload)
	end)
	if not ok then
		data.Dirty = true
	end
end

local function scheduleSave(player: Player)
	local data = dataByPlayer[player]
	if not data then
		return
	end
	data.Dirty = true
	if saveScheduled[player] then
		return
	end
	saveScheduled[player] = true
	task.delay(4, function()
		saveScheduled[player] = nil
		if player.Parent and dataByPlayer[player] then
			savePlayerDataNow(player)
		end
	end)
end

local function loadPlayerData(player: Player)
	DevDataReset.WaitForPreloadReset(player.UserId)
	if not player.Parent then
		return
	end
	local data = getOrCreateData(player)
	applyPlayerAttributes(player, data)

	if player.UserId > 0 and indexStore then
		local store = indexStore :: DataStore
		local ok, saved = pcall(function()
			return store:GetAsync(getStoreKey(player.UserId))
		end)

		if ok and type(saved) == "table" then
			local rawUnlocked = (saved :: any).Unlocked
			if type(rawUnlocked) == "table" then
				for _, key in rawUnlocked do
					if type(key) == "string" and GobblerIndexConfig.GetEntry(key) ~= nil then
						data.Unlocked[key] = true
					end
				end
			end

			local rawClaimed = (saved :: any).Claimed
			if type(rawClaimed) == "table" then
				for _, key in rawClaimed do
					if type(key) == "string" and data.Unlocked[key] == true then
						data.Claimed[key] = true
					end
				end
			end

			local rawAura = (saved :: any).SelectedAuraZone
			if type(rawAura) == "number" and (rawAura == 0 or GobblerIndexConfig.GetZone(rawAura) ~= nil) then
				data.SelectedAuraZone = rawAura
			end
		end
	end

	data.Loaded = true
	if player.Parent then
		applyPlayerAttributes(player, data)
		syncToClient(player)
	end
end

local function grantLeaderstatsReward(player: Player, cashAmount: number, strengthAmount: number): boolean
	local leaderstats = player:FindFirstChild("leaderstats") or player:WaitForChild("leaderstats", 3)
	if not leaderstats then
		return false
	end

	local cashVal = leaderstats:FindFirstChild("Cash")
	local strengthVal = leaderstats:FindFirstChild("Strength")
	if not (cashVal and cashVal:IsA("NumberValue") and strengthVal and strengthVal:IsA("NumberValue")) then
		return false
	end

	if cashAmount > 0 then
		local gpCashMult = if player:GetAttribute("HasPass_2101891216") == true and player:GetAttribute("OwnsDoubleCash") == true then 2 else 1
		local potionCashMult = if player:GetAttribute("PotionCashActive") == true then 2 else 1
		local friendAttr = player:GetAttribute("FriendBoostMult")
		local friendCashMult = if type(friendAttr) == "number" and friendAttr >= 1 then friendAttr else 1
		cashVal.Value += math.round(cashAmount * gpCashMult * potionCashMult * friendCashMult)
	end
	if strengthAmount > 0 then
		strengthVal.Value += strengthAmount
	end
	return true
end

-- Called by server systems (e.g. CoreInventory.AddGoober) whenever a player acquires/hatches a Gobbler.
function GobblerIndex.RecordDiscovery(player: Player, gobblerKey: string)
	if not player.Parent or type(gobblerKey) ~= "string" then
		return
	end
	local entry = GobblerIndexConfig.GetEntry(gobblerKey)
	if not entry then
		return
	end

	local data = getOrCreateData(player)
	if data.Unlocked[gobblerKey] then
		return
	end

	local prevCompleted = computeCompletedZones(data.Unlocked)
	data.Unlocked[gobblerKey] = true

	local newCompleted, _, highestZone = computeCompletedZones(data.Unlocked)
	local newlyCompletedZone: number? = nil
	for zoneIdx, isDone in newCompleted do
		if isDone and not prevCompleted[zoneIdx] then
			newlyCompletedZone = zoneIdx
			-- Automatically equip the newly unlocked zone's aura if it's the highest completed zone
			if zoneIdx >= highestZone then
				data.SelectedAuraZone = zoneIdx
			end
		end
	end

	applyPlayerAttributes(player, data)
	scheduleSave(player)
	syncToClient(player)

	if newlyCompletedZone and noticeRemote then
		local zoneInfo = GobblerIndexConfig.GetZone(newlyCompletedZone)
		if zoneInfo then
			noticeRemote:FireClient(
				player,
				string.format(
					'🏆 <font color="#FFD43B">%s Index Complete!</font> <font color="#66F0FF">%s</font> unlocked!',
					zoneInfo.Name,
					zoneInfo.Hammer.Name
				)
			)
		end
	end
end

local function handleClaimReward(player: Player, rawKey: any)
	if not player.Parent or type(rawKey) ~= "string" then
		return
	end
	if claimBusy[player] then
		return
	end
	claimBusy[player] = true

	local entry = GobblerIndexConfig.GetEntry(rawKey)
	if not entry then
		claimBusy[player] = nil
		return
	end

	local data = getOrCreateData(player)
	if not data.Unlocked[rawKey] then
		claimBusy[player] = nil
		if claimResultRemote then
			claimResultRemote:FireClient(player, {
				Success = false,
				GobblerKey = rawKey,
				Reason = "Locked",
			})
		end
		return
	end

	if data.Claimed[rawKey] then
		claimBusy[player] = nil
		if claimResultRemote then
			claimResultRemote:FireClient(player, {
				Success = false,
				GobblerKey = rawKey,
				Reason = "AlreadyClaimed",
			})
		end
		return
	end

	local granted = grantLeaderstatsReward(player, entry.Reward.Cash, entry.Reward.Strength)
	if not granted then
		claimBusy[player] = nil
		if claimResultRemote then
			claimResultRemote:FireClient(player, {
				Success = false,
				GobblerKey = rawKey,
				Reason = "StatsUnavailable",
			})
		end
		return
	end

	data.Claimed[rawKey] = true
	scheduleSave(player)
	syncToClient(player)

	claimBusy[player] = nil
	if claimResultRemote then
		claimResultRemote:FireClient(player, {
			Success = true,
			GobblerKey = rawKey,
			Cash = entry.Reward.Cash,
			Strength = entry.Reward.Strength,
		})
	end
end

local function handleSelectAuraZone(player: Player, rawZoneIndex: any)
	if not player.Parent or type(rawZoneIndex) ~= "number" then
		return
	end
	local zoneIdx = math.floor(rawZoneIndex)
	local data = getOrCreateData(player)

	-- Tier 0 = Starter Hammer (always unlocked for every player)
	if zoneIdx == 0 then
		data.SelectedAuraZone = 0
		applyPlayerAttributes(player, data)
		scheduleSave(player)
		syncToClient(player)
		if noticeRemote then
			local starterSpec = GobblerIndexConfig.GetHammerOrDefault(0)
			noticeRemote:FireClient(
				player,
				string.format('🔨 Equipped <font color="#C8D0DC">%s</font>!', starterSpec.Name)
			)
		end
		return
	end

	local zoneInfo = GobblerIndexConfig.GetZone(zoneIdx)
	if not zoneInfo then
		return
	end

	local completed = computeCompletedZones(data.Unlocked)
	if not completed[zoneIdx] then
		return
	end

	data.SelectedAuraZone = zoneIdx
	applyPlayerAttributes(player, data)
	scheduleSave(player)
	syncToClient(player)

	if noticeRemote then
		noticeRemote:FireClient(
			player,
			string.format(
				'🔨 Equipped <font color="#66F0FF">%s</font>!',
				zoneInfo.Hammer.Name
			)
		)
	end
end

local function setupPlayer(player: Player)
	getOrCreateData(player)
	task.spawn(loadPlayerData, player)
end

function GobblerIndex.Init()
	if initialized then
		return
	end
	initialized = true

	DevDataReset.RegisterCacheReset("GobblerIndex", function(_userId: number, onlinePlayer: Player?)
		if onlinePlayer then
			local fresh = createEmptyData()
			fresh.Loaded = true
			dataByPlayer[onlinePlayer] = fresh
			saveScheduled[onlinePlayer] = nil
			claimBusy[onlinePlayer] = nil
			if onlinePlayer.Parent then
				applyPlayerAttributes(onlinePlayer, fresh)
				syncToClient(onlinePlayer)
			end
		end
	end)

	syncRemote = Remotes.Get("GobblerIndexSync")
	local reqRemote = Remotes.Get("RequestGobblerIndex")
	local clmRemote = Remotes.Get("ClaimGobblerIndexReward")
	claimResultRemote = Remotes.Get("GobblerIndexClaimResult")
	local auraRemote = Remotes.Get("SelectIndexAuraZone")
	noticeRemote = Remotes.Get("Notice")

	requestRemote = reqRemote
	claimRemote = clmRemote
	selectAuraRemote = auraRemote

	reqRemote.OnServerEvent:Connect(function(player: Player)
		syncToClient(player)
	end)
	clmRemote.OnServerEvent:Connect(handleClaimReward)
	auraRemote.OnServerEvent:Connect(handleSelectAuraZone)

	Players.PlayerAdded:Connect(setupPlayer)
	for _, player in Players:GetPlayers() do
		setupPlayer(player)
	end

	Players.PlayerRemoving:Connect(function(player: Player)
		savePlayerDataNow(player)
		dataByPlayer[player] = nil
		claimBusy[player] = nil
		saveScheduled[player] = nil
	end)

	task.spawn(function()
		while true do
			task.wait(AUTO_SAVE_INTERVAL)
			for _, player in Players:GetPlayers() do
				local data = dataByPlayer[player]
				if data and data.Loaded and data.Dirty then
					task.spawn(savePlayerDataNow, player)
				end
			end
		end
	end)

	game:BindToClose(function()
		local remaining = 0
		for _, player in Players:GetPlayers() do
			local data = dataByPlayer[player]
			if data and data.Loaded and data.Dirty then
				remaining += 1
				task.spawn(function()
					savePlayerDataNow(player)
					remaining -= 1
				end)
			end
		end
		local deadline = os.clock() + 5.0
		while remaining > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

return GobblerIndex
