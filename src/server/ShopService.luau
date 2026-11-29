--!strict
-- Server-authoritative Robux Shop service (Production Mode):
-- 1) Persists StrengthDoubles, SavedTrainingLevel, and ProcessedReceipts (dedupe) in DataStore.
-- 2) Handles MarketplaceService.ProcessReceipt safely for all Developer Products in ShopConfig.
-- 3) Handles Gamepasses strictly via MarketplaceService:PromptGamePassPurchase + UserOwnsGamePassAsync.
-- 4) Syncs player shop state to client via "ShopStateSync" and broadcasts purchase results via "ShopPurchaseResult".
local DataStoreService = game:GetService("DataStoreService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GooberConfig = require(Shared:WaitForChild("GooberConfig"))
local ShopConfig = require(Shared:WaitForChild("ShopConfig"))
local TrainingConfig = require(Shared:WaitForChild("TrainingConfig"))
local ZoneConfig = require(Shared:WaitForChild("ZoneConfig"))
local CoreInventory = require(script.Parent.CoreInventory)
local DevDataReset = require(script.Parent.DevDataReset)
local PlayerDataService = require(script.Parent.PlayerDataService)
local PotionService = require(script.Parent.PotionService)
local Remotes = require(script.Parent.Remotes)

local DATASTORE_NAME = "RobuxShop_LAUNCH_V1"
local AUTO_SAVE_INTERVAL = 75
local MAX_SAVED_RECEIPTS = 100

type PlayerShopData = {
	StrengthDoubles: number,
	SavedTrainingLevel: number,
	ProcessedReceipts: { string },
	ReceiptSet: { [string]: boolean },
	OwnedGamepasses: { [string]: boolean },
	Loaded: boolean,
	Dirty: boolean,
}

export type HatchedPetPayload = {
	Key: string,
	DisplayName: string,
	Rarity: string,
	ZoneIndex: number,
	MeteorId: number,
	WeightKg: number,
	CashPerSec: number,
}

local ShopService = {}

local shopStore: DataStore? = nil
do
	local ok, store = pcall(function()
		return DataStoreService:GetDataStore(DATASTORE_NAME)
	end)
	if ok and store then
		shopStore = store :: DataStore
	end
end

local rng = Random.new()
local dataByUserId: { [number]: PlayerShopData } = {}
local saveScheduled: { [number]: boolean } = {}
local initialized = false

local requestPurchaseRemote: RemoteEvent? = nil
local requestStateRemote: RemoteEvent? = nil
local stateSyncRemote: RemoteEvent? = nil
local purchaseResultRemote: RemoteEvent? = nil
local noticeRemote: RemoteEvent? = nil

local DEFAULT_SHOP_DATA_TEMPLATE = {
	StrengthDoubles = 0,
	SavedTrainingLevel = 1,
	ProcessedReceipts = {},
	ReceiptSet = {},
	OwnedGamepasses = {
		FasterOrbs = false,
		DoubleCash = false,
	},
	Loaded = false,
	Dirty = false,
}

local function deepCopy(val: any): any
	if type(val) ~= "table" then
		return val
	end
	local copy = {}
	for k, v in val do
		copy[deepCopy(k)] = deepCopy(v)
	end
	return copy
end

local function getStoreKey(userId: number): string
	return "robux_shop_" .. tostring(userId)
end

local function createEmptyData(): PlayerShopData
	local fresh = deepCopy(DEFAULT_SHOP_DATA_TEMPLATE) :: PlayerShopData
	for _, gp in ShopConfig.Gamepasses do
		fresh.OwnedGamepasses[gp.Key] = false
	end
	return fresh
end

local function checkGamepassOwnership(userId: number, gamePassId: number): (boolean, boolean)
	-- Local Server test players (Player1, Player2, ...) have negative UserIds; never treat them as owners
	if userId <= 0 or gamePassId <= 0 then
		return true, false
	end

	local lastErr: any = nil
	for attempt = 1, 2 do
		local ok, owns = pcall(function()
			return MarketplaceService:UserOwnsGamePassAsync(userId, gamePassId)
		end)
		if ok then
			if ok and owns == true then
				return true, true
			end
			return true, false
		end
		lastErr = owns
		if attempt < 2 then
			task.wait(0.35)
		end
	end

	warn(string.format(
		"[ShopService] UserOwnsGamePassAsync failed for userId=%d gamePassId=%d: %s",
		userId,
		gamePassId,
		tostring(lastErr)
	))
	return false, false
end

local function getOrCreateData(player: Player): PlayerShopData
	local userId = player.UserId
	local data = dataByUserId[userId]
	if not data then
		data = createEmptyData()
		dataByUserId[userId] = data
	end
	return data
end

local function applyPlayerAttributes(player: Player, data: PlayerShopData)
	local mult = ShopConfig.GetStrengthMultiplier(data.StrengthDoubles)
	player:SetAttribute("ShopStrengthDoubles", data.StrengthDoubles)
	player:SetAttribute("ShopStrengthMult", mult)
	for _, gp in ShopConfig.Gamepasses do
		local isOwned = data.OwnedGamepasses[gp.Key] == true
		player:SetAttribute(gp.AttributeName, isOwned)
		player:SetAttribute("HasPass_" .. tostring(gp.GamepassId), isOwned)
	end
end

local function getCurrentTrainingLevel(player: Player, data: PlayerShopData): number
	local rawLevel = player:GetAttribute("TrainingLevel")
	local attrLevel = if type(rawLevel) == "number"
		then math.clamp(math.floor(rawLevel), 1, TrainingConfig.MAX_LEVEL)
		else 1
	local savedLevel = math.clamp(math.floor(data.SavedTrainingLevel), 1, TrainingConfig.MAX_LEVEL)
	return math.max(attrLevel, savedLevel)
end

local function syncPlayerState(player: Player)
	if not player.Parent or not stateSyncRemote then
		return
	end
	local data = getOrCreateData(player)
	local trainingLevel = getCurrentTrainingLevel(player, data)
	local ownedMap: { [string]: boolean } = {}
	for _, gp in ShopConfig.Gamepasses do
		ownedMap[gp.Key] = data.OwnedGamepasses[gp.Key] == true
	end
	stateSyncRemote:FireClient(player, {
		StrengthDoubles = data.StrengthDoubles,
		StrengthMult = ShopConfig.GetStrengthMultiplier(data.StrengthDoubles),
		TrainingLevel = trainingLevel,
		OwnedGamepasses = ownedMap,
	})
end

local function savePlayerData(player: Player): boolean
	local userId = player.UserId
	if DevDataReset.IsSaveSuppressed(userId) then
		return true
	end
	local data = dataByUserId[userId]
	if not data or not data.Dirty or not shopStore then
		return true
	end

	local payload = {
		StrengthDoubles = data.StrengthDoubles,
		SavedTrainingLevel = data.SavedTrainingLevel,
		ProcessedReceipts = data.ProcessedReceipts,
	}

	local ok = pcall(function()
		(shopStore :: DataStore):SetAsync(getStoreKey(userId), payload)
	end)
	if ok then
		data.Dirty = false
	end
	return ok
end

local function scheduleSave(player: Player)
	local userId = player.UserId
	local data = dataByUserId[userId]
	if not data then
		return
	end
	data.Dirty = true
	if saveScheduled[userId] then
		return
	end
	saveScheduled[userId] = true
	task.delay(1.5, function()
		saveScheduled[userId] = nil
		if player.Parent then
			savePlayerData(player)
		end
	end)
end

local function recordReceiptId(data: PlayerShopData, purchaseId: string)
	if data.ReceiptSet[purchaseId] then
		return
	end
	data.ReceiptSet[purchaseId] = true
	table.insert(data.ProcessedReceipts, purchaseId)
	while #data.ProcessedReceipts > MAX_SAVED_RECEIPTS do
		local oldest = table.remove(data.ProcessedReceipts, 1)
		if oldest then
			data.ReceiptSet[oldest] = nil
		end
	end
	data.Dirty = true
end

local function getLeaderstat(player: Player, statName: string): NumberValue?
	local leaderstats = player:FindFirstChild("leaderstats")
	local val = leaderstats and leaderstats:FindFirstChild(statName)
	if val and val:IsA("NumberValue") then
		return val
	end
	return nil
end

local function rollMagicOrbSize(): number
	local rolled = ZoneConfig.RollMeteorSize()
	return math.max(ShopConfig.MagicOrb.MinSizeRoll, rolled)
end

-- Grants the reward for any ShopConfig product. Returns (success, hatchedPets?, summaryMessage).
local function grantProduct(player: Player, product: ShopConfig.ShopProduct): (boolean, { HatchedPetPayload }?, string)
	local data = getOrCreateData(player)

	if product.Kind == "MagicOrb" then
		local count = math.max(1, math.floor(product.Amount))

		for _ = 1, count do
			local sizeLevel = rollMagicOrbSize()
			-- Always deliver paid Magic Orbs directly into the player's Orb inventory
			CoreInventory.AddMagicOrb(player, sizeLevel, true)
		end

		local msg = string.format(
			'🔮 Added <font color="#E08CFF">%d Magic Orb%s</font> to your Backpack! Place on base for <font color="#52FF7A">instant 0s hatch</font>!',
			count,
			if count == 1 then "" else "s"
		)
		return true, nil, msg
	elseif product.Kind == "DoubleStrength" then
		local nextTier = ShopConfig.GetNextDoubleStrengthTier(data.StrengthDoubles)
		if not nextTier then
			return false, nil, '⚡ Your <font color="#54D8FF">Strength Multiplier</font> is already MAXED!'
		end
		local targetLevel = math.floor(product.Amount)
		if targetLevel ~= nextTier.Level then
			warn(string.format(
				"[ShopService] Rejected out-of-order DoubleStrength purchase by %s: requested Lv.%d (x%d), expected Lv.%d (x%d)",
				player.Name,
				targetLevel,
				ShopConfig.GetStrengthMultiplier(targetLevel),
				nextTier.Level,
				nextTier.Multiplier
			))
			return false, nil, string.format(
				'🔒 Unlock <font color="#FFD43B">x%s</font> Strength first!',
				GooberConfig.FormatNumber(nextTier.Multiplier)
			)
		end
		data.StrengthDoubles = nextTier.Level
		applyPlayerAttributes(player, data)
		scheduleSave(player)
		syncPlayerState(player)

		local newMult = ShopConfig.GetStrengthMultiplier(data.StrengthDoubles)
		local msg = string.format(
			'💪 Strength Multiplier upgraded to <font color="#FFD43B">x%s</font>!',
			GooberConfig.FormatNumber(newMult)
		)
		return true, nil, msg
	elseif product.Kind == "UpgradeRock" then
		local currentLevel = getCurrentTrainingLevel(player, data)
		local nextTier = ShopConfig.GetNextUpgradeRockTier(currentLevel)
		if currentLevel >= TrainingConfig.MAX_LEVEL or not nextTier then
			return false, nil, '🪨 Your <font color="#FFD43B">Training Rock</font> is already MAXED!'
		end
		local targetLevel = math.floor(product.Amount)
		if targetLevel ~= nextTier.TargetLevel then
			warn(string.format(
				"[ShopService] Rejected out-of-order UpgradeRock purchase by %s: requested Lv.%d, expected Lv.%d",
				player.Name,
				targetLevel,
				nextTier.TargetLevel
			))
			return false, nil, string.format(
				'🔒 Unlock <font color="#FFD43B">%s</font> (Lv.%d) first!',
				nextTier.DisplayName,
				nextTier.TargetLevel
			)
		end

		local forceFn = ServerStorage:FindFirstChild("ForceUpgradeTrainingRock")
		local newLevel = nextTier.TargetLevel
		if forceFn and forceFn:IsA("BindableFunction") then
			local ok, upgraded, levelAfter = pcall(function()
				return forceFn:Invoke(player)
			end)
			if ok and upgraded == true and type(levelAfter) == "number" then
				newLevel = levelAfter
			elseif ok and upgraded == false then
				return false, nil, '🪨 Your <font color="#FFD43B">Training Rock</font> is already MAXED!'
			end
		else
			player:SetAttribute("TrainingLevel", newLevel)
		end

		data.SavedTrainingLevel = math.max(data.SavedTrainingLevel, newLevel)
		scheduleSave(player)
		task.spawn(PlayerDataService.SaveNow, player)
		syncPlayerState(player)

		local nextCfg = TrainingConfig.Get(newLevel)
		local msg = string.format(
			'🪨 Upgraded to <font color="#52FF7A">%s</font> (Lv.%d)!',
			nextCfg.Name,
			newLevel
		)
		return true, nil, msg
	elseif product.Kind == "StrengthPack" then
		local strengthVal = getLeaderstat(player, "Strength")
		if not strengthVal then
			return false, nil, "⚠️ Could not find Strength stat!"
		end
		strengthVal.Value += product.Amount
		local msg = string.format(
			'💪 Received <font color="#54D8FF">+%s Strength</font>!',
			GooberConfig.FormatNumber(product.Amount)
		)
		return true, nil, msg
	elseif product.Kind == "CashPack" then
		local cashVal = getLeaderstat(player, "Cash")
		if not cashVal then
			return false, nil, "⚠️ Could not find Cash stat!"
		end
		cashVal.Value += product.Amount
		local msg = string.format(
			'💵 Received <font color="#52FF7A">+$%s Cash</font>!',
			GooberConfig.FormatNumber(product.Amount)
		)
		return true, nil, msg
	elseif product.Kind == "Potion" then
		local pKey = product.PotionKey
		if pKey ~= "Speed" and pKey ~= "Strength" and pKey ~= "Cash" then
			return false, nil, "⚠️ Invalid potion product!"
		end
		PotionService.AddPotionToInventory(player, pKey :: any, 1)
		local msg = string.format(
			'🧪 Added <font color="#66F0FF">%s</font> to <font color="#FFD43B">Backpack → Items</font>!',
			product.DisplayName
		)
		return true, nil, msg
	elseif product.Kind == "PotionBundle" then
		PotionService.AddAllPotionsToInventory(player, 1)
		local msg = '🧪 Added <font color="#FFD43B">All 3 Potions (x1 each)</font> to <font color="#52FF7A">Backpack → Items</font>! 🔥'
		return true, nil, msg
	end

	return false, nil, "⚠️ Unknown shop product!"
end

local function notifyPurchaseResult(
	player: Player,
	product: ShopConfig.ShopProduct,
	success: boolean,
	hatched: { HatchedPetPayload }?,
	message: string
)
	if not player.Parent then
		return
	end
	if noticeRemote and message ~= "" then
		noticeRemote:FireClient(player, message)
	end
	if purchaseResultRemote then
		purchaseResultRemote:FireClient(player, {
			Success = success,
			ProductKey = product.Key,
			Kind = product.Kind,
			HatchedPets = hatched,
		})
	end
end

local function grantGamepass(player: Player, gp: ShopConfig.ShopGamepass, showUnlockNotice: boolean)
	local data = getOrCreateData(player)
	local alreadyOwned = data.OwnedGamepasses[gp.Key] == true
	data.OwnedGamepasses[gp.Key] = true
	applyPlayerAttributes(player, data)
	syncPlayerState(player)

	if alreadyOwned or not showUnlockNotice then
		return
	end

	local msg = string.format(
		'🎟️ Unlocked Gamepass: <font color="#FFD43B">%s</font>!',
		gp.DisplayName
	)
	if noticeRemote and player.Parent then
		noticeRemote:FireClient(player, msg)
	end
	if purchaseResultRemote and player.Parent then
		purchaseResultRemote:FireClient(player, {
			Success = true,
			ProductKey = gp.Key,
			Kind = "Gamepass",
		})
	end
end

local function handlePurchaseRequest(player: Player, productKey: any)
	if type(productKey) ~= "string" then
		return
	end

	-- 1) Check if request is for a Gamepass
	local gamepass = ShopConfig.GetGamepassByKey(productKey)
	if gamepass then
		local data = getOrCreateData(player)
		if data.OwnedGamepasses[gamepass.Key] == true then
			if noticeRemote then
				noticeRemote:FireClient(player, string.format('✅ You already own <font color="#FFD43B">%s</font>!', gamepass.DisplayName))
			end
			syncPlayerState(player)
			return
		end

		if gamepass.GamepassId <= 0 then
			warn(string.format("[Shop] Brak GamepassId dla: %s (%s)", gamepass.DisplayName, gamepass.Key))
			if noticeRemote then
				noticeRemote:FireClient(player, '🛒 This Gamepass is <font color="#FFD43B">coming soon</font>!')
			end
			return
		end

		-- Verify live ownership via MarketplaceService before prompting
		local ok, owns = checkGamepassOwnership(player.UserId, gamepass.GamepassId)
		if ok and owns == true then
			grantGamepass(player, gamepass, false)
			if noticeRemote then
				noticeRemote:FireClient(player, string.format('✅ You already own <font color="#FFD43B">%s</font>!', gamepass.DisplayName))
			end
			return
		end

		pcall(function()
			MarketplaceService:PromptGamePassPurchase(player, gamepass.GamepassId)
		end)
		return
	end

	-- 2) Developer Product purchase flow
	local data = getOrCreateData(player)
	local product = ShopConfig.GetByKey(productKey)

	-- Strictly verify progressive DoubleStrength ladder order (x2 -> x4 -> x8 -> x16 -> x32 -> x64)
	if productKey == "DoubleStrength" or (product and product.Kind == "DoubleStrength") then
		local nextTier = ShopConfig.GetNextDoubleStrengthTier(data.StrengthDoubles)
		if not nextTier then
			if noticeRemote then
				noticeRemote:FireClient(player, '⚡ Your <font color="#54D8FF">Strength Multiplier</font> is already MAXED!')
			end
			syncPlayerState(player)
			return
		end
		if productKey ~= "DoubleStrength" and product and product.Key ~= nextTier.Key then
			local targetLevel = math.floor(product.Amount)
			if noticeRemote then
				if targetLevel <= data.StrengthDoubles then
					noticeRemote:FireClient(
						player,
						string.format(
							'✅ You already own <font color="#FFD43B">x%s</font> Strength!',
							GooberConfig.FormatNumber(ShopConfig.GetStrengthMultiplier(targetLevel))
						)
					)
				else
					noticeRemote:FireClient(
						player,
						string.format('🔒 Unlock <font color="#FFD43B">x%s</font> Strength first!', GooberConfig.FormatNumber(nextTier.Multiplier))
					)
				end
			end
			syncPlayerState(player)
			return
		end
		product = ShopConfig.GetByKey(nextTier.Key)
	end

	-- Strictly verify progressive UpgradeRock ladder order (Lv.2 -> Lv.3 -> Lv.4 -> Lv.5)
	if productKey == "UpgradeRock" or (product and product.Kind == "UpgradeRock") then
		local currentLevel = getCurrentTrainingLevel(player, data)
		local nextTier = ShopConfig.GetNextUpgradeRockTier(currentLevel)
		if currentLevel >= TrainingConfig.MAX_LEVEL or not nextTier then
			if noticeRemote then
				noticeRemote:FireClient(player, '🪨 Your <font color="#FFD43B">Training Rock</font> is already MAXED!')
			end
			syncPlayerState(player)
			return
		end
		if productKey ~= "UpgradeRock" and product and product.Key ~= nextTier.Key then
			local targetLevel = math.floor(product.Amount)
			if noticeRemote then
				if targetLevel <= currentLevel then
					local ownedCfg = TrainingConfig.Get(targetLevel)
					noticeRemote:FireClient(
						player,
						string.format(
							'✅ You already own <font color="#FFD43B">%s</font> (Lv.%d)!',
							ownedCfg.Name,
							targetLevel
						)
					)
				else
					noticeRemote:FireClient(
						player,
						string.format(
							'🔒 Unlock <font color="#FFD43B">%s</font> (Lv.%d) first!',
							nextTier.DisplayName,
							nextTier.TargetLevel
						)
					)
				end
			end
			syncPlayerState(player)
			return
		end
		product = ShopConfig.GetByKey(nextTier.Key)
	end

	if not product then
		return
	end

	-- Live purchase via MarketplaceService (no free grants when ProductId == 0)
	if product.ProductId <= 0 then
		warn(string.format("[Shop] Brak ProductId dla: %s (%s)", product.DisplayName, product.Key))
		if noticeRemote then
			noticeRemote:FireClient(player, '🛒 This product is <font color="#FFD43B">coming soon</font>!')
		end
		return
	end

	pcall(function()
		MarketplaceService:PromptProductPurchase(player, product.ProductId)
	end)
