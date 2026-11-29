--!strict
-- Global Top 100 ($/s) Leaderboard backed by OrderedDataStore ("GlobalIncomePerSec_LAUNCH_V1").
-- Every DataStoreService call is wrapped in pcall so Studio never throws errors even when
-- API Services are disabled; falls back cleanly to live server players sorted by $/s.
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")

local DevDataReset = require(script.Parent.DevDataReset)
local Remotes = require(script.Parent.Remotes)

local DATASTORE_NAME = "GlobalIncomePerSec_LAUNCH_V1"
local REFRESH_INTERVAL = 60
local TOP_LIMIT = 100

export type LeaderboardEntry = {
	rank: number,
	userId: number,
	username: string,
	income: number,
}

local leaderboardUpdatedRemote = Remotes.Get("LeaderboardUpdated")
local requestLeaderboardRemote = Remotes.Get("RequestLeaderboard")

-- Safely acquire OrderedDataStore
local orderedStore: OrderedDataStore? = nil
do
	local ok, result = pcall(function()
		return DataStoreService:GetOrderedDataStore(DATASTORE_NAME)
	end)
	if ok and result then
		orderedStore = result :: OrderedDataStore
	end
end

local bestIncomeByUserId: { [number]: number } = {}
local lastSavedByUserId: { [number]: number } = {}
local usernameCache: { [number]: string } = {}
local lastRequestAt: { [Player]: number } = {}

local cachedEntries: { LeaderboardEntry } = {}
local usingLiveFallback = true
local nextRefreshTime = os.clock() + REFRESH_INTERVAL
local fallbackDebounceScheduled = false

local function getSecondsUntilNextRefresh(): number
	return math.max(1, math.ceil(nextRefreshTime - os.clock()))
end

local function resolveUsername(userId: number): string
	local online = Players:GetPlayerByUserId(userId)
	if online then
		usernameCache[userId] = online.Name
		return online.Name
	end

	local cached = usernameCache[userId]
	if cached then
		return cached
	end

	if userId > 0 then
		local ok, name = pcall(Players.GetNameFromUserIdAsync, Players, userId)
		if ok and type(name) == "string" and name ~= "" then
			usernameCache[userId] = name
			return name
		end
	end

	local fallback = "Player_" .. tostring(userId)
	usernameCache[userId] = fallback
	return fallback
end

local function getPlayerCurrentIncome(player: Player): number
	local cps = player:GetAttribute("CashPerSec")
	if type(cps) == "number" and cps > 0 then
		return math.floor(cps)
	end
	return 0
end

local function savePlayerScore(userId: number)
	if userId <= 0 or not orderedStore or DevDataReset.IsSaveSuppressed(userId) then
		return
	end

	local score = bestIncomeByUserId[userId] or 0
	if score <= 0 then
		return
	end

	local prevSaved = lastSavedByUserId[userId] or 0
	if score <= prevSaved then
		return
	end

	local store = orderedStore :: OrderedDataStore
	local key = tostring(userId)
	local ok, updatedVal = pcall(function()
		return store:UpdateAsync(key, function(oldValue: any)
			local oldNum = if type(oldValue) == "number" then math.floor(oldValue) else 0
			return math.max(oldNum, score)
		end)
	end)

	if ok then
		local persisted = if type(updatedVal) == "number" then math.floor(updatedVal) else score
		lastSavedByUserId[userId] = math.max(prevSaved, persisted)
		if persisted > (bestIncomeByUserId[userId] or 0) then
			bestIncomeByUserId[userId] = persisted
			local online = Players:GetPlayerByUserId(userId)
			if online and online.Parent then
				online:SetAttribute("BestCashPerSec", persisted)
			end
		end
	end
end

local function buildLiveFallbackEntries(): { LeaderboardEntry }
	local list: { { userId: number, username: string, income: number } } = {}
	for _, player in Players:GetPlayers() do
		local uid = player.UserId
		local liveCps = getPlayerCurrentIncome(player)
		local best = math.max(bestIncomeByUserId[uid] or 0, liveCps)
		table.insert(list, {
			userId = uid,
			username = player.Name,
			income = best,
		})
	end

	table.sort(list, function(a, b)
		if a.income ~= b.income then
			return a.income > b.income
		end
		return a.userId < b.userId
	end)

	local entries: { LeaderboardEntry } = {}
	for i, item in list do
		if i > TOP_LIMIT then
			break
		end
		table.insert(entries, {
			rank = i,
			userId = item.userId,
			username = item.username,
			income = item.income,
		})
	end
	return entries
end

local function broadcastEntries()
	local secondsLeft = getSecondsUntilNextRefresh()
	leaderboardUpdatedRemote:FireAllClients(cachedEntries, secondsLeft)
end

