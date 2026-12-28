--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local BalanceConfig = require(ReplicatedStorage.Shared.Config.BalanceConfig)
local LevelConfig = require(ReplicatedStorage.Shared.Config.LevelConfig)
local LauncherConfig = require(ReplicatedStorage.Shared.Config.LauncherConfig)
local ItemConfig = require(ReplicatedStorage.Shared.Config.ItemConfig)
local LauncherStatResolver = require(ReplicatedStorage.Shared.Utils.LauncherStatResolver)
local PetStatResolver = require(ReplicatedStorage.Shared.Utils.PetStatResolver)
local AbilityConfig = require(ReplicatedStorage.Shared.Config.AbilityConfig)
local PhysicsConfig = require(ReplicatedStorage.Shared.Config.PhysicsConfig)
local GameStates = require(ReplicatedStorage.Shared.Constants.GameStates)
local RemoteContracts = require(ReplicatedStorage.Shared.RemoteContracts)
local PlayerStateTypes = require(ReplicatedStorage.Shared.Types.PlayerState)
local ServiceResolver = require(script.Parent.Infrastructure.ServiceResolver)

type PlayerState = PlayerStateTypes.PlayerState

-- Public dependency contract. Consumers should depend on this interface rather than
-- assuming a concrete PlayerStateService table is present at runtime.
export type IPlayerStateService = {
	IsLauncher: (self: IPlayerStateService, player: Player) -> boolean,
	IsHuman: (self: IPlayerStateService, player: Player) -> boolean,
	GetState: (self: IPlayerStateService, player: Player) -> PlayerState?,
	SetRoundParticipationState: (self: IPlayerStateService, player: Player, participationState: string) -> (),
	RecalculateDerivedStats: (self: IPlayerStateService, player: Player, forcePublish: boolean?) -> (),
	Heal: (self: IPlayerStateService, player: Player, amount: number, bypassPetHealingMultiplier: boolean?) -> number,
	PublishState: (self: IPlayerStateService, player: Player) -> (),
	SendStateSnapshot: (self: IPlayerStateService, player: Player) -> boolean,
}

local MOVEMENT_STATE = GameStates.PlayerState
local SNAPSHOT_REQUEST_COOLDOWN_SECONDS = 0.5

type BuffState = {
	DamageBoost: number,
	HpBoost: number,
	ExpBoost: number,
	ChargeBoost: number,
	Active: boolean,
}

type Context = {
	EventBus: any,
	Remotes: Folder,
	Services: any?,
	ServiceRegistry: any?,
}

local PlayerStateService = {}
PlayerStateService.__index = PlayerStateService

local function playerName(player: Player?): string
	return player and player.Name or "nil"
end

local function applyDamageLog(_message: string)
end

function PlayerStateService.new(context: Context)
	local self = setmetatable({}, PlayerStateService)
	self._context = context
	self._states = {} :: { [Player]: PlayerState }
	self._buffs = {} :: { [Player]: BuffState }
	self._lastAttacker = {} :: { [Player]: Player }
	self._damageDealt = {} :: { [Player]: number }
	self._launcherRuntime = {} :: { [Player]: any }
	self._stationaryRegenRuntime = {} :: { [Player]: any }
	self._lastPublishedStates = {} :: { [Player]: any }
	self._snapshotRequestCooldowns = {} :: { [Player]: number }
	self._stateUpdateRemote = context.Remotes:FindFirstChild(RemoteContracts.Names.StateUpdate) :: RemoteEvent
	self._requestStateSnapshotRemote = context.Remotes:FindFirstChild(RemoteContracts.Names.RequestStateSnapshot) :: RemoteEvent?
	self._attributeUpgradeRemote = context.Remotes:FindFirstChild("AttributeUpgrade") :: RemoteEvent?
	self._setPlayerModeRemote = context.Remotes:FindFirstChild("SetPlayerMode") :: RemoteEvent?
	return self
end

function PlayerStateService:ComputeSize(level: number): number
	return BalanceConfig.BaseSize + (math.max(level, 1) * BalanceConfig.LevelGrowthMultiplier)
end

function PlayerStateService:GetRequiredExp(level: number): number
	return LevelConfig.RequiredExp(level)
end

local function buildDefaultState(player: Player): PlayerState
	local launcher = LauncherConfig.BaseStats
	local state: PlayerState = {
		UserId = player.UserId,
		CurrentMap = nil,
		LocationState = GameStates.SessionState.Lobby,
		RoundParticipationState = GameStates.RoundParticipationState.None,
		TeamId = nil,
		Level = LevelConfig.StartingLevel,
		ProgressionRoundId = nil,
		Exp = LevelConfig.StartingExp,
		Size = launcher.size,
		MaxHP = launcher.maxHP,
		CurrentHP = launcher.maxHP,
		BaseLauncherMaxHP = launcher.maxHP,
		PetBonusMaxHP = 0,
		HPBoostBonus = 0,
		BaseDamage = launcher.baseDamage,
		LauncherBaseDamage = launcher.baseDamage,
		PetBonusDamage = 0,
		RegenerationRate = launcher.regen,
		ReflectDamage = launcher.reflectDamagePercent,
		LaunchSpeed = PhysicsConfig.Launch.SpeedMax,
		Weight = launcher.weight or 100,
		ChargeSpeed = 1,
		MoveSpeed = PhysicsConfig.Movement.MoveSpeed,
		DamageMultiplier = 1,
		HealingReceivedMultiplier = 1,
		HPBonus = 0,
		LaunchSpeedBonus = 0,
		RegenerationBonus = 0,
		KnockbackResistance = 0,
		LaunchershotType = "Normalduck",
		EquippedLauncherInstanceId = "default_normal_launcher",
		OwnedLaunchers = {
			default_normal_launcher = {
				definitionId = "Normalduck",
				star = 1,
				level = 1,
				acquiredAt = os.time(),
			},
		},
		OwnedPets = {},
		EquippedPets = { [1] = nil, [2] = nil },
		ChargeValue = 0,
		CurrentVelocity = Vector3.zero,
		InvulnerableUntil = 0,
		LastDamageTime = 0,
		InvulCooldownUntil = 0,
		Diamonds = 0,
		OwnedItems = {},
		ItemCooldownEnds = {},
		HpPotions = BalanceConfig.DefaultHpPotions,
		NextHpPotionUseTime = 0,
		RespawnCountThisMatch = 0,
		DeathCountThisMatch = 0,
		SelectedPlayerMode = GameStates.PlayerMode.Human,
		ActivePlayerMode = GameStates.PlayerMode.Human,
		ForcedHuman = false,
		FinalPhaseDeathConverted = false,
		AttributePoints = LevelConfig.StartingAttributePoints,
		DamageDealt = 0,
		IsTeleporting = false,
		CooldownEndTime = 0,
		LastReleaseDuration = 0,
		Attributes = {
			Damage = 0,
			MaxHP = 0,
			Regeneration = 0,
			Reflect = 0,
			LaunchSpeed = 0,
			ChargeSpeed = 0,
			MoveSpeed = 0,
		},
		IsAlive = true,
		IsCharging = false,
		MovementState = MOVEMENT_STATE.Idle,
		KnockbackStartTime = 0,
		KnockbackStopEvidenceFrames = 0,
		KnockbackImpactNormal = nil,
		KnockbackHitTimestamp = 0,
		KnockbackStunEndsAt = 0,
		KnockbackInitialSpeed = 0,
		KnockbackMaxEndsAt = 0,
		KnockbackAllowActiveBrake = true,
		KnockbackLockControlsUntilExit = false,
		IsVisible = true,
		StunnedUntil = 0,
		ScaleMultiplier = 1,
		BonusMaxHP = 0,
		BonusDamageMultiplier = 0,
		LevelDamageBonus = 0,
		ActiveFlags = {},
		Armor = 0,
		ExpBonus = 0,
		LaunchCooldownReduction = 0,
		RankPoints = 0,
		TotalPoints = 0,
		WeeklyPoints = 0,
	}

	return state
