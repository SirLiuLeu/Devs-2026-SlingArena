--!strict

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BalanceConfig = require(ReplicatedStorage.Shared.Config.BalanceConfig)
local GameStates = require(ReplicatedStorage.Shared.Constants.GameStates)
local RemoteContracts = require(ReplicatedStorage.Shared.RemoteContracts)
local LauncherMovement = require(script.Parent.LauncherMovement)
local PhysicsConfig = require(ReplicatedStorage.Shared.Config.PhysicsConfig)
local LaunchMotionModel = require(script.Parent.LaunchMotionModel)
local ServiceResolver = require(script.Parent.Parent.Infrastructure.ServiceResolver)
local SoundManager = require(ReplicatedStorage.Shared.Utils.SoundManager)

local LauncherService = {}
LauncherService.__index = LauncherService


local function chargeLoopKey(player: Player): string
	return "Charge_" .. tostring(player.UserId)
end

local function sanitizeNumber(value: number, fallback: number): number
	if value ~= value or value == math.huge or value == -math.huge then
		return fallback
	end
	return value
end

function LauncherService.ResolveAimDirection(aimDirection: Vector3): Vector3
	local planarDirection = Vector3.new(aimDirection.X, 0, aimDirection.Z)
	if planarDirection.Magnitude < PhysicsConfig.Movement.AimDeadzone then
		return Vector3.new(0, 0, -1)
	end
	return planarDirection.Unit
end

function LauncherService.ResolveLaunchDirectionFromRoot(root: BasePart): Vector3
	local forward = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	if forward.Magnitude < PhysicsConfig.Movement.AimDeadzone then
		return Vector3.new(0, 0, -1)
	end
	return forward.Unit
end

function LauncherService.ResolveLaunchDirection(root: BasePart, aimDirection: Vector3?): Vector3
	if typeof(aimDirection) == "Vector3" then
		return LauncherService.ResolveAimDirection(aimDirection)
	end
	return LauncherService.ResolveLaunchDirectionFromRoot(root)
end

local function applyRootPhysicalProperties(root: BasePart)
	root.Massless = false
	local physical = PhysicsConfig.PhysicalProperties
	root.CustomPhysicalProperties = PhysicalProperties.new(
		physical.Density,
		physical.Friction,
		physical.Elasticity,
		physical.FrictionWeight,
		physical.ElasticityWeight
	)
end

function LauncherService.GetCooldownRemaining(cooldownEndTime: number, nowTime: number): number
	local remaining = sanitizeNumber(cooldownEndTime, 0) - sanitizeNumber(nowTime, 0)
	return math.max(0, remaining)
end

function LauncherService.BuildCooldownUiState(cooldownEndTime: number, nowTime: number): { CooldownRemaining: number }
	return {
		CooldownRemaining = LauncherService.GetCooldownRemaining(cooldownEndTime, nowTime),
	}
end

local MOVEMENT_STATE = GameStates.PlayerState
function LauncherService.new(context)
	local self = setmetatable({}, LauncherService)
	self._context = context
	self._input = {}
	self._moveRateState = {}
	self._chargeState = {}
	self._releaseCooldown = {}
	self._movementControllers = {}
	self._remoteConnections = {}
	self._clientDoLaunchRemote = nil :: RemoteEvent?
	self._reportLaunchStoppedRemote = nil :: RemoteEvent?
	self._heartbeatConnection = nil
	self._warnedInvalidRoot = {}
	self._warnedHumanLauncherInterference = {}
	self._activeLaunches = {}
	self._lastKnockbackTraceAt = {} :: { [Player]: number }
	return self
end


function LauncherService:ResetPlayerRuntime(player: Player)
	SoundManager.StopLoop(chargeLoopKey(player))
	self._input[player] = nil
	self._chargeState[player] = nil
	self._activeLaunches[player] = nil
	self._releaseCooldown[player] = nil
	self._moveRateState[player] = nil
	self._lastKnockbackTraceAt[player] = nil

	local movementController = self._movementControllers[player]
	if movementController then
		movementController:Destroy()
		self._movementControllers[player] = nil
	end
end

function LauncherService:_isLauncherMode(player: Player): boolean
	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	return stateService == nil or not stateService:IsHuman(player)
end

local function resolveAlignOrientation(root: BasePart): AlignOrientation?
	local alignOrientation = root:FindFirstChild("AlignOrientation")
	if alignOrientation and alignOrientation:IsA("AlignOrientation") then
		return alignOrientation
	end
	return nil
end

function LauncherService:_getTrackedPlayers(): { any }
	local trackedPlayers = {}
	local seen = {}

	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	if stateService and typeof(stateService.GetAllStates) == "function" then
		for player in pairs(stateService:GetAllStates()) do
			if not seen[player] then
				seen[player] = true
				table.insert(trackedPlayers, player)
			end
		end
	end

	for player in pairs(self._input) do
		if not seen[player] then
			seen[player] = true
			table.insert(trackedPlayers, player)
		end
	end

	for player in pairs(self._chargeState) do
		if not seen[player] then
			seen[player] = true
			table.insert(trackedPlayers, player)
		end
	end

	if #trackedPlayers == 0 then
		for _, player in Players:GetPlayers() do
			if not seen[player] then
				seen[player] = true
				table.insert(trackedPlayers, player)
			end
		end
	end

	return trackedPlayers
end

