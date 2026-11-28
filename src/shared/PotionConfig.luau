--!strict
-- Shared configuration for 5-minute candy Potions & Playtime Rewards milestones.
local PotionConfig = {}

export type PotionKey = "Speed" | "Strength" | "Cash"

export type PotionSpec = {
	Key: PotionKey,
	DisplayName: string,
	ShortName: string,
	Description: string,
	DurationSeconds: number,
	ActiveAttribute: string,
	EndTimeAttribute: string,
	ColorTop: Color3,
	ColorBot: Color3,
	LiquidColor: Color3,
	AccentHex: string,
	IconEmoji: string,
}

export type PlaytimeMilestone = {
	Id: number,
	RequiredSeconds: number,
	TimeLabel: string,
	PotionKey: PotionKey,
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

PotionConfig.POTION_DURATION = 300 -- 5 minutes (300s)

local POTIONS: { PotionSpec } = {
	{
		Key = "Speed",
		DisplayName = "x2 Speed Potion",
		ShortName = "2x Speed",
		Description = "Doubles Walk Speed (x2) for 5 min!",
		DurationSeconds = 300,
		ActiveAttribute = "PotionSpeedActive",
		EndTimeAttribute = "PotionEnd_Speed",
		ColorTop = rgb(72, 232, 255),
		ColorBot = rgb(26, 134, 242),
		LiquidColor = rgb(58, 224, 255),
		AccentHex = "#48E8FF",
		IconEmoji = "⚡",
	},
	{
		Key = "Strength",
		DisplayName = "x2 Strength Potion",
		ShortName = "2x Strength",
		Description = "Doubles Training Rock Strength (x2) for 5 min!",
		DurationSeconds = 300,
		ActiveAttribute = "PotionStrengthActive",
		EndTimeAttribute = "PotionEnd_Strength",
		ColorTop = rgb(255, 96, 224),
		ColorBot = rgb(164, 38, 232),
		LiquidColor = rgb(246, 78, 220),
		AccentHex = "#FF66E0",
		IconEmoji = "💪",
	},
	{
		Key = "Cash",
		DisplayName = "x2 Cash Potion",
		ShortName = "2x Cash",
		Description = "Doubles all Cash earned (x2) for 5 min!",
		DurationSeconds = 300,
		ActiveAttribute = "PotionCashActive",
		EndTimeAttribute = "PotionEnd_Cash",
		ColorTop = rgb(102, 255, 118),
		ColorBot = rgb(28, 186, 62),
		LiquidColor = rgb(72, 248, 96),
		AccentHex = "#52FF7A",
		IconEmoji = "💵",
	},
}

local byKey: { [string]: PotionSpec } = {}
for _, spec in POTIONS do
	byKey[spec.Key] = spec
end

PotionConfig.Potions = POTIONS
PotionConfig.ByKey = byKey

-- 3 Playtime Rewards milestones (session playtime)
PotionConfig.PlaytimeMilestones = {
	{
		Id = 1,
		RequiredSeconds = 5 * 60, -- 5 min
		TimeLabel = "5 min",
		PotionKey = "Speed",
	},
	{
		Id = 2,
		RequiredSeconds = 15 * 60, -- 15 min
		TimeLabel = "15 min",
		PotionKey = "Strength",
	},
	{
		Id = 3,
		RequiredSeconds = 30 * 60, -- 30 min
		TimeLabel = "30 min",
		PotionKey = "Cash",
	},
} :: { PlaytimeMilestone }

function PotionConfig.Get(key: string): PotionSpec?
	return byKey[key]
end

function PotionConfig.GetMilestone(id: number): PlaytimeMilestone?
	for _, m in PotionConfig.PlaytimeMilestones do
		if m.Id == id then
			return m
		end
	end
	return nil
end

function PotionConfig.FormatMMSS(seconds: number): string
	local s = math.max(0, math.ceil(seconds))
	local mins = math.floor(s / 60)
	local secs = s % 60
	return string.format("%02d:%02d", mins, secs)
end

return PotionConfig
