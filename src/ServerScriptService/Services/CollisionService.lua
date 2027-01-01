--!strict

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundManager = require(ReplicatedStorage.Shared.Utils.SoundManager)

local BalanceConfig = require(ReplicatedStorage.Shared.Config.BalanceConfig)
local PhysicsConfig = require(ReplicatedStorage.Shared.Config.PhysicsConfig)
local RemoteContracts = require(ReplicatedStorage.Shared.RemoteContracts)
local CombatCollision = require(ReplicatedStorage.Shared.Utils.CombatCollision)
local CollisionValidation = require(script.Parent.Helpers.CollisionValidation)
local ServiceResolver = require(script.Parent.Infrastructure.ServiceResolver)

local CollisionService = {}
CollisionService.__index = CollisionService


local MAX_REPORT_AGE_SECONDS = PhysicsConfig.LagCompensation.MaxAcceptedLatencySeconds
local MAX_REPORT_FUTURE_SECONDS = PhysicsConfig.LagCompensation.FutureToleranceSeconds

local function isLauncherMovementControlling(root: BasePart): boolean
	local linearVelocity = root:FindFirstChild("LinearVelocity")
	return linearVelocity ~= nil and linearVelocity:IsA("LinearVelocity") and linearVelocity.Enabled
end

function CollisionService.new(context)
	local self = setmetatable({}, CollisionService)
	self._context = context
	self._lastWallCollision = {}
	self._lastWallSfxAt = {} :: { [Player]: number }
	self._selfBounceRemote = context.Remotes:FindFirstChild(RemoteContracts.Names.ApplySelfBounce) :: RemoteEvent?
	self._warnedMissingSelfBounceRemote = false
	return self
end

function CollisionService:Init()
	RunService.Heartbeat:Connect(function(dt)
		self:_applyDragAndBounce(dt)
	end)
	self:_bindClockSync()
	self:_bindClientCollisionReports()
	Players.PlayerRemoving:Connect(function(player)
		self._lastWallCollision[player] = nil
		self._lastWallSfxAt[player] = nil
	end)
end

function CollisionService:_bindClockSync()
	local requestRemote = self._context.Remotes:FindFirstChild(RemoteContracts.Names.ClockSyncRequest)
	local responseRemote = self._context.Remotes:FindFirstChild(RemoteContracts.Names.ClockSyncResponse)
	if not (requestRemote and requestRemote:IsA("RemoteEvent") and responseRemote and responseRemote:IsA("RemoteEvent")) then
		warn("[Validation Result] failure reason=clock_sync_remotes_unavailable")
		return
	end
	requestRemote.OnServerEvent:Connect(function(player, clientSendTime)
		if not RemoteContracts.Validate(RemoteContracts.Names.ClockSyncRequest, clientSendTime) then
			return
		end
		responseRemote:FireClient(player, {
			ClientSendTime = clientSendTime,
			ServerCurrentTime = os.clock(),
		})
	end)
end

