--!strict
-- Server-authoritative Group Reward Chest system.
-- Verifies group membership (when GROUP_ID > 0), persists claim status in DataStore
-- (safely wrapped in pcall so Studio never errors), and grants +1,000 Strength once per player.
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GroupRewardConfig = require(Shared:WaitForChild("GroupRewardConfig"))
local DevDataReset = require(script.Parent.DevDataReset)
local Remotes = require(script.Parent.Remotes)

local DATASTORE_NAME = "GroupRewardClaimed_LAUNCH_V1"

local claimRemote = Remotes.Get("ClaimGroupReward")
local resultRemote = Remotes.Get("GroupRewardResult")

-- Safely acquire DataStore (never throws in Studio if API Services are disabled)
local claimStore: DataStore? = nil
do
	local ok, store = pcall(function()
		return DataStoreService:GetDataStore(DATASTORE_NAME)
	end)
	if ok and store then
		claimStore = store :: DataStore
	end
end

local claimedByUserId: { [number]: boolean } = {}
local loadedByUserId: { [number]: boolean } = {}
local pendingClaimSave: { [number]: boolean } = {}
local claimInProgress: { [Player]: boolean } = {}

local function getStoreKey(userId: number): string
	return "claimed_" .. tostring(userId)
end

local function loadClaimState(player: Player)
	local userId = player.UserId
	DevDataReset.WaitForPreloadReset(userId)
	if not player.Parent then
		return
	end
	if claimedByUserId[userId] then
		player:SetAttribute("GroupRewardClaimed", true)
		loadedByUserId[userId] = true
		return
	end

	player:SetAttribute("GroupRewardClaimed", false)

	if userId <= 0 or not claimStore then
		loadedByUserId[userId] = true
		return
	end

	local store = claimStore :: DataStore
	local ok, saved = pcall(function()
		return store:GetAsync(getStoreKey(userId))
	end)

	if ok and saved == true then
		claimedByUserId[userId] = true
		if player.Parent then
			player:SetAttribute("GroupRewardClaimed", true)
		end
	end
	loadedByUserId[userId] = true
end

local function saveClaimState(userId: number)
	if userId <= 0 or not claimStore or DevDataReset.IsSaveSuppressed(userId) then
		pendingClaimSave[userId] = nil
		return
	end
	local store = claimStore :: DataStore
	local ok = pcall(function()
		store:SetAsync(getStoreKey(userId), true)
	end)
	if ok then
		pendingClaimSave[userId] = nil
	end
end

local function grantStrength(player: Player, amount: number): boolean
	local leaderstats = player:FindFirstChild("leaderstats") or player:WaitForChild("leaderstats", 3)
	if not leaderstats then
		return false
	end
	local strength = leaderstats:FindFirstChild("Strength")
	if strength and (strength:IsA("NumberValue") or strength:IsA("IntValue")) then
		strength.Value += amount
		return true
	end
	return false
end

local function onPlayerAdded(player: Player)
	task.spawn(loadClaimState, player)
end

DevDataReset.RegisterCacheReset("GroupReward", function(userId: number, onlinePlayer: Player?)
	claimedByUserId[userId] = nil
	loadedByUserId[userId] = nil
	pendingClaimSave[userId] = nil
	if onlinePlayer and onlinePlayer.Parent then
		onlinePlayer:SetAttribute("GroupRewardClaimed", false)
	end
end)

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in Players:GetPlayers() do
	onPlayerAdded(player)
end

Players.PlayerRemoving:Connect(function(player: Player)
	local uid = player.UserId
	if pendingClaimSave[uid] then
		saveClaimState(uid)
	end
	claimInProgress[player] = nil
end)

game:BindToClose(function()
	local userIds: { number } = {}
	for uid, needsSave in pendingClaimSave do
		if needsSave then
			table.insert(userIds, uid)
		end
	end
	if #userIds == 0 then
		return
	end
	local remaining = #userIds
	for _, uid in userIds do
		task.spawn(function()
			saveClaimState(uid)
			remaining -= 1
		end)
	end
	local deadline = os.clock() + 5.0
	while remaining > 0 and os.clock() < deadline do
		task.wait(0.1)
	end
end)

claimRemote.OnServerEvent:Connect(function(player: Player)
	if not player.Parent then
		return
	end
	if claimInProgress[player] then
		return
	end
	claimInProgress[player] = true

	local userId = player.UserId

	-- Ensure initial DataStore check completed if player clicked immediately upon joining
	if not loadedByUserId[userId] then
		loadClaimState(player)
	end

	-- 1. Check if already claimed
	if claimedByUserId[userId] or player:GetAttribute("GroupRewardClaimed") == true then
		claimInProgress[player] = nil
		resultRemote:FireClient(player, {
			Success = false,
			AlreadyClaimed = true,
			Message = "Already claimed!",
		})
		return
	end

	-- 2. Strictly verify group membership via player:IsInGroup(GROUP_ID)
	local groupId = GroupRewardConfig.GROUP_ID
	local ok, inGroup = pcall(function()
		return player:IsInGroup(groupId)
	end)
	if not ok or not inGroup then
		claimInProgress[player] = nil
		resultRemote:FireClient(player, {
			Success = false,
			NotInGroup = true,
			Message = "Join the group first!",
		})
		return
	end

	-- 3. Grant +1,000 Strength & persist claim state
	local rewardAmount = GroupRewardConfig.REWARD_STRENGTH
	local granted = grantStrength(player, rewardAmount)
	if not granted then
		claimInProgress[player] = nil
		resultRemote:FireClient(player, {
			Success = false,
			Message = "Could not grant reward. Try again!",
		})
		return
	end

	claimedByUserId[userId] = true
	pendingClaimSave[userId] = true
	player:SetAttribute("GroupRewardClaimed", true)
	task.spawn(saveClaimState, userId)

	claimInProgress[player] = nil
	resultRemote:FireClient(player, {
		Success = true,
		RewardStrength = rewardAmount,
		Message = "Thanks!",
	})
end)
