--!strict

-- Only the owning client plays the local player's Launcher animations.
-- The server provisions the Animator under EquippedLauncherModel so the
-- resulting AnimationTracks replicate to other clients.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameStates = require(Shared:WaitForChild("Constants"):WaitForChild("GameStates"))
local LauncherAnimationIds = require(Shared:WaitForChild("Config"):WaitForChild("LauncherAnimationIds"))
local RemoteContracts = require(Shared:WaitForChild("RemoteContracts"))

local remotes = ReplicatedStorage:WaitForChild("LauncherArenaRemotes")
local stateUpdateRemote = remotes:WaitForChild(RemoteContracts.Names.StateUpdate) :: RemoteEvent
local requestStateSnapshotRemote = remotes:WaitForChild(RemoteContracts.Names.RequestStateSnapshot) :: RemoteEvent

local EQUIPPED_LAUNCHER_MODEL_NAME = "EquippedLauncherModel"
local TRACK_NAMES = { "Idle", "Move", "Launch", "Knockback" }

local LOOPED: { [string]: boolean } = {
	Idle = true,
	Move = true,
	Launch = false,
	Knockback = false,
}

local PRIORITY: { [string]: Enum.AnimationPriority } = {
	Idle = Enum.AnimationPriority.Idle,
	Move = Enum.AnimationPriority.Movement,
	Launch = Enum.AnimationPriority.Action2,
	Knockback = Enum.AnimationPriority.Action3,
}

local latestState: any = nil
local activeCharacter: Model? = nil
local activeRig: Model? = nil
local activeAnimator: Animator? = nil
local currentStateName: string? = nil
local tracks: { [string]: AnimationTrack } = {}

local characterDescendantAddedConnection: RBXScriptConnection? = nil
local characterDescendantRemovingConnection: RBXScriptConnection? = nil
local rigDescendantAddedConnection: RBXScriptConnection? = nil

local function normalizeAnimationId(value: any): string?
	if type(value) ~= "string" then
		return nil
	end
	local trimmed = string.gsub(value, "^%s*(.-)%s*$", "%1")
	if trimmed == "" then
		return nil
	end
	if string.match(trimmed, "^%d+$") then
		return "rbxassetid://" .. trimmed
	end
	return trimmed
end

local function stopAndDestroyTracks()
	for _, track in pairs(tracks) do
		pcall(function()
			track:Stop(0)
			track:Destroy()
		end)
	end
	table.clear(tracks)
	activeAnimator = nil
	currentStateName = nil
end

local function stopExcept(stateName: string?, fadeTime: number?)
	for name, track in pairs(tracks) do
		if name ~= stateName and track.IsPlaying then
			track:Stop(fadeTime or 0.12)
		end
	end
end

local function resolveStateName(state: any): string?
	if type(state) ~= "table" or state.IsAlive == false then
		return nil
	end

	local movementState = state.MovementState
	if movementState == GameStates.PlayerState.Knockback then
		return "Knockback"
	elseif movementState == GameStates.PlayerState.Launching then
		return "Launch"
	elseif state.IsCharging == true or movementState == GameStates.PlayerState.Charging then
		-- The current four-track set has no dedicated charge animation.
		return "Idle"
	elseif movementState == GameStates.PlayerState.Moving then
		return "Move"
	elseif movementState == GameStates.PlayerState.Idle then
		return "Idle"
	end

	return nil
end

local function applyLatestState()
	if not activeAnimator then
		return
	end

	local nextStateName = resolveStateName(latestState)
	if not nextStateName then
		stopExcept(nil, 0.08)
		currentStateName = nil
		return
	end
	if nextStateName == currentStateName then
		return
	end

	local track = tracks[nextStateName]
	stopExcept(nextStateName, 0.12)
	if track then
		if not track.IsPlaying then
			track:Play(0.12)
		elseif nextStateName == "Launch" or nextStateName == "Knockback" then
			track.TimePosition = 0
		end
	end
	currentStateName = nextStateName
end

