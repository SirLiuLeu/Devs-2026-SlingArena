--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeamConfig = require(ReplicatedStorage.Shared.Config.TeamConfig)
local RoundRewardConfig = require(ReplicatedStorage.Shared.Config.RoundRewardConfig)
local RunService = game:GetService("RunService")

local GameStates = require(ReplicatedStorage.Shared.Constants.GameStates)
local RemoteContracts = require(ReplicatedStorage.Shared.RemoteContracts)
local PetVisualSignal = require(ReplicatedStorage.Shared.Utils.PetVisualSignal)
local ServiceResolver = require(script.Parent.Infrastructure.ServiceResolver)

local RoundService = {}
RoundService.__index = RoundService

local AWAIT_COUNTDOWN_SECONDS = RoundRewardConfig.AwaitCountdownSeconds
local ROUND_END_RESULTS_SECONDS = 15
local END_ROUND_RATE_LIMIT_SECONDS = 2
local UI_STATE_TIMER_INTERVAL_SECONDS = 0.5
local RAGE_START_SECONDS = TeamConfig.RageStartSeconds

function RoundService.new(context)
	local self = setmetatable({}, RoundService)
	self._context = context
	self._state = GameStates.MapRoundState.Lobby
	self._roundActive = false
	self._roundStarting = false
	self._rageActive = false
	self._roundTimer = 0
	self._roundEndElapsed = 0
	self._lastRoundEndCountdownSentSeconds = nil :: number?
	self._awaitsElapsed = 0
	self._lastCountdownSentSeconds = nil :: number?
	self._roundParticipantCount = 0
	self._roundRewardsGranted = false
	self._roundArenaMapName = nil :: string?
	self._lastPublishedUiState = nil
	self._uiStateElapsed = 0
	self._lastUiAlivePlayers = nil
	self._lastUiPlayerCount = nil
	self._lastEndRoundRequestByUserId = {} :: { [number]: number }
	self._frozenRoots = {} :: { [Player]: BasePart }
	self._roundId = 1
	self._arenaTransitionInProgress = {} :: { [Player]: boolean }
	self._matchStateRemote = context.Remotes:FindFirstChild(RemoteContracts.Names.MatchStateUpdate) :: RemoteEvent
	self._uiStateRemote = context.Remotes:FindFirstChild(RemoteContracts.Names.UIStateUpdate) :: RemoteEvent
	self._popupRemote = context.Remotes:FindFirstChild(RemoteContracts.Names.PopupMessage) :: RemoteEvent?
	self._joinRemote = context.Remotes:FindFirstChild(RemoteContracts.Names.JoinArena) :: RemoteEvent
	self._leaveRemote = context.Remotes:FindFirstChild(RemoteContracts.Names.LeaveArena) :: RemoteEvent
	self._startSafeZoneRemote = context.Remotes:FindFirstChild(RemoteContracts.Names.StartSafeZone) :: RemoteEvent?
	self._plus1MinuteRemote = context.Remotes:FindFirstChild(RemoteContracts.Names.Plus1Minute) :: RemoteEvent?
	self._endRoundRemote = context.Remotes:FindFirstChild(RemoteContracts.Names.EndRound) :: RemoteEvent?

	-- Subscribe during construction: MapService starts Gate proximity sensing in Init,
	-- so its first Heartbeat must not race RoundService:Init's EventBus subscription.
	self._lobbyGateConnection = if context.EventBus then context.EventBus:On("LobbyGateTouched", function(player)
		if typeof(player) == "Instance" and player:IsA("Player") and player.Parent == Players then
			self:JoinArena(player)
		end
	end) else nil

	return self
end

function RoundService:Init()
	Players.PlayerAdded:Connect(function(player)
		-- Update the server-wide denominator for existing clients, then send the
		-- joining client its own authoritative UI snapshot.
		task.defer(function()
			if player.Parent == Players then
				self:_publishUiState()
				self:_sendUiStateToPlayer(player)
			end
		end)
	end)
	if self._joinRemote then
		self._joinRemote.OnServerEvent:Connect(function(player)
			self:JoinArena(player)
		end)
	end
	if self._leaveRemote then
		self._leaveRemote.OnServerEvent:Connect(function(player)
			self:LeaveArena(player)
		end)
	end
	if self._startSafeZoneRemote then
		-- This existing Start control now starts an Awaiting round immediately.
		-- The request is state- and participant-validated in RequestStartSafeZone.
		self._startSafeZoneRemote.OnServerEvent:Connect(function(player)
			self:RequestStartSafeZone(player)
		end)
	end
	if self._plus1MinuteRemote then
		self._plus1MinuteRemote.OnServerEvent:Connect(function(player)
			if not RunService:IsStudio() then return end
			self:RequestPlus1Minute(player)
		end)
	end
	if self._endRoundRemote then
		-- EndRound is a Studio-only debug hook; public clients are ignored above.
		self._endRoundRemote.OnServerEvent:Connect(function(player)
			if not RunService:IsStudio() then return end
			self:RequestEndRound(player)
		end)
	end

	Players.PlayerRemoving:Connect(function(_player)
		self._arenaTransitionInProgress[_player] = nil
		-- PlayerStateService also listens to PlayerRemoving. Defer the empty-Arena
		-- check and server-wide player-count broadcast until the disconnecting
		-- player's authoritative state has been removed.
		task.defer(function()
			self:_abortIfArenaEmpty()
			self:_publishUiState()
		end)
	end)

	RunService.Heartbeat:Connect(function(dt)
		self:_step(dt)
	end)

	self:_publishUiState()