local function refreshLeaderboard()
	-- Persist any new personal bests for online players first
	for _, player in Players:GetPlayers() do
		local liveCps = getPlayerCurrentIncome(player)
		if liveCps > (bestIncomeByUserId[player.UserId] or 0) then
			bestIncomeByUserId[player.UserId] = liveCps
			player:SetAttribute("BestCashPerSec", liveCps)
		end
		savePlayerScore(player.UserId)
	end

	local entries: { LeaderboardEntry } = {}
	local fetchedFromStore = false

	if orderedStore then
		local store = orderedStore :: OrderedDataStore
		local ok, pages = pcall(function()
			return store:GetSortedAsync(false, TOP_LIMIT)
		end)
		if ok and pages then
			local pageOk, currentPage = pcall(function()
				return pages:GetCurrentPage()
			end)
			if pageOk and type(currentPage) == "table" and #currentPage > 0 then
				fetchedFromStore = true
				for _, record in currentPage do
					local uid = tonumber(record.key)
					local val = if type(record.value) == "number" then math.floor(record.value) else 0
					if uid and val > 0 then
						table.insert(entries, {
							rank = #entries + 1,
							userId = uid,
							username = resolveUsername(uid),
							income = val,
						})
					end
				end
			end
		end
	end

	if fetchedFromStore and #entries > 0 then
		usingLiveFallback = false
		cachedEntries = entries
	else
		usingLiveFallback = true
		cachedEntries = buildLiveFallbackEntries()
	end

	nextRefreshTime = os.clock() + REFRESH_INTERVAL
	broadcastEntries()
end

local function scheduleFallbackBroadcast()
	if not usingLiveFallback or fallbackDebounceScheduled then
		return
	end
	fallbackDebounceScheduled = true
	task.delay(1.0, function()
		fallbackDebounceScheduled = false
		if usingLiveFallback then
			cachedEntries = buildLiveFallbackEntries()
			broadcastEntries()
		end
	end)
end

local function onPlayerAdded(player: Player)
	local userId = player.UserId
	usernameCache[userId] = player.Name

	local currentCps = getPlayerCurrentIncome(player)
	bestIncomeByUserId[userId] = math.max(bestIncomeByUserId[userId] or 0, currentCps)
	player:SetAttribute("BestCashPerSec", bestIncomeByUserId[userId])

	player:GetAttributeChangedSignal("CashPerSec"):Connect(function()
		local cps = getPlayerCurrentIncome(player)
		if cps > (bestIncomeByUserId[userId] or 0) then
			bestIncomeByUserId[userId] = cps
			player:SetAttribute("BestCashPerSec", cps)
			scheduleFallbackBroadcast()
		end
	end)

	-- Load existing record from OrderedDataStore asynchronously (pcall-protected)
	if userId > 0 and orderedStore then
		task.spawn(function()
			DevDataReset.WaitForPreloadReset(userId)
			if not player.Parent then
				return
			end
			local store = orderedStore :: OrderedDataStore
			local ok, savedVal = pcall(function()
				return store:GetAsync(tostring(userId))
			end)
			if ok and type(savedVal) == "number" and savedVal > 0 then
				local savedFloor = math.floor(savedVal)
				lastSavedByUserId[userId] = math.max(lastSavedByUserId[userId] or 0, savedFloor)
				if savedFloor > (bestIncomeByUserId[userId] or 0) then
					bestIncomeByUserId[userId] = savedFloor
					if player.Parent then
						player:SetAttribute("BestCashPerSec", savedFloor)
					end
				end
			end
		end)
	end

	-- Immediately send current cached Top 100 so the board is never blank on join
	if usingLiveFallback then
		cachedEntries = buildLiveFallbackEntries()
		broadcastEntries()
	else
		leaderboardUpdatedRemote:FireClient(player, cachedEntries, getSecondsUntilNextRefresh())
	end
end

DevDataReset.RegisterCacheReset("GlobalLeaderboard", function(userId: number, onlinePlayer: Player?)
	bestIncomeByUserId[userId] = nil
	lastSavedByUserId[userId] = nil
	if onlinePlayer and onlinePlayer.Parent then
		onlinePlayer:SetAttribute("BestCashPerSec", 0)
	end
end)

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in Players:GetPlayers() do
	onPlayerAdded(player)
end

Players.PlayerRemoving:Connect(function(player: Player)
	local userId = player.UserId
	local liveCps = getPlayerCurrentIncome(player)
	if liveCps > (bestIncomeByUserId[userId] or 0) then
		bestIncomeByUserId[userId] = liveCps
	end
	lastRequestAt[player] = nil
	savePlayerScore(userId)

	if usingLiveFallback then
		task.defer(function()
			if usingLiveFallback then
				cachedEntries = buildLiveFallbackEntries()
				broadcastEntries()
			end
		end)
	end
end)

requestLeaderboardRemote.OnServerEvent:Connect(function(player: Player)
	local now = os.clock()
	if now - (lastRequestAt[player] or 0) < 1.0 then
		return
	end
	lastRequestAt[player] = now

	if #cachedEntries == 0 and usingLiveFallback then
		cachedEntries = buildLiveFallbackEntries()
	end
	leaderboardUpdatedRemote:FireClient(player, cachedEntries, getSecondsUntilNextRefresh())
end)

game:BindToClose(function()
	local players = Players:GetPlayers()
	if #players == 0 or not orderedStore then
		return
	end

	local remaining = #players
	for _, player in players do
		local uid = player.UserId
		local liveCps = getPlayerCurrentIncome(player)
		if liveCps > (bestIncomeByUserId[uid] or 0) then
			bestIncomeByUserId[uid] = liveCps
		end
		task.spawn(function()
			savePlayerScore(uid)
			remaining -= 1
		end)
	end

	local deadline = os.clock() + 4.0
	while remaining > 0 and os.clock() < deadline do
		task.wait(0.1)
	end
end)

-- Initial fetch + 60-second refresh loop
task.spawn(function()
	refreshLeaderboard()
	while true do
		task.wait(REFRESH_INTERVAL)
		refreshLeaderboard()
	end
end)