function CollisionService:_applyDragAndBounce(dt: number)
	local playerService = ServiceResolver.Get(self._context, "PlayerService")
	if not playerService then
		return
	end

	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	for _, player in Players:GetPlayers() do
		local root = playerService:GetRoot(player)
		local hitbox = if typeof(playerService.GetHitbox) == "function"
			then (playerService:GetHitbox(player) or root)
			else root
		if not (root and hitbox and playerService:IsAlive(player)) then
			continue
		end

		if stateService and stateService.IsHuman and stateService:IsHuman(player) then
			continue
		end
		local playerState = stateService and stateService:GetState(player)
		local movementState = playerState and playerState.MovementState
		local isLaunching = movementState == "Launching"
		local isNormalLocomotion = movementState == "Moving" or movementState == "Idle"

		if isNormalLocomotion or isLauncherMovementControlling(root) then
			continue
		end

		local velocity = root.AssemblyLinearVelocity
		local pos = hitbox.Position
		local arenaLimit = PhysicsConfig.World.MaxArenaRadius - PhysicsConfig.World.ArenaWallPadding
		local horizontal = Vector3.new(velocity.X, 0, velocity.Z)

		-- Wall bounce only applies while locomotion is not actively controlling velocity.
		local hitWall = false
		if math.abs(pos.X) > arenaLimit then
			horizontal = Vector3.new(
				-horizontal.X * PhysicsConfig.World.WallRestitution,
				0,
				horizontal.Z * PhysicsConfig.World.WallTangentialDamping
			)
			hitWall = true
		end
		if math.abs(pos.Z) > arenaLimit then
			horizontal = Vector3.new(
				horizontal.X * PhysicsConfig.World.WallTangentialDamping,
				0,
				-horizontal.Z * PhysicsConfig.World.WallRestitution
			)
			hitWall = true
		end
		if hitWall then
			local now = os.clock()
			if not self._lastWallCollision[player]
				or now - self._lastWallCollision[player] >= PhysicsConfig.World.WallCollisionCooldown
			then
				self._lastWallCollision[player] = now
				root.AssemblyLinearVelocity = Vector3.new(horizontal.X, velocity.Y, horizontal.Z)

				local soundCooldown = math.max(0.05, tonumber(PhysicsConfig.World.WallCollisionCooldown) or 0.2)
				if not isLaunching and now - (self._lastWallSfxAt[player] or 0) >= soundCooldown then
					self._lastWallSfxAt[player] = now
					SoundManager.Play("SFX_Wall_Hit", hitbox.Position)
				end
				self._context.EventBus:Fire("CollisionDetected", "Wall", player, nil,
					{ Speed = horizontal.Magnitude })
			end
			continue
		end

		-- Both Launching and Knockback remain client-owned; keep the server's
		-- generic drag writer away from these client-simulated states.
		if isLaunching or movementState == "Knockback" then
			continue
		end

		-- Drag is reserved for other physics-driven states after locomotion releases velocity control.
		local dragFactor = math.max(0, 1 - (PhysicsConfig.World.LinearDragPerSecond * dt))
		horizontal = horizontal * dragFactor
		if horizontal.Magnitude < PhysicsConfig.World.StopSpeed then
			horizontal = Vector3.zero
		end
		root.AssemblyLinearVelocity = Vector3.new(horizontal.X, velocity.Y, horizontal.Z)
	end
end

local function getCollisionKey(playerA: Player, playerB: Player): string
	return if playerA.UserId < playerB.UserId
		then `{playerA.UserId}:{playerB.UserId}`
		else `{playerB.UserId}:{playerA.UserId}`
end

local function getHorizontalVelocity(root: BasePart): Vector3
	local velocity = root.AssemblyLinearVelocity
	return Vector3.new(velocity.X, 0, velocity.Z)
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

local function playerName(player: Player?): string
	return player and player.Name or "nil"
end

local function logValidation(ok: boolean, reason: string)
	print(`[Validation Result] {if ok then "success" else "failure"} reason={reason}`)
end

function CollisionService:_validatePlayerReport(
	player: Player, payload: any
): CollisionValidation.ValidationResult
	if typeof(payload.timestamp) ~= "number" or typeof(payload.hitPosition) ~= "Vector3" then
		return { Ok = false, Reason = "invalid timestamp or hitPosition", Details = nil, Root = nil, TargetPart = nil, TargetPlayer = nil, Normal = Vector3.new(1, 0, 0), ReportVelocity = Vector3.zero, Speed = 0 }
	end

	local now = os.clock()
	if payload.timestamp > now + MAX_REPORT_FUTURE_SECONDS or now - payload.timestamp > MAX_REPORT_AGE_SECONDS then
		return { Ok = false, Reason = `stale or future report: now={now} timestamp={payload.timestamp}`, Details = nil, Root = nil, TargetPart = nil, TargetPlayer = nil, Normal = Vector3.new(1, 0, 0), ReportVelocity = Vector3.zero, Speed = 0 }
	end

	local playerService = ServiceResolver.Get(self._context, "PlayerService")
	local defender = Players:GetPlayerByUserId(payload.targetUserId)
	local targetHitbox = defender and playerService and playerService:GetHitbox(defender)
	if not (defender and targetHitbox) then
		return { Ok = false, Reason = "missing defender hitbox", Details = nil, Root = nil, TargetPart = nil, TargetPlayer = nil, Normal = Vector3.new(1, 0, 0), ReportVelocity = Vector3.zero, Speed = 0 }
	end
	return CollisionValidation.ValidateAttackerTarget(self._context, player, {
		Kind = "Player",
		Player = defender,
		Part = targetHitbox,
		RadiusPadding = 0,
		RequiresLaunching = true,
	}, payload)
