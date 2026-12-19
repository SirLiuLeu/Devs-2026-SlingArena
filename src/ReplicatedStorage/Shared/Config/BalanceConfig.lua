--!strict

local BalanceConfig = {
	MaxDamagePerHit = 5000,
	MaxVelocity = 170,
	MaxChargeSelfDamage = 18,
	BaseSize = 1,
	LevelGrowthMultiplier = 0.08,
	BaseDamage = 20,
	BaseExp = 24,
	ExpPerLevel = 0.8,
	LevelRequiredExpFlatBonus = 50,
	LauncherRegenIdleDelaySeconds = 3,
	LauncherRegenIntervalSeconds = 5,
	LauncherRegenSpeedThreshold = 1,
	KillExp = 120,
	TeamExpShareRadius = 30,
	TeamExpShareMultiplier = 0.5,
	DefaultHpPotions = 25,
	HpPotionHealAmount = 1000,
	HpPotionCooldown = 3,
	HumanMaxHP = 5000,
	HumanSafeZoneDamageMultiplier = 0.1,
}

return BalanceConfig
