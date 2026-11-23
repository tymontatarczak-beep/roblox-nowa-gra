--!strict
-- 6-level Base / Pen Upgrade configuration ("Upgrade Pen"):
-- Level 1 (Starter, 5 Gobblers) up to Level 6 (Royal Gold & White MAX, 10 Gobblers).
-- Also provides shared cash formatting and plot dimension helpers.

export type BaseLevelConfig = {
	Level: number,
	Name: string,
	MaxGobblers: number,
	Price: number,
	ExtraLength: number,
	FloorColor: Color3,
	RailColor: Color3,
	PostColor: Color3,
	AccentColor: Color3,
	AccentMaterial: Enum.Material,
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local M = Enum.Material

local BASE_WIDTH = 42
local BASE_LENGTH = 42
local PLOT_FLOOR_TOP = 0.3

local LEVELS: { BaseLevelConfig } = {
	{
		Level = 1,
		Name = "Classic Pen",
		MaxGobblers = 5,
		Price = 0,
		ExtraLength = 0,
		FloorColor = rgb(142, 234, 98),
		RailColor = rgb(244, 248, 255),
		PostColor = rgb(36, 52, 86),
		AccentColor = rgb(98, 148, 238),
		AccentMaterial = M.SmoothPlastic,
	},
	{
		Level = 2,
		Name = "Sky Pen",
		MaxGobblers = 6,
		Price = 3500,
		ExtraLength = 8,
		FloorColor = rgb(132, 236, 118),
		RailColor = rgb(245, 252, 255),
		PostColor = rgb(58, 186, 255),
		AccentColor = rgb(120, 226, 255),
		AccentMaterial = M.SmoothPlastic,
	},
	{
		Level = 3,
		Name = "Emerald Pen",
		MaxGobblers = 7,
		Price = 35000,
		ExtraLength = 14,
		FloorColor = rgb(118, 232, 110),
		RailColor = rgb(168, 255, 192),
		PostColor = rgb(26, 168, 84),
		AccentColor = rgb(78, 255, 128),
		AccentMaterial = M.SmoothPlastic,
	},
	{
		Level = 4,
		Name = "Neon Pen",
		MaxGobblers = 8,
		Price = 250000,
		ExtraLength = 20,
		FloorColor = rgb(122, 224, 128),
		RailColor = rgb(198, 92, 255),
		PostColor = rgb(68, 36, 118),
		AccentColor = rgb(216, 104, 255),
		AccentMaterial = M.Neon,
	},
	{
		Level = 5,
		Name = "Ruby Pen",
		MaxGobblers = 9,
		Price = 1800000,
		ExtraLength = 26,
		FloorColor = rgb(128, 226, 112),
		RailColor = rgb(255, 76, 98),
		PostColor = rgb(148, 24, 46),
		AccentColor = rgb(255, 92, 118),
		AccentMaterial = M.Neon,
	},
	{
		Level = 6,
		Name = "Royal Pen",
		MaxGobblers = 10,
		Price = 10000000,
		ExtraLength = 32,
		FloorColor = rgb(148, 238, 108),
		RailColor = rgb(255, 252, 240),
		PostColor = rgb(255, 198, 42),
		AccentColor = rgb(255, 226, 86),
		AccentMaterial = M.Neon,
	},
}

local BaseUpgradeConfig = {
	MAX_LEVEL = #LEVELS,
	BASE_WIDTH = BASE_WIDTH,
	BASE_LENGTH = BASE_LENGTH,
	PLOT_FLOOR_TOP = PLOT_FLOOR_TOP,
	Levels = LEVELS,
}

function BaseUpgradeConfig.Get(level: number?): BaseLevelConfig
	local idx = if type(level) == "number" then math.clamp(math.floor(level), 1, #LEVELS) else 1
	return LEVELS[idx]
end

function BaseUpgradeConfig.GetNext(level: number?): BaseLevelConfig?
	local idx = if type(level) == "number" then math.floor(level) else 1
	if idx < 1 then
		return LEVELS[2]
	end
	if idx >= #LEVELS then
		return nil
	end
	return LEVELS[idx + 1]
end

function BaseUpgradeConfig.GetMaxGobblers(level: number?): number
	return BaseUpgradeConfig.Get(level).MaxGobblers
end

function BaseUpgradeConfig.GetTotalLength(level: number?): number
	return BASE_LENGTH + BaseUpgradeConfig.Get(level).ExtraLength
end

-- Compact candy cash formatting: "$3.5K", "$35K", "$250K", "$1.8M", "$10M"
local SUFFIXES = { "", "K", "M", "B", "T", "Qa" }
function BaseUpgradeConfig.FormatCash(amount: number): string
	local absN = math.abs(amount)
	if absN < 1000 then
		return "$" .. tostring(math.floor(amount + 0.5))
	end
	local tier = math.min(math.floor(math.log10(absN) / 3), #SUFFIXES - 1)
	local scaled = amount / (10 ^ (tier * 3))
	local text = string.format("%.1f", scaled):gsub("%.0$", "")
	return "$" .. text .. SUFFIXES[tier + 1]
end

return BaseUpgradeConfig
