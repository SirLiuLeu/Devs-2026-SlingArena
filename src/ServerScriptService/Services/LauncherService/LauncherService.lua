--!strict

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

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

-- These validators must be declared before ResolveAimDirection so the function
-- closes over the local helpers rather than resolving a missing global.
local function isFiniteNumber(value: number): boolean
	return value == value and value ~= math.huge and value ~= -math.huge
end

local function isFiniteVector3(value: Vector3): boolean
	return typeof(value) == "Vector3"
		and isFiniteNumber(value.X)
		and isFiniteNumber(value.Y)
		and isFiniteNumber(value.Z)
end

function LauncherService.ResolveAimDirection(aimDirection: Vector3): Vector3
	if not isFiniteVector3(aimDirection) then
		return Vector3.new(0, 0, -1)
	end
	local planarDirection = Vector3.new(aimDirection.X, 0, aimDirection.Z)
	local maxComponent = math.max(math.abs(planarDirection.X), math.abs(planarDirection.Z))
	if maxComponent <= 0 then
		return Vector3.new(0, 0, -1)
	end
	local scaledDirection = planarDirection / maxComponent
	if maxComponent * scaledDirection.Magnitude < PhysicsConfig.Movement.AimDeadzone then
		return Vector3.new(0, 0, -1)
	end
	return scaledDirection.Unit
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
	root.RootPriority = 127
	if root.CustomPhysicalProperties == nil then
		local physical = PhysicsConfig.PhysicalProperties
		root.CustomPhysicalProperties = PhysicalProperties.new(
			physical.Density,
			physical.Friction,
			physical.Elasticity,
			physical.FrictionWeight,
			physical.ElasticityWeight
		)
	end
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

local function setRootNetworkOwner(root: BasePart, owner: Player?): boolean
	if not root.Parent or root.Anchored then
		return false
	end
	-- A nil owner must be explicitly assigned to disable automatic ownership migration.
	if owner ~= nil and root:GetNetworkOwner() == owner then
		return true
	end
	local canSetOk, canSet = pcall(function()
		return root:CanSetNetworkOwnership()
	end)
	if not canSetOk or canSet ~= true then
		return false
	end
	local success = pcall(function()
		root:SetNetworkOwner(owner)
	end)
	return success
end

function LauncherService.new(context)
	local self = setmetatable({}, LauncherService)
	self._context = context
	self._input = {}
	self._knockbackBrakeInput = {}
	self._knockbackOwnedRoot = {}
	self._chargeState = {}
	self._releaseCooldown = {}
	self._movementControllers = {}
	self._remoteConnections = {}
	self._clientDoLaunchRemote = nil :: RemoteEvent?
	self._heartbeatConnection = nil
	self._playerRemovingConnection = nil :: RBXScriptConnection?
	self._warnedInvalidRoot = {}
	self._activeLaunches = {}
	return self
end