function LauncherService:Init()
	local remotes = self._context.Remotes
	local startChargeRemote = remotes:FindFirstChild(RemoteContracts.Names.StartCharge)
	local releaseChargeRemote = remotes:FindFirstChild(RemoteContracts.Names.ReleaseCharge)
	local cancelChargeRemote = remotes:FindFirstChild(RemoteContracts.Names.CancelCharge)
	local moveRequestRemote = remotes:FindFirstChild(RemoteContracts.Names.MoveRequest)
	local requestLaunchRemote = remotes:FindFirstChild(RemoteContracts.Names.RequestLaunch)
	local clientDoLaunchRemote = remotes:FindFirstChild(RemoteContracts.Names.ClientDoLaunch)
	local reportLaunchStoppedRemote = remotes:FindFirstChild(RemoteContracts.Names.ReportLaunchStopped)

	if startChargeRemote and startChargeRemote:IsA("RemoteEvent") then
		self._remoteConnections.StartCharge = startChargeRemote.OnServerEvent:Connect(function(player, aimTarget)
			self:StartCharge(player, aimTarget)
		end)
	else
		warn(string.format("[LauncherService] Missing remote %s; charge-start listener disabled.", RemoteContracts.Names.StartCharge))
	end

	if releaseChargeRemote and releaseChargeRemote:IsA("RemoteEvent") then
		self._remoteConnections.ReleaseCharge = releaseChargeRemote.OnServerEvent:Connect(function(player, aimTarget)
			self:ReleaseCharge(player, aimTarget)
		end)
	else
		warn(string.format("[LauncherService] Missing remote %s; charge-release listener disabled.", RemoteContracts.Names.ReleaseCharge))
	end

	if cancelChargeRemote and cancelChargeRemote:IsA("RemoteEvent") then
		self._remoteConnections.CancelCharge = cancelChargeRemote.OnServerEvent:Connect(function(player)
			self:CancelCharge(player)
		end)
	else
		warn(string.format("[LauncherService] Missing remote %s; charge-cancel listener disabled.", RemoteContracts.Names.CancelCharge))
	end

	if requestLaunchRemote and requestLaunchRemote:IsA("RemoteEvent") then
		self._remoteConnections.RequestLaunch = requestLaunchRemote.OnServerEvent:Connect(function(player, payload)
			self:RequestLaunch(player, payload)
		end)
	else
		warn(string.format("[LauncherService] Missing remote %s; launch-request listener disabled.", RemoteContracts.Names.RequestLaunch))
	end

	if clientDoLaunchRemote and clientDoLaunchRemote:IsA("RemoteEvent") then
		self._clientDoLaunchRemote = clientDoLaunchRemote
	else
		warn(string.format("[LauncherService] Missing remote %s; client launch impulse disabled.", RemoteContracts.Names.ClientDoLaunch))
	end

	if reportLaunchStoppedRemote and reportLaunchStoppedRemote:IsA("RemoteEvent") then
		self._reportLaunchStoppedRemote = reportLaunchStoppedRemote
		self._remoteConnections.ReportLaunchStopped = reportLaunchStoppedRemote.OnServerEvent:Connect(function(player, payload)
			self:HandleLaunchStopped(player, payload)
		end)
	else
		warn(string.format("[LauncherService] Missing remote %s; launch-stop cleanup relies on timeout only.", RemoteContracts.Names.ReportLaunchStopped))
	end

	if moveRequestRemote and moveRequestRemote:IsA("RemoteEvent") then
		self._remoteConnections.MoveRequest = moveRequestRemote.OnServerEvent:Connect(function(player, direction, aimTarget)
			self:HandleMoveRequest(player, direction, aimTarget)
		end)
	else
		warn(string.format("[LauncherService] Missing remote %s; movement listener disabled.", RemoteContracts.Names.MoveRequest))
	end

	Players.PlayerRemoving:Connect(function(player)
		SoundManager.StopLoop(chargeLoopKey(player))
		self._input[player] = nil
		self._moveRateState[player] = nil
		self._chargeState[player] = nil
		self._releaseCooldown[player] = nil
		self._activeLaunches[player] = nil
		self._warnedInvalidRoot[player] = nil
		local movementController = self._movementControllers[player]
		if movementController then
			movementController:Destroy()
			self._movementControllers[player] = nil
		end
	end)
end

function LauncherService:_resolvePawnAndRoot(player: Player): (Model?, BasePart?)
	if not self:_isLauncherMode(player) then
		return nil, nil
	end
	local playerService = ServiceResolver.Get(self._context, "PlayerService")
	local pawn = if playerService then playerService:GetPawn(player) else nil
	if not (pawn and pawn:IsA("Model")) then
		return nil, nil
	end

	if player.Character ~= pawn then
		player.Character = pawn
	end

	local root = pawn:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		root = pawn.PrimaryPart or pawn:FindFirstChild("Hitbox", true)
	end
	if root and root:IsA("BasePart") then
		if pawn.PrimaryPart == nil then
			pawn.PrimaryPart = root
		end
		applyRootPhysicalProperties(root)
		return pawn, root
	end
	return pawn, nil
end

function LauncherService:GetLaunchState(player: Player): any?
	return self._activeLaunches[player]
end

function LauncherService:SetLaunchState(player: Player, launchState: any?)
	player:SetAttribute("LaunchValidationGraceEndsAt", 0)
	self._activeLaunches[player] = launchState
end

function LauncherService:_finishLaunch(player: Player, reason: string)
	local now = os.clock()
	self._activeLaunches[player] = nil
	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	local state = stateService and stateService:GetState(player)
	local cooldownReduction = math.max(0, tonumber(state and state.LaunchCooldownReduction) or 0)
	local recoveryDuration = math.clamp(
		PhysicsConfig.Launch.RecoveryDuration - cooldownReduction,
		0.1,
		PhysicsConfig.Launch.RecoveryDuration
	)
	local recoveryEnd = now + recoveryDuration
	self._releaseCooldown[player] = recoveryEnd
	if stateService then
		stateService:SetLastReleaseDuration(player, recoveryDuration)
		stateService:SetCooldownEndTime(player, recoveryEnd)
	end
	player:SetAttribute("LaunchValidationGraceEndsAt", 0)
	ServiceResolver.Get(self._context, "PlayerStateService"):TrySetMovementState(player, MOVEMENT_STATE.Idle)