end

-- Official Roblox Developer Product receipt handler (deduplicated & persisted)
local function processReceipt(receiptInfo: { [string]: any }): Enum.ProductPurchaseDecision
	local userId = receiptInfo.PlayerId
	local productId = receiptInfo.ProductId
	local purchaseId = tostring(receiptInfo.PurchaseId)

	local player = Players:GetPlayerByUserId(userId)
	if not player then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	local product = ShopConfig.GetByProductId(productId)
	if not product then
		warn(string.format("[ShopService] Unmapped Developer ProductId: %s", tostring(productId)))
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	local data = getOrCreateData(player)

	-- Deduplication check: if this PurchaseId was already granted, acknowledge immediately
	if data.ReceiptSet[purchaseId] then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end

	local ok, hatched, msg = grantProduct(player, product)
	if not ok then
		notifyPurchaseResult(player, product, false, nil, msg)
		syncPlayerState(player)
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	recordReceiptId(data, purchaseId)
	local saved = savePlayerData(player)
	notifyPurchaseResult(player, product, true, hatched, msg)

	if not saved and not RunService:IsStudio() then
		-- Retry later if DataStore failed on a live server
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	return Enum.ProductPurchaseDecision.PurchaseGranted
end

local function loadPlayerData(player: Player)
	local userId = player.UserId
	DevDataReset.WaitForPreloadReset(userId)
	if not player.Parent then
		return
	end

	-- Always start from a clean deep-copied cache object per player.UserId so no stale state lingers
	local data = createEmptyData()
	dataByUserId[userId] = data
	applyPlayerAttributes(player, data)

	if shopStore and userId > 0 then
		local ok, saved = pcall(function()
			return (shopStore :: DataStore):GetAsync(getStoreKey(userId))
		end)
		if ok and type(saved) == "table" and player.Parent then
			if type(saved.StrengthDoubles) == "number" then
				data.StrengthDoubles = math.clamp(math.floor(saved.StrengthDoubles), 0, ShopConfig.DoubleStrength.MaxDoubles)
			end
			if type(saved.SavedTrainingLevel) == "number" then
				data.SavedTrainingLevel = math.clamp(math.floor(saved.SavedTrainingLevel), 1, TrainingConfig.MAX_LEVEL)
			end
			if type(saved.ProcessedReceipts) == "table" then
				for _, receiptId in saved.ProcessedReceipts do
					if type(receiptId) == "string" and not data.ReceiptSet[receiptId] then
						data.ReceiptSet[receiptId] = true
						table.insert(data.ProcessedReceipts, receiptId)
					end
				end
			end
		end
	end

	-- Check live Gamepass ownership strictly on the server via MarketplaceService:UserOwnsGamePassAsync
	for _, gp in ShopConfig.Gamepasses do
		if player.Parent then
			local passId = gp.GamepassId
			local ok, owns = checkGamepassOwnership(player.UserId, passId)
			print("[GP_DEBUG]", player.Name, player.UserId, "Pass:", passId, "ok:", ok, "owns:", owns)
			if ok and owns == true then
				data.OwnedGamepasses[gp.Key] = true
			else
				data.OwnedGamepasses[gp.Key] = false
			end
		end
	end

	data.Loaded = true
	applyPlayerAttributes(player, data)

	-- Restore saved Training Rock level if player upgraded it via Shop previously
	if data.SavedTrainingLevel > 1 and player.Parent then
		local restoreFn = ServerStorage:FindFirstChild("RestoreTrainingRockLevel")
		if restoreFn and restoreFn:IsA("BindableFunction") then
			pcall(function()
				restoreFn:Invoke(player, data.SavedTrainingLevel)
			end)
		end
	end

	syncPlayerState(player)
