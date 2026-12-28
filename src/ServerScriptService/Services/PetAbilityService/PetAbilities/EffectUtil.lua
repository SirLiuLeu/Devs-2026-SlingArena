--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local PhysicsConfig = require(ReplicatedStorage.Shared.Config.PhysicsConfig)
local RemoteContracts = require(ReplicatedStorage.Shared.RemoteContracts)
local PetVisualSignal = require(ReplicatedStorage.Shared.Utils.PetVisualSignal)

local EffectUtil = {}

local foodDotState: { [string]: any } = {}
local foodPoisonVfx: { [Model]: BasePart } = {}
local poisonVfxTemplateWarned = false

local function clonePoisonVfx(parent: Instance, hitbox: BasePart): BasePart?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local effectVfx = assets and assets:FindFirstChild("EffectVfx")
	local template = effectVfx and effectVfx:FindFirstChild("PoisionPart")
	if not (template and template:IsA("BasePart")) then
		if not poisonVfxTemplateWarned then
			warn("[PetEffectUtil] Missing ReplicatedStorage.Assets.EffectVfx.PoisionPart (BasePart); Poison damage will continue without its attached visual.")
			poisonVfxTemplateWarned = true
		end
		return nil
	end

	local visual = template:Clone()
	visual.Name = "PoisonVfx"
	visual.Anchored = false
	visual.Massless = true
	visual.CanCollide = false
	visual.CanTouch = false
	visual.CanQuery = false
	visual.CastShadow = false
	visual.CFrame = hitbox.CFrame
	visual.Parent = parent

	local weld = Instance.new("WeldConstraint")
	weld.Name = "PoisonVfxWeld"
	weld.Part0 = hitbox
	weld.Part1 = visual
	weld.Parent = visual

	for _, descendant in ipairs(visual:GetDescendants()) do
		if descendant:IsA("ParticleEmitter") or descendant:IsA("Smoke") then
			descendant.Enabled = true
		end
	end
	return visual
end

local function hasFoodPoisonState(food: Model): boolean
	for _, dotData in pairs(foodDotState) do
		if dotData.food == food and dotData.flagName == "Poison" then
			return true
		end
	end
	return false
end

local function reconcileFoodPoisonVfx(food: Model)
	if not food.Parent or not hasFoodPoisonState(food) then
		local visual = foodPoisonVfx[food]
		if visual and visual.Parent then visual:Destroy() end
		foodPoisonVfx[food] = nil
		return
	end
	if foodPoisonVfx[food] and foodPoisonVfx[food].Parent then return end
	local hitbox = food:FindFirstChild("Hitbox")
	if hitbox and hitbox:IsA("BasePart") then
		foodPoisonVfx[food] = clonePoisonVfx(food, hitbox)
	end
end

local function trace(context, message: string)
	local definition = context and context.definition
	local abilityId = definition and definition.abilityId or "unknown"
	if abilityId == "Poison" or abilityId == "Lifesteal" then
		print(string.format("[PET_ATTACK_TRACE][%s] %s", abilityId, message))
	end
end

function EffectUtil.GetFlagConfig(flagName: string): any
	return GameConfig.FlagConfig[flagName] or {}
end

function EffectUtil.GetCollisionTransferredVelocity(collisionMeta: any): number
	if collisionMeta and typeof(collisionMeta.TransferredVelocity) == "number" then
		return math.max(0, collisionMeta.TransferredVelocity)
	end
	if collisionMeta and typeof(collisionMeta.TransferredVelocityVector) == "Vector3" then
		return collisionMeta.TransferredVelocityVector.Magnitude
	end
	return 0
end

function EffectUtil.ResolveImpactScaledFlagDuration(flagName: string, collisionMeta: any, fallbackDuration: number?): number
	local flagConfig = EffectUtil.GetFlagConfig(flagName)
	local baseDuration = math.max(0, fallbackDuration or flagConfig.Duration or 0)
	local maxLaunchSpeed = math.max(PhysicsConfig.Launch.SpeedMax or 0, 0.001)
	return (EffectUtil.GetCollisionTransferredVelocity(collisionMeta) / maxLaunchSpeed) * baseDuration
