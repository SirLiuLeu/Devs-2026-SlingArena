--!strict

local BalanceConfig = require(script.Parent.BalanceConfig)

local LevelConfig = {
	MaxLevel = 100,
	StartingLevel = 1,
	StartingExp = 0,
	StartingDiamonds = 1000,
	StartingAttributePoints = 0,
	StartingSize = 1,
}

function LevelConfig.RequiredExp(level: number): number
	local safeLevel = math.max(1, math.floor(tonumber(level) or 1))
	return BalanceConfig.BaseExp
		+ (safeLevel * BalanceConfig.ExpPerLevel)
		+ math.max(0, tonumber(BalanceConfig.LevelRequiredExpFlatBonus) or 0)
end

return LevelConfig
