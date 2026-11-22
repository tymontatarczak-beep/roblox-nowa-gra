--!strict
-- Server-authoritative Incubator Pads manager:
-- Handles core placement on Plot_1..Plot_6/IncubatorPads/Pad_1..Pad_6, server-side incubation timers,
-- State transitions ("Empty" -> "Incubating" -> "Ready"), and full plot cleanup on PlayerRemoving.
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MeteorConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MeteorConfig"))
local CoreInventory = require(script.Parent.CoreInventory)
local Remotes = require(script.Parent.Remotes)

local IDLE_RING_COLOR = Color3.fromRGB(215, 224, 238)
local IDLE_RING_TRANSPARENCY = 0.15
local MAX_INTERACT_DIST = 18
local TICK_INTERVAL = 0.25

local Incubator = {}

local selectedCoreByPlayer: { [Player]: string? } = {}
local activePads: { [Model]: number } = {} -- pad -> serverEndTime
local lastNoticeByPlayer: { [Player]: number } = {}
local initialized = false

local function setPadRing(pad: Model, color: Color3, transparency: number)
	local ring = pad:FindFirstChild("GlowRing")
	if ring and ring:IsA("BasePart") then
		ring.Color = color
		ring.Transparency = transparency
	end
end

local function setPadPromptEnabled(pad: Model, enabled: boolean)
	local deck = pad.PrimaryPart or pad:FindFirstChild("PadDeck")
	local prompt = deck and deck:FindFirstChild("IncubatePrompt")
	if prompt and prompt:IsA("ProximityPrompt") then
		prompt.Enabled = enabled
	end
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
	setPadRing(pad, IDLE_RING_COLOR, IDLE_RING_TRANSPARENCY)
	setPadPromptEnabled(pad, true)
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

local function handlePromptTriggered(prompt: ProximityPrompt, player: Player, noticeRemote: RemoteEvent)
	if prompt.Name ~= "IncubatePrompt" then
		return
	end

	local deck = prompt.Parent
	local pad = deck and deck.Parent
	local padsFolder = pad and pad.Parent
	local plot = padsFolder and padsFolder.Parent
	if not (deck and deck:IsA("BasePart") and pad and pad:IsA("Model") and padsFolder and padsFolder.Name == "IncubatorPads" and plot and plot:IsA("Model")) then
		return
	end

	-- Only the base owner may place cores on their pads
	if plot:GetAttribute("OwnerUserId") ~= player.UserId then
		return
	end

	-- Must be empty
	if pad:GetAttribute("State") ~= "Empty" then
		return
	end

	-- Basic distance & alive check
	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (hrp and hrp:IsA("BasePart") and humanoid and humanoid.Health > 0) then
		return
	end
	if (hrp.Position - deck.Position).Magnitude > MAX_INTERACT_DIST then
		return
	end

	-- Use currently selected hotbar core if valid, otherwise fall back to first core in inventory
	local chosenCore: CoreInventory.CoreItem? = nil
	local selectedId = selectedCoreByPlayer[player]
	if type(selectedId) == "string" and selectedId ~= "" then
		chosenCore = CoreInventory.RemoveById(player, selectedId)
		if chosenCore then
			selectedCoreByPlayer[player] = nil
		end
	end
	if not chosenCore then
		chosenCore = CoreInventory.RemoveFirst(player)
	end

	if not chosenCore then
		sendNoticeThrottled(noticeRemote, player, "No cores in inventory! Mine meteors first!")
		return
	end

	local duration = MeteorConfig.CalculateIncubationTime(chosenCore.ZoneIndex, chosenCore.Rarity, chosenCore.SizeLevel)
	local startTime = workspace:GetServerTimeNow()

	pad:SetAttribute("CoreZone", chosenCore.ZoneIndex)
	pad:SetAttribute("CoreMeteorId", chosenCore.MeteorId)
	pad:SetAttribute("CoreType", chosenCore.MeteorType)
	pad:SetAttribute("CoreRarity", chosenCore.Rarity)
	pad:SetAttribute("CoreSizeLevel", chosenCore.SizeLevel)
	pad:SetAttribute("StartTime", startTime)
	pad:SetAttribute("Duration", duration)
	pad:SetAttribute("State", "Incubating")

	setPadPromptEnabled(pad, false)
	setPadRing(pad, MeteorConfig.GetRarityColor(chosenCore.Rarity), 0)

	activePads[pad] = startTime + duration
end

function Incubator.Init()
	if initialized then
		return
	end
	initialized = true

	local selectCoreRemote = Remotes.Get("SelectCore")
	local noticeRemote = Remotes.Get("Notice")

	selectCoreRemote.OnServerEvent:Connect(function(player: Player, coreId: any)
		if type(coreId) == "string" and coreId ~= "" then
			selectedCoreByPlayer[player] = coreId
		else
			selectedCoreByPlayer[player] = nil
		end
	end)

	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, player: Player)
		handlePromptTriggered(prompt, player, noticeRemote)
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		selectedCoreByPlayer[player] = nil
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

	-- Also watch PlotSpawns OwnerUserId changes so any released plot always resets cleanly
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

	-- Lightweight server incubation completion loop
	task.spawn(function()
		while true do
			task.wait(TICK_INTERVAL)
			local now = workspace:GetServerTimeNow()
			for pad, endTime in activePads do
				if not pad.Parent then
					activePads[pad] = nil
				elseif now >= endTime then
					activePads[pad] = nil
					if pad:GetAttribute("State") == "Incubating" then
						pad:SetAttribute("State", "Ready")
					end
				end
			end
		end
	end)
end

return Incubator
