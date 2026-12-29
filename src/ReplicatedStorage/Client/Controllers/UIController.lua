--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local LocalizationService = game:GetService("LocalizationService")

local GameStates = require(ReplicatedStorage.Shared.Constants.GameStates)
local ProjectTreeSpec = require(ReplicatedStorage.Shared.ProjectTreeSpec)
local PathResolver = require(ReplicatedStorage.Shared.Utils.PathResolver)
local SoundManager = require(ReplicatedStorage.Shared.Utils.SoundManager)
local InventoryUIController = require(ReplicatedStorage.Client.Controllers.InventoryUIController)
local PetInventoryUIController = require(ReplicatedStorage.Client.Controllers.PetInventoryUIController)
local LauncherInventoryUIController = require(ReplicatedStorage.Client.Controllers.LauncherInventoryUIController)
local ConfirmationUIController = require(ReplicatedStorage.Client.Controllers.ConfirmationUIController)
local FloatingTextController = require(ReplicatedStorage.Client.Controllers.FloatingTextController)
local ConfirmationTextConfig = require(ReplicatedStorage.Shared.Config.ConfirmationTextConfig)
local WorldProximityUIController = require(ReplicatedStorage.Client.Controllers.WorldProximityUIController)
local InventoryDataProvider = require(ReplicatedStorage.Client.Services.InventoryDataProvider)
local OnlineRewardUIController = require(ReplicatedStorage.Client.Controllers.OnlineRewardUIController)
local OnlineRewardLogicService = require(ReplicatedStorage.Client.Services.OnlineRewardLogicService)
local ShopUIController = require(ReplicatedStorage.Client.Controllers.ShopUIController)
local ShopLogicService = require(ReplicatedStorage.Client.Services.ShopLogicService)
local DailyLoginUIController = require(ReplicatedStorage.Client.Controllers.DailyLoginUIController)
local DailyLoginLogicService = require(ReplicatedStorage.Client.Services.DailyLoginLogicService)
local MatchScoreboardUIController = require(ReplicatedStorage.Client.Controllers.MatchScoreboardUIController)
local ToastUIController = require(ReplicatedStorage.Client.Controllers.ToastUIController)
local DailyQuestUIController = require(ReplicatedStorage.Client.Controllers.DailyQuestUIController)
local RankFrameUIController = require(ReplicatedStorage.Client.Controllers.RankFrameUIController)
local DailyQuestLogicService = require(ReplicatedStorage.Client.Services.DailyQuestLogicService)
local HudDataService = require(ReplicatedStorage.Client.Services.HudDataService)
local MatchScoreboardDataService = require(ReplicatedStorage.Client.Services.MatchScoreboardDataService)
local MockPlayerData = require(ReplicatedStorage.Client.Services.MockPlayerData)
local LevelConfig = require(ReplicatedStorage.Shared.Config.LevelConfig)
local BalanceConfig = require(ReplicatedStorage.Shared.Config.BalanceConfig)
local RemoteContracts = require(ReplicatedStorage.Shared.RemoteContracts)
local DebugConfig = require(ReplicatedStorage.Shared.Config.DebugConfig)

local QUICK_HP_COOLDOWN_SECONDS = 3
local QUICK_HP_DIM_TRANSPARENCY = 0.45

local UIController = {}
UIController.__index = UIController

export type Dependencies = {
	ClientService: any,
	UIReadySignal: BindableEvent?,
}

local function resolveTextButton(root: Instance, path: string, shouldWarn: boolean?): TextButton?
	local value = PathResolver.resolvePath(root, path, { shouldWarn = shouldWarn })
	if value and value:IsA("TextButton") then
		return value
	end
	return nil
end

local function resolveGuiButton(root: Instance, path: string, shouldWarn: boolean?): GuiButton?
	local value = PathResolver.resolvePath(root, path, { shouldWarn = shouldWarn })
	if value and value:IsA("GuiButton") then
		return value
	end
	return nil
end

local function findUniqueGuiButtonByName(root: Instance, name: string): GuiButton?
	local match: GuiButton? = nil
	for _, descendant in ipairs(root:GetDescendants()) do
		if descendant.Name == name and descendant:IsA("GuiButton") then
			if match then
				warn(string.format("[UIController] Multiple GuiButtons named '%s' found under '%s'; debug binding skipped.", name, root:GetFullName()))
				return nil
			end
			match = descendant
		end
	end
	return match
end

local function resolveImageLabel(root: Instance, path: string, shouldWarn: boolean?): ImageLabel?
	local value = PathResolver.resolvePath(root, path, { shouldWarn = shouldWarn })
	if value and value:IsA("ImageLabel") then return value end
	return nil
end

local function resolveTextLabel(root: Instance, path: string, shouldWarn: boolean?): TextLabel?
	local value = PathResolver.resolvePath(root, path, { shouldWarn = shouldWarn })
	if value and value:IsA("TextLabel") then
		return value
	end
	return nil
end

local function resolveScreenGui(root: Instance, path: string, shouldWarn: boolean?): ScreenGui?
	local value = PathResolver.resolvePath(root, path, { shouldWarn = shouldWarn })
	if value and value:IsA("ScreenGui") then
		return value
	end
	return nil
end

local function formatStatsValue(value: any): string
	local number = tonumber(value) or 0
	if math.abs(number - math.floor(number + 0.5)) < 0.001 then
		return tostring(math.floor(number + 0.5))
	end
	return string.format("%.2f", number)
end

local function getRemainingSeconds(flag: any, now: number): number
	if type(flag) ~= "table" or type(flag.ExpiresAt) ~= "number" then
		return 0
	end
	return math.max(0, flag.ExpiresAt - now)
end

local function isActiveFlag(flag: any, now: number): boolean
	return type(flag) == "table"
		and type(flag.ExpiresAt) == "number"
		and flag.ExpiresAt > now
end

local function formatMinutesSeconds(remaining: number): string
	local totalSeconds = math.max(0, math.ceil(remaining))
	return string.format("%02d:%02d", math.floor(totalSeconds / 60), totalSeconds % 60)
end

local function setBuffVisible(buffObject: Instance?, visible: boolean)
	if buffObject and buffObject:IsA("GuiObject") then
		buffObject.Visible = visible
	end
end

local function setBuffText(label: Instance?, text: string)
	if label and label:IsA("TextLabel") then
		label.Text = text
	end
end


local function formatQuickHpCooldown(remaining: number): string
	local rounded = math.max(0.1, math.round(math.max(0, remaining) * 10) / 10)
	return string.format("%.1f", rounded)
end

local function formatSteppedCooldown(remaining: number, interval: number): string
	local safeInterval = math.max(0.1, interval)
	local stepped = math.ceil((remaining - 0.0001) / safeInterval) * safeInterval
	stepped = math.max(safeInterval, stepped)
	return string.format("%.1f", stepped)
end

local function getRequiredExp(level: number): number
	return math.max(1, LevelConfig.RequiredExp(math.max(1, math.floor(level))))
end

local function getActiveFlagData(activeFlags: any, flagName: string): any?
	if type(activeFlags) ~= "table" then
		return nil
	end
	local flag = activeFlags[flagName]
	if type(flag) == "table" and type(flag.Data) == "table" then
		return flag.Data
	end
	return flag
end