end

function LauncherService:ValidateLaunchReport(player: Player, payload: any): (boolean, any?, string)
	local launchState = self._activeLaunches[player]
	if not launchState then
		return false, nil, "missing_launch"
	end
	if type(payload) ~= "table" or payload.launchId ~= launchState.launchId then
		return false, nil, "launch_id_mismatch"
	end
	local state = ServiceResolver.Get(self._context, "PlayerStateService"):GetState(player)
	if not state or state.MovementState ~= MOVEMENT_STATE.Launching then
		return false, nil, "not_launching"
	end
	local timestamp = if typeof(payload.timestamp) == "number" then payload.timestamp else nil
	if not timestamp then
		return false, nil, "missing_timestamp"
	end
	local now = os.clock()
	if timestamp > now + PhysicsConfig.LagCompensation.FutureToleranceSeconds or now - timestamp > PhysicsConfig.LagCompensation.MaxAcceptedLatencySeconds then
		return false, nil, "timestamp_out_of_window"
	end
	local observedSpeed = if typeof(payload.observedSpeed) == "number" then payload.observedSpeed else 0
	local reportedVelocity = if typeof(payload.velocity) == "Vector3" then payload.velocity else Vector3.zero
	local reportedSpeed = math.max(Vector3.new(reportedVelocity.X, 0, reportedVelocity.Z).Magnitude, observedSpeed)
	if reportedSpeed ~= reportedSpeed or reportedSpeed == math.huge or reportedSpeed == -math.huge then
		return false, nil, "invalid_speed"
	end
	local ceiling = launchState.maxReportSpeed or PhysicsConfig.Collision.MaxAllowedSpeed
	if reportedSpeed > ceiling then
		return false, nil, "speed_above_launch_ceiling"
	end
	return true, launchState, "ok"
end

function LauncherService:RegisterLaunchDamageTarget(player: Player, targetKey: string): boolean
	local launchState = self._activeLaunches[player]
	if not launchState or type(targetKey) ~= "string" or targetKey == "" then
		return false
	end
	launchState.damageTargets = launchState.damageTargets or {}
	if launchState.damageTargets[targetKey] then
		return false
	end
	if (launchState.damageTargetCount or 0) >= PhysicsConfig.Launch.MaxDamageTargetsPerLaunch then
		return false
	end
	launchState.damageTargets[targetKey] = true
	launchState.damageTargetCount = (launchState.damageTargetCount or 0) + 1
	return true
end

function LauncherService:RegisterLaunchKnockbackTarget(player: Player, targetKey: string): boolean
	local launchState = self._activeLaunches[player]
	if not launchState or type(targetKey) ~= "string" or targetKey == "" then
		return false
	end
	launchState.knockbackTargets = launchState.knockbackTargets or {}
	if launchState.knockbackTargets[targetKey] then
		return false
	end
	if (launchState.knockbackTargetCount or 0) >= PhysicsConfig.Launch.MaxKnockbackTargetsPerLaunch then
		return false
	end
	launchState.knockbackTargets[targetKey] = true
	launchState.knockbackTargetCount = (launchState.knockbackTargetCount or 0) + 1
	return true
end

function LauncherService:Start()
	if self._heartbeatConnection then
		self._heartbeatConnection:Disconnect()
		self._heartbeatConnection = nil
	end

	self._heartbeatConnection = RunService.Heartbeat:Connect(function(dt)
		self:_stepMovement(dt)
		self:_stepMovementStates(dt)
	end)
end

function LauncherService:_isRoundPlaying(): boolean
	local roundService = ServiceResolver.Get(self._context, "RoundService")
	if not roundService then
		return false
	end
	local roundState = roundService:GetState()
	return roundState == GameStates.MapRoundState.EarlyGame or roundState == GameStates.MapRoundState.FinalPhase
end

function LauncherService:_canControl(player: Player): boolean
	local roundService = ServiceResolver.Get(self._context, "RoundService")
	local playerService = ServiceResolver.Get(self._context, "PlayerService")
	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	if not roundService or not playerService or not stateService then
		return false
	end
	local roundState = roundService:GetState()
	local canControlForRound = false
	if roundState == GameStates.MapRoundState.Awaits
		or roundState == GameStates.MapRoundState.EarlyGame
		or roundState == GameStates.MapRoundState.FinalPhase
		or roundState == GameStates.MapRoundState.RoundEnd
	then
		canControlForRound = roundService:IsPlayerQueued(player)
	elseif roundState == GameStates.MapRoundState.Lobby then
		canControlForRound = true
	end
	if not canControlForRound then
		return false
	end
	if not playerService:IsAlive(player) then
		return false
	end
	if stateService:IsHuman(player) then
		return false
	end
	if stateService:IsStunned(player) then
		return false
	end
	return true
end

