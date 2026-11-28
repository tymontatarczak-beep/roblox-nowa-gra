--!strict
-- Server-authoritative Potions & Playtime Rewards service:
-- 1) Stores stackable Potions (Speed, Strength, Cash) in each player's Backpack "Items" inventory (persisted via PlayerDataService).
--    Claiming Playtime Rewards or buying Potions in the Shop adds them to the player's stackable inventory instead of activating immediately.
-- 2) Tracks active 5-minute Potions (Speed, Strength, Cash) per player via server timestamps.
--    Drinking a potion from Backpack -> Items consumes 1 from the stack and activates/extends its timer (+300s).
-- 3) Syncs `PotionSpeedActive` / `PotionStrengthActive` / `PotionCashActive` and `PotionEnd_*` attributes.
--    Immediately applies/restores WalkSpeed when Speed Potion starts or expires.
-- 4) Tracks session playtime and validates claiming the 3 Playtime Rewards (5m / 15m / 30m).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PotionConfig = require(Shared:WaitForChild("PotionConfig"))
local SpeedConfig = require(Shared:WaitForChild("SpeedConfig"))
local Remotes = require(script.Parent.Remotes)

local MAX_POTION_STACK = 9999

type PlayerPotionState = {
	JoinTime: number,
	ClaimedMilestones: { [number]: boolean },
	EndTimes: { [string]: number }, -- workspace:GetServerTimeNow() timestamps
	Inventory: { [string]: number }, -- stackable potion counts by PotionKey
}

local PotionService = {}

local states: { [Player]: PlayerPotionState } = {}
local initialized = false

local stateSyncRemote: RemoteEvent? = nil
local claimResultRemote: RemoteEvent? = nil
local inventorySyncRemote: RemoteEvent? = nil
local useResultRemote: RemoteEvent? = nil
local noticeRemote: RemoteEvent? = nil

local function getServerNow(): number
	return workspace:GetServerTimeNow()
end

local function createState(): PlayerPotionState
	return {
		JoinTime = getServerNow(),
		ClaimedMilestones = {},
		EndTimes = {
			Speed = 0,
			Strength = 0,
			Cash = 0,
		},
		Inventory = {
			Speed = 0,
			Strength = 0,
			Cash = 0,
		},
	}
end

local function getOrCreateState(player: Player): PlayerPotionState
	local st = states[player]
	if not st then
		st = createState()
		states[player] = st
	end
	return st
end