function UIController.new(playerGui: PlayerGui, dependencies: Dependencies)
	if DebugConfig.VerboseTrace then print(string.format("[DIAG][UIController] new playerGui=%s t=%.3f", playerGui:GetFullName(), os.clock())) end
	local self = setmetatable({}, UIController)
	self.ClientService = dependencies.ClientService
	self.UIReadySignal = dependencies.UIReadySignal
	self.PlayerGui = playerGui
	self.Connections = {}
	self._boundUiConnectionKeys = {}
	self._UiResolveQueued = false
	self._UiResolveRefreshHudQueued = false
	self._lastAppliedUiState = nil
	self._buffTimerAccumulator = 0
	self._warnedMissingLuckyBuffUi = false
	self._connectedScopedUiRoots = {}
	self.SoundEnabled = SoundManager.IsEnabled()
	self.ConfirmationUIController = ConfirmationUIController.new(playerGui)
	self.FloatingTextController = FloatingTextController.new()
	self.InventoryUIController = InventoryUIController.new(playerGui)
	self.PetInventoryUIController = PetInventoryUIController.new(playerGui)
	self.LauncherInventoryUIController = LauncherInventoryUIController.new(playerGui)
	self.OnlineRewardUIController = OnlineRewardUIController.new(playerGui)
	self.ShopUIController = ShopUIController.new(playerGui)
	self.DailyLoginUIController = DailyLoginUIController.new(playerGui)
	self.MatchScoreboardUIController = MatchScoreboardUIController.new(playerGui)
	self.ToastUIController = ToastUIController.new(playerGui)
	self.DailyQuestUIController = DailyQuestUIController.new(playerGui)
	self.RankFrameUIController = RankFrameUIController.new(playerGui)
	self.InventoryDataProvider = InventoryDataProvider.GetDefault()
	self.OnlineRewardLogicService = OnlineRewardLogicService.GetDefault()
	self.ShopLogicService = ShopLogicService.GetDefault()
	self.DailyLoginLogicService = DailyLoginLogicService.GetDefault()
	self.DailyQuestLogicService = DailyQuestLogicService.GetDefault()
	self.HudDataService = HudDataService.GetDefault()
	self.MatchScoreboardDataService = MatchScoreboardDataService.GetDefault()
	self.InventoryUIController:SetDataProvider(self.InventoryDataProvider)
	self.InventoryDataProvider:SetToastController(self.ToastUIController)
	self.PetInventoryUIController:SetDataProvider(self.InventoryDataProvider)
	self.PetInventoryUIController:SetConfirmationController(self.ConfirmationUIController)
	self.PetInventoryUIController:SetToastController(self.ToastUIController)
	self.LauncherInventoryUIController:SetDataProvider(self.InventoryDataProvider)
	self.LauncherInventoryUIController:SetConfirmationController(self.ConfirmationUIController)
	self.LauncherInventoryUIController:SetToastController(self.ToastUIController)
	self.OnlineRewardUIController:SetLogicService(self.OnlineRewardLogicService)
	self.ShopUIController:SetLogicService(self.ShopLogicService)
	self.ShopUIController:SetToastController(self.ToastUIController)
	self.DailyLoginUIController:SetLogicService(self.DailyLoginLogicService)
	self.DailyQuestUIController:SetLogicService(self.DailyQuestLogicService)
	self.DailyQuestUIController:SetConfirmationController(self.ConfirmationUIController)
	self.DailyQuestUIController:SetToastController(self.ToastUIController)
	self.MatchScoreboardUIController:SetDataService(self.MatchScoreboardDataService)

	self.PanelMap = {}

	self.LastQuickHpRequest = 0
	self.AuthoritativeHpPotions = 0
	self.NextHpPotionUseTime = 0
	self.LastAuthoritativeState = nil
	self.HasAuthoritativeInventoryState = false
	self.QuickHpCooldownEndTime = 0
	self.ConfirmationUIController:Start()
	self:_resolveUiReferences()

	-- UI may be cloned into PlayerGui after this controller is constructed.
	-- Missing-path warnings for concrete UI hierarchies are emitted by startup checks
	-- and by individual controllers once their ScreenGui is actually present.


	return self
end

function UIController:_isHpFull(): boolean
	local state = self.LastAuthoritativeState
	if type(state) ~= "table" then return false end
	local maxHp = math.max(0, tonumber(state.MaxHP) or 0)
	local currentHp = math.max(0, tonumber(state.CurrentHP) or 0)
	return maxHp > 0 and currentHp >= maxHp
end

function UIController:_showHpFullToast()
	if self.ToastUIController then
		self.ToastUIController:Enqueue("HP full")
	end
end

function UIController:_refreshSoundToggleVisual()
	local enabled = self.SoundEnabled ~= false
	if self.SoundToggleButton then
		self.SoundToggleButton.BackgroundTransparency = 1
		if self.SoundToggleButton:IsA("TextButton") then
			self.SoundToggleButton.TextTransparency = 1
		end
	end
	if self.SoundOnIcon then self.SoundOnIcon.Visible = enabled end
	if self.SoundOffIcon then self.SoundOffIcon.Visible = not enabled end
end

function UIController:_refreshHomeButtonVisibility()
	local locationState = self.LastAuthoritativeState and self.LastAuthoritativeState.LocationState
	local roundState = self._lastAppliedUiState and self._lastAppliedUiState.State or GameStates.MapRoundState.Lobby
	local isArenaAwaiting = locationState == GameStates.SessionState.Arena
		and roundState == GameStates.MapRoundState.Awaits
	local canJoinArena = locationState == GameStates.SessionState.Lobby
		and roundState ~= GameStates.MapRoundState.RoundEnd
		and roundState ~= GameStates.MapRoundState.PostRound

	-- Home/Leave and Start are preparation controls only. The server remains
	-- authoritative and rejects forged LeaveArena/Start requests in other states.
	if self.HomeButton then
		self.HomeButton.Visible = isArenaAwaiting
		self.HomeButton.Active = isArenaAwaiting
	end
	if self.LeaveButton then
		self.LeaveButton.Visible = isArenaAwaiting
		self.LeaveButton.Active = isArenaAwaiting
	end
	if self.JoinButton then
		self.JoinButton.Visible = canJoinArena
		self.JoinButton.Active = canJoinArena
	end
	if self.StartSafeZoneButton then
		self.StartSafeZoneButton.Visible = isArenaAwaiting
		self.StartSafeZoneButton.Active = isArenaAwaiting
	end
end

