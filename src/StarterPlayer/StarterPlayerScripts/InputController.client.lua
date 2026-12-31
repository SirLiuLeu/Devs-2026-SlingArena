--!strict

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local RemoteContracts = require(ReplicatedStorage.Shared.RemoteContracts)
local GameStates = require(ReplicatedStorage.Shared.Constants.GameStates)
local PlayerModeState = require(ReplicatedStorage.Shared.Utils.PlayerModeState)
local PhysicsConfig = require(ReplicatedStorage.Shared.Config.PhysicsConfig)

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("LauncherArenaRemotes")
local moveRequestRemote = remotes:WaitForChild(RemoteContracts.Names.MoveRequest) :: RemoteEvent
local stateUpdateRemote = remotes:WaitForChild(RemoteContracts.Names.StateUpdate) :: RemoteEvent
local launcherPawns = Workspace:WaitForChild("LauncherPawns")
local LOCAL_KNOCKBACK_BRAKE_ATTRIBUTE = "LocalKnockbackBrakeInput"

local PLAYER_MODULE_TIMEOUT_SECONDS = 10
local LAUNCHER_ACTIONS = {
	LauncherForward = Enum.PlayerActions.CharacterForward,
	LauncherBackward = Enum.PlayerActions.CharacterBackward,
	LauncherLeft = Enum.PlayerActions.CharacterLeft,
	LauncherRight = Enum.PlayerActions.CharacterRight,
}

local keyboardState = {
	[Enum.KeyCode.W] = false,
	[Enum.KeyCode.A] = false,
	[Enum.KeyCode.S] = false,
	[Enum.KeyCode.D] = false,
}

local actionState = {
	forward = 0,
	backward = 0,
	left = 0,
	right = 0,
}

local actionDirections = {
	LauncherForward = "forward",
	LauncherBackward = "backward",
	LauncherLeft = "left",
	LauncherRight = "right",
}

local lastSentAt = 0
local launcherInputActive = false
local controls: any = nil
local nativeControlsEnabled: boolean? = nil
local currentMovementState = GameStates.PlayerState.Idle
local lastReportedKnockbackStunEndsAt = 0
local knockbackControlLockEndsAt = 0
local knockbackLockUntilExit = false
local humanKnockbackHumanoid: Humanoid? = nil
local previousHumanKnockbackAutoRotate: boolean? = nil
local printedHumanAssignment = false
local printedHumanInput = false
local printedHumanPhysics = false
local previousHumanoidAutoRotate: boolean? = nil

local function getPlayerControls(): any
	
	if controls then
		return controls
	end
	local playerScripts = player:WaitForChild("PlayerScripts", PLAYER_MODULE_TIMEOUT_SECONDS)
	if not playerScripts then
		warn("[InputController] PlayerScripts missing; native controls could not be resolved")
		return nil
	end

	local playerModule = playerScripts:WaitForChild("PlayerModule", PLAYER_MODULE_TIMEOUT_SECONDS)
	if not playerModule then
		warn("[InputController] PlayerModule missing; native controls could not be resolved")
		return nil
	end
	local module = require(playerModule)
	if type(module) ~= "table" or type(module.GetControls) ~= "function" then
		warn("[InputController] PlayerModule did not expose GetControls")
		return nil
	end

	controls = module:GetControls()
	return controls
end

local function setNativeControlsEnabled(enabled: boolean)
	if nativeControlsEnabled == enabled then
		return
	end
	local playerControls = getPlayerControls()
	if not playerControls then
		return
	end

	if enabled then
		playerControls:Enable()
	else
		playerControls:Disable()
	end
	nativeControlsEnabled = enabled
end


local function setHumanoidAutoRotateEnabled(enabled: boolean)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end

	if enabled then
		if previousHumanoidAutoRotate ~= nil then
			humanoid.AutoRotate = previousHumanoidAutoRotate
			previousHumanoidAutoRotate = nil
		else
			humanoid.AutoRotate = true
		end
	else
		if previousHumanoidAutoRotate == nil then
			previousHumanoidAutoRotate = humanoid.AutoRotate
		end
		humanoid.AutoRotate = false
	end
end

local function isLauncherMode(): boolean
	return PlayerModeState.IsLauncherMode(player, nil)
end

local function isKnockbackControlLocked(): boolean
	return knockbackLockUntilExit or os.clock() < knockbackControlLockEndsAt
end

