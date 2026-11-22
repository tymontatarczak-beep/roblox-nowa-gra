--!strict
-- Server-authoritative Incubator Pads manager:
-- 1) Core placement on Plot_1..Plot_6/IncubatorPads/Pad_1..Pad_6 (Core items only — never Goobers).
-- 2) Heartbeat-driven RemainingTime countdown with x30 speed boost during Meteor Shower (Phase == "Shower").
-- 3) State transitions ("Empty" -> "Incubating" -> "Ready") + HatchPrompt handling ("Hatch")
--    that adds the hatched Goober to inventory, resets the pad, and broadcasts PlayHatchAnimation.
-- 4) Full plot cleanup on PlayerRemoving or plot release.
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MeteorConfig = require(Shared:WaitForChild("MeteorConfig"))
local CoreInventory = require(script.Parent.CoreInventory)
local HeldItem = require(script.Parent.HeldItem)
local BaseGoobers = require(script.Parent.BaseGoobers)
local Remotes = require(script.Parent.Remotes)

local IDLE_RING_COLOR = Color3.fromRGB(215, 224, 238)
local IDLE_RING_TRANSPARENCY = 0.15
local MAX_INTERACT_DIST = 18
local ATTRIBUTE_SYNC_INTERVAL = 0.1
local SHOWER_SPEED_MULT = 30

type ActivePadState = {
	Remaining: number,
	Duration: number,
	LastSyncTime: number,
}

local Incubator = {}

local selectedItemByPlayer: { [Player]: string? } = {}
local activePads: { [Model]: ActivePadState } = {}
local lastNoticeByPlayer: { [Player]: number } = {}
local nextPlacementToken = 0
local initialized = false

local function setPadRing(pad: Model, color: Color3, transparency: number)
	local ring = pad:FindFirstChild("GlowRing")
	if ring and ring:IsA("BasePart") then
		ring.Color = color
		ring.Transparency = transparency
	end
end

local function ensureHatchPrompt(deck: BasePart): ProximityPrompt
	local existing = deck:FindFirstChild("HatchPrompt")
	if existing and existing:IsA("ProximityPrompt") then
		return existing
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "HatchPrompt"
	prompt.ActionText = "Hatch"
	prompt.ObjectText = ""
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Enabled = false
	prompt.Parent = deck
	return prompt
end

local function setPadPrompts(pad: Model, incubateEnabled: boolean, hatchEnabled: boolean)
	local deck = pad.PrimaryPart or pad:FindFirstChild("PadDeck")
	if not (deck and deck:IsA("BasePart")) then
		return
	end
	local incPrompt = deck:FindFirstChild("IncubatePrompt")
	if incPrompt and incPrompt:IsA("ProximityPrompt") then
		incPrompt.Enabled = incubateEnabled
	end
	local hatchPrompt = ensureHatchPrompt(deck)
	hatchPrompt.Enabled = hatchEnabled
end

local function resetPad(pad: Model)
	activePads[pad] = nil
	pad:SetAttribute("State", "Empty")
	pad:SetAttribute("CoreZone", nil)
	pad:SetAttribute("CoreMeteorId", nil)
	pad:SetAttribute("CoreType", nil)
	pad:SetAttribute("CoreRarity", nil)
	pad:SetAttribute("CoreSizeLevel", nil)
	pad:SetAttribute("StartTime", nil)
	pad:SetAttribute("Duration", nil)
	pad:SetAttribute("RemainingTime", nil)
	pad:SetAttribute("IncubationToken", nil)
	setPadRing(pad, IDLE_RING_COLOR, IDLE_RING_TRANSPARENCY)
	setPadPrompts(pad, true, false)
end

local function resetPlotPads(plot: Model)
	local padsFolder = plot:FindFirstChild("IncubatorPads")
	if not padsFolder then
		return
	end
	for _, pad in padsFolder:GetChildren() do
		if pad:IsA("Model") then
			resetPad(pad)
		end
	end
end

local function sendNoticeThrottled(noticeRemote: RemoteEvent, player: Player, message: string)
	local now = os.clock()
	if now - (lastNoticeByPlayer[player] or 0) < 1.5 then
		return
	end
	lastNoticeByPlayer[player] = now
	noticeRemote:FireClient(player, message)
end