end

function EffectUtil.CanAffectPlayers(context, attacker: Player, victim: Player): boolean
	local stateService = context.PlayerStateService
	if not stateService then trace(context, "CanAffectPlayers=false: PlayerStateService missing"); return false end
	if stateService:IsHuman(attacker) then trace(context, "CanAffectPlayers=false: Human attacker"); return false end
	if stateService:HasFlag(attacker, "Ghost") or stateService:HasFlag(victim, "Ghost") then trace(context, string.format("CanAffectPlayers=false: ghost attacker=%s victim=%s", tostring(stateService:HasFlag(attacker, "Ghost")), tostring(stateService:HasFlag(victim, "Ghost")))); return false end
	local teamService = context.TeamService
	if teamService and teamService:IsFriendly(attacker, victim) then trace(context, "CanAffectPlayers=false: friendly target"); return false end
	trace(context, "CanAffectPlayers=true")
	return true
end

function EffectUtil.BurnCCFeedback(context, victim: Player, flagName: string, duration: number)
	local remotes = context.Remotes
	local feedbackRemote = remotes and remotes:FindFirstChild(RemoteContracts.Names.GameplayFeedback)
	if feedbackRemote and feedbackRemote:IsA("RemoteEvent") then
		feedbackRemote:FireClient(victim, { EventType = "CCApplied", Payload = { FlagName = flagName, Duration = duration } })
	end
end

function EffectUtil.ApplyCollisionFlag(context, victim: Player, collisionMeta: any)
	local effect = context.definition.combatEffect or {}
	local flagName = effect.collisionFlag
	if not flagName then trace(context, "ApplyCollisionFlag aborted: collisionFlag missing"); return end
	local stateService = context.PlayerStateService
	if not stateService then trace(context, "ApplyCollisionFlag aborted: PlayerStateService missing"); return end
	local progressionParams = context.progression and context.progression.abilityParams or nil
	local configuredDuration = if type(progressionParams) == "table" and type(progressionParams.collisionExtraDuration) == "number"
		then progressionParams.collisionExtraDuration
		else effect.collisionExtraDuration
	local duration = EffectUtil.ResolveImpactScaledFlagDuration(flagName, collisionMeta, configuredDuration)
	trace(context, string.format("ApplyCollisionFlag target=%s flag=%s duration=%.3f transferredVelocity=%s", victim.Name, flagName, duration, tostring(EffectUtil.GetCollisionTransferredVelocity(collisionMeta))))
	local applied = stateService:ApplyFlag(victim, flagName, duration, context.player)
	trace(context, string.format("ApplyCollisionFlag result=%s", tostring(applied)))
	EffectUtil.BurnCCFeedback(context, victim, flagName, duration)
end

