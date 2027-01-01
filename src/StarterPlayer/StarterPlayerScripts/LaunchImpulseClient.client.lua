--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

local RemoteContracts = require(ReplicatedStorage.Shared.RemoteContracts)
local PawnLocator = require(ReplicatedStorage.Shared.Utils.PawnLocator)
local PhysicsConfig = require(ReplicatedStorage.Shared.Config.PhysicsConfig)
local GameStates = require(ReplicatedStorage.Shared.Constants.GameStates)

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("LauncherArenaRemotes")
local clientDoLaunchRemote = remotes:WaitForChild(RemoteContracts.Names.ClientDoLaunch) :: RemoteEvent
local reportLaunchStoppedRemote = remotes:WaitForChild(RemoteContracts.Names.ReportLaunchStopped) :: RemoteEvent
local applySelfBounceRemote = remotes:WaitForChild(RemoteContracts.Names.ApplySelfBounce) :: RemoteEvent
local stateUpdateRemote = remotes:WaitForChild(RemoteContracts.Names.StateUpdate) :: RemoteEvent

local movementState = GameStates.PlayerState.Idle
local activeLaunchId: string? = nil
local initialLaunchDirection: Vector3? = nil
local lastFacingDirection: Vector3? = nil
local stopEvidenceFrames = 0
local stopReportSent = false
local sawLaunchingState = false

local function getCharacterRoot(): BasePart?
	return PawnLocator.GetRootPart(PawnLocator.GetLocalPawn())
end

local function formatVelocity(velocity: Vector3): string
	return string.format("(%.2f,%.2f,%.2f)", velocity.X, velocity.Y, velocity.Z)
end

local function getAssemblyRoot(part: BasePart): BasePart
	return part.AssemblyRootPart or part
end

local function resolvePlanarDirection(direction: any): Vector3?
	if typeof(direction) ~= "Vector3" then
		return nil
	end
	if direction.X ~= direction.X or direction.Y ~= direction.Y or direction.Z ~= direction.Z
		or math.abs(direction.X) == math.huge
		or math.abs(direction.Y) == math.huge
		or math.abs(direction.Z) == math.huge
	then
		return nil
	end
	local planar = Vector3.new(direction.X, 0, direction.Z)
	if planar.Magnitude <= PhysicsConfig.Movement.AimDeadzone then
		return nil
	end
	return planar.Unit
end

local function resetLaunchTracking()
	activeLaunchId = nil
	initialLaunchDirection = nil
	lastFacingDirection = nil
	stopEvidenceFrames = 0
	stopReportSent = false
	sawLaunchingState = false
end

local function updateLocalLaunchRotation(root: BasePart, direction: Vector3)
	local alignOrientation = root:FindFirstChild("AlignOrientation")
	if not (alignOrientation and alignOrientation:IsA("AlignOrientation")) then
		return
	end
	alignOrientation.Enabled = true
	alignOrientation.Responsiveness = PhysicsConfig.Movement.RotationResponsiveness
	alignOrientation.CFrame = CFrame.lookAt(root.Position, root.Position + direction, Vector3.yAxis)
end

stateUpdateRemote.OnClientEvent:Connect(function(state)
	if type(state) ~= "table" or typeof(state.MovementState) ~= "string" then
		return
	end
	local previousState = movementState
	movementState = state.MovementState
	if movementState == GameStates.PlayerState.Launching then
		sawLaunchingState = true
	elseif previousState == GameStates.PlayerState.Launching and sawLaunchingState then
		resetLaunchTracking()
	end
end)

clientDoLaunchRemote.OnClientEvent:Connect(function(direction: any, launchSpeed: any, _serverMass: any, launchId: any)
	local launchDirection = resolvePlanarDirection(direction)
	if not launchDirection
		or typeof(launchSpeed) ~= "number"
		or launchSpeed ~= launchSpeed
		or math.abs(launchSpeed) == math.huge
		or launchSpeed <= 0
		or typeof(launchId) ~= "string"
		or #launchId == 0
	then
		return
	end
	local root = getCharacterRoot()
	if not root or root.Anchored then
		return
	end

	activeLaunchId = launchId
	initialLaunchDirection = launchDirection
	lastFacingDirection = launchDirection
	stopEvidenceFrames = 0
	stopReportSent = false
	sawLaunchingState = movementState == GameStates.PlayerState.Launching

	local linearVelocity = root:FindFirstChild("LinearVelocity")
	if linearVelocity and linearVelocity:IsA("LinearVelocity") then
		linearVelocity.Enabled = false
	end
	local currentVelocity = root.AssemblyLinearVelocity
	root.AssemblyLinearVelocity = Vector3.new(0, currentVelocity.Y, 0)
	root:ApplyImpulse(launchDirection * launchSpeed * root.AssemblyMass)
end)

