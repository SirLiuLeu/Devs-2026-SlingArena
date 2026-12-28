--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PetAbilityProgressionConfig = require(ReplicatedStorage.Shared.Config.PetAbilityProgressionConfig)
local LevelConfig = require(ReplicatedStorage.Shared.Config.LevelConfig)
local PetProgression = require(ReplicatedStorage.Shared.Utils.PetProgression)

local WEIGHT_MULTIPLIER_ATTRIBUTE = "PetTitanWeightMultiplier"
local GEOMETRY_MULTIPLIER_ATTRIBUTE = "PetTitanGeometryMultiplier"
local GEOMETRY_GROWTH_LEVELS_ATTRIBUTE = "PetTitanGeometryGrowthLevels"
local INCOMING_KNOCKBACK_ATTRIBUTE = "PetIncomingKnockbackMultiplier"
local OUTGOING_KNOCKBACK_ATTRIBUTE = "PetOutgoingKnockbackMultiplier"

local Titan = {}

function Titan.OnLaunch(_context, _payload) end
function Titan.OnCollision(_context, _collisionType: string, _target: any, _payload: any) end
function Titan.OnTick(_context, _dt: number) end
function Titan.OnAttack(_context, _payload: any) end

local function resolvePlayerLevel(context, fallbackLevel: number?): number
	local stateService = context.PlayerStateService
	local state = stateService and stateService:GetState(context.player)
	local playerLevel = tonumber(state and state.Level) or tonumber(fallbackLevel) or 1
	return math.clamp(math.floor(playerLevel), 1, LevelConfig.MaxLevel)
end

local function resolvePlayerLevelGrowth(playerLevel: number): number
	local maxPlayerLevel = math.max(2, LevelConfig.MaxLevel)
	local safeLevel = math.clamp(math.floor(tonumber(playerLevel) or 1), 1, maxPlayerLevel)
	local progress = (safeLevel - 1) / (maxPlayerLevel - 1)
	local growthCap = math.max(1, tonumber(PetAbilityProgressionConfig.TitanGeometryGrowthMultiplierCap) or 2)
	return 1 + ((growthCap - 1) * progress)
end

local function collectTitanParams(context): { [number]: { [string]: number } }
	local dataService = context.PlayerDataService
	if dataService
		and typeof(dataService.GetOwnedPets) == "function"
		and typeof(dataService.GetEquippedPets) == "function" then
		local ownedPets = dataService:GetOwnedPets(context.player) or {}
		local equippedPets = dataService:GetEquippedPets(context.player) or {}
		local result = {}
		for _, instanceId in pairs(equippedPets) do
			local owned = type(instanceId) == "string" and ownedPets[instanceId] or nil
			if type(owned) == "table" and tostring(owned.abilityId or "") == "Titan" then
				local progression = PetProgression.Resolve(owned)
				if progression and type(progression.abilityParams) == "table" then
					table.insert(result, progression.abilityParams)
				end
			end
		end
		return result
	end

	-- Unit tests and compatibility callers may initialize a single Titan without
	-- a PlayerDataService context. Runtime gameplay always resolves from ownership.
	local params = context.progression and context.progression.abilityParams
	return if type(params) == "table" then { params } else {}
end

local function clearTitanAttributes(player: Player)
	player:SetAttribute(WEIGHT_MULTIPLIER_ATTRIBUTE, nil)
	player:SetAttribute(GEOMETRY_MULTIPLIER_ATTRIBUTE, nil)
	player:SetAttribute(GEOMETRY_GROWTH_LEVELS_ATTRIBUTE, nil)
	player:SetAttribute(INCOMING_KNOCKBACK_ATTRIBUTE, nil)
	player:SetAttribute(OUTGOING_KNOCKBACK_ATTRIBUTE, nil)
end

local function publishTitanModifiers(context, playerLevel: number)
	local paramsList = collectTitanParams(context)
	if #paramsList == 0 then
		clearTitanAttributes(context.player)
		return
	end

	local weightMultiplier = 1
	local baseGeometryMultiplier = 1
	local incomingKnockbackMultiplier = 1
	local outgoingKnockbackMultiplier = 1

	for _, params in ipairs(paramsList) do
		weightMultiplier += math.max(0, (tonumber(params.weightMultiplier) or 1) - 1)
		baseGeometryMultiplier += math.max(0, (tonumber(params.geometryMultiplier) or 1) - 1)
		incomingKnockbackMultiplier += (tonumber(params.incomingKnockbackMultiplier) or 1) - 1
		outgoingKnockbackMultiplier += (tonumber(params.outgoingKnockbackMultiplier) or 1) - 1
	end

	local safeLevel = math.clamp(math.floor(tonumber(playerLevel) or 1), 1, LevelConfig.MaxLevel)
	local earnedGeometryMultiplier = resolvePlayerLevelGrowth(safeLevel)
	local geometryMultiplier = baseGeometryMultiplier * earnedGeometryMultiplier

	-- The downstream physics systems retain their established safety limits:
	-- weight is capped by PlayerService at 1.5x and geometry at 3x.
	context.player:SetAttribute(WEIGHT_MULTIPLIER_ATTRIBUTE, weightMultiplier)
	context.player:SetAttribute(GEOMETRY_MULTIPLIER_ATTRIBUTE, geometryMultiplier)
	context.player:SetAttribute(GEOMETRY_GROWTH_LEVELS_ATTRIBUTE, math.max(0, safeLevel - 1))
	context.player:SetAttribute(INCOMING_KNOCKBACK_ATTRIBUTE, math.max(0, incomingKnockbackMultiplier))
	context.player:SetAttribute(OUTGOING_KNOCKBACK_ATTRIBUTE, math.max(0, outgoingKnockbackMultiplier))
end

function Titan.OnInit(context)
	publishTitanModifiers(context, resolvePlayerLevel(context))
end

function Titan.OnLevelUp(context, playerLevel: number)
	local level = resolvePlayerLevel(context, playerLevel)
	publishTitanModifiers(context, level)
	print(string.format(
		"[TITAN_GEOMETRY_GROWTH_UPDATED] player=%s playerLevel=%d geometryMultiplier=%.4fx growthLevels=%d",
		context.player.Name,
		level,
		type(context.player.GetAttribute) == "function" and (tonumber(context.player:GetAttribute(GEOMETRY_MULTIPLIER_ATTRIBUTE)) or 1) or 1,
		math.max(0, level - 1)
	))
end

function Titan.OnRoundReset(context)
	publishTitanModifiers(context, resolvePlayerLevel(context, 1))
end

function Titan.OnDestroy(context)
	local stateService = context.PlayerStateService
	if stateService and typeof(stateService.IsLauncher) == "function" and stateService:IsLauncher(context.player) then
		-- PetDataService mutations are committed before PetUnequipped is fired,
		-- so this recomputes the remaining equipped Titan copies.
		publishTitanModifiers(context, resolvePlayerLevel(context))
	else
		clearTitanAttributes(context.player)
	end
end

return Titan
