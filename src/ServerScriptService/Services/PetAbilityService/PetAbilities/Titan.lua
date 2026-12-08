--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PetAbilityProgressionConfig = require(ReplicatedStorage.Shared.Config.PetAbilityProgressionConfig)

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

local function publishGeometryMultiplier(context)
	context._geometryMultiplier = context._baseGeometryMultiplier * context._earnedGeometryMultiplier
	context.player:SetAttribute(GEOMETRY_MULTIPLIER_ATTRIBUTE, context._geometryMultiplier)
	context.player:SetAttribute(GEOMETRY_GROWTH_LEVELS_ATTRIBUTE, context._geometryGrowthLevels)
end

function Titan.OnInit(context)
	local params = context.progression and context.progression.abilityParams or {}
	context._weightMultiplier = math.clamp(tonumber(params.weightMultiplier) or 1, 1, 1.5)
	context._baseGeometryMultiplier = math.clamp(tonumber(params.geometryMultiplier) or 1, 1, 1.5)

	-- Player Level growth is retained across an in-session Pet upgrade, while a
	-- newly equipped Titan starts at 1x earned growth.
	local preservedGrowth = context.preservedTitanGeometryGrowth
	context._earnedGeometryMultiplier = math.clamp(
		tonumber(preservedGrowth and preservedGrowth.multiplier) or 1,
		1,
		PetAbilityProgressionConfig.TitanGeometryGrowthMultiplierCap
	)
	context._geometryGrowthLevels = math.max(0, math.floor(tonumber(preservedGrowth and preservedGrowth.levels) or 0))
	context._incomingKnockbackMultiplier = math.max(0, tonumber(params.incomingKnockbackMultiplier) or 1)
	context._outgoingKnockbackMultiplier = math.max(0, tonumber(params.outgoingKnockbackMultiplier) or 1)

	context.player:SetAttribute(WEIGHT_MULTIPLIER_ATTRIBUTE, context._weightMultiplier)
	publishGeometryMultiplier(context)
	context.player:SetAttribute(INCOMING_KNOCKBACK_ATTRIBUTE, context._incomingKnockbackMultiplier)
	context.player:SetAttribute(OUTGOING_KNOCKBACK_ATTRIBUTE, context._outgoingKnockbackMultiplier)
end

function Titan.OnLevelUp(context, playerLevel: number)
	if typeof(context._earnedGeometryMultiplier) ~= "number" then return end
	local previousFactor = context._earnedGeometryMultiplier
	local nextFactor = math.min(
		PetAbilityProgressionConfig.TitanGeometryGrowthMultiplierCap,
		previousFactor + PetAbilityProgressionConfig.TitanGeometryGrowthPerPlayerLevel
	)
	if nextFactor <= previousFactor then return end

	context._earnedGeometryMultiplier = nextFactor
	context._geometryGrowthLevels = (context._geometryGrowthLevels or 0) + 1
	publishGeometryMultiplier(context)
	print(string.format(
		"[TITAN_GEOMETRY_GROWTH_EARNED] player=%s playerLevel=%d geometryMultiplier=%.4fx earnedLevels=%d",
		context.player.Name,
		math.floor(tonumber(playerLevel) or 0),
		context._geometryMultiplier,
		context._geometryGrowthLevels
	))
end

function Titan.OnRoundReset(context)
	context._earnedGeometryMultiplier = 1
	context._geometryGrowthLevels = 0
	context.preservedTitanGeometryGrowth = nil
	publishGeometryMultiplier(context)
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
