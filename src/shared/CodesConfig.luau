--!strict
-- Centralized table of redeemable promo codes.
-- Keys MUST be uppercase; player input is trimmed and converted with string.upper().
-- Set Active = false to expire a code without deleting it.

export type CodeReward = {
	Cash: number?,
	Strength: number?,
	Active: boolean,
}

local CodesConfig = {}

CodesConfig.Codes = {
	RELEASE = {
		Cash = 500,
		Strength = 100,
		Active = true,
	},
	HYPE = {
		Cash = 1000,
		Strength = 0,
		Active = true,
	},
	["1YMS0N"] = {
		Cash = 1500,
		Strength = 250,
		Active = true,
	},
} :: { [string]: CodeReward }

function CodesConfig.Normalize(rawCode: string): string
	local trimmed = string.match(rawCode, "^%s*(.-)%s*$") or ""
	return string.upper(trimmed)
end

function CodesConfig.Get(rawCode: string): (string, CodeReward?)
	local normalized = CodesConfig.Normalize(rawCode)
	if normalized == "" then
		return "", nil
	end
	return normalized, CodesConfig.Codes[normalized]
end

return CodesConfig