function UIController:_resolveUiReferences()
	if DebugConfig.VerboseTrace then print(string.format("[DIAG][UIController] resolveUiReferences queued=%s t=%.3f", tostring(self._UiResolveQueued), os.clock())) end
	local playerGui = self.PlayerGui
	self.JoinButton = self.JoinButton or resolveTextButton(playerGui, ProjectTreeSpec.UI.Lobby.JoinButton, false)
	self.LeaveButton = self.LeaveButton or resolveTextButton(playerGui, ProjectTreeSpec.UI.Lobby.LeaveButton, false)
	self.StartSafeZoneButton = self.StartSafeZoneButton or resolveTextButton(playerGui, ProjectTreeSpec.UI.Lobby.StartSafeZoneButton, false)
	if self.StartSafeZoneButton then
		self.StartSafeZoneButton.Text = if string.sub(string.lower(LocalizationService.RobloxLocaleId or "en"), 1, 2) == "vi" then "Bắt đầu" else "Start"
	end
	self.Plus1MinuteButton = self.Plus1MinuteButton or resolveGuiButton(playerGui, ProjectTreeSpec.UI.Lobby.Plus1MinuteButton, false)
	self.LevelUp5Button = self.LevelUp5Button or resolveTextButton(playerGui, ProjectTreeSpec.UI.Lobby.LevelUp5Button, false)
	self.CompleteQuestButton = self.CompleteQuestButton or resolveGuiButton(playerGui, ProjectTreeSpec.OptionalUI.Lobby.CompleteQuestButton, false)
	self.ShowStatsButton = self.ShowStatsButton or resolveTextButton(playerGui, ProjectTreeSpec.OptionalUI.Lobby.ShowStatsButton, false)
	self.EndRoundButton = self.EndRoundButton or resolveGuiButton(playerGui, ProjectTreeSpec.UI.Lobby.EndRoundButton, false)
	self.ResetTimeOnlineRewardButton = self.ResetTimeOnlineRewardButton or resolveGuiButton(playerGui, ProjectTreeSpec.OptionalUI.Lobby.ResetTimeOnlineRewardButton, false)
	self.Plus24hButton = self.Plus24hButton or resolveGuiButton(playerGui, ProjectTreeSpec.OptionalUI.Lobby.Plus24hButton, false)
	if not self.Plus24hButton then
		local unitTestGui = resolveScreenGui(playerGui, ProjectTreeSpec.UI.Lobby.ScreenGui, false)
		if unitTestGui then
			self.Plus24hButton = findUniqueGuiButtonByName(unitTestGui, "Plus24h")
		end
	end
	if not self.ResetTimeOnlineRewardButton then
		-- Keep the Studio test button discoverable if its Studio-authored container
		-- differs from the documented UnitTestUI.Root path.
		local unitTestGui = resolveScreenGui(playerGui, ProjectTreeSpec.UI.Lobby.ScreenGui, false)
		if unitTestGui then
			self.ResetTimeOnlineRewardButton = findUniqueGuiButtonByName(unitTestGui, "ResetTimeOnlineReward")
		end
	end
	self.TimerLabel = self.TimerLabel or resolveTextLabel(playerGui, ProjectTreeSpec.UI.MainHub.MatchInfo.TimerLabel, false)
	self.AlivePlayersLabel = self.AlivePlayersLabel or resolveTextLabel(playerGui, ProjectTreeSpec.UI.MainHub.MatchInfo.AlivePlayersLabel, false)
	self.DebugResetButton = self.DebugResetButton or resolveTextButton(playerGui, ProjectTreeSpec.UI.Lobby.DebugResetButton, false)
	self.DailyButton = self.DailyButton or resolveGuiButton(playerGui, ProjectTreeSpec.UI.MainHub.DailyButton, false)
	self.InventoryButton = self.InventoryButton or resolveGuiButton(playerGui, ProjectTreeSpec.UI.MainHub.InventoryButton, false)
	self.OnlineRewardButton = self.OnlineRewardButton or resolveGuiButton(playerGui, ProjectTreeSpec.UI.MainHub.OnlineRewardButton, false)
	self.SoundToggleButton = self.SoundToggleButton or resolveGuiButton(playerGui, ProjectTreeSpec.UI.MainHub.SoundToggleButton, false)
	self.SoundOnIcon = self.SoundOnIcon or resolveImageLabel(playerGui, ProjectTreeSpec.UI.MainHub.SoundOnIcon, false)
	self.SoundOffIcon = self.SoundOffIcon or resolveImageLabel(playerGui, ProjectTreeSpec.UI.MainHub.SoundOffIcon, false)
	self.ShopButton = self.ShopButton or resolveGuiButton(playerGui, ProjectTreeSpec.UI.MainHub.ShopButton, false)
	self.TabScoreButton = self.TabScoreButton or resolveGuiButton(playerGui, ProjectTreeSpec.UI.MainHub.TabScore, false)
	self.ProgressPoint = self.ProgressPoint or PathResolver.resolvePath(playerGui, ProjectTreeSpec.UI.MainHub.ProgressPoint, { shouldWarn = false })
	self.QuickHpButton = self.QuickHpButton or resolveGuiButton(playerGui, ProjectTreeSpec.UI.MainHub.QuickHP, false)
	self.QuickHpQuantityLabel = self.QuickHpQuantityLabel or PathResolver.resolvePath(playerGui, ProjectTreeSpec.UI.MainHub.QuickHPQuantity, { shouldWarn = false })
	self.QuickHpTimeLabel = self.QuickHpTimeLabel or resolveTextLabel(playerGui, ProjectTreeSpec.UI.MainHub.QuickHPTime, false)
	self.QuickHpOverlay = self.QuickHpOverlay or PathResolver.resolvePath(playerGui, ProjectTreeSpec.UI.MainHub.QuickHPOverlay, { shouldWarn = false })
	self.DamageBuff = self.DamageBuff or PathResolver.resolvePath(playerGui, ProjectTreeSpec.UI.MainHub.BuffContainer.DamageBuff, { shouldWarn = false })
	self.DamageBuffValueText = self.DamageBuffValueText or PathResolver.resolvePath(playerGui, ProjectTreeSpec.UI.MainHub.BuffContainer.DamageValueText, { shouldWarn = false })
	self.ExpBuff = self.ExpBuff or PathResolver.resolvePath(playerGui, ProjectTreeSpec.UI.MainHub.BuffContainer.ExpBuff, { shouldWarn = false })
	self.ExpBuffValueText = self.ExpBuffValueText or PathResolver.resolvePath(playerGui, ProjectTreeSpec.UI.MainHub.BuffContainer.ExpValueText, { shouldWarn = false })
	self.LuckyBuff = self.LuckyBuff or PathResolver.resolvePath(playerGui, ProjectTreeSpec.UI.MainHub.BuffContainer.LuckyBuff, { shouldWarn = false })
	self.LuckyBuffIcon = self.LuckyBuffIcon or PathResolver.resolvePath(playerGui, ProjectTreeSpec.UI.MainHub.BuffContainer.LuckyIcon, { shouldWarn = false })
	self.LuckyBuffTimeText = self.LuckyBuffTimeText or resolveTextLabel(playerGui, ProjectTreeSpec.UI.MainHub.BuffContainer.LuckyTime, false)
	if (not self.LuckyBuff or not self.LuckyBuffIcon or not self.LuckyBuffTimeText) and not self._warnedMissingLuckyBuffUi then
		warn("[UI_MISSING] MainHUD.Root.BuffContainer.LuckyBuff(LuckyIcon, Time) is incomplete. Create the Frame and children manually in Studio.")
		self._warnedMissingLuckyBuffUi = true
	elseif self.LuckyBuff and self.LuckyBuffIcon and self.LuckyBuffTimeText then
		self._warnedMissingLuckyBuffUi = false
	end
	self.HPRecoveryBuff = self.HPRecoveryBuff or PathResolver.resolvePath(playerGui, ProjectTreeSpec.UI.MainHub.BuffContainer.HPRecovery, { shouldWarn = false })
	self.HPRecoveryTimeText = self.HPRecoveryTimeText or PathResolver.resolvePath(playerGui, ProjectTreeSpec.UI.MainHub.BuffContainer.HPRecoveryTime, { shouldWarn = false })
	self.HomeButton = self.HomeButton or resolveGuiButton(playerGui, ProjectTreeSpec.UI.MainHub.HomeButton, false)
	self:_refreshHomeButtonVisibility()
	self.DiamondValueLabel = self.DiamondValueLabel or resolveTextLabel(playerGui, ProjectTreeSpec.UI.MainHub.DiamondValue, false)
	self.ExpBarFill = self.ExpBarFill or PathResolver.resolvePath(playerGui, ProjectTreeSpec.UI.MainHub.ExpProgress.Fill, { shouldWarn = false })
	self.ExpValueLabel = self.ExpValueLabel or resolveTextLabel(playerGui, ProjectTreeSpec.UI.MainHub.ExpProgress.ValueLabel, false)
	self.ExpLevelLabel = self.ExpLevelLabel or resolveTextLabel(playerGui, ProjectTreeSpec.UI.MainHub.ExpProgress.LevelLabel, false)

	self.PanelMap.DailyLogin = self.PanelMap.DailyLogin or resolveScreenGui(playerGui, ProjectTreeSpec.UI.MainHub.Panels.DailyLogin, false)
	self.PanelMap.Shop = self.PanelMap.Shop or resolveScreenGui(playerGui, ProjectTreeSpec.UI.MainHub.Panels.Shop, false) or resolveScreenGui(playerGui, "ShopUI", false)
	self.PanelMap.Inventory = self.PanelMap.Inventory or resolveScreenGui(playerGui, ProjectTreeSpec.UI.MainHub.Panels.Inventory, false)
	self.PanelMap.OnlineReward = self.PanelMap.OnlineReward or resolveScreenGui(playerGui, ProjectTreeSpec.UI.MainHub.Panels.OnlineReward, false)
	self:_refreshSoundToggleVisual()
end