function LauncherService:ResetPlayerRuntime(player: Player)
	SoundManager.StopLoop(chargeLoopKey(player))
	self._input[player] = nil
	self._knockbackBrakeInput[player] = nil
	self._chargeState[player] = nil
	self._activeLaunches[player] = nil
	self._releaseCooldown[player] = nil
	local previousKnockbackRoot = self._knockbackOwnedRoot[player]
	if previousKnockbackRoot then
		setRootNetworkOwner(previousKnockbackRoot, player)
	end
	self._knockbackOwnedRoot[player] = nil
	self._warnedInvalidRoot[player] = nil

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

	if moveRequestRemote and moveRequestRemote:IsA("RemoteEvent") then
		self._remoteConnections.MoveRequest = moveRequestRemote.OnServerEvent:Connect(function(player, direction, aimTarget)
			self:HandleMoveRequest(player, direction, aimTarget)
		end)
	else
		warn(string.format("[LauncherService] Missing remote %s; movement listener disabled.", RemoteContracts.Names.MoveRequest))
	end

	self._playerRemovingConnection = Players.PlayerRemoving:Connect(function(player)
		self:ResetPlayerRuntime(player)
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

	local root = pawn:FindFirstChild("PhysicsRoot") or pawn:FindFirstChild("PhysicsRoot", true)
	if not (root and root:IsA("BasePart")) then
		-- Match PlayerService's legacy fallback order so an old pawn continues
		-- using its pre-existing PrimaryPart/Hitbox rather than switching to HRP.
		root = pawn:FindFirstChild("Hitbox", true) or pawn.PrimaryPart or pawn:FindFirstChild("HumanoidRootPart")
	end
	if root and root:IsA("BasePart") then
		pawn.PrimaryPart = root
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
	if stateService and state then
		state.CurrentVelocity = Vector3.zero
		stateService:SetLastReleaseDuration(player, recoveryDuration)
		stateService:SetCooldownEndTime(player, recoveryEnd)
		if state.MovementState == MOVEMENT_STATE.Launching then
			stateService:ForceSetMovementState(player, MOVEMENT_STATE.Idle)
		end
	end
	player:SetAttribute("LaunchValidationGraceEndsAt", 0)
	self:_restorePlayerNetworkOwnership(player)
	local _ = reason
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

function LauncherService:Destroy()
	if self._heartbeatConnection then
		self._heartbeatConnection:Disconnect()
		self._heartbeatConnection = nil
	end
	if self._playerRemovingConnection then
		self._playerRemovingConnection:Disconnect()
		self._playerRemovingConnection = nil
	end
	for _, connection in pairs(self._remoteConnections) do
		connection:Disconnect()
	end
	table.clear(self._remoteConnections)
	for player in pairs(self._movementControllers) do
		self:ResetPlayerRuntime(player)
	end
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

function LauncherService:_getKnockbackBrakeGate(player: Player, state: any): any
	local hitTimestamp = tonumber(state.KnockbackHitTimestamp) or tonumber(state.KnockbackStartTime) or 0
	local gate = self._knockbackBrakeInput[player]
	if not gate or gate.HitTimestamp ~= hitTimestamp then
		gate = { HitTimestamp = hitTimestamp, Armed = false }
		self._knockbackBrakeInput[player] = gate
		self._input[player] = Vector3.zero
	end
	return gate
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
	local maxComponent = math.max(math.abs(planar.X), math.abs(planar.Z))
	local storedInput = planar
	if maxComponent > 1 then
		storedInput = (planar / maxComponent).Unit
	elseif planar.Magnitude > 1 then
		storedInput = planar.Unit
	end
	if state and state.MovementState == MOVEMENT_STATE.Knockback then
		if state.KnockbackAllowActiveBrake ~= false then
			local gate = self:_getKnockbackBrakeGate(player, state)
			if storedInput.Magnitude <= PhysicsConfig.Movement.InputDeadzone then
				gate.Armed = true
				self._input[player] = Vector3.zero
			elseif gate.Armed then
				self._input[player] = storedInput
			else
				-- Ignore input that was already held when Knockback began.
				self._input[player] = Vector3.zero
			end
		else
			-- Bomb knockback cannot be shortened or redirected by movement input.
			self._knockbackBrakeInput[player] = nil
			self._input[player] = Vector3.zero
		end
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
end

function LauncherService:_cancelCharge(player: Player, resumeState: string?): boolean
	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	local state = stateService and stateService:GetState(player)
	local hasCharge = self._chargeState[player] ~= nil
		or (state ~= nil and state.MovementState == MOVEMENT_STATE.Charging)
	if not hasCharge then
		return false
	end

	self._chargeState[player] = nil
	SoundManager.StopLoop(chargeLoopKey(player))
	if stateService and state then
		if state.MovementState == MOVEMENT_STATE.Charging then
			local targetState = resumeState or MOVEMENT_STATE.Idle
			if not stateService:TrySetMovementState(player, targetState) then
				stateService:ForceSetMovementState(player, targetState)
			end
		end
		stateService:SetCharging(player, false, 0)
	end
	if self._context.EventBus then
		self._context.EventBus:Fire("ChargeCancelled", player)
	end
	return true
end

function LauncherService:StartCharge(player: Player, aimDirection: Vector3)
	if not RemoteContracts.Validate(RemoteContracts.Names.StartCharge, aimDirection) then
		return
	end
	if not self:_canControl(player) then
		return
	end

	local now = os.clock()
	if now < (self._releaseCooldown[player] or 0) then
		return
	end

	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	local _, root = self:_resolvePawnAndRoot(player)
	local state = stateService and stateService:GetState(player)
	if not (stateService and root and state) or state.IsTeleporting then
		return
	end
	if state.MovementState == MOVEMENT_STATE.Charging
		or state.MovementState == MOVEMENT_STATE.Launching
		or state.MovementState == MOVEMENT_STATE.Knockback
	then
		return
	end
	if self._chargeState[player] then
		return
	end

	local direction = LauncherService.ResolveLaunchDirection(root, aimDirection)
	if not stateService:TrySetMovementState(player, MOVEMENT_STATE.Charging) then
		warn(string.format("[LauncherService] StartCharge rejected for %s from %s", player.Name, tostring(state.MovementState)))
		return
	end

	self._chargeState[player] = {
		chargeStartTime = now,
		aimDirection = direction,
	}
	stateService:SetCharging(player, true, 0)
	self._context.EventBus:Fire("ChargeStarted", player)
	SoundManager.PlayLoop("SFX_ChargeLoop", chargeLoopKey(player), root)
end

function LauncherService:_authorizeLaunch(player: Player, aimDirection: Vector3)
	if not self:_canControl(player) then
		self:_cancelCharge(player)
		return
	end

	local chargeState = self._chargeState[player]
	if not chargeState then
		return
	end

	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	local state = stateService and stateService:GetState(player)
	local _, root = self:_resolvePawnAndRoot(player)
	if not (stateService and state and root)
		or state.MovementState ~= MOVEMENT_STATE.Charging
		or state.IsCharging ~= true
		or state.IsTeleporting
	then
		self:_cancelCharge(player)
		return
	end
	if root.Anchored or root.AssemblyMass <= 0 then
		self:_cancelCharge(player)
		return
	end
	if not self._clientDoLaunchRemote then
		warn(string.format("[LauncherService] Cannot launch %s: ClientDoLaunch remote is missing.", player.Name))
		self:_cancelCharge(player)
		return
	end

	local launchDirection = LauncherService.ResolveLaunchDirection(root, aimDirection)
	chargeState.aimDirection = launchDirection

	-- The charge clock and launch speed are server-owned.
	local now = os.clock()
	local chargeRatio = LaunchMotionModel.ComputeChargeRatio(chargeState.chargeStartTime, now)
	local launcherMaxSpeed = tonumber(state.LaunchSpeed) or PhysicsConfig.Launch.SpeedMax
	local launchState = LaunchMotionModel.BuildState(
		launchDirection,
		chargeRatio,
		now,
		player,
		launcherMaxSpeed
	)
	launchState.launcherMaxSpeed = launcherMaxSpeed
	launchState.launchId = HttpService:GenerateGUID(false)
	launchState.maxEndsAt = now + PhysicsConfig.Launch.MaxLaunchDuration
	launchState.maxReportSpeed = math.min(
		PhysicsConfig.Collision.MaxAllowedSpeed,
		math.max(
			launchState.initialSpeed * PhysicsConfig.Launch.SpeedCeilingMultiplier,
			launchState.initialSpeed + PhysicsConfig.Launch.SpeedCeilingPadding
		)
	)
	launchState.stopEvidenceFrames = 0
	launchState.damageTargets = {}
	launchState.damageTargetCount = 0
	launchState.knockbackTargets = {}
	launchState.knockbackTargetCount = 0

	if not stateService:TrySetMovementState(player, MOVEMENT_STATE.Launching) then
		warn(string.format("[LauncherService] Launch rejected for %s from %s", player.Name, tostring(state.MovementState)))
		self:_cancelCharge(player)
		return
	end
	if not setRootNetworkOwner(root, player) then
		warn(string.format("[LauncherService] Could not assign launch network ownership for %s.", player.Name))
		self._activeLaunches[player] = nil
		self._chargeState[player] = nil
		SoundManager.StopLoop(chargeLoopKey(player))
		state.CurrentVelocity = Vector3.zero
		stateService:SetCharging(player, false, 0)
		stateService:ForceSetMovementState(player, MOVEMENT_STATE.Idle)
		if self._context.EventBus then
			self._context.EventBus:Fire("ChargeCancelled", player)
		end
		return
	end

	local movementController = self._movementControllers[player]
	if movementController then
		movementController:DisableLocomotion(true)
	end

	self._activeLaunches[player] = launchState
	state.CurrentVelocity = launchState.direction * launchState.initialSpeed
	stateService:SetCharging(player, false, chargeRatio)
	player:SetAttribute("LaunchValidationGraceEndsAt", 0)
	self._clientDoLaunchRemote:FireClient(
		player,
		launchState.direction,
		launchState.initialSpeed,
		root.AssemblyMass,
		launchState.launchId
	)

	SoundManager.StopLoop(chargeLoopKey(player))
	SoundManager.Play("SFX_LaunchRelease", root.Position)
	self._context.EventBus:Fire("LauncherLaunched", player, chargeRatio, launchState)

	self._chargeState[player] = nil
	self._releaseCooldown[player] = 0
	stateService:SetLastReleaseDuration(player, 0)
	stateService:SetCooldownEndTime(player, 0)
end

function LauncherService:CancelCharge(player: Player)
	if RemoteContracts.Validate(RemoteContracts.Names.CancelCharge) then
		self:_cancelCharge(player)
	end
end

function LauncherService:RequestLaunch(player: Player, payload: any)
	if not RemoteContracts.Validate(RemoteContracts.Names.RequestLaunch, payload) then
		return
	end
	self:_authorizeLaunch(player, payload.aimTarget)
end

function LauncherService:ReleaseCharge(player: Player, aimDirection: Vector3)
	if not RemoteContracts.Validate(RemoteContracts.Names.ReleaseCharge, aimDirection) then
		return
	end
	self:_authorizeLaunch(player, aimDirection)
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
	local playerService = ServiceResolver.Get(self._context, "PlayerService")
	local castPart = if playerService and typeof(playerService.GetHitbox) == "function"
		then playerService:GetHitbox(player)
		else root
	if not (castPart and castPart:IsA("BasePart")) then
		castPart = root
	end

	local movementController = self._movementControllers[player]
	if movementController and (movementController._root ~= root or movementController._castPart ~= castPart) then
		movementController:Destroy()
		movementController = nil
	end
	if not movementController then
		movementController = LauncherMovement.new(root, castPart)
		self._movementControllers[player] = movementController
	end
	return movementController
end

function LauncherService:_restorePlayerNetworkOwnership(player: Player)
	local playerService = ServiceResolver.Get(self._context, "PlayerService")
	local root = playerService and playerService:GetRoot(player)
	if root then
		setRootNetworkOwner(root, player)
	end
	self._knockbackOwnedRoot[player] = nil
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
		setRootNetworkOwner(root, player)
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

	if state.MovementState == MOVEMENT_STATE.Knockback then
		-- Assign server ownership once on entry; retry only if ownership assignment failed.
		if self._knockbackOwnedRoot[player] ~= root and setRootNetworkOwner(root, nil) then
			self._knockbackOwnedRoot[player] = root
		end
		movementController:DisableLocomotion(true)
		local velocity = root.AssemblyLinearVelocity
		local planarVelocity = Vector3.new(velocity.X, 0, velocity.Z)
		local planarSpeed = planarVelocity.Magnitude
		if planarSpeed >= PhysicsConfig.Movement.AimDeadzone then
			local decayPerSecond = PhysicsConfig.Knockback.PassiveDecayPerSecond
			local now = os.clock()
			local brakeInput = Vector3.zero
			if state.KnockbackAllowActiveBrake ~= false then
				local gate = self:_getKnockbackBrakeGate(player, state)
				if gate.Armed then
					brakeInput = self._input[player] or Vector3.zero
				end
			else
				self._knockbackBrakeInput[player] = nil
				self._input[player] = Vector3.zero
			end
			if now >= (state.KnockbackStunEndsAt or 0) and brakeInput.Magnitude >= PhysicsConfig.Knockback.MinBrakeInputMagnitude then
				local dot = brakeInput.Unit:Dot(planarVelocity.Unit)
				if dot < PhysicsConfig.Knockback.OpposingDotThreshold then
					local opposition = math.clamp(-dot, 0, 1)
					decayPerSecond += PhysicsConfig.Knockback.ActiveBrakeDecayPerSecond * opposition
				end
			end
			local decay = math.exp(-math.max(decayPerSecond, 0) * math.max(dt, 0))
			local newPlanarVelocity = planarVelocity * decay
			root.AssemblyLinearVelocity = Vector3.new(newPlanarVelocity.X, velocity.Y, newPlanarVelocity.Z)

			if newPlanarVelocity.Magnitude >= PhysicsConfig.Movement.AimDeadzone then
				local knockbackDirection = newPlanarVelocity.Unit
				local twist, pitch, roll, responsiveness = resolveKnockbackRotation(state, knockbackDirection, now)
				self:_applyPlanarRotation(root, knockbackDirection, twist, pitch, roll, responsiveness)
			else
				self:_setAutomaticRotation(root, true)
			end
		else
			self:_setAutomaticRotation(root, true)
		end
		return
	end

	setRootNetworkOwner(root, player)
	if state.MovementState == MOVEMENT_STATE.Charging then
		movementController:DisableLocomotion(false)
		local chargeState = self._chargeState[player]
		if chargeState and typeof(chargeState.aimDirection) == "Vector3" then
			self:_applyPlanarRotation(root, chargeState.aimDirection)
		end
		return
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
	_stepMovementStates owns server-observed launch and knockback exit conditions.
	Client reports are telemetry only and cannot end a launch.
]]
function LauncherService:_stepKnockbackState(player: Player, state: any, now: number, resumeState: string)
	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	if not stateService then return end

	if typeof(state.KnockbackMaxEndsAt) == "number"
		and state.KnockbackMaxEndsAt > 0
		and now >= state.KnockbackMaxEndsAt
	then
		warn(string.format("[LauncherService] Knockback timeout for %s", player.Name))
		self._input[player] = Vector3.zero
		self._knockbackBrakeInput[player] = nil
		stateService:ForceSetMovementState(player, resumeState)
		self:_restorePlayerNetworkOwnership(player)
		return
	end

	local knockbackStartTime = if typeof(state.KnockbackStartTime) == "number"
		and state.KnockbackStartTime > 0
		then state.KnockbackStartTime
		else now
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
		self._input[player] = Vector3.zero
		self._knockbackBrakeInput[player] = nil
		stateService:ForceSetMovementState(player, resumeState)
		self:_restorePlayerNetworkOwnership(player)
	end
