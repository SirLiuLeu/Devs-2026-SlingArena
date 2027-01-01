--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")

local RemoteContracts = require(ReplicatedStorage.Shared.RemoteContracts)
local PawnLocator = require(ReplicatedStorage.Shared.Utils.PawnLocator)
local PhysicsConfig = require(ReplicatedStorage.Shared.Config.PhysicsConfig)
local GameStates = require(ReplicatedStorage.Shared.Constants.GameStates)

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("LauncherArenaRemotes")
local knockbackRemote = remotes:WaitForChild(RemoteContracts.Names.KnockbackReplication) :: RemoteEvent
local stateUpdateRemote = remotes:WaitForChild(RemoteContracts.Names.StateUpdate) :: RemoteEvent

local movementState = GameStates.PlayerState.Idle
local knockbackState: { [string]: any } = {}
local brakeInputArmed = false
local localKnockbackStartTime = 0

local function getCharacterRoot(): BasePart?
	return PawnLocator.GetRootPart(PawnLocator.GetLocalPawn())
end

local function formatVelocity(velocity: Vector3): string
	return string.format("(%.2f,%.2f,%.2f)", velocity.X, velocity.Y, velocity.Z)
end

local function getAssemblyRoot(part: BasePart): BasePart
	return part.AssemblyRootPart or part
end

local function getLocalBrakeInput(): Vector3
	local value = player:GetAttribute("LocalKnockbackBrakeInput")
	if typeof(value) ~= "Vector3" then
		return Vector3.zero
	end
	if value.X ~= value.X or value.Y ~= value.Y or value.Z ~= value.Z
		or math.abs(value.X) == math.huge or math.abs(value.Y) == math.huge or math.abs(value.Z) == math.huge
	then
		return Vector3.zero
	end
	return Vector3.new(value.X, 0, value.Z)
end

local function disableLauncherLocomotion(root: BasePart)
	local linearVelocity = root:FindFirstChild("LinearVelocity")
	if linearVelocity and linearVelocity:IsA("LinearVelocity")
		and (linearVelocity.Enabled or linearVelocity.PlaneVelocity.Magnitude > PhysicsConfig.Movement.InputDeadzone)
	then
		linearVelocity.PlaneVelocity = Vector2.zero
		linearVelocity.Enabled = false
	end
end

local function smoothstep(value: number): number
	local clamped = math.clamp(value, 0, 1)
	return clamped * clamped * (3 - 2 * clamped)
end

local function resolveKnockbackRotation(
	state: { [string]: any },
	travelDirection: Vector3,
	now: number
): (number, number, number, number)
	local impactSpeed = math.max(0, tonumber(state.KnockbackInitialSpeed) or 0)
	local lowSpeed = PhysicsConfig.Collision.KnockbackRotationLowSpeed
	local highSpeed = math.max(PhysicsConfig.Collision.KnockbackRotationHighSpeed, lowSpeed + 0.001)
	local intensity = smoothstep((impactSpeed - lowSpeed) / (highSpeed - lowSpeed))

	local hitTimestamp = if typeof(state.KnockbackHitTimestamp) == "number" then state.KnockbackHitTimestamp else now
	local settle = math.exp(-math.max(0, now - hitTimestamp) / math.max(PhysicsConfig.Collision.KnockbackTwistDecaySeconds, 0.001))
	local overshoot = 1 + intensity * PhysicsConfig.Collision.KnockbackRotationOvershootScale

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
	local leanScale = 0.2 + 0.8 * intensity
	local pitch = -PhysicsConfig.Collision.KnockbackRotationMaxPitchRadians * leanScale * settle * overshoot
	local roll = -math.sin(signedAngle)
		* PhysicsConfig.Collision.KnockbackRotationMaxRollRadians
		* intensity * settle * overshoot

	local targetResponsiveness = PhysicsConfig.Collision.KnockbackRotationMinResponsiveness
		+ ((PhysicsConfig.Collision.KnockbackRotationMaxResponsiveness - PhysicsConfig.Collision.KnockbackRotationMinResponsiveness) * intensity)
	local defaultResponsiveness = PhysicsConfig.Movement.RotationResponsiveness
	local responsiveness = defaultResponsiveness + (targetResponsiveness - defaultResponsiveness) * settle
	return twist, pitch, roll, responsiveness