function UIController:_scheduleResolveUiReferences(refreshHud: boolean?)
	if DebugConfig.VerboseTrace then print(string.format("[DIAG][UIController] scheduleResolve refreshHud=%s alreadyQueued=%s t=%.3f", tostring(refreshHud == true), tostring(self._UiResolveQueued), os.clock())) end
	self._UiResolveRefreshHudQueued = self._UiResolveRefreshHudQueued or refreshHud == true
	if self._UiResolveQueued then
		return
	end
	self._UiResolveQueued = true
	task.defer(function()
		local shouldRefreshHud = self._UiResolveRefreshHudQueued
		self._UiResolveQueued = false
		self._UiResolveRefreshHudQueued = false
		self:_resolveUiReferences()
		self:_bindResolvedUiReferences()
		if shouldRefreshHud then
			if self.HudDataService then self:_renderHudValuesFromSnapshot(self.HudDataService:GetSnapshot()) end
			self:_refreshQuickHpCooldown()
		end
	end)
end

function UIController:_connectOnce(key: string, signal: RBXScriptSignal, callback: (...any) -> ())
	if self._boundUiConnectionKeys[key] then
		if DebugConfig.VerboseTrace then print(string.format("[DIAG][UIController] connectOnce skipped duplicate key=%s t=%.3f", key, os.clock())) end
		return
	end
	if DebugConfig.VerboseTrace then print(string.format("[DIAG][UIController] connectOnce binding key=%s t=%.3f", key, os.clock())) end
	self._boundUiConnectionKeys[key] = true
	table.insert(self.Connections, signal:Connect(callback))
end

function UIController:_clearReferenceIfRemoved(fieldName: string, removedRoot: Instance, connectionKey: string?)
	local current = self[fieldName]
	if current and (current == removedRoot or current:IsDescendantOf(removedRoot)) then
		self[fieldName] = nil
		if connectionKey then
			self._boundUiConnectionKeys[connectionKey] = nil
		end
	end
end

function UIController:_clearRemovedUiReferences(removedRoot: Instance)
	self:_clearReferenceIfRemoved("JoinButton", removedRoot, "JoinButton")
	self:_clearReferenceIfRemoved("LeaveButton", removedRoot, "LeaveButton")
	self:_clearReferenceIfRemoved("StartSafeZoneButton", removedRoot, "StartSafeZoneButton")
	self:_clearReferenceIfRemoved("Plus1MinuteButton", removedRoot, "Plus1MinuteButton")
	self:_clearReferenceIfRemoved("LevelUp5Button", removedRoot, "LevelUp5Button")
	self:_clearReferenceIfRemoved("CompleteQuestButton", removedRoot, "CompleteQuest")
	self:_clearReferenceIfRemoved("ShowStatsButton", removedRoot, "ShowStatsButton")
	self:_clearReferenceIfRemoved("EndRoundButton", removedRoot, "EndRoundButton")
	self:_clearReferenceIfRemoved("ResetTimeOnlineRewardButton", removedRoot, "ResetTimeOnlineRewardButton")
	self:_clearReferenceIfRemoved("Plus24hButton", removedRoot, "Plus24h")
	self:_clearReferenceIfRemoved("DebugResetButton", removedRoot, "DebugResetButton")
	self:_clearReferenceIfRemoved("DailyButton", removedRoot, "DailyButton")
	self:_clearReferenceIfRemoved("InventoryButton", removedRoot, "InventoryButton")
	self:_clearReferenceIfRemoved("OnlineRewardButton", removedRoot, "OnlineRewardButton")
	self:_clearReferenceIfRemoved("SoundToggleButton", removedRoot, "SoundToggleButton")
	self:_clearReferenceIfRemoved("SoundOnIcon", removedRoot, nil)
	self:_clearReferenceIfRemoved("SoundOffIcon", removedRoot, nil)
	self:_clearReferenceIfRemoved("ShopButton", removedRoot, "ShopButton")
	self:_clearReferenceIfRemoved("TabScoreButton", removedRoot, "TabScoreButton")
	self:_clearReferenceIfRemoved("HomeButton", removedRoot, "HomeButton")
	self:_clearReferenceIfRemoved("QuickHpButton", removedRoot, "QuickHpButton")
	self:_clearReferenceIfRemoved("TimerLabel", removedRoot, nil)
	self:_clearReferenceIfRemoved("AlivePlayersLabel", removedRoot, nil)
	self:_clearReferenceIfRemoved("ProgressPoint", removedRoot, nil)
	self:_clearReferenceIfRemoved("QuickHpQuantityLabel", removedRoot, nil)
	self:_clearReferenceIfRemoved("QuickHpTimeLabel", removedRoot, nil)
	self:_clearReferenceIfRemoved("QuickHpOverlay", removedRoot, nil)
	self:_clearReferenceIfRemoved("DamageBuff", removedRoot, nil)
	self:_clearReferenceIfRemoved("DamageBuffValueText", removedRoot, nil)
	self:_clearReferenceIfRemoved("ExpBuff", removedRoot, nil)
	self:_clearReferenceIfRemoved("ExpBuffValueText", removedRoot, nil)
	self:_clearReferenceIfRemoved("LuckyBuff", removedRoot, nil)
	self:_clearReferenceIfRemoved("LuckyBuffIcon", removedRoot, nil)
	self:_clearReferenceIfRemoved("LuckyBuffTimeText", removedRoot, nil)
	self:_clearReferenceIfRemoved("HPRecoveryBuff", removedRoot, nil)
	self:_clearReferenceIfRemoved("HPRecoveryTimeText", removedRoot, nil)
	self:_clearReferenceIfRemoved("DiamondValueLabel", removedRoot, nil)
	self:_clearReferenceIfRemoved("ExpBarFill", removedRoot, nil)
	self:_clearReferenceIfRemoved("ExpValueLabel", removedRoot, nil)
	self:_clearReferenceIfRemoved("ExpLevelLabel", removedRoot, nil)
end

function UIController:_refreshBuffState(state: any?)
	local currentState = state or self.LastAuthoritativeState
	if type(currentState) ~= "table" then
		setBuffVisible(self.DamageBuff, false)
		setBuffVisible(self.ExpBuff, false)
		setBuffVisible(self.LuckyBuff, false)
		setBuffVisible(self.HPRecoveryBuff, false)
		setBuffText(self.LuckyBuffTimeText, "00:00")
		return
	end

	local activeFlags = currentState.ActiveFlags or {}
	local now = Workspace:GetServerTimeNow()

	local damageFlag = activeFlags.DamageBoosted
	local damageBonusPercent = math.max(0, ((tonumber(currentState.DamageMultiplier) or 1) - 1) * 100)
	if isActiveFlag(damageFlag, now) then
		local damageData = getActiveFlagData(activeFlags, "DamageBoosted")
		if damageData and type(damageData.DamageBonusPercent) == "number" then
			damageBonusPercent += math.max(0, damageData.DamageBonusPercent)
		end
	end
	local displayedDamageBonus = math.max(0, math.floor(damageBonusPercent + 0.5))
	setBuffVisible(self.DamageBuff, displayedDamageBonus > 0)
	setBuffText(self.DamageBuffValueText, if displayedDamageBonus > 0 then string.format("+%d%%", displayedDamageBonus) else "")

	local expFlag = activeFlags.EXPBoosted
	local expBonusPercent = math.max(0, tonumber(currentState.ExpBonus) or 0) * 100
	if isActiveFlag(expFlag, now) then
		local expData = getActiveFlagData(activeFlags, "EXPBoosted")
		if expData and type(expData.ExpBonusPercent) == "number" then
			expBonusPercent += math.max(0, expData.ExpBonusPercent)
		end
	end
	local displayedExpBonus = math.max(0, math.floor(expBonusPercent + 0.5))
	setBuffVisible(self.ExpBuff, displayedExpBonus > 0)
	setBuffText(self.ExpBuffValueText, if displayedExpBonus > 0 then string.format("+%d%%", displayedExpBonus) else "")

	local luckyFlag = activeFlags.LuckBoosted
	local luckyRemaining = if isActiveFlag(luckyFlag, now) then getRemainingSeconds(luckyFlag, now) else 0
	setBuffVisible(self.LuckyBuff, luckyRemaining > 0)
	setBuffText(self.LuckyBuffTimeText, if luckyRemaining > 0 then formatMinutesSeconds(luckyRemaining) else "00:00")

	local hpRecoveryFlag = activeFlags.HPRecovering
	local hpRemaining = if isActiveFlag(hpRecoveryFlag, now) then getRemainingSeconds(hpRecoveryFlag, now) else 0
	setBuffVisible(self.HPRecoveryBuff, hpRemaining > 0)
	if hpRemaining > 0 then
		local tickInterval = if type(hpRecoveryFlag.TickInterval) == "number" then hpRecoveryFlag.TickInterval else 0.5
		setBuffText(self.HPRecoveryTimeText, formatSteppedCooldown(hpRemaining, tickInterval))
	else
		setBuffText(self.HPRecoveryTimeText, "0")
	end
