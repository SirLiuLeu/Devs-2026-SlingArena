--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PetAbilityProgressionConfig = require(ReplicatedStorage.Shared.Config.PetAbilityProgressionConfig)
local LevelConfig = require(ReplicatedStorage.Shared.Config.LevelConfig)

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

local function publishGeometryMultiplier(context)
	context._geometryMultiplier = context._baseGeometryMultiplier * context._earnedGeometryMultiplier
	context.player:SetAttribute(GEOMETRY_MULTIPLIER_ATTRIBUTE, context._geometryMultiplier)
	context.player:SetAttribute(GEOMETRY_GROWTH_LEVELS_ATTRIBUTE, context._geometryGrowthLevels)
end

local function applyPlayerLevelGrowth(context, playerLevel: number)
	local safeLevel = math.clamp(math.floor(tonumber(playerLevel) or 1), 1, LevelConfig.MaxLevel)
	context._earnedGeometryMultiplier = resolvePlayerLevelGrowth(safeLevel)
	context._geometryGrowthLevels = math.max(0, safeLevel - 1)
	publishGeometryMultiplier(context)
end

function Titan.OnInit(context)
	local params = context.progression and context.progression.abilityParams or {}
	context._weightMultiplier = math.clamp(tonumber(params.weightMultiplier) or 1, 1, 1.5)
	context._baseGeometryMultiplier = math.clamp(tonumber(params.geometryMultiplier) or 1, 1, 1.5)
	context._incomingKnockbackMultiplier = math.max(0, tonumber(params.incomingKnockbackMultiplier) or 1)
	context._outgoingKnockbackMultiplier = math.max(0, tonumber(params.outgoingKnockbackMultiplier) or 1)

	context.player:SetAttribute(WEIGHT_MULTIPLIER_ATTRIBUTE, context._weightMultiplier)
	applyPlayerLevelGrowth(context, resolvePlayerLevel(context))
	context.player:SetAttribute(INCOMING_KNOCKBACK_ATTRIBUTE, context._incomingKnockbackMultiplier)
	context.player:SetAttribute(OUTGOING_KNOCKBACK_ATTRIBUTE, context._outgoingKnockbackMultiplier)
end

function Titan.OnLevelUp(context, playerLevel: number)
	applyPlayerLevelGrowth(context, resolvePlayerLevel(context, playerLevel))
	print(string.format(
		"[TITAN_GEOMETRY_GROWTH_UPDATED] player=%s playerLevel=%d geometryMultiplier=%.4fx growthLevels=%d",
		context.player.Name,
		math.floor(tonumber(playerLevel) or 1),
		context._geometryMultiplier,
		context._geometryGrowthLevels
	))
end

function Titan.OnRoundReset(context)
	applyPlayerLevelGrowth(context, 1)
end

function Titan.OnDestroy(context)
	if context.player:GetAttribute(WEIGHT_MULTIPLIER_ATTRIBUTE) == context._weightMultiplier then
		context.player:SetAttribute(WEIGHT_MULTIPLIER_ATTRIBUTE, nil)
	end
	if context.player:GetAttribute(GEOMETRY_MULTIPLIER_ATTRIBUTE) == context._geometryMultiplier then
		context.player:SetAttribute(GEOMETRY_MULTIPLIER_ATTRIBUTE, nil)
	end
	if context.player:GetAttribute(GEOMETRY_GROWTH_LEVELS_ATTRIBUTE) == context._geometryGrowthLevels then
		context.player:SetAttribute(GEOMETRY_GROWTH_LEVELS_ATTRIBUTE, nil)
	end
	if context.player:GetAttribute(INCOMING_KNOCKBACK_ATTRIBUTE) == context._incomingKnockbackMultiplier then
		context.player:SetAttribute(INCOMING_KNOCKBACK_ATTRIBUTE, nil)
	end
	if context.player:GetAttribute(OUTGOING_KNOCKBACK_ATTRIBUTE) == context._outgoingKnockbackMultiplier then
		context.player:SetAttribute(OUTGOING_KNOCKBACK_ATTRIBUTE, nil)
	end
end

return Titan