local function validatePadOwnerAndDistance(prompt: ProximityPrompt, player: Player): (BasePart?, Model?, Model?)
	local deck = prompt.Parent
	local pad = deck and deck.Parent
	local padsFolder = pad and pad.Parent
	local plot = padsFolder and padsFolder.Parent
	if not (deck and deck:IsA("BasePart") and pad and pad:IsA("Model") and padsFolder and padsFolder.Name == "IncubatorPads" and plot and plot:IsA("Model")) then
		return nil, nil, nil
	end

	-- Only the base owner may interact with their pads
	if plot:GetAttribute("OwnerUserId") ~= player.UserId then
		return nil, nil, nil
	end

	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (hrp and hrp:IsA("BasePart") and humanoid and humanoid.Health > 0) then
		return nil, nil, nil
	end
	if (hrp.Position - deck.Position).Magnitude > MAX_INTERACT_DIST then
		return nil, nil, nil
	end

	return deck, pad, plot
end

local function handleIncubateTriggered(prompt: ProximityPrompt, player: Player, noticeRemote: RemoteEvent)
	local _deck, pad = validatePadOwnerAndDistance(prompt, player)
	if not pad then
		return
	end

	if pad:GetAttribute("State") ~= "Empty" then
		return
	end

	-- Only allow Core items to be placed on incubator pads (never Goobers).
	-- Prioritize the exact Orb currently held in the player's hand.
	local chosenCore: CoreInventory.CoreItem? = nil
	local preferredId = HeldItem.GetHeldItemId(player) or selectedItemByPlayer[player]
	if type(preferredId) == "string" and preferredId ~= "" then
		local selectedItem = CoreInventory.GetById(player, preferredId)
		if selectedItem and selectedItem.ItemKind == "Goober" then
			sendNoticeThrottled(noticeRemote, player, '🐣 That\'s a Goober! Hold an <font color="#C77DFF">Orb</font> to hatch! 🔮')
			return
		end
		chosenCore = CoreInventory.RemoveCoreById(player, preferredId)
		if chosenCore then
			selectedItemByPlayer[player] = nil
			HeldItem.Clear(player)
		end
	end
	if not chosenCore then
		chosenCore = CoreInventory.RemoveFirstCore(player)
		if chosenCore then
			HeldItem.ClearIfHolding(player, chosenCore.Id)
		end
	end

	if not chosenCore then
		sendNoticeThrottled(noticeRemote, player, '🔮 No Orbs yet! <font color="#52FF7A">Smash some meteors</font> first! ⛏️')
		return
	end

	local duration = MeteorConfig.CalculateIncubationTime(chosenCore.ZoneIndex, chosenCore.Rarity, chosenCore.SizeLevel)
	local startTime = workspace:GetServerTimeNow()
	nextPlacementToken += 1

	pad:SetAttribute("CoreZone", chosenCore.ZoneIndex)
	pad:SetAttribute("CoreMeteorId", chosenCore.MeteorId)
	pad:SetAttribute("CoreType", chosenCore.MeteorType)
	pad:SetAttribute("CoreRarity", chosenCore.Rarity)
	pad:SetAttribute("CoreSizeLevel", chosenCore.SizeLevel)
	pad:SetAttribute("StartTime", startTime)
	pad:SetAttribute("Duration", duration)
	pad:SetAttribute("RemainingTime", duration)
	pad:SetAttribute("IncubationToken", nextPlacementToken)
	pad:SetAttribute("State", "Incubating")

	setPadPrompts(pad, false, false)
	setPadRing(pad, MeteorConfig.GetRarityColor(chosenCore.Rarity), 0)

	activePads[pad] = {
		Remaining = duration,
		Duration = duration,
		LastSyncTime = os.clock(),
	}
end

local function handleHatchTriggered(prompt: ProximityPrompt, player: Player, noticeRemote: RemoteEvent, hatchAnimRemote: RemoteEvent)
	local deck, pad, plot = validatePadOwnerAndDistance(prompt, player)
	if not (deck and pad) then
		return
	end

	if pad:GetAttribute("State") ~= "Ready" then
		return
	end

	local rawZone = pad:GetAttribute("CoreZone")
	local rawMeteorId = pad:GetAttribute("CoreMeteorId")
	local rawCoreType = pad:GetAttribute("CoreType")
	local rawRarity = pad:GetAttribute("CoreRarity")
	local rawSizeLevel = pad:GetAttribute("CoreSizeLevel")

	local zoneIndex = if type(rawZone) == "number" then rawZone else 1
	local meteorId = if type(rawMeteorId) == "number" then rawMeteorId else 1
	local meteorType = if type(rawCoreType) == "string" then rawCoreType else nil
	local rarity: MeteorConfig.Rarity = if type(rawRarity) == "string" then (rawRarity :: any) else "Common"
	local sizeLevel = if type(rawSizeLevel) == "number" then rawSizeLevel else 1

	local addedGoober, err = CoreInventory.AddGoober(player, zoneIndex, meteorId, sizeLevel, meteorType, rarity, true)
	if not addedGoober then
		if err == "InventoryFull" then
			sendNoticeThrottled(noticeRemote, player, '🎒 Bag Full! <font color="#FF6B6B">Hatch an Orb</font> to make room! ✨')
		end
		return
	end

	local padPos = deck.Position
	-- PadDeck is a cylinder rotated 90 deg around Z, so top Y = deck.Position.Y + deck.Size.X * 0.5
	local deckTopY = deck.Position.Y + deck.Size.X * 0.5

	resetPad(pad)

	BaseGoobers.CelebratePlot(plot, padPos)

	hatchAnimRemote:FireAllClients(
		player,
		padPos,
		deckTopY,
		addedGoober.ZoneIndex,
		addedGoober.MeteorId,
		addedGoober.MeteorType,
		addedGoober.Rarity,
		addedGoober.Name or "Goober",
		addedGoober.CashPerSec or 1,
		sizeLevel,
		addedGoober.Id
	)