end

function UIController:_printPlayerStats()
	local state = self.LastAuthoritativeState
	if type(state) ~= "table" then
		warn("[PLAYER_STATS] No authoritative PlayerState snapshot is available yet.")
		return
	end

	local player = self.PlayerGui and self.PlayerGui.Parent
	local playerName = if player then player.Name else "Unknown"
	local level = math.max(1, math.floor(tonumber(state.Level) or 1))
	local currentHp = tonumber(state.CurrentHP) or 0
	local maxHp = tonumber(state.MaxHP) or 0
	local baseLauncherHp = tonumber(state.BaseLauncherMaxHP) or maxHp
	local petBonusHp = tonumber(state.PetBonusMaxHP) or 0
	local hpBuffBonus = tonumber(state.HPBoostBonus) or 0
	local launcherDamage = tonumber(state.LauncherBaseDamage) or (tonumber(state.BaseDamage) or 0)
	local petBonusDamage = tonumber(state.PetBonusDamage) or 0
	local combinedBaseDamage = tonumber(state.BaseDamage) or (launcherDamage + petBonusDamage)
	local damageMultiplier = tonumber(state.DamageMultiplier) or 1
	local derivedDamage = combinedBaseDamage * damageMultiplier

	print(string.rep("=", 56))
	print(string.format("[PLAYER_STATS] %s | Lv.%d | Launcher=%s", playerName, level, tostring(state.LaunchershotType or "Unknown")))
	print(string.format(
		"HP: %s / %s | Launcher base=%s | Pets=%s | HP buff=%s",
		formatStatsValue(currentHp),
		formatStatsValue(maxHp),
		formatStatsValue(baseLauncherHp),
		formatStatsValue(petBonusHp),
		formatStatsValue(hpBuffBonus)
	))
	print(string.format(
		"Damage: %s | Launcher base=%s | Pets=%s | Multiplier=x%s",
		formatStatsValue(derivedDamage),
		formatStatsValue(launcherDamage),
		formatStatsValue(petBonusDamage),
		formatStatsValue(damageMultiplier)
	))
	print(string.format(
		"Speed: %s | LaunchSpeed: %s | Armor: %.1f%%",
		formatStatsValue(state.MoveSpeed),
		formatStatsValue(state.LaunchSpeed),
		(math.clamp(tonumber(state.Armor) or 0, 0, 1) * 100)
	))
	print(string.format(
		"Regeneration: %.2f%% MaxHP / %.0fs | ReflectDamage: %.1f%% | Weight: %s | EXP Bonus: %.1f%%",
		math.max(0, tonumber(state.RegenerationRate) or 0),
		BalanceConfig.LauncherRegenIntervalSeconds,
		(math.clamp(tonumber(state.ReflectDamage) or 0, 0, 1) * 100),
		formatStatsValue(state.Weight),
		(math.max(0, tonumber(state.ExpBonus) or 0) * 100)
	))
	print(string.rep("=", 56))
end

function UIController:_bindResolvedUiReferences()
	if DebugConfig.VerboseTrace then print(string.format("[DIAG][UIController] bindResolved refs join=%s inventory=%s endRound=%s quickHp=%s t=%.3f", tostring(self.JoinButton ~= nil), tostring(self.InventoryButton ~= nil), tostring(self.EndRoundButton ~= nil), tostring(self.QuickHpButton ~= nil), os.clock())) end
	if self.JoinButton then
		self:_connectOnce("JoinButton", self.JoinButton.MouseButton1Click, function()
			self.ClientService:RequestJoinArena()
		end)
	end
	if self.LeaveButton then
		self:_connectOnce("LeaveButton", self.LeaveButton.MouseButton1Click, function()
			local roundState = self._lastAppliedUiState and self._lastAppliedUiState.State
			local state = self.LastAuthoritativeState
			if roundState ~= GameStates.MapRoundState.Awaits
				or not state or state.LocationState ~= GameStates.SessionState.Arena then return end
			self.ConfirmationUIController:RequestConfirm(ConfirmationTextConfig.Get("LeaveArena"), function() self.ClientService:RequestLeaveArena() end)
		end)
	end
	if self.StartSafeZoneButton then
		self:_connectOnce("StartSafeZoneButton", self.StartSafeZoneButton.MouseButton1Click, function()
			self.ClientService:RequestStartSafeZone()
		end)
	end
	if self.Plus1MinuteButton then
		self:_connectOnce("Plus1MinuteButton", self.Plus1MinuteButton.MouseButton1Click, function()
			self.ClientService:RequestPlus1Minute()
		end)
	end
	if self.LevelUp5Button then
		self:_connectOnce("LevelUp5Button", self.LevelUp5Button.MouseButton1Click, function()
			self.ClientService:RequestDebugLevelUp5()
		end)
	end

	if self.CompleteQuestButton then
		local isStudio = game:GetService("RunService"):IsStudio()
		self.CompleteQuestButton.Visible = isStudio
		self.CompleteQuestButton.Active = isStudio
		if isStudio then
			self:_connectOnce("CompleteQuestButton", self.CompleteQuestButton.Activated, function()
				if self.DailyQuestLogicService then
					self.DailyQuestLogicService:RequestDebugCompleteCurrentQuest()
				end
			end)
		end
	end
	if self.ShowStatsButton then
		self:_connectOnce("ShowStatsButton", self.ShowStatsButton.MouseButton1Click, function()
			self:_printPlayerStats()
		end)
	end
	if self.DebugResetButton then
		self:_connectOnce("DebugResetButton", self.DebugResetButton.MouseButton1Click, function()
			self.ClientService:RequestDebugResetLauncher()
		end)
	end
	if self.EndRoundButton then
		self:_connectOnce("EndRoundButton", self.EndRoundButton.MouseButton1Click, function()
			self.ClientService:RequestEndRound()
		end)
	end
	if self.DailyButton then
		self:_connectOnce("DailyButton", self.DailyButton.MouseButton1Click, function()
			self:ShowMainHubPanel("DailyLogin")
			if self.DailyLoginUIController then
				self.DailyLoginUIController:SetVisible(true)
			end
		end)
	end
	if self.ShopButton then
		self:_connectOnce("ShopButton", self.ShopButton.MouseButton1Click, function()
			self:ShowMainHubPanel("Shop")
			if self.ShopUIController then
				self.ShopUIController:SetVisible(true)
			end
		end)
	end
	if self.InventoryButton then
		self:_connectOnce("InventoryButton", self.InventoryButton.MouseButton1Click, function()
			self:ShowMainHubPanel("Inventory")
			if self.InventoryUIController then
				self.InventoryUIController:SetVisible(true)
			end
			if self.InventoryDataProvider and self.InventoryUIController then
				self.InventoryUIController:RefreshWithData(self.InventoryDataProvider:GetSnapshot())
			end
		end)
	end
	if self.OnlineRewardButton then
		self:_connectOnce("OnlineRewardButton", self.OnlineRewardButton.MouseButton1Click, function()
			self:ShowMainHubPanel("OnlineReward")
			if self.OnlineRewardUIController then
				self.OnlineRewardUIController:SetVisible(true)
			end
		end)
	end
	if self.ResetTimeOnlineRewardButton then
		self:_connectOnce("ResetTimeOnlineRewardButton", self.ResetTimeOnlineRewardButton.Activated, function()
			if self.OnlineRewardLogicService then
				self.OnlineRewardLogicService:RequestDebugReset()
			end
		end)
	end
	if self.Plus24hButton then
		local isStudio = game:GetService("RunService"):IsStudio()
		self.Plus24hButton.Visible = isStudio
		if isStudio then
			self:_connectOnce("Plus24hButton", self.Plus24hButton.Activated, function()
				if self.DailyLoginLogicService then
					self.DailyLoginLogicService:RequestDebugAdvance24h()
				end
			end)
		end
	end
	if self.SoundToggleButton then
		self:_connectOnce("SoundToggleButton", self.SoundToggleButton.Activated, function()
			self.SoundEnabled = SoundManager.SetEnabled(not (self.SoundEnabled ~= false))
			self:_refreshSoundToggleVisual()
		end)
	end
	if self.TabScoreButton then
		self:_connectOnce("TabScoreButton", self.TabScoreButton.MouseButton1Click, function()
			if self.MatchScoreboardUIController then
				self.MatchScoreboardUIController:ToggleVisible()
			end
		end)
	end
	if self.MatchScoreboardUIController and self.MatchScoreboardUIController.CloseButton then
		self:_connectOnce("MatchScoreboardCloseButton", self.MatchScoreboardUIController.CloseButton.MouseButton1Click, function()
			self.MatchScoreboardUIController:SetVisible(false)
		end)
	end
	if self.HomeButton then
		self:_connectOnce("HomeButton", self.HomeButton.MouseButton1Click, function()
			local state = self.LastAuthoritativeState
			local roundState = self._lastAppliedUiState and self._lastAppliedUiState.State
			if type(state) ~= "table"
				or state.LocationState ~= GameStates.SessionState.Arena
				or roundState ~= GameStates.MapRoundState.Awaits then
				self.HomeButton.Visible = false
				self.HomeButton.Active = false
				return
			end
			self.ConfirmationUIController:RequestConfirm(ConfirmationTextConfig.Get("LeaveArena"), function()
				self.ClientService:RequestLeaveArena()
			end)
		end)
	end
	if self.QuickHpButton then
		self:_connectOnce("QuickHpButton", self.QuickHpButton.MouseButton1Click, function()
			local now = os.clock()
			local serverNow = Workspace:GetServerTimeNow()
			if now - self.LastQuickHpRequest < 0.2 then
				return
			end
			self.LastQuickHpRequest = now
			if self:_isHpFull() then
				self:_showHpFullToast()
				return
			end
			if (self.AuthoritativeHpPotions or 0) <= 0 then
				self:_showHpPotionUseFeedback("NoPotion")
				return
			end
			if serverNow < (self.NextHpPotionUseTime or 0) then
				self:_showHpPotionUseFeedback("Cooldown", self.NextHpPotionUseTime)
				return
			end
			self.QuickHpCooldownEndTime = serverNow + QUICK_HP_COOLDOWN_SECONDS
			self:_refreshQuickHpCooldown()
			print("[UI] Action called: Use Item")
			self.ClientService:RequestConsumeHpPotion()
			print("[UI] Action Success: Use Item")
		end)
	end