function LauncherService:HandleMoveRequest(player: Player, moveInput: Vector3, _aimDirection: Vector3?)
	if typeof(moveInput) ~= "Vector3" then
		return
	end

	local now = os.clock()
	local rateLimiter = ServiceResolver.Get(self._context, "RateLimiter")
	if rateLimiter and not rateLimiter:Allow(RemoteContracts.Names.MoveRequest, tostring(player.UserId), 1, now) then
		return
	end

	if not RemoteContracts.Validate(RemoteContracts.Names.MoveRequest, moveInput) then
		return
	end
	local state = ServiceResolver.Get(self._context, "PlayerStateService"):GetState(player)
	local planar = Vector3.new(moveInput.X, 0, moveInput.Z)
	local storedInput = if planar.Magnitude > 1 then planar.Unit else planar
	if state and state.MovementState == MOVEMENT_STATE.Knockback then
		self._input[player] = storedInput
		self._moveRateState[player] = now
		return
	end

	if not self:_canControl(player) then
		self._input[player] = Vector3.zero
		return
	end

	if not state or state.IsTeleporting then
		self._input[player] = Vector3.zero
		return
	end
	if state.MovementState == MOVEMENT_STATE.Charging then
		self._input[player] = Vector3.zero
		return
	end

	self._input[player] = storedInput
	self._moveRateState[player] = now
end

function LauncherService:StartCharge(player: Player, aimDirection: Vector3)
	if not RemoteContracts.Validate(RemoteContracts.Names.StartCharge, aimDirection) then
		return
	end
	if not self:_canControl(player) then
		return
	end

	local now = os.clock()
	local cooldownUntil = self._releaseCooldown[player] or 0
	if now < cooldownUntil then
		return
	end

	local _, root = self:_resolvePawnAndRoot(player)
	local state = ServiceResolver.Get(self._context, "PlayerStateService"):GetState(player)
	if not root or not state then
		return
	end
	if state.MovementState == MOVEMENT_STATE.Charging
		or state.MovementState == MOVEMENT_STATE.Launching
	then
		return
	end
	if self._chargeState[player] then
		return
	end

	local direction = LauncherService.ResolveLaunchDirection(root, aimDirection)

	if not ServiceResolver.Get(self._context, "PlayerStateService"):TrySetMovementState(player, MOVEMENT_STATE.Charging) then
		warn(string.format("[LauncherService] StartCharge rejected for %s from %s", player.Name, tostring(state.MovementState)))
		return
	end
	self._chargeState[player] = {
		chargeStartTime = now,
		aimDirection = direction,
	}
	ServiceResolver.Get(self._context, "PlayerStateService"):SetCharging(player, true, 0)
	self._context.EventBus:Fire("ChargeStarted", player)
	SoundManager.PlayLoop("SFX_ChargeLoop", chargeLoopKey(player), root)
end

function LauncherService:_authorizeLaunch(player: Player, aimDirection: Vector3, clientLaunchSpeed: number?, clientLaunchDirection: Vector3?, clientChargeRatio: number?)
	if not self:_canControl(player) then
		self._chargeState[player] = nil
		SoundManager.StopLoop(chargeLoopKey(player))
		return
	end
	local chargeState = self._chargeState[player]
	if not chargeState then
		SoundManager.StopLoop(chargeLoopKey(player))
		return
	end
	local _, root = self:_resolvePawnAndRoot(player)
	local state = ServiceResolver.Get(self._context, "PlayerStateService"):GetState(player)
	if not root or not state then
		self._chargeState[player] = nil
		SoundManager.StopLoop(chargeLoopKey(player))
		return
	end
	if not root:IsA("BasePart") or root.Anchored or root.AssemblyMass <= 0 then
		self._chargeState[player] = nil
		SoundManager.StopLoop(chargeLoopKey(player))
		return
	end

	local launchDirectionPlanar = chargeState.aimDirection
	if typeof(clientLaunchDirection) == "Vector3" then
		local providedDirection = LauncherService.ResolveAimDirection(clientLaunchDirection)
		if providedDirection.Magnitude >= PhysicsConfig.Launch.DirectionDeadzone then
			launchDirectionPlanar = providedDirection
		end
	elseif typeof(aimDirection) == "Vector3" then
		local providedDirection = LauncherService.ResolveAimDirection(aimDirection)
		if providedDirection.Magnitude >= PhysicsConfig.Launch.DirectionDeadzone then
			launchDirectionPlanar = providedDirection
		end
	end
	chargeState.aimDirection = launchDirectionPlanar

	local now = os.clock()
	local chargeRatio = if typeof(clientChargeRatio) == "number" then math.clamp(clientChargeRatio, 0, 1) else LaunchMotionModel.ComputeChargeRatio(chargeState.chargeStartTime, now)
	local launcherMaxSpeed = state.LaunchSpeed or PhysicsConfig.Launch.SpeedMax
	local launchState = LaunchMotionModel.BuildState(launchDirectionPlanar, chargeRatio, now, player, launcherMaxSpeed)
	if typeof(clientLaunchSpeed) == "number" and clientLaunchSpeed > 0 then
		launchState.initialSpeed = math.min(clientLaunchSpeed, PhysicsConfig.Launch.SpeedMax)
		launchState.currentSpeed = launchState.initialSpeed
	end
	launchState.launcherMaxSpeed = launcherMaxSpeed
	local launchId = HttpService:GenerateGUID(false)

	launchState.launchId = launchId
	launchState.maxEndsAt = now + PhysicsConfig.Launch.MaxLaunchDuration
	launchState.maxReportSpeed = math.min(
		PhysicsConfig.Collision.MaxAllowedSpeed,
		math.max(
			launchState.initialSpeed * PhysicsConfig.Launch.SpeedCeilingMultiplier,
			launchState.initialSpeed + PhysicsConfig.Launch.SpeedCeilingPadding
		)
	)
	launchState.damageTargets = {}
	launchState.damageTargetCount = 0
	launchState.knockbackTargets = {}
	launchState.knockbackTargetCount = 0

	local movementController = self._movementControllers[player]
	if movementController then
		movementController:DisableLocomotion(true)
	end

	if root:GetNetworkOwner() ~= player then
		root:SetNetworkOwner(player)
	end

	if not ServiceResolver.Get(self._context, "PlayerStateService"):TrySetMovementState(player, MOVEMENT_STATE.Launching) then
		warn(string.format("[LauncherService] Launch rejected for %s from %s", player.Name, tostring(state.MovementState)))
		self._chargeState[player] = nil
		SoundManager.StopLoop(chargeLoopKey(player))
		ServiceResolver.Get(self._context, "PlayerStateService"):SetCharging(player, false, chargeRatio)
		return
	end

	self._activeLaunches[player] = launchState
	state.CurrentVelocity = launchState.direction * launchState.initialSpeed
	ServiceResolver.Get(self._context, "PlayerStateService"):SetCharging(player, false, chargeRatio)
	player:SetAttribute("LaunchValidationGraceEndsAt", 0)

	local launchRemote = self._clientDoLaunchRemote
	if launchRemote then
		launchRemote:FireClient(player, launchState.direction, launchState.initialSpeed, root.AssemblyMass, launchId)
	end

	SoundManager.StopLoop(chargeLoopKey(player))
	SoundManager.Play("SFX_LaunchRelease", root.Position)
	self._context.EventBus:Fire("LauncherLaunched", player, chargeRatio, launchState)
	if chargeRatio >= PhysicsConfig.Charge.MaxChargeRatioThreshold then
		self._context.EventBus:Fire("MaxChargeReleased", player, BalanceConfig.MaxChargeSelfDamage)
	end

	self._chargeState[player] = nil
	self._releaseCooldown[player] = 0
	ServiceResolver.Get(self._context, "PlayerStateService"):SetLastReleaseDuration(player, 0)
	ServiceResolver.Get(self._context, "PlayerStateService"):SetCooldownEndTime(player, 0)