end

function ShopService.OwnsGamepass(player: Player, gamepassKey: string): boolean
	local data = dataByUserId[player.UserId]
	return if data then data.OwnedGamepasses[gamepassKey] == true else false
end

function ShopService.Init()
	if initialized then
		return
	end
	initialized = true

	DevDataReset.RegisterCacheReset("ShopService", function(userId: number, onlinePlayer: Player?)
		saveScheduled[userId] = nil
		if onlinePlayer then
			local fresh = createEmptyData()
			fresh.Loaded = true
			dataByUserId[userId] = fresh
			if onlinePlayer.Parent then
				onlinePlayer:SetAttribute("TrainingLevel", 1)
				applyPlayerAttributes(onlinePlayer, fresh)
				syncPlayerState(onlinePlayer)
			end
		else
			dataByUserId[userId] = nil
		end
	end)

	requestPurchaseRemote = Remotes.Get("RequestShopPurchase")
	requestStateRemote = Remotes.Get("RequestShopState")
	stateSyncRemote = Remotes.Get("ShopStateSync")
	purchaseResultRemote = Remotes.Get("ShopPurchaseResult")
	noticeRemote = Remotes.Get("Notice")

	MarketplaceService.ProcessReceipt = processReceipt

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player: Player, gamePassId: number, wasPurchased: boolean)
		if wasPurchased ~= true or not player.Parent then
			return
		end
		local gp = ShopConfig.GetGamepassById(gamePassId)
		if gp then
			grantGamepass(player, gp, true)
		end
	end)

	;(requestPurchaseRemote :: RemoteEvent).OnServerEvent:Connect(handlePurchaseRequest)
	;(requestStateRemote :: RemoteEvent).OnServerEvent:Connect(function(player: Player)
		syncPlayerState(player)
	end)

	local function bindTrainingLevelSync(player: Player)
		player:GetAttributeChangedSignal("TrainingLevel"):Connect(function()
			local data = getOrCreateData(player)
			local rawLevel = player:GetAttribute("TrainingLevel")
			if type(rawLevel) == "number" then
				local clamped = math.clamp(math.floor(rawLevel), 1, TrainingConfig.MAX_LEVEL)
				if clamped > data.SavedTrainingLevel then
					data.SavedTrainingLevel = clamped
					scheduleSave(player)
				end
			end
			syncPlayerState(player)
		end)
	end

	Players.PlayerAdded:Connect(function(player: Player)
		task.spawn(loadPlayerData, player)
		bindTrainingLevelSync(player)
	end)

	for _, player in Players:GetPlayers() do
		task.spawn(loadPlayerData, player)
		bindTrainingLevelSync(player)
	end

	Players.PlayerRemoving:Connect(function(player: Player)
		local userId = player.UserId
		savePlayerData(player)
		dataByUserId[userId] = nil
		saveScheduled[userId] = nil
	end)

	task.spawn(function()
		while true do
			task.wait(AUTO_SAVE_INTERVAL)
			for _, player in Players:GetPlayers() do
				local data = dataByUserId[player.UserId]
				if data and data.Loaded and data.Dirty then
					task.spawn(savePlayerData, player)
				end
			end
		end
	end)

	game:BindToClose(function()
		local players = Players:GetPlayers()
		local remaining = 0
		for _, player in players do
			local data = dataByUserId[player.UserId]
			if data and data.Loaded and data.Dirty then
				remaining += 1
				task.spawn(function()
					savePlayerData(player)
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

return ShopService