function EffectUtil.ApplyDotFlag(context, victim: Player)
	local effect = context.definition.combatEffect or {}
	local abilityId = context.definition.abilityId
	local flagName = effect.dotFlag or (if abilityId == "Poison" then abilityId else nil)
	if not flagName then trace(context, "ApplyDotFlag aborted: dotFlag missing"); return end
	local stateService = context.PlayerStateService
	if not stateService then trace(context, "ApplyDotFlag aborted: PlayerStateService missing"); return end
	local flagConfig = EffectUtil.GetFlagConfig(flagName)
	local progressionParams = context.progression and context.progression.abilityParams or {}
	local duration = math.max(0, tonumber(progressionParams.duration) or tonumber(flagConfig.Duration) or 0)
	local tickInterval = math.max(0.1, tonumber(progressionParams.tickInterval) or tonumber(flagConfig.TickInterval) or 1)
	local damagePerTick = math.max(0, tonumber(progressionParams.damagePerTick) or tonumber(flagConfig.DamagePerTick) or 0)
	local maxStack = math.max(1, tonumber(progressionParams.maxStack) or tonumber(flagConfig.MaxStack) or 1)
	local maxDamageTicks = if abilityId == "Poison" then math.max(1, math.floor(tonumber(progressionParams.maxDamageTicks) or 5)) else nil
	local stackable = flagConfig.Stackable == true and abilityId ~= "Poison"
	trace(context, string.format("ApplyDotFlag target=%s flag=%s duration=%s tickInterval=%s damagePerTick=%s maxStack=%s", victim.Name, flagName, tostring(duration), tostring(tickInterval), tostring(damagePerTick), tostring(maxStack)))
	local applied = stateService:ApplyFlag(victim, flagName, duration, context.player, {
		Stackable = stackable,
		MaxStack = maxStack,
		TickInterval = tickInterval,
		DamagePerTick = damagePerTick,
		MaxDamageTicks = maxDamageTicks,
		-- Each equipped Poison Pet owns an independent five-tick sequence.
		SourceId = if abilityId == "Poison" then string.format("Player:%d:Pet:%s", context.player.UserId, tostring(context.instanceId)) else nil,
		KnockbackTailDuration = if abilityId == "Poison" then 0 else nil,
	})
	trace(context, string.format("ApplyDotFlag result=%s", tostring(applied)))
	if applied and abilityId == "Poison" then
		PetVisualSignal.TriggerCast(context.player, abilityId)
	end
	-- Only apply Poison's optional slow component when a Pet progression
	-- explicitly opts in. Launcher Poison keeps its separate shared behavior.
	if flagConfig.SlowAmount and progressionParams.applySlow == true then
		local slowConfig = EffectUtil.GetFlagConfig("Slow")
		stateService:ApplyFlag(victim, "Slow", flagConfig.SlowDuration or slowConfig.Duration, context.player, {
			Stackable = slowConfig.Stackable,
			MaxStack = slowConfig.MaxStack,
			SlowAmount = flagConfig.SlowAmount,
		})
	end
end

local playerRemovingConnection: RBXScriptConnection? = nil

local function ensurePlayerRemovingCleanup()
	if playerRemovingConnection then return end
	playerRemovingConnection = Players.PlayerRemoving:Connect(function(player: Player)
		local affectedFoods = {}
		for stateKey, dotData in pairs(foodDotState) do
			if dotData.instigator == player or string.find(stateKey, ":" .. tostring(player.UserId), 1, true) then
				foodDotState[stateKey] = nil
				if dotData.food then affectedFoods[dotData.food] = true end
			end
		end
		for food in pairs(affectedFoods) do
			reconcileFoodPoisonVfx(food)
		end
	end)
end

function EffectUtil.ApplyFoodDot(context, food: Model): boolean
	ensurePlayerRemovingCleanup()
	local effect = context.definition.combatEffect or {}
	local abilityId = context.definition.abilityId
	local flagName = effect.dotFlag or (if abilityId == "Poison" then abilityId else nil)
	if not flagName then return false end
	local foodId = food:GetAttribute("FoodId")
	if typeof(foodId) ~= "string" then return false end
	if flagName == "Poison" and (tonumber(food:GetAttribute("FoodHP")) or 0) <= 0 then return false end
	local foodHitbox = food:FindFirstChild("Hitbox")
	if flagName == "Poison" and not (foodHitbox and foodHitbox:IsA("BasePart")) then return false end
	local flagConfig = EffectUtil.GetFlagConfig(flagName)
	local progressionParams = context.progression and context.progression.abilityParams or {}
	local duration = math.max(0, tonumber(progressionParams.duration) or tonumber(flagConfig.Duration) or 0)
	local tickInterval = math.max(0.1, tonumber(progressionParams.tickInterval) or tonumber(flagConfig.TickInterval) or 1)
	local damagePerTick = math.max(0, tonumber(progressionParams.damagePerTick) or tonumber(flagConfig.DamagePerTick) or 0)
	local sourceKey = if abilityId == "Poison" then tostring(context.instanceId) else tostring(context.player.UserId)
	local stateKey = string.format("%s:%s:%s", foodId, flagName, sourceKey)
	local existing = foodDotState[stateKey]
	local maxStack = math.max(1, tonumber(progressionParams.maxStack) or tonumber(flagConfig.MaxStack) or 1)
	local stacks = math.clamp((existing and (existing.stacks or 1) or 0) + 1, 1, maxStack)
	local maxDamageTicks = if abilityId == "Poison" then math.max(1, math.floor(tonumber(progressionParams.maxDamageTicks) or 5)) else nil
	local now = os.clock()
	foodDotState[stateKey] = {
		food = food,
		foodId = foodId,
		flagName = flagName,
		stacks = stacks,
		damagePerTick = damagePerTick,
		tickInterval = tickInterval,
		maxDamageTicks = maxDamageTicks,
		ticksApplied = 0,
		nextTickAt = now + tickInterval,
		-- Re-hits from the same Pet refresh its sequence; duplicate Pet instances
		-- use different keys and therefore tick independently.
		lastTickAt = now,
		expiresAt = now + duration,
		instigator = context.player,
	}
	if flagName == "Poison" then
		reconcileFoodPoisonVfx(food)
	end
	if abilityId == "Poison" then
		PetVisualSignal.TriggerCast(context.player, abilityId)
	end
	return true
