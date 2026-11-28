--!strict
-- Server-authoritative Sell Shop handler:
-- Listens on SellItemsRequest(itemIds: { string }, itemType: "Gobbler" | "Egg"),
-- verifies ownership in CoreInventory (never touches placed base Goobers),
-- computes prices strictly on the server, removes items, clears held hand item if sold,
-- awards Cash, and sends a candy toast notification.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GooberConfig = require(Shared:WaitForChild("GooberConfig"))
local CoreInventory = require(script.Parent.CoreInventory)
local HeldItem = require(script.Parent.HeldItem)
local Remotes = require(script.Parent.Remotes)

local sellItemsRemote = Remotes.Get("SellItemsRequest")
local noticeRemote = Remotes.Get("Notice")

local COOLDOWN_SECONDS = 0.2
local MAX_BATCH_IDS = 64

local lastSellAt: { [Player]: number } = {}

local function getCashValue(player: Player): NumberValue?
	local leaderstats = player:FindFirstChild("leaderstats")
	local cash = leaderstats and leaderstats:FindFirstChild("Cash")
	if cash and cash:IsA("NumberValue") then
		return cash
	end
	return nil
end

Players.PlayerRemoving:Connect(function(player: Player)
	lastSellAt[player] = nil
end)

sellItemsRemote.OnServerEvent:Connect(function(player: Player, rawIds: any, rawType: any)
	if type(rawIds) ~= "table" or type(rawType) ~= "string" then
		return
	end

	local expectedKind: CoreInventory.ItemKind?
	if rawType == "Gobbler" then
		expectedKind = "Goober"
	elseif rawType == "Egg" then
		expectedKind = "Core"
	else
		return
	end

	local now = os.clock()
	if (now - (lastSellAt[player] or 0)) < COOLDOWN_SECONDS then
		return
	end
	lastSellAt[player] = now

	local cleanIds: { string } = {}
	for _, value in rawIds do
		if type(value) == "string" and value ~= "" then
			table.insert(cleanIds, value)
			if #cleanIds >= MAX_BATCH_IDS then
				break
			end
		end
	end
	if #cleanIds == 0 then
		return
	end

	local cashVal = getCashValue(player)
	if not cashVal then
		return
	end

	local removed = CoreInventory.RemoveBatchByIds(player, cleanIds, expectedKind :: CoreInventory.ItemKind)
	if #removed == 0 then
		return
	end

	local totalPayout = 0
	for _, item in removed do
		HeldItem.ClearIfHolding(player, item.Id)
		totalPayout += GooberConfig.CalculateSellPrice(
			item.ItemKind,
			item.ZoneIndex,
			item.Rarity,
			item.SizeLevel,
			item.CashPerSec,
			item.MeteorType
		)
	end

	if totalPayout > 0 then
		local multAttr = player:GetAttribute("IndexCashMult")
		local cashMult = if type(multAttr) == "number" and multAttr >= 1 then multAttr else 1
		local gpCashMult = if player:GetAttribute("OwnsDoubleCash") == true then 2 else 1
		local potionCashMult = if player:GetAttribute("PotionCashActive") == true then 2 else 1
		local friendAttr = player:GetAttribute("FriendBoostMult")
		local friendCashMult = if type(friendAttr) == "number" and friendAttr >= 1 then friendAttr else 1
		local finalMult = cashMult * gpCashMult * potionCashMult * friendCashMult
		if finalMult > 1 then
			totalPayout = math.max(totalPayout, math.round(totalPayout * finalMult))
		end
		cashVal.Value += totalPayout
	end

	noticeRemote:FireClient(
		player,
		string.format(
			'💰 Sold <font color="#FFD43B">%dx</font> for <font color="#52FF7A">+$%s</font>!',
			#removed,
			GooberConfig.FormatNumber(totalPayout)
		)
	)
end)
