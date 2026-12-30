--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameStates = require(ReplicatedStorage.Shared.Constants.GameStates)

local PetsConfig = require(ReplicatedStorage.Shared.Config.PetsConfig)
local ItemConfig = require(ReplicatedStorage.Shared.Config.ItemConfig)
local BalanceConfig = require(ReplicatedStorage.Shared.Config.BalanceConfig)
local LevelConfig = require(ReplicatedStorage.Shared.Config.LevelConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local LauncherConfig = require(ReplicatedStorage.Shared.Config.LauncherConfig)
local PurchasePetConfig = require(ReplicatedStorage.Shared.Config.PurchasePetConfig)
local PetsUpgradeConfig = require(ReplicatedStorage.Shared.Config.PetsUpgradeConfig)
local PetAbilityProgressionConfig = require(ReplicatedStorage.Shared.Config.PetAbilityProgressionConfig)
local RankConfig = require(ReplicatedStorage.Shared.Config.RankConfig)
local RoundRewardConfig = require(ReplicatedStorage.Shared.Config.RoundRewardConfig)
local NotificationConfigData = require(ReplicatedStorage.Shared.Config.NotificationConfigData)
local RemoteContracts = require(ReplicatedStorage.Shared.RemoteContracts)
local LauncherStatResolver = require(ReplicatedStorage.Shared.Utils.LauncherStatResolver)
local PetStatResolver = require(ReplicatedStorage.Shared.Utils.PetStatResolver)
local PetProgression = require(ReplicatedStorage.Shared.Utils.PetProgression)
local PetDisplayFormatter = require(ReplicatedStorage.Shared.Utils.PetDisplayFormatter)
local PetAbilityDisplayConfig = require(ReplicatedStorage.Shared.Config.PetAbilityDisplayConfig)
local DamagePipelineService = require(script.Parent.Parent.Services.DamagePipelineService)
local PhysicsConfig = require(ReplicatedStorage.Shared.Config.PhysicsConfig)
local VelocityDecay = require(ReplicatedStorage.Shared.Utils.VelocityDecay)
local CombatCollision = require(ReplicatedStorage.Shared.Utils.CombatCollision)
local PlayerStateService = require(script.Parent.Parent.Services.PlayerStateService)
local TitanAbility = require(script.Parent.Parent.Services.PetAbilityService.PetAbilities.Titan)
local PetEffectUtil = require(script.Parent.Parent.Services.PetAbilityService.PetAbilities.EffectUtil)
local PlasmaBallAbility = require(script.Parent.Parent.Services.PetAbilityService.PetAbilities.PlasmaBall)
local RegenerationAbility = require(script.Parent.Parent.Services.PetAbilityService.PetAbilities.Regeneration)
local PetAnimationConfig = require(ReplicatedStorage.Shared.Config.PetAnimationConfig)
local PetRenderConfig = require(ReplicatedStorage.Shared.Config.PetRenderConfig)
local PetVisualSignal = require(ReplicatedStorage.Shared.Utils.PetVisualSignal)
local PetFollowLayout = require(ReplicatedStorage.Shared.Utils.PetFollowLayout)
local ProjectileGeometry = require(ReplicatedStorage.Shared.Utils.ProjectileGeometry)
local FoodConfig = require(script.Parent.Parent.Config.FoodConfig)
local TrapConfig = require(ReplicatedStorage.Shared.Config.TrapConfig)
local QuestConfig = require(ReplicatedStorage.Shared.Config.QuestConfig)
local PlayerDataService = require(script.Parent.Parent.Services.PlayerDataService)
local PetService = require(script.Parent.Parent.Services.PetService.PetService)
local FoodService = require(script.Parent.Parent.Services.FoodService)
local MockProvider = require(script.Parent.Parent.Services.DataProviders.MockProvider)

local function assertEqual(actual: any, expected: any, message: string)
	if actual ~= expected then
		error(string.format("%s | expected=%s actual=%s", message, tostring(expected), tostring(actual)))
	end
end

local function assertNear(actual: number, expected: number, message: string)
	if math.abs(actual - expected) > 0.0001 then
		error(string.format("%s | expected=%.4f actual=%.4f", message, expected, actual))
	end
end

local function runTest(name: string, testFn: () -> ())
	local ok, err = pcall(testFn)
	if ok then
		print(string.format("[ProgressionEconomyTests] PASS %s", name))
	else
		warn(string.format("[ProgressionEconomyTests] FAIL %s :: %s", name, tostring(err)))
		error(err)
	end
end

runTest("Player_Location_And_Round_Participation_Are_Independent", function()
	assertEqual(GameStates.SessionState.Lobby, "Lobby", "Lobby is a location")
	assertEqual(GameStates.SessionState.Arena, "Arena", "Arena is the canonical location")
	assertEqual(GameStates.SessionState.InGame, GameStates.SessionState.Arena, "Legacy InGame location aliases Arena")
	assertEqual(GameStates.RoundParticipationState.None, "None", "A Lobby player has no round participation")
	assertEqual(GameStates.RoundParticipationState.Awaiting, "Awaiting", "An Arena participant can be waiting")
	assertEqual(GameStates.RoundParticipationState.Playing, "Playing", "An Arena participant can be playing")
	assertEqual(GameStates.RoundParticipationState.Results, "Results", "An Arena participant can be in results")
end)

runTest("Round_Level_Progression_Reaches_Level_80_And_Caps_At_100", function()
	assertEqual(LevelConfig.MaxLevel, 100, "Round Player Level cap")
	local totalTo80 = 0
	for level = 1, 79 do
		totalTo80 += LevelConfig.RequiredExp(level)
	end
	assertNear(totalTo80, 8374, "Total EXP required to reach Player Level 80 with the flat requirement bonus")
	local totalTo100 = totalTo80
	for level = 80, 99 do
		totalTo100 += LevelConfig.RequiredExp(level)
	end
	assertNear(totalTo100, 11286, "Total EXP required to reach Player Level 100 with the flat requirement bonus")
	assertNear(BalanceConfig.LevelRequiredExpFlatBonus, 50, "Flat EXP requirement bonus")
	assertNear(LevelConfig.RequiredExp(1), 74.8, "Level 1 required EXP")
	assertNear(LevelConfig.RequiredExp(100), 154, "Level 100 required EXP")
end)

runTest("Lucky_Clover_Guarantees_HP_Food_Diamonds_And_Stacks_Duration", function()
	local clover = ItemConfig.GetById("luck_buff_clover")
	if not clover then error("3-Leaf Clover item config is missing") end
	assertEqual(clover.effect.flagName, "LuckBoosted", "Clover applies the LuckBoosted flag")
	assertEqual(clover.effect.flagParams.Duration, 180, "Each Clover use adds three minutes")
	assertEqual(clover.effect.flagParams.DiamondDropChanceBonusPercent, 100, "Clover bonus is +100%")
	assertEqual(clover.effect.flagParams.StackDuration, true, "Clover item explicitly stacks duration")
	assertEqual(GameConfig.FlagConfig.LuckBoosted.Duration, 180, "LuckBoosted default duration")
	assertEqual(GameConfig.FlagConfig.LuckBoosted.DiamondDropChanceBonusPercent, 100, "LuckBoosted default Diamond chance bonus")
	assertEqual(GameConfig.FlagConfig.LuckBoosted.Stackable, false, "Clover chance does not stack")
	assertEqual(GameConfig.FlagConfig.LuckBoosted.MaxStack, 1, "Clover has one effective chance tier")
	assertEqual(GameConfig.FlagConfig.LuckBoosted.StackDuration, true, "Clover duration stacks on reuse")
	assertEqual(GameConfig.FlagConfig.LuckBoosted.PreserveOnReset, true, "Clover survives round and respawn flag resets")
	for foodName, food in pairs(FoodConfig.Foods) do
		assertNear(FoodService.ResolveDiamondDropRate(food.DiamondRate, 100, 1), 1, foodName .. " HP Food Diamond chance is guaranteed with Clover")
	end
	assertNear(FoodService.ResolveDiamondDropRate(0.2, 30, 2), 0.32, "Non-guaranteed generic luck still scales by stacks")
	assertNear(FoodService.ResolveDiamondDropRate(0.2, 100, 1), 1, "Clover raises the chance to exactly 100%")
	assertEqual(clover.effect.flagParams.Duration * 3, 540, "Three consecutive uses extend Clover by nine minutes")
end)

runTest("Timed_Combat_And_EXP_Buffs_Survive_Resets", function()
	assertEqual(GameConfig.FlagConfig.EXPBoosted.PreserveOnReset, true, "EXP buff survives round and respawn resets")
	assertEqual(GameConfig.FlagConfig.DamageBoosted.PreserveOnReset, true, "Damage buff survives round-start and respawn resets")
	assertEqual(GameConfig.FlagConfig.HPBoosted.PreserveOnReset, true, "HP buff survives round-start and respawn resets")
	assertEqual(ItemConfig.GetById("hp_buff_30").effect.flagName, "HPBoosted", "HP buff remains a timed flag")
	assertEqual(ItemConfig.GetById("exp_buff_30").effect.flagName, "EXPBoosted", "EXP buff remains a timed flag")
	assertEqual(ItemConfig.GetById("damage_buff_20").effect.flagName, "DamageBoosted", "Damage buff remains a timed flag")
end)

runTest("Human_HP_Buff_Applies_And_Preserves_Current_HP_Ratio", function()
	local fakePlayer = { UserId = 999001, Name = "HumanHPBuffRatioTest" }
	local state = {
		Level = 1,
		ScaleMultiplier = 1,
		MaxHP = 5000,
		CurrentHP = 2500,
		OwnedLaunchers = {
			default = { definitionId = "Normalduck", star = 1, level = 1, rarity = "Common" },
		},
		EquippedLauncherInstanceId = "default",
		LaunchershotType = "Normalduck",
	}
	local buffActive = true
	local service = setmetatable({
		_context = { ServiceRegistry = { GetOptional = function() return nil end } },
		_states = { [fakePlayer] = state },
	}, PlayerStateService)
	function service:_ensureDefaultLauncher(_player) end
	function service:IsHuman(_player) return true end
	function service:GetFlag(_player, flagName)
		if flagName == "HPBoosted" and buffActive then
			return { Data = { MaxHPBonusPercent = 30 } }
		end
		return nil
	end
	function service:_syncHumanCharacterHealth(_player, _state) end
	function service:PublishState(_player) end

	service:RecalculateDerivedStats(fakePlayer, false, true)
	assertNear(state.MaxHP, 6500, "Human HP buff adds 30% to the 5,000 baseline")
	assertNear(state.CurrentHP, 3250, "Applying HP buff preserves 50% current HP")

	buffActive = false
	service:RecalculateDerivedStats(fakePlayer, false, true)
	assertNear(state.MaxHP, 5000, "Removing Human HP buff restores the baseline")
	assertNear(state.CurrentHP, 2500, "Removing HP buff preserves the 50% current HP ratio")
end)

runTest("Human_Health_And_SafeZone_Damage_Tuning", function()
	assertEqual(BalanceConfig.HumanMaxHP, 5000, "Human Character max HP")
	assertNear(BalanceConfig.HumanSafeZoneDamageMultiplier, 0.1, "Human takes only 10% SafeZone ring damage")
end)

runTest("Pet_Effects_Can_Target_Human_But_Human_Cannot_Attack", function()
	local launcherAttacker = {}
	local humanPlayer = {}
	local context = {
		definition = { abilityId = "Test" },
		PlayerStateService = {
			IsHuman = function(_self, player) return player == humanPlayer end,
			HasFlag = function() return false end,
		},
		TeamService = {
			IsFriendly = function() return false end,
		},
	}
	assertEqual(PetEffectUtil.CanAffectPlayers(context, launcherAttacker, humanPlayer), true, "Launcher Pet effects can target a Human victim")
	assertEqual(PetEffectUtil.CanAffectPlayers(context, humanPlayer, launcherAttacker), false, "Human cannot be the Pet combat attacker")
end)

runTest("Pet_Follow_Comfort_Zone_And_Recovery_Tuning", function()
	assertNear(PetRenderConfig.FollowSpeed, 20, "Pet follow movement speed")
	assertNear(PetRenderConfig.FollowPositionStartDistance, 6, "Pet position deviation threshold")
	assertNear(PetRenderConfig.FollowPositionSettleDistance, 0.75, "Pet position settle threshold")
	assertNear(PetRenderConfig.FollowRotationStartDegrees, 120, "Pet rotation deviation threshold")
	assertNear(PetRenderConfig.FollowRotationSettleDegrees, 15, "Pet rotation settle threshold")
	assertNear(PetRenderConfig.FollowRecoveryTeleportDistance, 50, "Pet side-recovery teleport threshold")
	assertNear(PetRenderConfig.FollowHardTeleportDistance, 100, "Pet direct-slot teleport threshold")
end)

runTest("Launcher_Regeneration_Uses_Stationary_Percent_MaxHP_Ticks", function()
	assertNear(BalanceConfig.LauncherRegenIdleDelaySeconds, 3, "Launcher Regen stationary delay")
	assertNear(BalanceConfig.LauncherRegenIntervalSeconds, 5, "Launcher Regen tick interval")
	assertNear(BalanceConfig.LauncherRegenSpeedThreshold, 1, "Launcher Regen movement threshold")
	assertEqual(PetService:_normalizeSlot(3), nil, "PetService rejects explicit third equipped slot")
	assertEqual(PetService:_normalizeSlot("Charm"), nil, "Retired Charm slot alias is rejected")
	assertEqual(PetService:_findFirstOpenSlot({ [1] = "petA", [2] = "petB" }), nil, "No third slot is created when both Pet slots are occupied")
	local normal = LauncherStatResolver.Resolve("Normalduck", 1, 1, "Common", 1)
	assertNear(normal.regen, 1, "Normal Duck regenerates 1% MaxHP per tick")
	local king = LauncherStatResolver.Resolve("Kingduck", 1, 1, "Common", 1)
	assertNear(king.regen, 1.4, "King Duck regenerates 1.4% MaxHP per tick")
end)

runTest("Hp_Potion_Uses_1000_HP_Per_Tick", function()
	assertEqual(GameConfig.FlagConfig.HPRecovering.HealPerTick, 1000, "HPRecovering flag heal amount")
	assertEqual(BalanceConfig.HpPotionHealAmount, 1000, "BalanceConfig fallback potion heal amount")
	assertEqual(BalanceConfig.HpPotionCooldown, 3, "BalanceConfig fallback potion cooldown")
	local potion = nil
	for _, item in ipairs(ItemConfig.Items) do
		if item.id == "hp_potion" then potion = item break end
	end
	if not potion then error("HP Potion config is missing") end
	assertEqual(potion.effect.flagParams.HealPerTick, 1000, "HP Potion effect heal amount")
	assertEqual(potion.effect.flagParams.TickInterval, 0.5, "HP Potion tick interval retained")
	assertEqual(potion.effect.flagParams.Duration, 3, "HP Potion duration retained")
end)

runTest("Daily_Quest_Uses_Ten_Steps_And_Multi_Quest_Progression", function()
	local daily = QuestConfig.DailyQuestChain
	assertEqual(daily.MaxDailySteps, 10, "Daily Quest step count")
	assertEqual(#daily.Steps, daily.MaxDailySteps, "Every configured Daily Quest Step has a Step config")
	assertEqual(daily.FoodSelectionPercent, 80, "Daily Quest keeps the 80/20 Food/gameplay selection split")

	local expectedCounts = { 2, 2, 2, 2, 2, 2, 3, 3, 3, 3 }
	local expectedRewards = { 50, 80, 120, 180, 250, 250, 250, 250, 250, 250 }
	local totalQuestCount = 0
	local totalDiamondReward = 0
	local seenIds = {}
	local foundDamageQuest = false
	for stepIndex, stepConfig in ipairs(daily.Steps) do
		assertEqual(stepConfig.QuestsPerStep, expectedCounts[stepIndex], string.format("Step %d quest count", stepIndex))
		assertEqual(stepConfig.Reward.Diamonds, expectedRewards[stepIndex], string.format("Step %d per-quest Diamonds", stepIndex))
		assertEqual(#stepConfig.QuestPool >= stepConfig.QuestsPerStep, true, string.format("Step %d has enough unique task options", stepIndex))
		totalQuestCount += stepConfig.QuestsPerStep
		totalDiamondReward += stepConfig.QuestsPerStep * stepConfig.Reward.Diamonds
		for _, quest in ipairs(stepConfig.QuestPool) do
			assertEqual(seenIds[quest.Id], nil, "Quest IDs are unique across all steps: " .. tostring(quest.Id))
			seenIds[quest.Id] = true
			assertEqual(quest.Type == "UseHpPotion" or quest.Type == "BombPlayersDamaged", false, "Retired Daily Quest type is absent")
			if quest.Type == "CollectFoodRarity" then
				local validRarity = quest.Rarity == "Common" or quest.Rarity == "Uncommon"
					or quest.Rarity == "Rare" or quest.Rarity == "Epic" or quest.Rarity == "Legendary"
					assertEqual(validRarity, true, "Food rarity quest keeps its existing rarity classification")
			end
			if quest.Type == "DealPlayerDamage" then
				foundDamageQuest = true
				assertEqual(quest.MetricKey, "PlayerDamageDealt", "Damage task uses actual Player HP damage metric")
				assertEqual(type(quest.Target) == "number" and quest.Target > 0, true, "Damage task target is positive")
			end
		end
	end
	assertEqual(totalQuestCount, 24, "Daily Quest offers 24 individually claimable tasks")
	assertEqual(totalDiamondReward, 4860, "Completing all 24 tasks pays the configured per-task Step rewards")
	assertEqual(foundDamageQuest, true, "Daily Quest includes a player damage task")
end)

runTest("Daily_Quest_Schema_Migrates_To_Multi_Quest_State", function()
	local legacyData = {
		ProgressPoints = { WeeklyPoints = 1234 },
		QuestState = {
			DailySchemaVersion = 1,
			DailyResetKey = 20261205,
			Metrics = { Food_Common = 12, BombPlayersDamaged = 1 },
			DailyChain = {
				Step = 3,
				CompletedSteps = 2,
				ActiveQuest = { AssignmentId = "legacy-assignment" },
				NextQuestAt = 0,
				CompletedForDay = false,
				AssignedQuestIds = {},
			},
		},
	}
	PlayerDataService._ensureQuestData(PlayerDataService, legacyData, 20261205)
	assertEqual(legacyData.QuestState.DailySchemaVersion, 2, "Daily Quest schema version advances")
	assertEqual(legacyData.QuestState.Metrics.Food_Common, nil, "Legacy daily metrics are cleared for the new task system")
	assertEqual(legacyData.QuestState.DailyChain.Step, 1, "New daily chain starts at Step 1")
	assertEqual(legacyData.QuestState.DailyChain.CompletedSteps, 0, "New daily chain has no completed steps")
	assertEqual(legacyData.QuestState.DailyChain.CompletedQuests, 0, "New daily chain has no completed tasks")
	assertEqual(legacyData.QuestState.DailyChain.CompletedQuestsInStep, 0, "New daily chain resets subtask progress")
	assertEqual(legacyData.QuestState.DailyChain.ActiveQuest, nil, "Old single-step assignment is retired")
	assertEqual(legacyData.ProgressPoints.WeeklyPoints, 1234, "Weekly ProgressPoints survive the Daily Quest schema migration")
end)

runTest("Pet_Level_Cap_And_Linear_Stats", function()
	assertEqual(PetsConfig.MaxLevel, 50, "Pet catalog max level")
	assertEqual(PetsUpgradeConfig.NormalizeLevel(99), 50, "Pet level normalization")
	assertNear(PetsUpgradeConfig.GetStatAtLevel(100, 1), 100, "Level 1 baseline")
	assertNear(PetsUpgradeConfig.GetStatAtLevel(100, 20), 195, "Level 20 +5% growth")
	assertNear(PetsUpgradeConfig.GetStatAtLevel(100, 21), 200, "Level 21 remains +5% growth")
	assertNear(PetsUpgradeConfig.GetStatAtLevel(100, 50), 345, "Level 50 reaches 3.45x")
end)

runTest("Snake_Poison_Uses_Five_Sequential_250_Damage_Ticks", function()
	local poison = PetAbilityProgressionConfig.GetParams("Poison", 1)
	assertEqual(poison.maxStack, 1, "Each Poison Pet sequence does not stack on itself")
	assertEqual(poison.damagePerTick, 250, "Snake Poison damage per tick")
	assertEqual(poison.tickInterval, 0.5, "Snake Poison ticks every half second")
	assertEqual(poison.maxDamageTicks, 5, "Snake Poison is capped at exactly five damage ticks")
	assertEqual(poison.duration, 3, "Three-second duration allows five half-second ticks")
	assertEqual(GameConfig.FlagConfig.Poison.Stackable, false, "Generic Poison flags retain non-stacking behavior")
	assertEqual(GameConfig.FlagConfig.Poison.MaxStack, 1, "Generic Poison max stack remains unchanged")
	assertEqual(GameConfig.FlagConfig.Poison.DamagePerTick, 150, "Generic Poison damage remains unchanged")
	assertEqual(GameConfig.FlagConfig.Poison.TickInterval, 1, "Generic Poison tick interval remains unchanged")
end)

runTest("Pet_Equip_Slots_Are_Limited_To_Two_Without_Losing_Ownership", function()
	assertEqual(PetsConfig.EquippedSlotCount, 2, "Runtime Pet equip slot count")
	assertEqual(PetsConfig.IsValidEquippedSlot(1), true, "Slot 1 remains valid")
	assertEqual(PetsConfig.IsValidEquippedSlot(2), true, "Slot 2 remains valid")
	assertEqual(PetsConfig.IsValidEquippedSlot(3), false, "Slot 3 is no longer equipable")

	local data = {
		Diamonds = 0,
		OwnedItems = {},
		PetIdentityMigrationVersion = 3,
		OwnedPets = {
			slotOne = { abilityId = "Titan", level = 1 },
			slotTwo = { abilityId = "Poison", level = 1 },
			slotThree = { abilityId = "Lifesteal", level = 1 },
		},
		EquippedPets = { [1] = "slotOne", [2] = "slotTwo", [3] = "slotThree" },
	}
	PlayerDataService._ensurePetData(PlayerDataService, data)
	assertEqual(data.EquippedPets[1], "slotOne", "Slot 1 remains equipped")
	assertEqual(data.EquippedPets[2], "slotTwo", "Slot 2 remains equipped")
	assertEqual(data.EquippedPets[3], nil, "Former Slot 3 is unequipped during migration")
	assertEqual(data.OwnedPets.slotThree ~= nil, true, "Pet formerly in Slot 3 remains owned")

	local legacyNamedSlots = {
		Diamonds = 0,
		OwnedItems = {},
		PetIdentityMigrationVersion = 3,
		OwnedPets = {
			corePet = { abilityId = "Titan", level = 1 },
			modulePet = { abilityId = "Poison", level = 1 },
			charmPet = { abilityId = "Lifesteal", level = 1 },
		},
		EquippedPets = { Core = "corePet", Module = "modulePet", Charm = "charmPet" },
	}
	PlayerDataService._ensurePetData(PlayerDataService, legacyNamedSlots)
	assertEqual(legacyNamedSlots.EquippedPets[1], "corePet", "Legacy Core slot maps to Slot 1")
	assertEqual(legacyNamedSlots.EquippedPets[2], "modulePet", "Legacy Module slot maps to Slot 2")
	assertEqual(legacyNamedSlots.EquippedPets[3], nil, "Legacy Charm slot is unequipped")
	assertEqual(legacyNamedSlots.OwnedPets.charmPet ~= nil, true, "Legacy Charm Pet remains owned")
end)

runTest("Pet_Definitions_Use_AbilityID_As_Sole_Identity", function()
	local titan = PetsConfig.GetByAbilityId("Titan")
	if not titan then error("Titan AbilityID definition is missing") end
	assertEqual(titan.abilityId, "Titan", "AbilityID is the sole canonical Pet identity")
	assertEqual(titan.modelName, "Octopus", "Titan resolves the Octopus model")
	assertEqual(titan.type, nil, "Duplicate Pet type field is removed")
	assertEqual(titan.PetId, nil, "Legacy PetId field is removed")
	assertEqual(titan.effectId, nil, "Duplicate effectId field is removed")
	assertEqual(titan.activeAbilityId, nil, "No separate active ability identifier is retained")
	assertEqual(PetsConfig.GetByAbilityId("PlasmaCannon"), nil, "Retired Pet ID is not a catalog key")
	assertEqual(PetsConfig.GetByAbilityId("Burn"), nil, "Phoenix no longer uses Burn as a Pet AbilityID")
	assertEqual(PetsConfig.GetByAbilityId("PlasmaBall").modelName, "Phoenix", "PlasmaBall resolves the Phoenix model")
	assertEqual(PetsConfig.LegacyPetDefinitionIdAliases.GhostFlame, "PlasmaBall", "Legacy GhostFlame resolves to Phoenix PlasmaBall")
	assertEqual(PetsConfig.LegacyPetDefinitionIdAliases.Fire, "PlasmaBall", "Legacy Fire resolves to Phoenix PlasmaBall")
	assertEqual(PetsConfig.LegacyPetDefinitionIdAliases.Burn, "PlasmaBall", "Legacy Burn resolves to Phoenix PlasmaBall")
	assertEqual(PetsConfig.LegacyPetDefinitionIdAliases.PlasmaCannon, "Titan", "Old Pet ID migrates to Titan AbilityID")
	assertEqual(PetsConfig.GetByAbilityId("HealthCore"), nil, "Retired HealthCore ID is not a catalog key")
	assertEqual(PetsConfig.LegacyPetDefinitionIdAliases.HealthCore, "MaxHPBoost", "HealthCore migrates to its AbilityID")
	assertEqual(PetsConfig.GetByAbilityId("IronBody").modelName, "Elephant", "Elephant maps to IronBody")
	assertEqual(PetsConfig.GetByAbilityId("AbsorbShield").modelName, "Unicorn", "Unicorn maps to AbsorbShield")
	assertEqual(PetsConfig.GetByAbilityId("QuickReload").modelName, "Cat", "QuickReload resolves to the renamed Cat model")
	assertEqual(PetsConfig.LegacyPetDefinitionIdAliases.Shield, "IronBody", "Legacy Shield Pet identity migrates to Elephant IronBody")
	assertEqual(PetsConfig.LegacyPetDefinitionIdAliases.ShadowCloak, "AbsorbShield", "Legacy Unicorn Pet identity migrates to AbsorbShield")
	assertEqual(PetsConfig.GetByAbilityId("IdleStealth"), nil, "Retired IdleStealth is not in the Pet catalog")
	assertEqual(PetAbilityProgressionConfig.Abilities.IdleStealth, nil, "Retired IdleStealth has no progression row")
	assertEqual(PurchasePetConfig.Prices.IdleStealth, nil, "Retired IdleStealth has no Shop price")
	assertEqual(PurchasePetConfig.GetPrice("AbsorbShield"), 1600, "Unicorn AbsorbShield uses Legendary Shop pricing")
	assertEqual(PurchasePetConfig.GetPrice("IronBody"), 650, "Elephant IronBody uses Rare Shop pricing")
	assertEqual(PetsConfig.GetByAbilityId("Poison").modelName, "Snake", "Poison remains the Snake AbilityID")
	assertEqual(PetsConfig.GetByAbilityId("Petrify"), nil, "Retired Petrify ability is not a catalog key")
	assertEqual(PetsConfig.GetByAbilityId("Stun"), nil, "Retired Stun ability is not a catalog key")
	assertEqual(PetsConfig.GetByAbilityId("Shield"), nil, "Retired Shield identifier is not a catalog key")
	assertEqual(PetsConfig.LegacyPetDefinitionIdAliases.Poison, "Lifesteal", "Old Poison Pet ID migrates to Lifesteal")
	assertEqual(titan.modelName, "Octopus", "Model name remains a visual asset reference")
	assertEqual(titan.statModifiers, nil, "Empty stat modifier tables are omitted")
end)

runTest("Pet_AbilityID_Migration_Is_One_Time_And_Preserves_Ownership", function()
	local legacyV0 = {
		Diamonds = 0,
		OwnedItems = {},
		PetIdentityMigrationVersion = 0,
		OwnedPets = {
			oldHydra = { definitionId = "Hydra", level = 4 },
			oldDragon = { definitionId = "Dragon", level = 5 },
			oldUnicorn = { definitionId = "ShadowCloak", level = 6 },
			oldElephant = { definitionId = "Shield", level = 8 },
			abilityOnlyHydra = { abilityId = "Hydra", level = 2 },
			abilityOnlyDragon = { abilityId = "Dragon", level = 3 },
		},
		EquippedPets = { [1] = "oldHydra", [2] = "oldDragon", [3] = "oldUnicorn" },
	}
	PlayerDataService._ensurePetData(PlayerDataService, legacyV0)
	assertEqual(legacyV0.OwnedPets.oldHydra.abilityId, "FullForce", "Pre-v1 Hydra receives the historical model swap before AbilityID migration")
	assertEqual(legacyV0.OwnedPets.oldDragon.abilityId, "LastStand", "Pre-v1 Dragon receives the historical model swap before AbilityID migration")
	assertEqual(legacyV0.OwnedPets.oldUnicorn.abilityId, "AbsorbShield", "Legacy ShadowCloak/Unicorn migrates to AbsorbShield")
	assertEqual(legacyV0.OwnedPets.oldElephant.abilityId, "IronBody", "Legacy Shield/Elephant migrates to IronBody")
	assertEqual(legacyV0.OwnedPets.abilityOnlyHydra.abilityId, "FullForce", "Ability-only legacy Hydra applies the historical model swap")
	assertEqual(legacyV0.OwnedPets.abilityOnlyDragon.abilityId, "LastStand", "Ability-only legacy Dragon applies the historical model swap")
	assertEqual(legacyV0.OwnedPets.oldHydra.definitionId, nil, "Legacy definitionId is cleared")
	assertEqual(legacyV0.OwnedPets.oldDragon.definitionId, nil, "Legacy definitionId is cleared")
	assertEqual(legacyV0.EquippedPets[1], "oldHydra", "First equipped instance ID is preserved")
	assertEqual(legacyV0.EquippedPets[2], "oldDragon", "Second equipped instance ID is preserved")
	assertEqual(legacyV0.EquippedPets[3], nil, "Former third-slot Unicorn is unequipped by the two-slot migration")
	assertEqual(legacyV0.OwnedPets.oldUnicorn ~= nil, true, "Former third-slot Unicorn remains owned")
	assertEqual(legacyV0.OwnedPets.oldHydra.level, 4, "Old Hydra level is preserved")
	assertEqual(legacyV0.OwnedPets.oldDragon.level, 5, "Old Dragon level is preserved")
	assertEqual(legacyV0.OwnedPets.oldElephant.level, 8, "Old Elephant level is preserved")
	assertEqual(legacyV0.PetIdentityMigrationVersion, 4, "Profile advances to Phoenix PlasmaBall migration version 4")

	local legacyV1 = {
		Diamonds = 0,
		OwnedItems = {},
		PetIdentityMigrationVersion = 1,
		OwnedPets = {
			oldPoisonPet = { definitionId = "Poison", abilityId = "Petrify", effectId = "Petrify", level = 7 },
			oldSnakePet = { definitionId = "Medusa", abilityId = "Petrify", effectId = "Petrify", level = 3 },
		},
		EquippedPets = { [1] = "oldPoisonPet", [2] = "oldSnakePet" },
	}
	PlayerDataService._ensurePetData(PlayerDataService, legacyV1)
	assertEqual(legacyV1.OwnedPets.oldPoisonPet.abilityId, "Lifesteal", "Retired Poison Pet ID migrates to Lifesteal, not the Snake Poison ability")
	assertEqual(legacyV1.OwnedPets.oldSnakePet.abilityId, "Poison", "Medusa Pet ID migrates to the Snake Poison ability")
	assertEqual(legacyV1.OwnedPets.oldPoisonPet.definitionId, nil, "Legacy Poison definitionId is cleared")
	assertEqual(legacyV1.OwnedPets.oldPoisonPet.effectId, nil, "Legacy effectId is cleared")
	assertEqual(legacyV1.EquippedPets[1], "oldPoisonPet", "Old Poison instance remains equipped in slot 1")
	assertEqual(legacyV1.EquippedPets[2], "oldSnakePet", "Old Snake instance remains equipped in slot 2")

	local legacyV1AbilityOnly = {
		Diamonds = 0,
		OwnedItems = {},
		PetIdentityMigrationVersion = 1,
		OwnedPets = {
			snake = { abilityId = "Poison", level = 2 },
			caterpillar = { abilityId = "Lifesteal", level = 3 },
			phoenix = { abilityId = "Fire", level = 4 },
			oldOctopus = { abilityId = "PlasmaCannon", level = 6 },
			oldElephant = { abilityId = "AbsorbShield", level = 7 },
		},
		EquippedPets = { [1] = "snake", [2] = "caterpillar", [3] = "phoenix" },
	}
	PlayerDataService._ensurePetData(PlayerDataService, legacyV1AbilityOnly)
	assertEqual(legacyV1AbilityOnly.OwnedPets.snake.abilityId, "Poison", "Ability-only Snake record is not passed through Pet-ID aliases")
	assertEqual(legacyV1AbilityOnly.OwnedPets.caterpillar.abilityId, "Lifesteal", "Ability-only Lifesteal record remains canonical")
	assertEqual(legacyV1AbilityOnly.OwnedPets.phoenix.abilityId, "PlasmaBall", "Legacy Fire Phoenix record migrates to PlasmaBall")
	assertEqual(legacyV1AbilityOnly.OwnedPets.oldOctopus.abilityId, "Titan", "Ability-only retired PlasmaCannon Pet ID migrates to Titan")
	assertEqual(legacyV1AbilityOnly.OwnedPets.oldElephant.abilityId, "IronBody", "Ability-only v2 AbsorbShield Pet ID migrates to Elephant IronBody")
	assertEqual(legacyV1AbilityOnly.EquippedPets[1], "snake", "Ability-only Snake keeps its equipped slot")
	assertEqual(legacyV1AbilityOnly.EquippedPets[2], "caterpillar", "Ability-only Lifesteal keeps its equipped slot")

	local currentV2 = {
		Diamonds = 0,
		OwnedItems = {},
		PetIdentityMigrationVersion = 2,
		OwnedPets = {
			snake = { abilityId = "Poison", definitionId = "Medusa", effectId = "Petrify", level = 2 },
			caterpillar = { abilityId = "Lifesteal", definitionId = "Poison", effectId = "Lifesteal", level = 3 },
			unicorn = { abilityId = "IdleStealth", level = 4 },
			elephant = { abilityId = "AbsorbShield", level = 5 },
		},
		EquippedPets = { [1] = "snake", [2] = "caterpillar", [3] = "unicorn" },
	}
	PlayerDataService._ensurePetData(PlayerDataService, currentV2)
	PlayerDataService._ensurePetData(PlayerDataService, currentV2)
	assertEqual(currentV2.OwnedPets.snake.abilityId, "Poison", "Current version-2 Snake Poison AbilityID is not aliased")
	assertEqual(currentV2.OwnedPets.caterpillar.abilityId, "Lifesteal", "Current version-2 Lifesteal AbilityID is not aliased")
	assertEqual(currentV2.OwnedPets.unicorn.abilityId, "AbsorbShield", "Version-2 IdleStealth ownership migrates to Unicorn AbsorbShield")
	assertEqual(currentV2.OwnedPets.elephant.level, 5, "Migrated Elephant keeps its Pet level")
	assertEqual(currentV2.OwnedPets.elephant.abilityId, "IronBody", "Version-2 Elephant AbsorbShield identity migrates to IronBody")
	assertEqual(currentV2.OwnedPets.snake.definitionId, nil, "V2 stale Pet definitionId is removed")
	assertEqual(currentV2.OwnedPets.snake.effectId, nil, "V2 stale effectId is removed")
	assertEqual(currentV2.OwnedPets.caterpillar.definitionId, nil, "V2 stale Caterpillar definitionId is removed")
	assertEqual(currentV2.OwnedPets.caterpillar.effectId, nil, "V2 stale Caterpillar effectId is removed")
	assertEqual(currentV2.EquippedPets[1], "snake", "Version-2 Snake instance remains equipped")
	assertEqual(currentV2.EquippedPets[2], "caterpillar", "Version-2 Caterpillar instance remains equipped")
	assertEqual(currentV2.EquippedPets[3], nil, "Migrated Unicorn in the former third slot is unequipped")
	assertEqual(currentV2.OwnedPets.unicorn ~= nil, true, "Migrated Unicorn remains owned after its slot is cleared")
	assertEqual(currentV2.PetIdentityMigrationVersion, 4, "Repeated normalization remains at version 4")
end)

runTest("Mock_Pet_Profiles_Use_Current_Identity_Migration_Version", function()
	local provider = MockProvider.new()
	local mockPlayer: any = {
		UserId = -800001,
		Name = "MockPlayerAlpha",
		DisplayName = "Mock Player Alpha",
	}
	local mockProfile = provider:LoadPlayerData(mockPlayer, {})
	PlayerDataService._ensurePetData(PlayerDataService, mockProfile)

	assertEqual(mockProfile.PetIdentityMigrationVersion, 4, "Mock profiles declare the current Pet identity schema")
	assertEqual(mockProfile.OwnedPets.eq_alpha_PlasmaBall.abilityId, "PlasmaBall", "Mock Phoenix uses the canonical projectile identity")
	assertEqual(mockProfile.OwnedPets.eq_alpha_AbsorbShield.abilityId, "AbsorbShield", "Mock Unicorn identity is not re-migrated to IronBody")
	assertEqual(PetsConfig.GetByAbilityId(mockProfile.OwnedPets.eq_alpha_AbsorbShield.abilityId).modelName, "Unicorn", "Mock AbsorbShield resolves to Unicorn")
	assertEqual(mockProfile.OwnedPets.eq_alpha_IronBody.abilityId, "IronBody", "Mock Elephant identity remains IronBody")
	assertEqual(PetsConfig.GetByAbilityId(mockProfile.OwnedPets.eq_alpha_IronBody.abilityId).modelName, "Elephant", "Mock IronBody resolves to Elephant")
end)

runTest("Phoenix_Burn_Profiles_Migrate_To_PlasmaBall_Without_Losing_Equipped_Slots", function()
	local legacyV3 = {
		Diamonds = 0,
		OwnedItems = {},
		PetIdentityMigrationVersion = 3,
		OwnedPets = {
			phoenixBurn = { abilityId = "Burn", level = 17, rarity = "Rare", acquiredAt = 1111 },
			phoenixFire = { abilityId = "Fire", level = 22, rarity = "Rare", acquiredAt = 2222 },
			phoenixGhostFlame = { abilityId = "Burn", definitionId = "GhostFlame", level = 31, rarity = "Rare", acquiredAt = 3333 },
		},
		EquippedPets = { [1] = "phoenixBurn", [2] = "phoenixFire" },
	}
	PlayerDataService._ensurePetData(PlayerDataService, legacyV3)
	assertEqual(legacyV3.PetIdentityMigrationVersion, 4, "Version-3 profile migrates to version 4")
	assertEqual(legacyV3.OwnedPets.phoenixBurn.abilityId, "PlasmaBall", "Current Burn Phoenix identity is migrated")
	assertEqual(legacyV3.OwnedPets.phoenixFire.abilityId, "PlasmaBall", "Legacy Fire Phoenix identity is migrated")
	assertEqual(legacyV3.OwnedPets.phoenixGhostFlame.abilityId, "PlasmaBall", "Legacy GhostFlame definitionId is migrated")
	assertEqual(legacyV3.OwnedPets.phoenixBurn.level, 17, "Phoenix level is preserved")
	assertEqual(legacyV3.OwnedPets.phoenixFire.acquiredAt, 2222, "Phoenix acquisition timestamp is preserved")
	assertEqual(legacyV3.OwnedPets.phoenixGhostFlame.level, 31, "GhostFlame Pet level is preserved")
	assertEqual(legacyV3.OwnedPets.phoenixGhostFlame.definitionId, nil, "Legacy Phoenix definitionId is cleared")
	assertEqual(legacyV3.EquippedPets[1], "phoenixBurn", "Equipped Phoenix in slot 1 is preserved")
	assertEqual(legacyV3.EquippedPets[2], "phoenixFire", "Equipped Phoenix in slot 2 is preserved")
	PlayerDataService._ensurePetData(PlayerDataService, legacyV3)
	assertEqual(legacyV3.OwnedPets.phoenixBurn.abilityId, "PlasmaBall", "Repeated migration does not alter the canonical identity")
end)

runTest("Pet_Linear_Cost_And_Rarity_Multipliers", function()
	assertEqual(PetsUpgradeConfig.GetUpgradeCost(1, "Common"), 50, "Common level 1 cost")
	assertEqual(PetsUpgradeConfig.GetUpgradeCost(49, "Common"), 2450, "Common level 49 cost")
	assertEqual(PetsUpgradeConfig.GetUpgradeCost(1, "Rare"), 63, "Rare rarity multiplier")
	assertEqual(PetsUpgradeConfig.GetUpgradeCost(50, "Common"), 0, "Max-level upgrade cost")
	local totalCommon = 0
	for level = 1, 49 do
		totalCommon += PetsUpgradeConfig.GetUpgradeCost(level, "Common")
	end
	assertEqual(totalCommon, 61250, "Total Common cost from level 1 to 50")
end)

runTest("DamagePipeline_Uses_Pet_AbilityIDs_For_Lifesteal_And_Conditional_Damage", function()
	local playerAttributes: { [string]: any } = {}
	local player: any = {}
	function player:GetAttribute(attributeName: string): any
		return playerAttributes[attributeName]
	end
	function player:SetAttribute(attributeName: string, value: any)
		playerAttributes[attributeName] = value
	end
	local ownedPets = {
		lifesteal = { abilityId = "Lifesteal", level = 1, rarity = "Rare", acquiredAt = 1 },
		poison = { abilityId = "Poison", level = 1, rarity = "Rare", acquiredAt = 1 },
		fullForce = { abilityId = "FullForce", level = 1, rarity = "Epic", acquiredAt = 1 },
		lastStand = { abilityId = "LastStand", level = 1, rarity = "Epic", acquiredAt = 1 },
		ironBodyLevel1 = { abilityId = "IronBody", level = 1, rarity = "Rare", acquiredAt = 1 },
		ironBodyLevel50 = { abilityId = "IronBody", level = 50, rarity = "Rare", acquiredAt = 1 },
		absorbShield = { abilityId = "AbsorbShield", level = 1, rarity = "Rare", acquiredAt = 1 },
	}
	local equippedPets = { [1] = "lifesteal" }
	local playerState = { MaxHP = 1000, CurrentHP = 1000 }
	local dataService = {
		GetOwnedPets = function(_self, _player) return ownedPets end,
		GetEquippedPets = function(_self, _player) return equippedPets end,
	}
	local stateService = {
		GetState = function(_self, _player) return playerState end,
	}
	local services: { [string]: any } = {
		PlayerDataService = dataService,
		PlayerStateService = stateService,
	}
	local registry = {
		GetOptional = function(_self, name: string) return services[name] end,
	}
	local service: any = setmetatable({
		_context = { ServiceRegistry = registry },
	}, DamagePipelineService)

	assertNear(service:_getPetAbilityParams(player, "Lifesteal", "playerLifestealPercent"), 0.02, "Lifesteal Player healing reads Lifesteal progression")
	ownedPets.lifestealDuplicate = { abilityId = "Lifesteal", level = 1, rarity = "Rare", acquiredAt = 2 }
	equippedPets = { [1] = "lifesteal", [2] = "lifestealDuplicate" }
	assertNear(service:_getPetAbilityParams(player, "Lifesteal", "playerLifestealPercent"), 0.04, "Duplicate Lifesteal Pets add their full healing percentage")
	assertNear(service:_getPetAbilityParams(player, "Poison", "playerLifestealPercent"), 0, "Poison DoT does not inherit Lifesteal progression")

	equippedPets = { [1] = "fullForce" }
	assertNear(service:_getConditionalPetDamageMultiplier(player), 1.10, "FullForce applies its damage bonus at full HP")

	equippedPets = { [1] = "lastStand" }
	playerState.CurrentHP = 200
	assertNear(service:_getConditionalPetDamageMultiplier(player), 1.20, "LastStand applies its maximum bonus at low HP")

	equippedPets = { [1] = "ironBodyLevel1" }
	assertNear(service:_getIronBodyDamageMultiplier(player), 0.80, "Elephant IronBody reduces incoming damage by 20% at level 1")
	equippedPets = { [1] = "ironBodyLevel50" }
	assertNear(service:_getIronBodyDamageMultiplier(player), 0.55, "Elephant IronBody reduces incoming damage by 45% at level 50")
	equippedPets = { [1] = "ironBodyLevel1", [2] = "ironBodyLevel50" }
	assertNear(service:_getIronBodyDamageMultiplier(player), 0.35, "Duplicate IronBody copies add their full 20% and 45% mitigation")
	equippedPets = { [1] = "absorbShield" }
	assertNear(service:_getIronBodyDamageMultiplier(player), 1, "Unicorn AbsorbShield does not also apply IronBody damage reduction")

	service._absorbShieldStates = {}
	assertNear(service:_getPetAbilityParams(player, "AbsorbShield", "absorbCapacity"), 2000, "One Level-1 Unicorn provides 2,000 shield capacity")
	assertNear(service:_applyAbsorbShield(player, 1000, true), 1000, "Bypassed damage does not consume AbsorbShield capacity")
	assertNear(service:_applyAbsorbShield(player, 1000, false), 0, "AbsorbShield blocks damage when no bypass applies")
	assertEqual(playerAttributes.PetAbsorbShieldActive, true, "AbsorbShield publishes an active visual state")
	assertEqual(PetVisualSignal.DecodeCast(playerAttributes[PetVisualSignal.AttributeName]), "AbsorbShield", "Unicorn activation publishes a Cast signal")
	local remainingDamage, absorbedDamage = service:_applyAbsorbShield(player, 4000, false)
	assertNear(absorbedDamage, 1000, "The second hit consumes the remaining 1,000 shield capacity")
	assertNear(remainingDamage, 3000, "Damage beyond the depleted 2,000 single-Unicorn shield reaches HP")
	assertEqual(playerAttributes.PetAbsorbShieldActive, false, "Depleted AbsorbShield publishes an inactive visual state")
	ownedPets.absorbShieldDuplicate = { abilityId = "AbsorbShield", level = 1, rarity = "Legendary", acquiredAt = 1 }
	equippedPets = { [1] = "absorbShield", [2] = "absorbShieldDuplicate" }
	assertNear(service:_getPetAbilityParams(player, "AbsorbShield", "absorbCapacity"), 4000, "Two Unicorns contribute 100% shield capacity each")
	service._absorbShieldStates = {}
	assertNear(service:_applyAbsorbShield(player, 4000, false), 0, "Two Unicorn shields combine to 4,000 capacity")
	assertEqual(playerAttributes.PetAbsorbShieldActive, false, "Combined 4,000 shield depletes after absorbing 4,000")
end)

runTest("ProjectileGeometry_Uses_First_Segment_Entry_Into_Target_Radius", function()
	local start = Vector3.new(0, 0, 0)
	local finish = Vector3.new(10, 0, 0)
	local center = Vector3.new(10, 0, 0)
	local entry = ProjectileGeometry.GetFirstSegmentPointWithinRadius(start, finish, center, 4)
	if not entry then error("Segment crossing the target radius did not return an impact point") end
	assertNear((entry - Vector3.new(6, 0, 0)).Magnitude, 0, "First entry is exactly four studs from target center")

	local miss = ProjectileGeometry.GetFirstSegmentPointWithinRadius(
		start,
		finish,
		Vector3.new(5, 5, 0),
		4
	)
	assertEqual(miss, nil, "Near miss outside the target radius does not count as an impact")

	local alreadyInside = ProjectileGeometry.GetFirstSegmentPointWithinRadius(
		Vector3.new(8, 0, 0),
		finish,
		center,
		4
	)
	if not alreadyInside then error("Segment starting inside the target radius did not return its start point") end
	assertNear((alreadyInside - Vector3.new(8, 0, 0)).Magnitude, 0, "Segment starting inside the target radius impacts immediately")
end)

runTest("Phoenix_Shared_Follow_Layout_Aligns_Client_And_Server_Spawn", function()
	local followOrigin = CFrame.lookAt(
		Vector3.new(12, 30, -8),
		Vector3.new(12, 30, -9)
	)
	local slotOne = PetFollowLayout.GetFollowCFrame(followOrigin, 1, 0)
	local slotTwo = PetFollowLayout.GetFollowCFrame(followOrigin, 2, 0)
	local castSlotOne = PetFollowLayout.GetFollowCFrame(followOrigin, 1, PetRenderConfig.CastLiftHeight)
	local castSlotTwo = PetFollowLayout.GetFollowCFrame(followOrigin, 2, PetRenderConfig.CastLiftHeight)
	local expectedHeading = CFrame.lookAt(followOrigin.Position, followOrigin.Position + Vector3.zAxis * -1)
	local expectedSlotOne = expectedHeading * CFrame.new(-PetRenderConfig.SlotSpacing / 2, PetRenderConfig.FollowHeight, PetRenderConfig.FollowDistance)
	local expectedSlotTwo = expectedHeading * CFrame.new(PetRenderConfig.SlotSpacing / 2, PetRenderConfig.FollowHeight, PetRenderConfig.FollowDistance)
	assertNear((slotOne.Position - expectedSlotOne.Position).Magnitude, 0, "Phoenix slot 1 follows the same owner-oriented offset")
	assertNear((slotTwo.Position - expectedSlotTwo.Position).Magnitude, 0, "Phoenix slot 2 follows the same owner-oriented offset")

	local castDelta = castSlotOne.Position - slotOne.Position
	assertNear(Vector3.new(castDelta.X, 0, castDelta.Z).Magnitude, 0, "Phoenix Cast lift keeps the same horizontal slot position")
	assertNear(castDelta.Y, PetRenderConfig.CastLiftHeight, "Phoenix projectile Cast origin is five studs above the idle follow pivot")
	assertNear(castSlotTwo.Position.Y - slotTwo.Position.Y, PetRenderConfig.CastLiftHeight, "Second Phoenix slot uses the same Cast apex height")

	local targetFacing = CFrame.lookAt(castSlotOne.Position, castSlotOne.Position + Vector3.xAxis)
	assertNear((targetFacing.Position - castSlotOne.Position).Magnitude, 0, "Turning Phoenix toward a target does not move its elevated slot position")
	assertNear((castSlotOne.Position - castSlotTwo.Position).Magnitude, PetRenderConfig.SlotSpacing, "Two Phoenix Cast positions remain consistently spaced")
end)

runTest("DamagePipeline_PetDamage_DoesNotReflect_To_Owner", function()
	local owner: any = { Name = "PetDamageOwner" }
	local victim: any = { Name = "ReflectingVictim" }
	local states = {
		[owner] = { CurrentHP = 1000, MaxHP = 1000, IsAlive = true },
		[victim] = { CurrentHP = 1000, MaxHP = 1000, IsAlive = true },
	}
	local stats = {
		[owner] = { Armor = 0, Reflect = 0 },
		[victim] = { Armor = 0, Reflect = 0.5 },
	}
	local playerStateService: any = {}
	function playerStateService:IsHuman(_player: any): boolean return false end
	function playerStateService:IsInvulnerable(_player: any): boolean return false end
	function playerStateService:GetState(player: any): any return states[player] end
	function playerStateService:GetFinalStats(player: any): any return stats[player] end
	function playerStateService:ApplyDamage(player: any, amount: number): boolean
		states[player].CurrentHP = math.max(0, states[player].CurrentHP - amount)
		return true
	end
	function playerStateService:SetLastAttacker(_victim: any, _attacker: any) end
	function playerStateService:AddDamageDealt(_attacker: any, _amount: number) end

	local services = {
		PlayerStateService = playerStateService,
		RoundService = {
			GetState = function(_self)
				return GameStates.MapRoundState.EarlyGame
			end,
		},
	}
	local registry = {
		GetOptional = function(_self, name: string)
			return services[name]
		end,
	}
	local service: any = setmetatable({
		_context = {
			ServiceRegistry = registry,
			EventBus = {
				Fire = function(_self, _eventName: string, _attacker: any, _victim: any, _amount: number) end,
			},
		},
	}, DamagePipelineService)
	function service:CanDamagePlayer(_attacker: any, _victim: any): boolean return true end
	function service:_getIronBodyDamageMultiplier(_player: any): number return 1 end
	function service:_applyAbsorbShield(_player: any, amount: number, _bypass: boolean?): (number, number)
		return amount, 0
	end
	function service:_showAbsorbedDamage(_player: any, _amount: number) end
	function service:_sendFeedback(_player: any, _feedbackType: string, _payload: any) end
	function service:_getPetAbilityParams(_player: any, _abilityId: string, _paramName: string): number return 0 end

	local petHitApplied = service:ApplyDamage(victim, 100, owner, nil, {
		SourceType = "PetProjectile",
		SuppressReflect = true,
	})
	assertEqual(petHitApplied, true, "Pet projectile damage still applies to the victim")
	assertEqual(states[victim].CurrentHP, 900, "Pet projectile damage reduces victim HP normally")
	assertEqual(states[owner].CurrentHP, 1000, "Pet projectile hit does not reflect damage to its owner")

	states[victim].CurrentHP = 1000
	states[owner].CurrentHP = 1000
	local launcherHitApplied = service:ApplyDamage(victim, 100, owner, nil, {
		SourceType = "LauncherCombat",
	})
	assertEqual(launcherHitApplied, true, "Ordinary Launcher damage still applies")
	assertEqual(states[owner].CurrentHP, 950, "Ordinary Launcher damage still triggers victim Reflect")
end)

runTest("Knockback_Uses_One_Second_Initial_Stun", function()
	assertNear(PhysicsConfig.Knockback.InitialStunSeconds, 1.0, "Shared Knockback initial control lock")
end)

runTest("Knockback_BombPolicy_DisablesActiveBrake_AndLocksUntilExit", function()
	local mockPlayer: any = {}
	local state: any = {}
	local service: any = setmetatable({ _states = { [mockPlayer] = state } }, PlayerStateService)
	function service:PublishState(_player: any) end

	service:RecordKnockbackImpact(mockPlayer, Vector3.new(1, 0, 0), os.clock(), 45, {
		AllowActiveBrake = false,
		LockControlsUntilExit = true,
	})
	assertEqual(state.KnockbackAllowActiveBrake, false, "Bomb impact disables active braking")
	assertEqual(state.KnockbackLockControlsUntilExit, true, "Bomb locks controls through Knockback exit")

	service:RecordKnockbackImpact(mockPlayer, Vector3.new(1, 0, 0), os.clock(), 45)
	assertEqual(state.KnockbackAllowActiveBrake, true, "Ordinary collision retains deliberate active braking")
	assertEqual(state.KnockbackLockControlsUntilExit, false, "Ordinary collision uses the initial control lock")
end)

runTest("Food_ClosingSpeed_Uses_Only_Normal_ImpactVelocity", function()
	local direct = CombatCollision.ResolveClosingSpeed(Vector3.new(100, 0, 0), Vector3.zero, Vector3.new(1, 0, 0))
	local glancing = CombatCollision.ResolveClosingSpeed(Vector3.new(100, 0, 0), Vector3.zero, Vector3.new(0.5, 0, math.sqrt(0.75)))
	local tangent = CombatCollision.ResolveClosingSpeed(Vector3.new(100, 0, 0), Vector3.zero, Vector3.new(0, 0, 1))
	assertNear(direct, 100, "Food direct collision uses full normal speed")
	assertNear(glancing, 50, "Food glancing collision uses normal projection")
	assertNear(tangent, 0, "Food tangential movement contributes no impact speed")
end)

runTest("LavaContact_Uses_ExactOrientedBounds_AndTightSweep", function()
	local identity = CFrame.new()
	local unitBox = Vector3.new(2, 2, 2)
	local smallBox = Vector3.new(0.2, 0.2, 0.2)

	assertEqual(CombatCollision.IntersectsOrientedBoxes(
		identity,
		unitBox,
		CFrame.new(1.9, 0, 0),
		unitBox,
		0.15
	), true, "Lava contact includes actual box overlap with small tolerance")

	assertEqual(CombatCollision.IntersectsOrientedBoxes(
		identity,
		unitBox,
		CFrame.new(2.3, 0, 0),
		unitBox,
		0.15
	), false, "Lava contact rejects boxes outside the configured tolerance")

	local rotatedBox = CFrame.Angles(0, math.rad(45), 0)
	local outsideRotatedCorner = CFrame.new(1.35, 0, 1.35)
	assertEqual(CombatCollision.IntersectsOrientedBoxes(
		rotatedBox,
		unitBox,
		outsideRotatedCorner,
		smallBox,
		0
	), false, "Lava contact rejects the empty corner of a rotated box")

	assertEqual(CombatCollision.SweptBoxIntersectsOrientedBox(
		Vector3.new(-4, 0, 0),
		Vector3.new(4, 0, 0),
		identity,
		Vector3.one,
		identity,
		unitBox,
		0.15
	), true, "Lava sweep catches a real fast crossing")

	assertEqual(CombatCollision.SweptBoxIntersectsOrientedBox(
		Vector3.new(-4, 2, 0),
		Vector3.new(4, 2, 0),
		identity,
		Vector3.one,
		identity,
		unitBox,
		0.15
	), false, "Lava sweep rejects a path above the hitbox")

	assertNear(TrapConfig.Types.LavaTrap.DetectionPadding, 0.15, "Lava detection tolerance is tight")
	assertNear(TrapConfig.Types.LavaTrap.ContactExitGraceDuration, 0.12, "Lava contact exit grace is short")
end)

runTest("Collision_Uses_Normal_Closing_Speed_And_Single_Angle_Projection", function()
	local direct = VelocityDecay.ResolvePlayerCollision(
		Vector3.new(100, 0, 0),
		Vector3.zero,
		Vector3.new(1, 0, 0)
	)
	local glancing = VelocityDecay.ResolvePlayerCollision(
		Vector3.new(100, 0, 0),
		Vector3.zero,
		Vector3.new(0.5, 0, math.sqrt(0.75))
	)

	assertNear(direct.ClosingSpeed, 100, "Direct hit normal closing speed")
	assertNear(glancing.ClosingSpeed, 50, "Glancing hit normal closing speed")
	assertNear(direct.DefenderVelocity.Magnitude, 70, "Direct hit transfer speed")
	assertNear(glancing.DefenderVelocity.Magnitude, 35, "Glancing transfer uses normal projection once")
	assertNear(glancing.AngleFactor, 0.5, "Glancing angle factor")

	local attackerState = { BaseDamage = 1000, LaunchSpeed = 110 }
	local directDamage = DamagePipelineService:ComputeCollisionDamage(attackerState, direct.ClosingSpeed, {
		LauncherMaxSpeed = 110,
		InitialImpactSpeed = 100,
		LaunchEnergy = 100,
		AngleFactor = direct.AngleFactor,
	})
	local glancingDamage = DamagePipelineService:ComputeCollisionDamage(attackerState, glancing.ClosingSpeed, {
		LauncherMaxSpeed = 110,
		InitialImpactSpeed = 100,
		LaunchEnergy = 50,
		AngleFactor = glancing.AngleFactor,
	})
	assertEqual(glancingDamage < directDamage, true, "Glancing damage is lower than direct impact")

	local sameSpeedFullAngle = DamagePipelineService:ComputeCollisionDamage(attackerState, 50, {
		LauncherMaxSpeed = 110,
		InitialImpactSpeed = 100,
		LaunchEnergy = 50,
		AngleFactor = 1,
	})
	local sameSpeedGlancingAngle = DamagePipelineService:ComputeCollisionDamage(attackerState, 50, {
		LauncherMaxSpeed = 110,
		InitialImpactSpeed = 100,
		LaunchEnergy = 50,
		AngleFactor = 0.25,
	})
	assertNear(sameSpeedFullAngle, sameSpeedGlancingAngle, "Normal closing speed is not angle-reduced twice")
end)

runTest("Titan_Visual_And_Hitbox_Share_One_Geometry_Multiplier", function()
	local attributes: { [string]: any } = {}
	local mockPlayer: any = { Name = "TitanGeometryTest" }
	function mockPlayer:GetAttribute(attributeName: string): any
		return attributes[attributeName]
	end
	function mockPlayer:SetAttribute(attributeName: string, value: any)
		attributes[attributeName] = value
	end

	local context = {
		player = mockPlayer,
		progression = {
			abilityParams = {
				weightMultiplier = 1.3625,
				geometryMultiplier = 1.475,
				incomingKnockbackMultiplier = 0.6625,
				outgoingKnockbackMultiplier = 1.3375,
			},
		},
	}
	TitanAbility.OnInit(context)
	assertNear(attributes.PetTitanGeometryMultiplier, 1.475, "Pet-level geometry multiplier is published at Player Level 1")
	local currentPlayerLevel = 10
	context.PlayerStateService = {
		GetState = function(_self, _player)
			return { Level = currentPlayerLevel }
		end,
	}
	TitanAbility.OnLevelUp(context, 10)
	assertNear(attributes.PetTitanGeometryMultiplier, 1.475 * (1 + (9 / 99)), "Player Level 10 uses evenly distributed growth")
	currentPlayerLevel = 40
	TitanAbility.OnLevelUp(context, 40)
	assertNear(attributes.PetTitanGeometryMultiplier, 1.475 * (1 + (39 / 99)), "Player Level 40 continues growing")
	currentPlayerLevel = 100
	TitanAbility.OnLevelUp(context, 100)
	assertNear(attributes.PetTitanGeometryMultiplier, 2.95, "Player Level 100 reaches the configured 2x growth factor")
	currentPlayerLevel = 1
	TitanAbility.OnRoundReset(context)
	assertNear(attributes.PetTitanGeometryMultiplier, 1.475, "Round reset clears Player-Level growth but retains Pet-Level geometry")

	local lateAttributes: { [string]: any } = {}
	local latePlayer: any = { Name = "TitanLateEquipTest" }
	function latePlayer:GetAttribute(attributeName: string): any
		return lateAttributes[attributeName]
	end
	function latePlayer:SetAttribute(attributeName: string, value: any)
		lateAttributes[attributeName] = value
	end
	local lateEquipContext = {
		player = latePlayer,
		progression = context.progression,
		PlayerStateService = {
			GetState = function(_self, _player)
				return { Level = 40 }
			end,
		},
	}
	TitanAbility.OnInit(lateEquipContext)
	assertNear(
		lateAttributes.PetTitanGeometryMultiplier,
		1.475 * (1 + (39 / 99)),
		"Titan equipped at Player Level 40 immediately catches up to current Level growth"
	)
	TitanAbility.OnDestroy(lateEquipContext)

	TitanAbility.OnDestroy(context)
	assertEqual(attributes.PetTitanGeometryMultiplier, nil, "Titan cleanup clears unified geometry attribute")

	local duplicateTitanAttributes: { [string]: any } = {}
	local duplicateTitanPlayer: any = { Name = "TitanDuplicateTest" }
	function duplicateTitanPlayer:GetAttribute(attributeName: string): any
		return duplicateTitanAttributes[attributeName]
	end
	function duplicateTitanPlayer:SetAttribute(attributeName: string, value: any)
		duplicateTitanAttributes[attributeName] = value
	end
	local duplicateTitanOwned = {
		first = { abilityId = "Titan", level = 50, rarity = "Epic", acquiredAt = 1 },
		second = { abilityId = "Titan", level = 50, rarity = "Epic", acquiredAt = 2 },
	}
	local duplicateTitanEquipped = { [1] = "first", [2] = "second" }
	local duplicateTitanContext = {
		player = duplicateTitanPlayer,
		PlayerDataService = {
			GetOwnedPets = function(_self, _player) return duplicateTitanOwned end,
			GetEquippedPets = function(_self, _player) return duplicateTitanEquipped end,
		},
		PlayerStateService = {
			GetState = function(_self, _player) return { Level = 1 } end,
			IsLauncher = function(_self, _player) return true end,
		},
	}
	TitanAbility.OnInit(duplicateTitanContext)
	assertNear(duplicateTitanAttributes.PetTitanGeometryMultiplier, 1.95, "Two Titan copies add their full geometry bonuses")
	assertNear(duplicateTitanAttributes.PetTitanWeightMultiplier, 1.725, "Two Titan copies add their full weight bonuses")
	assertNear(duplicateTitanAttributes.PetIncomingKnockbackMultiplier, 0.325, "Two Titan copies add their full incoming knockback reductions")
	assertNear(duplicateTitanAttributes.PetOutgoingKnockbackMultiplier, 1.675, "Two Titan copies add their full outgoing knockback bonuses")

	duplicateTitanEquipped[2] = nil
	TitanAbility.OnDestroy(duplicateTitanContext)
	assertNear(duplicateTitanAttributes.PetTitanGeometryMultiplier, 1.475, "Removing one Titan restores the remaining copy's geometry bonus")
	duplicateTitanEquipped[1] = nil
	TitanAbility.OnDestroy(duplicateTitanContext)
	assertEqual(duplicateTitanAttributes.PetTitanGeometryMultiplier, nil, "Removing the last Titan clears aggregated attributes")
end)

runTest("Pet_Ability_Milestones_Reach_80_And_100_Percent", function()
	local titan20 = PetAbilityProgressionConfig.GetParams("Titan", 20)
	local titan50 = PetAbilityProgressionConfig.GetParams("Titan", 50)
	assertNear(titan20.weightMultiplier, 1.29, "Titan level-20 weight retained")
	assertNear(titan20.geometryMultiplier, 1.38, "Titan level-20 geometry retained")
	assertNear(titan50.weightMultiplier, 1.3625, "Titan level-50 weight target")
	assertNear(titan50.geometryMultiplier, 1.475, "Titan level-50 geometry target")
	assertEqual(PetAbilityProgressionConfig.Abilities.Titan[20].hitboxMultiplier, nil, "Legacy Titan hitbox multiplier is removed")
	assertNear(PetAbilityProgressionConfig.TitanGeometryGrowthMultiplierCap, 2, "Titan Player Level geometry growth cap")
	assertEqual(LevelConfig.MaxLevel, 100, "Titan growth spans the full 100 Player Levels")
	assertNear(titan50.incomingKnockbackMultiplier, 0.6625, "Titan level-50 incoming knockback target")

	local plasma1 = PetAbilityProgressionConfig.GetParams("PlasmaBall", 1)
	local plasma20 = PetAbilityProgressionConfig.GetParams("PlasmaBall", 20)
	local plasma50 = PetAbilityProgressionConfig.GetParams("PlasmaBall", 50)
	assertNear(plasma1.attackInterval, 3, "Phoenix fires every three seconds")
	assertNear(plasma1.projectileSpeed, 15, "Phoenix homing projectile speed")
	assertNear(plasma1.homingTurnRate, 12, "Phoenix configured homing turn response")
	assertNear(plasma1.projectileDamage, 1500, "Phoenix direct projectile damage")
	assertNear(plasma1.targetRange, 40, "Phoenix target range is 40 studs")
	assertNear(plasma1.playerImpactCenterRadius, 4, "Phoenix only damages a Player within four studs of the target Hitbox center")
	assertNear(plasma1.playerTargetLockDuration, 5, "Phoenix owner-damage Player target lock lasts five seconds")
	assertNear(plasma1.projectileLifetime, 10, "Phoenix homing projectile expires after ten seconds")
	assertNear(PetRenderConfig.FollowDistance, 6, "Phoenix shared follow distance")
	assertNear(PetRenderConfig.FollowHeight, 1, "Phoenix shared follow height")
	assertNear(PetRenderConfig.SlotSpacing, 3, "Phoenix shared two-slot spacing")
	assertNear(PetAbilityProgressionConfig.GetParams("PlasmaBall", 5).targetRange, 40, "Phoenix Level 5 target range is 40 studs")
	assertNear(PetAbilityProgressionConfig.GetParams("PlasmaBall", 5).playerImpactCenterRadius, 4, "Phoenix Level 5 Player impact center radius")
	assertNear(PetAbilityProgressionConfig.GetParams("PlasmaBall", 10).targetRange, 40, "Phoenix Level 10 target range is 40 studs")
	assertNear(PetAbilityProgressionConfig.GetParams("PlasmaBall", 10).playerImpactCenterRadius, 4, "Phoenix Level 10 Player impact center radius")
	assertNear(PetAbilityProgressionConfig.GetParams("PlasmaBall", 15).targetRange, 40, "Phoenix Level 15 target range is 40 studs")
	assertNear(PetAbilityProgressionConfig.GetParams("PlasmaBall", 15).playerImpactCenterRadius, 4, "Phoenix Level 15 Player impact center radius")
	assertNear(plasma20.targetRange, 40, "Phoenix Level 20 target range is 40 studs")
	assertNear(plasma20.playerImpactCenterRadius, 4, "Phoenix Level 20 Player impact center radius")
	assertNear(plasma50.targetRange, 40, "Phoenix Level 50 target range is 40 studs")
	assertNear(plasma50.playerImpactCenterRadius, 4, "Phoenix Level 50 Player impact center radius")
	assertNear(PetAbilityProgressionConfig.GetParams("PlasmaBall", 5).projectileSpeed, 15, "Phoenix Level 5 homing speed")
	assertNear(PetAbilityProgressionConfig.GetParams("PlasmaBall", 10).projectileSpeed, 15, "Phoenix Level 10 homing speed")
	assertNear(PetAbilityProgressionConfig.GetParams("PlasmaBall", 15).projectileSpeed, 15, "Phoenix Level 15 homing speed")
	assertNear(plasma20.projectileSpeed, 15, "Phoenix Level 20 homing speed")
	assertNear(plasma50.projectileSpeed, 15, "Phoenix Level 50 homing speed")
	assertNear(PetAbilityProgressionConfig.GetParams("PlasmaBall", 5).projectileLifetime, 10, "Phoenix Level 5 10-second lifetime")
	assertNear(PetAbilityProgressionConfig.GetParams("PlasmaBall", 10).projectileLifetime, 10, "Phoenix Level 10 10-second lifetime")
	assertNear(PetAbilityProgressionConfig.GetParams("PlasmaBall", 15).projectileLifetime, 10, "Phoenix Level 15 10-second lifetime")
	assertNear(plasma20.projectileLifetime, 10, "Phoenix Level 20 lifetime is ten seconds")
	assertNear(plasma50.projectileLifetime, 10, "Phoenix Level 50 lifetime is ten seconds")
	assertNear(PetAbilityProgressionConfig.GetParams("PlasmaBall", 5).homingTurnRate, 12, "Phoenix Level 5 homing turn response")
	assertNear(PetAbilityProgressionConfig.GetParams("PlasmaBall", 10).homingTurnRate, 12, "Phoenix Level 10 homing turn response")
	assertNear(PetAbilityProgressionConfig.GetParams("PlasmaBall", 15).homingTurnRate, 12, "Phoenix Level 15 homing turn response")
	assertNear(plasma20.homingTurnRate, 12, "Phoenix Level 20 homing turn response")
	assertNear(plasma50.homingTurnRate, 12, "Phoenix Level 50 homing turn response")
	assertNear(PetRenderConfig.CastLiftHeight, 5, "Phoenix rises five studs total during Cast")
	assertEqual(PetsConfig.GetByAbilityId("PlasmaBall").category, PetsConfig.Categories.ActiveAttack, "Phoenix is an automatic active attack Pet")
	assertEqual(type(PlasmaBallAbility.OnInit), "function", "Phoenix module initializes")
	assertEqual(type(PlasmaBallAbility.OnTick), "function", "Phoenix module owns the server projectile loop")
	assertEqual(type(PlasmaBallAbility.OnDestroy), "function", "Phoenix module cleans up projectiles")
	assertNear(plasma20.projectileDamage, plasma1.projectileDamage, "Phoenix damage is fixed through level 20")
	assertNear(plasma50.projectileDamage, plasma1.projectileDamage, "Phoenix damage remains fixed at level 50")
	assertEqual(plasma50.maxActiveProjectiles, 1, "Phoenix allows one active projectile per Pet")
	assertEqual(GameConfig.FlagConfig.Burn.DamagePerTick, 250, "Generic Burn status DoT remains unchanged")
	assertEqual(GameConfig.FlagConfig.Burn.TickInterval, 1, "Generic Burn status tick interval remains unchanged")
	assertEqual(PetsConfig.IsValidAbilityId("Burn"), false, "Generic Burn status name is not a Pet AbilityID")

	local poison1 = PetAbilityProgressionConfig.GetParams("Poison", 1)
	local poison20 = PetAbilityProgressionConfig.GetParams("Poison", 20)
	local poison50 = PetAbilityProgressionConfig.GetParams("Poison", 50)
	assertNear(poison1.damagePerTick, 250, "Poison level-1 damage per tick")
	assertNear(poison20.damagePerTick, 250, "Poison level-20 damage per tick")
	assertNear(poison50.damagePerTick, 250, "Poison level-50 damage per tick")
	assertEqual(poison1.maxStack, 1, "Poison is one sequential five-tick effect per Pet")
	assertEqual(poison50.maxStack, 1, "Poison remains a single sequential effect at level 50")
	assertEqual(PetAbilityDisplayConfig.Descriptions.Poison.vi:find("5 lần", 1, true) ~= nil, true, "Vietnamese Poison description documents five sequential ticks")
	assertEqual(PetAbilityDisplayConfig.Descriptions.Poison.en:find("5 ticks", 1, true) ~= nil, true, "English Poison description documents five sequential ticks")

	local shield = PetAbilityProgressionConfig.GetParams("AbsorbShield", 1)
	assertNear(shield.absorbCapacity, 2000, "Level-1 AbsorbShield capacity")
	assertNear(shield.refreshInterval, 15, "AbsorbShield refresh interval")
	assertNear(PetAbilityProgressionConfig.GetParams("ExpBonus", 20).expBonus, 0.50, "ExpBonus level-20 value")
	assertNear(PetAbilityProgressionConfig.GetParams("ExpBonus", 50).expBonus, 0.55, "ExpBonus level-50 target")
	assertNear(PetAbilityProgressionConfig.GetParams("Regeneration", 50).healAmount, 300, "Fish level-50 fixed healing")
	assertNear(PetAbilityProgressionConfig.GetParams("Regeneration", 50).tickInterval, 1, "Regeneration remains one-second ticks")
	assertNear(PetAbilityProgressionConfig.GetParams("Regeneration", 50).tickInterval, 1, "Regeneration tick interval")
end)

runTest("Remaining_Pet_Abilities_Reach_Level_50_Targets", function()
	assertNear(PetAbilityProgressionConfig.GetParams("LastStand", 1).lastStandMaxDamageBonus, 0.20, "LastStand level-1 damage")
	assertNear(PetAbilityProgressionConfig.GetParams("LastStand", 50).lastStandMaxDamageBonus, 0.40, "LastStand level-50 target")
	assertNear(PetAbilityProgressionConfig.GetParams("FullForce", 1).fullForceDamageBonus, 0.10, "FullForce level-1 damage")
	assertNear(PetAbilityProgressionConfig.GetParams("FullForce", 50).fullForceDamageBonus, 0.25, "FullForce level-50 target")
	assertNear(PetAbilityProgressionConfig.GetParams("Lifesteal", 1).playerLifestealPercent, 0.02, "Lifesteal player percent")
	assertNear(PetAbilityProgressionConfig.GetParams("Lifesteal", 1).foodLifestealPercent, 0.01, "Lifesteal Food percent")
	assertNear(PetAbilityProgressionConfig.GetParams("MaxHPBoost", 1).maxHPMultiplier, 1.10, "MaxHPBoost level-1 multiplier")
	assertNear(PetAbilityProgressionConfig.GetParams("MaxHPBoost", 50).maxHPMultiplier, 1.25, "MaxHPBoost level-50 target")
	assertNear(PetAbilityProgressionConfig.GetParams("DamageBoost", 1).baseDamageMultiplier, 1.10, "DamageBoost level-1 multiplier")
	assertNear(PetAbilityProgressionConfig.GetParams("DamageBoost", 50).baseDamageMultiplier, 1.20, "DamageBoost level-50 target")
	assertNear(PetAbilityProgressionConfig.GetParams("MoveSpeedBoost", 1).moveSpeedMultiplier, 1.05, "MoveSpeedBoost level-1 multiplier")
	assertNear(PetAbilityProgressionConfig.GetParams("MoveSpeedBoost", 50).moveSpeedMultiplier, 1.15, "MoveSpeedBoost level-50 target")
	assertNear(PetAbilityProgressionConfig.GetParams("LaunchBooster", 1).launchSpeedMultiplier, 1.20, "LaunchBooster level-1 multiplier")
	assertNear(PetAbilityProgressionConfig.GetParams("LaunchBooster", 50).launchSpeedMultiplier, 1.26, "LaunchBooster level-50 target")
	assertNear(PetAbilityProgressionConfig.GetParams("QuickReload", 1).launchCooldownReduction, 0.5, "QuickReload level-1 reduction")
	assertNear(PetAbilityProgressionConfig.GetParams("QuickReload", 50).launchCooldownReduction, 0.65, "QuickReload level-50 target")
	assertNear(PetAbilityProgressionConfig.GetParams("ThornArmor", 1).reflectDamageBonus, 0.16, "ThornArmor level-1 reflect")
	assertNear(PetAbilityProgressionConfig.GetParams("ThornArmor", 50).reflectDamageBonus, 0.20, "ThornArmor level-50 target")
	assertNear(PetAbilityProgressionConfig.GetParams("IronBody", 1).damageMultiplier, 0.80, "IronBody level-1 leaves 80% damage")
	assertNear(PetAbilityProgressionConfig.GetParams("IronBody", 50).damageMultiplier, 0.55, "IronBody level-50 leaves 55% damage")

	local hpProgression = PetProgression.Resolve(PetsConfig.GetByAbilityId("MaxHPBoost"), { abilityId = "MaxHPBoost", level = 50 })
	local thornProgression = PetProgression.Resolve(PetsConfig.GetByAbilityId("ThornArmor"), { abilityId = "ThornArmor", level = 50 })
	assertNear(hpProgression.abilityParams.maxHPMultiplier, 1.25, "MaxHPBoost resolves final HP multiplier")
	assertNear(thornProgression.abilityParams.reflectDamageBonus, 0.20, "ThornArmor resolves level-50 reflect")
end)

runTest("Level_Scaled_Pet_Stat_Bonuses_Override_Legacy_Static_Modifiers", function()
	local function buildProgression(abilityId: string, level: number)
		return {
			baseStats = {},
			abilityParams = PetAbilityProgressionConfig.GetParams(abilityId, level),
			definition = PetsConfig.GetByAbilityId(abilityId),
		}
	end

	local level1 = PetStatResolver.Apply(
		{ maxHP = 1000, baseDamage = 100, moveSpeed = 15, launchSpeed = 100, reflectDamage = 0.05 },
		{
			buildProgression("MaxHPBoost", 1),
			buildProgression("DamageBoost", 1),
			buildProgression("MoveSpeedBoost", 1),
			buildProgression("LaunchBooster", 1),
			buildProgression("QuickReload", 1),
			buildProgression("ThornArmor", 1),
		}
	)
	assertNear(level1.maxHP, 1100, "MaxHPBoost level-1 multiplier is applied once")
	assertNear(level1.baseDamage, 110, "DamageBoost level-1 multiplier is applied once")
	assertNear(level1.moveSpeed, 15.75, "MoveSpeedBoost level-1 multiplier is applied once")
	assertNear(level1.launchSpeed, 120, "LaunchBooster level-1 multiplier is applied once")
	assertNear(level1.launchCooldown, -0.5, "QuickReload level-1 cooldown reduction is applied")
	assertNear(level1.reflectDamage, 0.21, "ThornArmor level-1 reflect is applied once")

	local level50 = PetStatResolver.Apply(
		{ maxHP = 1000, baseDamage = 100, moveSpeed = 15, launchSpeed = 100, reflectDamage = 0.05 },
		{
			buildProgression("MaxHPBoost", 50),
			buildProgression("DamageBoost", 50),
			buildProgression("MoveSpeedBoost", 50),
			buildProgression("LaunchBooster", 50),
			buildProgression("QuickReload", 50),
			buildProgression("ThornArmor", 50),
		}
	)
	assertNear(level50.maxHP, 1250, "MaxHPBoost level-50 multiplier is applied once")
	assertNear(level50.baseDamage, 120, "DamageBoost level-50 multiplier is applied once")
	assertNear(level50.moveSpeed, 17.25, "MoveSpeedBoost level-50 multiplier is applied once")
	assertNear(level50.launchSpeed, 126, "LaunchBooster level-50 multiplier is applied once")
	assertNear(level50.launchCooldown, -0.65, "QuickReload level-50 cooldown reduction is applied")
	assertNear(level50.reflectDamage, 0.25, "ThornArmor level-50 reflect is applied once")

	local duplicatePassives = PetStatResolver.Apply(
		{ maxHP = 1000, baseDamage = 100, launchSpeed = 100 },
		{
			buildProgression("MaxHPBoost", 1),
			buildProgression("MaxHPBoost", 1),
			buildProgression("DamageBoost", 1),
			buildProgression("DamageBoost", 1),
			buildProgression("LaunchBooster", 1),
			buildProgression("LaunchBooster", 1),
		}
	)
	assertNear(duplicatePassives.maxHP, 1200, "Two MaxHPBoost Pets add +10% each")
	assertNear(duplicatePassives.baseDamage, 120, "Two DamageBoost Pets add +10% each")
	assertNear(duplicatePassives.launchSpeed, 140, "Two LaunchBooster Pets add +20% each")
end)

runTest("Redesigned_Pet_Ability_Progression_Targets", function()
	assertNear(PetAbilityProgressionConfig.GetParams("LauncherBoost", 1).launcherStatMultiplier, 1.10, "Yeti always grants +10% Launcher stats")
	assertNear(PetAbilityProgressionConfig.GetParams("PetBaseBoost", 1).petBaseStatsMultiplier, 2.0, "Penguin doubles Pet base stats once")
	assertNear(PetAbilityProgressionConfig.GetParams("LastStand", 1).lastStandMaxDamageBonus, 0.20, "Hydra level-1 Last Stand")
	assertNear(PetAbilityProgressionConfig.GetParams("LastStand", 50).lastStandMaxDamageBonus, 0.40, "Hydra level-50 Last Stand")
	assertNear(PetAbilityProgressionConfig.GetParams("FullForce", 1).fullForceDamageBonus, 0.10, "Dragon level-1 Full Force")
	assertNear(PetAbilityProgressionConfig.GetParams("FullForce", 50).fullForceDamageBonus, 0.25, "Dragon level-50 Full Force")
	assertNear(PetAbilityProgressionConfig.GetParams("Lifesteal", 1).playerLifestealPercent, 0.02, "Caterpillar player lifesteal")
	assertNear(PetAbilityProgressionConfig.GetParams("Lifesteal", 1).foodLifestealPercent, 0.01, "Caterpillar Food lifesteal")
	assertNear(PetAbilityProgressionConfig.GetParams("MaxHPBoost", 1).maxHPMultiplier, 1.10, "Pig level-1 final HP multiplier")
	assertNear(PetAbilityProgressionConfig.GetParams("MaxHPBoost", 50).maxHPMultiplier, 1.25, "Pig level-50 final HP multiplier")
	assertNear(PetAbilityProgressionConfig.GetParams("DamageBoost", 1).baseDamageMultiplier, 1.10, "Panda level-1 final damage multiplier")
	assertNear(PetAbilityProgressionConfig.GetParams("DamageBoost", 50).baseDamageMultiplier, 1.20, "Panda level-50 final damage multiplier")
	assertNear(PetAbilityProgressionConfig.GetParams("MoveSpeedBoost", 1).moveSpeedMultiplier, 1.05, "Bunny level-1 move speed multiplier")
	assertNear(PetAbilityProgressionConfig.GetParams("MoveSpeedBoost", 50).moveSpeedMultiplier, 1.15, "Bunny level-50 move speed multiplier")
	assertNear(PetAbilityProgressionConfig.GetParams("AbsorbShield", 1).absorbCapacity, 2000, "Unicorn level-1 AbsorbShield capacity")
	assertNear(PetAbilityProgressionConfig.GetParams("AbsorbShield", 1).refreshInterval, 15, "Unicorn AbsorbShield refresh interval")
end)

runTest("Pet_Rarity_Assignments_Match_Redesigned_Tiers", function()
	local expected = {
		ExpBonus = "Common", MoveSpeedBoost = "Common",
		LaunchBooster = "Rare", QuickReload = "Rare", Regeneration = "Rare", Lifesteal = "Rare", PlasmaBall = "Rare",
		Poison = "Rare", MaxHPBoost = "Rare", DamageBoost = "Rare",
		Titan = "Epic", LastStand = "Epic", LauncherBoost = "Epic", FullForce = "Epic", ThornArmor = "Epic", IronBody = "Rare",
		PetBaseBoost = "Legendary", AbsorbShield = "Legendary",
	}
	assertEqual(#PetsConfig.GetAllAbilityIds(), 18, "AbilityID catalog count")
	for abilityId, rarity in pairs(expected) do
		assertEqual(PetsConfig.GetByAbilityId(abilityId).rarity, rarity, abilityId .. " rarity assignment")
	end
	assertEqual(#PurchasePetConfig.GetAllAbilityIds(), 18, "Every AbilityID retains a purchase price")
end)

runTest("Pet_Stat_Source_Layers_Do_Not_Amplify_The_Wrong_Stats", function()
	local launcher = {
		maxHP = 1000, baseDamage = 100, moveSpeed = 20,
		armor = 0.20, reflectDamage = 0.10, regen = 2, launchSpeed = 100,
	}
	local function progression(abilityId: string, level: number, baseHP: number?, baseDamage: number?)
		return {
			baseStats = { maxHP = baseHP or 0, baseDamage = baseDamage or 0 },
			abilityParams = PetAbilityProgressionConfig.GetParams(abilityId, level),
			definition = PetsConfig.GetByAbilityId(abilityId),
		}
	end
	local equipped = {
		progression("LauncherBoost", 1),
		progression("PetBaseBoost", 1, 100, 10),
		progression("MaxHPBoost", 1),
		progression("DamageBoost", 1),
		progression("MoveSpeedBoost", 1),
		{ baseStats = { maxHP = 50, baseDamage = 5 }, abilityParams = {}, definition = PetsConfig.GetByAbilityId("ExpBonus") },
	}
	local launcherAfterYeti = PetStatResolver.ApplyLauncherModifiers(launcher, equipped)
	assertNear(launcherAfterYeti.maxHP, 1100, "Yeti boosts Launcher HP before Pet HP is added")
	assertNear(launcherAfterYeti.baseDamage, 110, "Yeti boosts Launcher base damage before Pet damage is added")
	assertNear(launcherAfterYeti.moveSpeed, 22, "Yeti boosts Launcher move speed")
	assertNear(launcherAfterYeti.armor, 0.22, "Yeti relatively boosts Launcher armor")
	local resolved = PetStatResolver.Apply(launcherAfterYeti, equipped)
	assertNear(resolved.maxHP, (1100 + (100 + 50) * 2) * 1.10, "Penguin doubles only Pet base HP; Pig multiplies final total")
	assertNear(resolved.baseDamage, (110 + (10 + 5) * 2) * 1.10, "Penguin doubles only Pet base damage; Panda multiplies final total")
	assertNear(resolved.moveSpeed, 22 * 1.05, "Bunny multiplies final move speed after Yeti")
	assertNear(resolved.healingReceivedMultiplier, 1, "No Fish Pet means no healing-received bonus")

	local fish = {
		baseStats = {},
		abilityParams = PetAbilityProgressionConfig.GetParams("Regeneration", 1),
		definition = PetsConfig.GetByAbilityId("Regeneration"),
	}
	local withFish = PetStatResolver.Apply(launcher, { fish })
	assertNear(withFish.healingReceivedMultiplier, 1.20, "One Fish adds +20% external healing received at level 1")
	local withTwoFish = PetStatResolver.Apply(launcher, { fish, fish })
	assertNear(withTwoFish.healingReceivedMultiplier, 1.40, "Two Fish add both +20% external healing bonuses over the 1.0x baseline")
end)

runTest("Fish_Regeneration_Uses_Independent_Per_Instance_Ticks", function()
	local function makeFishContext(): (any, { number })
		local heals: { number } = {}
		local player = {}
		local stateService: any = {}
		function stateService:GetState(_player)
			return { IsAlive = true }
		end
		function stateService:Heal(_player, amount, bypassPetHealingMultiplier)
			assertEqual(bypassPetHealingMultiplier, true, "Fixed Fish regeneration bypasses the received-healing multiplier")
			table.insert(heals, amount)
		end
		local context: any = {
			player = player,
			progression = { abilityParams = PetAbilityProgressionConfig.GetParams("Regeneration", 1) },
			PlayerStateService = stateService,
		}
		RegenerationAbility.OnInit(context)
		return context, heals
	end

	local fishOne, fishOneHeals = makeFishContext()
	local fishTwo, fishTwoHeals = makeFishContext()
	RegenerationAbility.OnTick(fishOne, 0.5)
	RegenerationAbility.OnTick(fishTwo, 0.5)
	assertEqual(#fishOneHeals, 0, "First Fish does not tick before its own full interval")
	assertEqual(#fishTwoHeals, 0, "Second Fish does not share the first Fish timer")
	RegenerationAbility.OnTick(fishOne, 0.5)
	assertEqual(#fishOneHeals, 1, "First Fish ticks after its own one-second interval")
	assertEqual(#fishTwoHeals, 0, "First Fish tick does not advance the second Fish timer")
	RegenerationAbility.OnTick(fishTwo, 0.5)
	assertEqual(#fishTwoHeals, 1, "Second Fish ticks independently after its own interval")
	assertNear(fishOneHeals[1], 200, "First Fish contributes its full fixed heal amount")
	assertNear(fishTwoHeals[1], 200, "Second Fish contributes its full fixed heal amount")
end)

runTest("Pet_Animation_Config_Uses_The_Pet_AbilityID_Catalog", function()
	local catalog = PetsConfig.GetAllAbilityIds()
	local animationIds = PetAnimationConfig.GetAllAbilityIds()
	assertEqual(#animationIds, #catalog, "Every Pet AbilityID has exactly one animation row")
	for _, abilityId in ipairs(catalog) do
		assertEqual(PetAnimationConfig.Animations[abilityId] ~= nil, true, abilityId .. " animation row exists")
	end
	for _, abilityId in ipairs(animationIds) do
		assertEqual(PetsConfig.IsValidAbilityId(abilityId), true, abilityId .. " animation row is not orphaned")
	end
	assertEqual(PetAnimationConfig.Animations.PlasmaCannon, nil, "Retired Pet identifier is not an animation key")
	assertEqual(PetAnimationConfig.Animations.Hydra, nil, "Model name is not an animation key")
	assertEqual(PetAnimationConfig.Animations.IronBody ~= nil, true, "Elephant IronBody has an animation row")
	assertEqual(PetAnimationConfig.Animations.AbsorbShield ~= nil, true, "Unicorn AbsorbShield has an animation row")
	assertEqual(PetAnimationConfig.Animations.Poison.Cast ~= nil, true, "Snake has a Cast animation slot")
	assertEqual(PetAnimationConfig.Animations.PlasmaBall.Cast ~= nil, true, "Phoenix has a Cast animation slot")
	assertEqual(PetAnimationConfig.Animations.Burn, nil, "Burn is no longer a Pet animation key")
	assertEqual(PetAnimationConfig.Animations.AbsorbShield.Cast ~= nil, true, "Unicorn has a Cast animation slot")
	assertEqual(PetAnimationConfig.Animations.IdleStealth, nil, "Retired IdleStealth animation row is removed")
end)

runTest("Pet_Visual_Cast_Signal_Uses_Changing_Player_Attribute", function()
	local attributes: { [string]: any } = {}
	local mockPlayer: any = {}
	function mockPlayer:GetAttribute(attributeName: string): any
		return attributes[attributeName]
	end
	function mockPlayer:SetAttribute(attributeName: string, value: any)
		attributes[attributeName] = value
	end

	PetVisualSignal.TriggerCast(mockPlayer, "Poison")
	local poisonSignal = mockPlayer:GetAttribute(PetVisualSignal.AttributeName)
	assertEqual(PetVisualSignal.DecodeCast(poisonSignal), "Poison", "Snake Cast signal decodes its AbilityID")

	local targetPosition = Vector3.new(120, 15, -45)
	PetVisualSignal.TriggerCast(mockPlayer, "PlasmaBall", targetPosition, 1.25)
	local plasmaSignal = mockPlayer:GetAttribute(PetVisualSignal.AttributeName)
	assertEqual(PetVisualSignal.DecodeCast(plasmaSignal), "PlasmaBall", "Phoenix Cast signal decodes its canonical AbilityID")
	assertEqual(plasmaSignal ~= poisonSignal, true, "Repeated Cast signals always change the replicated attribute")
	assertEqual(mockPlayer:GetAttribute(PetVisualSignal.TargetPositionAttributeName), targetPosition, "Phoenix target position is replicated for facing")
	assertEqual(PetVisualSignal.GetCastTargetPosition(mockPlayer), targetPosition, "Phoenix cast target is available while its visual signal is active")
	PetVisualSignal.TriggerCast(mockPlayer, "Poison")
	assertEqual(PetVisualSignal.GetCastTargetPosition(mockPlayer), nil, "A normal Cast clears the temporary Phoenix target")
	local poisonSignalAfter = mockPlayer:GetAttribute(PetVisualSignal.AttributeName)
	PetVisualSignal.TriggerCast(mockPlayer, "")
	assertEqual(mockPlayer:GetAttribute(PetVisualSignal.AttributeName), poisonSignalAfter, "Empty AbilityID does not emit a Cast signal")

	PetVisualSignal.TriggerDance(mockPlayer)
	local firstDanceSequence = mockPlayer:GetAttribute(PetVisualSignal.DanceAttributeName)
	PetVisualSignal.TriggerDance(mockPlayer)
	local secondDanceSequence = mockPlayer:GetAttribute(PetVisualSignal.DanceAttributeName)
	assertEqual(type(firstDanceSequence), "number", "Dance signal is a numeric Player attribute")
	assertEqual(secondDanceSequence, firstDanceSequence + 1, "Repeated Dance signals always increment")
end)

runTest("Pet_Ability_Display_Templates_Resolve_All_Placeholders", function()
	for _, abilityId in ipairs(PetsConfig.GetAllAbilityIds()) do
		local definition = PetsConfig.GetByAbilityId(abilityId)
		local display = PetDisplayFormatter.Format(definition, 1, false, "vi")
		assertEqual(string.find(display.ScriptText, "?", 1, true), nil, abilityId .. " ability description has all values")
	end

	local ironBodyText = PetDisplayFormatter.Format(PetsConfig.GetByAbilityId("IronBody"), 1, false, "vi").ScriptText
	assertEqual(string.find(ironBodyText, "20%", 1, true) ~= nil, true, "Elephant IronBody displays its level-1 damage reduction")
	local absorbShieldText = PetDisplayFormatter.Format(PetsConfig.GetByAbilityId("AbsorbShield"), 1, false, "vi").ScriptText
	assertEqual(string.find(absorbShieldText, "LavaTrap", 1, true) ~= nil, true, "Unicorn AbsorbShield description identifies the LavaTrap bypass")
	assertEqual(string.find(absorbShieldText, "SafeZone", 1, true) ~= nil, true, "Unicorn AbsorbShield description identifies the SafeZone bypass")
end)

runTest("UpgradePet_Remote_Accepts_Levels_Through_50", function()
	assertEqual(RemoteContracts.Validate(RemoteContracts.Names.UpgradePet, "test-pet", 50), true, "Level 50 validation")
	assertEqual(RemoteContracts.Validate(RemoteContracts.Names.UpgradePet, "test-pet", 51), false, "Level 51 rejection")
end)

runTest("Phoenix_Autonomous_HP_Food_Targeting_Uses_Active_State_And_FoodId", function()
	local owner: any = { Parent = Players }
	local otherOwner: any = { Parent = Players }
	local food = Instance.new("Model")
	food.Name = "PhoenixTargetFoodTest"
	local hitbox = Instance.new("Part")
	hitbox.Name = "Hitbox"
	hitbox.Anchored = true
	hitbox.Parent = food
	food.Parent = workspace
	food:SetAttribute("FoodId", "phoenix-target-food-1")

	local entry = {
		Id = "phoenix-target-food-1",
		Instance = food,
		FoodType = "RareAmber",
		IsActive = true,
		IsConsumed = false,
		IsPendingDestroy = false,
		CurrentHP = 5000,
		MaxHP = 5000,
		LastHitBy = otherOwner,
		LastHitAt = nil,
	}
	local service = setmetatable({
		_context = {
			ServiceRegistry = {
				GetOptional = function(_self, _name)
					return nil
				end,
			},
		},
		_foodEntries = { [food] = entry },
		_foodByInstance = { [food] = entry },
	}, FoodService)

	local autonomousTargets = service:GetActiveHPFoodTargets()
	assertEqual(#autonomousTargets, 1, "Active HP Food is targetable without a recent owner hit")
	assertEqual(autonomousTargets[1].Model, food, "Autonomous target query returns active HP Food")
	assertEqual(service:IsActiveHPFood(food, entry.Id), true, "Active HP Food validates without owner damage attribution")

	local commonFood = Instance.new("Model")
	commonFood.Name = "PhoenixCommonFoodPassThroughTest"
	local commonHitbox = Instance.new("Part")
	commonHitbox.Name = "Hitbox"
	commonHitbox.Anchored = true
	commonHitbox.Parent = commonFood
	commonFood.Parent = workspace
	local commonEntry = {
		Id = "phoenix-common-food-test",
		Instance = commonFood,
		FoodType = "CommonRed",
		IsActive = true,
		IsConsumed = false,
		IsPendingDestroy = false,
	}
	service._foodByInstance[commonFood] = commonEntry
	assertEqual(service:GetCommonFoodModelFromInstance(commonHitbox), commonFood, "Projectile filter identifies active Common Food by hit descendant")
	assertEqual(service:GetCommonFoodModelFromInstance(hitbox), nil, "HP Food is not classified as pass-through Common Food")
	assertEqual(service:GetActiveHPFoodFromInstance(commonHitbox), nil, "Common Food is never treated as a damaging HP Food collision")
	local interceptedFood, interceptedFoodId = service:GetActiveHPFoodFromInstance(hitbox)
	assertEqual(interceptedFood, food, "Active HP Food can be resolved from the actual projectile collision")
	assertEqual(interceptedFoodId, entry.Id, "HP Food collision lookup returns the current FoodId even when another Player last hit it")
	commonEntry.IsActive = false
	assertEqual(service:GetCommonFoodModelFromInstance(commonHitbox), nil, "Inactive Common Food is not returned as a pass-through target")
	commonFood:Destroy()

	assertEqual(#service:GetRecentDamagedHPFood(owner, 5), 0, "Another Player's HP Food damage is not a Phoenix target")
	local damaged = service:ApplyDamageToFood(food, 1500, owner, false)
	assertEqual(damaged, true, "Phoenix collision damage is routed through the normal FoodService path")
	assertEqual(entry.CurrentHP, 3500, "The intercepted HP Food receives the full configured 1,500 raw hit")
	assertEqual(type(entry.LastHitAt), "number", "Actual Food HP damage records LastHitAt")
	assertEqual(service:IsRecentDamagedHPFood(owner, food, entry.Id, 5), true, "Recent owner hit and matching FoodId validate")

	local targets = service:GetRecentDamagedHPFood(owner, 5)
	assertEqual(#targets, 1, "Recent HP Food query returns exactly the owned target")
	assertEqual(targets[1].Model, food, "Recent HP Food query returns the active Food Model")
	assertEqual(targets[1].FoodId, "phoenix-target-food-1", "Recent HP Food query exposes the stable FoodId")

	entry.LastHitBy = otherOwner
	assertEqual(service:IsRecentDamagedHPFood(owner, food, entry.Id, 5), false, "A later hit by another Player removes Phoenix eligibility")
	entry.LastHitBy = owner
	food:SetAttribute("FoodId", "reused-food-id")
	assertEqual(service:IsRecentDamagedHPFood(owner, food, entry.Id, 5), false, "A pooled/reused Model cannot be hit under its old FoodId")
	assertEqual(service:IsActiveHPFood(food, entry.Id), false, "A reused Model cannot validate under its previous FoodId")
	assertEqual(#service:GetActiveHPFoodTargets(), 0, "A reused Model is omitted from autonomous targeting")
	local reusedFood = service:GetActiveHPFoodFromInstance(hitbox)
	assertEqual(reusedFood, nil, "A pooled/reused HP Food Model cannot be treated as the old collision target")
	food:SetAttribute("FoodId", entry.Id)
	entry.IsPendingDestroy = true
	assertEqual(#service:GetRecentDamagedHPFood(owner, 5), 0, "Pending-destroy Food is not a valid target")
	assertEqual(#service:GetActiveHPFoodTargets(), 0, "Pending-destroy Food is omitted from autonomous targeting")
	assertEqual(service:IsActiveHPFood(food, entry.Id), false, "Pending-destroy Food cannot validate as an autonomous target")
	local pendingFood = service:GetActiveHPFoodFromInstance(hitbox)
	assertEqual(pendingFood, nil, "Pending-destroy HP Food cannot intercept a projectile")
	entry.IsPendingDestroy = false
	entry.LastHitAt = os.clock() - 6
	assertEqual(#service:GetRecentDamagedHPFood(owner, 5), 0, "Expired owner-hit timestamp is no longer returned by the legacy recent-hit query")
	assertEqual(service:IsActiveHPFood(food, entry.Id), true, "Expired owner-hit timestamp does not disable autonomous Food targeting")
	assertEqual(#service:GetActiveHPFoodTargets(), 1, "Active Food remains targetable after the old owner-hit window expires")
	local expiredOwnerTarget = service:GetActiveHPFoodFromInstance(hitbox)
	assertEqual(expiredOwnerTarget, food, "Active HP Food remains a valid projectile collision target")
	entry.CurrentHP = 0
	local depletedFood = service:GetActiveHPFoodFromInstance(hitbox)
	assertEqual(depletedFood, nil, "Depleted HP Food cannot receive another projectile impact")
	assertEqual(service:IsActiveHPFood(food, entry.Id), false, "Depleted Food is no longer an autonomous target")
	assertEqual(#service:GetActiveHPFoodTargets(), 0, "Depleted Food is omitted from autonomous target queries")
	food:Destroy()
end)

runTest("Phoenix_Target_Range_Lifetime_And_Player_Lock_Are_Doubled", function()
	local testLevels = { 1, 5, 10, 15, 20, 25, 30, 35, 40, 45, 50 }
	for _, level in ipairs(testLevels) do
		local params = PetAbilityProgressionConfig.GetParams("PlasmaBall", level)
		assertNear(params.targetRange, 40, "Phoenix target range at Pet level " .. tostring(level))
		assertNear(params.projectileLifetime, 10, "Phoenix projectile lifetime at Pet level " .. tostring(level))
		assertNear(params.playerTargetLockDuration, 5, "Phoenix Player target lock at Pet level " .. tostring(level))
	end
end)

runTest("Common_Food_Healing_Is_Three_Percent_Of_MaxHP", function()
	assertNear(FoodConfig.CommonHealPercent, 3, "Common Food heal percentage config")
	assertNear(FoodService.GetCommonFoodHealAmount(5000), 150, "5,000 MaxHP Common Food heal")
	assertNear(FoodService.GetCommonFoodHealAmount(20000), 600, "20,000 MaxHP Common Food heal")
	assertNear(FoodService.GetCommonFoodHealAmount(-100), 0, "Invalid negative MaxHP produces no healing")
end)

runTest("Phoenix_Player_Target_Lock_Uses_Owner_DamageDealt", function()
	local owner: any = { UserId = -800201, Name = "PhoenixOwner" }
	local victim: any = { UserId = -800202, Name = "PhoenixVictim" }
	local otherAttacker: any = { UserId = -800203, Name = "OtherAttacker" }
	local damageHandler: any = nil
	local disconnected = false
	local eventBus: any = {}
	function eventBus:On(eventName: string, callback: (...any) -> ())
		assertEqual(eventName, "DamageDealt", "Phoenix subscribes to authoritative player damage")
		damageHandler = callback
		return {
			Disconnect = function()
				disconnected = true
			end,
		}
	end

	local context: any = {
		player = owner,
		progression = { abilityParams = PetAbilityProgressionConfig.GetParams("PlasmaBall", 1) },
		EventBus = eventBus,
	}
	PlasmaBallAbility.OnInit(context)
	assertEqual(context.runtime.lockedPlayerTarget, nil, "Phoenix starts without a Player target")
	assertEqual(type(damageHandler), "function", "Phoenix listens for owner damage events")
	damageHandler(otherAttacker, victim, 500)
	assertEqual(context.runtime.lockedPlayerTarget, nil, "Damage by another attacker does not change Phoenix target")
	damageHandler(owner, victim, 0)
	assertEqual(context.runtime.lockedPlayerTarget, nil, "Zero actual damage does not lock a Player target")
	damageHandler(owner, victim, 500)
	assertEqual(context.runtime.lockedPlayerTarget, victim, "Owner actual Player damage locks that exact victim")
	assertEqual(context.runtime.playerTargetLockExpiresAt > os.clock() + 4.5, true, "Phoenix Player target lock lasts five seconds")
	PlasmaBallAbility.OnDestroy(context)
	assertEqual(disconnected, true, "Phoenix disconnects its damage listener when the Pet lifecycle ends")
end)

runTest("Error_Toast_Uses_Red_Text", function()
	local errorStyle = NotificationConfigData.Get("Error").Style
	assertEqual(errorStyle.TextColor, Color3.fromRGB(255, 96, 96), "Error Toast text is red")
	assertEqual(errorStyle.AccentColor, Color3.fromRGB(255, 86, 86), "Error Toast accent is red")
end)

runTest("Pet_Sale_Allows_Final_Copy_But_Rejects_Equipped_Instance", function()
	local seller: any = { UserId = -800101, Name = "PetSaleRegressionTester" }
	local eventBus: any = {}
	function eventBus:Fire(...) end

	local lastCopyProfile = {
		Diamonds = 100,
		OwnedItems = {},
		PetIdentityMigrationVersion = 4,
		OwnedPets = {
			lastPhoenix = { abilityId = "PlasmaBall", level = 7, rarity = "Rare", acquiredAt = 1 },
		},
		EquippedPets = {},
	}
	local saleService: any = setmetatable({ _context = { EventBus = eventBus } }, PlayerDataService)
	function saleService:UpdateData(_player: Player, mutate: (data: { [string]: any }) -> any)
		mutate(lastCopyProfile)
	end

	local expectedSalePrice = math.max(1, math.floor(PurchasePetConfig.GetPrice("PlasmaBall") * 0.5))
	local sold, saleReason, salePrice, soldAbilityId = saleService:SellPet(seller, "lastPhoenix")
	assertEqual(sold, true, "Unequipped final owned Pet copy can be sold")
	assertEqual(saleReason, nil, "Final-copy sale has no rejection reason")
	assertEqual(salePrice, expectedSalePrice, "Final-copy sale pays exactly half Shop price")
	assertEqual(soldAbilityId, "PlasmaBall", "Sale returns the canonical AbilityID")
	assertEqual(lastCopyProfile.OwnedPets.lastPhoenix, nil, "Final owned Pet instance is removed")
	assertEqual(lastCopyProfile.Diamonds, 100 + expectedSalePrice, "Sale Diamonds are credited exactly once")

	local equippedProfile = {
		Diamonds = 250,
		OwnedItems = {},
		PetIdentityMigrationVersion = 4,
		OwnedPets = {
			equippedPhoenix = { abilityId = "PlasmaBall", level = 1, rarity = "Rare", acquiredAt = 2 },
		},
		EquippedPets = { [1] = "equippedPhoenix" },
	}
	function saleService:UpdateData(_player: Player, mutate: (data: { [string]: any }) -> any)
		mutate(equippedProfile)
	end
	local equippedSold, equippedReason = saleService:SellPet(seller, "equippedPhoenix")
	assertEqual(equippedSold, false, "Equipped Pet cannot be sold")
	assertEqual(equippedReason, "Equipped", "Equipped sale is rejected with the explicit reason")
	assertEqual(equippedProfile.OwnedPets.equippedPhoenix ~= nil, true, "Equipped Pet ownership remains intact")
	assertEqual(equippedProfile.EquippedPets[1], "equippedPhoenix", "Equipped slot is not cleared by sale rejection")
	assertEqual(equippedProfile.Diamonds, 250, "Rejected equipped sale grants no Diamonds")
end)

runTest("FoodSpawn_Uses_Zone_Specific_Layouts", function()
	assertEqual(FoodConfig.SpawnRadius, 20, "Mid/Edge FoodSpawn circular radius")
	assertEqual(FoodConfig.SpawnGridDivisions, 3, "Mid/Edge FoodSpawn uses three grid divisions per axis")
	assertEqual(FoodConfig.SpawnGridDivisions ^ 2, 9, "Each Mid/Edge FoodSpawn pivot owns nine Food slots")
	assertEqual(FoodConfig.ZoneSpawnOverrides.CenterZones.Rows, 1, "CenterZones uses one grid row")
	assertEqual(FoodConfig.ZoneSpawnOverrides.CenterZones.Columns, 2, "CenterZones uses two grid columns")
	assertEqual(FoodConfig.ZoneSpawnOverrides.CenterZones.Rows * FoodConfig.ZoneSpawnOverrides.CenterZones.Columns, 2, "Each CenterZones marker owns two Food slots")
	assertEqual(FoodConfig.ZoneSpawnOverrides.CenterZones.SpawnRadius, 10, "CenterZones circular spawn radius")
	assertEqual(FoodConfig.HpFoodPivotYOffset, 1, "HP-based Food pivot is raised by one world-space stud")
	assertEqual(FoodConfig.ZoneWeights.CenterZones.Epic, 70, "Center cell Epic weight")
	assertEqual(FoodConfig.ZoneWeights.CenterZones.Legendary, 30, "Center cell Legendary weight")
	assertEqual(FoodConfig.ZoneWeights.MidZones.Common, 70, "Mid cell Common weight")
	assertEqual(FoodConfig.ZoneWeights.EdgeZones.Legendary, 5, "Edge cell Legendary weight")
	assertEqual(FoodConfig.CommonFoodsPerSpawn, nil, "Legacy Common-only marker layout removed")
	assertEqual(FoodConfig.CommonSpawnOffsetMin, nil, "Legacy Common corner minimum removed")
	assertEqual(FoodConfig.CommonSpawnOffsetMax, nil, "Legacy Common corner maximum removed")
	assertEqual(FoodConfig.SpawnOffsetRadius, nil, "Legacy HP-only offset radius removed")
	assertEqual(FoodConfig.SpawnGrid, nil, "Legacy region/grid spawn config removed")
	assertEqual(FoodConfig.ZoneSpawnSettings, nil, "Area-based marker counts removed")
	assertEqual(FoodConfig.GetSpawnCountForArea, nil, "Area-based count helper removed")
end)

runTest("Food_Diamond_Drop_Rates_Are_Fourfold", function()
	assertNear(FoodConfig.Foods.UncommonIce.DiamondRate, 0.20, "Uncommon drop rate")
	assertNear(FoodConfig.Foods.RareAmber.DiamondRate, 0.32, "Rare drop rate")
	assertNear(FoodConfig.Foods.EpicViolet.DiamondRate, 0.48, "Epic drop rate")
	assertNear(FoodConfig.Foods.LegendaryGold.DiamondRate, 0.72, "Legendary drop rate")
end)

runTest("Player_Level_Scales_Only_Launcher_Base_HP_And_Damage", function()
	local base = LauncherStatResolver.Resolve("Normalduck", 1, 1, "Common", 1)
	local playerLevelFive = LauncherStatResolver.Resolve("Normalduck", 1, 1, "Common", 5)
	assertNear(playerLevelFive.maxHP / base.maxHP, 1.04, "Player Level HP multiplier")
	assertNear(playerLevelFive.baseDamage / base.baseDamage, 1.04, "Player Level Damage multiplier")
	assertEqual(playerLevelFive.regen, base.regen, "Player Level does not scale regeneration")

	local withPet = PetStatResolver.Apply(playerLevelFive, {
		{ baseStats = { maxHP = 200, baseDamage = 20 }, abilityParams = {} },
	})
	assertNear(withPet.maxHP - playerLevelFive.maxHP, 200, "Pet HP is added after Player Level multiplier")
	assertNear(withPet.baseDamage - playerLevelFive.baseDamage, 20, "Pet Damage is added after Player Level multiplier")
end)

runTest("Pet_Definition_StatModifiers_Apply_To_Resolved_Stats", function()
	local resolved = PetStatResolver.Apply(
		{ maxHP = 100, baseDamage = 100, damageMultiplier = 1, launchSpeed = 40, moveSpeed = 14, reflectDamage = 0.1, expBonus = 0 },
		{
			{ baseStats = {}, abilityParams = {}, definition = { statModifiers = { Add = { maxHP = 5000 }, Multiply = {} } } },
			{ baseStats = {}, abilityParams = {}, definition = { statModifiers = { Add = { baseDamage = 500 }, Multiply = { damageMultiplier = 1.05 } } } },
			{ baseStats = {}, abilityParams = {}, definition = { statModifiers = { Add = {}, Multiply = { launchSpeed = 1.2 } } } },
			{ baseStats = {}, abilityParams = {}, definition = { statModifiers = { Add = { launchCooldown = -1 }, Multiply = {} } } },
		}
	)
	assertNear(resolved.maxHP, 5100, "HealthCore adds maximum HP")
	assertNear(resolved.baseDamage, 600, "PowerCore adds base damage")
	assertNear(resolved.damageMultiplier, 1.05, "ThunderHammer damage multiplier applies")
	assertNear(resolved.launchSpeed, 48, "LaunchBooster launch-speed multiplier applies")
	assertNear(resolved.launchCooldown, -1, "QuickReload applies a one-second recovery reduction")

	local mixedProgressions = {
		{ baseStats = {}, abilityParams = {}, definition = { statModifiers = { Add = { moveSpeed = 10 }, Multiply = {} } } },
		{ baseStats = {}, abilityParams = {}, definition = { statModifiers = { Add = {}, Multiply = { moveSpeed = 1.2 } } } },
	}
	local forward = PetStatResolver.Apply({ moveSpeed = 14 }, mixedProgressions)
	local reverse = PetStatResolver.Apply({ moveSpeed = 14 }, { mixedProgressions[2], mixedProgressions[1] })
	assertNear(forward.moveSpeed, 28.8, "Additive and multiplicative Pet modifiers combine consistently")
	assertNear(reverse.moveSpeed, forward.moveSpeed, "Pet stat aggregation is independent of equipped slot iteration order")
end)

runTest("BrainBoost_EXP_Bonus_Flows_Into_PlayerState", function()
	local level50AbilityParams = PetAbilityProgressionConfig.GetParams("ExpBonus", 50)
	local resolved = PetStatResolver.Apply(
		{ maxHP = 100, baseDamage = 10, expBonus = 0 },
		{
			{
				baseStats = { maxHP = 100, baseDamage = 10 },
				abilityParams = level50AbilityParams,
				definition = { statModifiers = { Add = { expBonus = 0.30 }, Multiply = {} } },
			},
		}
	)
	assertNear(resolved.maxHP, 200, "Pet base HP is added")
	assertNear(resolved.baseDamage, 20, "Pet base damage is added")
	assertNear(resolved.expBonus, 0.55, "BrainBoost level-50 EXP bonus overrides its legacy static bonus")
end)

runTest("Round_Placement_GiftBox_Reward_Scaling", function()
	assertEqual(RankConfig.ScoreSettings.KillPlayer.DiamondReward, 40, "Kill reward remains separate from round placement reward")
	assertEqual(RoundRewardConfig.AwaitCountdownSeconds, 30, "Awaits countdown duration")
	assertEqual(RoundRewardConfig.SoloFinalPhaseSeconds, 8 * 60, "Solo round reaches FinalPhase at eight minutes")
	assertEqual(RoundRewardConfig.GetGiftBoxAmount(6, 1), 7, "Six-player winner GiftBox amount")
	assertEqual(RoundRewardConfig.GetGiftBoxAmount(6, 2), 6, "Six-player rank-2 GiftBox amount")
	assertEqual(RoundRewardConfig.GetGiftBoxAmount(6, 6), 2, "Six-player last-place GiftBox amount")
	assertEqual(RoundRewardConfig.GetGiftBoxAmount(1, 1), 2, "Solo winner GiftBox amount")
	assertEqual(RoundRewardConfig.GetGiftBoxAmount(6, 7), 0, "Invalid rank receives no GiftBoxes")
	assertEqual(ItemConfig.GetById("gift_box") ~= nil, true, "Placement reward item exists in ItemConfig")
end)

print("[ProgressionEconomyTests] all checks passed")


runTest("Shop_Catalog_Has_All_Configured_Items_And_Launchers", function()
	assertEqual(#ItemConfig.GetAllIds(), 8, "All ItemConfig definitions are included in Shop")
	for _, itemId in ipairs(ItemConfig.GetAllIds()) do
		local item = ItemConfig.GetById(itemId)
		if not item then error("Missing ItemConfig definition: " .. itemId) end
		assertEqual(type(item.script), "string", "Item script exists: " .. itemId)
		assertEqual(type(item.shopPriceX1), "number", "Item x1 price exists: " .. itemId)
		assertEqual(type(item.shopPriceX10), "number", "Item x10 price exists: " .. itemId)
	end

	assertEqual(#LauncherConfig.GetAllIds(), 5, "All LauncherConfig definitions are included in Shop")
	for _, launcherId in ipairs(LauncherConfig.GetAllIds()) do
		local launcher = LauncherConfig.GetById(launcherId)
		if not launcher then error("Missing LauncherConfig definition: " .. launcherId) end
		assertEqual(type(launcher.script), "string", "Launcher script exists: " .. launcherId)
		assertEqual(type(launcher.shopPrice), "number", "Launcher shop price exists: " .. launcherId)
	end
end)

runTest("Shop_Pet_Catalog_Has_Price_And_Ability_Description_For_Every_Pet", function()
	assertEqual(#PetsConfig.GetAllAbilityIds(), 18, "All Pet AbilityIDs are available")
	assertEqual(#PurchasePetConfig.GetAllAbilityIds(), 18, "Every AbilityID has a purchase price")
	for _, abilityId in ipairs(PetsConfig.GetAllAbilityIds()) do
		local pet = PetsConfig.GetByAbilityId(abilityId)
		if not pet then error("Missing Pet AbilityID: " .. abilityId) end
		assertEqual(pet.abilityId, abilityId, "Catalog key matches its sole AbilityID: " .. abilityId)
		local abilityParams = PetAbilityProgressionConfig.GetParams(abilityId, 1)
		assertEqual(next(abilityParams) ~= nil, true, abilityId .. " has level-1 progression parameters")
		local display = PetDisplayFormatter.Format(pet, 1, false, "vi")
		assertEqual(type(display.ScriptText), "string", "Pet ability display exists: " .. abilityId)
		assertEqual(display.ScriptText ~= "", true, "Pet ability display is non-empty: " .. abilityId)
		assertEqual(type(PurchasePetConfig.GetPrice(abilityId)), "number", "Pet purchase price exists: " .. abilityId)
	end
end)

runTest("PurchasePet_Remote_Validates_Pet_Definition_ID_Shape", function()
	assertEqual(RemoteContracts.Validate(RemoteContracts.Names.PurchasePet, "Titan"), true, "Non-empty AbilityID accepted")
	assertEqual(RemoteContracts.Validate(RemoteContracts.Names.PurchasePet, ""), false, "Empty Pet definition ID rejected")
end)