end

function Incubator.Init()
	if initialized then
		return
	end
	initialized = true

	local selectCoreRemote = Remotes.Get("SelectCore")
	local noticeRemote = Remotes.Get("Notice")
	local hatchAnimRemote = Remotes.Get("PlayHatchAnimation")

	selectCoreRemote.OnServerEvent:Connect(function(player: Player, itemId: any)
		if type(itemId) == "string" and itemId ~= "" then
			selectedItemByPlayer[player] = itemId
		else
			selectedItemByPlayer[player] = nil
		end
	end)

	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, player: Player)
		if prompt.Name == "IncubatePrompt" then
			handleIncubateTriggered(prompt, player, noticeRemote)
		elseif prompt.Name == "HatchPrompt" then
			handleHatchTriggered(prompt, player, noticeRemote, hatchAnimRemote)
		end
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		selectedItemByPlayer[player] = nil
		lastNoticeByPlayer[player] = nil

		local plotsFolder = workspace:FindFirstChild("PlotSpawns")
		if plotsFolder then
			for _, plot in plotsFolder:GetChildren() do
				if plot:IsA("Model") and plot:GetAttribute("OwnerUserId") == player.UserId then
					resetPlotPads(plot)
				end
			end
		end
	end)

	-- Watch PlotSpawns OwnerUserId changes so any released plot always resets cleanly
	task.spawn(function()
		while workspace:GetAttribute("MapReady") ~= true do
			task.wait(0.1)
		end

		local plotsFolder = workspace:WaitForChild("PlotSpawns")
		local function watchPlot(plot: Instance)
			if not plot:IsA("Model") then
				return
			end
			plot:GetAttributeChangedSignal("OwnerUserId"):Connect(function()
				local ownerId = plot:GetAttribute("OwnerUserId")
				if type(ownerId) ~= "number" or ownerId == 0 then
					resetPlotPads(plot)
				end
			end)
		end

		plotsFolder.ChildAdded:Connect(watchPlot)
		for _, plot in plotsFolder:GetChildren() do
			watchPlot(plot)
		end
	end)

	-- Track ReplicatedStorage/GameState/Phase for x30 Meteor Shower incubation boost
	local phaseValue: StringValue? = nil
	local lastPhase = "Active"
	task.spawn(function()
		local gameState = ReplicatedStorage:WaitForChild("GameState")
		local phase = gameState:WaitForChild("Phase")
		if phase:IsA("StringValue") then
			phaseValue = phase
			lastPhase = phase.Value
		end
	end)

	-- Heartbeat-driven server incubation countdown (1x in Active, 30x during Shower)
	RunService.Heartbeat:Connect(function(dt: number)
		local currentPhase = if phaseValue then phaseValue.Value else "Active"
		local phaseChanged = currentPhase ~= lastPhase
		lastPhase = currentPhase

		local speed = if currentPhase == "Shower" then SHOWER_SPEED_MULT else 1
		local now = os.clock()
		local clampedDt = math.min(dt, 0.25)

		for pad, state in activePads do
			if not pad.Parent or pad:GetAttribute("State") ~= "Incubating" then
				activePads[pad] = nil
				continue
			end

			state.Remaining = math.max(0, state.Remaining - clampedDt * speed)

			if state.Remaining <= 0 then
				activePads[pad] = nil
				pad:SetAttribute("RemainingTime", 0)
				pad:SetAttribute("State", "Ready")
				setPadPrompts(pad, false, true)
			elseif phaseChanged or (now - state.LastSyncTime >= ATTRIBUTE_SYNC_INTERVAL) then
				state.LastSyncTime = now
				pad:SetAttribute("RemainingTime", state.Remaining)
			end
		end
	end)
end

return Incubator