end

function RoundService:IsRoundActive(): boolean
	return self._roundActive
end

function RoundService:IsRageActive(): boolean
	return self._rageActive
end

function RoundService:_activateRageIfDue()
	if self._rageActive or not self._roundActive or self._roundParticipantCount <= 1 or self._roundTimer < RAGE_START_SECONDS then return end
	self._rageActive = true
	local teamService = ServiceResolver.Get(self._context, "TeamService")
	if teamService and typeof(teamService.SetRageActive) == "function" then teamService:SetRageActive(true) end
	if self._popupRemote then self._popupRemote:FireAllClients("Rage mode active! All players are now enemies.") end
	self:_publishUiState()
end

function RoundService:IsPlayingState(): boolean
	return self._state == GameStates.MapRoundState.EarlyGame or self._state == GameStates.MapRoundState.FinalPhase
end

function RoundService:IsProgressionState(): boolean
	return self._state == GameStates.MapRoundState.Awaits
		or (self._roundActive and (
			self._state == GameStates.MapRoundState.EarlyGame
			or self._state == GameStates.MapRoundState.FinalPhase
		))
end

function RoundService:GetRoundId(): number
	return self._roundId
end

function RoundService:IsPlayerQueued(player: Player): boolean
	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	local state = stateService and stateService:GetState(player)
	if not state then return false end
	local participation = state.RoundParticipationState
	if participation == nil then
		-- Compatibility fallback for states created before participation was introduced.
		return state.LocationState ~= GameStates.SessionState.Lobby
	end
	return participation == GameStates.RoundParticipationState.Awaiting
		or participation == GameStates.RoundParticipationState.Playing
		or participation == GameStates.RoundParticipationState.Results
end

function RoundService:GetState()
	return self._state
end

function RoundService:GetRoundElapsed(): number
	return self._roundTimer
end

function RoundService:RequestStartSafeZone(player: Player)
	if self._state ~= GameStates.MapRoundState.Awaits then return end
	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	local state = stateService and stateService:GetState(player)
	if not state
		or state.LocationState ~= GameStates.SessionState.Arena
		or state.RoundParticipationState ~= GameStates.RoundParticipationState.Awaiting
		or state.IsTeleporting == true then
		return
	end
	self:_startEarlyGame()
end

-- Debug-only UnitTestUI tool; remove before public release.
function RoundService:RequestEndRound(player: Player)
	print(string.format("[DIAG][RoundService] RequestEndRound player=%s state=%s roundId=%d t=%.3f", player.Name, tostring(self._state), self._roundId, os.clock()))
	local now = os.clock()
	local lastRequestAt = self._lastEndRoundRequestByUserId[player.UserId]
	if lastRequestAt and now - lastRequestAt < END_ROUND_RATE_LIMIT_SECONDS then
		return
	end
	self._lastEndRoundRequestByUserId[player.UserId] = now
	self:_beginRoundEnd()
end

function RoundService:RequestPlus1Minute(_player: Player)
	if not self:IsPlayingState() then
		return
	end
	self._roundTimer += 60
	self:_activateRageIfDue()
	local safeZoneService = ServiceResolver.Get(self._context, "SafeZoneService")
	if safeZoneService and typeof(safeZoneService.SetElapsed) == "function" then
		safeZoneService:SetElapsed(self._roundTimer)
	end
	if self._roundParticipantCount == 1
		and self._state == GameStates.MapRoundState.EarlyGame
		and self._roundTimer >= RoundRewardConfig.SoloFinalPhaseSeconds then
		self:_setState(GameStates.MapRoundState.FinalPhase)
	elseif self._roundParticipantCount ~= 1 and self._state == GameStates.MapRoundState.EarlyGame and safeZoneService and safeZoneService:IsAtMinimumRadius() then
		self:_setState(GameStates.MapRoundState.FinalPhase)
	else
		self:_publishUiState()
	end