end

function LauncherService:_stepMovementStates(_dt: number)
	local now = os.clock()
	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	if not stateService then return end

	for _, player in self:_getTrackedPlayers() do
		local state = stateService:GetState(player)
		if not state then
			self._chargeState[player] = nil
			self._activeLaunches[player] = nil
			self._releaseCooldown[player] = nil
			SoundManager.StopLoop(chargeLoopKey(player))
			continue
		end

		if state.ActivePlayerMode == GameStates.PlayerMode.Human then
			self:_cancelCharge(player, MOVEMENT_STATE.Human)
			self._activeLaunches[player] = nil
			if state.MovementState == MOVEMENT_STATE.Knockback then
				self:_stepKnockbackState(player, state, now, MOVEMENT_STATE.Human)
			end
			continue
		end

		if self._chargeState[player]
			and (state.IsCharging ~= true or state.MovementState ~= MOVEMENT_STATE.Charging)
		then
			self:_cancelCharge(player)
		elseif state.MovementState == MOVEMENT_STATE.Charging and not self._chargeState[player] then
			self:_cancelCharge(player)
		end

		if state.MovementState == MOVEMENT_STATE.Launching then
			local launchState = self._activeLaunches[player]
			if launchState then
				local playerService = ServiceResolver.Get(self._context, "PlayerService")
				local root = playerService and playerService:GetRoot(player)
				local shouldFinish = false
				if root then
					local velocity = root.AssemblyLinearVelocity
					local horizontalSpeed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
					local nextFrames, reachedStopEvidence = LaunchMotionModel.AdvanceStopEvidenceFrames(
						launchState.startTime,
						now,
						horizontalSpeed,
						launchState.stopEvidenceFrames or 0
					)
					launchState.stopEvidenceFrames = nextFrames
					shouldFinish = reachedStopEvidence
				end

				if shouldFinish then
					self:_finishLaunch(player, "server_observed_stop")
				elseif now >= (launchState.maxEndsAt or math.huge) then
					self:_finishLaunch(
						player,
						string.format("hard_timeout (max=%.1fs)", PhysicsConfig.Launch.MaxLaunchDuration)
					)
				end
			else
				warn(string.format("[LauncherService] Missing active launch state for %s; recovering MovementState.", player.Name))
				state.CurrentVelocity = Vector3.zero
				stateService:SetCharging(player, false, 0)
				stateService:ForceSetMovementState(player, MOVEMENT_STATE.Idle)
				self:_restorePlayerNetworkOwnership(player)
			end
		elseif state.MovementState == MOVEMENT_STATE.Knockback then
			self:_stepKnockbackState(player, state, now, MOVEMENT_STATE.Idle)
		end

		local cooldownUntil = self._releaseCooldown[player] or 0
		if cooldownUntil > 0 and now >= cooldownUntil then
			self._releaseCooldown[player] = 0
			stateService:SetCooldownEndTime(player, 0)
			stateService:SetLastReleaseDuration(player, 0)
		end
	end
end

return LauncherService
