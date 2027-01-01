--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BalanceConfig = require(ReplicatedStorage.Shared.Config.BalanceConfig)
local GameStates = require(ReplicatedStorage.Shared.Constants.GameStates)
local RemoteContracts = require(ReplicatedStorage.Shared.RemoteContracts)
local PhysicsConfig = require(ReplicatedStorage.Shared.Config.PhysicsConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local PetsConfig = require(ReplicatedStorage.Shared.Config.PetsConfig)
local PetStatResolver = require(ReplicatedStorage.Shared.Utils.PetStatResolver)
local ServiceResolver = require(script.Parent.Infrastructure.ServiceResolver)
local SoundManager = require(ReplicatedStorage.Shared.Utils.SoundManager)
local PetVisualSignal = require(ReplicatedStorage.Shared.Utils.PetVisualSignal)

type Context = {
	Services: any,
	ServiceRegistry: any?,
	EventBus: any,
	Remotes: Folder,
}

type DamageOptions = {
	SuppressFeedback: boolean?,
	SuppressDeathHandling: boolean?,
	SuppressKnockback: boolean?,
	SuppressReflect: boolean?,
	KnockbackDuration: number?,
	AttackerAbsoluteSpeed: number?,
	InitialImpactSpeed: number?,
	KnockbackSpeedCap: number?,
	SourceType: string?,
	AllowFriendlyFire: boolean?,
	UseKnockbackState: boolean?,
	KnockbackPolicy: { AllowActiveBrake: boolean?, LockControlsUntilExit: boolean? }?,
	BypassAbsorbShield: boolean?,
}

type EffectConfig = {
	Flag: string,
	Duration: number?,
	TickInterval: number?,
	DamagePerTick: any?,
	SlowAmount: number?,
	SlowDuration: number?,
	KnockbackTailDuration: number?,
}

local DamagePipelineService = {}
DamagePipelineService.__index = DamagePipelineService


local PET_EFFECT_OVERRIDES: { [string]: EffectConfig } = {
	Burn = { Flag = "Burn" },
	Poison = { Flag = "Poison" },
	Stun = { Flag = "Stun" },
	Petrify = { Flag = "Petrify" },
	Slow = { Flag = "Slow" },
}

local LAUNCHER_DOT_EFFECTS: { [string]: EffectConfig } = {
	FireLauncher = { Flag = "Burn" },
	PoisonLauncher = { Flag = "Poison" },
}

local function getKnockbackSpeedCap(collisionMeta: any?): number
	local explicitCap = collisionMeta and collisionMeta.KnockbackSpeedCap
	if type(explicitCap) == "number" then return math.max(0, explicitCap) end
	local attackerAbsoluteSpeed = collisionMeta and collisionMeta.AttackerAbsoluteSpeed
	if type(attackerAbsoluteSpeed) == "number" then
		return math.max(0, attackerAbsoluteSpeed)
	end

	local initialImpactSpeed = collisionMeta and collisionMeta.InitialImpactSpeed
	if type(initialImpactSpeed) == "number" then
		return math.max(0, initialImpactSpeed)
	end

	return BalanceConfig.MaxVelocity
end

local function resolveKnockbackDirectionAndSpeed(knockbackVelocity: Vector3, collisionMeta: any?): (Vector3?, number)
	local planar = Vector3.new(knockbackVelocity.X, 0, knockbackVelocity.Z)
	local planarMagnitude = planar.Magnitude
	if planarMagnitude <= 0 then
		return nil, 0
	end

	local speedCap = math.min(BalanceConfig.MaxVelocity, getKnockbackSpeedCap(collisionMeta))
	local speed = math.min(planarMagnitude, speedCap)
	if speed <= 0 then
		return nil, 0
	end

	return planar.Unit, speed
end


local function playerName(player: Player?): string
	return player and player.Name or "nil"
end

local function formatVelocity(velocity: Vector3): string
	return string.format("(%.2f,%.2f,%.2f)", velocity.X, velocity.Y, velocity.Z)
end

local function getAssemblyRoot(part: BasePart): BasePart
	return part.AssemblyRootPart or part
end

local function getAssemblyOwnerName(part: BasePart): string
	local assemblyRoot = getAssemblyRoot(part)
	local ok, owner = pcall(function()
		return assemblyRoot:GetNetworkOwner()
	end)
	if not ok then
		return "unknown"
	end
	return if owner then owner.Name else "server"
end

local function damageLog(message: string)
	print("[PET_ATTACK_TRACE][DamagePipeline] " .. message)
end

-- Combat damage is allowed in active round phases; safe-zone and trap damage bypass this check.

local function getDamageBoostMultiplier(playerStateService: any, attacker: Player?): number
	if not attacker or not playerStateService or typeof(playerStateService.GetFlag) ~= "function" then
		return 1
	end
	local damageFlag = playerStateService:GetFlag(attacker, "DamageBoosted")
	local percent = damageFlag and damageFlag.Data and tonumber(damageFlag.Data.DamageBonusPercent) or 0
	return 1 + (math.max(0, percent) / 100)
end

local function isCombatDamageAllowed(context: Context): boolean
	local roundService = ServiceResolver.Get(context, "RoundService")
	if not roundService then
		return false
	end
	local roundState = roundService:GetState()
	return roundState == GameStates.MapRoundState.EarlyGame
		or roundState == GameStates.MapRoundState.FinalPhase
end

function DamagePipelineService.new(context: Context)
	local self = setmetatable({}, DamagePipelineService)
	self._context = context
	self._feedbackRemote = context.Remotes:FindFirstChild(RemoteContracts.Names.GameplayFeedback) :: RemoteEvent
	self._knockbackRemote = context.Remotes:FindFirstChild(RemoteContracts.Names.KnockbackReplication) :: RemoteEvent
	self._pendingSlowTokens = {} :: { [Player]: { [string]: number } }
	self._absorbShieldStates = {} :: { [Player]: { capacity: number, remaining: number, refreshInterval: number, cycleStartedAt: number, refreshToken: number, refreshScheduled: boolean } }
	return self
end

function DamagePipelineService:Init()
	Players.PlayerRemoving:Connect(function(player)
		self._absorbShieldStates[player] = nil
		self._pendingSlowTokens[player] = nil
	end)
	self._context.EventBus:On("PetEquipped", function(player: Player)
		self:_syncAbsorbShieldState(player)
	end)
	self._context.EventBus:On("PetUnequipped", function(player: Player)
		self:_syncAbsorbShieldState(player)
	end)
	self._context.EventBus:On("PetUpdated", function(player: Player)
		self:_syncAbsorbShieldState(player)
	end)
	self._context.EventBus:On("CollisionPlayerKnockback", function(
		victim: Player,
		attacker: Player?,
		knockbackVelocity: Vector3,
		collisionMeta: any
	)
		local launchId = collisionMeta and tostring(collisionMeta.LaunchId) or "unknown"
		if not self._knockbackRemote then
			print(string.format(
				"[CollisionVelocity][Dispatch][Defender][Skip] launchId=%s attacker=%s defender=%s reason=missing_remote",
				launchId, playerName(attacker), playerName(victim)
			))
			return
		end
		if typeof(knockbackVelocity) ~= "Vector3" then
			print(string.format(
				"[CollisionVelocity][Dispatch][Defender][Skip] launchId=%s attacker=%s defender=%s reason=invalid_velocity",
				launchId, playerName(attacker), playerName(victim)
			))
			return
		end

		local knockbackDirection, knockbackSpeed = resolveKnockbackDirectionAndSpeed(knockbackVelocity, collisionMeta)
		if not knockbackDirection or knockbackSpeed <= 0 then
			print(string.format(
				"[CollisionVelocity][Dispatch][Defender][Skip] launchId=%s attacker=%s defender=%s reason=zero_or_invalid_planar_speed rawVelocity=%s",
				launchId, playerName(attacker), playerName(victim), formatVelocity(knockbackVelocity)
			))
			return
		end

		local playerService = ServiceResolver.Get(self._context, "PlayerService")
		local victimRoot = playerService and playerService:GetRoot(victim)
		if not victimRoot or victimRoot.Anchored then
			print(string.format(
				"[CollisionVelocity][Dispatch][Defender][Skip] launchId=%s attacker=%s defender=%s reason=%s",
				launchId, playerName(attacker), playerName(victim),
				if not victimRoot then "missing_root" else "anchored_root"
			))
			return
		end

		local impulseVelocityDelta = knockbackDirection * knockbackSpeed
		local assemblyRoot = getAssemblyRoot(victimRoot)
		print(string.format(
			"[CollisionVelocity][Dispatch][Defender] launchId=%s attacker=%s defender=%s rawVelocity=%s direction=%s speed=%.2f expectedPlanarDelta=%s root=%s assemblyRoot=%s assemblyMass=%.2f networkOwner=%s speedCap=%.2f",
			launchId,
			playerName(attacker),
			playerName(victim),
			formatVelocity(knockbackVelocity),
			formatVelocity(knockbackDirection),
			knockbackSpeed,
			formatVelocity(impulseVelocityDelta),
			victimRoot:GetFullName(),
			assemblyRoot:GetFullName(),
			victimRoot.AssemblyMass,
			getAssemblyOwnerName(victimRoot),
			math.min(BalanceConfig.MaxVelocity, getKnockbackSpeedCap(collisionMeta))
		))

		-- Keep physics client-owned: apply the impulse on the victim's simulation
		-- owner to avoid server snapshot stepping during fast knockback.
		-- Tag this collision-only knockback so the Owner Client can emit
		-- targeted velocity diagnostics without logging Bomb or other sources.
		self._knockbackRemote:FireClient(victim, knockbackDirection, knockbackSpeed, "PlayerCollision", launchId, playerName(attacker))
	end)

	self._context.EventBus:On("CollisionPlayerHit", function(
		victim: Player,
		attacker: Player?,
		impactSpeed: number,
		_knockbackDirection: Vector3,
		collisionMeta: any
	)
		local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
		local attackerState = attacker and stateService and stateService:GetState(attacker) or nil

		local damage = self:ComputeCollisionDamage(attackerState or {}, impactSpeed, collisionMeta)
		damage *= self:_getConditionalPetDamageMultiplier(attacker)
		damageLog(`CollisionPlayerHit hook fired attacker={playerName(attacker)} victim={playerName(victim)} impactSpeed={impactSpeed} baseDamage={tostring(attackerState and attackerState.BaseDamage)} calculatedDamage={damage}`)

		if damage <= 0 then
			damageLog("CollisionPlayerHit aborted: calculated damage is zero")
			return
		end

		-- Player-vs-player collision knockback is emitted once by the
		-- CollisionPlayerKnockback event after CollisionService resolves the hit.
		-- Keep this ApplyDamage call damage-only so it does not produce a second impulse.
		local didApply = self:ApplyHitDamage(victim, damage, attacker, nil, {
			SuppressKnockback = true,
			SourceType = "PhysicalLauncherCollision",
		})
		damageLog(`collision hit attacker={playerName(attacker)} defender={playerName(victim)} impactSpeed={impactSpeed} damage={damage} applied={didApply}`)
		if didApply then
			self:_applyLauncherDotFromHit(victim, attacker, attackerState, collisionMeta)
			self:_applyPetCombatEffectsFromHit(victim, attacker, collisionMeta)
		end
	end)


	self._context.EventBus:On("LevelUp", function(player: Player)
		local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
		if not stateService then
			warn("[DamagePipelineService] PlayerStateService unavailable; level-up growth skipped.")
			return
		end
		stateService:ApplyLevelGrowth(player)
		self:_sendFeedback(player, "LevelUp", {})
	end)

end

function DamagePipelineService:ComputeCollisionDamage(attackerState: any, velocityMagnitude: number, collisionMeta: any?): number
	local baseDamage = math.max(attackerState.BaseDamage or BalanceConfig.BaseDamage or 0, 0)
	local speed = math.max(0, velocityMagnitude)
	local launcherMaxSpeed = math.max(
		PhysicsConfig.Launch.SpeedMin,
		collisionMeta and tonumber(collisionMeta.LauncherMaxSpeed) or 0,
		attackerState.LaunchSpeed or PhysicsConfig.Launch.SpeedMin
	)
	local speedRange = math.max(launcherMaxSpeed - PhysicsConfig.Launch.SpeedMin, 1)
	local speedRatio = math.clamp((speed - PhysicsConfig.Launch.SpeedMin) / speedRange, 0, 1)
	local intensity = 1 + (speedRatio * PhysicsConfig.Damage.CollisionIntensityMultiplier)
	local collisions = collisionMeta and math.max(0, collisionMeta.CollisionCount or 0) or 0
	local chainPenalty = math.max(0.2, 1 - (collisions * PhysicsConfig.Damage.ChainDecayPerHit))
	local initialImpactSpeed = collisionMeta and math.max(0, collisionMeta.InitialImpactSpeed or speed) or speed
	local speedDecayRatio = if initialImpactSpeed > 0 then math.clamp(speed / initialImpactSpeed, 0.3, 1) else 0.3
	local energy = collisionMeta and math.max(0, collisionMeta.LaunchEnergy or 0) or 0
	local energyScalar = energy / math.max(PhysicsConfig.Launch.EnergyMax, 1)
	local damage = baseDamage
		* (1 + energyScalar)
		* chainPenalty
		* intensity
		* speedDecayRatio
		* PhysicsConfig.Damage.BaseMultiplier
	return math.max(0, damage)
end
local function getSourceId(source: any?): string
	if typeof(source) == "Instance" then
		if source:IsA("Player") then
			return `Player:{source.UserId}`
		end
		return `{source.ClassName}:{source:GetDebugId(0)}`
	end
	return tostring(source or "World")
end

local function mergeEffectDefaults(effectConfig: EffectConfig): any
	local defaults = GameConfig.FlagConfig[effectConfig.Flag] or {}
	local merged = {}
	for key, value in pairs(defaults) do
		merged[key] = value
	end
	for key, value in pairs(effectConfig) do
		if key ~= "Flag" and value ~= nil then
			merged[key] = value
		end
	end
	return merged
end

function DamagePipelineService:_sendFeedback(player: Player, eventType: string, payload: any)
	if self._feedbackRemote then
		self._feedbackRemote:FireClient(player, {
			EventType = eventType,
			Payload = payload,
		})
	end
end

function DamagePipelineService:CanDamagePlayer(attacker: Player, victim: Player): boolean
	local teamService = ServiceResolver.Get(self._context, "TeamService")
	return not (teamService and teamService:IsFriendly(attacker, victim))
end

function DamagePipelineService:_getEquippedPetProgressions(player: Player): { any }
	local dataService = ServiceResolver.Get(self._context, "PlayerDataService")
	if not dataService then return {} end
	local owned = if typeof(dataService.GetOwnedPets) == "function" then dataService:GetOwnedPets(player) else nil
	local equipped = if typeof(dataService.GetEquippedPets) == "function" then dataService:GetEquippedPets(player) else nil
	if type(owned) ~= "table" or type(equipped) ~= "table" then
		local data = typeof(dataService.GetData) == "function" and dataService:GetData(player) or nil
		owned = data and data.OwnedPets or {}
		equipped = data and data.EquippedPets or {}
	end
	return PetStatResolver.GetEquippedProgressions(owned, equipped)
end

function DamagePipelineService:_getPetAbilityParams(player: Player, abilityId: string, paramName: string): number
	local totalValue = 0
	for _, progression in ipairs(self:_getEquippedPetProgressions(player)) do
		local definition = progression.definition
		local params = progression.abilityParams
		if type(definition) == "table" and definition.abilityId == abilityId and type(params) == "table" then
			local value = tonumber(params[paramName]) or 0
			if (abilityId == "AbsorbShield" and paramName == "absorbCapacity")
				or abilityId == "Lifesteal" then
				-- Duplicate Unicorns add shield capacity; duplicate Lifesteal Pets
				-- add their full healing percentage points.
				totalValue += value
			else
				totalValue = math.max(totalValue, value)
			end
		end
	end
	return totalValue
end

function DamagePipelineService:_getIronBodyDamageMultiplier(victim: Player): number
	-- Each equipped IronBody contributes its full damage-reduction percentage.
	local totalDamageReduction = 0
	for _, progression in ipairs(self:_getEquippedPetProgressions(victim)) do
		local definition = progression.definition
		local params = progression.abilityParams
		if type(definition) == "table"
			and definition.abilityId == "IronBody"
			and type(params) == "table" then
			local candidate = tonumber(params.damageMultiplier)
			if candidate ~= nil then
				totalDamageReduction += 1 - math.clamp(candidate, 0, 1)
			end
		end
	end
	return math.clamp(1 - totalDamageReduction, 0, 1)
end

function DamagePipelineService:_setAbsorbShieldActive(victim: Player, active: boolean, triggerCast: boolean?)
	if victim:GetAttribute("PetAbsorbShieldActive") == active then
		return
	end
	victim:SetAttribute("PetAbsorbShieldActive", active)
	if active and triggerCast == true then
		PetVisualSignal.TriggerCast(victim, "AbsorbShield")
	end
end

function DamagePipelineService:_syncAbsorbShieldState(victim: Player)
	local capacity = self:_getPetAbilityParams(victim, "AbsorbShield", "absorbCapacity")
	local refreshInterval = self:_getPetAbilityParams(victim, "AbsorbShield", "refreshInterval")
	if capacity <= 0 or refreshInterval <= 0 then
		self._absorbShieldStates[victim] = nil
		self:_setAbsorbShieldActive(victim, false, false)
		return
	end

	local shieldState = self._absorbShieldStates[victim]
	if not shieldState
		or shieldState.capacity ~= capacity
		or shieldState.refreshInterval ~= refreshInterval then
		shieldState = {
			capacity = capacity,
			remaining = capacity,
			refreshInterval = refreshInterval,
			cycleStartedAt = os.clock(),
			refreshToken = 0,
			refreshScheduled = false,
		}
		self._absorbShieldStates[victim] = shieldState
		self:_setAbsorbShieldActive(victim, true, true)
		return
	end

	self:_setAbsorbShieldActive(victim, shieldState.remaining > 0, false)
end

function DamagePipelineService:_scheduleAbsorbShieldRefresh(victim: Player, shieldState: any)
	if shieldState.refreshScheduled == true then return end
	shieldState.refreshScheduled = true
	shieldState.refreshToken = (tonumber(shieldState.refreshToken) or 0) + 1
	local refreshToken = shieldState.refreshToken
	local delaySeconds = math.max(0, shieldState.cycleStartedAt + shieldState.refreshInterval - os.clock())
	task.delay(delaySeconds, function()
		if victim.Parent == nil
			or self._absorbShieldStates[victim] ~= shieldState
			or shieldState.refreshToken ~= refreshToken then
			return
		end

		shieldState.refreshScheduled = false
		local elapsed = os.clock() - shieldState.cycleStartedAt
		if shieldState.remaining > 0 then return end
		if elapsed < shieldState.refreshInterval then
			self:_scheduleAbsorbShieldRefresh(victim, shieldState)
			return
		end

		local elapsedCycles = math.max(1, math.floor(elapsed / shieldState.refreshInterval))
		shieldState.cycleStartedAt += elapsedCycles * shieldState.refreshInterval
		shieldState.remaining = shieldState.capacity
		self:_setAbsorbShieldActive(victim, true, true)
	end)
end

function DamagePipelineService:_applyAbsorbShield(victim: Player, incomingDamage: number, bypass: boolean?): (number, number)
	local amount = math.max(0, tonumber(incomingDamage) or 0)
	if amount <= 0 then return 0, 0 end
	if bypass == true then return amount, 0 end

	self:_syncAbsorbShieldState(victim)
	local shieldState = self._absorbShieldStates[victim]
	if not shieldState then return amount, 0 end

	local now = os.clock()
	local elapsed = now - shieldState.cycleStartedAt
	if elapsed >= shieldState.refreshInterval then
		local wasDepleted = shieldState.remaining <= 0
		local elapsedCycles = math.floor(elapsed / shieldState.refreshInterval)
		shieldState.cycleStartedAt += elapsedCycles * shieldState.refreshInterval
		shieldState.remaining = shieldState.capacity
		shieldState.refreshToken += 1
		shieldState.refreshScheduled = false
		self:_setAbsorbShieldActive(victim, true, wasDepleted)
	end

	local absorbed = math.min(amount, shieldState.remaining)
	shieldState.remaining = math.max(0, shieldState.remaining - absorbed)
	if shieldState.remaining <= 0 then
		self:_setAbsorbShieldActive(victim, false, false)
		self:_scheduleAbsorbShieldRefresh(victim, shieldState)
	else
		self:_setAbsorbShieldActive(victim, true, false)
	end
	return amount - absorbed, absorbed
end

function DamagePipelineService:_showAbsorbedDamage(victim: Player, absorbedAmount: number)
	if absorbedAmount <= 0 then
		return
	end
	local playerService = ServiceResolver.Get(self._context, "PlayerService")
	local hitbox = playerService and playerService:GetHitbox(victim)
	if hitbox and playerService and typeof(playerService.ShowFloatingText) == "function" then
		playerService:ShowFloatingText(hitbox, "Absorbed", absorbedAmount)
	end
end

function DamagePipelineService:_getConditionalPetDamageMultiplier(attacker: Player?): number
	if not attacker then return 1 end
	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	local state = stateService and stateService:GetState(attacker)
	if not state then return 1 end

	local maxHP = math.max(1, tonumber(state.MaxHP) or 1)
	local healthRatio = math.clamp((tonumber(state.CurrentHP) or maxHP) / maxHP, 0, 1)
	local fullForceBonus = 0
	local lastStandBonus = 0
	for _, progression in ipairs(self:_getEquippedPetProgressions(attacker)) do
		local abilityId = progression.definition and progression.definition.abilityId
		local params = progression.abilityParams or {}
		if abilityId == "FullForce" then
			fullForceBonus += (tonumber(params.fullForceDamageBonus) or 0) * healthRatio
		elseif abilityId == "LastStand" then
			local maxBonus = tonumber(params.lastStandMaxDamageBonus) or 0
			local healthFactor = math.clamp((0.8 - healthRatio) / 0.6, 0, 1)
			lastStandBonus += maxBonus * healthFactor
		end
	end

	-- Conditional duplicate Pet bonuses stack additively, with the existing 60% cap.
	return 1 + math.clamp(fullForceBonus + lastStandBonus, 0, 0.60)
end

function DamagePipelineService:ApplyHitDamage(victim: Player, rawDamage: number, attacker: Player?, knockbackDirection: Vector3?, options: DamageOptions?): boolean
	local playerStateService = ServiceResolver.Get(self._context, "PlayerStateService")
	if not playerStateService then
		warn("[DamagePipelineService] PlayerStateService unavailable; damage skipped.")
		return false
	end
	local sourceType = options and options.SourceType or (if attacker then "LauncherCombat" else "Environment")
	local isBombDamage = sourceType == "Bomb"
	damageLog(`ApplyHitDamage entered attacker={playerName(attacker)} victim={playerName(victim)} rawDamage={rawDamage} sourceType={sourceType}`)
	if attacker and (not isCombatDamageAllowed(self._context) or ((playerStateService.IsHuman and playerStateService:IsHuman(attacker)) and not isBombDamage)) then
		damageLog("ApplyHitDamage aborted: combat phase disallows damage or attacker is Human")
		return false
	end
	local isHumanVictim = playerStateService.IsHuman and playerStateService:IsHuman(victim) or false
	if playerStateService:IsInvulnerable(victim) then
		damageLog("ApplyHitDamage aborted: victim is invulnerable")
		return false
	end

	local victimState = playerStateService:GetState(victim)
	if not victimState or not victimState.IsAlive then
		damageLog("ApplyHitDamage aborted: victim has no live PlayerState")
		return false
	end

	local allowFriendlyFire = isBombDamage and options ~= nil and options.AllowFriendlyFire == true
	if attacker and not allowFriendlyFire and not self:CanDamagePlayer(attacker, victim) then
		damageLog("ApplyHitDamage aborted: friendly fire blocked")
		return false
	end
	local boostedRawDamage = math.max(0, tonumber(rawDamage) or 0) * getDamageBoostMultiplier(playerStateService, attacker)
	local victimStats = playerStateService:GetFinalStats(victim)
	local armor = victimStats and math.clamp(victimStats.Armor or 0, 0, 0.8) or 0
	local ironBodyDamageMultiplier = self:_getIronBodyDamageMultiplier(victim)
	local humanSafeZoneMultiplier = if isHumanVictim and sourceType == "SafeZone"
		then math.clamp(tonumber(BalanceConfig.HumanSafeZoneDamageMultiplier) or 0.1, 0, 1)
		else 1
	local mitigatedAmount = math.clamp(boostedRawDamage * humanSafeZoneMultiplier * ironBodyDamageMultiplier * (1 - armor), 0, BalanceConfig.MaxDamagePerHit)
	local bypassAbsorbShield = (options ~= nil and options.BypassAbsorbShield == true)
		or sourceType == "SafeZone"
	local amount, absorbedAmount = self:_applyAbsorbShield(victim, mitigatedAmount, bypassAbsorbShield)
	self:_showAbsorbedDamage(victim, absorbedAmount)
	local hpBefore = tonumber(victimState.CurrentHP) or 0
	local didDamage = true
	if amount > 0 then
		didDamage = playerStateService:ApplyDamage(victim, amount, isHumanVictim)
	end
	if not didDamage then
		damageLog(`ApplyHitDamage aborted: PlayerStateService rejected amount={amount}`)
		return false
	end
	local victimStateAfter = playerStateService:GetState(victim)
	local actualDamage = math.max(0, hpBefore - (victimStateAfter and tonumber(victimStateAfter.CurrentHP) or hpBefore))
	local suppressFeedback = options and options.SuppressFeedback == true
	local suppressDeathHandling = options and options.SuppressDeathHandling == true

	if actualDamage > 0 and not suppressFeedback then
		self:_sendFeedback(victim, "DamageTaken", { Amount = actualDamage })
	end

	if attacker then
		if actualDamage > 0 then
			playerStateService:SetLastAttacker(victim, attacker)
			playerStateService:AddDamageDealt(attacker, actualDamage)
			if not suppressFeedback then
				self:_sendFeedback(attacker, "DamageDealt", { Amount = actualDamage })
			end
			if victimStats and attacker ~= victim and not (options and options.SuppressReflect == true) then
				local reflectPct = math.clamp(victimStats.Reflect, 0, 0.5)
				if reflectPct > 0 then
					local reflected = actualDamage * reflectPct
					local reflectedAfterIronBody = reflected * self:_getIronBodyDamageMultiplier(attacker)
					local reflectedAfterAbsorb, reflectedAbsorbed = self:_applyAbsorbShield(attacker, reflectedAfterIronBody, false)
					self:_showAbsorbedDamage(attacker, reflectedAbsorbed)
					local attackerStateBefore = playerStateService:GetState(attacker)
					local attackerHPBefore = attackerStateBefore and tonumber(attackerStateBefore.CurrentHP) or 0
					local reflectedApplied = if reflectedAfterAbsorb > 0
						then playerStateService:ApplyDamage(attacker, reflectedAfterAbsorb)
						else true
					local attackerState = playerStateService:GetState(attacker)
					local reflectedActual = math.max(0, attackerHPBefore - (attackerState and tonumber(attackerState.CurrentHP) or attackerHPBefore))
					if reflectedApplied and reflectedActual > 0 then
						self:_sendFeedback(attacker, "DamageTaken", { Amount = reflectedActual, DamageType = "Reflect" })
					end
					if reflectedApplied and attackerState and attackerState.CurrentHP <= 0 then
						self:HandlePlayerDeath(attacker)
					end
				end
			end

			if attacker ~= victim then
				local lifestealPercent = self:_getPetAbilityParams(attacker, "Lifesteal", "playerLifestealPercent")
				local attackerLifeState = playerStateService:GetState(attacker)
				if lifestealPercent > 0 and attackerLifeState and attackerLifeState.IsAlive then
					playerStateService:Heal(attacker, actualDamage * lifestealPercent)
				end
			end

			self._context.EventBus:Fire("DamageDealt", attacker, victim, actualDamage)
		end
	end

	local suppressKnockback = options and options.SuppressKnockback == true
	if knockbackDirection and not suppressKnockback then
		local playerService = ServiceResolver.Get(self._context, "PlayerService")
		local root = playerService and playerService:GetRoot(victim)
		if root and knockbackDirection.Magnitude > 0 then
			local planarKnockback = Vector3.new(knockbackDirection.X, 0, knockbackDirection.Z)
			local resolvedDirection, resolvedSpeed = resolveKnockbackDirectionAndSpeed(planarKnockback, options)
			if resolvedDirection then
				local useKnockbackState = options and options.UseKnockbackState == true
				local remainingHP = tonumber(victimStateAfter and victimStateAfter.CurrentHP) or 0
				local canApplyStatefulKnockback = actualDamage > 0 and remainingHP > 0

				-- Stateful impacts (Bomb) require a real, non-lethal HP hit. This keeps
				-- an absorbed or lethal hit from leaving a stale Knockback state behind.
				if not useKnockbackState or canApplyStatefulKnockback then
					if useKnockbackState then
						playerStateService:ForceSetMovementState(victim, GameStates.PlayerState.Knockback)
						local knockbackPolicy = if options and options.KnockbackPolicy
							then options.KnockbackPolicy
							else if sourceType == "Bomb"
								then { AllowActiveBrake = false, LockControlsUntilExit = true }
								else nil
						playerStateService:RecordKnockbackImpact(
							victim,
							resolvedDirection,
							os.clock(),
							resolvedSpeed,
							knockbackPolicy
						)
					end
					if self._knockbackRemote then
						self._knockbackRemote:FireClient(victim, resolvedDirection, resolvedSpeed)
					end
					if not suppressFeedback then
						self:_sendFeedback(victim, "Impact", { Direction = planarKnockback })
					end
				end
			end
		end
	end

	local state = playerStateService:GetState(victim)
	if not suppressDeathHandling and state and state.CurrentHP <= 0 then
		self:HandlePlayerDeath(victim)
	end
	return true
end

function DamagePipelineService:ApplyDamage(victim: Player, rawDamage: number, attacker: Player?, knockbackDirection: Vector3?, options: DamageOptions?): boolean
	local didApply = self:ApplyHitDamage(victim, rawDamage, attacker, knockbackDirection, options)
	return didApply
end

function DamagePipelineService:ApplyDoTDamage(victim: Player, rawDamage: number, source: any?, flagName: string?, options: DamageOptions?): boolean
	damageLog(`ApplyDoTDamage entered victim={playerName(victim)} source={playerName(if typeof(source) == "Instance" and source:IsA("Player") then source else nil)} flag={tostring(flagName)} rawDamage={rawDamage}`)
	local playerStateService = ServiceResolver.Get(self._context, "PlayerStateService")
	if not playerStateService then
		warn("[DamagePipelineService] PlayerStateService unavailable; DOT damage skipped.")
		return false
	end
	local sourceIsPlayer = typeof(source) == "Instance" and source:IsA("Player")
	if sourceIsPlayer and source ~= victim and not isCombatDamageAllowed(self._context) then
		damageLog("ApplyDoTDamage aborted: combat phase disallows player-sourced DoT")
		return false
	end
	if sourceIsPlayer and source ~= victim and not self:CanDamagePlayer(source, victim) then
		damageLog("ApplyDoTDamage aborted: friendly fire blocked")
		return false
	end
	local isHumanVictim = playerStateService.IsHuman and playerStateService:IsHuman(victim) or false
	if playerStateService:IsInvulnerable(victim) then
		damageLog("ApplyDoTDamage aborted: victim is invulnerable")
		return false
	end
	local initialState = playerStateService:GetState(victim)
	if not initialState or not initialState.IsAlive then
		damageLog("ApplyDoTDamage aborted: victim has no live PlayerState")
		return false
	end
	local ironBodyDamageMultiplier = self:_getIronBodyDamageMultiplier(victim)
	local humanSafeZoneMultiplier = if isHumanVictim and options ~= nil and options.SourceType == "SafeZone"
		then math.clamp(tonumber(BalanceConfig.HumanSafeZoneDamageMultiplier) or 0.1, 0, 1)
		else 1
	local damageBoostMultiplier = if sourceIsPlayer and source ~= victim then getDamageBoostMultiplier(playerStateService, source) else 1
	local rawAmount = math.max(0, rawDamage * damageBoostMultiplier * humanSafeZoneMultiplier * ironBodyDamageMultiplier)
	if rawAmount <= 0 then
		damageLog("ApplyDoTDamage aborted: amount is zero")
		return false
	end
	local bypassAbsorbShield = options ~= nil and options.BypassAbsorbShield == true
		or options ~= nil and options.SourceType == "SafeZone"
		or flagName == "LavaTrap"
	local amount, absorbedAmount = self:_applyAbsorbShield(victim, rawAmount, bypassAbsorbShield)
	self:_showAbsorbedDamage(victim, absorbedAmount)
	local hpBefore = tonumber(initialState.CurrentHP) or 0
	local didDamage = true
	if amount > 0 then
		didDamage = playerStateService:ApplyDamage(victim, amount, isHumanVictim)
	end
	if not didDamage then
		damageLog("ApplyDoTDamage aborted: PlayerStateService rejected damage")
		return false
	end
	local stateAfter = playerStateService:GetState(victim)
	local actualDamage = math.max(0, hpBefore - (stateAfter and tonumber(stateAfter.CurrentHP) or hpBefore))
	if actualDamage > 0 then
		self:_sendFeedback(victim, "DamageTaken", { Amount = actualDamage, DamageType = "DoT", Flag = flagName })
	end
	if actualDamage > 0 and typeof(source) == "Instance" and source:IsA("Player") then
		playerStateService:SetLastAttacker(victim, source)
		playerStateService:AddDamageDealt(source, actualDamage)
		self:_sendFeedback(source, "DamageDealt", { Amount = actualDamage, DamageType = "DoT", Flag = flagName })
		if source ~= victim then
			local lifestealPercent = self:_getPetAbilityParams(source, "Lifesteal", "playerLifestealPercent")
			local sourceState = playerStateService:GetState(source)
			if lifestealPercent > 0 and sourceState and sourceState.IsAlive then
				playerStateService:Heal(source, actualDamage * lifestealPercent)
			end
		end
		self._context.EventBus:Fire("DoTDamageDealt", source, victim, actualDamage, flagName)
	end
	local state = playerStateService:GetState(victim)
	if state and state.CurrentHP <= 0 then
		self:HandlePlayerDeath(victim)
	end
	damageLog(`ApplyDoTDamage success victim={playerName(victim)} flag={tostring(flagName)} amount={actualDamage} absorbed={rawAmount - amount}`)
	return true
end

function DamagePipelineService:_scheduleSlowAfterKnockback(victim: Player, source: Player, amount: number, duration: number)
	local sourceId = getSourceId(source)
	self._pendingSlowTokens[victim] = self._pendingSlowTokens[victim] or {}
	local nextToken = (self._pendingSlowTokens[victim][sourceId] or 0) + 1
	self._pendingSlowTokens[victim][sourceId] = nextToken
	task.spawn(function()
		local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
		while stateService do
			local state = stateService:GetState(victim)
			if not state or not state.IsAlive then
				return
			end
			if state.MovementState ~= GameStates.PlayerState.Knockback then
				break
			end
			task.wait(0.05)
		end
		if not self._pendingSlowTokens[victim] or self._pendingSlowTokens[victim][sourceId] ~= nextToken then
			return
		end
		local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
		if stateService then
			stateService:ApplyFlag(victim, "Slow", duration, source, {
				SlowAmount = amount,
				SourceId = sourceId,
			})
		end
	end)
end

function DamagePipelineService:_applyLauncherDotFromHit(victim: Player, attacker: Player?, attackerState: any?, _collisionMeta: any?)
	if not (attacker and attackerState) then
		return
	end
	local effectConfig = LAUNCHER_DOT_EFFECTS[attackerState.LaunchershotType or ""]
	if not effectConfig then
		return
	end
	local flagName = effectConfig.Flag
	local merged = mergeEffectDefaults(effectConfig)
	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	if not stateService then
		return
	end
	local duration = math.max(0, tonumber(merged.Duration) or 0)
	if duration <= 0 then
		return
	end
	local sourceId = getSourceId(attacker)
	stateService:ApplyFlag(victim, flagName, duration, attacker, {
		SourceId = sourceId,
		TickInterval = merged.TickInterval,
		DamagePerTick = merged.DamagePerTick,
		KnockbackTailDuration = merged.KnockbackTailDuration,
		Stackable = false,
		MaxStack = 1,
	})
	if flagName == "Poison" then
		local slowAmount = math.max(0, tonumber(merged.SlowAmount) or 0)
		local slowDuration = math.max(0, tonumber(merged.SlowDuration) or 0)
		if slowAmount > 0 and slowDuration > 0 then
			self:_scheduleSlowAfterKnockback(victim, attacker, slowAmount, slowDuration)
		end
	end
end


function DamagePipelineService:_applyPetCombatEffectsFromHit(victim: Player, attacker: Player?, _collisionMeta: any?)
	if not attacker or attacker == victim then
		return
	end
	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	local dataService = ServiceResolver.Get(self._context, "PlayerDataService")
	if not (stateService and dataService) then
		return
	end
	local owned = dataService:GetOwnedPets(attacker)
	local equipped = dataService:GetEquippedPets(attacker)
	for slot = 1, 2 do
		local instanceId = equipped[slot]
		local instance = instanceId and owned[instanceId]
		local definition = type(instance) == "table" and PetsConfig.GetByAbilityId(tostring(instance.abilityId or "")) or nil
		local combatEffect = definition and definition.combatEffect
		if combatEffect then
			local flagName = combatEffect.dotFlag or combatEffect.collisionFlag
			local effectConfig = flagName and PET_EFFECT_OVERRIDES[flagName]
			if effectConfig then
				local merged = mergeEffectDefaults(effectConfig)
				local duration = math.max(0, tonumber(combatEffect.collisionExtraDuration or merged.Duration) or 0)
				if duration > 0 then
					stateService:ApplyFlag(victim, flagName, duration, attacker, {
						SourceId = getSourceId(attacker) .. ":PetSlot" .. tostring(slot),
						AbilityId = definition.abilityId,
						PetInstanceId = instanceId,
						TickInterval = merged.TickInterval,
						DamagePerTick = merged.DamagePerTick,
						SlowAmount = merged.SlowAmount,
						KnockbackTailDuration = merged.KnockbackTailDuration,
						Stackable = false,
						MaxStack = 1,
					})
					if flagName == "Poison" then
						local slowAmount = math.max(0, tonumber(merged.SlowAmount) or 0)
						local slowDuration = math.max(0, tonumber(merged.SlowDuration) or 0)
						if slowAmount > 0 and slowDuration > 0 then
							self:_scheduleSlowAfterKnockback(victim, attacker, slowAmount, slowDuration)
						end
					end
				end
			end
		end
	end
end

function DamagePipelineService:ApplyExpPenalty(player: Player, amount: number)
	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	if not stateService then
		return
	end
	local state = stateService:GetState(player)
	if not state then
		return
	end
	stateService:TryApplyExpPenalty(player, amount)
end

function DamagePipelineService:HandlePlayerDeath(player: Player)
	local playerStateService = ServiceResolver.Get(self._context, "PlayerStateService")
	local state = playerStateService:GetState(player)
	if not state or not state.IsAlive then
		return
	end

	local playerService = ServiceResolver.Get(self._context, "PlayerService")
	if playerStateService.IsHuman and playerStateService:IsHuman(player) then
		-- Human deaths only trigger the normal character respawn. They do not
		-- increment the match death count or award a kill to the last attacker.
		playerStateService:SetAlive(player, false)
		SoundManager.StopLoop("Charge_" .. tostring(player.UserId))
		self:_sendFeedback(player, "Death", { IsHumanRespawn = true })
		self._context.EventBus:Fire("PlayerDied", player)
		playerStateService:ClearLastAttacker(player)
		if playerService and typeof(playerService.RespawnAfterDelay) == "function" then
			playerService:RespawnAfterDelay(player, 3)
		end
		return
	end

	local roundService = ServiceResolver.Get(self._context, "RoundService")
	local roundState = roundService and roundService:GetState() or nil
	local convertToHuman = playerStateService:RecordDeath(player, roundState)
	playerStateService:SetAlive(player, false)
	SoundManager.StopLoop("Charge_" .. tostring(player.UserId))
	self:_sendFeedback(player, "Death", {})
	self._context.EventBus:Fire("PlayerDied", player)

	if convertToHuman then
		playerStateService:SetActivePlayerMode(player, GameStates.PlayerMode.Human)
	end
	if playerService and typeof(playerService.RespawnAfterDelay) == "function" then
		playerService:RespawnAfterDelay(player, 3)
	end

	local killer = playerStateService:GetLastAttacker(player)
	if killer then
		self._context.EventBus:Fire("PlayerKilled", killer, player)
		if killer ~= player then
			PetVisualSignal.TriggerDance(killer)
			self:_sendFeedback(killer, "PlayerKill", { Victim = player.Name })
		end
		playerStateService:ClearLastAttacker(player)
	end
end

return DamagePipelineService
