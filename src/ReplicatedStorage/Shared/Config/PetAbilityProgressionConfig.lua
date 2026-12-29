--!strict

-- Existing milestones and values through level 20 are retained. Level 20 is
-- 80% of the extended Level1->Level50 range; levels 21-50 supply the last 20%.
local PetAbilityProgressionConfig = {}

PetAbilityProgressionConfig.MaxLevel = 50
-- Titan's Player-Level geometry growth is linear from Player Level 1 to MaxLevel.
PetAbilityProgressionConfig.TitanGeometryGrowthMultiplierCap = 2
PetAbilityProgressionConfig.Milestones = { 1, 5, 10, 15, 20, 25, 30, 35, 40, 45, 50 }

PetAbilityProgressionConfig.Abilities = {
	ExpBonus = {
		[1] = { expBonus = 0.30 }, [5] = { expBonus = 0.35 }, [10] = { expBonus = 0.40 },
		[15] = { expBonus = 0.45 }, [20] = { expBonus = 0.50 },
		Level50 = { expBonus = 0.55 },
	},
	Titan = {
		[1] = { weightMultiplier = 1.00, geometryMultiplier = 1.00, incomingKnockbackMultiplier = 0.90, outgoingKnockbackMultiplier = 1.10 },
		[5] = { weightMultiplier = 1.06, geometryMultiplier = 1.08, incomingKnockbackMultiplier = 0.86, outgoingKnockbackMultiplier = 1.14 },
		[10] = { weightMultiplier = 1.135, geometryMultiplier = 1.18, incomingKnockbackMultiplier = 0.81, outgoingKnockbackMultiplier = 1.19 },
		[15] = { weightMultiplier = 1.21, geometryMultiplier = 1.28, incomingKnockbackMultiplier = 0.76, outgoingKnockbackMultiplier = 1.24 },
		[20] = { weightMultiplier = 1.29, geometryMultiplier = 1.38, incomingKnockbackMultiplier = 0.71, outgoingKnockbackMultiplier = 1.29 },
		Level50 = { weightMultiplier = 1.3625, geometryMultiplier = 1.475, incomingKnockbackMultiplier = 0.6625, outgoingKnockbackMultiplier = 1.3375 },
	},
	LauncherBoost = {
		[1] = { launcherStatMultiplier = 1.10 }, [5] = { launcherStatMultiplier = 1.10 },
		[10] = { launcherStatMultiplier = 1.10 }, [15] = { launcherStatMultiplier = 1.10 },
		[20] = { launcherStatMultiplier = 1.10 }, Level50 = { launcherStatMultiplier = 1.10 },
	},
	PetBaseBoost = {
		[1] = { petBaseStatsMultiplier = 2.0 }, [5] = { petBaseStatsMultiplier = 2.0 },
		[10] = { petBaseStatsMultiplier = 2.0 }, [15] = { petBaseStatsMultiplier = 2.0 },
		[20] = { petBaseStatsMultiplier = 2.0 }, Level50 = { petBaseStatsMultiplier = 2.0 },
	},
	LastStand = {
		[1] = { lastStandMaxDamageBonus = 0.20 }, [5] = { lastStandMaxDamageBonus = 0.22 },
		[10] = { lastStandMaxDamageBonus = 0.24 }, [15] = { lastStandMaxDamageBonus = 0.27 },
		[20] = { lastStandMaxDamageBonus = 0.30 }, Level50 = { lastStandMaxDamageBonus = 0.40 },
	},
	FullForce = {
		[1] = { fullForceDamageBonus = 0.10 }, [5] = { fullForceDamageBonus = 0.11 },
		[10] = { fullForceDamageBonus = 0.12 }, [15] = { fullForceDamageBonus = 0.13 },
		[20] = { fullForceDamageBonus = 0.15 }, Level50 = { fullForceDamageBonus = 0.25 },
	},
	Lifesteal = {
		[1] = { playerLifestealPercent = 0.02, foodLifestealPercent = 0.01 },
		[5] = { playerLifestealPercent = 0.02, foodLifestealPercent = 0.01 },
		[10] = { playerLifestealPercent = 0.02, foodLifestealPercent = 0.01 },
		[15] = { playerLifestealPercent = 0.02, foodLifestealPercent = 0.01 },
		[20] = { playerLifestealPercent = 0.02, foodLifestealPercent = 0.01 },
		Level50 = { playerLifestealPercent = 0.02, foodLifestealPercent = 0.01 },
	},
	MaxHPBoost = {
		[1] = { maxHPMultiplier = 1.30 }, [5] = { maxHPMultiplier = 1.31 },
		[10] = { maxHPMultiplier = 1.32 }, [15] = { maxHPMultiplier = 1.33 },
		[20] = { maxHPMultiplier = 1.35 }, Level50 = { maxHPMultiplier = 1.45 },
	},
	DamageBoost = {
		[1] = { baseDamageMultiplier = 1.20 }, [5] = { baseDamageMultiplier = 1.21 },
		[10] = { baseDamageMultiplier = 1.22 }, [15] = { baseDamageMultiplier = 1.23 },
		[20] = { baseDamageMultiplier = 1.25 }, Level50 = { baseDamageMultiplier = 1.30 },
	},
	MoveSpeedBoost = {
		[1] = { moveSpeedMultiplier = 1.25 }, [5] = { moveSpeedMultiplier = 1.26 },
		[10] = { moveSpeedMultiplier = 1.27 }, [15] = { moveSpeedMultiplier = 1.28 },
		[20] = { moveSpeedMultiplier = 1.30 }, Level50 = { moveSpeedMultiplier = 1.35 },
	},
	AbsorbShield = {
		[1] = { absorbCapacity = 2000, refreshInterval = 15 },
		[5] = { absorbCapacity = 2500, refreshInterval = 15 },
		[10] = { absorbCapacity = 3000, refreshInterval = 15 },
		[15] = { absorbCapacity = 3500, refreshInterval = 15 },
		[20] = { absorbCapacity = 4500, refreshInterval = 15 },
		Level50 = { absorbCapacity = 5000, refreshInterval = 15 },
	},
	-- Fish: each equipped instance runs its own healAmount HP tick.
	-- HealingReceivedMultiplier adds over the 1.0x baseline for external healing;
	-- Regeneration.lua bypasses this multiplier for the fixed per-instance tick.
	Regeneration = {
		[1] = { healAmount = 200, tickInterval = 1, healingReceivedMultiplier = 1.20 },
		[5] = { healAmount = 220, tickInterval = 1, healingReceivedMultiplier = 1.21 },
		[10] = { healAmount = 240, tickInterval = 1, healingReceivedMultiplier = 1.23 },
		[15] = { healAmount = 260, tickInterval = 1, healingReceivedMultiplier = 1.25 },
		[20] = { healAmount = 280, tickInterval = 1, healingReceivedMultiplier = 1.28 },
		Level50 = { healAmount = 300, tickInterval = 1, healingReceivedMultiplier = 1.30 },
	},
	-- Burn damage progression belongs to the Phoenix Pet AbilityID.
	PlasmaBall = {
		-- Fixed projectile tuning across Pet levels; numeric values remain config-owned.
		[1] = {
			attackInterval = 3,
			projectileSpeed = 15,
			homingTurnRate = 12,
			projectileDamage = 1500,
			targetRange = 40,
			playerImpactCenterRadius = 4,
			projectileRadius = 1.5,
			projectileLifetime = 10,
			playerTargetLockDuration = 5,
			maxActiveProjectiles = 1,
			castFacingDuration = 1.25,
		},
		[5] = {
			attackInterval = 3,
			projectileSpeed = 15,
			homingTurnRate = 12,
			projectileDamage = 1500,
			targetRange = 40,
			playerImpactCenterRadius = 4,
			projectileRadius = 1.5,
			projectileLifetime = 10,
			playerTargetLockDuration = 5,
			maxActiveProjectiles = 1,
			castFacingDuration = 1.25,
		},
		[10] = {
			attackInterval = 3,
			projectileSpeed = 15,
			homingTurnRate = 12,
			projectileDamage = 1500,
			targetRange = 40,
			playerImpactCenterRadius = 4,
			projectileRadius = 1.5,
			projectileLifetime = 10,
			playerTargetLockDuration = 5,
			maxActiveProjectiles = 1,
			castFacingDuration = 1.25,
		},
		[15] = {
			attackInterval = 3,
			projectileSpeed = 15,
			homingTurnRate = 12,
			projectileDamage = 1500,
			targetRange = 40,
			playerImpactCenterRadius = 4,
			projectileRadius = 1.5,
			projectileLifetime = 10,
			playerTargetLockDuration = 5,
			maxActiveProjectiles = 1,
			castFacingDuration = 1.25,
		},
		[20] = {
			attackInterval = 3,
			projectileSpeed = 15,
			homingTurnRate = 12,
			projectileDamage = 1500,
			targetRange = 40,
			playerImpactCenterRadius = 4,
			projectileRadius = 1.5,
			projectileLifetime = 10,
			playerTargetLockDuration = 5,
			maxActiveProjectiles = 1,
			castFacingDuration = 1.25,
		},
		Level50 = {
			attackInterval = 3,
			projectileSpeed = 15,
			homingTurnRate = 12,
			projectileDamage = 1500,
			targetRange = 40,
			playerImpactCenterRadius = 4,
			projectileRadius = 1.5,
			projectileLifetime = 10,
			playerTargetLockDuration = 5,
			maxActiveProjectiles = 1,
			castFacingDuration = 1.25,
		},
	},
	Poison = {
		[1] = { damagePerTick = 250, maxStack = 1, tickInterval = 0.5, maxDamageTicks = 5, duration = 3 },
		[5] = { damagePerTick = 250, maxStack = 1, tickInterval = 0.5, maxDamageTicks = 5, duration = 3 },
		[10] = { damagePerTick = 250, maxStack = 1, tickInterval = 0.5, maxDamageTicks = 5, duration = 3 },
		[15] = { damagePerTick = 250, maxStack = 1, tickInterval = 0.5, maxDamageTicks = 5, duration = 3 },
		[20] = { damagePerTick = 250, maxStack = 1, tickInterval = 0.5, maxDamageTicks = 5, duration = 3 },
		Level50 = { damagePerTick = 250, maxStack = 1, tickInterval = 0.5, maxDamageTicks = 5, duration = 3 },
	},
	LaunchBooster = {
		[1] = { launchSpeedMultiplier = 1.20 }, [5] = { launchSpeedMultiplier = 1.205 },
		[10] = { launchSpeedMultiplier = 1.215 }, [15] = { launchSpeedMultiplier = 1.225 },
		[20] = { launchSpeedMultiplier = 1.24 }, Level50 = { launchSpeedMultiplier = 1.26 },
	},
	QuickReload = {
		[1] = { launchCooldownReduction = 0.5 }, [5] = { launchCooldownReduction = 0.525 },
		[10] = { launchCooldownReduction = 0.55 }, [15] = { launchCooldownReduction = 0.575 },
		[20] = { launchCooldownReduction = 0.6 }, Level50 = { launchCooldownReduction = 0.65 },
	},
	ThornArmor = {
		[1] = { reflectDamageBonus = 0.16 }, [5] = { reflectDamageBonus = 0.164 },
		[10] = { reflectDamageBonus = 0.172 }, [15] = { reflectDamageBonus = 0.18 },
		[20] = { reflectDamageBonus = 0.192 }, Level50 = { reflectDamageBonus = 0.2 },
	},
	IronBody = {
		-- Damage multiplier is the damage that remains after IronBody mitigation.
		-- 0.80 at Level 1 = 20% reduction; 0.55 at Level 50 = 45% reduction.
		[1] = { damageMultiplier = 0.80 }, [5] = { damageMultiplier = 0.75 },
		[10] = { damageMultiplier = 0.70 }, [15] = { damageMultiplier = 0.65 },
		[20] = { damageMultiplier = 0.60 }, Level50 = { damageMultiplier = 0.55 },
	},
}

function PetAbilityProgressionConfig.GetParams(abilityId: string?, level: number): { [string]: any }
	local safeLevel = math.clamp(math.floor(tonumber(level) or 1), 1, PetAbilityProgressionConfig.MaxLevel)
	local ability = abilityId and PetAbilityProgressionConfig.Abilities[abilityId]
	if not ability then return {} end

	local selectedMilestone = 1
	for _, milestone in ipairs(PetAbilityProgressionConfig.Milestones) do
		if safeLevel >= milestone then selectedMilestone = milestone else break end
	end

	local baseMilestone = if selectedMilestone <= 20 then selectedMilestone else 20
	local baseParams = ability[baseMilestone] or ability[1] or {}
	local result = {}
	for key, value in pairs(baseParams) do result[key] = value end

	if selectedMilestone > 20 then
		local alpha = math.clamp((selectedMilestone - 20) / 30, 0, 1)
		local level50Params = ability.Level50 or {}
		for key, level20Value in pairs(baseParams) do
			local targetValue = level50Params[key]
			if type(level20Value) == "number" and type(targetValue) == "number" then
				result[key] = level20Value + ((targetValue - level20Value) * alpha)
			end
		end
	end
	return result
end

return PetAbilityProgressionConfig