end

function LauncherService:CancelCharge(player: Player)
	if not RemoteContracts.Validate(RemoteContracts.Names.CancelCharge) then
		return
	end
	SoundManager.StopLoop(chargeLoopKey(player))

	local state = ServiceResolver.Get(self._context, "PlayerStateService"):GetState(player)
	self._chargeState[player] = nil
	if state and state.MovementState == MOVEMENT_STATE.Charging then
		ServiceResolver.Get(self._context, "PlayerStateService"):TrySetMovementState(player, MOVEMENT_STATE.Idle)
	end
	ServiceResolver.Get(self._context, "PlayerStateService"):SetCharging(player, false, 0)
	ServiceResolver.Get(self._context, "PlayerStateService"):SetLastReleaseDuration(player, 0)
	ServiceResolver.Get(self._context, "PlayerStateService"):SetCooldownEndTime(player, 0)
end

function LauncherService:RequestLaunch(player: Player, payload: any)
	if not RemoteContracts.Validate(RemoteContracts.Names.RequestLaunch, payload) then
		return
	end
	self:_authorizeLaunch(player, payload.aimTarget, payload.launchSpeed, payload.launchDirection, payload.chargeRatio)
end

function LauncherService:ReleaseCharge(player: Player, aimDirection: Vector3)
	if not RemoteContracts.Validate(RemoteContracts.Names.ReleaseCharge, aimDirection) then
		return
	end
	self:_authorizeLaunch(player, aimDirection, nil, nil, nil)
end

function LauncherService:HandleLaunchStopped(player: Player, payload: any)
	if not RemoteContracts.Validate(RemoteContracts.Names.ReportLaunchStopped, payload) then
		return
	end
	local launchState = self._activeLaunches[player]
	if not launchState or payload.launchId ~= launchState.launchId then
		return
	end
	local observedSpeed = if typeof(payload.observedSpeed) == "number" then payload.observedSpeed else 0
	if observedSpeed > PhysicsConfig.Launch.StopSpeed + PhysicsConfig.Launch.SpeedCeilingPadding then
		return
	end
	self:_finishLaunch(player, "client_stopped")
end

function LauncherService:_setAutomaticRotation(root: BasePart, enabled: boolean): AlignOrientation?
	local alignOrientation = resolveAlignOrientation(root)
	if not alignOrientation then
		return nil
	end
	alignOrientation.Enabled = enabled
	if enabled then
		alignOrientation.Responsiveness = PhysicsConfig.Movement.RotationResponsiveness
	end
	return alignOrientation
end

local function smoothstep(value: number): number
	local clamped = math.clamp(value, 0, 1)
	return clamped * clamped * (3 - 2 * clamped)
end

