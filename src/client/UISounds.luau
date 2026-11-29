--!strict
-- Lightweight client-side UI & gameplay sound module.
-- Uses clean, subtle soft-pop & built-in chime assets with low volume and slight PlaybackSpeed jitter.
local SoundService = game:GetService("SoundService")

local UISounds = {}

local SOUND_SOFT_POP = "rbxassetid://6895079853"
local SOUND_HATCH_CRACK = "rbxassetid://6895079853"
local SOUND_PING = "rbxasset://sounds/electronicpingshort.wav"
local SOUND_ROCK_THUD = "rbxasset://sounds/action_jump_land.mp3"

local HOVER_COOLDOWN = 0.045
local lastHoverAt = 0
local sfxVolumeScale = 1.0

local soundFolder: Folder? = nil

function UISounds.SetVolumeScale(scale: number)
	if type(scale) ~= "number" or scale ~= scale then
		return
	end
	sfxVolumeScale = math.clamp(scale, 0, 1)
end

function UISounds.GetVolumeScale(): number
	return sfxVolumeScale
end

local function getSoundFolder(): Folder
	if soundFolder and soundFolder.Parent then
		return soundFolder
	end
	local existing = SoundService:FindFirstChild("UISounds")
	if existing and existing:IsA("Folder") then
		soundFolder = existing
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "UISounds"
	folder.Parent = SoundService
	soundFolder = folder
	return folder
end

local function jitter(basePitch: number, spread: number): number
	if spread <= 0 then
		return basePitch
	end
	return basePitch + (math.random() * 2 - 1) * spread
end

local function playOneShot(soundId: string, volume: number, basePitch: number, pitchSpread: number?, maxLifetime: number?)
	if sfxVolumeScale <= 0.001 then
		return
	end
	pcall(function()
		local sound = Instance.new("Sound")
		sound.SoundId = soundId
		sound.Volume = volume * sfxVolumeScale
		sound.PlaybackSpeed = jitter(basePitch, pitchSpread or 0.04)
		sound.Parent = getSoundFolder()
		sound:Play()

		local cleaned = false
		local function cleanup()
			if cleaned then
				return
			end
			cleaned = true
			if sound.Parent then
				sound:Destroy()
			end
		end

		sound.Ended:Once(cleanup)
		task.delay(maxLifetime or 1.2, cleanup)
	end)
end

-- Very quiet, subtle tick when hovering buttons or cards (throttled to prevent spam)
function UISounds.PlayHover()
	local now = os.clock()
	if (now - lastHoverAt) < HOVER_COOLDOWN then
		return
	end
	lastHoverAt = now
	playOneShot(SOUND_SOFT_POP, 0.14, 1.32, 0.04, 0.4)
end

-- Short, soft click for HUD buttons and actions
function UISounds.PlayClick()
	playOneShot(SOUND_SOFT_POP, 0.22, 1.05, 0.04, 0.5)
end

-- Slightly brighter soft click for switching tabs (Pickaxes / Speed, Gobblers / Orbs, etc.)
function UISounds.PlayTab()
	playOneShot(SOUND_SOFT_POP, 0.22, 1.15, 0.03, 0.5)
end

-- Soft pop when opening a window or panel (Shop, Inventory, HUD modals)
function UISounds.PlayOpen()
	playOneShot(SOUND_SOFT_POP, 0.25, 1.1, 0.02, 0.5)
end

-- Slightly lower soft pop when closing a window or panel
function UISounds.PlayClose()
	playOneShot(SOUND_SOFT_POP, 0.25, 0.9, 0.02, 0.5)
end

-- Light, non-fatiguing tick/pop for each Strength training rep (PlaybackSpeed 0.95–1.10)
function UISounds.PlayTrainTick()
	playOneShot(SOUND_SOFT_POP, 0.2, 1.025, 0.075, 0.45)
end

-- Crisp, short pickaxe-hitting-stone sound for the Training Rock
function UISounds.PlayRockHit(isBoosted: boolean?)
	local pitchBoost = if isBoosted then 0.18 else 0
	playOneShot(SOUND_ROCK_THUD, 0.26, 1.65 + pitchBoost, 0.12, 0.45)
	playOneShot(SOUND_SOFT_POP, 0.18, 1.28 + pitchBoost, 0.08, 0.4)
end

