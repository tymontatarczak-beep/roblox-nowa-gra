--!strict
-- Server-authoritative player Settings & Redeem Codes persistence (DataStore "PlayerSettingsAndCodes_LAUNCH_V1").
-- Every DataStore call is pcall-protected so Studio never errors when API Services are disabled.
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CodesConfig = require(Shared:WaitForChild("CodesConfig"))
local DevDataReset = require(script.Parent.DevDataReset)
local Remotes = require(script.Parent.Remotes)

local DATASTORE_NAME = "PlayerSettingsAndCodes_LAUNCH_V1"
local AUTO_SAVE_INTERVAL = 75
local SAVE_DEBOUNCE_SEC = 2.0
local REDEEM_COOLDOWN_SEC = 0.6

export type PlayerSettingsPayload = {
	Music: number,
	SFX: number,
	ViewOthers: boolean,
	ViewYours: boolean,
}

type StoredPlayerData = {
	Music: number,
	SFX: number,
	ViewOthers: boolean,
	ViewYours: boolean,
	RedeemedCodes: { [string]: boolean },
}

local SettingsService = {}

local settingsStore: DataStore? = nil
do
	local ok, store = pcall(function()
		return DataStoreService:GetDataStore(DATASTORE_NAME)
	end)
	if ok and store then
		settingsStore = store :: DataStore
	end
end

local dataByUserId: { [number]: StoredPlayerData } = {}
local loadedByUserId: { [number]: boolean } = {}
local dirtyByUserId: { [number]: boolean } = {}
local saveScheduledByUserId: { [number]: boolean } = {}
local redeemInProgress: { [Player]: boolean } = {}
local lastRedeemAt: { [Player]: number } = {}

local settingsSyncRemote: RemoteEvent
local updateSettingsRemote: RemoteEvent
local redeemCodeRequestRemote: RemoteEvent
local redeemCodeResultRemote: RemoteEvent

local initialized = false

local function getStoreKey(userId: number): string
	return "settings_" .. tostring(userId)
end

local function makeDefaultData(): StoredPlayerData
	return {
		Music = 1.0,
		SFX = 1.0,
		ViewOthers = true,
		ViewYours = true,
		RedeemedCodes = {},
	}
end

local function clampVolume(value: any, fallback: number): number
	if type(value) ~= "number" or value ~= value then
		return fallback
	end
	return math.clamp(math.floor(value * 100 + 0.5) / 100, 0, 1)
end

local function toClientPayload(data: StoredPlayerData): PlayerSettingsPayload
	return {
		Music = data.Music,
		SFX = data.SFX,
		ViewOthers = data.ViewOthers,
		ViewYours = data.ViewYours,
	}
end

local function loadPlayerData(player: Player): StoredPlayerData
	local userId = player.UserId
	DevDataReset.WaitForPreloadReset(userId)
	if loadedByUserId[userId] and dataByUserId[userId] then
		return dataByUserId[userId]
	end

	local data = makeDefaultData()
	dataByUserId[userId] = data

	if userId > 0 and settingsStore then
		local store = settingsStore :: DataStore
		local ok, saved = pcall(function()
			return store:GetAsync(getStoreKey(userId))
		end)
		if ok and type(saved) == "table" then
			data.Music = clampVolume(saved.Music, 1.0)
			data.SFX = clampVolume(saved.SFX, 1.0)
			if type(saved.ViewOthers) == "boolean" then
				data.ViewOthers = saved.ViewOthers
			end
			if type(saved.ViewYours) == "boolean" then
				data.ViewYours = saved.ViewYours
			end
			if type(saved.RedeemedCodes) == "table" then
				local codes: { [string]: boolean } = {}
				for codeKey, used in saved.RedeemedCodes do
					if type(codeKey) == "string" and used == true then
						codes[string.upper(codeKey)] = true
					end
				end
				data.RedeemedCodes = codes
			end
		end
	end

	loadedByUserId[userId] = true
	return data
end

local function saveUserIdNow(userId: number)
	if userId <= 0 or not settingsStore or DevDataReset.IsSaveSuppressed(userId) then
		dirtyByUserId[userId] = nil
		return
	end
	local data = dataByUserId[userId]
	if not data then
		return
	end
	dirtyByUserId[userId] = nil
	local store = settingsStore :: DataStore
	pcall(function()
		store:SetAsync(getStoreKey(userId), {
			Music = data.Music,
			SFX = data.SFX,
			ViewOthers = data.ViewOthers,
			ViewYours = data.ViewYours,
			RedeemedCodes = data.RedeemedCodes,
		})
	end)
end

local function scheduleSave(userId: number)
	dirtyByUserId[userId] = true
	if saveScheduledByUserId[userId] then
		return
	end
	saveScheduledByUserId[userId] = true
	task.delay(SAVE_DEBOUNCE_SEC, function()
		saveScheduledByUserId[userId] = nil
		if dirtyByUserId[userId] then
			saveUserIdNow(userId)
		end
	end)
end

local function grantLeaderstat(player: Player, statName: string, amount: number): boolean
	if amount <= 0 then
		return true
	end
	local leaderstats = player:FindFirstChild("leaderstats") or player:WaitForChild("leaderstats", 3)
	if not leaderstats then
		return false
	end
	local stat = leaderstats:FindFirstChild(statName)
	if stat and (stat:IsA("NumberValue") or stat:IsA("IntValue")) then
		stat.Value += amount
		return true
	end
	return false