end

function RoundService:_notifyCountdown(player: Player, secondsRemaining: number)
	if self._context.EventBus then
		self._context.EventBus:Fire(
			"RoundCountdown",
			player,
			math.max(0, math.floor(secondsRemaining)),
			self._roundId
		)
	end
end

function RoundService:_notifyRoundEndCountdown(player: Player, secondsRemaining: number)
	if self._context.EventBus then
		self._context.EventBus:Fire(
			"RoundEndCountdown",
			player,
			math.max(0, math.floor(secondsRemaining)),
			self._roundId
		)
	end
end

function RoundService:_beginAwaitsCountdown()
	if self._state ~= GameStates.MapRoundState.Lobby then
		return
	end

	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	local mapService = ServiceResolver.Get(self._context, "MapService")
	if not stateService or not mapService then
		warn("[RoundService] Cannot begin Awaits: required services are unavailable.")
		return
	end

	self._awaitsElapsed = 0
	self._lastCountdownSentSeconds = AWAIT_COUNTDOWN_SECONDS
	self._roundArenaMapName = self._roundArenaMapName or mapService:GetDefaultArenaMapName()

	-- Gate proximity scanning holds direct references to LobbyMap Gate parts,
	-- independently of the active map. Keep Arena active while players prepare
	-- there so Food/Trap/Spawn queries resolve against the same Arena map.
	if mapService:GetActiveMap() ~= self._roundArenaMapName then
		mapService:ActivateMap(self._roundArenaMapName)
	end

	self:_setState(GameStates.MapRoundState.Awaits)
	for _, player in ipairs(Players:GetPlayers()) do
		local state = stateService:GetState(player)
		if state and state.LocationState == GameStates.SessionState.Arena then
			self:_notifyCountdown(player, AWAIT_COUNTDOWN_SECONDS)
		end
	end
end

function RoundService:_beginArenaTransition(player: Player, stateService: any): boolean
	if self._arenaTransitionInProgress[player] then return false end
	local state = stateService and stateService:GetState(player)
	if not state or state.IsTeleporting == true then return false end
	self._arenaTransitionInProgress[player] = true
	stateService:SetTeleporting(player, true)
	return true
end

function RoundService:_endArenaTransition(player: Player, stateService: any)
	self._arenaTransitionInProgress[player] = nil
	if player.Parent == Players and stateService then
		stateService:SetTeleporting(player, false)
	end
end

function RoundService:_hasArenaTransitionInProgress(): boolean
	for player, active in pairs(self._arenaTransitionInProgress) do
		if active and player.Parent == Players then return true end
	end
	return false
end

function RoundService:_allowArenaTransition(player: Player): boolean
	local rateLimiter = ServiceResolver.Get(self._context, "RateLimiter")
	return rateLimiter == nil
		or rateLimiter:Allow("ArenaTransition", tostring(player.UserId), 1, os.clock())
end