local function resolveKnockbackRotation(
	state: any,
	travelDirection: Vector3,
	now: number
): (number, number, number, number)
	local impactSpeed = math.max(0, tonumber(state.KnockbackInitialSpeed) or 0)
	local lowSpeed = PhysicsConfig.Collision.KnockbackRotationLowSpeed
	local highSpeed = math.max(
		PhysicsConfig.Collision.KnockbackRotationHighSpeed,
		lowSpeed + 0.001
	)
	local intensity = smoothstep((impactSpeed - lowSpeed) / (highSpeed - lowSpeed))

	local hitTimestamp = if typeof(state.KnockbackHitTimestamp) == "number" then state.KnockbackHitTimestamp else now
	local decaySeconds = math.max(PhysicsConfig.Collision.KnockbackTwistDecaySeconds, 0.001)
	local elapsed = math.max(0, now - hitTimestamp)
	local settle = math.exp(-elapsed / decaySeconds)
	local overshoot = 1 + (intensity * PhysicsConfig.Collision.KnockbackRotationOvershootScale)

	local signedAngle = 0
	local impactNormal = state.KnockbackImpactNormal
	local planarTravel = Vector3.new(travelDirection.X, 0, travelDirection.Z)
	if typeof(impactNormal) == "Vector3" and planarTravel.Magnitude >= PhysicsConfig.Movement.AimDeadzone then
		local planarNormal = Vector3.new(impactNormal.X, 0, impactNormal.Z)
		if planarNormal.Magnitude >= PhysicsConfig.Movement.AimDeadzone then
			local crossY = planarNormal.Unit:Cross(planarTravel.Unit).Y
			local dot = math.clamp(planarNormal.Unit:Dot(planarTravel.Unit), -1, 1)
			signedAngle = math.atan(crossY, dot)
		end
	end

	local glancingScale = math.abs(math.sin(signedAngle))
	local baseTwist = math.clamp(
		signedAngle * glancingScale,
		-PhysicsConfig.Collision.KnockbackMaxTwistRadians,
		PhysicsConfig.Collision.KnockbackMaxTwistRadians
	)
	local twistScale = PhysicsConfig.Collision.KnockbackRotationMinTwistScale
		+ ((1 - PhysicsConfig.Collision.KnockbackRotationMinTwistScale) * intensity)
	local twist = baseTwist * twistScale * settle * overshoot

	-- A small backward pitch is present even on soft impacts; harder hits add a
	-- stronger lean and glancing hits add a brief lateral roll before settling.
	local leanScale = 0.2 + (0.8 * intensity)
	local pitch = -PhysicsConfig.Collision.KnockbackRotationMaxPitchRadians * leanScale * settle * overshoot
	local roll = -math.sin(signedAngle)
		* PhysicsConfig.Collision.KnockbackRotationMaxRollRadians
		* intensity
		* settle
		* overshoot

	local targetResponsiveness = PhysicsConfig.Collision.KnockbackRotationMinResponsiveness
		+ ((PhysicsConfig.Collision.KnockbackRotationMaxResponsiveness
			- PhysicsConfig.Collision.KnockbackRotationMinResponsiveness) * intensity)
	local defaultResponsiveness = PhysicsConfig.Movement.RotationResponsiveness
	local responsiveness = defaultResponsiveness
		+ ((targetResponsiveness - defaultResponsiveness) * settle)

	return twist, pitch, roll, responsiveness
end

function LauncherService:_applyPlanarRotation(
	root: BasePart,
	direction: Vector3,
	twistRadians: number?,
	pitchRadians: number?,
	rollRadians: number?,
	responsiveness: number?
)
	-- Server-owned orientation path: this is the only code that updates AlignOrientation.CFrame.
	local desiredPlanar = Vector3.new(direction.X, 0, direction.Z)
	if desiredPlanar.Magnitude < PhysicsConfig.Movement.AimDeadzone then
		return
	end

	local alignOrientation = self:_setAutomaticRotation(root, true)
	if not alignOrientation then
		return
	end
	local baseCFrame = CFrame.lookAt(root.Position, root.Position + desiredPlanar.Unit, Vector3.yAxis)
	alignOrientation.Responsiveness = math.max(
		0,
		responsiveness or PhysicsConfig.Movement.RotationResponsiveness
	)
	alignOrientation.CFrame = baseCFrame * CFrame.Angles(
		pitchRadians or 0,
		twistRadians or 0,
		rollRadians or 0
	)
end

function LauncherService:_stepMovement(dt: number)
	for _, player in self:_getTrackedPlayers() do
		if not self:_isLauncherMode(player) then
			self:ResetPlayerRuntime(player)
			continue
		end
		local root = ServiceResolver.Get(self._context, "PlayerService"):GetRoot(player)
		local input = self._input[player] or Vector3.zero
		if root then
			self:_applyRootVelocity(player, root, input, dt)
		else
			local movementController = self._movementControllers[player]
			if movementController then
				movementController:Destroy()
				self._movementControllers[player] = nil
			end
		end
	end
end

function LauncherService:_getMovementController(player: Player, root: BasePart)
	if not self:_isLauncherMode(player) then
		return nil
	end
	local movementController = self._movementControllers[player]
	if movementController and movementController._root ~= root then
		movementController:Destroy()
		movementController = nil
	end
	if not movementController then
		movementController = LauncherMovement.new(root)
		self._movementControllers[player] = movementController
	end
	return movementController
end

local function resolveMovementSpeed(state): number
	local speed = math.max(state.MoveSpeed or PhysicsConfig.Movement.MoveSpeed, 0)
	local slowFlag = state.ActiveFlags and state.ActiveFlags.Slow
	if slowFlag then
		local slowAmount = math.max(0, slowFlag.SlowAmount or PhysicsConfig.Movement.SlowPerStack)
		speed *= math.max(0, 1 - slowAmount)
	end
	return speed
end

