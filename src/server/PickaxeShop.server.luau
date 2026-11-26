--!strict
-- Server-side Upgrade Shop (Pickaxes + Walk Speed):
-- Owns player pickaxe inventory & SpeedLevel (0..10), handles Buy & Equip via BuyOrEquipPickaxe,
-- handles Walk Speed upgrades via BuySpeedUpgradeRequest, syncs attributes & WalkSpeed on respawn.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PickaxeConfig = require(Shared:WaitForChild("PickaxeConfig"))
local SpeedConfig = require(Shared:WaitForChild("SpeedConfig"))
local PickaxeTool = require(script.Parent.PickaxeTool)
local Remotes = require(script.Parent.Remotes)

local buyOrEquipRemote = Remotes.Get("BuyOrEquipPickaxe")
local pickaxeDataUpdatedRemote = Remotes.Get("PickaxeDataUpdated")
local buySpeedRemote = Remotes.Get("BuySpeedUpgradeRequest")
local noticeRemote = Remotes.Get("Notice")

type PlayerShopData = {
	OwnedPickaxes: { [string]: boolean },
	EquippedPickaxeId: string,
	SpeedLevel: number,
}

local playerData: { [Player]: PlayerShopData } = {}
local lastActionAt: { [Player]: number } = {}
local lastSpeedActionAt: { [Player]: number } = {}
local characterConns: { [Player]: RBXScriptConnection } = {}

local function cloneOwned(owned: { [string]: boolean }): { [string]: boolean }
	local copy: { [string]: boolean } = {}
	for k, v in owned do
		if v then
			copy[k] = true
		end
	end
	return copy
end

local function applyPickaxeAttributes(player: Player, pickaxeId: string)
	local cfg = PickaxeConfig.GetOrDefault(pickaxeId)
	player:SetAttribute("EquippedPickaxeId", cfg.Id)
	player:SetAttribute("EquippedPickaxe", cfg.Id)
	player:SetAttribute("PickaxeStrengthMult", cfg.StrengthMult)
end

local function syncOwnedPickaxesAttribute(player: Player, owned: { [string]: boolean })
	local list: { string } = {}
	for id, isOwned in owned do
		if isOwned then
			table.insert(list, id)
		end
	end
	table.sort(list)
	player:SetAttribute("OwnedPickaxesCsv", table.concat(list, ","))
end

local function pushState(player: Player)
	local data = playerData[player]
	if not data then
		return
	end
	syncOwnedPickaxesAttribute(player, data.OwnedPickaxes)
	pickaxeDataUpdatedRemote:FireClient(player, cloneOwned(data.OwnedPickaxes), data.EquippedPickaxeId)
end

local function applySpeedAttribute(player: Player, speedLevel: number)
	player:SetAttribute("SpeedLevel", SpeedConfig.ClampLevel(speedLevel))
end

local function applyWalkSpeedToCharacter(player: Player, character: Model?, forceOnSpawn: boolean)
	if not character then
		return
	end

	if not forceOnSpawn then
		if
			player:GetAttribute("IsTraining") == true
			or player:GetAttribute("CarriedRockZone") ~= nil
			or player:GetAttribute("TutorialFrozen") == true
		then
			return
		end
	end

	local function applyToHum(hum: Humanoid)
		if
			player:GetAttribute("IsTraining") == true
			or player:GetAttribute("CarriedRockZone") ~= nil
			or player:GetAttribute("TutorialFrozen") == true
		then
			return
		end
		local latest = playerData[player]
		local latestLevel = if latest then latest.SpeedLevel else SpeedConfig.ClampLevel(player:GetAttribute("SpeedLevel"))
		hum.WalkSpeed = SpeedConfig.GetWalkSpeed(latestLevel)
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		applyToHum(humanoid)
		if forceOnSpawn then
			-- Guard against any engine/default reset right after CharacterAdded
			task.defer(function()
				if humanoid.Parent and character.Parent then
					applyToHum(humanoid)
				end
			end)
		end
	elseif forceOnSpawn then
		task.spawn(function()
			local hum = character:WaitForChild("Humanoid", 5)
			if hum and hum:IsA("Humanoid") and character.Parent then
				applyToHum(hum)
			end
		end)
	end
end

local function getOrInitData(player: Player): PlayerShopData
	local data = playerData[player]
	if not data then
		local defaultId = PickaxeConfig.DefaultId
		local initialSpeed = SpeedConfig.ClampLevel(player:GetAttribute("SpeedLevel"))
		data = {
			OwnedPickaxes = {
				[defaultId] = true,
			},
			EquippedPickaxeId = defaultId,
			SpeedLevel = initialSpeed,
		}
		playerData[player] = data
		applyPickaxeAttributes(player, defaultId)
		applySpeedAttribute(player, initialSpeed)
	end
	return data
end

local function getCashValue(player: Player): NumberValue?
	local leaderstats = player:FindFirstChild("leaderstats")
	local cash = leaderstats and leaderstats:FindFirstChild("Cash")
	if cash and cash:IsA("NumberValue") then
		return cash
	end
	return nil
end

local function setupPlayer(player: Player)
	local data = getOrInitData(player)
	applySpeedAttribute(player, data.SpeedLevel)
	pushState(player)

	if characterConns[player] then
		characterConns[player]:Disconnect()
	end
	characterConns[player] = player.CharacterAdded:Connect(function(character: Model)
		applyWalkSpeedToCharacter(player, character, true)
	end)
	if player.Character then
		applyWalkSpeedToCharacter(player, player.Character, true)
	end
end