function RoundService:JoinArena(player: Player)
	if self._state == GameStates.MapRoundState.RoundEnd or self._state == GameStates.MapRoundState.PostRound or self._roundStarting then
		if self._popupRemote then self._popupRemote:FireClient(player, "The round is starting or ending. Join the next round instead.") end
		return
	end

	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	local playerService = ServiceResolver.Get(self._context, "PlayerService")
	local mapService = ServiceResolver.Get(self._context, "MapService")
	if not stateService or not playerService or not mapService then
		warn("[RoundService] Cannot join Arena: required services are unavailable.")
		return
	end

	local state = stateService:GetState(player)
	if not state or state.IsTeleporting == true or state.LocationState ~= GameStates.SessionState.Lobby then
		if state and self._state == GameStates.MapRoundState.Awaits then
			self:_notifyCountdown(player, math.max(1, math.ceil(AWAIT_COUNTDOWN_SECONDS - self._awaitsElapsed)))
		end
		return
	end
	if self._arenaTransitionInProgress[player] or not self:_allowArenaTransition(player) then return end
	if not self:_beginArenaTransition(player, stateService) then return end

	local arenaMapName = if self._roundActive
		then (self._roundArenaMapName or mapService:GetActiveMap() or mapService:GetDefaultArenaMapName())
		else (self._roundArenaMapName or mapService:GetDefaultArenaMapName())
	-- Arena participants use the established arena spawn policy. SelectedPlayerMode
	-- is a Lobby presentation choice; forced Human remains the only Arena override.
	local spawnMode = stateService:ResolveArenaSpawnMode(player)

	local ok, spawned = pcall(function()
		if self._roundActive then
			if mapService:GetActiveMap() ~= arenaMapName then mapService:ActivateMap(arenaMapName) end
		else
			self._roundArenaMapName = arenaMapName
			-- Lobby Gate detection is independent of active map generation.
			if mapService:GetActiveMap() ~= arenaMapName then mapService:ActivateMap(arenaMapName) end
		end
		stateService:BeginRoundProgression(player, self._roundId)
		return playerService:SpawnForActiveMode(player, nil, arenaMapName, spawnMode)
	end)
	if not ok or not spawned then
		stateService:ResetRoundProgression(player)
		self:_endArenaTransition(player, stateService)
		warn(string.format("[RoundService] Arena spawn failed for %s on %s: %s", player.Name, arenaMapName, tostring(spawned)))
		return
	end

	stateService:SetCurrentMap(player, arenaMapName)
	stateService:SetLocationState(player, GameStates.SessionState.Arena)
	stateService:SetRoundParticipationState(player, if self._roundActive
		then GameStates.RoundParticipationState.Playing
		else GameStates.RoundParticipationState.Awaiting)

	-- Keep the transition lock until the lifecycle decision is complete. This
	-- prevents the countdown/Start path from spawning the same participant twice.
	if self._roundActive then
		self._roundParticipantCount += 1
		local teamService = ServiceResolver.Get(self._context, "TeamService")
		if self._rageActive then
			stateService:SetTeamId(player, nil)
		elseif teamService and typeof(teamService.AssignBalancedTeam) == "function" then
			teamService:AssignBalancedTeam(player)
		end
	elseif self._state == GameStates.MapRoundState.Lobby then
		self:_beginAwaitsCountdown()
	elseif self._state == GameStates.MapRoundState.Awaits then
		self:_notifyCountdown(player, math.max(1, math.ceil(AWAIT_COUNTDOWN_SECONDS - self._awaitsElapsed)))
	elseif self._state == GameStates.MapRoundState.RoundEnd or self._state == GameStates.MapRoundState.PostRound then
		-- Results/PostRound own the next Lobby spawn. PostRound waits for this
		-- transition lock before replacing the newly loaded Arena character.
		stateService:SetRoundParticipationState(player, GameStates.RoundParticipationState.Results)
		self:_endArenaTransition(player, stateService)
		self:_publishUiState()
		return
	else
		self:_endArenaTransition(player, stateService)
		warn(string.format("[RoundService] Join completed in unexpected round state %s for %s.", tostring(self._state), player.Name))
		return
	end

	self:_endArenaTransition(player, stateService)
	self:_publishUiState()
end

function RoundService:LeaveArena(player: Player)
	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	local playerService = ServiceResolver.Get(self._context, "PlayerService")
	local mapService = ServiceResolver.Get(self._context, "MapService")
	local state = stateService and stateService:GetState(player)
	if not (stateService and playerService and mapService and state) then
		warn("[RoundService] Cannot leave Arena: required services or player state are unavailable.")
		return
	end
	if state.IsTeleporting == true or state.LocationState == GameStates.SessionState.Lobby then return end

	-- Leaving is allowed only during preparation. Once combat starts, the server
	-- rejects every client leave request; RoundEnd/PostRound are server-owned too.
	if self._roundStarting
		or self._roundActive
		or self:IsPlayingState()
		or self._state == GameStates.MapRoundState.RoundEnd
		or self._state == GameStates.MapRoundState.PostRound then
		if self._popupRemote then
			self._popupRemote:FireClient(player, "You cannot return to Lobby while the round is in progress.")
		end
		return
	end
	if self._state ~= GameStates.MapRoundState.Awaits then return end
	if self._arenaTransitionInProgress[player] or not self:_allowArenaTransition(player) then return end
	if not self:_beginArenaTransition(player, stateService) then return end

	local lobbyMode = state.SelectedPlayerMode or GameStates.PlayerMode.Human
	local ok, spawned = pcall(function()
		return playerService:SpawnForActiveMode(player, 1, "LobbyMap", lobbyMode)
	end)
	if not ok or not spawned then
		self:_endArenaTransition(player, stateService)
		warn(string.format("[RoundService] Lobby spawn failed while %s was leaving Awaiting: %s", player.Name, tostring(spawned)))
		return
	end

	stateService:SetCurrentMap(player, "LobbyMap")
	stateService:SetLocationState(player, GameStates.SessionState.Lobby)
	stateService:ResetRoundProgression(player)

	local teamService = ServiceResolver.Get(self._context, "TeamService")
	if teamService and typeof(teamService.ClearPlayerTeam) == "function" then
		teamService:ClearPlayerTeam(player)
	end
	self:_endArenaTransition(player, stateService)
	self:_abortIfArenaEmpty()
	self:_publishUiState()