local function setHumanKnockbackPhysics(active: boolean)
	if active then
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not humanoid then return end
		if humanKnockbackHumanoid ~= humanoid then
			humanKnockbackHumanoid = humanoid
			previousHumanKnockbackAutoRotate = humanoid.AutoRotate
		end
		humanoid.AutoRotate = false
		if humanoid:GetState() ~= Enum.HumanoidStateType.Physics then
			humanoid:ChangeState(Enum.HumanoidStateType.Physics)
		end
		return
	end

	local previousHumanoid = humanKnockbackHumanoid
	if previousHumanoid and previousHumanoid.Parent and previousHumanoid.Health > 0 then
		local restoreAutoRotate = true
		if previousHumanKnockbackAutoRotate ~= nil then
			restoreAutoRotate = previousHumanKnockbackAutoRotate
		end
		previousHumanoid.AutoRotate = restoreAutoRotate
		previousHumanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
	end
	humanKnockbackHumanoid = nil
	previousHumanKnockbackAutoRotate = nil
end

local function syncNativeControls()
	-- Keep the Human Humanoid controller out of the physics simulation until the
	-- server exits Knockback. Launcher uses its separate initial/release policy.
	local humanKnockbackActive = not isLauncherMode()
		and currentMovementState == GameStates.PlayerState.Knockback
	setHumanKnockbackPhysics(humanKnockbackActive)
	setNativeControlsEnabled(
		not isLauncherMode()
			and not humanKnockbackActive
			and not isKnockbackControlLocked()
	)
end

local function resetLauncherInput()
	for keyCode in pairs(keyboardState) do
		keyboardState[keyCode] = false
	end
	actionState.forward = 0
	actionState.backward = 0
	actionState.left = 0
	actionState.right = 0
	lastSentAt = 0
end

local function composeInput2D(): Vector2
	local x = 0
	local y = 0

	if keyboardState[Enum.KeyCode.D] then x += 1 end
	if keyboardState[Enum.KeyCode.A] then x -= 1 end
	if keyboardState[Enum.KeyCode.W] then y += 1 end
	if keyboardState[Enum.KeyCode.S] then y -= 1 end

	x += (actionState.right - actionState.left)
	y += (actionState.forward - actionState.backward)

	local output = Vector2.new(x, y)
	if output.Magnitude > 1 then
		return output.Unit
	end
	if output.Magnitude < PhysicsConfig.Movement.MobileDeadzone then
		return Vector2.zero
	end
	return output
end

local function computeMoveInput(): Vector3
	local input2D = composeInput2D()
	if input2D.Magnitude <= 0 then
		return Vector3.zero
	end

	local camera = Workspace.CurrentCamera
	if not camera then
		return Vector3.new(input2D.X, 0, input2D.Y)
	end

	local forward = Vector3.new(camera.CFrame.LookVector.X, 0, camera.CFrame.LookVector.Z)
	local right = Vector3.new(camera.CFrame.RightVector.X, 0, camera.CFrame.RightVector.Z)
	if forward.Magnitude < PhysicsConfig.Movement.InputDeadzone or right.Magnitude < PhysicsConfig.Movement.InputDeadzone then
		return Vector3.new(input2D.X, 0, input2D.Y)
	end

	local worldInput = (right.Unit * input2D.X) + (forward.Unit * input2D.Y)
	return if worldInput.Magnitude > 1 then worldInput.Unit else worldInput
end

local function onLauncherAction(actionName: string, state: Enum.UserInputState): Enum.ContextActionResult
	if not launcherInputActive then
		return Enum.ContextActionResult.Pass
	end
	if isKnockbackControlLocked() then
		return Enum.ContextActionResult.Sink
	end

	local directionName = actionDirections[actionName]
	if directionName then
		local pressed = state == Enum.UserInputState.Begin or state == Enum.UserInputState.Change
		actionState[directionName] = if pressed then 1 else 0
	end

	return Enum.ContextActionResult.Sink
end

local function bindLauncherActions()
	for actionName, playerAction in pairs(LAUNCHER_ACTIONS) do
		ContextActionService:BindAction(actionName, onLauncherAction, false, playerAction)
	end
end

local function unbindLauncherActions()
	for actionName in pairs(LAUNCHER_ACTIONS) do
		ContextActionService:UnbindAction(actionName)
	end
end