end

function UIController:_renderHudValues(diamonds: number?, hpPotions: number?, exp: number?, level: number?)
	if DebugConfig.VerboseTrace then print(string.format("[DIAG][UIController] renderHud diamonds=%s hpPotions=%s exp=%s level=%s t=%.3f", tostring(diamonds), tostring(hpPotions), tostring(exp), tostring(level), os.clock())) end
	local resolvedLevel = math.clamp(math.floor(level or 1), 1, LevelConfig.MaxLevel)
	local isMaxLevel = resolvedLevel >= LevelConfig.MaxLevel
	local currentExp = if isMaxLevel then 0 else math.max(0, math.floor(exp or 0))
	local required = getRequiredExp(resolvedLevel)
	local ratio = if isMaxLevel then 1 else math.clamp(currentExp / required, 0, 1)

	if self.DiamondValueLabel and diamonds ~= nil then
		self.DiamondValueLabel.Text = tostring(math.max(0, math.floor(diamonds)))
	end
	if self.QuickHpQuantityLabel and self.QuickHpQuantityLabel:IsA("TextLabel") and hpPotions ~= nil then
		self.QuickHpQuantityLabel.Text = string.format("x%d", math.max(0, math.floor(hpPotions)))
	end
	if self.ExpBarFill and self.ExpBarFill:IsA("GuiObject") then
		self.ExpBarFill.Size = UDim2.new(ratio, 0, self.ExpBarFill.Size.Y.Scale, self.ExpBarFill.Size.Y.Offset)
	end
	if self.ExpValueLabel then
		self.ExpValueLabel.Text = if isMaxLevel then "MAX" else string.format("%d / %d", currentExp, required)
	end
	if self.ExpLevelLabel then
		self.ExpLevelLabel.Text = if isMaxLevel then string.format("Lv.%d MAX", resolvedLevel) else string.format("Lv.%d", resolvedLevel)
	end
end

function UIController:_renderHudValuesFromSnapshot(snapshot)
	self:_renderHudValues(snapshot.Diamonds or 0, snapshot.HpPotions or self.AuthoritativeHpPotions or 0, snapshot.Exp or 0, snapshot.Level or 1)
end

function UIController:_refreshMockHud(playerData)
	local data = playerData or MockPlayerData.GetPlayerData()
	self:_renderHudValues(data.Diamonds or 0, self.AuthoritativeHpPotions or 0, data.Exp or 0, data.Level or 1)
end

function UIController:_showHpPotionUseFeedback(result: string, retryAt: number?)
	if not self.QuickHpQuantityLabel or not self.QuickHpQuantityLabel:IsA("TextLabel") then
		return
	end
	if result == "Cooldown" then
		local remaining = math.max(0, (retryAt or self.NextHpPotionUseTime or 0) - Workspace:GetServerTimeNow())
		self.QuickHpQuantityLabel.Text = string.format("%.1fs", remaining)
	elseif result == "NoPotion" then
		self.QuickHpQuantityLabel.Text = "Empty"
	elseif result == "Rejected" then
		self.QuickHpQuantityLabel.Text = "Wait"
	end
end


function UIController:_setQuickHpCooldownVisual(remaining: number)
	local inCooldown = remaining > 0
	if self.QuickHpButton then
		self.QuickHpButton.Active = not inCooldown
		self.QuickHpButton.AutoButtonColor = not inCooldown
		if self.QuickHpButton:IsA("ImageButton") then
			self.QuickHpButton.ImageTransparency = if inCooldown then QUICK_HP_DIM_TRANSPARENCY else 0
		end
	end
	if self.QuickHpOverlay and self.QuickHpOverlay:IsA("GuiObject") then
		self.QuickHpOverlay.Visible = inCooldown
	end
	if self.QuickHpTimeLabel then
		self.QuickHpTimeLabel.Visible = inCooldown
		self.QuickHpTimeLabel.Text = if inCooldown then formatQuickHpCooldown(remaining) else ""
	end
end

function UIController:_refreshQuickHpCooldown()
	local remaining = math.max(0, (self.QuickHpCooldownEndTime or 0) - Workspace:GetServerTimeNow())
	self:_setQuickHpCooldownVisual(remaining)
end

function UIController:ShowMainHubPanel(activeKey: string)
	self:_resolveUiReferences()
	if DebugConfig.VerboseTrace then print(string.format("[DIAG][UIController] ShowMainHubPanel activeKey=%s panelCount=%d t=%.3f", tostring(activeKey), (function() local count = 0; for _ in pairs(self.PanelMap) do count += 1 end; return count end)(), os.clock())) end
	for panelKey, panelGui in pairs(self.PanelMap) do
		if panelGui then
			panelGui.Enabled = (panelKey == activeKey)
		end
	end