function LauncherService:_applyRootVelocity(player: Player, root: BasePart, input: Vector3, dt: number)
	if not self:_isLauncherMode(player) then
		self:ResetPlayerRuntime(player)
		return
	end

	if root.Anchored then
		root.Anchored = false
		if root.Anchored then
			if not self._warnedInvalidRoot[player] then
				self._warnedInvalidRoot[player] = true
				warn(string.format("[LauncherService] Root anchored; movement blocked for %s (%s)",
					player.Name, root:GetFullName()))
			end
			return
		end
	end

	local state = ServiceResolver.Get(self._context, "PlayerStateService"):GetState(player)
	if not state or state.ActivePlayerMode == GameStates.PlayerMode.Human then
		self:ResetPlayerRuntime(player)
		return
	end

	self._warnedInvalidRoot[player] = nil

	if state.MovementState == MOVEMENT_STATE.Launching then
		local launchState = self._activeLaunches[player]
		if launchState and typeof(launchState.direction) == "Vector3" then
			local planarVelocity = Vector3.new(root.AssemblyLinearVelocity.X, 0, root.AssemblyLinearVelocity.Z)
			local facingDirection = if planarVelocity.Magnitude >= PhysicsConfig.Launch.StopSpeed
				then planarVelocity.Unit
				else launchState.direction
			self:_applyPlanarRotation(root, facingDirection)
		end
		if root:GetNetworkOwner() ~= player then
			root:SetNetworkOwner(player)
		end
		return
	end

	local movementController = self:_getMovementController(player, root)
	if not movementController then
		return
	end
	local moveDirection = Vector3.zero
	if input.Magnitude > PhysicsConfig.Movement.InputDeadzone then
		moveDirection = input
	end

	if state.MovementState == MOVEMENT_STATE.Charging then
		movementController:DisableLocomotion(false)
		local chargeState = self._chargeState[player]
		if chargeState and typeof(chargeState.aimDirection) == "Vector3" then
			self:_applyPlanarRotation(root, chargeState.aimDirection)
		end
		return
	end
	if state.MovementState == MOVEMENT_STATE.Knockback then
		-- Knockback uses server network ownership so the impulse and decay have
		-- a single physics authority throughout the state.
		if root:GetNetworkOwner() ~= nil then
			local ownershipOk, ownershipError = pcall(function()
				root:SetNetworkOwner(nil)
			end)
			if not ownershipOk then
				warn(string.format("[LauncherService] Could not retain server network ownership during knockback for %s: %s", player.Name, tostring(ownershipError)))
			end
		end
		movementController:DisableLocomotion(true)
		local velocity = root.AssemblyLinearVelocity
		local planarVelocity = Vector3.new(velocity.X, 0, velocity.Z)
		local planarSpeed = planarVelocity.Magnitude
		if planarSpeed >= PhysicsConfig.Movement.AimDeadzone then
			local decayPerSecond = PhysicsConfig.Knockback.PassiveDecayPerSecond
			local now = os.clock()
			local inputDot: number? = nil
			local activeBrakeApplied = false
			if now >= (state.KnockbackStunEndsAt or 0) and moveDirection.Magnitude >= PhysicsConfig.Knockback.MinBrakeInputMagnitude then
				local dot = moveDirection.Unit:Dot(planarVelocity.Unit)
				inputDot = dot
				if dot < PhysicsConfig.Knockback.OpposingDotThreshold then
					local opposition = math.clamp(-dot, 0, 1)
					decayPerSecond += PhysicsConfig.Knockback.ActiveBrakeDecayPerSecond * opposition
					activeBrakeApplied = true
				end
			end
			local decay = math.exp(-math.max(decayPerSecond, 0) * math.max(dt, 0))
			local newPlanarVelocity = planarVelocity * decay
			root.AssemblyLinearVelocity = Vector3.new(newPlanarVelocity.X, velocity.Y, newPlanarVelocity.Z)

			if now - (self._lastKnockbackTraceAt[player] or 0) >= 0.15 then
				self._lastKnockbackTraceAt[player] = now
				local owner = root:GetNetworkOwner()
				local linearVelocity = root:FindFirstChild("LinearVelocity")
				local alignOrientation = root:FindFirstChild("AlignOrientation")
				local afterVelocity = root.AssemblyLinearVelocity
				print(string.format(
					"[KB_TRACE][LauncherService] stage=knockback_velocity_write player=%s root=%s dt=%.4f before=%s after=%s beforePlanarSpeed=%.3f afterPlanarSpeed=%.3f moveDirection=%s inputDot=%s activeBrake=%s decayPerSecond=%.3f decayFactor=%.5f owner=%s mass=%.3f linearVelocityEnabled=%s alignOrientationEnabled=%s",
					player.Name,
					root:GetFullName(),
					dt,
					tostring(velocity),
					tostring(afterVelocity),
					planarSpeed,
					Vector3.new(afterVelocity.X, 0, afterVelocity.Z).Magnitude,
					tostring(moveDirection),
					tostring(inputDot),
					tostring(activeBrakeApplied),
					decayPerSecond,
					decay,
					owner and owner.Name or "Server/None",
					root.AssemblyMass,
					tostring(linearVelocity and linearVelocity:IsA("LinearVelocity") and linearVelocity.Enabled or false),
					tostring(alignOrientation and alignOrientation:IsA("AlignOrientation") and alignOrientation.Enabled or false)
				))
			end

			if newPlanarVelocity.Magnitude >= PhysicsConfig.Movement.AimDeadzone then
				local knockbackDirection = newPlanarVelocity.Unit
				local twist, pitch, roll, responsiveness = resolveKnockbackRotation(state, knockbackDirection, now)
				self:_applyPlanarRotation(root, knockbackDirection, twist, pitch, roll, responsiveness)
			else
				self:_setAutomaticRotation(root, true)
			end
		else
			local now = os.clock()
			if now - (self._lastKnockbackTraceAt[player] or 0) >= 0.15 then
				self._lastKnockbackTraceAt[player] = now
				local owner = root:GetNetworkOwner()
				print(string.format(
					"[KB_TRACE][LauncherService] stage=knockback_zero_speed player=%s root=%s velocity=%s planarSpeed=%.3f moveDirection=%s owner=%s mass=%.3f",
					player.Name,
					root:GetFullName(),
					tostring(velocity),
					planarSpeed,
					tostring(moveDirection),
					owner and owner.Name or "Server/None",
					root.AssemblyMass
				))
			end
			self:_setAutomaticRotation(root, true)
		end
		return
	end

	if root:GetNetworkOwner() ~= player then
		root:SetNetworkOwner(player)
	end

	if moveDirection.Magnitude < PhysicsConfig.Movement.InputDeadzone then
		movementController:SetSpeed(resolveMovementSpeed(state))
		movementController:Move(Vector3.zero, dt)
		if state.MovementState ~= MOVEMENT_STATE.Idle then
			ServiceResolver.Get(self._context, "PlayerStateService"):TrySetMovementState(player, MOVEMENT_STATE.Idle)
		end
		return
	end

	movementController:SetSpeed(resolveMovementSpeed(state))
	movementController:Move(moveDirection.Unit, dt)
	self:_applyPlanarRotation(root, moveDirection.Unit)
	if state.MovementState ~= MOVEMENT_STATE.Moving then
		ServiceResolver.Get(self._context, "PlayerStateService"):TrySetMovementState(player, MOVEMENT_STATE.Moving)
	end
