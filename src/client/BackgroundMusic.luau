--!strict
-- Lightweight client-side calm background music player controlled by Settings -> Music slider.
-- To swap the track, simply replace MUSIC_ID below with any Roblox Audio Asset ID.

local MUSIC_ID = "rbxassetid://1848354536" -- "Relaxed Scene" (Official Roblox APM Music — public, free, chill simulator vibe)
local MAX_MUSIC_VOLUME = 0.26 -- Comfortable 100% background level so pickaxe, hatch & UI sounds stay crisp

local SoundService = game:GetService("SoundService")

local BackgroundMusic = {}

local musicSound: Sound? = nil
local currentNormalizedVolume = 1.0

local function applyVolume()
	local sound = musicSound
	if not sound or not sound.Parent then
		return
	end
	local targetVol = currentNormalizedVolume * MAX_MUSIC_VOLUME
	sound.Volume = targetVol
	if currentNormalizedVolume <= 0.001 then
		if sound.IsPlaying then
			pcall(function()
				sound:Pause()
			end)
		end
	else
		if not sound.IsPlaying then
			pcall(function()
				if sound.TimePosition > 0 then
					sound:Resume()
				else
					sound:Play()
				end
			end)
		end
	end
end

function BackgroundMusic.SetVolume(normalized: number)
	if type(normalized) ~= "number" or normalized ~= normalized then
		return
	end
	currentNormalizedVolume = math.clamp(normalized, 0, 1)
	applyVolume()
end

function BackgroundMusic.GetVolume(): number
	return currentNormalizedVolume
end

function BackgroundMusic.Init()
	local existing = SoundService:FindFirstChild("BackgroundMusic")
	if existing then
		existing:Destroy()
	end

	local music = Instance.new("Sound")
	music.Name = "BackgroundMusic"
	music.SoundId = MUSIC_ID
	music.Looped = true
	music.Volume = currentNormalizedVolume * MAX_MUSIC_VOLUME
	music.Parent = SoundService
	musicSound = music

	applyVolume()
end

return BackgroundMusic