end

local function getFlagService(context: Context)
	return ServiceResolver.Get(context, "FlagService")
end

function PlayerStateService:Init()
	if not self._requestStateSnapshotRemote then
		warn("[PlayerStateService] RequestStateSnapshot RemoteEvent is missing; late clients may miss their initial inventory snapshot.")
	end
	if self._requestStateSnapshotRemote then
		self._requestStateSnapshotRemote.OnServerEvent:Connect(function(player: Player)
			local now = os.clock()
			local previousRequestAt = self._snapshotRequestCooldowns[player] or 0
			if now - previousRequestAt < SNAPSHOT_REQUEST_COOLDOWN_SECONDS then
				return
			end
			self._snapshotRequestCooldowns[player] = now
			self:SendStateSnapshot(player)
		end)
	end

	if self._attributeUpgradeRemote then
		self._attributeUpgradeRemote.OnServerEvent:Connect(function(player: Player, attributeName: string)
			self:TrySpendAttribute(player, attributeName)
		end)
	end
	if self._setPlayerModeRemote then
		self._setPlayerModeRemote.OnServerEvent:Connect(function(player: Player, modeName: string)
			local state = self:GetState(player)
			-- Mode selection is a Lobby-only operation even when PlayerService
			-- has not initialized; never let the fallback mutate Arena loadout state.
			if not state or state.LocationState ~= GameStates.SessionState.Lobby or state.IsTeleporting == true then
				self:PublishState(player)
				return
			end
			local playerService = ServiceResolver.Get(self._context, "PlayerService")
			if playerService and typeof(playerService.SwitchPlayerModeInLobby) == "function" then
				playerService:SwitchPlayerModeInLobby(player, modeName)
			else
				self:SetSelectedPlayerMode(player, modeName)
			end
		end)
	end

	Players.PlayerAdded:Connect(function(player)
		self._states[player] = buildDefaultState(player)
		self._buffs[player] = { DamageBoost = 0, HpBoost = 0, ExpBoost = 0, ChargeBoost = 0, Active = false }
		self._damageDealt[player] = 0
		local flagService = getFlagService(self._context)
		if flagService then
			flagService:EnsurePlayer(player)
		end
		self._launcherRuntime[player] = {}
		self:_syncProgressPoints(player)
		self:_syncInventoryFromData(player)
		self:_ensureStarterPet(player)
		self:SyncPetFromData(player)
		self:RecalculateDerivedStats(player, true)
	end)
	Players.PlayerRemoving:Connect(function(player)
		self._states[player] = nil
		self._buffs[player] = nil
		self._lastAttacker[player] = nil
		self._damageDealt[player] = nil
		local flagService = getFlagService(self._context)
		if flagService then
			flagService:ClearPlayer(player)
		end
		self._launcherRuntime[player] = nil
		self._stationaryRegenRuntime[player] = nil
		self._lastPublishedStates[player] = nil
		self._snapshotRequestCooldowns[player] = nil
	end)
	for _, player in ipairs(Players:GetPlayers()) do
		self._states[player] = buildDefaultState(player)
		self._buffs[player] = { DamageBoost = 0, HpBoost = 0, ExpBoost = 0, ChargeBoost = 0, Active = false }
		self._damageDealt[player] = 0
		local flagService = getFlagService(self._context)
		if flagService then
			flagService:EnsurePlayer(player)
		end
		self._launcherRuntime[player] = {}
		self:_syncProgressPoints(player)
		self:_syncInventoryFromData(player)
		self:_ensureStarterPet(player)
		self:SyncPetFromData(player)
		self:RecalculateDerivedStats(player, true)
	end
	self._stationaryRegenConnection = RunService.Heartbeat:Connect(function()
		self:_tickLauncherRegeneration()
	end)
end

function PlayerStateService:_syncInventoryFromData(player: Player)
	local dataService = ServiceResolver.Get(self._context, "PlayerDataService")
	local state = self._states[player]
	if not (dataService and state) then return end
	local data = dataService:GetData(player)
	state.OwnedItems = data.OwnedItems or {}
	state.OwnedLaunchers = data.OwnedLaunchers or state.OwnedLaunchers
	state.EquippedLauncherInstanceId = data.EquippedLauncherInstanceId or state.EquippedLauncherInstanceId
	state.HpPotions = math.max(0, math.floor(tonumber(state.OwnedItems.hp_potion) or 0))
	state.ItemCooldownEnds = state.ItemCooldownEnds or {}
end

function PlayerStateService:_ensureStarterPet(player: Player)
	local petService = ServiceResolver.Get(self._context, "PetService")
	if not petService or typeof(petService.GrantStarterPet) ~= "function" then
		return
	end
	petService:GrantStarterPet(player)
end

function PlayerStateService:_syncProgressPoints(player: Player)
	local playerDataService = ServiceResolver.Get(self._context, "PlayerDataService")
	local state = self._states[player]
	if not state or not playerDataService or typeof(playerDataService.GetProgressPoints) ~= "function" then
		return
	end
	local totalPoints, weeklyPoints = playerDataService:GetProgressPoints(player)
	state.RankPoints = totalPoints
	state.TotalPoints = totalPoints
	state.WeeklyPoints = weeklyPoints
end

function PlayerStateService:HasFlag(player: Player, flagName: string): boolean
	local flagService = getFlagService(self._context)
	return flagService ~= nil and flagService:HasFlag(player, flagName)
end

function PlayerStateService:GetFlag(player: Player, flagName: string): any?
	local flagService = getFlagService(self._context)
	return flagService and flagService:GetFlag(player, flagName) or nil
end

function PlayerStateService:ApplyFlag(player: Player, flagName: string, duration: number?, source: any?, data: any?): boolean
	local flagService = getFlagService(self._context)
	return flagService ~= nil and flagService:ApplyFlag(player, flagName, duration, source, data)
end

function PlayerStateService:RemoveFlag(player: Player, flagName: string, source: any?, data: any?)
	local flagService = getFlagService(self._context)
	if flagService then
		flagService:RemoveFlag(player, flagName, source, data)
	end
end

function PlayerStateService:IsStunned(player: Player): boolean
	local state = self._states[player]
	return (state ~= nil and (state.StunnedUntil or 0) > os.clock()) or self:HasFlag(player, "Stun") or self:HasFlag(player, "Petrify")
end

function PlayerStateService:IsFrozen(player: Player): boolean
	return self:HasFlag(player, "Petrify")
end

function PlayerStateService:GetActivePlayerMode(player: Player): string
	local state = self._states[player]
	return (state and state.ActivePlayerMode) or GameStates.PlayerMode.Human
end