local function activateLauncherInput()
	if launcherInputActive then
		return
	end
	launcherInputActive = true
	resetLauncherInput()
	setNativeControlsEnabled(false)
	setHumanoidAutoRotateEnabled(false)
	bindLauncherActions()
end

local function deactivateLauncherInput()
	if not launcherInputActive then
		syncNativeControls()
		setHumanoidAutoRotateEnabled(true)
		return
	end
	launcherInputActive = false
	unbindLauncherActions()
	resetLauncherInput()
	player:SetAttribute("CameraRotateHeld", false)
	syncNativeControls()
	setHumanoidAutoRotateEnabled(true)
end

local function syncInputMode()
	if isLauncherMode() then
		printedHumanAssignment = false
		printedHumanInput = false
		printedHumanPhysics = false
		activateLauncherInput()
	else
		deactivateLauncherInput()
	end
	syncNativeControls()
end

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if input.UserInputType == Enum.UserInputType.MouseButton2 then
		player:SetAttribute("CameraRotateHeld", true)
	end

	if gameProcessed then
		return
	end
	if launcherInputActive and not isKnockbackControlLocked() and keyboardState[input.KeyCode] ~= nil then
		keyboardState[input.KeyCode] = true
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton2 then
		player:SetAttribute("CameraRotateHeld", false)
	end

	if keyboardState[input.KeyCode] ~= nil then
		keyboardState[input.KeyCode] = false
	end
end)

launcherPawns.ChildAdded:Connect(function(child)
	if child.Name ~= player.Name and child.Name ~= (player.Name .. "_Pawn") then
		return
	end
	if launcherInputActive then
		resetLauncherInput()
	end
	player:SetAttribute("CameraRotateHeld", false)
end)

player.CharacterAdded:Connect(function()
	task.defer(syncInputMode)
end)

stateUpdateRemote.OnClientEvent:Connect(function(state)
	if type(state) ~= "table" then
		return
	end

	local previousMovementState = currentMovementState
	local nextMovementState = state.MovementState
	if type(nextMovementState) == "string" then
		currentMovementState = nextMovementState
	end

	if currentMovementState == GameStates.PlayerState.Knockback then
		local serverStunEndsAt = tonumber(state.KnockbackStunEndsAt) or 0
		knockbackLockUntilExit = state.KnockbackLockControlsUntilExit == true
		if previousMovementState ~= GameStates.PlayerState.Knockback
			or serverStunEndsAt > lastReportedKnockbackStunEndsAt then
			knockbackControlLockEndsAt = math.max(
				knockbackControlLockEndsAt,
				os.clock() + PhysicsConfig.Knockback.InitialStunSeconds
			)
			resetLauncherInput()
		end
		if knockbackLockUntilExit then resetLauncherInput() end
		lastReportedKnockbackStunEndsAt = math.max(lastReportedKnockbackStunEndsAt, serverStunEndsAt)
	else
		lastReportedKnockbackStunEndsAt = 0
		knockbackLockUntilExit = false
		knockbackControlLockEndsAt = 0
	end

	syncNativeControls()
end)

PlayerModeState.BindSettled(player, function()
	syncInputMode()
end)

RunService.RenderStepped:Connect(function()
	local now = os.clock()
	if currentMovementState == GameStates.PlayerState.Knockback then
		local brakeVector = Vector3.zero
		if launcherInputActive and not isKnockbackControlLocked() then brakeVector = computeMoveInput() end
		player:SetAttribute(LOCAL_KNOCKBACK_BRAKE_ATTRIBUTE, brakeVector)
	else
		player:SetAttribute(LOCAL_KNOCKBACK_BRAKE_ATTRIBUTE, nil)
	end
	if not launcherInputActive then
		if knockbackControlLockEndsAt > 0 and now >= knockbackControlLockEndsAt then
			knockbackControlLockEndsAt = 0
			syncNativeControls()
		end
		return
	end

	if isKnockbackControlLocked() then
		-- Clear any previously held server movement intent while the initial stun
		-- is active. Inputs pressed during the lock are ignored until it expires.
		if now - lastSentAt >= PhysicsConfig.Movement.MoveSendInterval then
			moveRequestRemote:FireServer(Vector3.zero)
			lastSentAt = now
		end
		return
	end

	if now - lastSentAt < PhysicsConfig.Movement.MoveSendInterval then
		return
	end

	moveRequestRemote:FireServer(computeMoveInput())
	lastSentAt = now
end)

syncInputMode()