local function refreshCharacterWalkSpeed(player: Player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end
	if player:GetAttribute("IsTraining") == true or player:GetAttribute("TutorialFrozen") == true then
		return
	end
	humanoid.WalkSpeed = SpeedConfig.GetEffectiveWalkSpeed(player)
end

local function syncAttributes(player: Player, st: PlayerPotionState)
	local now = getServerNow()
	local prevSpeedActive = player:GetAttribute("PotionSpeedActive") == true

	for _, spec in PotionConfig.Potions do
		local endAt = st.EndTimes[spec.Key] or 0
		local isActive = endAt > now
		if not isActive then
			endAt = 0
			st.EndTimes[spec.Key] = 0
		end
		player:SetAttribute(spec.ActiveAttribute, isActive)
		player:SetAttribute(spec.EndTimeAttribute, endAt)
	end

	local newSpeedActive = player:GetAttribute("PotionSpeedActive") == true
	if newSpeedActive ~= prevSpeedActive then
		refreshCharacterWalkSpeed(player)
	end
end

local function syncPlaytimeToClient(player: Player)
	if not player.Parent or not stateSyncRemote then
		return
	end
	local st = getOrCreateState(player)
	local claimedList: { number } = {}
	for id, isClaimed in st.ClaimedMilestones do
		if isClaimed then
			table.insert(claimedList, id)
		end
	end
	stateSyncRemote:FireClient(player, {
		JoinTime = st.JoinTime,
		Claimed = claimedList,
	})
end

local function syncPotionInventoryToClient(player: Player)
	if not player.Parent then
		return
	end
	local st = getOrCreateState(player)
	local payload: { [string]: number } = {}
	for _, spec in PotionConfig.Potions do
		local count = math.clamp(math.floor(st.Inventory[spec.Key] or 0), 0, MAX_POTION_STACK)
		st.Inventory[spec.Key] = count
		payload[spec.Key] = count
		player:SetAttribute("PotionCount_" .. spec.Key, count)
	end
	if inventorySyncRemote then
		inventorySyncRemote:FireClient(player, payload)
	end
end

-- Adds `count` (defaults to 1) of a potion to the player's stackable Backpack -> Items inventory.
function PotionService.AddPotionToInventory(player: Player, potionKey: PotionConfig.PotionKey, count: number?): boolean
	local spec = PotionConfig.Get(potionKey)
	if not spec or not player.Parent then
		return false
	end
	local addCount = if type(count) == "number" and count > 0 then math.floor(count) else 1
	local st = getOrCreateState(player)
	local current = st.Inventory[spec.Key] or 0
	st.Inventory[spec.Key] = math.clamp(current + addCount, 0, MAX_POTION_STACK)
	syncPotionInventoryToClient(player)
	return true
end

-- Adds `count` (defaults to 1) of all 3 potions to the player's stackable Backpack -> Items inventory.
function PotionService.AddAllPotionsToInventory(player: Player, count: number?): boolean
	if not player.Parent then
		return false
	end
	local addCount = if type(count) == "number" and count > 0 then math.floor(count) else 1
	local st = getOrCreateState(player)
	for _, spec in PotionConfig.Potions do
		local current = st.Inventory[spec.Key] or 0
		st.Inventory[spec.Key] = math.clamp(current + addCount, 0, MAX_POTION_STACK)
	end
	syncPotionInventoryToClient(player)
	return true
end

-- Consumes 1 potion from the player's stack and activates/extends its 5-minute boost (+300s).
function PotionService.ConsumePotion(player: Player, potionKey: PotionConfig.PotionKey): (boolean, number)
	local spec = PotionConfig.Get(potionKey)
	if not spec or not player.Parent then
		return false, 0
	end
	local st = getOrCreateState(player)
	local current = st.Inventory[spec.Key] or 0
	if current < 1 then
		return false, 0
	end
	st.Inventory[spec.Key] = current - 1
	PotionService.GrantPotion(player, spec.Key, spec.DurationSeconds)
	syncPotionInventoryToClient(player)
	return true, st.Inventory[spec.Key]
end

-- Returns a clean copy of the player's potion stacks for DataStore persistence.
function PotionService.GetInventoryForSave(player: Player): { [string]: number }
	local st = states[player]
	local out: { [string]: number } = {}
	for _, spec in PotionConfig.Potions do
		local count = if st then (st.Inventory[spec.Key] or 0) else 0
		out[spec.Key] = math.clamp(math.floor(count), 0, MAX_POTION_STACK)
	end
	return out
end

-- Restores saved potion stacks from DataStore (preserving any potions acquired before load finished).
function PotionService.RestoreInventory(player: Player, savedPotions: { [string]: any })
	if not player.Parent or type(savedPotions) ~= "table" then
		return
	end
	local st = getOrCreateState(player)
	for _, spec in PotionConfig.Potions do
		local raw = savedPotions[spec.Key]
		if type(raw) == "number" and raw == raw and raw > 0 and raw ~= math.huge then
			local restored = math.floor(raw)
			local current = st.Inventory[spec.Key] or 0
			st.Inventory[spec.Key] = math.clamp(current + restored, 0, MAX_POTION_STACK)
		end
	end
	syncPotionInventoryToClient(player)
end

-- Grants/extends a potion by `durationSeconds` (defaults to 300s = 5 minutes).
function PotionService.GrantPotion(player: Player, potionKey: PotionConfig.PotionKey, durationSeconds: number?): boolean
	local spec = PotionConfig.Get(potionKey)
	if not spec or not player.Parent then
		return false
	end

	local st = getOrCreateState(player)
	local now = getServerNow()
	local addSec = if type(durationSeconds) == "number" and durationSeconds > 0
		then durationSeconds
		else spec.DurationSeconds

	local currentEnd = st.EndTimes[spec.Key] or 0
	local base = math.max(now, currentEnd)
	st.EndTimes[spec.Key] = base + addSec

	syncAttributes(player, st)
	if spec.Key == "Speed" then
		refreshCharacterWalkSpeed(player)
	end
	return true
end

-- Grants all 3 potions (+5 min each) — used by All Potions Bundle (x3).
function PotionService.GrantAllPotions(player: Player, durationSeconds: number?): boolean
	if not player.Parent then
		return false
	end
	for _, spec in PotionConfig.Potions do
		PotionService.GrantPotion(player, spec.Key, durationSeconds)
	end
	return true
end

local function handleClaimMilestone(player: Player, rawId: any)
	if not player.Parent or type(rawId) ~= "number" then
		return
	end
	local id = math.floor(rawId)
	local milestone = PotionConfig.GetMilestone(id)
	if not milestone then
		return
	end

	local st = getOrCreateState(player)
	if st.ClaimedMilestones[id] then
		if claimResultRemote then
			claimResultRemote:FireClient(player, { Success = false, Id = id, Reason = "AlreadyClaimed" })
		end
		return
	end

	local elapsed = getServerNow() - st.JoinTime
	if elapsed < (milestone.RequiredSeconds - 1) then
		if claimResultRemote then
			claimResultRemote:FireClient(player, { Success = false, Id = id, Reason = "NotReady" })
		end
		return
	end

	st.ClaimedMilestones[id] = true
	PotionService.AddPotionToInventory(player, milestone.PotionKey, 1)
	syncPlaytimeToClient(player)

	local spec = PotionConfig.Get(milestone.PotionKey)
	if claimResultRemote then
		claimResultRemote:FireClient(player, {
			Success = true,
			Id = id,
			PotionKey = milestone.PotionKey,
		})
	end
	if noticeRemote and spec then
		noticeRemote:FireClient(
			player,
			string.format(
				'🎁 Claimed <font color="%s">%s</font>! Added to <font color="#FFD43B">Backpack → Items</font>! %s',
				spec.AccentHex,
				spec.DisplayName,
				spec.IconEmoji
			)
		)
	end
end

local function handleUsePotion(player: Player, rawKey: any)
	if not player.Parent or type(rawKey) ~= "string" then
		return
	end
	local spec = PotionConfig.Get(rawKey)
	if not spec then
		if useResultRemote then
			useResultRemote:FireClient(player, { Success = false, PotionKey = rawKey, Remaining = 0 })
		end
		return
	end

	local ok, remaining = PotionService.ConsumePotion(player, spec.Key)
	if useResultRemote then
		useResultRemote:FireClient(player, {
			Success = ok,
			PotionKey = spec.Key,
			Remaining = remaining,
		})
	end
	if ok and noticeRemote then
		noticeRemote:FireClient(
			player,
			string.format(
				'🧪 Used <font color="%s">%s</font> (<font color="#FFD43B">+5 min</font>)! %s',
				spec.AccentHex,
				spec.DisplayName,
				spec.IconEmoji
			)
		)
	end
end

local function setupPlayer(player: Player)
	local st = getOrCreateState(player)
	syncAttributes(player, st)
	syncPlaytimeToClient(player)
	syncPotionInventoryToClient(player)
end

function PotionService.Init()
	if initialized then
		return
	end
	initialized = true

	local requestStateRemote = Remotes.Get("RequestPlaytimeState")
	local claimRemote = Remotes.Get("ClaimPlaytimeReward")
	local requestInventoryRemote = Remotes.Get("RequestPotionInventory")
	local usePotionRemote = Remotes.Get("UsePotion")
	stateSyncRemote = Remotes.Get("PlaytimeStateSync")
	claimResultRemote = Remotes.Get("PlaytimeClaimResult")
	inventorySyncRemote = Remotes.Get("PotionInventorySync")
	useResultRemote = Remotes.Get("PotionUseResult")
	noticeRemote = Remotes.Get("Notice")

	requestStateRemote.OnServerEvent:Connect(function(player: Player)
		syncPlaytimeToClient(player)
	end)
	claimRemote.OnServerEvent:Connect(handleClaimMilestone)
	requestInventoryRemote.OnServerEvent:Connect(function(player: Player)
		syncPotionInventoryToClient(player)
	end)
	usePotionRemote.OnServerEvent:Connect(handleUsePotion)

	Players.PlayerAdded:Connect(setupPlayer)
	for _, player in Players:GetPlayers() do
		setupPlayer(player)
	end

	Players.PlayerRemoving:Connect(function(player: Player)
		states[player] = nil
	end)

	-- Lightweight 0.5s expiration watcher so expired potions turn off cleanly & restore WalkSpeed
	task.spawn(function()
		while true do
			task.wait(0.5)
			local now = getServerNow()
			for player, st in states do
				if not player.Parent then
					states[player] = nil
					continue
				end
				local needsSync = false
				for _, spec in PotionConfig.Potions do
					local endAt = st.EndTimes[spec.Key] or 0
					if endAt > 0 and now >= endAt then
						needsSync = true
						break
					end
				end
				if needsSync then
					syncAttributes(player, st)
				end
			end
		end
	end)
end

return PotionService