function PlayerStateService:IsHuman(player: Player): boolean
	local state = self._states[player]
	return state ~= nil and state.ActivePlayerMode == GameStates.PlayerMode.Human
end

function PlayerStateService:_syncHumanCharacterHealth(player: Player, state: PlayerState)
	if not self:IsHuman(player) then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	local maxHealth = math.max(1, tonumber(BalanceConfig.HumanMaxHP) or 5000)
	if math.abs(humanoid.MaxHealth - maxHealth) > 0.01 then
		humanoid.MaxHealth = maxHealth
	end
	local health = math.clamp(tonumber(state.CurrentHP) or maxHealth, 0, maxHealth)
	if math.abs(humanoid.Health - health) > 0.01 then
		humanoid.Health = health
	end
end

function PlayerStateService:IsLauncher(player: Player): boolean
	local state = self._states[player]
	return state ~= nil and state.ActivePlayerMode == GameStates.PlayerMode.Launcher
end

function PlayerStateService:IsCombatParticipant(player: Player): boolean
	local state = self._states[player]
	return state ~= nil and state.IsAlive == true and state.LocationState ~= GameStates.SessionState.Lobby and state.ActivePlayerMode == GameStates.PlayerMode.Launcher
end

function PlayerStateService:SetSelectedPlayerMode(player: Player, modeName: string): boolean
	if modeName ~= GameStates.PlayerMode.Launcher and modeName ~= GameStates.PlayerMode.Human then
		return false
	end
	local state = self._states[player]
	if not state then
		return false
	end
	-- Lobby selection is client-driven UI, but server-authoritative and only accepted in Lobby.
	if state.LocationState ~= GameStates.SessionState.Lobby then
		self:PublishState(player)
		return false
	end
	state.SelectedPlayerMode = modeName
	self:PublishState(player)
	applyDamageLog(`PlayerStateService:ApplyDamage return true player={playerName(player)} amount={amount} beforeHP={before} afterHP={state.CurrentHP}`)
	return true
end

function PlayerStateService:_syncPetLifecycleForMode(player: Player, modeName: string)
	local effectService = ServiceResolver.Get(self._context, "PetAbilityService")
	if modeName == GameStates.PlayerMode.Launcher then
		if effectService and typeof(effectService.ActivateEquippedPets) == "function" then
			effectService:ActivateEquippedPets(player)
		end
	else
		if effectService and typeof(effectService.DeactivateAllPet) == "function" then
			effectService:DeactivateAllPet(player)
		end
	end
end

function PlayerStateService:SetActivePlayerMode(player: Player, modeName: string, forced: boolean?, publishNow: boolean?): boolean
	if modeName ~= GameStates.PlayerMode.Launcher and modeName ~= GameStates.PlayerMode.Human then
		return false
	end
	local state = self._states[player]
	if not state then
		return false
	end
	local previousMode = state.ActivePlayerMode
	state.ActivePlayerMode = modeName
	if modeName == GameStates.PlayerMode.Human then
		state.MaxHP = math.max(1, tonumber(BalanceConfig.HumanMaxHP) or 5000)
		state.BaseLauncherMaxHP = state.MaxHP
		state.PetBonusMaxHP = 0
		state.HPBoostBonus = 0
		state.CurrentHP = math.clamp(tonumber(state.CurrentHP) or state.MaxHP, 0, state.MaxHP)
	end
	state.MovementState = if modeName == GameStates.PlayerMode.Human then GameStates.PlayerState.Human else GameStates.PlayerState.Idle
	state.IsCharging = false
	state.ChargeValue = 0
	state.CurrentVelocity = Vector3.zero
	state.CooldownEndTime = 0
	state.KnockbackStartTime = 0
	state.KnockbackStopEvidenceFrames = 0
	state.KnockbackImpactNormal = nil
	state.KnockbackHitTimestamp = 0
	state.KnockbackStunEndsAt = 0
	state.KnockbackInitialSpeed = 0
	state.KnockbackMaxEndsAt = 0
	state.KnockbackAllowActiveBrake = true
	state.KnockbackLockControlsUntilExit = false
	if forced == true and modeName == GameStates.PlayerMode.Human then
		state.ForcedHuman = true
	end
	if previousMode ~= modeName then
		self:_syncPetLifecycleForMode(player, modeName)
	end
	self:_syncHumanCharacterHealth(player, state)
	if publishNow ~= false then
		self:PublishState(player)
	end
	return true
end

function PlayerStateService:ShouldForceHuman(player: Player): boolean
	local state = self._states[player]
	return state ~= nil and (state.ForcedHuman == true or state.FinalPhaseDeathConverted == true)
end

function PlayerStateService:ResolveArenaSpawnMode(player: Player): string
	local state = self._states[player]
	if state and self:ShouldForceHuman(player) then
		return GameStates.PlayerMode.Human
	end
	return GameStates.PlayerMode.Launcher
end

function PlayerStateService:ApplyStun(player: Player, duration: number)
	self:ApplyFlag(player, "Stun", duration)
end

function PlayerStateService:SetVisibility(player: Player, visible: boolean)
	local state = self._states[player]
	if not state then
		return
	end
	if visible then
		self:RemoveFlag(player, "Invisible")
	else
		self:ApplyFlag(player, "Invisible", nil)
	end
end

function PlayerStateService:GetState(player: Player): PlayerState?
	return self._states[player]
end

function PlayerStateService:GetAllStates(): { [Player]: PlayerState }
	return self._states
end

function PlayerStateService:_ensureDefaultLauncher(player: Player)
	local state = self._states[player]
	if not state then
		return
	end
	state.OwnedLaunchers = state.OwnedLaunchers or {}
	local equippedInstanceId = state.EquippedLauncherInstanceId
	local equippedInstance = equippedInstanceId and state.OwnedLaunchers[equippedInstanceId] or nil
	if equippedInstance and LauncherConfig.GetById(equippedInstance.definitionId) then
		return
	end
	local defaultInstanceId = "default_normal_launcher"
	state.OwnedLaunchers[defaultInstanceId] = state.OwnedLaunchers[defaultInstanceId] or {
		definitionId = LauncherConfig.DefaultLauncherId,
		star = 1,
		rarity = "Common",
		level = 1,
		acquiredAt = os.time(),
	}
	state.EquippedLauncherInstanceId = defaultInstanceId
	state.LaunchershotType = LauncherConfig.DefaultLauncherId
end