end

function UIController:ToggleMainHubPanel(panelKey: string)
	local panelGui = self.PanelMap[panelKey]
	if panelGui then
		panelGui.Enabled = not panelGui.Enabled
	end
end

function UIController:_startAvailableFeatureControllers()
	if self.InventoryUIController then self.InventoryUIController:Start(self.UIReadySignal) end
	if self.PetInventoryUIController then self.PetInventoryUIController:Start(self.UIReadySignal) end
	if self.LauncherInventoryUIController then self.LauncherInventoryUIController:Start(self.UIReadySignal) end
	if self.OnlineRewardUIController then self.OnlineRewardUIController:Start() end
	if self.ShopUIController then self.ShopUIController:Start() end
	if self.ShopUIController or self.LauncherInventoryUIController or self.PetInventoryUIController then
		self.WorldProximityUIController = WorldProximityUIController.new(self.ShopUIController, self.LauncherInventoryUIController, self.PetInventoryUIController)
		self.WorldProximityUIController:Start()
	end
	if self.DailyLoginUIController then self.DailyLoginUIController:Start() end
	if self.MatchScoreboardUIController then self.MatchScoreboardUIController:Start() end
	if self.DailyQuestUIController then self.DailyQuestUIController:Start() end
	if self.RankFrameUIController then self.RankFrameUIController:Start() end
end

function UIController:_destroyFeatureController(_key: string, fieldName: string)
	local controller = self[fieldName]
	if controller and controller.Destroy then controller:Destroy() end
	self[fieldName] = nil
end

function UIController:_handlePlayerGuiChildRemoved(child: Instance)
	self:_clearRemovedUiReferences(child)
	if self.PanelMap then
		for panelKey, panelGui in pairs(self.PanelMap) do
			if panelGui == child or panelGui:IsDescendantOf(child) then
				self.PanelMap[panelKey] = nil
			end
		end
	end
end

function UIController:_connectScopedUiRoot(rootName: string)
	local function attachRoot(root: Instance)
		if not root:IsA("ScreenGui") or self._connectedScopedUiRoots[root] then
			return
		end

		self._connectedScopedUiRoots[root] = true
		table.insert(self.Connections, root.DescendantAdded:Connect(function()
			self:_scheduleResolveUiReferences(false)
		end))
		table.insert(self.Connections, root.DescendantRemoving:Connect(function(descendant)
			self:_clearRemovedUiReferences(descendant)
			self:_scheduleResolveUiReferences(false)
		end))

		-- Re-resolve once the ScreenGui has been attached, including descendants
		-- that may have replicated between the initial lookup and watcher setup.
		self:_scheduleResolveUiReferences(false)
	end

	local existingRoot = self.PlayerGui:FindFirstChild(rootName)
	if existingRoot then
		attachRoot(existingRoot)
	end

	-- Also cover ScreenGuis that are cloned into PlayerGui after UIController starts.
	table.insert(self.Connections, self.PlayerGui.ChildAdded:Connect(function(child)
		if child.Name == rootName then
			attachRoot(child)
		end
	end))
end

function UIController:_connectScopedUiRoots()
	self:_connectScopedUiRoot(ProjectTreeSpec.UI.Lobby.ScreenGui)
	self:_connectScopedUiRoot(ProjectTreeSpec.UI.MainHub.ScreenGui)
	-- MatchInfo is nested under MainHUD; no separate MatchUI ScreenGui remains.
	self:_connectScopedUiRoot(ProjectTreeSpec.UI.LauncherTouch.ScreenGui)
end