end

local function onPlayerAdded(player: Player)
	task.spawn(function()
		local data = loadPlayerData(player)
		if player.Parent then
			settingsSyncRemote:FireClient(player, toClientPayload(data))
		end
	end)
end

function SettingsService.Init()
	if initialized then
		return
	end
	initialized = true

	DevDataReset.RegisterCacheReset("SettingsService", function(userId: number, onlinePlayer: Player?)
		dirtyByUserId[userId] = nil
		saveScheduledByUserId[userId] = nil
		loadedByUserId[userId] = nil
		local fresh = makeDefaultData()
		dataByUserId[userId] = if onlinePlayer then fresh else nil
		if onlinePlayer and onlinePlayer.Parent and settingsSyncRemote then
			settingsSyncRemote:FireClient(onlinePlayer, toClientPayload(fresh))
		end
	end)

	settingsSyncRemote = Remotes.Get("SettingsSync")
	updateSettingsRemote = Remotes.Get("UpdateSettings")
	redeemCodeRequestRemote = Remotes.Get("RedeemCodeRequest")
	redeemCodeResultRemote = Remotes.Get("RedeemCodeResult")

	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end

	Players.PlayerRemoving:Connect(function(player: Player)
		local userId = player.UserId
		redeemInProgress[player] = nil
		lastRedeemAt[player] = nil
		if dirtyByUserId[userId] then
			saveUserIdNow(userId)
		end
		dataByUserId[userId] = nil
		loadedByUserId[userId] = nil
		saveScheduledByUserId[userId] = nil
	end)

	task.spawn(function()
		while true do
			task.wait(AUTO_SAVE_INTERVAL)
			for _, player in Players:GetPlayers() do
				local uid = player.UserId
				if dirtyByUserId[uid] then
					task.spawn(saveUserIdNow, uid)
				end
			end
		end
	end)

	game:BindToClose(function()
		local remaining = 0
		for _, player in Players:GetPlayers() do
			local uid = player.UserId
			if dirtyByUserId[uid] then
				remaining += 1
				task.spawn(function()
					saveUserIdNow(uid)
					remaining -= 1
				end)
			end
		end
		local deadline = os.clock() + 5.0
		while remaining > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)

	-- Allow client to request current synced settings after UI initializes
	settingsSyncRemote.OnServerEvent:Connect(function(player: Player)
		if not player.Parent then
			return
		end
		local data = loadPlayerData(player)
		if player.Parent then
			settingsSyncRemote:FireClient(player, toClientPayload(data))
		end
	end)

	-- Persist updated settings from client
	updateSettingsRemote.OnServerEvent:Connect(function(player: Player, incoming: any)
		if not player.Parent or type(incoming) ~= "table" then
			return
		end
		local data = loadPlayerData(player)
		local changed = false

		if incoming.Music ~= nil then
			local v = clampVolume(incoming.Music, data.Music)
			if v ~= data.Music then
				data.Music = v
				changed = true
			end
		end
		if incoming.SFX ~= nil then
			local v = clampVolume(incoming.SFX, data.SFX)
			if v ~= data.SFX then
				data.SFX = v
				changed = true
			end
		end
		if type(incoming.ViewOthers) == "boolean" and incoming.ViewOthers ~= data.ViewOthers then
			data.ViewOthers = incoming.ViewOthers
			changed = true
		end
		if type(incoming.ViewYours) == "boolean" and incoming.ViewYours ~= data.ViewYours then
			data.ViewYours = incoming.ViewYours
			changed = true
		end

		if changed then
			scheduleSave(player.UserId)
		end
	end)

	-- Secure server-side code redemption
	redeemCodeRequestRemote.OnServerEvent:Connect(function(player: Player, rawCode: any)
		if not player.Parent then
			return
		end
		if type(rawCode) ~= "string" then
			redeemCodeResultRemote:FireClient(player, { Status = "Invalid" })
			return
		end

		local now = os.clock()
		if redeemInProgress[player] or (now - (lastRedeemAt[player] or 0)) < REDEEM_COOLDOWN_SEC then
			return
		end
		redeemInProgress[player] = true
		lastRedeemAt[player] = now

		local data = loadPlayerData(player)
		local normalized, reward = CodesConfig.Get(rawCode)

		if not reward or not reward.Active then
			redeemInProgress[player] = nil
			if player.Parent then
				redeemCodeResultRemote:FireClient(player, {
					Status = "Invalid",
					Code = normalized,
				})
			end
			return
		end

		if data.RedeemedCodes[normalized] then
			redeemInProgress[player] = nil
			if player.Parent then
				redeemCodeResultRemote:FireClient(player, {
					Status = "AlreadyRedeemed",
					Code = normalized,
				})
			end
			return
		end

		-- Mark redeemed first to prevent double-claim races
		data.RedeemedCodes[normalized] = true

		local cashAmount = reward.Cash or 0
		local strengthAmount = reward.Strength or 0

		grantLeaderstat(player, "Cash", cashAmount)
		grantLeaderstat(player, "Strength", strengthAmount)

		-- Persist immediately in background
		task.spawn(saveUserIdNow, player.UserId)

		redeemInProgress[player] = nil
		if player.Parent then
			redeemCodeResultRemote:FireClient(player, {
				Status = "Success",
				Code = normalized,
				Cash = cashAmount,
				Strength = strengthAmount,
			})
		end
	end)
end

return SettingsService
