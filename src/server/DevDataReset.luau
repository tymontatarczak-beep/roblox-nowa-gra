--!strict
-- Centralized developer DataStore reset & test-save cleanup service for all `_LAUNCH_V1` stores.
--
-- SAFETY:
--   * By default, ALL reset mechanisms work ONLY inside Roblox Studio (`RunService:IsStudio() == true`).
--   * On live production servers, `ALLOW_DEV_RESET_ON_LIVE` MUST remain `false`!
--   * Supports:
--       1) Chat command `/resetdata` (resets self) or `/resetdata <UserId>` (resets chosen UserId)
--       2) Studio Command Bar: `game:GetService("ServerStorage").DevResetPlayerData:Invoke(userId)`
--       3) Optional pre-load wipe on join via `RESET_USER_IDS_ON_JOIN` (Studio-only unless live override is enabled)
--   * Prevents stale in-memory caches from re-saving wiped keys on PlayerRemoving / BindToClose
--     via `DevDataReset.IsSaveSuppressed(userId)`.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local TextChatService = game:GetService("TextChatService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TutorialConfig = require(Shared:WaitForChild("TutorialConfig"))
local Remotes = require(script.Parent.Remotes)

local DevDataReset = {}

-- ============================================================================
-- DEV RESET CONFIGURATION (!!! KEEP PRODUCTION-SAFE DEFAULTS BELOW !!!)
-- ============================================================================
-- Enables `/resetdata` and `DevResetPlayerData` in Roblox Studio.
DevDataReset.ENABLE_IN_STUDIO = true

-- !!! BEFORE PUBLISHING TO LIVE PLAYERS: KEEP THIS `false` !!!
-- Only set `true` temporarily if you explicitly need to run `/resetdata` on a private live server
-- as `game.CreatorId` or an ID in `ALLOWED_ADMIN_USER_IDS`.
DevDataReset.ALLOW_DEV_RESET_ON_LIVE = false

-- Optional extra creator/tester UserIds allowed to run `/resetdata` (game.CreatorId is always allowed when enabled).
DevDataReset.ALLOWED_ADMIN_USER_IDS = {
	-- Example: [12345678] = true,
} :: { [number]: boolean }

-- Optional: put your UserId here (e.g. `[12345678] = true`) to wipe ALL `_LAUNCH_V1` DataStores
-- BEFORE services load when that UserId joins in Studio.
-- By default wipes once per Studio session; set `RESET_ON_EVERY_JOIN = true` to wipe on every join.
-- !!! CLEAR THIS TABLE BEFORE PUBLISHING TO LIVE PLAYERS !!!
DevDataReset.RESET_USER_IDS_ON_JOIN = {
	-- Example: [12345678] = true,
} :: { [number]: boolean }

DevDataReset.RESET_ON_EVERY_JOIN = false

-- ============================================================================
-- REGISTRY OF ALL `_LAUNCH_V1` DATASTORES IN "MINE FOR GOBBLERS"
-- ============================================================================
type StoreDescriptor = {
	Name: string,
	IsOrdered: boolean,
	KeyBuilder: (userId: number) -> string,
}

local LAUNCH_V1_STORES: { StoreDescriptor } = {
	{
		Name = "PlayerProgress_LAUNCH_V1",
		IsOrdered = false,
		KeyBuilder = function(uid: number): string
			return "progress_" .. tostring(uid)
		end,
	},
	{
		Name = "RobuxShop_LAUNCH_V1",
		IsOrdered = false,
		KeyBuilder = function(uid: number): string
			return "robux_shop_" .. tostring(uid)
		end,
	},
	{
		Name = "GroupRewardClaimed_LAUNCH_V1",
		IsOrdered = false,
		KeyBuilder = function(uid: number): string
			return "claimed_" .. tostring(uid)
		end,
	},
	{
		Name = TutorialConfig.DATASTORE_NAME, -- "PlayerTutorial_LAUNCH_V1"
		IsOrdered = false,
		KeyBuilder = function(uid: number): string
			return "tutorial_" .. tostring(uid)
		end,
	},
	{
		Name = "GobblerIndex_LAUNCH_V1",
		IsOrdered = false,
		KeyBuilder = function(uid: number): string
			return "gobbler_index_" .. tostring(uid)
		end,
	},
	{
		Name = "OfflineCash_LAUNCH_V1",
		IsOrdered = false,
		KeyBuilder = function(uid: number): string
			return "offline_" .. tostring(uid)
		end,
	},
	{
		Name = "GlobalIncomePerSec_LAUNCH_V1",
		IsOrdered = true,
		KeyBuilder = function(uid: number): string
			return tostring(uid)
		end,
	},
	{
		Name = "PlayerSettingsAndCodes_LAUNCH_V1",
		IsOrdered = false,
		KeyBuilder = function(uid: number): string
			return "settings_" .. tostring(uid)
		end,
	},
}

DevDataReset.Stores = LAUNCH_V1_STORES

-- ============================================================================
-- INTERNAL STATE
-- ============================================================================
local suppressSaveByUserId: { [number]: boolean } = {}
local preloadInProgressByUserId: { [number]: boolean } = {}
local wipedOnceThisServer: { [number]: boolean } = {}
local cacheResetCallbacks: { [string]: (userId: number, onlinePlayer: Player?) -> () } = {}
local resetInProgressByUserId: { [number]: boolean } = {}
local initialized = false
local noticeRemote: RemoteEvent? = nil

local function isResetFeatureEnabled(): boolean
	if RunService:IsStudio() then
		return DevDataReset.ENABLE_IN_STUDIO == true
	end
	return DevDataReset.ALLOW_DEV_RESET_ON_LIVE == true
end

local function isAuthorizedPlayer(player: Player): boolean
	if not isResetFeatureEnabled() then
		return false
	end
	if RunService:IsStudio() then
		return true
	end
	if game.CreatorId > 0 and player.UserId == game.CreatorId then
		return true
	end
	return DevDataReset.ALLOWED_ADMIN_USER_IDS[player.UserId] == true
end

-- Services register a callback to wipe their in-memory caches & reset attributes for a UserId.
function DevDataReset.RegisterCacheReset(serviceName: string, callback: (userId: number, onlinePlayer: Player?) -> ())
	cacheResetCallbacks[serviceName] = callback
end

-- Services check this before calling SetAsync/UpdateAsync so a wiped player never re-saves stale data on leave.
function DevDataReset.IsSaveSuppressed(userId: number): boolean
	return suppressSaveByUserId[userId] == true
end

-- Services call this at the start of their PlayerAdded loader so pre-load wipes finish before GetAsync.
function DevDataReset.WaitForPreloadReset(userId: number)
	local deadline = os.clock() + 8.0
	while preloadInProgressByUserId[userId] and os.clock() < deadline do
		task.wait(0.05)
	end
end

export type ResetReport = {
	Success: boolean,
	UserId: number,
	ClearedStores: { string },
	FailedStores: { string },
	Message: string,
}

local function wipeAllDataStoresForUserId(targetUserId: number): ({ string }, { string })
	local cleared: { string } = {}
	local failed: { string } = {}

	if targetUserId <= 0 then
		return cleared, failed
	end

	for _, desc in LAUNCH_V1_STORES do
		local key = desc.KeyBuilder(targetUserId)
		local ok, err = pcall(function()
			if desc.IsOrdered then
				local store = DataStoreService:GetOrderedDataStore(desc.Name)
				store:RemoveAsync(key)
			else
				local store = DataStoreService:GetDataStore(desc.Name)
				store:RemoveAsync(key)
			end
		end)
		if ok then
			table.insert(cleared, desc.Name .. ":" .. key)
		else
			table.insert(failed, desc.Name .. ":" .. key .. " (" .. tostring(err) .. ")")
			warn(string.format("[DevDataReset] Failed to RemoveAsync %s [%s]: %s", desc.Name, key, tostring(err)))
		end
	end

	return cleared, failed
end

local function invokeAllCacheResets(targetUserId: number, onlinePlayer: Player?)
	for serviceName, cb in cacheResetCallbacks do
		local ok, err = pcall(cb, targetUserId, onlinePlayer)
		if not ok then
			warn(string.format("[DevDataReset] Cache reset callback failed for %s (userId=%d): %s", serviceName, targetUserId, tostring(err)))
		end
	end
end

-- Wipes all `_LAUNCH_V1` DataStore keys and in-memory server caches for `targetUserId`.
-- If `kickIfOnline` is true (default), kicks the online player after suppressing leave-saves so they rejoin 100% fresh.
function DevDataReset.ResetUserId(targetUserId: number, kickIfOnline: boolean?): ResetReport
	if not isResetFeatureEnabled() then
		return {
			Success = false,
			UserId = targetUserId,
			ClearedStores = {},
			FailedStores = {},
			Message = "DevDataReset is disabled on this server.",
		}
	end

	if type(targetUserId) ~= "number" or targetUserId ~= targetUserId then
		return {
			Success = false,
			UserId = 0,
			ClearedStores = {},
			FailedStores = {},
			Message = "Invalid UserId.",
		}
	end

	local uid = math.floor(targetUserId)
	if resetInProgressByUserId[uid] then
		return {
			Success = false,
			UserId = uid,
			ClearedStores = {},
			FailedStores = {},
			Message = "Reset already in progress for UserId " .. tostring(uid),
		}
	end

	resetInProgressByUserId[uid] = true
	-- Immediately suppress all saves for this UserId so PlayerRemoving / auto-save cannot overwrite the wipe.
	suppressSaveByUserId[uid] = true

	local onlinePlayer = Players:GetPlayerByUserId(uid)
	invokeAllCacheResets(uid, onlinePlayer)

	local cleared, failed = wipeAllDataStoresForUserId(uid)

	-- Re-run cache reset after DataStore wipe in case anything mutated during async yields
	onlinePlayer = Players:GetPlayerByUserId(uid)
	invokeAllCacheResets(uid, onlinePlayer)

	local shouldKick = if kickIfOnline == nil then true else kickIfOnline
	if shouldKick and onlinePlayer and onlinePlayer.Parent then
		if noticeRemote then
			noticeRemote:FireClient(onlinePlayer, '🧹 <font color="#FFD43B">Test data wiped!</font> Rejoin for a fresh start.')
		end
		task.delay(0.35, function()
			if onlinePlayer and onlinePlayer.Parent then
				onlinePlayer:Kick("🧹 Test data (_LAUNCH_V1) has been reset. Rejoin to start completely fresh!")
			end
		end)
	elseif not onlinePlayer then
		-- Offline reset: allow future sessions for this UserId to save normally again
		suppressSaveByUserId[uid] = nil
	end

	resetInProgressByUserId[uid] = nil

	local msg = string.format(
		"[DevDataReset] Wiped UserId=%d (%d/%d stores cleared, %d failed)",
		uid,
		#cleared,
		#LAUNCH_V1_STORES,
		#failed
	)
	print(msg)

	return {
		Success = #failed == 0,
		UserId = uid,
		ClearedStores = cleared,
		FailedStores = failed,
		Message = msg,
	}
end

local function handlePreloadResetOnJoin(player: Player)
	local uid = player.UserId
	-- Always clear stale leave-suppression when a player starts a fresh join
	suppressSaveByUserId[uid] = nil

	if not isResetFeatureEnabled() then
		return
	end
	if DevDataReset.RESET_USER_IDS_ON_JOIN[uid] ~= true then
		return
	end
	if not DevDataReset.RESET_ON_EVERY_JOIN and wipedOnceThisServer[uid] then
		return
	end

	wipedOnceThisServer[uid] = true
	preloadInProgressByUserId[uid] = true
	print(string.format("[DevDataReset] Pre-load wipe triggered on join for %s (UserId=%d)...", player.Name, uid))
	local cleared, failed = wipeAllDataStoresForUserId(uid)
	print(string.format("[DevDataReset] Pre-load wipe finished for UserId=%d (%d cleared, %d failed)", uid, #cleared, #failed))
	preloadInProgressByUserId[uid] = nil
end

local function handleResetCommand(player: Player, rawText: string)
	if not isAuthorizedPlayer(player) then
		return
	end

	local trimmed = string.match(rawText, "^%s*(.-)%s*$") or ""
	local cmd, arg = string.match(trimmed, "^(/resetdata)%s*(.*)$")
	if not cmd then
		return
	end

	local targetUserId = player.UserId
	if arg and arg ~= "" then
		local parsed = tonumber(arg)
		if not parsed or parsed <= 0 then
			if noticeRemote and player.Parent then
				noticeRemote:FireClient(player, '⚠️ Usage: <font color="#FFD43B">/resetdata</font> or <font color="#FFD43B">/resetdata UserId</font>')
			end
			return
		end
		targetUserId = math.floor(parsed)
	end

	if noticeRemote and player.Parent then
		noticeRemote:FireClient(
			player,
			string.format('🧹 Resetting <font color="#FFD43B">_LAUNCH_V1</font> data for UserId <font color="#66F0FF">%d</font>...', targetUserId)
		)
	end

	task.spawn(function()
		local report = DevDataReset.ResetUserId(targetUserId, true)
		if player.Parent and targetUserId ~= player.UserId and noticeRemote then
			noticeRemote:FireClient(
				player,
				string.format('✅ Reset done for <font color="#66F0FF">%d</font> (%d cleared, %d failed).', targetUserId, #report.ClearedStores, #report.FailedStores)
			)
		end
	end)
end

function DevDataReset.Init()
	if initialized then
		return
	end
	initialized = true

	noticeRemote = Remotes.Get("Notice")

	-- Expose BindableFunction in ServerStorage for quick Studio Command Bar invocation:
	--   game:GetService("ServerStorage").DevResetPlayerData:Invoke(12345678)
	local existingFn = ServerStorage:FindFirstChild("DevResetPlayerData")
	if existingFn then
		existingFn:Destroy()
	end
	local resetFn = Instance.new("BindableFunction")
	resetFn.Name = "DevResetPlayerData"
	resetFn.OnInvoke = function(targetUserId: any, kickIfOnline: any)
		return DevDataReset.ResetUserId(tonumber(targetUserId) or 0, if type(kickIfOnline) == "boolean" then kickIfOnline else true)
	end
	resetFn.Parent = ServerStorage

	local function onPlayerAdded(player: Player)
		task.spawn(handlePreloadResetOnJoin, player)
		player.Chatted:Connect(function(msg: string)
			handleResetCommand(player, msg)
		end)
	end

	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end

	Players.PlayerRemoving:Connect(function(player: Player)
		local uid = player.UserId
		-- Keep suppressSaveByUserId[uid] true briefly while other PlayerRemoving handlers finish, then clear
		if suppressSaveByUserId[uid] then
			task.delay(5.0, function()
				if not Players:GetPlayerByUserId(uid) then
					suppressSaveByUserId[uid] = nil
				end
			end)
		end
	end)

	-- Register TextChatCommand so `/resetdata` works cleanly with modern TextChatService
	pcall(function()
		local commandsFolder = TextChatService:FindFirstChild("TextChatCommands") or TextChatService
		local old = commandsFolder:FindFirstChild("DevResetDataCommand")
		if old then
			old:Destroy()
		end
		local cmd = Instance.new("TextChatCommand")
		cmd.Name = "DevResetDataCommand"
		cmd.PrimaryAlias = "/resetdata"
		cmd.SecondaryAlias = "/wipedata"
		cmd.Enabled = true
		cmd.Parent = commandsFolder
		cmd.Triggered:Connect(function(originTextSource: TextSource, unfilteredText: string)
			if not originTextSource then
				return
			end
			local player = Players:GetPlayerByUserId(originTextSource.UserId)
			if player then
				local normalized = string.gsub(unfilteredText, "^%s*/wipedata", "/resetdata")
				handleResetCommand(player, normalized)
			end
		end)
	end)
end

return DevDataReset