Players.PlayerAdded:Connect(setupPlayer)
for _, player in Players:GetPlayers() do
	setupPlayer(player)
end

Players.PlayerRemoving:Connect(function(player: Player)
	if characterConns[player] then
		characterConns[player]:Disconnect()
		characterConns[player] = nil
	end
	playerData[player] = nil
	lastActionAt[player] = nil
	lastSpeedActionAt[player] = nil
end)

buyOrEquipRemote.OnServerEvent:Connect(function(player: Player, pickaxeId: any)
	if type(pickaxeId) ~= "string" then
		return
	end

	-- Client sync request on join
	if pickaxeId == "Sync" then
		getOrInitData(player)
		pushState(player)
		return
	end

	local now = os.clock()
	if (now - (lastActionAt[player] or 0)) < 0.15 then
		return
	end
	lastActionAt[player] = now

	local cfg = PickaxeConfig.ById[pickaxeId]
	if not cfg then
		return
	end

	local data = getOrInitData(player)

	-- Case 1: Already owned -> Equip immediately
	if data.OwnedPickaxes[cfg.Id] then
		if data.EquippedPickaxeId ~= cfg.Id then
			data.EquippedPickaxeId = cfg.Id
			applyPickaxeAttributes(player, cfg.Id)
			PickaxeTool.SwapPickaxe(player, true)
			pushState(player)
		else
			-- Ensure tool is synced even if already equipped
			PickaxeTool.SwapPickaxe(player, true)
		end
		return
	end

	-- Case 2: Not owned -> Validate Cash, buy, and auto-equip
	if not cfg.InShop then
		return
	end

	local cashVal = getCashValue(player)
	if not cashVal then
		return
	end

	if cashVal.Value < cfg.Price then
		local missing = math.max(1, math.ceil(cfg.Price - cashVal.Value))
		noticeRemote:FireClient(player, string.format('💸 Need <font color="#FF5A68">%s</font> more Cash!', PickaxeConfig.FormatCash(missing)))
		return
	end

	cashVal.Value -= cfg.Price
	data.OwnedPickaxes[cfg.Id] = true
	data.EquippedPickaxeId = cfg.Id

	applyPickaxeAttributes(player, cfg.Id)
	PickaxeTool.SwapPickaxe(player, true)
	pushState(player)

	local rarityHex = PickaxeConfig.GetRarityHex(cfg.Rarity)
	local multText = PickaxeConfig.FormatMult(cfg.StrengthMult)
	noticeRemote:FireClient(
		player,
		string.format(
			'⛏️ Bought <font color="%s">%s</font>! (<font color="#52FF7A">%s Strength</font>) 🔥',
			rarityHex,
			cfg.Name,
			multText
		)
	)
end)

buySpeedRemote.OnServerEvent:Connect(function(player: Player)
	local now = os.clock()
	if (now - (lastSpeedActionAt[player] or 0)) < 0.15 then
		return
	end
	lastSpeedActionAt[player] = now

	local data = getOrInitData(player)
	if data.SpeedLevel >= SpeedConfig.MAX_LEVEL then
		return
	end

	local price = SpeedConfig.GetNextPrice(data.SpeedLevel)
	if not price then
		return
	end

	local cashVal = getCashValue(player)
	if not cashVal then
		return
	end

	if cashVal.Value < price then
		local missing = math.max(1, math.ceil(price - cashVal.Value))
		noticeRemote:FireClient(
			player,
			string.format('💸 Need <font color="#FF5A68">%s</font> more Cash!', SpeedConfig.FormatCash(missing))
		)
		return
	end

	cashVal.Value -= price
	data.SpeedLevel += 1
	applySpeedAttribute(player, data.SpeedLevel)
	applyWalkSpeedToCharacter(player, player.Character, false)

	local newPercent = SpeedConfig.GetPercent(data.SpeedLevel)
	noticeRemote:FireClient(
		player,
		string.format(
			'⚡ Walk Speed upgraded to <font color="#52FF7A">%d%%</font> (<font color="#FFD43B">Lv. %d/%d</font>)!',
			newPercent,
			data.SpeedLevel,
			SpeedConfig.MAX_LEVEL
		)
	)
end)

-- Server-only BindableFunction to restore persisted Pickaxes & SpeedLevel on join
local restorePickaxeShopFn = Instance.new("BindableFunction")
restorePickaxeShopFn.Name = "RestorePickaxeShopData"
restorePickaxeShopFn.OnInvoke = function(player: Player, ownedIds: any, equippedId: any, speedLevel: any)
	if not player.Parent then
		return false
	end
	local data = getOrInitData(player)

	if type(ownedIds) == "table" then
		for _, id in ownedIds do
			if type(id) == "string" and PickaxeConfig.ById[id] ~= nil then
				data.OwnedPickaxes[id] = true
			end
		end
	end
	data.OwnedPickaxes[PickaxeConfig.DefaultId] = true

	if type(equippedId) == "string" and data.OwnedPickaxes[equippedId] and PickaxeConfig.ById[equippedId] ~= nil then
		data.EquippedPickaxeId = equippedId
	end

	if type(speedLevel) == "number" then
		data.SpeedLevel = math.max(data.SpeedLevel, SpeedConfig.ClampLevel(speedLevel))
	end

	applyPickaxeAttributes(player, data.EquippedPickaxeId)
	applySpeedAttribute(player, data.SpeedLevel)
	applyWalkSpeedToCharacter(player, player.Character, false)
	PickaxeTool.SwapPickaxe(player, false)
	pushState(player)
	return true
end
restorePickaxeShopFn.Parent = ServerStorage