function PlayerStateService:RecalculateDerivedStats(player: Player, refillHealth: boolean?, preserveHealthRatio: boolean?)
	local state = self._states[player]
	if not state then
		return
	end
	local previousMaxHP = math.max(0, tonumber(state.MaxHP) or 0)
	local previousCurrentHP = math.clamp(tonumber(state.CurrentHP) or 0, 0, previousMaxHP)
	local previousHealthRatio = if previousMaxHP > 0 then previousCurrentHP / previousMaxHP else 1
	self:_ensureDefaultLauncher(player)

	local ownedLaunchers = state.OwnedLaunchers or {}
	local equippedInstanceId = state.EquippedLauncherInstanceId
	local equippedInstance = if equippedInstanceId then ownedLaunchers[equippedInstanceId] else nil
	local definitionId = (equippedInstance and equippedInstance.definitionId) or state.LaunchershotType or LauncherConfig.DefaultLauncherId
	local star = (equippedInstance and equippedInstance.star) or 1
	local launcherLevel = (equippedInstance and equippedInstance.level) or 1
	local launcherRarity = equippedInstance and equippedInstance.rarity or "Common"
	local launcherResolved = LauncherStatResolver.Resolve(definitionId, star, launcherLevel, launcherRarity, state.Level)
	local resolved = launcherResolved
	local petBonusMaxHP = 0
	local petBonusDamage = 0
	local dataService = ServiceResolver.Get(self._context, "PlayerDataService")
	if dataService and typeof(dataService.GetData) == "function" then
		local data = dataService:GetData(player)
		local equippedProgressions = PetStatResolver.GetEquippedProgressions(data.OwnedPets, data.EquippedPets)
		launcherResolved = PetStatResolver.ApplyLauncherModifiers(launcherResolved :: any, equippedProgressions) :: any
		resolved = PetStatResolver.Apply(launcherResolved :: any, equippedProgressions) :: any
		petBonusMaxHP = (tonumber(resolved.maxHP) or 0) - (tonumber(launcherResolved.maxHP) or 0)
		petBonusDamage = (tonumber(resolved.baseDamage) or 0) - (tonumber(launcherResolved.baseDamage) or 0)
		state.OwnedPets = data.OwnedPets or {}
		state.EquippedPets = data.EquippedPets or {}
		state.Diamonds = dataService:GetDiamonds(player)
	end

	state.HPBonus = 0
	state.RegenerationBonus = 0
	state.LaunchSpeedBonus = 0
	state.Size = (BalanceConfig.BaseSize * (1 + (math.max(state.Level - 1, 0) * 0.03))) * state.ScaleMultiplier
	state.BaseDamage = resolved.baseDamage
	state.LauncherBaseDamage = tonumber(launcherResolved.baseDamage) or 0
	state.PetBonusDamage = petBonusDamage
	state.DamageMultiplier = resolved.damageMultiplier
	state.HealingReceivedMultiplier = math.max(1, tonumber(resolved.healingReceivedMultiplier) or 1)
	state.RegenerationRate = resolved.regen
	state.ReflectDamage = resolved.reflectDamage
	state.LaunchSpeed = resolved.launchSpeed
	state.Weight = resolved.weight
	state.ChargeSpeed = 1
	state.MoveSpeed = resolved.moveSpeed
	state.Armor = resolved.armor
	state.ExpBonus = resolved.expBonus
	-- QuickReload stores a negative additive cooldown modifier in PetsConfig.
	-- Expose it as a positive reduction for LauncherService to consume.
	state.LaunchCooldownReduction = math.max(0, -(tonumber(resolved.launchCooldown) or 0))
	state.LaunchershotType = definitionId

	local hpBoost = self:GetFlag(player, "HPBoosted")
	local hpBoostPercent = hpBoost and hpBoost.Data and tonumber(hpBoost.Data.MaxHPBonusPercent) or 0
	if self:IsHuman(player) then
		state.BaseLauncherMaxHP = math.max(1, tonumber(BalanceConfig.HumanMaxHP) or 5000)
		state.PetBonusMaxHP = 0
		state.MaxHP = state.BaseLauncherMaxHP * (1 + math.max(0, hpBoostPercent) / 100)
		state.HPBoostBonus = state.MaxHP - state.BaseLauncherMaxHP
	else
		state.BaseLauncherMaxHP = tonumber(launcherResolved.maxHP) or 0
		state.PetBonusMaxHP = petBonusMaxHP
		state.MaxHP = resolved.maxHP * (1 + math.max(0, hpBoostPercent) / 100)
		state.HPBoostBonus = state.MaxHP - resolved.maxHP
	end
	if refillHealth then
		state.CurrentHP = state.MaxHP
	elseif preserveHealthRatio == true then
		state.CurrentHP = math.clamp(state.MaxHP * previousHealthRatio, 0, state.MaxHP)
	else
		state.CurrentHP = math.clamp(state.CurrentHP, 0, state.MaxHP)
	end
	self:_syncHumanCharacterHealth(player, state)
	self:PublishState(player)
end

function PlayerStateService:GetFinalStats(player: Player)
	local state = self._states[player]
	if not state then
		return nil
	end
	return {
		Damage = state.BaseDamage * (state.DamageMultiplier or 1),
		HP = state.MaxHP,
		Regeneration = state.RegenerationRate,
		Range = state.LaunchRange,
		Reflect = state.ReflectDamage,
		Armor = state.Armor or 0,
		ExpBonus = state.ExpBonus or 0,
	}
end

function PlayerStateService:AddDamageDealt(player: Player, amount: number)
	self._damageDealt[player] = (self._damageDealt[player] or 0) + math.max(amount, 0)
	local state = self._states[player]
	if state then
		state.DamageDealt = self._damageDealt[player]
		self:PublishState(player)
	end
end

function PlayerStateService:GetDamageDealt(player: Player): number
	return self._damageDealt[player] or 0
end

function PlayerStateService:SetAlive(player: Player, alive: boolean)
	local state = self._states[player]
	if not state then return end
	state.IsAlive = alive
	self:PublishState(player)
end

function PlayerStateService:ClearHumanQualification(player: Player)
	local state = self._states[player]
	if not state then
		return
	end
	state.DeathCountThisMatch = 0
	state.RespawnCountThisMatch = 0
	state.ForcedHuman = false
	state.FinalPhaseDeathConverted = false
	self:PublishState(player)
end

function PlayerStateService:RecordDeath(player: Player, roundState: string?): boolean
	local state = self._states[player]
	if not state then
		return false
	end
	local diedAsLauncher = state.ActivePlayerMode == GameStates.PlayerMode.Launcher
	state.DeathCountThisMatch = (state.DeathCountThisMatch or 0) + 1
	state.RespawnCountThisMatch = state.DeathCountThisMatch
	local shouldConvert = diedAsLauncher
	if roundState == GameStates.MapRoundState.FinalPhase then
		state.FinalPhaseDeathConverted = true
		shouldConvert = true
	end
	if shouldConvert then
		state.ForcedHuman = true
		state.ActivePlayerMode = GameStates.PlayerMode.Human
		state.MovementState = MOVEMENT_STATE.Human
	end
	self:PublishState(player)
	return shouldConvert
end

function PlayerStateService:SetCurrentMap(player: Player, mapName: string)
	local state = self._states[player]
	if not state then return end
	state.CurrentMap = mapName
	self:PublishState(player)
end

function PlayerStateService:SetLocationState(player: Player, location: string)
	local state = self._states[player]
	if not state then return end
	state.LocationState = location
	self:PublishState(player)
end

function PlayerStateService:SetRoundParticipationState(player: Player, participationState: string)
	local state = self._states[player]
	if not state then return end
	state.RoundParticipationState = participationState
	self:PublishState(player)
end

function PlayerStateService:SetTeamId(player: Player, teamId: string?)
	local state = self._states[player]
	if not state then
		return
	end
	state.TeamId = teamId
	self:PublishState(player)
end

function PlayerStateService:SetTeleporting(player: Player, isTeleporting: boolean)
	local state = self._states[player]
	if not state then return end
	state.IsTeleporting = isTeleporting
	self:PublishState(player)
end

