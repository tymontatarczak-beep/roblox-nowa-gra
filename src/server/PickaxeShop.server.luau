--!strict
-- Server-side Pickaxe Shop: owns player pickaxe inventory, handles Buy & Equip via BuyOrEquipPickaxe,
-- syncs via PickaxeDataUpdated, updates EquippedPickaxeId / PickaxeStrengthMult, and swaps the 3D Tool immediately.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PickaxeConfig = require(Shared:WaitForChild("PickaxeConfig"))
local PickaxeTool = require(script.Parent.PickaxeTool)
local Remotes = require(script.Parent.Remotes)

local buyOrEquipRemote = Remotes.Get("BuyOrEquipPickaxe")
local pickaxeDataUpdatedRemote = Remotes.Get("PickaxeDataUpdated")
local noticeRemote = Remotes.Get("Notice")

type PlayerPickaxeData = {
	OwnedPickaxes: { [string]: boolean },
	EquippedPickaxeId: string,
}

local playerData: { [Player]: PlayerPickaxeData } = {}
local lastActionAt: { [Player]: number } = {}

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

local function pushState(player: Player)
	local data = playerData[player]
	if not data then
		return
	end
	pickaxeDataUpdatedRemote:FireClient(player, cloneOwned(data.OwnedPickaxes), data.EquippedPickaxeId)
end

local function getOrInitData(player: Player): PlayerPickaxeData
	local data = playerData[player]
	if not data then
		local defaultId = PickaxeConfig.DefaultId
		data = {
			OwnedPickaxes = {
				[defaultId] = true,
			},
			EquippedPickaxeId = defaultId,
		}
		playerData[player] = data
		applyPickaxeAttributes(player, defaultId)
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
	getOrInitData(player)
	pushState(player)
end

Players.PlayerAdded:Connect(setupPlayer)
for _, player in Players:GetPlayers() do
	setupPlayer(player)
end

Players.PlayerRemoving:Connect(function(player: Player)
	playerData[player] = nil
	lastActionAt[player] = nil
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
