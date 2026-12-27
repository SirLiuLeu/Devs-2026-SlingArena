--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")

local PetsConfig = require(ReplicatedStorage.Shared.Config.PetsConfig)
local LauncherConfig = require(ReplicatedStorage.Shared.Config.LauncherConfig)
local RarityConfig = require(ReplicatedStorage.Shared.Config.RarityConfig)
local MockProvider = require(script.Parent.DataProviders.MockProvider)
local PetsUpgradeConfig = require(ReplicatedStorage.Shared.Config.PetsUpgradeConfig)
local RemoteContracts = require(ReplicatedStorage.Shared.RemoteContracts)
local QuestConfig = require(ReplicatedStorage.Shared.Config.QuestConfig)
local ItemConfig = require(ReplicatedStorage.Shared.Config.ItemConfig)
local PurchasePetConfig = require(ReplicatedStorage.Shared.Config.PurchasePetConfig)

type Context = { EventBus: any?, Services: any?, ServiceRegistry: any?, Remotes: Folder? }

local PlayerDataService = {}
PlayerDataService.__index = PlayerDataService


local function buildStarterPetInventory(): { [string]: any }
	local inventory = {}
	for _, abilityId in ipairs(PetsConfig.GetAllAbilityIds()) do
		local definition = PetsConfig.GetByAbilityId(abilityId)
		inventory["starter_pet_" .. abilityId] = {
			abilityId = abilityId,
			level = 1,
			rarity = (definition and definition.rarity) or "Common",
			acquiredAt = os.time(),
		}
	end
	return inventory
end

local RETIRED_PET_IDS = { SmokeBomb = true, MagnetCore = true }
local HISTORICAL_PET_ID_ALIASES = {
	ShadowCloakZ = "AbsorbShield",
	Pufferfish = "ThornArmor",
	SlowBlaster = "LastStand",
	TitanCore = "FullForce",
}
local PET_IDENTITY_MIGRATION_VERSION = 4
local LAUNCHER_ID_ALIASES = {
	NormalLauncher = "Normalduck",
	TitanBulwarkLauncher = "Kingduck",
	ZephyrDartLauncher = "Witchduck",
	RavagerCoreLauncher = "Drakeduck",
	SupportLauncher = "Shielduck",
	StunLauncher = "Drakeduck",
	PetrifyLauncher = "Shielduck",
	FireLauncher = "Drakeduck",
	PoisonLauncher = "Witchduck",
	VacuumLauncher = "Witchduck",
	StealthLauncher = "Witchduck",
	HealLauncher = "Shielduck",
	SpeedLauncher = "Witchduck",
	BonusBuffLauncher = "Kingduck",
}
local ABILITY_ID_ALIASES = {
	Fire = "PlasmaBall",
	Burn = "PlasmaBall",
	Regen = "Regeneration",
	AbsorbShield = "IronBody",
	ShadowCloak = "AbsorbShield",
	IdleStealth = "AbsorbShield",
}

local function currentMondayStamp(now: number): number
	local date = os.date("!*t", now)
	local daysSinceMonday = (date.wday + 5) % 7
	date.hour = 0; date.min = 0; date.sec = 0
	return os.time(date) - (daysSinceMonday * 24 * 60 * 60)
end

local function currentDailyDayKey(now: number): number
	local resetOffsetHours = tonumber(QuestConfig.DailyQuestChain.ResetUtcOffsetHours) or 0
	local date = os.date("!*t", now + (resetOffsetHours * 60 * 60))
	return date.year * 10000 + date.month * 100 + date.day
end

local DAILY_QUEST_SCHEMA_VERSION = 2
local MAX_DAILY_QUEST_STEPS = math.max(1, math.floor(tonumber(QuestConfig.DailyQuestChain.MaxDailySteps) or 10))
local MAX_DAILY_QUEST_COUNT = 0
for _, stepConfig in ipairs(QuestConfig.DailyQuestChain.Steps or {}) do
	MAX_DAILY_QUEST_COUNT += math.max(1, math.floor(tonumber(stepConfig.QuestsPerStep) or 1))
end

local function buildDefaultDailyChain(): { [string]: any }
	return {
		Step = 1,
		CompletedSteps = 0,
		CompletedQuests = 0,
		CompletedQuestsInStep = 0,
		ActiveQuest = nil,
		NextQuestAt = 0,
		CompletedForDay = false,
		AssignedQuestIds = {},
	}
end

function PlayerDataService.new(context: Context, provider: any?)
	local self = setmetatable({}, PlayerDataService)
	self._context = context
	self._provider = provider or MockProvider.new()
	self._petUpgradeLocks = {}
	self._dailyQuestLocks = {}
	self._dailyLoginLocks = {}
	return self
end

function PlayerDataService:BuildDefaultData(player: Player): { [string]: any }
	return {
		UserId = player.UserId,
		Coin = 0,
		ProgressPoints = {
			TotalPoints = 0,
			RoundPoints = 0,
			WeeklyPoints = 0,
			WeeklyResetAt = currentMondayStamp(os.time()),
			PendingWeeklyReward = nil,
			LastWeeklyRewardAt = 0,
		},
		QuestState = {
			DailySchemaVersion = DAILY_QUEST_SCHEMA_VERSION,
			DailyResetKey = 0,
			Metrics = {},
			DailyChain = buildDefaultDailyChain(),
		},
		Diamonds = 0,
		OwnedItems = {},
		OnlineRewardState = {
			SchemaVersion = 1,
			CycleId = 1,
			RewardSetId = "",
			ElapsedSeconds = 0,
			ClaimedSlots = {},
			LastSessionEndAt = 0,
			LastOnlineAt = 0,
		},
		DailyLoginState = {
			SchemaVersion = 1,
			CycleId = 1,
			CurrentDay = 1,
			LastClaimDayKey = 0,
			SelectedBundleIds = {},
		},
		OwnedLaunchers = { default_normal_launcher = { definitionId = "Normalduck", star = 1, rarity = "Common", level = 1, acquiredAt = os.time() } },
		EquippedLauncherInstanceId = "default_normal_launcher",
		OwnedPets = buildStarterPetInventory(),
		EquippedPets = { [1] = nil, [2] = nil },
		PetIdentityMigrationVersion = PET_IDENTITY_MIGRATION_VERSION,
	}
end