function PlayerStateService:ApplyDamage(player: Player, amount: number, allowHumanDamage: boolean?): boolean
	applyDamageLog(`PlayerStateService:ApplyDamage enter player={playerName(player)} amount={amount}`)
	local state = self._states[player]
	if not state or not state.IsAlive or (self:IsHuman(player) and allowHumanDamage ~= true) or self:IsInvulnerable(player) then
		applyDamageLog(`PlayerStateService:ApplyDamage return false player={playerName(player)} amount={amount} hasState={state ~= nil} isAlive={state and state.IsAlive or false} isHuman={self:IsHuman(player)} invulnerable={self:IsInvulnerable(player)}`)
		return false
	end
	local before = state.CurrentHP
	state.CurrentHP = math.max(0, state.CurrentHP - math.max(0, amount))
	local damageTaken = before - state.CurrentHP
	applyDamageLog(`PlayerStateService:ApplyDamage applied player={playerName(player)} amount={amount} beforeHP={before} afterHP={state.CurrentHP}`)
	if damageTaken > 0 then
		local playerService = ServiceResolver.Get(self._context, "PlayerService")
		local hitbox = playerService and playerService:GetHitbox(player)
		if hitbox and playerService and typeof(playerService.ShowFloatingText) == "function" then
			playerService:ShowFloatingText(hitbox, "Damage", damageTaken)
		end
	end
	state.LastDamageTime = os.clock()
	self:_syncHumanCharacterHealth(player, state)
	self:PublishState(player)
	applyDamageLog(`PlayerStateService:ApplyDamage return true player={playerName(player)} amount={amount} beforeHP={before} afterHP={state.CurrentHP}`)
	return true
end

function PlayerStateService:Heal(player: Player, amount: number, bypassPetHealingMultiplier: boolean?)
	local state = self._states[player]
	if not state then return 0 end
	local before = state.CurrentHP
	local requestedAmount = math.max(0, tonumber(amount) or 0)
	local healingMultiplier = if bypassPetHealingMultiplier == true then 1 else math.max(1, tonumber(state.HealingReceivedMultiplier) or 1)
	state.CurrentHP = math.min(state.MaxHP, state.CurrentHP + (requestedAmount * healingMultiplier))
	local restored = state.CurrentHP - before
	self:_syncHumanCharacterHealth(player, state)
	local playerService = ServiceResolver.Get(self._context, "PlayerService")
	local hitbox = playerService and playerService:GetHitbox(player)
	if hitbox and playerService and restored > 0 and typeof(playerService.ShowFloatingTextForPlayer) == "function" then
		playerService:ShowFloatingTextForPlayer(player, hitbox, "Heal", restored)
	end
	self:PublishState(player)
	return restored
end

function PlayerStateService:_tickLauncherRegeneration()
	local now = os.clock()
	local playerService = ServiceResolver.Get(self._context, "PlayerService")
	local idleDelay = math.max(0, tonumber(BalanceConfig.LauncherRegenIdleDelaySeconds) or 3)
	local regenInterval = math.max(0.1, tonumber(BalanceConfig.LauncherRegenIntervalSeconds) or 5)
	local speedThreshold = math.max(0, tonumber(BalanceConfig.LauncherRegenSpeedThreshold) or 1)
	local roundService = ServiceResolver.Get(self._context, "RoundService")
	local roundState = roundService and roundService:GetState()
	local combatPhaseActive = roundState == GameStates.MapRoundState.EarlyGame
		or roundState == GameStates.MapRoundState.FinalPhase

	for player, state in pairs(self._states) do
		local eligible = combatPhaseActive
			and state.IsAlive == true
			and state.ActivePlayerMode == GameStates.PlayerMode.Launcher
			and state.LocationState ~= GameStates.SessionState.Lobby
			and state.MovementState == MOVEMENT_STATE.Idle
			and state.IsCharging ~= true
			and (tonumber(state.RegenerationRate) or 0) > 0
		if not eligible then
			self._stationaryRegenRuntime[player] = nil
			continue
		end

		local root = playerService and playerService:GetRoot(player)
		if not root then
			self._stationaryRegenRuntime[player] = nil
			continue
		end
		local speed = root.AssemblyLinearVelocity.Magnitude
		if speed > speedThreshold then
			self._stationaryRegenRuntime[player] = nil
			continue
		end

		local runtime = self._stationaryRegenRuntime[player]
		if not runtime or runtime.lastDamageTime ~= state.LastDamageTime then
			self._stationaryRegenRuntime[player] = {
				lastDamageTime = state.LastDamageTime,
				nextHealAt = now + idleDelay,
			}
			continue
		end

		if now >= runtime.nextHealAt then
			local maxHP = math.max(0, tonumber(state.MaxHP) or 0)
			local regenPercent = math.max(0, tonumber(state.RegenerationRate) or 0)
			if state.CurrentHP < maxHP and maxHP > 0 and regenPercent > 0 then
				self:Heal(player, maxHP * (regenPercent / 100))
			end
			runtime.nextHealAt = now + regenInterval
		end
	end
end

function PlayerStateService:TryConsumeHpPotion(player: Player): (boolean, string?)
	local itemService = ServiceResolver.Get(self._context, "ItemService")
	if itemService and typeof(itemService.TryConsume) == "function" then return itemService:TryConsume(player, "hp_potion") end
	return false, "ItemServiceUnavailable"
end

function PlayerStateService:_sendPotionFeedback(player: Player, result: string, payload: any?)
	local feedbackRemote = self._context.Remotes:FindFirstChild("GameplayFeedback") :: RemoteEvent?
	if feedbackRemote then
		local message = payload or {}
		if type(message.RetryAt) == "number" then
			message.RetryAt = Workspace:GetServerTimeNow() + math.max(0, message.RetryAt - os.clock())
		end
		message.Result = result
		feedbackRemote:FireClient(player, {
			EventType = "HpPotionUseResult",
			Payload = message,
		})
	end
end

function PlayerStateService:MarkInvulnerable(player: Player, duration: number)
	local state = self._states[player]
	if not state then return end
	state.InvulnerableUntil = os.clock() + duration
end

function PlayerStateService:IsInvulnerable(player: Player): boolean
	local state = self._states[player]
	return state ~= nil and (state.InvulnerableUntil > os.clock() or self:HasFlag(player, "Invulnerable"))
end

function PlayerStateService:CanGainRoundExp(player: Player): boolean
	local state = self._states[player]
	if not state or state.LocationState == GameStates.SessionState.Lobby or state.ProgressionRoundId == nil then return false end
	local roundService = ServiceResolver.Get(self._context, "RoundService")
	if not roundService or typeof(roundService.IsProgressionState) ~= "function" or typeof(roundService.GetRoundId) ~= "function" then return false end
	return roundService:IsProgressionState() and state.ProgressionRoundId == roundService:GetRoundId()
end