end

function RoundService:_clearRoundScopedConsumableBuffs()
	local flagService = ServiceResolver.Get(self._context, "FlagService")
	if not flagService or typeof(flagService.RemoveFlag) ~= "function" then return end
	for _, player in ipairs(Players:GetPlayers()) do
		flagService:RemoveFlag(player, "DamageBoosted")
		flagService:RemoveFlag(player, "HPBoosted")
	end
end

function RoundService:_abortIfArenaEmpty(): boolean
	if self:_hasArenaTransitionInProgress() or self:_countArenaPlayers() > 0
		or self._state == GameStates.MapRoundState.RoundEnd
		or self._state == GameStates.MapRoundState.PostRound
		or (self._state == GameStates.MapRoundState.Lobby and not self._roundActive) then
		return false
	end

	self:_clearRoundScopedConsumableBuffs()
	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	if stateService then
		for _, member in ipairs(Players:GetPlayers()) do
			stateService:ResetRoundProgression(member)
		end
	end

	self._roundId += 1
	self._roundActive = false
	self._roundStarting = false
	self._rageActive = false
	self._roundTimer = 0
	self._roundEndElapsed = 0
	self._lastRoundEndCountdownSentSeconds = nil :: number?
	self._awaitsElapsed = 0
	self._lastCountdownSentSeconds = nil
	self._roundParticipantCount = 0
	self._roundRewardsGranted = false
	self._roundArenaMapName = nil

	local teamService = ServiceResolver.Get(self._context, "TeamService")
	if teamService and typeof(teamService.SetRageActive) == "function" then
		teamService:SetRageActive(false)
	end
	local safeZoneService = ServiceResolver.Get(self._context, "SafeZoneService")
	if safeZoneService and typeof(safeZoneService.Reset) == "function" then
		safeZoneService:Reset()
	end
	local mapService = ServiceResolver.Get(self._context, "MapService")
	if mapService and typeof(mapService.ActivateMap) == "function" then
		mapService:ActivateMap("LobbyMap")
	end
	local leaderboardService = ServiceResolver.Get(self._context, "LeaderboardService")
	if leaderboardService and typeof(leaderboardService.ResetForNewRound) == "function" then
		leaderboardService:ResetForNewRound()
	end

	self:_setState(GameStates.MapRoundState.Lobby)
	self:_publishUiState()
	return true
end

function RoundService:_countArenaPlayers(): number
	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	if not stateService then
		return 0
	end
	local count = 0
	for _, player in ipairs(Players:GetPlayers()) do
		local state = stateService:GetState(player)
		if state and state.LocationState == GameStates.SessionState.InGame then
			count += 1
		end
	end
	return count
end

function RoundService:_countAliveArenaPlayers(): number
	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	if not stateService then
		return 0
	end
	local count = 0
	for _, player in ipairs(Players:GetPlayers()) do
		local state = stateService:GetState(player)
		if state and state.LocationState ~= GameStates.SessionState.Lobby and state.IsAlive and state.ActivePlayerMode == GameStates.PlayerMode.Launcher then
			count += 1
		end
	end
	return count
end

function RoundService:_findLastAlivePlayerName(): string?
	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	if not stateService then
		return nil
	end
	for _, player in ipairs(Players:GetPlayers()) do
		local state = stateService:GetState(player)
		if state and state.LocationState ~= GameStates.SessionState.Lobby and state.IsAlive and state.ActivePlayerMode == GameStates.PlayerMode.Launcher then
			return player.Name
		end
	end
	return nil
end

function RoundService:_setState(nextState: string)
	if self._state == nextState then
		return
	end
	local previousState = self._state
	self._state = nextState
	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	if stateService then
		for _, player in ipairs(Players:GetPlayers()) do
			local state = stateService:GetState(player)
			if state and state.LocationState ~= GameStates.SessionState.Lobby then
				stateService:SetLocationState(player, GameStates.SessionState.InGame)
			end
		end
	end
	self:_publishUiState()
	if self._context.EventBus then
		self._context.EventBus:Fire("RoundStateChanged", {
			State = nextState,
			PreviousState = previousState,
			RoundId = self._roundId,
		})
	end
end