function UIController:Start()
	if DebugConfig.VerboseTrace then print(string.format("[DIAG][UIController] Start begin existingConnections=%d t=%.3f", #self.Connections, os.clock())) end
	if self.FloatingTextController then self.FloatingTextController:Start() end
	self:_resolveUiReferences()
	self:_startAvailableFeatureControllers()
	self:_bindResolvedUiReferences()
	self:_connectScopedUiRoots()

	setBuffVisible(self.DamageBuff, false)
	setBuffText(self.DamageBuffValueText, "")
	setBuffVisible(self.ExpBuff, false)
	setBuffText(self.ExpBuffValueText, "")
	setBuffVisible(self.LuckyBuff, false)
	setBuffText(self.LuckyBuffTimeText, "00:00")
	setBuffVisible(self.HPRecoveryBuff, false)
	self:_refreshBuffState()
	self:_refreshQuickHpCooldown()

	if self.HudDataService then
		table.insert(self.Connections, self.HudDataService:BindChanged(function(snapshot) self:_renderHudValuesFromSnapshot(snapshot) end))
		self.HudDataService:LoadMockData()
		self:_renderHudValuesFromSnapshot(self.HudDataService:GetSnapshot())
	end

	if self.InventoryDataProvider then
		table.insert(self.Connections, self.InventoryDataProvider:BindChanged(function(snapshot)
			if self.InventoryUIController then
				self.InventoryUIController:RefreshWithData(snapshot)
			end
			if self.PetInventoryUIController then
				self.PetInventoryUIController:RefreshWithData(snapshot)
			end
		end))
		-- Start from an explicit empty snapshot. StateUpdate is authoritative, so preview
		-- data can never replace real inventory when the server reply arrives late.
		if self.InventoryUIController then
			self.InventoryUIController:RefreshWithData(self.InventoryDataProvider:GetSnapshot())
		end
		if self.PetInventoryUIController then
			self.PetInventoryUIController:RefreshWithData(self.InventoryDataProvider:GetSnapshot())
		end
	end
	if self.ShopLogicService then
		self.ShopLogicService:LoadMockData()
	end
	-- Daily Login is server-authoritative. DailyLoginUIController:Start()
	-- requests the initial snapshot; do not seed or overwrite it with client mock data.

	local stateConnection = self.ClientService:BindStateUpdate(function(state)
		if DebugConfig.VerboseTrace then print(string.format("[DIAG][UIController] StateUpdate received level=%s exp=%s hp=%s ownedPets=%s equippedPets=%s t=%.3f", tostring(state.Level), tostring(state.Exp), tostring(state.HpPotions), tostring(type(state.OwnedPets) == "table" and #state.OwnedPets or "n/a"), tostring(type(state.EquippedPets) == "table" and (function() local count = 0; for _ in pairs(state.EquippedPets) do count += 1 end; return count end)() or "n/a"), os.clock())) end
		local previousState = self.LastAuthoritativeState
		self.LastAuthoritativeState = state
		self:_refreshHomeButtonVisibility()
		if self.ShopLogicService and typeof(state.Diamonds) == "number" then
			self.ShopLogicService:SetBalanceFromState(state.Diamonds)
		end
		if not previousState or previousState.Level ~= state.Level or previousState.Exp ~= state.Exp then
			MockPlayerData.SetProgress(state.Level or 1, state.Exp or 0, "AuthoritativeProgress", false)
		end
		if typeof(state.HpPotions) == "number" then
			self.AuthoritativeHpPotions = math.max(0, math.floor(state.HpPotions))
		end
		if self.InventoryDataProvider then
			-- Injection point: consume the full authoritative pet/launcher/item payload from StateUpdate.
			self.HasAuthoritativeInventoryState = true
			self.InventoryDataProvider:SetFromState(state)
		end
		if typeof(state.NextHpPotionUseTime) == "number" then
			self.NextHpPotionUseTime = state.NextHpPotionUseTime
		end
		if self.HudDataService then self.HudDataService:SetFromState(state) end
		self:_refreshQuickHpCooldown()

		self:_refreshBuffState(state)
	end)
	if stateConnection then
		table.insert(self.Connections, stateConnection)
	end

	-- The server may have published PlayerAdded state before this LocalScript
	-- connected. Request a fresh snapshot only after the StateUpdate listener and
	-- InventoryDataProvider consumers are ready.
	if self.ClientService and typeof(self.ClientService.RequestInitialStateSnapshot) == "function" then
		self.ClientService:RequestInitialStateSnapshot()
	end

	local uiStateConnection = self.ClientService:BindUIStateUpdate(function(payload)
		if DebugConfig.VerboseTrace then print(string.format("[DIAG][UIController] UIStateUpdate state=%s roundId=%s elapsed=%s alive=%s players=%s t=%.3f", tostring(payload.State), tostring(payload.RoundId), tostring(payload.RoundElapsed or payload.CountdownTimer or payload.TimeLeft), tostring(payload.AlivePlayers), tostring(payload.PlayerCount), os.clock())) end
		local lastPayload = self._lastAppliedUiState or {}
		local state = payload.State or GameStates.MapRoundState.Lobby
		local elapsed = if state == GameStates.MapRoundState.Awaits
			then (payload.CountdownTimer or payload.TimeLeft or 0)
			else (payload.RoundElapsed or payload.TimeLeft or 0)
		local total = math.max(0, math.floor(elapsed))
		if self.TimerLabel and lastPayload.TimerTotal ~= total then
			local minutes = math.floor(total / 60)
			local seconds = total % 60
			self.TimerLabel.Text = string.format("%02d:%02d", minutes, seconds)
		end

		local playerCount = payload.PlayerCount or 0
		local alivePlayers = payload.AlivePlayers or 0
		local totalServerPlayers = payload.TotalServerPlayers or playerCount
		if self.AlivePlayersLabel
			and (lastPayload.TotalServerPlayers ~= totalServerPlayers or lastPayload.AlivePlayers ~= alivePlayers) then
			self.AlivePlayersLabel.Text = string.format("Duck: %d/%d", alivePlayers, totalServerPlayers)
		end

		self._lastAppliedUiState = {
			State = state,
			TimerTotal = total,
			PlayerCount = playerCount,
			AlivePlayers = alivePlayers,
			TotalServerPlayers = totalServerPlayers,
		}
		self:_refreshHomeButtonVisibility()

	end)
	if uiStateConnection then
		table.insert(self.Connections, uiStateConnection)
	end

	table.insert(self.Connections, self.PlayerGui.ChildRemoved:Connect(function(child)
		self:_handlePlayerGuiChildRemoved(child)
	end))

	table.insert(self.Connections, RunService.Heartbeat:Connect(function(deltaTime)
		self:_refreshQuickHpCooldown()
		self._buffTimerAccumulator = (self._buffTimerAccumulator or 0) + deltaTime
		if self._buffTimerAccumulator >= 0.1 then
			self._buffTimerAccumulator %= 0.1
			self:_refreshBuffState()
		end
	end))

	local scoreboardConnection = self.ClientService:BindMatchScoreboardUpdate(function(payload)
		if self.MatchScoreboardDataService then self.MatchScoreboardDataService:SetFromState(payload) end
	end)
	if scoreboardConnection then
		table.insert(self.Connections, scoreboardConnection)
	end

	local notificationRemote = ReplicatedStorage:WaitForChild("LauncherArenaRemotes"):FindFirstChild(RemoteContracts.Names.Notification) :: RemoteEvent?
	if notificationRemote and self.ToastUIController then
		table.insert(self.Connections, notificationRemote.OnClientEvent:Connect(function(payload)
			self.ToastUIController:Enqueue(payload)
		end))
	end

	local feedbackRemote = ReplicatedStorage:WaitForChild("LauncherArenaRemotes"):FindFirstChild(RemoteContracts.Names.GameplayFeedback) :: RemoteEvent?
	if feedbackRemote then
		table.insert(self.Connections, feedbackRemote.OnClientEvent:Connect(function(message)
			if type(message) ~= "table" then
				return
			end
			if message.EventType == "PetEquipResult" then
				local payload = message.Payload or {}
				if self.ToastUIController then
					self.ToastUIController:Enqueue({
						Type = tostring(payload.Status or "Pet"),
						Text = tostring(payload.Message or payload.Reason or "Pet updated."),
						CreatedAt = os.clock(),
					})
				end
				return
			end
			if message.EventType == "PetSellResult" then
				local payload = message.Payload or {}
				local wasSold = payload.Status == "Sold"
				local reason = tostring(payload.Reason or "Rejected")
				local isVietnamese = string.sub(string.lower(LocalizationService.RobloxLocaleId or "en"), 1, 2) == "vi"
				local salePrice = math.max(0, math.floor(tonumber(payload.SalePrice) or 0))
				local feedbackText = if isVietnamese then (
					if wasSold then string.format("Đã bán Pet và nhận %d Diamonds.", salePrice)
					elseif reason == "LastCopy" then "Bạn phải giữ lại ít nhất một Pet cho mỗi AbilityID. Chỉ bán được Pet trùng."
					elseif reason == "Equipped" then "Hãy tháo trang bị Pet này trước khi bán."
					else ("Không thể bán Pet: " .. reason)
				) else (
					if wasSold then string.format("Pet sold for %d Diamonds.", salePrice)
					elseif reason == "LastCopy" then "Keep at least one copy of each Pet. Only duplicates can be sold."
					elseif reason == "Equipped" then "Unequip this Pet before selling it."
					else ("Could not sell Pet: " .. reason)
				)
				if self.ToastUIController then
					self.ToastUIController:Enqueue({
						Type = if wasSold then "PetSold" else "PetSellRejected",
						Text = feedbackText,
						CreatedAt = os.clock(),
					})
				end
				return
			end
			local payload = message.Payload or {}
			if message.EventType == "ItemUseResult" and payload.ItemId == "hp_potion" then
				if payload.Result == "Consumed" then
					self.QuickHpCooldownEndTime = Workspace:GetServerTimeNow() + QUICK_HP_COOLDOWN_SECONDS
					self:_refreshQuickHpCooldown()
				end
				return
			end
			if message.EventType ~= "HpPotionUseResult" then
				return
			end
			local result = tostring(payload.Result or "Rejected")
			if result == "Consumed" then
				self.QuickHpCooldownEndTime = Workspace:GetServerTimeNow() + QUICK_HP_COOLDOWN_SECONDS
				self:_refreshQuickHpCooldown()
			else
				self:_showHpPotionUseFeedback(result, payload.RetryAt)
			end
		end))
	end

	local popupRemote = ReplicatedStorage:WaitForChild("LauncherArenaRemotes"):FindFirstChild(RemoteContracts.Names.PopupMessage) :: RemoteEvent?
	if popupRemote and self.ToastUIController then
		table.insert(self.Connections, popupRemote.OnClientEvent:Connect(function(message)
			self.ToastUIController:Enqueue(message)
		end))
	end

end

function UIController:Destroy()
	if self.FloatingTextController then self.FloatingTextController:Destroy() end
	if self.InventoryUIController then self.InventoryUIController:Destroy() end
	if self.PetInventoryUIController then self.PetInventoryUIController:Destroy() end
	if self.LauncherInventoryUIController then self.LauncherInventoryUIController:Destroy() end
	if self.ConfirmationUIController then self.ConfirmationUIController:Destroy() end
	if self.WorldProximityUIController then self.WorldProximityUIController:Destroy() end
	if self.OnlineRewardUIController then
		self.OnlineRewardUIController:Destroy()
	end
	if self.ShopUIController then
		self.ShopUIController:Destroy()
	end
	if self.DailyLoginUIController then
		self.DailyLoginUIController:Destroy()
	end
	if self.MatchScoreboardUIController then
		self.MatchScoreboardUIController:Destroy()
	end
	if self.ToastUIController then
		self.ToastUIController:Destroy()
	end
	if self.DailyQuestUIController then
		self.DailyQuestUIController:Destroy()
	end
	if self.DailyQuestLogicService then
		self.DailyQuestLogicService:Destroy()
	end
	if self.RankFrameUIController then
		self.RankFrameUIController:Destroy()
	end
	for _, connection in ipairs(self.Connections) do
		connection:Disconnect()
	end
	table.clear(self.Connections)
end

return UIController