function PlayerDataService:Init()
	Players.PlayerAdded:Connect(function(player)
		self:LoadPlayer(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		self._dailyLoginLocks[player] = nil
		self:SavePlayer(player)
	end)
	for _, player in ipairs(Players:GetPlayers()) do
		self:LoadPlayer(player)
	end
end

function PlayerDataService:LoadPlayer(player: Player): { [string]: any }
	local data = self._provider:LoadPlayerData(player, self:BuildDefaultData(player))
	self:_ensureProgress(data)
	self:_ensurePetData(data)
	self:_ensureDailyLoginState(data)
	self:_ensureLauncherData(data)
	return data
end

function PlayerDataService:GetData(player: Player): { [string]: any }
	return self._provider:GetPlayerData(player) or self:LoadPlayer(player)
end

function PlayerDataService:SavePlayer(player: Player): boolean
	local data = self._provider:GetPlayerData(player)
	return data ~= nil and self._provider:SavePlayerData(player, data) or false
end

function PlayerDataService:UpdateData(player: Player, updater: ({ [string]: any }) -> { [string]: any }?): { [string]: any }
	if self._provider:GetPlayerData(player) == nil then
		self:LoadPlayer(player)
	end
	local updated = self._provider:UpdatePlayerData(player, updater) or self:GetData(player)
	self:_ensureProgress(updated)
	self:_ensurePetData(updated)
	self:_ensureDailyLoginState(updated)
	self:_ensureLauncherData(updated)
	return updated
end

function PlayerDataService:_ensureDailyLoginState(data: { [string]: any })
	local state = data.DailyLoginState
	if type(state) ~= "table" then
		state = {
			SchemaVersion = 1,
			CycleId = 1,
			CurrentDay = 1,
			LastClaimDayKey = 0,
			SelectedBundleIds = {},
		}
		data.DailyLoginState = state
	end
	state.SchemaVersion = 1
	state.CycleId = math.max(1, math.floor(tonumber(state.CycleId) or 1))
	state.CurrentDay = math.clamp(math.floor(tonumber(state.CurrentDay) or 1), 1, 7)
	state.LastClaimDayKey = math.max(0, math.floor(tonumber(state.LastClaimDayKey) or 0))
	if type(state.SelectedBundleIds) ~= "table" then
		state.SelectedBundleIds = {}
	end
end

function PlayerDataService:_ensureLauncherData(data: { [string]: any })
	if type(data.OwnedLaunchers) ~= "table" then data.OwnedLaunchers = {} end
	for instanceId, launcher in pairs(data.OwnedLaunchers) do
		if type(instanceId) ~= "string" or type(launcher) ~= "table" or type(launcher.definitionId) ~= "string" or launcher.definitionId == "" then
			data.OwnedLaunchers[instanceId] = nil
		else
			launcher.definitionId = LAUNCHER_ID_ALIASES[launcher.definitionId] or launcher.definitionId
			if not LauncherConfig.GetById(launcher.definitionId) then
				launcher.definitionId = LauncherConfig.DefaultLauncherId
			end
			launcher.star = math.clamp(math.floor(tonumber(launcher.star) or 1), 1, RarityConfig.MaxStar)
			launcher.rarity = RarityConfig.GetByStar(launcher.star).id
			launcher.level = math.max(1, math.floor(tonumber(launcher.level) or 1))
			launcher.acquiredAt = tonumber(launcher.acquiredAt) or os.time()
			launcher.expiresAt = tonumber(launcher.expiresAt)
			if launcher.isTemporary == true or launcher.expiresAt ~= nil then
				launcher.isTemporary = true
			else
				launcher.isTemporary = nil
			end
		end
	end
	if type(data.EquippedLauncherInstanceId) ~= "string" or data.OwnedLaunchers[data.EquippedLauncherInstanceId] == nil then
		data.OwnedLaunchers.default_normal_launcher = data.OwnedLaunchers.default_normal_launcher or { definitionId = LauncherConfig.DefaultLauncherId, star = 1, rarity = "Common", level = 1, acquiredAt = os.time() }
		data.EquippedLauncherInstanceId = "default_normal_launcher"
	end
end

function PlayerDataService:_ensurePetData(data: { [string]: any })
	-- Lazy migration keeps existing profiles usable without a one-time data-store job.
	-- The legacy keys are removed after being aliased to the Pets schema.
	local legacyOwnedKey = "Owned" .. "Equipment"
	local legacyEquippedKey = "Equipped" .. "Equipment"
	if type(data.OwnedPets) ~= "table" and type(data[legacyOwnedKey]) == "table" then
		data.OwnedPets = data[legacyOwnedKey]
	end
	if type(data.EquippedPets) ~= "table" and type(data[legacyEquippedKey]) == "table" then
		data.EquippedPets = data[legacyEquippedKey]
	end
	data[legacyOwnedKey] = nil
	data[legacyEquippedKey] = nil

	data.Diamonds = math.max(0, math.floor(tonumber(data.Diamonds) or 0))
	if type(data.OwnedItems) ~= "table" then
		data.OwnedItems = {}
	end
	-- Remove legacy item IDs so stale inventories do not show unusable entries.
	data.OwnedItems.gacha_ticket = nil
	data.OwnedItems.shield_tonic = nil
	data.OwnedItems.regen_boost = nil
	if type(data.OwnedPets) ~= "table" then
		data.OwnedPets = {}
	end
	if type(data.EquippedPets) ~= "table" then
		data.EquippedPets = {}
	end

	-- Version 3 canonicalized the old Pet catalog. Version 4 replaces the Phoenix
	-- Pet identity Burn/Fire/GhostFlame with PlasmaBall; generic Burn status flags
	-- are unrelated and are not profile Pet identities.
	local previousMigrationVersion = tonumber(data.PetIdentityMigrationVersion) or 0
	local needsIdentityMigration = previousMigrationVersion < 3
	local needsPhoenixMigration = previousMigrationVersion < 4
	local needsHistoricalModelSwap = previousMigrationVersion < 1
	for instanceId, pet in pairs(data.OwnedPets) do
		if type(pet) == "table" then
			local legacyDefinitionId = if type(pet.definitionId) == "string" then pet.definitionId else nil
			if needsIdentityMigration then
				-- definitionId is the retired Pet catalog key. When it is absent,
				-- abilityId is already the ability identity and must not be interpreted
				-- as an old Pet ID (notably "Poison" is now the Snake AbilityID).
				local hasLegacyDefinitionId = type(pet.definitionId) == "string" and pet.definitionId ~= ""
				local rawAbilityId = if hasLegacyDefinitionId then pet.definitionId
					else if type(pet.abilityId) == "string" and pet.abilityId ~= "" then pet.abilityId else nil
				-- Some old profiles contain only the retired Pet key in abilityId. Resolve
				-- those only when they are not valid current AbilityIDs, except AbsorbShield:
				-- in schema v2 that key belonged to Elephant and now belongs to Unicorn.
				local isCurrentAbilityId = rawAbilityId ~= nil
					and PetsConfig.IsValidAbilityId(rawAbilityId)
					and rawAbilityId ~= "AbsorbShield"
				local shouldResolveLegacyPetId = hasLegacyDefinitionId or not isCurrentAbilityId
				if rawAbilityId and shouldResolveLegacyPetId and needsHistoricalModelSwap then
					if rawAbilityId == "Hydra" then
						rawAbilityId = "Dragon"
					elseif rawAbilityId == "Dragon" then
						rawAbilityId = "Hydra"
					end
				end
				if rawAbilityId then
					-- Exactly one translation: alias targets are already canonical AbilityIDs.
					local alias
					if hasLegacyDefinitionId then
						alias = HISTORICAL_PET_ID_ALIASES[rawAbilityId]
							or PetsConfig.LegacyPetDefinitionIdAliases[rawAbilityId]
							or ABILITY_ID_ALIASES[rawAbilityId]
					else
						alias = ABILITY_ID_ALIASES[rawAbilityId]
						if not alias and (not PetsConfig.IsValidAbilityId(rawAbilityId) or rawAbilityId == "AbsorbShield") then
							alias = HISTORICAL_PET_ID_ALIASES[rawAbilityId]
								or PetsConfig.LegacyPetDefinitionIdAliases[rawAbilityId]
						end
					end
					if type(alias) == "string" and alias ~= "" then
						rawAbilityId = alias
					end
				end
				pet.abilityId = rawAbilityId
			end
			if needsPhoenixMigration then
				local currentAbilityId = tostring(pet.abilityId or "")
				if currentAbilityId == "Burn"
					or currentAbilityId == "Fire"
					or currentAbilityId == "GhostFlame"
					or legacyDefinitionId == "Burn"
					or legacyDefinitionId == "Fire"
					or legacyDefinitionId == "GhostFlame" then
					pet.abilityId = "PlasmaBall"
				end
			end
			-- These fields are obsolete even on already-migrated profiles.
			pet.definitionId = nil
			pet.effectId = nil
		end
		if type(pet) == "table" and RETIRED_PET_IDS[pet.abilityId] then
			-- Remove content retired entirely from the Pet catalog.
			data.OwnedPets[instanceId] = nil
		elseif type(instanceId) ~= "string" or type(pet) ~= "table" or not PetsConfig.IsValidAbilityId(pet.abilityId) then
			data.OwnedPets[instanceId] = nil
		else
			pet.level = math.clamp(math.floor(tonumber(pet.level) or 1), 1, PetsConfig.MaxLevel)
			local definition = PetsConfig.GetByAbilityId(pet.abilityId)
			pet.rarity = (definition and definition.rarity) or tostring(pet.rarity or "Common")
			-- Legacy trial/timed Pet metadata is discarded: owned Pets are permanent.
			pet.isTemporary = nil
			pet.expiresAt = nil
			pet.remainingLifetimeEndsAt = nil
			pet.RemainingLifetimeEndsAt = nil
			pet.remainingLifetimeSeconds = nil
			pet.RemainingLifetimeSeconds = nil
			pet.remainingTime = nil
			pet.RemainingTime = nil
			pet.pity = nil
			pet.acquiredAt = tonumber(pet.acquiredAt) or os.time()
		end
	end
	data.PetIdentityMigrationVersion = PET_IDENTITY_MIGRATION_VERSION
	-- Do not mutate EquippedPets while iterating it: legacy and numeric keys can
	-- represent the same slot, and pairs() does not define an order. Numeric keys take
	-- precedence over numeric-string aliases and then legacy slot names.
	local legacySlotNames = { "Core", "Module" }
	local normalizedEquipped = {}
	for slot = 1, 2 do
		local candidateKeys = { slot, tostring(slot), legacySlotNames[slot] }
		for _, candidateKey in ipairs(candidateKeys) do
			local instanceId = data.EquippedPets[candidateKey]
			if type(instanceId) == "string" and data.OwnedPets[instanceId] ~= nil then
				normalizedEquipped[slot] = instanceId
				break
			end
		end
	end
	data.EquippedPets = normalizedEquipped
end

function PlayerDataService:_ensureProgress(data: { [string]: any })
	local progress = data.ProgressPoints
	if type(progress) ~= "table" then
		progress = {}
		data.ProgressPoints = progress
	end
	-- Player Level/EXP are round-scoped runtime state, not persistent profile progression.
	data.Level = nil
	data.Exp = nil
	data.Coin = math.max(0, math.floor(tonumber(data.Coin) or 0))
	progress.TotalPoints = tonumber(progress.TotalPoints) or 0
	progress.RoundPoints = tonumber(progress.RoundPoints) or 0
	progress.WeeklyPoints = tonumber(progress.WeeklyPoints) or 0
	progress.WeeklyResetAt = tonumber(progress.WeeklyResetAt) or currentMondayStamp(os.time())
	local monday = currentMondayStamp(os.time())
	if progress.WeeklyResetAt < monday then
		if progress.WeeklyPoints > 0 then
			progress.PendingWeeklyReward = {
				WeekStart = progress.WeeklyResetAt,
				WeekEnd = progress.WeeklyResetAt + (7 * 24 * 60 * 60),
				Points = progress.WeeklyPoints,
			}
		end
		progress.WeeklyPoints = 0
		progress.WeeklyResetAt = monday
	end
end

function PlayerDataService:_ensureQuestData(data: { [string]: any }, currentDay: number)
	local questState = data.QuestState
	if type(questState) ~= "table" then
		questState = {}
		data.QuestState = questState
	end

	local storedDayKey = tonumber(questState.DailyResetKey) or 0
	local schemaChanged = tonumber(questState.DailySchemaVersion) ~= DAILY_QUEST_SCHEMA_VERSION
	local dayChanged = currentDay > 0 and storedDayKey ~= currentDay
	if schemaChanged or dayChanged then
		-- Schema v2 changes each Step from one task to multiple sequential tasks.
		-- The old single-task progress cannot be mapped safely to partial Step quotas,
		-- so reset Daily metrics/progress once while preserving Weekly ProgressPoints.
		questState.Metrics = {}
		questState.Claimed = nil
		questState.DailyChain = buildDefaultDailyChain()
	end

	questState.DailySchemaVersion = DAILY_QUEST_SCHEMA_VERSION
	if currentDay > 0 then
		questState.DailyResetKey = currentDay
	elseif type(questState.DailyResetKey) ~= "number" then
		questState.DailyResetKey = storedDayKey
	end

	if type(questState.Metrics) ~= "table" then
		questState.Metrics = {}
	end
	questState.Claimed = nil
	if type(questState.DailyChain) ~= "table" then
		questState.DailyChain = buildDefaultDailyChain()
	end

	local chain = questState.DailyChain
	chain.Step = math.clamp(math.floor(tonumber(chain.Step) or 1), 1, MAX_DAILY_QUEST_STEPS)
	chain.CompletedSteps = math.clamp(math.floor(tonumber(chain.CompletedSteps) or 0), 0, MAX_DAILY_QUEST_STEPS)
	local currentStepConfig = QuestConfig.DailyQuestChain.Steps[chain.Step]
	local questsPerStep = math.max(1, math.floor(tonumber(currentStepConfig and currentStepConfig.QuestsPerStep) or 1))
	chain.CompletedQuests = math.clamp(math.floor(tonumber(chain.CompletedQuests) or 0), 0, MAX_DAILY_QUEST_COUNT)
	chain.CompletedQuestsInStep = math.clamp(math.floor(tonumber(chain.CompletedQuestsInStep) or 0), 0, questsPerStep)
	chain.NextQuestAt = math.max(0, math.floor(tonumber(chain.NextQuestAt) or 0))
	chain.CompletedForDay = chain.CompletedForDay == true or chain.CompletedSteps >= MAX_DAILY_QUEST_STEPS
	if type(chain.AssignedQuestIds) ~= "table" then
		chain.AssignedQuestIds = {}
	end
	if type(chain.ActiveQuest) ~= "table" then
		chain.ActiveQuest = nil
	end
end

function PlayerDataService:EnsureQuestData(player: Player, currentDay: number): { [string]: any }
	local data = self:UpdateData(player, function(existing)
		self:_ensureQuestData(existing, currentDay)
		return existing
	end)
	return data.QuestState
end

function PlayerDataService:IncrementQuestMetric(player: Player, metricName: string, amount: number): number
	local add = math.max(0, tonumber(amount) or 0)
	local updated = self:UpdateData(player, function(data)
		self:_ensureQuestData(data, currentDailyDayKey(os.time()))
		local metrics = data.QuestState.Metrics
		metrics[metricName] = math.max(0, tonumber(metrics[metricName]) or 0) + add
		return data
	end)
	return updated.QuestState.Metrics[metricName]
end

function PlayerDataService:SetDailyQuestAssignment(player: Player, assignment: { [string]: any }, expectedNextQuestAt: number): boolean
	if type(assignment) ~= "table" or type(assignment.AssignmentId) ~= "string" or type(assignment.QuestId) ~= "string" then
		return false
	end

	local committed = false
	self:UpdateData(player, function(data)
		self:_ensureQuestData(data, currentDailyDayKey(os.time()))
		local chain = data.QuestState.DailyChain
		if chain.CompletedForDay == true or chain.ActiveQuest ~= nil then
			return data
		end
		if (tonumber(chain.NextQuestAt) or 0) ~= math.max(0, math.floor(expectedNextQuestAt)) then
			return data
		end
		if (tonumber(chain.NextQuestAt) or 0) > os.time() then
			return data
		end

		local stepIndex = math.floor(tonumber(assignment.Step) or 0)
		local currentStep = math.clamp(math.floor(tonumber(chain.Step) or 1), 1, MAX_DAILY_QUEST_STEPS)
		local stepConfig = QuestConfig.DailyQuestChain.Steps[currentStep]
		local questsPerStep = math.max(1, math.floor(tonumber(stepConfig and stepConfig.QuestsPerStep) or 1))
		local expectedQuestNumber = math.clamp(math.floor(tonumber(chain.CompletedQuestsInStep) or 0) + 1, 1, questsPerStep)
		local assignmentQuestNumber = math.floor(tonumber(assignment.QuestNumber) or 0)
		local assignmentQuestCount = math.floor(tonumber(assignment.QuestCount) or 0)
		if stepIndex ~= currentStep or assignmentQuestNumber ~= expectedQuestNumber
			or assignmentQuestCount ~= questsPerStep then
			return data
		end

		local configuredTask = false
		for _, quest in ipairs(stepConfig and stepConfig.QuestPool or {}) do
			if type(quest) == "table" and quest.Id == assignment.QuestId
				and quest.Type == assignment.Type and quest.MetricKey == assignment.MetricKey then
				configuredTask = true
				break
			end
		end
		if not configuredTask then
			return data
		end

		-- Capture the baseline inside the same data mutation that commits the
		-- assignment, so a metric event cannot slip between selection and issue.
		if type(data.QuestState.Metrics) ~= "table" then
			data.QuestState.Metrics = {}
		end
		assignment.Baseline = math.max(0, tonumber(data.QuestState.Metrics[assignment.MetricKey]) or 0)
		chain.ActiveQuest = assignment
		chain.NextQuestAt = 0
		chain.Step = math.clamp(math.floor(tonumber(assignment.Step) or chain.Step), 1, MAX_DAILY_QUEST_STEPS)
		chain.CompletedSteps = math.min(chain.CompletedSteps, chain.Step - 1)
		chain.CompletedQuestsInStep = math.clamp(math.floor(tonumber(assignment.QuestNumber) or 1) - 1, 0, math.max(1, math.floor(tonumber(assignment.QuestCount) or 1)))
		chain.AssignedQuestIds[assignment.QuestId] = true
		committed = true
		return data
	end)
	return committed
end

-- Clears a retired assignment without consuming a daily step or applying Skip cooldown.
-- Used when the configured quest pool changes and an old saved task can no longer progress.
function PlayerDataService:ClearDailyQuestAssignment(player: Player, expectedAssignmentId: string): boolean
	if type(expectedAssignmentId) ~= "string" or expectedAssignmentId == "" then
		return false
	end

	local cleared = false
	self:UpdateData(player, function(data)
		self:_ensureQuestData(data, currentDailyDayKey(os.time()))
		local chain = data.QuestState.DailyChain
		local active = chain.ActiveQuest
		if type(active) == "table" and active.AssignmentId == expectedAssignmentId then
			chain.ActiveQuest = nil
			chain.NextQuestAt = 0
			cleared = true
		end
		return data
	end)
	return cleared
end

function PlayerDataService:SkipDailyQuest(player: Player, expectedAssignmentId: string, nextQuestAt: number): (boolean, string?)
	local userId = player.UserId
	if self._dailyQuestLocks[userId] then
		return false, "RequestPending"
	end
	self._dailyQuestLocks[userId] = true

	local committed = false
	local failureReason = "StaleQuest"
	local updateOk, updateError = pcall(function()
		self:UpdateData(player, function(data)
			self:_ensureQuestData(data, currentDailyDayKey(os.time()))
			local chain = data.QuestState.DailyChain
			local active = chain.ActiveQuest
			if chain.CompletedForDay == true or type(active) ~= "table" or active.AssignmentId ~= expectedAssignmentId then
				failureReason = "StaleQuest"
				return data
			end
	
			local metrics = data.QuestState.Metrics
			local current = math.max(0, tonumber(metrics[active.MetricKey]) or 0)
			local baseline = math.max(0, tonumber(active.Baseline) or 0)
			local target = math.max(1, tonumber(active.Target) or 1)
			if current - baseline >= target then
				failureReason = "AlreadyReady"
				return data
			end
	
			chain.ActiveQuest = nil
			chain.NextQuestAt = math.max(os.time() + 1, math.floor(nextQuestAt))
			committed = true
			failureReason = nil
			return data
		end)
	
	end)

	self._dailyQuestLocks[userId] = nil
	if not updateOk then
		warn(string.format("[PlayerDataService] SkipDailyQuest update failed for userId=%d: %s", userId, tostring(updateError)))
		return false, "DataUpdateFailed"
	end
	return committed, failureReason
end

function PlayerDataService:CommitDailyQuestClaim(
	player: Player,
	expectedAssignmentId: string,
	expectedQuestId: string,
	reward: any,
	nextAssignment: { [string]: any }?,
	maxDailySteps: number
): (boolean, string?)
	local userId = player.UserId
	if self._dailyQuestLocks[userId] then
		return false, "RequestPending"
	end
	self._dailyQuestLocks[userId] = true

	local committed = false
	local failureReason = "StaleQuest"
	local safeReward = if type(reward) == "table" then reward else {}
	local updateOk, updateError = pcall(function()
		self:UpdateData(player, function(data)
			self:_ensureQuestData(data, currentDailyDayKey(os.time()))
			self:_ensurePetData(data)
			local chain = data.QuestState.DailyChain
			local active = chain.ActiveQuest
			if type(active) ~= "table" or active.AssignmentId ~= expectedAssignmentId or active.QuestId ~= expectedQuestId then
				failureReason = "StaleQuest"
				return data
			end
			if chain.CompletedForDay == true then
				failureReason = "AlreadyCompleted"
				return data
			end
	
			local metrics = data.QuestState.Metrics
			local current = math.max(0, tonumber(metrics[active.MetricKey]) or 0)
			local baseline = math.max(0, tonumber(active.Baseline) or 0)
			local target = math.max(1, tonumber(active.Target) or 1)
			if current - baseline < target then
				failureReason = "NotReady"
				return data
			end
	
			local activeStep = math.clamp(math.floor(tonumber(active.Step) or chain.Step or 1), 1, maxDailySteps)
			local activeStepConfig = QuestConfig.DailyQuestChain.Steps[activeStep]
			local questsPerStep = math.max(1, math.floor(tonumber(activeStepConfig and activeStepConfig.QuestsPerStep) or 1))
			local completedInStep = math.clamp(
				math.floor(tonumber(chain.CompletedQuestsInStep) or (math.floor(tonumber(active.QuestNumber) or 1) - 1)),
				0,
				questsPerStep
			)
			local completedAfterClaimInStep = completedInStep + 1
			local nextStep = activeStep
			local nextQuestNumber = completedAfterClaimInStep + 1
			if completedAfterClaimInStep >= questsPerStep then
				nextStep += 1
				nextQuestNumber = 1
			end

			if nextStep <= maxDailySteps and (type(nextAssignment) ~= "table"
				or type(nextAssignment.AssignmentId) ~= "string"
				or math.floor(tonumber(nextAssignment.Step) or 0) ~= nextStep
				or math.floor(tonumber(nextAssignment.QuestNumber) or 0) ~= nextQuestNumber) then
				failureReason = "NextQuestUnavailable"
				return data
			end

			chain.CompletedQuests = math.min(
				math.max(0, math.floor(tonumber(chain.CompletedQuests) or 0)) + 1,
				MAX_DAILY_QUEST_COUNT
			)
			if nextStep > maxDailySteps then
				chain.CompletedSteps = maxDailySteps
				chain.Step = maxDailySteps
				chain.CompletedQuestsInStep = questsPerStep
				chain.ActiveQuest = nil
				chain.NextQuestAt = 0
				chain.CompletedForDay = true
			else
				nextAssignment.Baseline = math.max(0, tonumber(metrics[nextAssignment.MetricKey]) or 0)
				chain.CompletedSteps = math.max(0, nextStep - 1)
				chain.Step = nextStep
				chain.CompletedQuestsInStep = math.max(0, nextQuestNumber - 1)
				chain.ActiveQuest = nextAssignment
				chain.NextQuestAt = 0
				chain.CompletedForDay = false
				chain.AssignedQuestIds[nextAssignment.QuestId] = true
			end
	
			local diamonds = math.max(0, math.floor(tonumber(safeReward.Diamonds or safeReward.diamonds) or 0))
			data.Diamonds = math.max(0, math.floor(tonumber(data.Diamonds) or 0)) + diamonds
			if type(data.OwnedItems) ~= "table" then
				data.OwnedItems = {}
			end
			for _, itemReward in ipairs(safeReward.Items or safeReward.items or {}) do
				local itemId = tostring(itemReward.Id or itemReward.ItemId or itemReward.id or "")
				if itemId ~= "" then
					local quantity = math.max(1, math.floor(tonumber(itemReward.Quantity or itemReward.Amount or itemReward.quantity) or 1))
					data.OwnedItems[itemId] = math.max(0, math.floor(tonumber(data.OwnedItems[itemId]) or 0)) + quantity
				end
			end
	
			committed = true
			failureReason = nil
			return data
		end)
	
	end)

	self._dailyQuestLocks[userId] = nil
	if not updateOk then
		warn(string.format("[PlayerDataService] CommitDailyQuestClaim update failed for userId=%d: %s", userId, tostring(updateError)))
		return false, "DataUpdateFailed"
	end
	if not committed then
		return false, failureReason
	end

	if self._context.EventBus then
		self._context.EventBus:Fire("PlayerRewardGranted", player, safeReward, "DailyQuestClaim")
	end
	local stateService = self._context.Services and self._context.Services.PlayerStateService
	if stateService and typeof(stateService.RecalculateDerivedStats) == "function" then
		stateService:RecalculateDerivedStats(player, false)
	end
	return true, nil
end

function PlayerDataService:GrantReward(player: Player, reward: any, reason: string?)
	self:UpdateData(player, function(data)
		self:_ensurePetData(data)
		local diamonds = tonumber(reward.Diamonds or reward.diamonds) or 0
		data.Diamonds += math.max(0, math.floor(diamonds))
		for _, itemReward in ipairs(reward.Items or reward.items or {}) do
			local itemId = tostring(itemReward.Id or itemReward.ItemId or itemReward.id or "")
			if itemId ~= "" then
				local quantity = math.max(1, math.floor(tonumber(itemReward.Quantity or itemReward.Amount or itemReward.quantity) or 1))
				data.OwnedItems[itemId] = math.max(0, math.floor(tonumber(data.OwnedItems[itemId]) or 0)) + quantity
			end
		end
		return data
	end)
	if self._context.EventBus then
		self._context.EventBus:Fire("PlayerRewardGranted", player, reward, reason)
	end

	-- Shop purchases already emit ShopPurchaseResult, which plays the same
	-- success cue. Avoid sending a second RewardReceived cue for those paths.
	local reasonText = tostring(reason or "")
	local hasPurchaseFeedback = reason == "ShopPurchaseDiamonds" or reason == "ShopPurchaseItem"
		or string.sub(reasonText, 1, 11) == "QuestClaim:"
	local feedbackRemote = self._context.Remotes and self._context.Remotes:FindFirstChild(RemoteContracts.Names.GameplayFeedback)
	if not hasPurchaseFeedback and feedbackRemote and feedbackRemote:IsA("RemoteEvent") then
		feedbackRemote:FireClient(player, {
			EventType = "RewardReceived",
			Payload = { Reward = reward, Reason = reason },
		})
	end
end

function PlayerDataService:CommitDailyLoginClaim(
	player: Player,
	expectedCycleId: number,
	expectedDay: number,
	todayDayKey: number,
	reward: any,
	nextCycleBundleIds: { string }?
): (boolean, string?, any?)
	if typeof(expectedCycleId) ~= "number" or expectedCycleId < 1
		or typeof(expectedDay) ~= "number" or expectedDay % 1 ~= 0 or expectedDay < 1 or expectedDay > 7
		or typeof(todayDayKey) ~= "number" or todayDayKey % 1 ~= 0 or todayDayKey < 20000101
		or type(reward) ~= "table" then
		return false, "InvalidReward", nil
	end
	if self._dailyLoginLocks[player] then
		return false, "ClaimInProgress", nil
	end
	self._dailyLoginLocks[player] = true

	local function finish(success: boolean, reason: string?, grant: any?)
		self._dailyLoginLocks[player] = nil
		return success, reason, grant
	end

	local normalizedReward: any = nil
	local petRecord: any = nil
	local petInstanceId: string? = nil
	if reward.Kind == "Diamonds" then
		local amount = math.floor(tonumber(reward.Amount) or 0)
		if amount < 1 or amount > 1000000 then
			return finish(false, "InvalidDiamondsReward", nil)
		end
		normalizedReward = { Kind = "Diamonds", Amount = amount }
	elseif reward.Kind == "Item" then
		local itemId = tostring(reward.ItemId or "")
		local quantity = math.floor(tonumber(reward.Quantity) or 0)
		if itemId == "" or not ItemConfig.GetById(itemId) or quantity < 1 or quantity > 999 then
			return finish(false, "InvalidItemReward", nil)
		end
		normalizedReward = { Kind = "Item", ItemId = itemId, Quantity = quantity }
	elseif reward.Kind == "Pet" then
		local abilityId = tostring(reward.AbilityId or "")
		local definition = PetsConfig.GetByAbilityId(abilityId)
		if not definition then
			return finish(false, "InvalidPetReward", nil)
		end
		petInstanceId = HttpService:GenerateGUID(false)
		petRecord = {
			abilityId = abilityId,
			level = 1,
			rarity = definition.rarity,
			acquiredAt = os.time(),
		}
		normalizedReward = {
			Kind = "Pet",
			AbilityId = abilityId,
			InstanceId = petInstanceId,
			Rarity = definition.rarity,
		}
	else
		return finish(false, "UnsupportedRewardKind", nil)
	end

	if expectedDay == 7 and (type(nextCycleBundleIds) ~= "table" or #nextCycleBundleIds ~= 6) then
		return finish(false, "InvalidNextCycle", nil)
	end

	local committed = false
	local failureReason = "ProfileUnavailable"
	local safeReward: any = nil
	local ok, updateError = pcall(function()
		self:UpdateData(player, function(data)
			self:_ensureDailyLoginState(data)
			local state = data.DailyLoginState
			if tonumber(state.CycleId) ~= math.floor(expectedCycleId) then
				failureReason = "StaleCycle"
				return data
			end
			if tonumber(state.CurrentDay) ~= expectedDay then
				failureReason = "NotCurrentDay"
				return data
			end
			if (tonumber(state.LastClaimDayKey) or 0) >= todayDayKey then
				failureReason = "AlreadyClaimedToday"
				return data
			end

			if normalizedReward.Kind == "Diamonds" then
				data.Diamonds = math.max(0, math.floor(tonumber(data.Diamonds) or 0)) + normalizedReward.Amount
			elseif normalizedReward.Kind == "Item" then
				if type(data.OwnedItems) ~= "table" then
					data.OwnedItems = {}
				end
				data.OwnedItems[normalizedReward.ItemId] =
					math.max(0, math.floor(tonumber(data.OwnedItems[normalizedReward.ItemId]) or 0)) + normalizedReward.Quantity
			elseif normalizedReward.Kind == "Pet" then
				self:_ensurePetData(data)
				data.OwnedPets[petInstanceId :: string] = petRecord
			end

			state.LastClaimDayKey = todayDayKey
			if expectedDay == 7 then
				state.CycleId += 1
				state.CurrentDay = 1
				state.SelectedBundleIds = table.clone(nextCycleBundleIds)
			else
				state.CurrentDay = expectedDay + 1
			end

			safeReward = normalizedReward
			committed = true
			failureReason = ""
			return data
		end)
	end)
	if not ok then
		warn(string.format("[PlayerDataService] Daily Login commit failed for userId=%d: %s", player.UserId, tostring(updateError)))
		return finish(false, "DataUpdateFailed", nil)
	end
	if not committed then
		return finish(false, failureReason, nil)
	end
	-- The profile transaction has committed. Release its lock before non-transactional
	-- UI/event/persistence side effects so a failed notification cannot block future claims.
	self._dailyLoginLocks[player] = nil

	-- The profile transaction has committed. Keep UI/events/persistence as guarded
	-- side effects so one failing listener cannot turn a successful claim into a
	-- client-visible failure or leave the claim lock held.
	local function runSideEffect(label: string, callback: () -> ())
		local sideEffectOk, sideEffectError = pcall(callback)
		if not sideEffectOk then
			warn(string.format("[PlayerDataService] Daily Login side effect '%s' failed for userId=%d: %s", label, player.UserId, tostring(sideEffectError)))
		end
	end

	local services = self._context.Services or {}
	local stateService = services.PlayerStateService
	local itemService = services.ItemService
	local profile = self:GetData(player)
	if stateService and typeof(stateService.SyncPetFromData) == "function" and normalizedReward.Kind == "Pet" then
		runSideEffect("SyncPetFromData", function()
			stateService:SyncPetFromData(player)
		end)
	end
	if itemService and typeof(itemService.PublishInventory) == "function" then
		runSideEffect("PublishInventory", function()
			itemService:PublishInventory(player)
		end)
	end
	local runtimeState = stateService and typeof(stateService.GetState) == "function" and stateService:GetState(player) or nil
	if runtimeState and profile then
		runtimeState.Diamonds = math.max(0, math.floor(tonumber(profile.Diamonds) or 0))
		runtimeState.OwnedItems = profile.OwnedItems or {}
		runtimeState.HpPotions = math.max(0, math.floor(tonumber(runtimeState.OwnedItems.hp_potion) or 0))
		if typeof(stateService.PublishState) == "function" then
			runSideEffect("PublishState", function()
				stateService:PublishState(player)
			end)
		end
	end

	if self._context.EventBus then
		runSideEffect("PlayerRewardGranted", function()
			self._context.EventBus:Fire("PlayerRewardGranted", player, safeReward, "DailyLoginClaim")
		end)
	end
	local feedbackRemote = self._context.Remotes and self._context.Remotes:FindFirstChild(RemoteContracts.Names.GameplayFeedback)
	if feedbackRemote and feedbackRemote:IsA("RemoteEvent") then
		runSideEffect("GameplayFeedback", function()
			feedbackRemote:FireClient(player, {
				EventType = "RewardReceived",
				Payload = { Reward = safeReward, Reason = "DailyLoginClaim" },
			})
		end)
	end

	local saved = false
	runSideEffect("SavePlayer", function()
		saved = self:SavePlayer(player)
	end)
	if not saved then
		warn(string.format("[PlayerDataService] Daily Login profile save returned false for userId=%d.", player.UserId))
	end
	return finish(true, nil, safeReward)
end

function PlayerDataService:CommitOnlineRewardClaim(player: Player, expectedCycleId: number, rewardId: string, reward: any): (boolean, string?)
	if typeof(expectedCycleId) ~= "number" or expectedCycleId < 1
		or type(rewardId) ~= "string" or rewardId == "" or type(reward) ~= "table" then
		return false, "InvalidReward"
	end

	local safeDiamonds = math.clamp(math.floor(tonumber(reward.Diamonds or reward.diamonds) or 0), 0, 1000000)
	local normalizedItems = {}
	for _, entry in ipairs(reward.Items or reward.items or {}) do
		if type(entry) ~= "table" then
			return false, "InvalidItem"
		end
		local itemId = tostring(entry.Id or entry.ItemId or entry.id or "")
		local quantity = math.clamp(math.floor(tonumber(entry.Quantity or entry.Amount or entry.quantity) or 0), 1, 999)
		if itemId == "" or not ItemConfig.GetById(itemId) then
			return false, "InvalidItem"
		end
		table.insert(normalizedItems, { Id = itemId, Quantity = quantity })
	end
	if safeDiamonds <= 0 and #normalizedItems == 0 then
		return false, "EmptyReward"
	end

	local committed = false
	local failureReason = "ProfileUnavailable"
	local safeReward = {
		Diamonds = safeDiamonds,
		Items = normalizedItems,
	}
	self:UpdateData(player, function(data)
		local state = data.OnlineRewardState
		if type(state) ~= "table" or tonumber(state.CycleId) ~= math.floor(expectedCycleId) then
			failureReason = "StaleCycle"
			return data
		end
		if type(state.ClaimedSlots) ~= "table" then
			state.ClaimedSlots = {}
		end
		if state.ClaimedSlots[rewardId] == true then
			failureReason = "AlreadyClaimed"
			return data
		end

		data.Diamonds = math.max(0, math.floor(tonumber(data.Diamonds) or 0)) + safeDiamonds
		if type(data.OwnedItems) ~= "table" then
			data.OwnedItems = {}
		end
		for _, item in ipairs(normalizedItems) do
			data.OwnedItems[item.Id] = math.max(0, math.floor(tonumber(data.OwnedItems[item.Id]) or 0)) + item.Quantity
		end
		state.ClaimedSlots[rewardId] = true
		committed = true
		failureReason = ""
		return data
	end)

	if not committed then
		return false, failureReason
	end

	-- Refresh the authoritative HUD and inventory after the profile transaction.
	local services = self._context.Services or {}
	local stateService = services.PlayerStateService
	if stateService and typeof(stateService.RecalculateDerivedStats) == "function" then
		stateService:RecalculateDerivedStats(player, false)
	end
	local itemService = services.ItemService
	if itemService and typeof(itemService.PublishInventory) == "function" then
		itemService:PublishInventory(player)
	elseif stateService and typeof(stateService.GetState) == "function" then
		local state = stateService:GetState(player)
		local data = self:GetData(player)
		if state and data then
			state.Diamonds = tonumber(data.Diamonds) or 0
			state.OwnedItems = data.OwnedItems or {}
			state.HpPotions = math.max(0, math.floor(tonumber(state.OwnedItems.hp_potion) or 0))
			stateService:PublishState(player)
		end
	end

	if self._context.EventBus then
		self._context.EventBus:Fire("PlayerRewardGranted", player, safeReward, "OnlineRewardClaim")
	end
	local feedbackRemote = self._context.Remotes and self._context.Remotes:FindFirstChild(RemoteContracts.Names.GameplayFeedback)
	if feedbackRemote and feedbackRemote:IsA("RemoteEvent") then
		feedbackRemote:FireClient(player, {
			EventType = "RewardReceived",
			Payload = { Reward = safeReward, Reason = "OnlineRewardClaim" },
		})
	end
	return true, nil
end

function PlayerDataService:GetDiamonds(player: Player): number
	local data = self:GetData(player)
	self:_ensurePetData(data)
	return data.Diamonds
end

function PlayerDataService:SpendDiamonds(player: Player, amount: number, reason: string?): boolean
	local cost = math.max(0, math.floor(tonumber(amount) or 0))
	local spent = false
	self:UpdateData(player, function(data)
		self:_ensurePetData(data)
		if data.Diamonds >= cost then
			data.Diamonds -= cost
			spent = true
		end
		return data
	end)
	if spent and self._context.EventBus then
		self._context.EventBus:Fire("DiamondsSpent", player, cost, reason)
	end
	return spent
end


-- Upgrades are committed as one in-memory mutation followed by persistence. A
-- failed save refunds this transaction's diamond deduction and level increase.
function PlayerDataService:CommitPetUpgrade(player: Player, instanceId: string, expectedLevel: number): (boolean, string?, any?)
	if type(instanceId) ~= "string" or instanceId == "" then return false, "InvalidInstanceId", nil end
	if self._petUpgradeLocks[player] then return false, "UpgradeInProgress", nil end
	self._petUpgradeLocks[player] = true
	local expected = math.floor(tonumber(expectedLevel) or 0)
	local resultPet = nil
	local failure = nil
	local cost = 0
	self:UpdateData(player, function(data)
		self:_ensurePetData(data)
		local pet = data.OwnedPets[instanceId]
		if type(pet) ~= "table" then failure = "NotOwned"; return data end
		local currentLevel = PetsUpgradeConfig.NormalizeLevel(tonumber(pet.level) or 1)
		pet.level = currentLevel
		if expected ~= currentLevel then failure = "StaleLevel"; return data end
		if currentLevel >= PetsUpgradeConfig.MaxLevel then failure = "MaxLevel"; return data end
		local definition = PetsConfig.GetByAbilityId(tostring(pet.abilityId or ""))
		if not definition then failure = "InvalidPetDefinition"; return data end
		cost = PetsUpgradeConfig.GetUpgradeCost(currentLevel, definition.rarity)
		if data.Diamonds < cost then failure = "InsufficientDiamonds"; return data end
		data.Diamonds -= cost
		pet.level = currentLevel + 1
		resultPet = pet
		return data
	end)
	if failure then
		self._petUpgradeLocks[player] = nil
		return false, failure, nil
	end
	local saveCallOk, saveOk = pcall(function()
		return self:SavePlayer(player)
	end)
	if not saveCallOk or not saveOk then
		-- Refund only this transaction's changes so unrelated state changes that
		-- happened while persistence yielded are not overwritten.
		self:UpdateData(player, function(data)
			local pet = data.OwnedPets[instanceId]
			if type(pet) == "table" and pet.level == expected + 1 then
				pet.level = expected
				data.Diamonds += cost
			end
			return data
		end)
		self._petUpgradeLocks[player] = nil
		return false, "SaveFailed", nil
	end
	self._petUpgradeLocks[player] = nil
	if self._context.EventBus then
		self._context.EventBus:Fire("DiamondsSpent", player, cost, "PetUpgrade")
	end
	return true, nil, resultPet
end

function PlayerDataService:GetOwnedPets(player: Player): { [string]: any }
	local data = self:GetData(player)
	self:_ensurePetData(data)
	return data.OwnedPets
end

function PlayerDataService:GetEquippedPets(player: Player): { [string]: any }
	local data = self:GetData(player)
	self:_ensurePetData(data)
	return data.EquippedPets
end

function PlayerDataService:ConsumePendingWeeklyReward(player: Player): any?
	local consumed = nil
	self:UpdateData(player, function(data)
		self:_ensureProgress(data)
		local progress = data.ProgressPoints
		local pending = progress.PendingWeeklyReward
		if type(pending) == "table" and (tonumber(pending.WeekStart) or 0) > (tonumber(progress.LastWeeklyRewardAt) or 0) then
			consumed = pending
			progress.LastWeeklyRewardAt = pending.WeekStart
			progress.PendingWeeklyReward = nil
		end
		return data
	end)
	return consumed
end

function PlayerDataService:AddRoundProgressPoints(player: Player, amount: number): number
	local add = math.max(0, math.floor(amount))
	local updated = self:UpdateData(player, function(data)
		self:_ensureProgress(data)
		local progress = data.ProgressPoints
		progress.RoundPoints += add
		return data
	end)
	local roundPoints = updated.ProgressPoints.RoundPoints
	if self._context.EventBus then
		self._context.EventBus:Fire("ProgressPointsChanged", player, updated.ProgressPoints.TotalPoints, updated.ProgressPoints.WeeklyPoints, roundPoints)
	end
	return roundPoints
end

function PlayerDataService:ResetRoundProgressPoints(player: Player)
	self:UpdateData(player, function(data)
		self:_ensureProgress(data)
		data.ProgressPoints.RoundPoints = 0
		return data
	end)
	if self._context.EventBus then
		self._context.EventBus:Fire("ProgressPointsChanged", player, self:GetProgressPoints(player))
	end
end

function PlayerDataService:AddCoins(player: Player, amount: number): number
	local add = math.max(0, math.floor(amount))
	local updated = self:UpdateData(player, function(data)
		self:_ensureProgress(data)
		data.Coin += add
		return data
	end)
	return updated.Coin
end

function PlayerDataService:AddProgressPoints(player: Player, amount: number): (number, number)
	local add = math.max(0, math.floor(amount))
	local updated = self:UpdateData(player, function(data)
		self:_ensureProgress(data)
		local progress = data.ProgressPoints
		progress.TotalPoints += add
		progress.WeeklyPoints += add
		return data
	end)
	local progress = updated.ProgressPoints
	if self._context.EventBus then
		self._context.EventBus:Fire("ProgressPointsChanged", player, progress.TotalPoints, progress.WeeklyPoints)
	end
	return progress.TotalPoints, progress.WeeklyPoints
end

function PlayerDataService:GetProgressPoints(player: Player): (number, number)
	local data = self:GetData(player)
	self:_ensureProgress(data)
	return data.ProgressPoints.TotalPoints, data.ProgressPoints.WeeklyPoints
end

function PlayerDataService:GetProvider(): any
	return self._provider
end

function PlayerDataService:GetRoundProgressPoints(player: Player): number
	local data = self:GetData(player)
	self:_ensureProgress(data)
	return data.ProgressPoints.RoundPoints
end

function PlayerDataService:GrantLauncher(player: Player, definitionId: string, instanceId: string?, options: { isTemporary: boolean?, durationSeconds: number?, expiresAt: number? }?): (boolean, string?)
	if not LauncherConfig.GetById(definitionId) then return false, "InvalidLauncher" end
	local id = instanceId or (definitionId .. "_" .. HttpService:GenerateGUID(false))
	local expiresAt = options and (tonumber(options.expiresAt) or (options.durationSeconds and (os.time() + math.max(1, math.floor(options.durationSeconds))))) or nil
	local isTemporary = options ~= nil and options.isTemporary == true or expiresAt ~= nil
	self:UpdateData(player, function(data)
		self:_ensureLauncherData(data)
		if data.OwnedLaunchers[id] == nil then
			data.OwnedLaunchers[id] = {
				definitionId = definitionId,
				star = 1,
				rarity = "Common",
				level = 1,
				acquiredAt = os.time(),
				isTemporary = if isTemporary then true else nil,
				expiresAt = expiresAt,
			}
		end
		return data
	end)
	return true, id
end

function PlayerDataService:GrantTemporaryLauncher(player: Player, definitionId: string, durationSeconds: number, instanceId: string?): (boolean, string?)
	local duration = math.max(1, math.floor(tonumber(durationSeconds) or 1))
	return self:GrantLauncher(player, definitionId, instanceId, { isTemporary = true, durationSeconds = duration })
end

-- Purchases one Pet and deducts Diamonds in the same provider mutation.
-- The caller must resolve the price from a server-owned catalog.
-- Sells one duplicate Pet instance. The final owned copy of an AbilityID is protected.
-- Ownership removal and Diamond credit happen in one authoritative profile mutation.
function PlayerDataService:SellPet(player: Player, instanceId: string): (boolean, string?, number?, string?)
	if type(instanceId) ~= "string" or instanceId == "" then
		return false, "InvalidInstanceId", 0, nil
	end

	local failure: string? = nil
	local salePrice = 0
	local soldAbilityId: string? = nil
	self:UpdateData(player, function(data)
		self:_ensurePetData(data)
		local pet = data.OwnedPets[instanceId]
		if type(pet) ~= "table" then
			failure = "NotOwned"
			return data
		end

		local abilityId = tostring(pet.abilityId or "")
		local definition = PetsConfig.GetByAbilityId(abilityId)
		if not definition then
			failure = "InvalidPet"
			return data
		end
		for _, equippedInstanceId in pairs(data.EquippedPets) do
			if equippedInstanceId == instanceId then
				failure = "Equipped"
				return data
			end
		end

		local duplicateCount = 0
		for ownedInstanceId, ownedPet in pairs(data.OwnedPets) do
			if ownedInstanceId ~= instanceId
				and type(ownedPet) == "table"
				and tostring(ownedPet.abilityId or "") == abilityId then
				duplicateCount += 1
			end
		end
		if duplicateCount == 0 then
			failure = "LastCopy"
			return data
		end

		local purchasePrice = PurchasePetConfig.GetPrice(abilityId)
		if type(purchasePrice) ~= "number" then
			failure = "MissingSalePrice"
			return data
		end
		salePrice = math.max(1, math.floor(purchasePrice * 0.5))
		soldAbilityId = abilityId
		data.OwnedPets[instanceId] = nil
		data.Diamonds = math.max(0, math.floor(tonumber(data.Diamonds) or 0)) + salePrice
		return data
	end)

	if failure then
		return false, failure, 0, nil
	end
	if self._context.EventBus then
		self._context.EventBus:Fire("PetSold", player, soldAbilityId, instanceId, salePrice)
		self._context.EventBus:Fire("DiamondsEarned", player, salePrice, "PetSale")
	end
	return true, nil, salePrice, soldAbilityId
end

function PlayerDataService:PurchasePet(player: Player, abilityId: string, price: number): (boolean, string?, string?)
	local definition = PetsConfig.GetByAbilityId(abilityId)
	if not definition then return false, "InvalidPet", nil end

	local cost = math.max(0, math.floor(tonumber(price) or 0))
	local instanceId = "shop_pet_" .. HttpService:GenerateGUID(false)
	local failure: string? = nil

	self:UpdateData(player, function(data)
		self:_ensurePetData(data)
		if data.Diamonds < cost then
			failure = "InsufficientDiamonds"
			return data
		end

		data.Diamonds -= cost
		data.OwnedPets[instanceId] = {
			abilityId = abilityId,
			level = 1,
			rarity = definition.rarity,
			acquiredAt = os.time(),
		}
		return data
	end)

	if failure then return false, failure, nil end
	if self._context.EventBus then
		self._context.EventBus:Fire("DiamondsSpent", player, cost, "ShopPurchasePet")
		self._context.EventBus:Fire("PetPurchased", player, abilityId, instanceId)
	end
	return true, nil, instanceId
end

function PlayerDataService:EquipLauncher(player: Player, instanceId: string): (boolean, string?)
	local equipped = false
	self:UpdateData(player, function(data)
		self:_ensureLauncherData(data)
		if data.OwnedLaunchers[instanceId] then data.EquippedLauncherInstanceId = instanceId; equipped = true end
		return data
	end)
	return equipped, if equipped then nil else "NotOwned"
end


-- Combines exactly three compatible, permanent, unequipped Launcher instances.
-- Ownership removal and result creation happen inside one authoritative data mutation.
function PlayerDataService:CombineLaunchers(player: Player, instanceIds: { string }): (boolean, string?, { [string]: any }?)
	if type(instanceIds) ~= "table" or #instanceIds ~= 3 then
		return false, "InvalidRequest", nil
	end

	local seen = {}
	for index = 1, 3 do
		local instanceId = instanceIds[index]
		if typeof(instanceId) ~= "string" or instanceId == "" or #instanceId > 128 or seen[instanceId] then
			return false, "InvalidRequest", nil
		end
		seen[instanceId] = true
	end

	local failure: string? = nil
	local result: { [string]: any }? = nil
	local resultInstanceId = "launcher_" .. HttpService:GenerateGUID(false)

	self:UpdateData(player, function(data)
		self:_ensureLauncherData(data)

		local selected = {}
		local firstLauncher: { [string]: any }? = nil
		local highestLevel = 1

		for index = 1, 3 do
			local instanceId = instanceIds[index]
			local launcher = data.OwnedLaunchers[instanceId]
			if type(launcher) ~= "table" then
				failure = "NotOwned"
				return data
			end
			if instanceId == "default_normal_launcher" then
				failure = "ProtectedLauncher"
				return data
			end
			if data.EquippedLauncherInstanceId == instanceId then
				failure = "Equipped"
				return data
			end
			local expiresAt = tonumber(launcher.expiresAt)
			if expiresAt ~= nil and expiresAt <= os.time() then
				failure = "Expired"
				return data
			end
			if launcher.isTemporary == true or expiresAt ~= nil then
				failure = "TemporaryLauncher"
				return data
			end

			if not firstLauncher then
				firstLauncher = launcher
			else
				if launcher.definitionId ~= firstLauncher.definitionId then
					failure = "DifferentLauncher"
					return data
				end
				if launcher.star ~= firstLauncher.star or launcher.rarity ~= firstLauncher.rarity then
					failure = "DifferentRarity"
					return data
				end
			end

			highestLevel = math.max(highestLevel, math.max(1, math.floor(tonumber(launcher.level) or 1)))
			table.insert(selected, instanceId)
		end

		if not firstLauncher then
			failure = "InvalidRequest"
			return data
		end

		local nextRarity = RarityConfig.GetNext(firstLauncher.rarity)
		if not nextRarity then
			failure = "MaxRarity"
			return data
		end

		local definitionId = tostring(firstLauncher.definitionId)
		if not LauncherConfig.GetById(definitionId) then
			failure = "InvalidLauncher"
			return data
		end

		for _, instanceId in ipairs(selected) do
			data.OwnedLaunchers[instanceId] = nil
		end

		result = {
			instanceId = resultInstanceId,
			definitionId = definitionId,
			star = nextRarity.star,
			rarity = nextRarity.id,
			level = highestLevel,
			acquiredAt = os.time(),
		}
		data.OwnedLaunchers[resultInstanceId] = result
		return data
	end)

	if failure then
		return false, failure, nil
	end
	return result ~= nil, if result then nil else "CombineFailed", result
end

function PlayerDataService:UnequipLauncher(player: Player): boolean
	self:UpdateData(player, function(data)
		self:_ensureLauncherData(data)
		data.EquippedLauncherInstanceId = "default_normal_launcher"
		return data
	end)
	return true
end

-- Removes ownership and awards the sale price in the same authoritative data mutation.
-- Client payloads contain only instanceId; eligibility and price are always decided here.
function PlayerDataService:SellLauncher(player: Player, instanceId: string): (boolean, string?, number?)
	if type(instanceId) ~= "string" or instanceId == "" then return false, "InvalidInstanceId", 0 end
	local failure: string? = nil
	local salePrice = 0
	self:UpdateData(player, function(data)
		self:_ensureLauncherData(data)
		data.Diamonds = math.max(0, math.floor(tonumber(data.Diamonds) or 0))
		local launcher = data.OwnedLaunchers[instanceId]
		if type(launcher) ~= "table" then failure = "NotOwned"; return data end
		if instanceId == "default_normal_launcher" then failure = "ProtectedLauncher"; return data end
		if data.EquippedLauncherInstanceId == instanceId then failure = "Equipped"; return data end
		local expiresAt = tonumber(launcher.expiresAt)
		if expiresAt and expiresAt <= os.time() then failure = "Expired"; return data end
		local isTemporary = launcher.isTemporary == true or expiresAt ~= nil
		local definition = LauncherConfig.GetById(tostring(launcher.definitionId or ""))
		if not definition then failure = "InvalidLauncher"; return data end
		if isTemporary then
			salePrice = LauncherConfig.TemporarySellPrice
		else
			-- Permanent owned Launchers may be sold even when the player owns only one.
			salePrice = math.max(0, math.floor(tonumber(definition.sellPrice) or 0))
		end
		data.OwnedLaunchers[instanceId] = nil
		data.Diamonds += salePrice
		return data
	end)
	if failure then return false, failure, 0 end
	return true, nil, salePrice
end

return PlayerDataService