function RoundService:_startEarlyGame()
	if self._state ~= GameStates.MapRoundState.Awaits
		or self._roundStarting
		or self:_hasArenaTransitionInProgress() then
		return
	end
	self._roundStarting = true

	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	local playerService = ServiceResolver.Get(self._context, "PlayerService")
	local mapService = ServiceResolver.Get(self._context, "MapService")
	if not stateService or not playerService or not mapService then
		self._roundStarting = false
		warn("[RoundService] Cannot start round: required services are unavailable.")
		return
	end

	local roundPlayers = {}
	for _, player in ipairs(Players:GetPlayers()) do
		local state = stateService:GetState(player)
		if state and state.LocationState ~= GameStates.SessionState.Lobby and state.IsTeleporting ~= true then
			stateService:BeginRoundProgression(player, self._roundId)
			stateService:ResetForNewRound(player)
			table.insert(roundPlayers, player)
		end
	end

	if #roundPlayers == 0 then
		self._roundStarting = false
		self:_abortIfArenaEmpty()
		return
	end

	local arenaMapName = self._roundArenaMapName or mapService:GetDefaultArenaMapName()
	mapService:ActivateMap(arenaMapName)
	self._roundArenaMapName = arenaMapName

	local teamService = ServiceResolver.Get(self._context, "TeamService")
	if teamService and typeof(teamService.AssignBalancedTeams) == "function" then
		teamService:AssignBalancedTeams(roundPlayers)
	end

	self._roundActive = true
	self._rageActive = false
	self._roundTimer = 0
	self._roundParticipantCount = #roundPlayers
	self._roundRewardsGranted = false
	self._awaitsElapsed = 0
	self._lastCountdownSentSeconds = nil

	local safeZoneService = ServiceResolver.Get(self._context, "SafeZoneService")
	if safeZoneService and typeof(safeZoneService.Reset) == "function" then
		safeZoneService:Reset()
	end

	for _, player in ipairs(roundPlayers) do
		local spawnMode = stateService:ResolveArenaSpawnMode(player)
		playerService:SpawnForActiveMode(player, nil, arenaMapName, spawnMode)
		stateService:SetCurrentMap(player, arenaMapName)
		stateService:SetLocationState(player, GameStates.SessionState.InGame)
	end

	self:_setState(GameStates.MapRoundState.EarlyGame)
	self._roundStarting = false
	local feedbackRemote = self._context.Remotes:FindFirstChild(RemoteContracts.Names.GameplayFeedback)
	if feedbackRemote and feedbackRemote:IsA("RemoteEvent") then
		for _, player in ipairs(roundPlayers) do
			feedbackRemote:FireClient(player, { EventType = "RoundStart", Payload = { RoundId = self._roundId } })
		end
	end
	if self._popupRemote then
		self._popupRemote:FireAllClients("Safe zone is shrinking. EXP gain is now 100%.")
	end
end

function RoundService:_freezeArenaPlayers(frozen: boolean)
	local playerService = ServiceResolver.Get(self._context, "PlayerService")
	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	if not playerService or not stateService then
		return
	end
	for _, player in ipairs(Players:GetPlayers()) do
		local state = stateService:GetState(player)
		if state and state.LocationState ~= GameStates.SessionState.Lobby then
			local root = playerService:GetRoot(player)
			if root then
				root.Anchored = frozen
				if frozen then
					self._frozenRoots[player] = root
				else
					self._frozenRoots[player] = nil
				end
			end
		end
	end
end

function RoundService:_beginRoundEnd()
	if self._state == GameStates.MapRoundState.RoundEnd
		or self._state == GameStates.MapRoundState.PostRound
		or not self._roundActive
		or self._roundRewardsGranted then
		return
	end

	self._roundActive = false
	self._roundRewardsGranted = true
	self._rageActive = false
	local teamService = ServiceResolver.Get(self._context, "TeamService")
	if teamService and typeof(teamService.SetRageActive) == "function" then
		teamService:SetRageActive(false)
	end
	self._roundEndElapsed = 0
	self._lastRoundEndCountdownSentSeconds = ROUND_END_RESULTS_SECONDS

	local playerStateService = ServiceResolver.Get(self._context, "PlayerStateService")
	local participants = {}
	local survivors = {}
	for _, participant in ipairs(Players:GetPlayers()) do
		local state = playerStateService and playerStateService:GetState(participant) or nil
		if state and state.LocationState ~= GameStates.SessionState.Lobby then
			playerStateService:SetRoundParticipationState(participant, GameStates.RoundParticipationState.Results)
			table.insert(participants, participant)
			if state.IsAlive == true and state.ActivePlayerMode == GameStates.PlayerMode.Launcher then
				table.insert(survivors, participant)
			end
			if self._context.EventBus then
				self._context.EventBus:Fire("RoundCompleted", participant, self._roundId, state.IsAlive == true)
			end
		end
	end

	self:_clearRoundScopedConsumableBuffs()
	local winner = if #survivors == 1 then survivors[1] else nil
	if winner then
		PetVisualSignal.TriggerDance(winner)
		local feedbackRemote = self._context.Remotes:FindFirstChild(RemoteContracts.Names.GameplayFeedback)
		if feedbackRemote and feedbackRemote:IsA("RemoteEvent") then
			feedbackRemote:FireClient(winner, {
				EventType = "RoundVictory",
				Payload = { RoundId = self._roundId },
			})
		end
	end
	local progressPointService = ServiceResolver.Get(self._context, "ProgressPointService")

	self:_setState(GameStates.MapRoundState.RoundEnd)
	for _, participant in ipairs(participants) do
		self:_notifyRoundEndCountdown(participant, ROUND_END_RESULTS_SECONDS)
	end

	if progressPointService and typeof(progressPointService.AwardRoundGiftBoxes) == "function" then
		progressPointService:AwardRoundGiftBoxes(participants, winner)
	else
		warn("[RoundService] ProgressPointService.AwardRoundGiftBoxes is unavailable; placement rewards were not granted.")
	end