-- Snappy candy bonk/slap sound for Pickaxe PvP hits (scales shimmer with Index Aura tier)
function UISounds.PlaySlapHit(auraZone: number?)
	local z = if type(auraZone) == "number" then math.clamp(auraZone, 0, 5) else 0
	playOneShot(SOUND_ROCK_THUD, 0.36, 1.35 + z * 0.08, 0.06, 0.45)
	playOneShot(SOUND_SOFT_POP, 0.34, 1.45 + z * 0.10, 0.05, 0.45)
	if z >= 3 then
		playOneShot(SOUND_PING, 0.26, 1.25 + z * 0.14, 0.03, 0.65)
	end
end

-- Crisp, lightweight swoosh sound when swinging the PvP Hammer
function UISounds.PlayHammerSwing(hammerTier: number?)
	local z = if type(hammerTier) == "number" then math.clamp(hammerTier, 0, 5) else 0
	playOneShot(SOUND_SOFT_POP, 0.22, 0.86 + z * 0.04, 0.04, 0.35)
end

-- Short candy sparkle chime when upgrading the Training Rock
function UISounds.PlayUpgradeCelebration()
	playOneShot(SOUND_PING, 0.34, 1.22, 0.02, 0.75)
	task.delay(0.07, function()
		playOneShot(SOUND_PING, 0.32, 1.54, 0.02, 0.75)
	end)
	task.delay(0.14, function()
		playOneShot(SOUND_PING, 0.28, 1.92, 0.02, 0.85)
	end)
end

-- Short escalating tension/shake sound for each right-left jerk during Orb hatching
function UISounds.PlayHatchShake(pitch: number?)
	local p = pitch or 1.0
	playOneShot(SOUND_SOFT_POP, 0.28, p, 0, 0.35)
	playOneShot(SOUND_ROCK_THUD, 0.14, p * 1.15, 0, 0.3)
end

-- Juicy celebratory pop right as the Orb bursts open
function UISounds.PlayHatchPop()
	playOneShot(SOUND_SOFT_POP, 0.42, 1.55, 0.02, 0.5)
	playOneShot(SOUND_PING, 0.36, 1.72, 0.02, 0.65)
end

-- Subtle egg crack / pop during hatch shake & burst
function UISounds.PlayHatchCrack(pitch: number?)
	playOneShot(SOUND_HATCH_CRACK, 0.22, pitch or 1.25, 0.04, 0.5)
end

-- Clean, satisfying chime / sparkle when a hatched Gobbler is revealed
function UISounds.PlayHatchReveal(rarity: string?)
	if rarity == "Eternal" then
		-- Ethereal 6-note celestial Eternal discovery arpeggio
		playOneShot(SOUND_PING, 0.36, 1.0, 0.01, 1.1)
		task.delay(0.08, function()
			playOneShot(SOUND_PING, 0.35, 1.26, 0.01, 1.1)
		end)
		task.delay(0.16, function()
			playOneShot(SOUND_PING, 0.34, 1.58, 0.01, 1.1)
		end)
		task.delay(0.24, function()
			playOneShot(SOUND_PING, 0.32, 1.98, 0.01, 1.2)
		end)
		task.delay(0.33, function()
			playOneShot(SOUND_PING, 0.30, 2.38, 0.01, 1.25)
		end)
		task.delay(0.43, function()
			playOneShot(SOUND_PING, 0.28, 2.84, 0.01, 1.35)
		end)
		return
	end
	if rarity == "Secret" then
		-- Radiant 5-note luminous Secret discovery arpeggio
		playOneShot(SOUND_PING, 0.36, 1.05, 0.01, 1.0)
		task.delay(0.08, function()
			playOneShot(SOUND_PING, 0.34, 1.32, 0.01, 1.0)
		end)
		task.delay(0.16, function()
			playOneShot(SOUND_PING, 0.32, 1.66, 0.01, 1.0)
		end)
		task.delay(0.24, function()
			playOneShot(SOUND_PING, 0.30, 2.08, 0.01, 1.1)
		end)
		task.delay(0.34, function()
			playOneShot(SOUND_PING, 0.28, 2.52, 0.01, 1.2)
		end)
		return
	end
	if rarity == "Cosmic" then
		-- Rich royal 4-note shimmering cosmic discovery arpeggio (low-volume, crisp, celebratory)
		playOneShot(SOUND_PING, 0.34, 1.12, 0.015, 0.9)
		task.delay(0.08, function()
			playOneShot(SOUND_PING, 0.32, 1.42, 0.015, 0.9)
		end)
		task.delay(0.16, function()
			playOneShot(SOUND_PING, 0.30, 1.78, 0.015, 0.95)
		end)
		task.delay(0.25, function()
			playOneShot(SOUND_PING, 0.28, 2.24, 0.015, 1.1)
		end)
		return
	end

	playOneShot(SOUND_PING, 0.35, 1.32, 0.02, 0.8)
	task.delay(0.07, function()
		playOneShot(SOUND_PING, 0.28, 1.68, 0.02, 0.8)
	end)
	if rarity == "Legendary" or rarity == "Mythic" then
		task.delay(0.14, function()
			playOneShot(SOUND_PING, 0.24, 2.02, 0.02, 0.85)
		end)
	end
