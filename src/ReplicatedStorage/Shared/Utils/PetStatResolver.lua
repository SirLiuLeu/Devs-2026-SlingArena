--!strict

local PetProgression = require(game:GetService("ReplicatedStorage").Shared.Utils.PetProgression)

local PetStatResolver = {}

local STAT_ALIASES = {
	maxHP = "maxHP",
	MaxHP = "maxHP",
	baseDamage = "baseDamage",
	BaseDamage = "baseDamage",
	regen = "regen",
	RegenerationRate = "regen",
	launchSpeed = "launchSpeed",
	LaunchSpeed = "launchSpeed",
	moveSpeed = "moveSpeed",
	MoveSpeed = "moveSpeed",
	damageMultiplier = "damageMultiplier",
	DamageMultiplier = "damageMultiplier",
	reflectDamage = "reflectDamage",
	ReflectDamage = "reflectDamage",
	armor = "armor",
	Armor = "armor",
	expBonus = "expBonus",
	ExpBonus = "expBonus",
	launchCooldown = "launchCooldown",
	LaunchCooldown = "launchCooldown",
}

local function canonical(statName: string): string
	return STAT_ALIASES[statName] or statName
end

local function copyStats(baseStats: { [string]: number }): { [string]: number }
	local result = {}
	for key, value in pairs(baseStats) do
		if type(value) == "number" then
			result[canonical(key)] = value
		end
	end
	return result
end

function PetStatResolver.ApplyLauncherModifiers(baseStats: { [string]: number }, equippedProgressions: { any }?): { [string]: number }
	local result = copyStats(baseStats)
	local launcherMultiplier = 1
	for _, progression in ipairs(equippedProgressions or {}) do
		local definition = progression.definition
		if type(definition) == "table" and definition.abilityId == "LauncherBoost" then
			local params = progression.abilityParams
			-- Duplicate LauncherBoost Pets contribute their full bonus additively.
			launcherMultiplier += math.max(0, (tonumber(params and params.launcherStatMultiplier) or 1) - 1)
		end
	end

	if launcherMultiplier > 1 then
		-- Yeti modifies Launcher-origin stats only. Pet base stats and all Pet
		-- ability contributions are added by Apply() after this stage.
		for _, statName in ipairs({
			"maxHP", "baseDamage", "armor", "regen", "speed", "moveSpeed",
			"launchPower", "launchSpeed", "weight", "reflectDamage",
		}) do
			if type(result[statName]) == "number" then
				result[statName] *= launcherMultiplier
			end
		end
	end
	result.armor = math.clamp(result.armor or 0, 0, 0.8)
	result.reflectDamage = math.clamp(result.reflectDamage or 0, 0, 0.5)
	return result
end

function PetStatResolver.GetEquippedProgressions(ownedPets: { [string]: any }?, equippedPets: { [string]: any }?): { any }
	local progressions = {}
	if type(ownedPets) ~= "table" or type(equippedPets) ~= "table" then
		return progressions
	end
	for _, instanceId in pairs(equippedPets) do
		if type(instanceId) == "string" then
			local ownedInstance = ownedPets[instanceId]
			local progression = type(ownedInstance) == "table" and PetProgression.Resolve(ownedInstance)
			if progression then table.insert(progressions, progression) end
		end
	end
	return progressions
end