function PlayerStateService:GrantExp(player: Player, amount: number)
	local state = self._states[player]
	if not state or not self:CanGainRoundExp(player) then return end
	local expBonus = 1 + math.max(0, state.ExpBonus or 0)
	local expFlag = self:GetFlag(player, "EXPBoosted")
	if expFlag and expFlag.Data and type(expFlag.Data.ExpBonusPercent) == "number" then
		expBonus += math.max(0, expFlag.Data.ExpBonusPercent) / 100
	end
	local gainedExp = if state.Level >= LevelConfig.MaxLevel then 0 else math.max(0, amount) * expBonus
	if state.Level >= LevelConfig.MaxLevel then
		state.Exp = 0
	else
		state.Exp += gainedExp
	end
	while state.Level < LevelConfig.MaxLevel do
		local requiredExp = self:GetRequiredExp(state.Level)
		if state.Exp < requiredExp then break end
		state.Exp -= requiredExp
		state.Level += 1
		state.AttributePoints += 1
		self._context.EventBus:Fire("LevelUp", player, state.Level)
	end
	if state.Level >= LevelConfig.MaxLevel then
		state.Exp = 0
	end
	self:PublishState(player)
	if gainedExp > 0 then
		local playerService = ServiceResolver.Get(self._context, "PlayerService")
		local hitbox = playerService and playerService:GetHitbox(player)
		if hitbox and playerService and typeof(playerService.ShowFloatingTextForPlayer) == "function" then
			playerService:ShowFloatingTextForPlayer(player, hitbox, "Exp", gainedExp)
		end
	end
end

function PlayerStateService:GrantLevelsForDebug(player: Player, requestedLevels: number): number
	local state = self._states[player]
	if not state or typeof(requestedLevels) ~= "number" or not self:CanGainRoundExp(player) then return 0 end
	local levelsToGrant = math.clamp(math.floor(requestedLevels), 0, 5)
	local granted = 0
	while granted < levelsToGrant and state.Level < LevelConfig.MaxLevel do
		state.Level += 1
		state.AttributePoints += 1
		granted += 1
		self._context.EventBus:Fire("LevelUp", player, state.Level)
	end
	if state.Level >= LevelConfig.MaxLevel then state.Exp = 0 end
	if granted > 0 then self:PublishState(player) end
	return granted
end



function PlayerStateService:AddGrowth(player: Player, amount: number)
	local state = self._states[player]
	if not state then return end
	state.Size = math.max(0.5, state.Size + math.max(0, amount))
	self:PublishState(player)
end

function PlayerStateService:TryApplyExpPenalty(player: Player, penalty: number): boolean
	local state = self._states[player]
	if not state or not self:CanGainRoundExp(player) then return false end
	state.Exp = math.max(0, state.Exp - math.max(0, penalty))
	self:PublishState(player)
	return true
end

function PlayerStateService:BeginRoundProgression(player: Player, roundId: number): boolean
	local state = self._states[player]
	if not state then return false end
	local safeRoundId = math.max(1, math.floor(tonumber(roundId) or 1))
	if state.ProgressionRoundId == safeRoundId then return false end
	state.Level = LevelConfig.StartingLevel
	state.Exp = LevelConfig.StartingExp
	state.AttributePoints = LevelConfig.StartingAttributePoints
	state.ProgressionRoundId = safeRoundId
	self:RecalculateDerivedStats(player, true)
	if self._context.EventBus then self._context.EventBus:Fire("RoundProgressionReset", player, safeRoundId) end
	return true
end

function PlayerStateService:ResetRoundProgression(player: Player): boolean
	local state = self._states[player]
	if not state then return false end
	local changed = state.Level ~= LevelConfig.StartingLevel
		or state.Exp ~= LevelConfig.StartingExp
		or state.AttributePoints ~= LevelConfig.StartingAttributePoints
		or state.ProgressionRoundId ~= nil
	state.Level = LevelConfig.StartingLevel
	state.Exp = LevelConfig.StartingExp
	state.AttributePoints = LevelConfig.StartingAttributePoints
	state.ProgressionRoundId = nil
	state.RoundParticipationState = GameStates.RoundParticipationState.None
	if changed then self:RecalculateDerivedStats(player, false) else self:PublishState(player) end
	if self._context.EventBus then self._context.EventBus:Fire("RoundProgressionReset", player, nil) end
	return changed
end



function PlayerStateService:ResetForNewRound(player: Player)
	local state = self._states[player]
	if not state then return end
	state.RoundParticipationState = GameStates.RoundParticipationState.Playing
	state.IsAlive = true
	state.IsCharging = false
	state.ActivePlayerMode = GameStates.PlayerMode.Launcher
	state.MovementState = MOVEMENT_STATE.Idle
	state.CurrentVelocity = Vector3.zero
	state.ChargeValue = 0
	state.CooldownEndTime = 0
	state.LastReleaseDuration = 0
	state.KnockbackStartTime = 0
	state.KnockbackStopEvidenceFrames = 0
	state.KnockbackImpactNormal = nil
	state.KnockbackHitTimestamp = 0
	state.KnockbackStunEndsAt = 0
	state.KnockbackInitialSpeed = 0
	state.KnockbackMaxEndsAt = 0
	state.KnockbackAllowActiveBrake = true
	state.KnockbackLockControlsUntilExit = false
	state.DeathCountThisMatch = 0
	state.RespawnCountThisMatch = 0
	state.ForcedHuman = false
	state.FinalPhaseDeathConverted = false
	self._damageDealt[player] = 0
	state.DamageDealt = 0
	local flagService = getFlagService(self._context)
	state.ActiveFlags = if flagService then flagService:ResetPlayer(player) else {}
	self._launcherRuntime[player] = {}
	self:RecalculateDerivedStats(player, true)
end

function PlayerStateService:ResetForRespawn(player: Player)
	local state = self._states[player]
	if not state then return end
	state.IsAlive = true
	state.IsCharging = false
	state.MovementState = if state.ActivePlayerMode == GameStates.PlayerMode.Human then MOVEMENT_STATE.Human else MOVEMENT_STATE.Idle
	state.CurrentVelocity = Vector3.zero
	state.ChargeValue = 0
	state.CooldownEndTime = 0
	state.LastReleaseDuration = 0
	state.KnockbackStartTime = 0
	state.KnockbackStopEvidenceFrames = 0
	state.KnockbackImpactNormal = nil
	state.KnockbackHitTimestamp = 0
	state.KnockbackStunEndsAt = 0
	state.KnockbackInitialSpeed = 0
	state.KnockbackMaxEndsAt = 0
	state.KnockbackAllowActiveBrake = true
	state.KnockbackLockControlsUntilExit = false
	local flagService = getFlagService(self._context)
	state.ActiveFlags = if flagService then flagService:ResetPlayer(player) else {}
	self._launcherRuntime[player] = {}
	self:RecalculateDerivedStats(player, true)
end

local function cloneStateValue(value: any, seen: { [any]: any }?): any
	if type(value) ~= "table" then
		return value
	end
	seen = seen or {}
	if seen[value] then
		return seen[value]
	end
	local clone = {}
	seen[value] = clone
	for key, childValue in pairs(value) do
		clone[cloneStateValue(key, seen)] = cloneStateValue(childValue, seen)
	end
	return clone
end