local function loadTracksForActiveRig()
	local rig = activeRig
	local character = activeCharacter
	if not (rig and character and rig.Parent == character) then
		return
	end

	local controller = rig:FindFirstChildOfClass("AnimationController")
	local animator = controller and controller:FindFirstChildOfClass("Animator")
	if not animator then
		-- PlayerService creates the Animator on the server. The rig's
		-- DescendantAdded connection will retry after it replicates.
		return
	end

	if activeAnimator == animator then
		applyLatestState()
		return
	end

	stopAndDestroyTracks()
	activeAnimator = animator

	local launcherId = rig:GetAttribute("LauncherId")
	if type(launcherId) ~= "string" or launcherId == "" then
		launcherId = character:GetAttribute("LauncherId")
	end
	local animationSet = if type(launcherId) == "string" then LauncherAnimationIds[launcherId] else nil
	if type(animationSet) ~= "table" then
		warn(string.format("[LauncherAnimation] No animation set is configured for LauncherId=%s.", tostring(launcherId)))
		applyLatestState()
		return
	end

	for _, name in ipairs(TRACK_NAMES) do
		local animationId = normalizeAnimationId(animationSet[name])
		if animationId then
			local animation = Instance.new("Animation")
			animation.Name = "Launcher" .. name .. "Animation"
			animation.AnimationId = animationId

			local ok, trackOrError = pcall(function()
				return animator:LoadAnimation(animation)
			end)
			animation:Destroy()

			if ok and typeof(trackOrError) == "Instance" and trackOrError:IsA("AnimationTrack") then
				local track = trackOrError
				track.Name = "Launcher" .. name
				track.Looped = LOOPED[name] == true
				track.Priority = PRIORITY[name]
				tracks[name] = track
			else
				warn(string.format(
					"[LauncherAnimation] Failed to load %s animation for %s: %s",
					name,
					tostring(launcherId),
					tostring(trackOrError)
				))
			end
		end
	end

	applyLatestState()
end

local function clearActiveRig()
	if rigDescendantAddedConnection then
		rigDescendantAddedConnection:Disconnect()
		rigDescendantAddedConnection = nil
	end
	stopAndDestroyTracks()
	activeRig = nil
end

local function bindActiveRig(character: Model)
	local rigInstance = character:FindFirstChild(EQUIPPED_LAUNCHER_MODEL_NAME)
	local rig = if rigInstance and rigInstance:IsA("Model") then rigInstance else nil

	if rig ~= activeRig then
		clearActiveRig()
		if not rig then
			return
		end

		activeRig = rig
		rigDescendantAddedConnection = rig.DescendantAdded:Connect(function(descendant)
			if descendant:IsA("Animator") or descendant:IsA("AnimationController") then
				task.defer(loadTracksForActiveRig)
			end
		end)
	end

	loadTracksForActiveRig()
end

local function unbindCharacter()
	if characterDescendantAddedConnection then
		characterDescendantAddedConnection:Disconnect()
		characterDescendantAddedConnection = nil
	end
	if characterDescendantRemovingConnection then
		characterDescendantRemovingConnection:Disconnect()
		characterDescendantRemovingConnection = nil
	end
	clearActiveRig()
	activeCharacter = nil
end

local function bindCharacter(character: Model)
	unbindCharacter()
	activeCharacter = character

	characterDescendantAddedConnection = character.DescendantAdded:Connect(function(descendant)
		if descendant:IsA("Model") and descendant.Name == EQUIPPED_LAUNCHER_MODEL_NAME then
			task.defer(function()
				if activeCharacter == character then
					bindActiveRig(character)
				end
			end)
		elseif activeRig and descendant:IsDescendantOf(activeRig)
			and (descendant:IsA("Animator") or descendant:IsA("AnimationController"))
		then
			task.defer(loadTracksForActiveRig)
		end
	end)

	characterDescendantRemovingConnection = character.DescendantRemoving:Connect(function(descendant)
		if activeRig and (descendant == activeRig or descendant:IsDescendantOf(activeRig)) then
			if descendant == activeRig then
				clearActiveRig()
				task.defer(function()
					if activeCharacter == character then
						bindActiveRig(character)
					end
				end)
			elseif descendant == activeAnimator or descendant:IsA("AnimationController") then
				task.defer(function()
					if activeCharacter == character then
						loadTracksForActiveRig()
					end
				end)
			end
		end
	end)

	bindActiveRig(character)
end

local hasReceivedStateSnapshot = false

stateUpdateRemote.OnClientEvent:Connect(function(state)
	if type(state) ~= "table" then
		return
	end
	latestState = state
	hasReceivedStateSnapshot = true
	applyLatestState()
end)

player.CharacterAdded:Connect(bindCharacter)
player.CharacterRemoving:Connect(function(character)
	if activeCharacter == character then
		unbindCharacter()
	end
end)

if player.Character then
	bindCharacter(player.Character)
end

-- Ensure this controller receives the current MovementState even when it starts
-- after the initial PlayerAdded state publication. Retry across the server's
-- per-player snapshot cooldown in case another client service requested first.
task.spawn(function()
	for _ = 1, 4 do
		if hasReceivedStateSnapshot then
			return
		end
		if RemoteContracts.Validate(RemoteContracts.Names.RequestStateSnapshot) then
			requestStateSnapshotRemote:FireServer()
		end
		task.wait(0.75)
	end
	if not hasReceivedStateSnapshot then
		warn("[LauncherAnimation] Initial PlayerState snapshot was not received; animation playback will resume on the next StateUpdate.")
	end
end)