end

function CollisionService:_resolveClientPlayerHit(player: Player, payload: any)
	local launcherService = ServiceResolver.Get(self._context, "LauncherService")
	if not (launcherService and typeof(launcherService.ValidateLaunchReport) == "function") then
		logValidation(false, "missing_launcher_service")
		return
	end

	local launchOk, launchState, launchReason = launcherService:ValidateLaunchReport(player, payload)
	if not launchOk or not launchState then
		logValidation(false, launchReason or "invalid_launch")
		return
	end

	local validation = self:_validatePlayerReport(player, payload)
	local defender = validation.TargetPlayer
	local attackerRoot = validation.Root
	local defenderRoot = validation.TargetPart
	if not (validation.Ok and defender and attackerRoot and defenderRoot) then
		logValidation(false, validation.Reason or "validation_failed")
		return
	end

	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	if not stateService then
		logValidation(false, "missing_state_service")
		return
	end
	if stateService.IsHuman and stateService:IsHuman(player) then
		logValidation(false, "blocked_human_attacker")
		return
	end

	local damagePipelineService = ServiceResolver.Get(self._context, "DamagePipelineService")
	-- Team rules gate the damage channel only. A same-team contact can still
	-- resolve a physical knockback when its collision response is strong enough.
	local damageAllowed = true
	if damagePipelineService and typeof(damagePipelineService.CanDamagePlayer) == "function" then
		damageAllowed = damagePipelineService:CanDamagePlayer(player, defender)
	end

	local attackerVelocity = validation.ReportVelocity.Magnitude > 0
		and validation.ReportVelocity
		or getHorizontalVelocity(attackerRoot)
	local defenderVelocity = getHorizontalVelocity(defenderRoot)
	local collisionResult = CombatCollision.ResolvePlayerCollision(attackerVelocity, defenderVelocity, validation.Normal)

	print(string.format(
		"[CollisionVelocity][Calculate][Input] launchId=%s attacker=%s defender=%s attackerBefore=%s defenderBefore=%s normal=%s closingSpeed=%.2f normalSpeed=%.2f tangentialSpeed=%.2f angleFactor=%.3f attackerTarget=%s defenderRaw=%s",
		tostring(payload.launchId),
		player.Name,
		defender.Name,
		formatVelocity(attackerVelocity),
		formatVelocity(defenderVelocity),
		formatVelocity(validation.Normal),
		collisionResult.ClosingSpeed,
		collisionResult.NormalSpeed,
		collisionResult.TangentialSpeed,
		collisionResult.AngleFactor,
		formatVelocity(collisionResult.AttackerVelocity),
		formatVelocity(collisionResult.DefenderVelocity)
	))

	-- Damage and knockback are both based on normal closing speed, not total travel speed.
	local impactSpeed = collisionResult.ClosingSpeed
	if impactSpeed < PhysicsConfig.Collision.RealHitMinClosingSpeed then
		logValidation(false, "impact_speed_below_threshold")
		return
	end
	local attackerState = stateService:GetState(player)
	local defenderState = stateService:GetState(defender)
	if not attackerState or not defenderState then
		logValidation(false, "missing_participant_state")
		return
	end

	local attackerAbsoluteSpeed = attackerVelocity.Magnitude
	local attackerWeightMultiplier = math.clamp(tonumber(player:GetAttribute("PetTitanWeightMultiplier")) or 1, 1, 1.5)
	local defenderWeightMultiplier = math.clamp(tonumber(defender:GetAttribute("PetTitanWeightMultiplier")) or 1, 1, 1.5)
	local attackerWeight = math.max(1, tonumber(attackerState.Weight) or 100) * attackerWeightMultiplier
	local defenderWeight = math.max(1, tonumber(defenderState.Weight) or 100) * defenderWeightMultiplier
	local weightFactor = math.min(1.4, attackerWeight / defenderWeight)

	local defenderOut = collisionResult.DefenderVelocity
	local maxDefenderOutSpeed = attackerAbsoluteSpeed * PhysicsConfig.Collision.DefenderVelocityTransferScale
	if defenderOut.Magnitude > maxDefenderOutSpeed then
		defenderOut = if maxDefenderOutSpeed > 0 then defenderOut.Unit * maxDefenderOutSpeed else Vector3.zero
	end
	local defenderOutAfterTransferCap = defenderOut

	local outgoingKnockbackMultiplier = tonumber(player:GetAttribute("PetOutgoingKnockbackMultiplier")) or 1
	local incomingKnockbackMultiplier = tonumber(defender:GetAttribute("PetIncomingKnockbackMultiplier")) or 1
	defenderOut *= math.max(0, outgoingKnockbackMultiplier) * math.max(0, incomingKnockbackMultiplier) * weightFactor
	if defenderOut.Magnitude > BalanceConfig.MaxVelocity then
		defenderOut = defenderOut.Unit * BalanceConfig.MaxVelocity
	end

	local shouldKnockback = defenderOut.Magnitude >= PhysicsConfig.Collision.KnockbackMinActivationSpeed
	print(string.format(
		"[CollisionVelocity][Calculate][Final] launchId=%s attacker=%s defender=%s attackerTarget=%s defenderRaw=%s defenderAfterTransferCap=%s defenderFinal=%s weightFactor=%.3f outgoingMultiplier=%.3f incomingMultiplier=%.3f knockbackThreshold=%.2f shouldKnockback=%s",
		tostring(payload.launchId),
		player.Name,
		defender.Name,
		formatVelocity(collisionResult.AttackerVelocity),
		formatVelocity(collisionResult.DefenderVelocity),
		formatVelocity(defenderOutAfterTransferCap),
		formatVelocity(defenderOut),
		weightFactor,
		math.max(0, outgoingKnockbackMultiplier),
		math.max(0, incomingKnockbackMultiplier),
		PhysicsConfig.Collision.KnockbackMinActivationSpeed,
		tostring(shouldKnockback)
	))
	local now = os.clock()

	local dedupeService = ServiceResolver.Get(self._context, "HitCooldownDedupe")
	local hitKey = `${payload.launchId}:${defender.UserId}`
	local dedupeCooldown = math.max(PhysicsConfig.Launch.MaxLaunchDuration, PhysicsConfig.Collision.Cooldown)

	-- Physical response is independent of damage and Defender knockback quotas.
	-- A valid Player contact must still redirect the Attacker even when one or
	-- both gameplay-effect channels have exhausted their per-launch limits.
	local attackerResponseRegistered = false
	if dedupeService then
		attackerResponseRegistered = dedupeService:TryAcquire(
			"LaunchPlayerResponse",
			hitKey,
			dedupeCooldown,
			now
		)
	else
		-- Keep duplicate protection even if the shared dedupe service is unavailable.
		launchState.responseTargets = launchState.responseTargets or {}
		local responseTargetKey = tostring(defender.UserId)
		if not launchState.responseTargets[responseTargetKey] then
			launchState.responseTargets[responseTargetKey] = true
			attackerResponseRegistered = true
		end
	end

	local attackerResponseSent = false
	if attackerResponseRegistered and self._selfBounceRemote and self._selfBounceRemote:IsA("RemoteEvent") then
		self._selfBounceRemote:FireClient(player, collisionResult.AttackerVelocity, payload.launchId)
		attackerResponseSent = true
	elseif attackerResponseRegistered and not self._warnedMissingSelfBounceRemote then
		self._warnedMissingSelfBounceRemote = true
		warn("[CollisionService] ApplySelfBounce RemoteEvent is missing; Attacker collision response cannot be replicated.")
	end

	-- Resolve each outcome independently, including dedupe and per-launch quota:
	-- - damage eligibility/quota cannot suppress a valid physical knockback;
	-- - knockback eligibility/quota cannot suppress a valid damage hit.
	local damageRegistered = false
	if damageAllowed then
		local damageDedupeAcquired = not dedupeService or dedupeService:TryAcquire(
			"LaunchPlayerDamage",
			hitKey,
			dedupeCooldown,
			now
		)
		if damageDedupeAcquired then
			damageRegistered = launcherService:RegisterLaunchDamageTarget(player, tostring(defender.UserId))
			if not damageRegistered then
				logValidation(false, "launch_damage_target_limit_or_duplicate")
			end
		else
			logValidation(false, "duplicate_launch_damage_target")
		end
	end

	local knockbackRegistered = false
	if shouldKnockback then
		local knockbackDedupeAcquired = not dedupeService or dedupeService:TryAcquire(
			"LaunchPlayerKnockback",
			hitKey,
			dedupeCooldown,
			now
		)
		if knockbackDedupeAcquired then
			knockbackRegistered = launcherService:RegisterLaunchKnockbackTarget(player, tostring(defender.UserId))
			if not knockbackRegistered then
				logValidation(false, "launch_knockback_target_limit_or_duplicate")
			end
		else
			logValidation(false, "duplicate_launch_knockback_target")
		end
	end
	local shouldApplyKnockback = shouldKnockback and knockbackRegistered

	print(string.format(
		"[CollisionVelocity][Route] launchId=%s attacker=%s defender=%s attackerResponseRegistered=%s attackerResponseSent=%s defenderKnockbackEligible=%s defenderKnockbackRegistered=%s defenderKnockbackQueued=%s attackerAssembly=%s attackerOwner=%s defenderAssembly=%s defenderOwner=%s",
		tostring(payload.launchId),
		player.Name,
		defender.Name,
		tostring(attackerResponseRegistered),
		tostring(attackerResponseSent),
		tostring(shouldKnockback),
		tostring(knockbackRegistered),
		tostring(shouldApplyKnockback),
		getAssemblyRoot(attackerRoot):GetFullName(),
		getAssemblyOwnerName(attackerRoot),
		getAssemblyRoot(defenderRoot):GetFullName(),
		getAssemblyOwnerName(defenderRoot)
	))

	if not damageRegistered and not shouldApplyKnockback and not attackerResponseSent then
		logValidation(false, "no_collision_effect_channel_available")
		return
	end

	logValidation(true, string.format(
		"contact_resolved attackerResponse=%s damage=%s defenderKnockback=%s friendly=%s",
		tostring(attackerResponseSent),
		tostring(damageRegistered),
		tostring(shouldApplyKnockback),
		tostring(not damageAllowed)
	))
	-- Impact audio belongs to the physical contact, not the damage pipeline.
	SoundManager.Play("SFX_ImpactLauncher", defenderRoot.Position)

	if shouldApplyKnockback then
		stateService:ForceSetMovementState(defender, "Knockback")
		if typeof(stateService.RecordKnockbackImpact) == "function" then
			stateService:RecordKnockbackImpact(defender, validation.Normal, now, defenderOut.Magnitude)
		end
	end

	local launcherMaxSpeed = math.max(PhysicsConfig.Launch.SpeedMin, tonumber(attackerState.LaunchSpeed) or 0)
	-- The first collision's reference speed is its normal impact speed. Using
	-- total launch speed here would re-apply the glancing-angle penalty in DamagePipeline.
	local initialImpactSpeed = impactSpeed
	local transferEnergy = impactSpeed

	if shouldApplyKnockback then
		-- Keep only the requested comparison log for a resolved physical knockback.
		print(string.format(
			"[KnockbackForce] attacker=%s attackerSpeed=%.3f defender=%s transferredSpeed=%.3f",
			player.Name,
			attackerAbsoluteSpeed,
			defender.Name,
			defenderOut.Magnitude
		))

		local gameplayFeedbackRemote = self._context.Remotes:FindFirstChild(RemoteContracts.Names.GameplayFeedback)
		if gameplayFeedbackRemote and gameplayFeedbackRemote:IsA("RemoteEvent") then
			gameplayFeedbackRemote:FireClient(defender, {
				EventType = "CollisionCameraShake",
				Payload = {
					ImpactSpeed = impactSpeed,
					AngleFactor = collisionResult.AngleFactor,
					NormalSpeed = collisionResult.NormalSpeed,
					ImpactNormal = validation.Normal,
				},
			})
		end
	end

	self._context.EventBus:Fire("CollisionDetected", "Launcher", player, defender, {
		Speed = impactSpeed,
		ImpactNormal = validation.Normal,
		AngleFactor = collisionResult.AngleFactor,
		NormalSpeed = collisionResult.NormalSpeed,
		TangentialSpeed = collisionResult.TangentialSpeed,
		AttackerAbsoluteSpeed = attackerAbsoluteSpeed,
		LauncherMaxSpeed = launcherMaxSpeed,
		AttackerResponseApplied = attackerResponseSent,
		DamageEligible = damageAllowed,
		DamageRegistered = damageRegistered,
		KnockbackApplied = shouldApplyKnockback,
		FriendlyContact = not damageAllowed,
	})

	-- CollisionPlayerHit is the damage lane; offensive collision pet procs
	-- must never be dispatched for a friendly-team physical contact.
	if damageRegistered then
		self._context.EventBus:Fire("CollisionPlayerHit", defender, player, impactSpeed, validation.Normal, {
			SourceType = "PhysicalLauncherCollision",
			ImpactNormal = validation.Normal,
			ImpactSpeed = impactSpeed,
			AngleFactor = collisionResult.AngleFactor,
			NormalSpeed = collisionResult.NormalSpeed,
			TangentialSpeed = collisionResult.TangentialSpeed,
			InitialImpactSpeed = initialImpactSpeed,
			AttackerAbsoluteSpeed = attackerAbsoluteSpeed,
			CollisionCount = 0,
			LaunchEnergy = transferEnergy,
			LauncherMaxSpeed = launcherMaxSpeed,
			TransferredEnergy = transferEnergy,
			TransferredVelocity = defenderOut.Magnitude,
			TransferredVelocityVector = defenderOut,
		})
	end

	if shouldApplyKnockback then
		self._context.EventBus:Fire("CollisionPlayerKnockback", defender, player, defenderOut, {
			LaunchId = payload.launchId,
			ImpactNormal = validation.Normal,
			ImpactSpeed = impactSpeed,
			InitialImpactSpeed = initialImpactSpeed,
			AttackerAbsoluteSpeed = attackerAbsoluteSpeed,
			TransferredEnergy = transferEnergy,
			WeightFactor = weightFactor,
			KnockbackSpeedCap = BalanceConfig.MaxVelocity,
		})
	end
end

function CollisionService:_bindClientCollisionReports()
	local remote = self._context.Remotes:FindFirstChild(RemoteContracts.Names.ReportCollision)
	if not (remote and remote:IsA("RemoteEvent")) then
		return
	end
	remote.OnServerEvent:Connect(function(player, payload)
		local rateLimiter = ServiceResolver.Get(self._context, "RateLimiter")
		if rateLimiter and not rateLimiter:Allow(RemoteContracts.Names.ReportCollision, tostring(player.UserId)) then
			logValidation(false, "rate_limited")
			return
		end
		if not RemoteContracts.Validate(RemoteContracts.Names.ReportCollision, payload) then
			logValidation(false, "contract_validation_failed")
			return
		end
		self:_resolveClientPlayerHit(player, payload)
	end)
end

return CollisionService