end

function RoundService:_startPostRound()
	self._rageActive = false
	local teamService = ServiceResolver.Get(self._context, "TeamService")
	if teamService and typeof(teamService.SetRageActive) == "function" then teamService:SetRageActive(false) end
	self:_setState(GameStates.MapRoundState.PostRound)
	self:_freezeArenaPlayers(false)

	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	local mapService = ServiceResolver.Get(self._context, "MapService")
	if mapService then
		mapService:ActivateMap("LobbyMap")
	end
	local safeZoneService = ServiceResolver.Get(self._context, "SafeZoneService")
	if safeZoneService and typeof(safeZoneService.Reset) == "function" then
		safeZoneService:Reset()
	end
	for _, player in ipairs(Players:GetPlayers()) do
		-- A Gate/Join character load may still be yielding from the last frame.
		-- Wait for its server-owned transition to finish before the authoritative
		-- PostRound Lobby spawn so the two paths cannot race each other.
		while self._arenaTransitionInProgress[player] and player.Parent == Players do
			task.wait(0.05)
		end
		if player.Parent ~= Players then continue end
		local lobbyMode = stateService and stateService:GetState(player) and stateService:GetState(player).SelectedPlayerMode or GameStates.PlayerMode.Human
		ServiceResolver.Get(self._context, "PlayerService"):SpawnForActiveMode(player, 1, "LobbyMap", lobbyMode)
		if stateService then
			stateService:ClearHumanQualification(player)
			stateService:SetTeamId(player, nil)
			stateService:SetCurrentMap(player, "LobbyMap")
			stateService:SetLocationState(player, GameStates.SessionState.Lobby)
		end
		if teamService and typeof(teamService.ClearPlayerTeam) == "function" then teamService:ClearPlayerTeam(player) end
		if stateService then stateService:ResetRoundProgression(player) end
	end

	local leaderboardService = ServiceResolver.Get(self._context, "LeaderboardService")
	if leaderboardService and typeof(leaderboardService.ResetForNewRound) == "function" then
		leaderboardService:ResetForNewRound()
	end

	self._roundId += 1
	self._roundTimer = 0
	self._roundEndElapsed = 0
	self._lastRoundEndCountdownSentSeconds = nil :: number?
	self._awaitsElapsed = 0
	self._lastCountdownSentSeconds = nil
	self._roundParticipantCount = 0
	self._roundRewardsGranted = false
	self._roundArenaMapName = nil
	self._roundActive = false
	self._roundStarting = false
	self:_setState(GameStates.MapRoundState.Lobby)
end