end

function EffectUtil.TickFoodDots(context)
	local now = os.clock()
	local toRemove = {}
	local affectedFoods = {}
	for stateKey, dotData in pairs(foodDotState) do
		local food = dotData.food
		local validFood = food and food.Parent and food:GetAttribute("FoodId") == dotData.foodId
		if not validFood then
			table.insert(toRemove, stateKey)
			if food then affectedFoods[food] = true end
		elseif dotData.maxDamageTicks then
			-- Poison is a fixed five-tick sequence. Do not let a long Heartbeat
			-- frame or a small expiry drift silently truncate the remaining ticks.
			local remainingTicks = math.max(0, dotData.maxDamageTicks - (dotData.ticksApplied or 0))
			local dueTicks = if now >= (dotData.nextTickAt or now)
				then math.min(remainingTicks, math.floor((now - dotData.nextTickAt) / dotData.tickInterval) + 1)
				else 0
			local foodService = context.FoodService
			for _ = 1, dueTicks do
				local totalDamage = math.max(0, dotData.damagePerTick or 0) * math.max(1, dotData.stacks or 1)
				dotData.ticksApplied = (dotData.ticksApplied or 0) + 1
				dotData.nextTickAt += dotData.tickInterval
				if totalDamage <= 0 or not (foodService and typeof(foodService.ApplyDamageToFood) == "function") then
					table.insert(toRemove, stateKey)
					affectedFoods[food] = true
					break
				end
				local applied = foodService:ApplyDamageToFood(food, totalDamage, dotData.instigator, false)
				if not applied or not food.Parent or food:GetAttribute("FoodId") ~= dotData.foodId then
					table.insert(toRemove, stateKey)
					affectedFoods[food] = true
					break
				end
			end
			if (dotData.ticksApplied or 0) >= dotData.maxDamageTicks and not table.find(toRemove, stateKey) then
				table.insert(toRemove, stateKey)
				affectedFoods[food] = true
			end
		elseif now >= dotData.expiresAt then
			table.insert(toRemove, stateKey)
			affectedFoods[food] = true
		elseif now - (dotData.lastTickAt or now) >= dotData.tickInterval then
			dotData.lastTickAt = now
			local totalDamage = math.max(0, dotData.damagePerTick or 0) * math.max(1, dotData.stacks or 1)
			local foodService = context.FoodService
			if totalDamage <= 0 or not (foodService and typeof(foodService.ApplyDamageToFood) == "function") then
				table.insert(toRemove, stateKey)
				affectedFoods[food] = true
			elseif not foodService:ApplyDamageToFood(food, totalDamage, dotData.instigator, false) or not food.Parent then
				table.insert(toRemove, stateKey)
				affectedFoods[food] = true
			end
		end
	end
	for _, stateKey in ipairs(toRemove) do foodDotState[stateKey] = nil end
	for food in pairs(affectedFoods) do
		reconcileFoodPoisonVfx(food)
	end
end

return EffectUtil