-- State snapshots sent to clients convert ActiveFlags expiry deadlines from server-local
-- os.clock into the shared Workspace clock. Server gameplay continues using os.clock.
local function buildClientStateSnapshot(state: any): any
	local snapshot = cloneStateValue(state)
	local serverNow = Workspace:GetServerTimeNow()
	local localNow = os.clock()

	-- ItemService stores cooldown deadlines with server-local os.clock(); project
	-- them to the shared Workspace clock before clients compare them.
	if type(snapshot.NextHpPotionUseTime) == "number" then
		snapshot.NextHpPotionUseTime = if snapshot.NextHpPotionUseTime > 0
			then serverNow + math.max(0, snapshot.NextHpPotionUseTime - localNow)
			else 0
	end
	local itemCooldownEnds = snapshot.ItemCooldownEnds
	if type(itemCooldownEnds) == "table" then
		for itemId, cooldownEnd in pairs(itemCooldownEnds) do
			if type(cooldownEnd) == "number" then
				itemCooldownEnds[itemId] = if cooldownEnd > 0
					then serverNow + math.max(0, cooldownEnd - localNow)
					else 0
			end
		end
	end

	local activeFlags = snapshot.ActiveFlags
	if type(activeFlags) == "table" then
		for _, flag in pairs(activeFlags) do
			if type(flag) == "table" then
				if type(flag.ExpiresAt) == "number" then
					flag.ExpiresAt = serverNow + math.max(0, flag.ExpiresAt - localNow)
				end
				if type(flag.Sources) == "table" then
					for _, sourceFlag in pairs(flag.Sources) do
						if type(sourceFlag) == "table" and type(sourceFlag.ExpiresAt) == "number" then
							sourceFlag.ExpiresAt = serverNow + math.max(0, sourceFlag.ExpiresAt - localNow)
						end
					end
				end
			end
		end
	end

	return snapshot
end

local function stateValuesEqual(left: any, right: any, seen: { [any]: { [any]: boolean } }?): boolean
	if left == right then
		return true
	end
	if type(left) ~= "table" or type(right) ~= "table" then
		return false
	end
	seen = seen or {}
	seen[left] = seen[left] or {}
	if seen[left][right] then
		return true
	end
	seen[left][right] = true
	for key, leftValue in pairs(left) do
		if not stateValuesEqual(leftValue, right[key], seen) then
			return false
		end
	end
	for key in pairs(right) do
		if left[key] == nil then
			return false
		end
	end
	return true
end

function PlayerStateService:PublishState(player: Player)
	local state = self._states[player]
	if not state then
		return
	end

	local lastPublishedState = self._lastPublishedStates[player]
	if lastPublishedState and stateValuesEqual(state, lastPublishedState) then
		return
	end

	self._lastPublishedStates[player] = cloneStateValue(state)
	if self._stateUpdateRemote then
		self._stateUpdateRemote:FireClient(player, buildClientStateSnapshot(state))
	end
	self._context.EventBus:Fire("PlayerStateUpdated", player, state)
end

function PlayerStateService:SendStateSnapshot(player: Player): boolean
	local state = self._states[player]
	if not state or not self._stateUpdateRemote then
		return false
	end

	-- This is a direct response to a client initialization handshake. Do not use
	-- PublishState here: an unchanged state must still be resent to clients that
	-- connected after the original PlayerAdded publication.
	self._stateUpdateRemote:FireClient(player, buildClientStateSnapshot(state))
	return true
end

function PlayerStateService:SetCharging(player: Player, isCharging: boolean, chargeValue: number)
	local state = self._states[player]
	if not state then return end
	state.IsCharging = isCharging
	state.ChargeValue = math.clamp(chargeValue, 0, 1)
	self:PublishState(player)
end


function PlayerStateService:_applyMovementState(player: Player, state: PlayerState, movementState: string)
	local previousState = state.MovementState
	state.MovementState = movementState
	if movementState == MOVEMENT_STATE.Knockback and previousState ~= MOVEMENT_STATE.Knockback then
		local now = os.clock()
		state.KnockbackStartTime = now
		state.KnockbackStunEndsAt = now + PhysicsConfig.Knockback.InitialStunSeconds
		state.KnockbackStopEvidenceFrames = 0
		state.KnockbackAllowActiveBrake = true
		state.KnockbackLockControlsUntilExit = false
	elseif previousState == MOVEMENT_STATE.Knockback and movementState ~= MOVEMENT_STATE.Knockback then
		state.KnockbackStartTime = 0
		state.KnockbackStunEndsAt = 0
		state.KnockbackStopEvidenceFrames = 0
		state.KnockbackImpactNormal = nil
		state.KnockbackHitTimestamp = 0
		state.KnockbackInitialSpeed = 0
		state.KnockbackMaxEndsAt = 0
		state.KnockbackAllowActiveBrake = true
		state.KnockbackLockControlsUntilExit = false
	end
	self:PublishState(player)
end

function PlayerStateService:CanTransitionMovementState(player: Player, movementState: string): (boolean, string?)
	local state = self._states[player]
	if not state then
		return false, "missing_state"
	end
	local previousState = state.MovementState
	if previousState == movementState then
		return true, nil
	end
	local transitions = GameStates.MovementStateTransitions[previousState]
	if not transitions or transitions[movementState] ~= true then
		return false, string.format("invalid_movement_transition:%s->%s", tostring(previousState), tostring(movementState))
	end
	return true, nil
end

function PlayerStateService:TrySetMovementState(player: Player, movementState: string): boolean
	local state = self._states[player]
	local allowed, reason = self:CanTransitionMovementState(player, movementState)
	if not allowed or not state then
		warn(string.format("[PlayerStateService] Rejected movement transition for %s: %s", playerName(player), reason or "unknown"))
		return false
	end
	self:_applyMovementState(player, state, movementState)
	return true
end

function PlayerStateService:ForceSetMovementState(player: Player, movementState: string)
	local state = self._states[player]
	if not state then return end
	self:_applyMovementState(player, state, movementState)
end

function PlayerStateService:SetMovementState(player: Player, movementState: string)
	warn(string.format("[PlayerStateService] SetMovementState is deprecated; use TrySetMovementState or ForceSetMovementState for %s", playerName(player)))
	return self:TrySetMovementState(player, movementState)
end

function PlayerStateService:RecordKnockbackImpact(
	player: Player,
	impactNormal: Vector3,
	hitTimestamp: number?,
	initialSpeed: number?,
	knockbackPolicy: { AllowActiveBrake: boolean?, LockControlsUntilExit: boolean? }?
)
	local state = self._states[player]
	if not state then return end
	local now = os.clock()
	local planarNormal = Vector3.new(impactNormal.X, 0, impactNormal.Z)
	local speed = math.max(if typeof(initialSpeed) == "number" then initialSpeed else 0, 0)
	local durationAlpha = math.clamp(speed / math.max(PhysicsConfig.Knockback.MaxDurationSpeedScale, 0.001), 0, 1)
	local maxDuration = PhysicsConfig.Knockback.MaxDurationMin
		+ ((PhysicsConfig.Knockback.MaxDurationMax - PhysicsConfig.Knockback.MaxDurationMin) * durationAlpha)
	state.KnockbackStartTime = now
	state.KnockbackStunEndsAt = now + PhysicsConfig.Knockback.InitialStunSeconds
	state.KnockbackStopEvidenceFrames = 0
	state.KnockbackImpactNormal = if planarNormal.Magnitude > PhysicsConfig.Movement.AimDeadzone then planarNormal.Unit else nil
	state.KnockbackHitTimestamp = hitTimestamp or now
	state.KnockbackInitialSpeed = speed
	state.KnockbackMaxEndsAt = now + maxDuration
	state.KnockbackAllowActiveBrake = knockbackPolicy == nil or knockbackPolicy.AllowActiveBrake ~= false
	state.KnockbackLockControlsUntilExit = knockbackPolicy ~= nil and knockbackPolicy.LockControlsUntilExit == true
	self:PublishState(player)
end