-- The server computes the post-impact velocity from the validated collision
-- report. Apply it only on this launch's owning client, preserving vertical
-- motion and keeping network ownership client-side.
applySelfBounceRemote.OnClientEvent:Connect(function(postCollisionVelocity: any, launchId: any)
	if typeof(postCollisionVelocity) ~= "Vector3"
		or typeof(launchId) ~= "string"
		or launchId == ""
		or launchId ~= activeLaunchId
		or movementState ~= GameStates.PlayerState.Launching
	then
		return
	end

	local values = { postCollisionVelocity.X, postCollisionVelocity.Y, postCollisionVelocity.Z }
	for _, value in ipairs(values) do
		if value ~= value or math.abs(value) == math.huge then
			return
		end
	end

	local root = getCharacterRoot()
	if not root or root.Anchored then
		return
	end

	local planarVelocity = Vector3.new(postCollisionVelocity.X, 0, postCollisionVelocity.Z)
	local maxSpeed = math.max(0, PhysicsConfig.Collision.MaxPostCollisionSpeed)
	if planarVelocity.Magnitude > maxSpeed then
		planarVelocity = planarVelocity.Unit * maxSpeed
	end

	local currentVelocity = root.AssemblyLinearVelocity
	local currentPlanarSpeed = Vector3.new(currentVelocity.X, 0, currentVelocity.Z).Magnitude
	local receivedPlanarSpeed = Vector3.new(postCollisionVelocity.X, 0, postCollisionVelocity.Z).Magnitude
	local appliedVelocityTarget = Vector3.new(planarVelocity.X, currentVelocity.Y, planarVelocity.Z)
	root.AssemblyLinearVelocity = appliedVelocityTarget

	local appliedVelocity = root.AssemblyLinearVelocity
	local appliedPlanarSpeed = Vector3.new(appliedVelocity.X, 0, appliedVelocity.Z).Magnitude
	local assemblyRoot = getAssemblyRoot(root)
	print(string.format(
		"[CollisionVelocity][Apply][Attacker][Immediate] player=%s launchId=%s before=%s receivedTarget=%s appliedTarget=%s immediateObserved=%s root=%s assemblyRoot=%s assemblyMass=%.2f",
		player.Name,
		launchId,
		formatVelocity(currentVelocity),
		formatVelocity(postCollisionVelocity),
		formatVelocity(appliedVelocityTarget),
		formatVelocity(appliedVelocity),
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
				"[CollisionVelocity][Apply][Attacker][AfterPhysics] player=%s launchId=%s observed=unavailable reason=root_removed",
				player.Name, launchId
			))
			return
		end
		local afterPhysics = root.AssemblyLinearVelocity
		local actualPlanar = Vector3.new(afterPhysics.X, 0, afterPhysics.Z)
		local targetPlanar = Vector3.new(appliedVelocityTarget.X, 0, appliedVelocityTarget.Z)
		local planarError = actualPlanar - targetPlanar
		local directionAlignment = 0
		if actualPlanar.Magnitude > 0.001 and targetPlanar.Magnitude > 0.001 then
			directionAlignment = actualPlanar.Unit:Dot(targetPlanar.Unit)
		end
		print(string.format(
			"[CollisionVelocity][Apply][Attacker][AfterPhysics] player=%s launchId=%s target=%s actual=%s planarSpeed=%.2f planarError=%.2f directionAlignment=%.3f root=%s assemblyRoot=%s",
			player.Name,
			launchId,
			formatVelocity(appliedVelocityTarget),
			formatVelocity(afterPhysics),
			actualPlanar.Magnitude,
			planarError.Magnitude,
			directionAlignment,
			root:GetFullName(),
			getAssemblyRoot(root):GetFullName()
		))
	end)

	if planarVelocity.Magnitude > PhysicsConfig.Launch.StopSpeed then
		lastFacingDirection = planarVelocity.Unit
	end
end)

-- The local physics owner follows the actual post-collision velocity instead of a
-- direction sampled by the server from delayed replication.
RunService.PreSimulation:Connect(function()
	if not activeLaunchId or movementState ~= GameStates.PlayerState.Launching then
		return
	end
	local root = getCharacterRoot()
	if not root or root.Anchored then
		return
	end
	local velocity = root.AssemblyLinearVelocity
	local planarVelocity = Vector3.new(velocity.X, 0, velocity.Z)
	if planarVelocity.Magnitude > PhysicsConfig.Launch.StopSpeed then
		lastFacingDirection = planarVelocity.Unit
	end
	local facingDirection = lastFacingDirection or initialLaunchDirection
	if facingDirection then
		updateLocalLaunchRotation(root, facingDirection)
	end
end)

-- Sample after local physics. The server validates the report but does not estimate
-- this client's stop time from stale replicated velocity.
RunService.PostSimulation:Connect(function()
	local launchId = activeLaunchId
	if not launchId or stopReportSent then
		return
	end
	local root = getCharacterRoot()
	if not root or root.Anchored then
		return
	end
	local velocity = root.AssemblyLinearVelocity
	local horizontalSpeed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
	if horizontalSpeed <= PhysicsConfig.Launch.StopSpeed then
		stopEvidenceFrames += 1
	else
		stopEvidenceFrames = 0
	end
	if stopEvidenceFrames >= math.max(1, PhysicsConfig.Launch.StopEvidenceFramesRequired) then
		stopReportSent = true
		reportLaunchStoppedRemote:FireServer({
			launchId = launchId,
			observedSpeed = horizontalSpeed,
		})
	end
end)