function PetStatResolver.Apply(baseStats: { [string]: number }, equippedProgressions: { any }?): { [string]: number }
	local result = copyStats(baseStats)
	local pendingAdd: { [string]: number } = {}
	local pendingMultiply: { [string]: { [string]: number } } = {}
	local totalPetBaseHP = 0
	local totalPetBaseDamage = 0
	local petBaseStatsMultiplier = 1

	for _, progression in ipairs(equippedProgressions or {}) do
		local definition = progression.definition
		local abilityId = if type(definition) == "table" and type(definition.abilityId) == "string" then definition.abilityId else "Legacy"
		local petBaseStats = progression.baseStats
		if type(petBaseStats) == "table" then
			totalPetBaseHP += tonumber(petBaseStats.maxHP) or 0
			totalPetBaseDamage += tonumber(petBaseStats.baseDamage) or 0
		end
		local abilityParams = progression.abilityParams
		-- A second PetBaseBoost adds its full bonus rather than being discarded by max().
		petBaseStatsMultiplier += math.max(0, (tonumber(abilityParams and abilityParams.petBaseStatsMultiplier) or 1) - 1)
		local abilityExpBonus = type(abilityParams) == "table" and tonumber(abilityParams.expBonus) or nil
		local abilityAddOverrides = {}
		local abilityMultiplyOverrides = {}

		if abilityExpBonus then
			result.expBonus = (result.expBonus or 0) + math.max(0, abilityExpBonus)
			abilityAddOverrides.expBonus = true
		end

		if type(abilityParams) == "table" then
			local additiveAbilityParams = {
				maxHPBonus = "maxHP",
				baseDamageBonus = "baseDamage",
				moveSpeedBonus = "moveSpeed",
				reflectDamageBonus = "reflectDamage",
			}
			for paramName, statName in pairs(additiveAbilityParams) do
				local amount = tonumber(abilityParams[paramName])
				if amount ~= nil then
					pendingAdd[statName] = (pendingAdd[statName] or 0) + amount
					abilityAddOverrides[statName] = true
				end
			end

			local cooldownReduction = tonumber(abilityParams.launchCooldownReduction)
			if cooldownReduction ~= nil then
				pendingAdd.launchCooldown = (pendingAdd.launchCooldown or 0) - math.max(0, cooldownReduction)
				abilityAddOverrides.launchCooldown = true
			end

			local launchSpeedMultiplier = tonumber(abilityParams.launchSpeedMultiplier)
			if launchSpeedMultiplier ~= nil then
				pendingMultiply.launchSpeed = pendingMultiply.launchSpeed or {}
				pendingMultiply.launchSpeed[abilityId] = (pendingMultiply.launchSpeed[abilityId] or 0) + (math.max(0, launchSpeedMultiplier) - 1)
				abilityMultiplyOverrides.launchSpeed = true
			end

			local multiplierAbilityParams = {
				maxHPMultiplier = "maxHP",
				baseDamageMultiplier = "baseDamage",
				moveSpeedMultiplier = "moveSpeed",
				healingReceivedMultiplier = "healingReceivedMultiplier",
			}
			for paramName, statName in pairs(multiplierAbilityParams) do
				local multiplier = tonumber(abilityParams[paramName])
				if multiplier ~= nil then
					pendingMultiply[statName] = pendingMultiply[statName] or {}
					pendingMultiply[statName][abilityId] = (pendingMultiply[statName][abilityId] or 0) + (math.max(0, multiplier) - 1)
					abilityMultiplyOverrides[statName] = true
				end
			end
		end

		local statModifiers = type(definition) == "table" and definition.statModifiers
		local additions = type(statModifiers) == "table" and statModifiers.Add
		local multipliers = type(statModifiers) == "table" and statModifiers.Multiply

		if type(additions) == "table" then
			for statName, value in pairs(additions) do
				if type(value) == "number" then
					local resolvedName = canonical(statName)
					-- Level-scaled ability values supersede their legacy static
					-- statModifiers entries so a Pet's bonus is never counted twice.
					if not abilityAddOverrides[resolvedName] then
						pendingAdd[resolvedName] = (pendingAdd[resolvedName] or 0) + value
					end
				end
			end
		end

		if type(multipliers) == "table" then
			for statName, value in pairs(multipliers) do
				if type(value) == "number" then
					local resolvedName = canonical(statName)
					if not abilityMultiplyOverrides[resolvedName] then
						pendingMultiply[resolvedName] = pendingMultiply[resolvedName] or {}
						pendingMultiply[resolvedName][abilityId] = (pendingMultiply[resolvedName][abilityId] or 0) + (value - 1)
					end
				end
			end
		end
	end

	-- PetBaseBoost bonuses stack additively over the 1.0x baseline. All equipped
	-- Pet base stats (including each duplicate instance) contribute before scaling.
	result.maxHP = (result.maxHP or 0) + (totalPetBaseHP * petBaseStatsMultiplier)
	result.baseDamage = (result.baseDamage or 0) + (totalPetBaseDamage * petBaseStatsMultiplier)
	result.healingReceivedMultiplier = result.healingReceivedMultiplier or 1

	-- Add flat contributions. For multipliers, duplicate copies of the same
	-- AbilityID add each copy's full bonus over baseline (two equal copies = 200%
	-- of the single-copy bonus). Active lifecycle abilities are not collapsed here:
	-- PetAbilityService keeps their timers/projectiles/DoT sources per instanceId.
	-- Different AbilityIDs retain the existing multiplicative composition.
	for statName, value in pairs(pendingAdd) do
		result[statName] = (result[statName] or 0) + value
	end
	for statName, abilityBonuses in pairs(pendingMultiply) do
		local combinedMultiplier = 1
		for _, bonusMultiplier in pairs(abilityBonuses) do
			combinedMultiplier *= math.max(0, 1 + bonusMultiplier)
		end
		result[statName] = (result[statName] or 1) * combinedMultiplier
	end

	result.reflectDamage = math.clamp(result.reflectDamage or 0, 0, 0.5)
	return result
end

function PetStatResolver.Resolve(baseStats: { [string]: number }, ownedPets: { [string]: any }?, equippedPets: { [string]: any }?): { [string]: number }
	return PetStatResolver.Apply(baseStats, PetStatResolver.GetEquippedProgressions(ownedPets, equippedPets))
end

return PetStatResolver