function RoundService:_step(dt: number)
	local safeZoneService = ServiceResolver.Get(self._context, "SafeZoneService")
	local arenaCount = self:_countArenaPlayers()

	if self._state == GameStates.MapRoundState.Lobby and arenaCount > 0 then
		self:_beginAwaitsCountdown()
	end

	if self._state == GameStates.MapRoundState.Awaits then
		if arenaCount <= 0 then
			self:_abortIfArenaEmpty()
			return
		end

		self._awaitsElapsed += dt
		local remaining = math.max(0, math.ceil(AWAIT_COUNTDOWN_SECONDS - self._awaitsElapsed))
		if remaining > 0 and remaining ~= self._lastCountdownSentSeconds then
			self._lastCountdownSentSeconds = remaining
			local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
			for _, player in ipairs(Players:GetPlayers()) do
				local state = stateService and stateService:GetState(player)
				if state and state.LocationState ~= GameStates.SessionState.Lobby then
					self:_notifyCountdown(player, remaining)
				end
			end
		end

		self._uiStateElapsed += dt
		if self._uiStateElapsed >= UI_STATE_TIMER_INTERVAL_SECONDS then
			self._uiStateElapsed = 0
			self:_publishUiState()
		end
		if self._awaitsElapsed >= AWAIT_COUNTDOWN_SECONDS then
			self:_startEarlyGame()
		end
	elseif self._state == GameStates.MapRoundState.EarlyGame or self._state == GameStates.MapRoundState.FinalPhase then
		self._roundTimer += dt
		self:_activateRageIfDue()
		self._uiStateElapsed += dt

		if self._roundParticipantCount == 1
			and self._state == GameStates.MapRoundState.EarlyGame
			and self._roundTimer >= RoundRewardConfig.SoloFinalPhaseSeconds then
			self:_setState(GameStates.MapRoundState.FinalPhase)
		elseif self._roundParticipantCount ~= 1
			and self._state == GameStates.MapRoundState.EarlyGame
			and safeZoneService
			and safeZoneService:IsAtMinimumRadius() then
			self:_setState(GameStates.MapRoundState.FinalPhase)
		end

		local aliveArenaPlayers = self:_countAliveArenaPlayers()
		local shouldEndForNoSurvivors = aliveArenaPlayers == 0
		local shouldEndForLastSurvivor = aliveArenaPlayers == 1
			and (self._roundParticipantCount ~= 1 or self._state == GameStates.MapRoundState.FinalPhase)
		if shouldEndForNoSurvivors or shouldEndForLastSurvivor then
			self:_beginRoundEnd()
		elseif self._lastUiAlivePlayers ~= aliveArenaPlayers
			or self._lastUiPlayerCount ~= arenaCount
			or self._uiStateElapsed >= UI_STATE_TIMER_INTERVAL_SECONDS then
			self._uiStateElapsed = 0
			self:_publishUiState()
		end
	elseif self._state == GameStates.MapRoundState.RoundEnd then
		self._roundEndElapsed += dt
		local remaining = math.max(0, math.ceil(ROUND_END_RESULTS_SECONDS - self._roundEndElapsed))
		if remaining > 0 and remaining ~= self._lastRoundEndCountdownSentSeconds then
			self._lastRoundEndCountdownSentSeconds = remaining
			local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
			for _, player in ipairs(Players:GetPlayers()) do
				local state = stateService and stateService:GetState(player)
				if state and state.LocationState ~= GameStates.SessionState.Lobby then
					self:_notifyRoundEndCountdown(player, remaining)
				end
			end
		end
		if self._roundEndElapsed >= ROUND_END_RESULTS_SECONDS then
			self:_startPostRound()
		end
	end
end

function RoundService:_publishUiState()
	if not self._uiStateRemote then
		return
	end
	local payload = self:_buildUiStatePayload()
	local alivePlayers = payload.AlivePlayers
	local playerCount = payload.PlayerCount
	local lastPayload = self._lastPublishedUiState
	if lastPayload then
		local changed = false
		for key, value in pairs(payload) do
			if lastPayload[key] ~= value then changed = true; break end
		end
		if not changed then
			for key in pairs(lastPayload) do if payload[key] == nil then changed = true; break end end
		end
		if not changed then return end
	end
	self._lastPublishedUiState = table.clone(payload)
	self._lastUiAlivePlayers = alivePlayers
	self._lastUiPlayerCount = playerCount
	self._uiStateRemote:FireAllClients(payload)
end

function RoundService:_buildUiStatePayload()
	local alivePlayers = if self:IsPlayingState() then self:_countAliveArenaPlayers() else 0
	local playerCount = self:_countArenaPlayers()
	local countdownRemaining = if self._state == GameStates.MapRoundState.Awaits
		then math.max(0, AWAIT_COUNTDOWN_SECONDS - self._awaitsElapsed)
		else self._roundTimer
	return {
		State = self._state,
		LocationState = self._state,
		AlivePlayers = alivePlayers,
		PlayerCount = playerCount,
		TotalServerPlayers = #Players:GetPlayers(),
		CurrentMap = ServiceResolver.Get(self._context, "MapService"):GetActiveMap() or "Unknown",
		TimeLeft = countdownRemaining,
		CountdownTimer = countdownRemaining,
		RoundElapsed = self._roundTimer,
		RoundActive = self._roundActive,
		RageActive = self._rageActive,
		RoundId = self._roundId,
	}
end

function RoundService:_sendUiStateToPlayer(player: Player)
	if self._uiStateRemote then
		self._uiStateRemote:FireClient(player, self:_buildUiStatePayload())
	end
end

return RoundService