end

-- Crisp chime when equipping an owned pickaxe / item
function UISounds.PlayEquip()
	playOneShot(SOUND_PING, 0.34, 1.16, 0.04, 0.8)
end

-- Cheerful two-note chime / cash confirmation on purchase or sale
function UISounds.PlayBuy()
	playOneShot(SOUND_PING, 0.38, 1.24, 0.03, 0.8)
	task.delay(0.075, function()
		playOneShot(SOUND_PING, 0.34, 1.58, 0.03, 0.8)
	end)
end

-- Juicy celebratory cash-cascade chime when collecting Offline Cash mountain
function UISounds.PlayCashCollect()
	playOneShot(SOUND_SOFT_POP, 0.38, 1.45, 0.02, 0.5)
	playOneShot(SOUND_PING, 0.40, 1.18, 0.02, 0.85)
	task.delay(0.065, function()
		playOneShot(SOUND_PING, 0.38, 1.48, 0.02, 0.85)
	end)
	task.delay(0.13, function()
		playOneShot(SOUND_PING, 0.36, 1.82, 0.02, 0.9)
	end)
	task.delay(0.20, function()
		playOneShot(SOUND_PING, 0.32, 2.24, 0.02, 1.0)
	end)
end

-- Bubbly candy potion gulp + sparkle chime when drinking a potion from Backpack -> Items
function UISounds.PlayPotionDrink()
	playOneShot(SOUND_SOFT_POP, 0.34, 0.88, 0.03, 0.45)
	task.delay(0.08, function()
		playOneShot(SOUND_SOFT_POP, 0.36, 1.12, 0.03, 0.45)
	end)
	task.delay(0.16, function()
		playOneShot(SOUND_SOFT_POP, 0.34, 1.38, 0.03, 0.45)
	end)
	task.delay(0.22, function()
		playOneShot(SOUND_PING, 0.34, 1.48, 0.02, 0.8)
	end)
	task.delay(0.30, function()
		playOneShot(SOUND_PING, 0.30, 1.88, 0.02, 0.85)
	end)
end

-- Short low buzz when player cannot afford an item or action is rejected
function UISounds.PlayError()
	playOneShot(SOUND_PING, 0.30, 0.52, 0.03, 0.6)
	task.delay(0.08, function()
		playOneShot(SOUND_PING, 0.26, 0.42, 0.02, 0.6)
	end)
end

-- Subtle, exciting alarm/discovery chime when a Secret spawns in Volcano
function UISounds.PlaySecretSpawnAlert()
	playOneShot(SOUND_PING, 0.34, 1.18, 0.01, 0.9)
	task.delay(0.11, function()
		playOneShot(SOUND_PING, 0.36, 1.48, 0.01, 0.9)
	end)
	task.delay(0.22, function()
		playOneShot(SOUND_PING, 0.34, 1.86, 0.01, 1.0)
	end)
	task.delay(0.36, function()
		playOneShot(SOUND_PING, 0.30, 2.24, 0.01, 1.15)
	end)
end

-- Delicate, epic celestial discovery chime when an Eternal spawns in Cosmic
function UISounds.PlayEternalSpawnAlert()
	playOneShot(SOUND_PING, 0.32, 1.06, 0.01, 1.0)
	task.delay(0.10, function()
		playOneShot(SOUND_PING, 0.34, 1.34, 0.01, 1.0)
	end)
	task.delay(0.20, function()
		playOneShot(SOUND_PING, 0.35, 1.68, 0.01, 1.1)
	end)
	task.delay(0.31, function()
		playOneShot(SOUND_PING, 0.34, 2.12, 0.01, 1.2)
	end)
	task.delay(0.44, function()
		playOneShot(SOUND_PING, 0.30, 2.66, 0.01, 1.35)
	end)
end

return UISounds