function PlayerStateService:SetCooldownEndTime(player: Player, cooldownEndTime: number)
	local state = self._states[player]
	if not state then return end
	-- Keep the replicated cooldown deadline stable in the shared Workspace clock.
	-- LauncherService continues to validate its authoritative cooldown with os.clock().
	local remaining = math.max(0, cooldownEndTime - os.clock())
	state.CooldownEndTime = if cooldownEndTime > 0 then Workspace:GetServerTimeNow() + remaining else 0
	self:PublishState(player)
end

function PlayerStateService:SetLastReleaseDuration(player: Player, duration: number)
	local state = self._states[player]
	if not state then return end
	state.LastReleaseDuration = math.max(duration, 0)
	self:PublishState(player)
end

function PlayerStateService:ApplyLevelGrowth(player: Player)
	self:RecalculateDerivedStats(player, false)
	local state = self._states[player]
	if not state then
		return
	end
	self:Heal(player, state.MaxHP * 0.2)
end

function PlayerStateService:GetBuff(player: Player): BuffState?
	return self._buffs[player]
end

function PlayerStateService:TrySpendAttribute(player: Player, attributeName: string): boolean
	local _ = attributeName
	local state = self._states[player]
	if not state then
		return false
	end
	return false
end

function PlayerStateService:SpendDiamonds(player: Player, amount: number): boolean
	local dataService = ServiceResolver.Get(self._context, "PlayerDataService")
	if not dataService or typeof(dataService.SpendDiamonds) ~= "function" then
		return false
	end
	local spent = dataService:SpendDiamonds(player, amount, "PlayerStateService")
	if spent then
		local state = self._states[player]
		if state then
			state.Diamonds = dataService:GetDiamonds(player)
			self:PublishState(player)
		end
	end
	return spent
end

function PlayerStateService:ApplyMatchBuff(player: Player)
	self:PublishState(player)
end

function PlayerStateService:PrestigeReset(player: Player)
	self:PublishState(player)
end

function PlayerStateService:SetLastAttacker(victim: Player, attacker: Player)
	self._lastAttacker[victim] = attacker
end
function PlayerStateService:GetLastAttacker(victim: Player): Player?
	return self._lastAttacker[victim]
end
function PlayerStateService:ClearLastAttacker(victim: Player)
	self._lastAttacker[victim] = nil
end


function PlayerStateService:SyncPetFromData(player: Player)
	local state = self._states[player]
	local dataService = ServiceResolver.Get(self._context, "PlayerDataService")
	if not (state and dataService and typeof(dataService.GetData) == "function") then return end
	local data = dataService:GetData(player)
	state.OwnedPets = data.OwnedPets or {}
	state.EquippedPets = data.EquippedPets or {}
	local ownedPets = state.OwnedPets
	local equippedPets = state.EquippedPets
	for slot = 1, 2 do
		local instanceValue = equippedPets[slot] or equippedPets[tostring(slot)]
		local instanceId = if instanceValue == nil then nil else tostring(instanceValue)
		local ownedInstance = instanceId and ownedPets[instanceId] or nil
		local abilityId = if type(ownedInstance) == "table" and type(ownedInstance.abilityId) == "string" then ownedInstance.abilityId else nil
		local instanceAttribute = string.format("EquippedPetSlot%dInstanceId", slot)
		local abilityAttribute = string.format("EquippedPetSlot%dAbilityId", slot)
		local retiredDefinitionAttribute = string.format("EquippedPetSlot%dDefinitionId", slot)
		if player:GetAttribute(instanceAttribute) ~= instanceId then player:SetAttribute(instanceAttribute, instanceId) end
		if player:GetAttribute(abilityAttribute) ~= abilityId then player:SetAttribute(abilityAttribute, abilityId) end
		if player:GetAttribute(retiredDefinitionAttribute) ~= nil then
			player:SetAttribute(retiredDefinitionAttribute, nil)
		end
	end
	for _, attributeName in ipairs({ "EquippedPetSlot3InstanceId", "EquippedPetSlot3AbilityId", "EquippedPetSlot3DefinitionId" }) do
		if player:GetAttribute(attributeName) ~= nil then
			player:SetAttribute(attributeName, nil)
		end
	end
	self:PublishState(player)
end

function PlayerStateService:GetOwnedPets(player: Player): { [string]: any }
	self:SyncPetFromData(player)
	local state = self._states[player]
	return (state and state.OwnedPets) or {}
end

function PlayerStateService:GetEquippedPets(player: Player): { [any]: string }
	self:SyncPetFromData(player)
	local state = self._states[player]
	return (state and state.EquippedPets) or {}
end

function PlayerStateService:GetPetBySlot(player: Player, slot: any): string?
	local equipped = self:GetEquippedPets(player)
	return equipped[tonumber(slot) or slot]
end

function PlayerStateService:HasPet(player: Player, abilityId: string): boolean
	local owned = self:GetOwnedPets(player)
	for _, instanceId in pairs(self:GetEquippedPets(player)) do
		local instance = owned[instanceId]
		if instance and instance.abilityId == abilityId then return true end
	end
	return false
end

function PlayerStateService:EquipPet(player: Player, instanceId: string, slot: any?): (boolean, string?)
	local petService = ServiceResolver.Get(self._context, "PetService")
	if petService and typeof(petService.Equip) == "function" then return petService:Equip(player, instanceId, slot) end
	return false, "MissingPetService"
end

function PlayerStateService:UnequipPet(player: Player, slot: any): (boolean, string?)
	local petService = ServiceResolver.Get(self._context, "PetService")
	if petService and typeof(petService.Unequip) == "function" then return petService:Unequip(player, slot) end
	return false, "MissingPetService"
end

function PlayerStateService:SetLauncherType(player: Player, launcherId: string): boolean
	local state = self._states[player]
	if not state or not LauncherConfig.GetById(launcherId) then
		return false
	end
	state.LaunchershotType = launcherId
	state.EquippedLauncherInstanceId = nil
	self._launcherRuntime[player] = {}
	self:RecalculateDerivedStats(player, true)
	return true
end

function PlayerStateService:SetEquippedLauncherInstance(player: Player, instanceId: string): boolean
	local state = self._states[player]
	local ownedLaunchers = state and state.OwnedLaunchers or nil
	local launcherInstance = ownedLaunchers and ownedLaunchers[instanceId] or nil
	if not (state and launcherInstance and LauncherConfig.GetById(launcherInstance.definitionId)) then
		return false
	end
	state.EquippedLauncherInstanceId = instanceId
	state.LaunchershotType = launcherInstance.definitionId
	self._launcherRuntime[player] = {}
	self:RecalculateDerivedStats(player, true)
	return true
end

function PlayerStateService:GetLauncherAbilityType(player: Player): string
	local state = self._states[player]
	local launcher = state and LauncherConfig.GetById(state.LaunchershotType or "")
	return (launcher and (launcher.abilityType or launcher.id)) or "Normalduck"
end

function PlayerStateService:GetLauncherRuntime(player: Player): any
	local runtime = self._launcherRuntime[player]
	if not runtime then
		runtime = {}
		self._launcherRuntime[player] = runtime
	end
	return runtime
end

function PlayerStateService:TickFlags(dt: number)
	local flagService = getFlagService(self._context)
	if flagService then
		flagService:TickFlags(dt)
	end
end

return PlayerStateService