end

local function updateKnockbackRotation(root: BasePart, direction: Vector3, now: number)
	local alignOrientation = root:FindFirstChild("AlignOrientation")
	if not (alignOrientation and alignOrientation:IsA("AlignOrientation")) then
		return
	end
	local twist, pitch, roll, responsiveness = resolveKnockbackRotation(knockbackState, direction, now)
	local baseCFrame = CFrame.lookAt(root.Position, root.Position + direction, Vector3.yAxis)
	alignOrientation.Enabled = true
	alignOrientation.Responsiveness = math.max(0, responsiveness)
	alignOrientation.CFrame = baseCFrame * CFrame.Angles(pitch, twist, roll)
end

stateUpdateRemote.OnClientEvent:Connect(function(state)
	if type(state) ~= "table" or typeof(state.MovementState) ~= "string" then
		return
	end
	local previousState = movementState
	movementState = state.MovementState
	if movementState == GameStates.PlayerState.Knockback then
		if previousState ~= GameStates.PlayerState.Knockback then
			brakeInputArmed = false
			localKnockbackStartTime = Workspace:GetServerTimeNow()
		end
		for _, key in ipairs({
			"KnockbackStartTime", "KnockbackStunEndsAt", "KnockbackImpactNormal",
			"KnockbackHitTimestamp", "KnockbackInitialSpeed", "KnockbackMaxEndsAt",
			"KnockbackAllowActiveBrake", "KnockbackLockControlsUntilExit",
		}) do
			knockbackState[key] = state[key]
		end
		local root = getCharacterRoot()
		if root then
			disableLauncherLocomotion(root)
		end
	elseif previousState == GameStates.PlayerState.Knockback then
		table.clear(knockbackState)
		brakeInputArmed = false
		localKnockbackStartTime = 0
	end
end)

knockbackRemote.OnClientEvent:Connect(function(
	knockbackDirection: any,
	knockbackSpeed: any,
	responseSource: any,
	collisionLaunchId: any,
	attackerName: any
)
	if typeof(knockbackDirection) ~= "Vector3"
		or typeof(knockbackSpeed) ~= "number"
		or knockbackSpeed ~= knockbackSpeed
		or math.abs(knockbackSpeed) == math.huge
		or knockbackSpeed <= 0
	then
		return
	end
	local planarDirection = Vector3.new(knockbackDirection.X, 0, knockbackDirection.Z)
	if planarDirection.Magnitude <= PhysicsConfig.Movement.AimDeadzone then
		return
	end
	local root = getCharacterRoot()
	if not root or root.Anchored then
		return
	end
	disableLauncherLocomotion(root)

	local velocityBefore = root.AssemblyLinearVelocity
	local velocityBeforePlanarSpeed = Vector3.new(velocityBefore.X, 0, velocityBefore.Z).Magnitude
	local expectedPlanarDelta = planarDirection.Unit * knockbackSpeed
	local impulseMass = math.max(root.AssemblyMass, 0.001)
	local impulse = expectedPlanarDelta * impulseMass
	root:ApplyImpulse(impulse)

	if responseSource == "PlayerCollision" then
		local launchId = if typeof(collisionLaunchId) == "string" then collisionLaunchId else "unknown"
		local resolvedAttackerName = if typeof(attackerName) == "string" then attackerName else "unknown"
		local immediateVelocity = root.AssemblyLinearVelocity
		local assemblyRoot = getAssemblyRoot(root)
		print(string.format(
			"[CollisionVelocity][Apply][Defender][Immediate] launchId=%s attacker=%s defender=%s before=%s direction=%s requestedDelta=%s impulse=%s immediateObserved=%s root=%s assemblyRoot=%s assemblyMass=%.2f",
			launchId,
			resolvedAttackerName,
			player.Name,
			formatVelocity(velocityBefore),
			formatVelocity(planarDirection.Unit),
			formatVelocity(expectedPlanarDelta),
			formatVelocity(impulse),
			formatVelocity(immediateVelocity),
			root:GetFullName(),
			assemblyRoot:GetFullName(),
			root.AssemblyMass
		))

		local observedConnection: RBXScriptConnection? = nil
		observedConnection = RunService.PostSimulation:Connect(function()
			if observedConnection then
				observedConnection:Disconnect()
			end
			if not root.Parent then
				print(string.format(
					"[CollisionVelocity][Apply][Defender][AfterPhysics] launchId=%s attacker=%s defender=%s observed=unavailable reason=root_removed",
					launchId, resolvedAttackerName, player.Name
				))
				return
			end
			local afterPhysics = root.AssemblyLinearVelocity
			local actualDelta = Vector3.new(afterPhysics.X - velocityBefore.X, 0, afterPhysics.Z - velocityBefore.Z)
			local planarError = actualDelta - expectedPlanarDelta
			local deltaAlignment = 0
			if actualDelta.Magnitude > 0.001 then
				deltaAlignment = actualDelta.Unit:Dot(expectedPlanarDelta.Unit)
			end
			local actualPlanar = Vector3.new(afterPhysics.X, 0, afterPhysics.Z)
			print(string.format(
				"[CollisionVelocity][Apply][Defender][AfterPhysics] launchId=%s attacker=%s defender=%s before=%s actual=%s actualPlanar=%s actualDelta=%s expectedDelta=%s deltaMagnitude=%.2f requestedMagnitude=%.2f deltaError=%.2f directionAlignment=%.3f root=%s assemblyRoot=%s",
				launchId,
				resolvedAttackerName,
				player.Name,
				formatVelocity(velocityBefore),
				formatVelocity(afterPhysics),
				formatVelocity(actualPlanar),
				formatVelocity(actualDelta),
				formatVelocity(expectedPlanarDelta),
				actualDelta.Magnitude,
				knockbackSpeed,
				planarError.Magnitude,
				deltaAlignment,
				root:GetFullName(),
				getAssemblyRoot(root):GetFullName()
			))
		end)
	end
end)

