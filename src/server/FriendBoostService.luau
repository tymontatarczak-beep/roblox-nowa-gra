--!strict
-- Server-authoritative Friend Boost service:
-- Counts how many of each player's Roblox friends are currently in the same server
-- using pcall(player:IsFriendsWith(other.UserId)).
-- Each friend grants +10% Cash (FriendBoostPercent = count * 10, FriendBoostMult = 1 + count * 0.10).
-- Automatically updates on Players.PlayerAdded and Players.PlayerRemoving.
local Players = game:GetService("Players")

local BOOST_PER_FRIEND_PERCENT = 10

local FriendBoostService = {}

local initialized = false
-- Pairwise session cache: friendshipCache[uidA][uidB] = boolean
local friendshipCache: { [number]: { [number]: boolean } } = {}

local function areFriendsCached(playerA: Player, playerB: Player): boolean
	local uidA = playerA.UserId
	local uidB = playerB.UserId
	if uidA <= 0 or uidB <= 0 or uidA == uidB then
		return false
	end

	local rowA = friendshipCache[uidA]
	if rowA and rowA[uidB] ~= nil then
		return rowA[uidB]
	end
	local rowB = friendshipCache[uidB]
	if rowB and rowB[uidA] ~= nil then
		return rowB[uidA]
	end

	local ok, isFriend = pcall(function()
		return playerA:IsFriendsWith(uidB)
	end)
	if not ok then
		-- Try from the other player's side as fallback
		local ok2, isFriend2 = pcall(function()
			return playerB:IsFriendsWith(uidA)
		end)
		if ok2 then
			ok = true
			isFriend = isFriend2
		end
	end

	local result = ok and isFriend == true
	if ok then
		local cacheA = friendshipCache[uidA]
		if not cacheA then
			cacheA = {}
			friendshipCache[uidA] = cacheA
		end
		cacheA[uidB] = result

		local cacheB = friendshipCache[uidB]
		if not cacheB then
			cacheB = {}
			friendshipCache[uidB] = cacheB
		end
		cacheB[uidA] = result
	end
	return result
end

local function applyBoostAttributes(player: Player, friendCount: number)
	if not player.Parent then
		return
	end
	local clamped = math.max(0, math.floor(friendCount))
	local percent = clamped * BOOST_PER_FRIEND_PERCENT
	local mult = 1 + (percent / 100)
	player:SetAttribute("FriendBoostCount", clamped)
	player:SetAttribute("FriendBoostPercent", percent)
	player:SetAttribute("FriendBoostMult", mult)
end

local function recomputeForPlayer(player: Player)
	if not player.Parent then
		return
	end
	local count = 0
	for _, other in Players:GetPlayers() do
		if other ~= player and other.Parent then
			if areFriendsCached(player, other) then
				count += 1
			end
		end
	end
	applyBoostAttributes(player, count)
end

local function recomputeAll()
	for _, player in Players:GetPlayers() do
		if player.Parent then
			task.spawn(recomputeForPlayer, player)
		end
	end
end

function FriendBoostService.GetCashMultiplier(player: Player): number
	local mult = player:GetAttribute("FriendBoostMult")
	if type(mult) == "number" and mult >= 1 then
		return mult
	end
	return 1
end

function FriendBoostService.Init()
	if initialized then
		return
	end
	initialized = true

	Players.PlayerAdded:Connect(function(player: Player)
		applyBoostAttributes(player, 0)
		recomputeAll()
	end)

	Players.PlayerRemoving:Connect(function(leavingPlayer: Player)
		local leavingUid = leavingPlayer.UserId
		task.defer(function()
			-- Clean up cache entries for leaving player if desired, then recompute remaining players
			friendshipCache[leavingUid] = nil
			for _, row in friendshipCache do
				row[leavingUid] = nil
			end
			recomputeAll()
		end)
	end)

	for _, player in Players:GetPlayers() do
		applyBoostAttributes(player, 0)
	end
	recomputeAll()
end

return FriendBoostService