end

--[[
	_stepMovementStates keeps server-authoritative launch/knockback lifecycle cleanup.
	Launch motion remains client-impulse physics; knockback exits are forced only
	after validated timeout or stop-speed evidence.
]]
function LauncherService:_restorePlayerNetworkOwnership(player: Player)
	local playerService = ServiceResolver.Get(self._context, "PlayerService")
	local root = playerService and playerService:GetRoot(player)
	if not root or root.Anchored or root:GetNetworkOwner() == player then
		return
	end

	local ownershipOk, ownershipError = pcall(function()
		root:SetNetworkOwner(player)
	end)
	if ownershipOk then
		print(string.format(
			"[KB_TRACE][LauncherService] stage=network_owner_restored player=%s root=%s owner=%s",
			player.Name,
			root:GetFullName(),
			player.Name
		))
	else
		warn(string.format("[LauncherService] Could not restore network ownership for %s: %s", player.Name, tostring(ownershipError)))
	end
end

function LauncherService:_stepKnockbackState(player: Player, state: any, now: number, resumeState: string)
	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	if not stateService then return end

	if typeof(state.KnockbackMaxEndsAt) == "number" and state.KnockbackMaxEndsAt > 0 and now >= state.KnockbackMaxEndsAt then
		warn(string.format("[LauncherService] Knockback timeout for %s", player.Name))
		stateService:ForceSetMovementState(player, resumeState)
		self:_restorePlayerNetworkOwnership(player)
		return
	end

	local knockbackStartTime = if typeof(state.KnockbackStartTime) == "number" and state.KnockbackStartTime > 0 then state.KnockbackStartTime else now
	if state.KnockbackStartTime ~= knockbackStartTime then
		state.KnockbackStartTime = knockbackStartTime
	end
	if now - knockbackStartTime < PhysicsConfig.Collision.KnockbackGraceSeconds then
		state.KnockbackStopEvidenceFrames = 0
		return
	end

	local playerService = ServiceResolver.Get(self._context, "PlayerService")
	local root = playerService and playerService:GetRoot(player)
	local velocity = root and root.AssemblyLinearVelocity or Vector3.zero
	local horizontalSpeed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
	if horizontalSpeed < PhysicsConfig.Collision.KnockbackStopSpeed then
		state.KnockbackStopEvidenceFrames = (state.KnockbackStopEvidenceFrames or 0) + 1
	else
		state.KnockbackStopEvidenceFrames = 0
	end

	if (state.KnockbackStopEvidenceFrames or 0) >= PhysicsConfig.Collision.KnockbackStopEvidenceFramesRequired then
		stateService:ForceSetMovementState(player, resumeState)
		self:_restorePlayerNetworkOwnership(player)
	end
end

function LauncherService:_stepMovementStates(_dt: number)
	local now = os.clock()
	for _, player in self:_getTrackedPlayers() do
		local state = ServiceResolver.Get(self._context, "PlayerStateService"):GetState(player)
		if not state then
			self._chargeState[player] = nil
			SoundManager.StopLoop(chargeLoopKey(player))
			continue
		end
		if state.ActivePlayerMode == GameStates.PlayerMode.Human then
			self._chargeState[player] = nil
			SoundManager.StopLoop(chargeLoopKey(player))
			-- Human mode uses the native character controller, not LauncherMovement.
			-- Still complete the shared Knockback state lifecycle so it cannot stick.
			if state.MovementState == MOVEMENT_STATE.Knockback then
				self:_stepKnockbackState(player, state, now, MOVEMENT_STATE.Human)
			else
				self:_restorePlayerNetworkOwnership(player)
			end
			continue
		end
		if self._chargeState[player] and (state.IsCharging ~= true or state.MovementState ~= MOVEMENT_STATE.Charging) then
			self._chargeState[player] = nil
			SoundManager.StopLoop(chargeLoopKey(player))
		end

		local launchState = self._activeLaunches[player]
		if state.MovementState == MOVEMENT_STATE.Launching and launchState then
			if now >= (launchState.maxEndsAt or math.huge) then
				self:_finishLaunch(player, string.format("hard_timeout (max=%.1fs)", PhysicsConfig.Launch.MaxLaunchDuration))
			end
		elseif state.MovementState == MOVEMENT_STATE.Knockback then
			self:_stepKnockbackState(player, state, now, MOVEMENT_STATE.Idle)
		end

		local cooldownUntil = self._releaseCooldown[player] or 0
		if cooldownUntil > 0 and now >= cooldownUntil then
			self._releaseCooldown[player] = 0
			ServiceResolver.Get(self._context, "PlayerStateService"):SetCooldownEndTime(player, 0)
			ServiceResolver.Get(self._context, "PlayerStateService"):SetLastReleaseDuration(player, 0)
		end
	end
end

return LauncherService