-- The owning client alone writes continuous Knockback velocity and orientation.
-- The server observes replicated movement for cleanup but never takes ownership.
RunService.PreSimulation:Connect(function(dt)
	if movementState ~= GameStates.PlayerState.Knockback then
		return
	end
	local root = getCharacterRoot()
	if not root or root.Anchored then
		return
	end
	disableLauncherLocomotion(root)
	local velocity = root.AssemblyLinearVelocity
	local planarVelocity = Vector3.new(velocity.X, 0, velocity.Z)
	if planarVelocity.Magnitude < PhysicsConfig.Movement.AimDeadzone then
		return
	end

	local now = Workspace:GetServerTimeNow()
	local decayPerSecond = PhysicsConfig.Knockback.PassiveDecayPerSecond
	local stunEndsAt = tonumber(knockbackState.KnockbackStunEndsAt)
		or (localKnockbackStartTime + PhysicsConfig.Knockback.InitialStunSeconds)
	if knockbackState.KnockbackAllowActiveBrake ~= false
		and knockbackState.KnockbackLockControlsUntilExit ~= true
		and now >= stunEndsAt
	then
		local brakeInput = getLocalBrakeInput()
		if brakeInput.Magnitude <= PhysicsConfig.Movement.InputDeadzone then
			brakeInputArmed = true
		elseif brakeInputArmed then
			local dot = brakeInput.Unit:Dot(planarVelocity.Unit)
			if dot < PhysicsConfig.Knockback.OpposingDotThreshold then
				decayPerSecond += PhysicsConfig.Knockback.ActiveBrakeDecayPerSecond * math.clamp(-dot, 0, 1)
			end
		end
	end

	local decay = math.exp(-math.max(decayPerSecond, 0) * math.max(dt, 0))
	local newPlanarVelocity = planarVelocity * decay
	root.AssemblyLinearVelocity = Vector3.new(newPlanarVelocity.X, velocity.Y, newPlanarVelocity.Z)
	if newPlanarVelocity.Magnitude >= PhysicsConfig.Movement.AimDeadzone then
		updateKnockbackRotation(root, newPlanarVelocity.Unit, now)
	end
end)
