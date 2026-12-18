--!strict

local ProjectTreeSpec = {
	UI = {
		Lobby = {
			ScreenGui = "UnitTestUI", -- [PROJECT_TREE_SPEC] StarterGui.UnitTestUI
			Root = "UnitTestUI.RootFrame", -- [PROJECT_TREE_SPEC] StarterGui.UnitTestUI.RootFrame
			JoinButton = "UnitTestUI.RootFrame.JoinButton", -- [PROJECT_TREE_SPEC] StarterGui.UnitTestUI.RootFrame.JoinButton
			LeaveButton = "UnitTestUI.RootFrame.LeaveButton", -- [PROJECT_TREE_SPEC] StarterGui.UnitTestUI.RootFrame.LeaveButton
			StartSafeZoneButton = "UnitTestUI.RootFrame.StartSafeZoneButton", -- [PROJECT_TREE_SPEC] StarterGui.UnitTestUI.RootFrame.StartSafeZoneButton
			Plus1MinuteButton = "UnitTestUI.RootFrame.Plus1Minute", -- [PROJECT_TREE_SPEC] StarterGui.UnitTestUI.RootFrame.Plus1Minute
			LevelUp5Button = "UnitTestUI.RootFrame.LevelUp5", -- [PROJECT_TREE_SPEC] StarterGui.UnitTestUI.RootFrame.LevelUp5
			DebugResetButton = "UnitTestUI.RootFrame.DebugReset", -- [PROJECT_TREE_SPEC] StarterGui.UnitTestUI.RootFrame.DebugReset
			EndRoundButton = "UnitTestUI.RootFrame.EndRoundButton", -- [PROJECT_TREE_SPEC] StarterGui.UnitTestUI.RootFrame.EndRoundButton
		},
		MainHub = {
			ScreenGui = "MainHUD", -- [PROJECT_TREE_SPEC] StarterGui.MainHUD
			Root = "MainHUD.Root", -- [PROJECT_TREE_SPEC] StarterGui.MainHUD.Root
			MatchInfo = {
				Root = "MainHUD.Root.MatchInfo", -- [PROJECT_TREE_SPEC] StarterGui.MainHUD.Root.MatchInfo (Frame); [UI_CREATION_GUIDE] Reparent the existing Frame in Studio, do not create it in code.
				AlivePlayersLabel = "MainHUD.Root.MatchInfo.AlivePlayersLabel", -- [PROJECT_TREE_SPEC]
				TimerLabel = "MainHUD.Root.MatchInfo.TimerLabel", -- [PROJECT_TREE_SPEC]
			},
			DailyButton = "MainHUD.Root.LeftMenu.DailyButton", -- [PROJECT_TREE_SPEC] StarterGui.MainHUD.Root.LeftMenu.DailyButton
			InventoryButton = "MainHUD.Root.LeftMenu.InventoryButton", -- [PROJECT_TREE_SPEC] StarterGui.MainHUD.Root.LeftMenu.InventoryButton
			OnlineRewardButton = "MainHUD.Root.LeftMenu.OnlineRewardButton", -- [PROJECT_TREE_SPEC] StarterGui.MainHUD.Root.LeftMenu.OnlineRewardButton
			SoundToggleButton = "MainHUD.Root.LeftMenu.SoundToggleButton", -- [PROJECT_TREE_SPEC] StarterGui.MainHUD.Root.LeftMenu.SoundToggleButton (TextButton)
			SoundOnIcon = "MainHUD.Root.LeftMenu.SoundToggleButton.SoundOnIcon", -- [PROJECT_TREE_SPEC] StarterGui.MainHUD.Root.LeftMenu.SoundToggleButton.SoundOnIcon (ImageLabel)
			SoundOffIcon = "MainHUD.Root.LeftMenu.SoundToggleButton.SoundOffIcon", -- [PROJECT_TREE_SPEC] StarterGui.MainHUD.Root.LeftMenu.SoundToggleButton.SoundOffIcon (ImageLabel)
			ShopButton = "MainHUD.Root.LeftMenu.ShopButton", -- [ASSUMED] StarterGui.MainHUD.Root.LeftMenu.ShopButton
			TabScore = "MainHUD.Root.LeftMenu.TabScore", -- [PROJECT_TREE_SPEC] StarterGui.MainHUD.Root.LeftMenu.TabScore
			DailyQuest = {
				Root = "MainHUD.Root.QuestDaily", -- [PROJECT_TREE_SPEC] StarterGui.MainHUD.Root.QuestDaily
				RootBody = "MainHUD.Root.QuestDaily.RootBody", -- [PROJECT_TREE_SPEC]
				SkipTaskBtn = "MainHUD.Root.QuestDaily.RootBody.SkipTaskBtn", -- [PROJECT_TREE_SPEC]
				ClaimRewardBtn = "MainHUD.Root.QuestDaily.RootBody.ClaimRewardBtn", -- [PROJECT_TREE_SPEC]
				DiamondIcon = "MainHUD.Root.QuestDaily.RootBody.ClaimRewardBtn.DiamondIcon", -- [PROJECT_TREE_SPEC]
				DiamondCountText = "MainHUD.Root.QuestDaily.RootBody.ClaimRewardBtn.DiamondCountText", -- [PROJECT_TREE_SPEC]
				TaskDescriptionLabel = "MainHUD.Root.QuestDaily.RootBody.TaskDescriptionLabel", -- [PROJECT_TREE_SPEC]
				ToggleDropdown = "MainHUD.Root.QuestDaily.RootBody.ToggleDropdown", -- [PROJECT_TREE_SPEC] TextButton
				OpenIcon = "MainHUD.Root.QuestDaily.RootBody.ToggleDropdown.OpenIcon", -- [PROJECT_TREE_SPEC] ImageLabel
				ClosedIcon = "MainHUD.Root.QuestDaily.RootBody.ToggleDropdown.ClosedIcon", -- [PROJECT_TREE_SPEC] ImageLabel
				NotificationIcon = "MainHUD.Root.QuestDaily.RootBody.ToggleDropdown.NotificationIcon", -- [PROJECT_TREE_SPEC] ImageLabel
			},
			ProgressPoint = "MainHUD.Root.ProgressPoint", -- [PROJECT_TREE_SPEC] StarterGui.MainHUD.Root.ProgressPoint
			QuickHP = "MainHUD.Root.QuickHP", -- [PROJECT_TREE_SPEC] StarterGui.MainHUD.Root.QuickHP
			QuickHPQuantity = "MainHUD.Root.QuickHP.Quantity", -- [PROJECT_TREE_SPEC] StarterGui.MainHUD.Root.QuickHP.Quantity (TextLabel)
			QuickHPTime = "MainHUD.Root.QuickHP.Time", -- [PROJECT_TREE_SPEC] StarterGui.MainHUD.Root.QuickHP.Time (TextLabel)
			QuickHPOverlay = "MainHUD.Root.QuickHP.Overlay", -- [PROJECT_TREE_SPEC] StarterGui.MainHUD.Root.QuickHP.Overlay (Frame)
			HomeButton = "MainHUD.Root.Home", -- [INFERRED from PROJECT_TREE.md] StarterGui.MainHUD.Root.Home
			ExpProgress = {
				Root = "MainHUD.Root.ExpProress", -- [PROJECT_TREE_SPEC] StarterGui.MainHUD.Root.ExpProress
				Fill = "MainHUD.Root.ExpProress.ExpBar.ExpBarFill", -- [PROJECT_TREE_SPEC] StarterGui.MainHUD.Root.ExpProress.ExpBar.ExpBarFill
				ValueLabel = "MainHUD.Root.ExpProress.ExpValueLabel", -- [PROJECT_TREE_SPEC] StarterGui.MainHUD.Root.ExpProress.ExpValueLabel
				LevelLabel = "MainHUD.Root.ExpProress.LevelOnBarLabel", -- [PROJECT_TREE_SPEC] StarterGui.MainHUD.Root.ExpProress.LevelOnBarLabel
			},
			RankFrameList = "MainHUD.Root.RankFrame.List", -- [PROJECT_TREE_SPEC] StarterGui.MainHUD.Root.RankFrame.List
			DiamondIcon = "MainHUD.Root.Diamond.DiamondIcon", -- [PROJECT_TREE_SPEC] StarterGui.MainHUD.Root.Diamond.DiamondIcon
			DiamondValue = "MainHUD.Root.Diamond.Value", -- [PROJECT_TREE_SPEC] StarterGui.MainHUD.Root.Diamond.Value
			BuffContainer = {
				Root = "MainHUD.Root.BuffContainer", -- [PROJECT_TREE_SPEC] StarterGui.MainHUD.Root.BuffContainer
				DamageBuff = "MainHUD.Root.BuffContainer.DamageBuff", -- [PROJECT_TREE_SPEC] StarterGui.MainHUD.Root.BuffContainer.DamageBuff
				DamageValueText = "MainHUD.Root.BuffContainer.DamageBuff.ValueText", -- [PROJECT_TREE_SPEC] StarterGui.MainHUD.Root.BuffContainer.DamageBuff.ValueText
				ExpBuff = "MainHUD.Root.BuffContainer.ExpBuff", -- [PROJECT_TREE_SPEC] StarterGui.MainHUD.Root.BuffContainer.ExpBuff
				ExpValueText = "MainHUD.Root.BuffContainer.ExpBuff.ValueText", -- [PROJECT_TREE_SPEC] StarterGui.MainHUD.Root.BuffContainer.ExpBuff.ValueText
				LuckyBuff = "MainHUD.Root.BuffContainer.LuckyBuff", -- [PROJECT_TREE_SPEC] StarterGui.MainHUD.Root.BuffContainer.LuckyBuff (Frame)
				LuckyIcon = "MainHUD.Root.BuffContainer.LuckyBuff.LuckyIcon", -- [PROJECT_TREE_SPEC] ImageLabel
				LuckyTime = "MainHUD.Root.BuffContainer.LuckyBuff.Time", -- [PROJECT_TREE_SPEC] TextLabel
				HPRecovery = "MainHUD.Root.BuffContainer.HPRecovery", -- [PROJECT_TREE_SPEC] StarterGui.MainHUD.Root.BuffContainer.HPRecovery
				HPRecoveryTime = "MainHUD.Root.BuffContainer.HPRecovery.Time", -- [PROJECT_TREE_SPEC] StarterGui.MainHUD.Root.BuffContainer.HPRecovery.Time
			},
			Panels = {
				DailyLogin = "DailyLoginUI", -- [PROJECT_TREE_SPEC] StarterGui.DailyLoginUI
				Shop = "ShopUI", -- [PROJECT_TREE_SPEC] StarterGui.ShopUI
				Inventory = "InventoryUI", -- [ASSUMED] expected inventory panel root ScreenGui name
				OnlineReward = "OnlineRewardUI", -- [ASSUMED] expected online reward panel root ScreenGui name
			},
			LobbyTeleport = {
				MapName = "LobbyMap", -- [PROJECT_TREE_SPEC] Workspace.Maps.LobbyMap
				SpawnName = "SpawnPoint", -- [PROJECT_TREE_SPEC] Workspace.Maps.LobbyMap.SpawnPoints.SpawnPoint
			},
		},
		TeamSelection = {
			ScreenGui = "TeamSelectionGui", -- [PROJECT_TREE_SPEC] StarterGui.TeamSelectionGui (ScreenGui)
			ToggleButton = "TeamSelectionGui.ToggleBtn", -- [PROJECT_TREE_SPEC] StarterGui.TeamSelectionGui.ToggleBtn (TextButton/ImageButton)
			PopupFrame = "TeamSelectionGui.TeamPopupFrame", -- [PROJECT_TREE_SPEC] StarterGui.TeamSelectionGui.TeamPopupFrame (Frame, Visible=false)
			-- [PROJECT_TREE_SPEC] StarterGui.TeamSelectionGui.TeamPopupFrame.UIListLayout (UIListLayout) or UIGridLayout (UIGridLayout)
			-- [PROJECT_TREE_SPEC] StarterGui.TeamSelectionGui.TeamPopupFrame.UIPadding (UIPadding)
			-- [PROJECT_TREE_SPEC] StarterGui.TeamSelectionGui.TeamPopupFrame.<TeamName> (TextButton named White, Yellow, Blue, or Red)
			-- [PROJECT_TREE_SPEC] Each team TextButton contains TeamIcon (ImageLabel), TeamName (TextLabel), PlayerCount (TextLabel, e.g. "3/10"), UICorner, and optional UIStroke.
		},
		LauncherInventory = {
			ScreenGui = "LauncherInventoryUI",
			Body = "LauncherInventoryUI.Root.BodyLauncher",
			GridContainer = "LauncherInventoryUI.Root.BodyLauncher.GridContainer",
			CapacityLabel = "LauncherInventoryUI.Root.BodyLauncher.Footer.CapacityLabel",
			SelectedName = "LauncherInventoryUI.Root.BodyLauncher.RightPanel.SelectedName",
			EquipButton = "LauncherInventoryUI.Root.BodyLauncher.RightPanel.ActionButtons.EquiptButton",
			SellButton = "LauncherInventoryUI.Root.BodyLauncher.RightPanel.ActionButtons.SellButton",
			CombineButton = "LauncherInventoryUI.Root.BodyLauncher.RightPanel.ActionButtons.CombineButton",
			CombineControls = "LauncherInventoryUI.Root.BodyLauncher.CombineControls",
			CancelCombineButton = "LauncherInventoryUI.Root.BodyLauncher.CombineControls.CancelButton",
			ConfirmCombineButton = "LauncherInventoryUI.Root.BodyLauncher.CombineControls.ConfirmCombineButton",
			CombineConfirmFrame = "LauncherInventoryUI.Root.CombineConfirmFrame",
			CombineDialog = "LauncherInventoryUI.Root.CombineConfirmFrame.Dialog",
			CombineBackButton = "LauncherInventoryUI.Root.CombineConfirmFrame.Dialog.Actions.BackButton",
			CombineConfirmButton = "LauncherInventoryUI.Root.CombineConfirmFrame.Dialog.Actions.ConfirmButton",
			CombineInputSlots = {
				"LauncherInventoryUI.Root.CombineConfirmFrame.Dialog.InputLaunchers.InputSlot1",
				"LauncherInventoryUI.Root.CombineConfirmFrame.Dialog.InputLaunchers.InputSlot2",
				"LauncherInventoryUI.Root.CombineConfirmFrame.Dialog.InputLaunchers.InputSlot3",
			},
			CombineOutputSlot = "LauncherInventoryUI.Root.CombineConfirmFrame.Dialog.ResultPreview.OutputSlot",
			Stats = {
				Damage = "LauncherInventoryUI.Root.BodyLauncher.RightPanel.Stats.Damage",
				HP = "LauncherInventoryUI.Root.BodyLauncher.RightPanel.Stats.HP",
				Range = "LauncherInventoryUI.Root.BodyLauncher.RightPanel.Stats.Range",
				Regeneration = "LauncherInventoryUI.Root.BodyLauncher.RightPanel.Stats.Regeneration",
			},
		},
		Confirmation = { ScreenGui = "ConfirmationGui", Root = "ConfirmationGui.Root", Cancel = "ConfirmationGui.Root.Cancel", Confirm = "ConfirmationGui.Root.Confirm", ConfirmText = "ConfirmationGui.Root.ConfirmText" },

		Inventory = {
			ScreenGui = "InventoryUI", -- [PROJECT_TREE_SPEC] StarterGui.InventoryUI
			Overlay = "InventoryUI.Overlay", -- [PROJECT_TREE_SPEC] StarterGui.InventoryUI.Overlay
			Root = "InventoryUI.Root", -- [PROJECT_TREE_SPEC] StarterGui.InventoryUI.Root
			BodyItems = "InventoryUI.Root.BodyItems", -- [PROJECT_TREE_SPEC] StarterGui.InventoryUI.Root.BodyItems
			CloseButton = "InventoryUI.Root.Header.CloseButton", -- [PROJECT_TREE_SPEC] StarterGui.InventoryUI.Root.Header.CloseButton
			ItemsGridContainer = "InventoryUI.Root.BodyItems.GridContainer", -- [PROJECT_TREE_SPEC] StarterGui.InventoryUI.Root.BodyItems.GridContainer
			ItemsSelectedName = "InventoryUI.Root.BodyItems.RightPanel.SelectedName",
			ItemsUseButton = "InventoryUI.Root.BodyItems.RightPanel.ActionButtons.UseButton",
			ItemsStat1 = "InventoryUI.Root.BodyItems.RightPanel.Stats.ItemStat1",
			ItemsStat2 = "InventoryUI.Root.BodyItems.RightPanel.Stats.ItemStat2",
			ItemsStat3 = "InventoryUI.Root.BodyItems.RightPanel.Stats.ItemStat3",
		},
		PetInventory = {
			ScreenGui = "PetInventoryUI", -- [PROJECT_TREE_SPEC] StarterGui.PetInventoryUI
			Root = "PetInventoryUI.Root",
			Overlay = "PetInventoryUI.Overlay",
			Body = "PetInventoryUI.Root.BodyPets",
			GridContainer = "PetInventoryUI.Root.BodyPets.GridContainer",
			CapacityLabel = "PetInventoryUI.Root.BodyPets.Footer.CapacityLabel",
			SelectedName = "PetInventoryUI.Root.BodyPets.RightPanel.SelectedName",
			DeleteButton = "PetInventoryUI.Root.BodyPets.RightPanel.ActionButtons.DeleteButton",
			ToggleEquipButton = "PetInventoryUI.Root.BodyPets.RightPanel.ActionButtons.ToggleEquipButton",
			UpgradeButton = "PetInventoryUI.Root.BodyPets.RightPanel.ActionButtons.UpgradeButton",
			Stats = {
				Level = "PetInventoryUI.Root.BodyPets.RightPanel.Stats.Level",
				Damage = "PetInventoryUI.Root.BodyPets.RightPanel.Stats.Damage",
				HP = "PetInventoryUI.Root.BodyPets.RightPanel.Stats.HP",
				Script = "PetInventoryUI.Root.BodyPets.RightPanel.Stats.Script",
			},
		},
		OnlineReward = {
			ScreenGui = "OnlineRewardUI", -- [PROJECT_TREE_SPEC] StarterGui.OnlineRewardUI
			Root = "OnlineRewardUI.Root", -- [PROJECT_TREE_SPEC] StarterGui.OnlineRewardUI.Root
			Content = "OnlineRewardUI.Root.Content", -- [PROJECT_TREE_SPEC] StarterGui.OnlineRewardUI.Root.Content
			CloseButton = "OnlineRewardUI.Root.CloseButton", -- [PROJECT_TREE_SPEC] StarterGui.OnlineRewardUI.Root.CloseButton
		},
		Shop = {
			ScreenGui = "ShopUI", -- [PROJECT_TREE_SPEC] StarterGui.ShopUI
			Main = "ShopUI.Main", -- [PROJECT_TREE_SPEC] StarterGui.ShopUI.Main
			CloseButton = "ShopUI.Main.Close", -- [PROJECT_TREE_SPEC] StarterGui.ShopUI.Main.Close
			ItemsTabButton = "ShopUI.Main.Buttons.Items", -- [PROJECT_TREE_SPEC] StarterGui.ShopUI.Main.Buttons.Items
			LaunchersTabButton = "ShopUI.Main.Buttons.Launcher", -- [PROJECT_TREE_SPEC] StarterGui.ShopUI.Main.Buttons.Launcher
			PetsTabButton = "ShopUI.Main.Buttons.Pet", -- [PROJECT_TREE_SPEC] StarterGui.ShopUI.Main.Buttons.Pet
			DinamondsTabButton = "ShopUI.Main.Buttons.Dinamonds", -- [PROJECT_TREE_SPEC] StarterGui.ShopUI.Main.Buttons.Dinamonds
			ItemsContainer = "ShopUI.Main.Items.ScrollingFrame", -- [PROJECT_TREE_SPEC] StarterGui.ShopUI.Main.Items.ScrollingFrame
			LaunchersScroll = "ShopUI.Main.Launcher.ScrollingFrame", -- [PROJECT_TREE_SPEC] StarterGui.ShopUI.Main.Launcher.ScrollingFrame
			PetsScroll = "ShopUI.Main.Pet.ScrollingFrame", -- [PROJECT_TREE_SPEC] StarterGui.ShopUI.Main.Pet.ScrollingFrame
			DinamondsContainer = "ShopUI.Main.Dinamonds.ScrollingFrame", -- [PROJECT_TREE_SPEC] StarterGui.ShopUI.Main.Dinamonds.ScrollingFrame
			-- Legacy aliases retained for controllers not yet migrated.
			ItemsScroll = "ShopUI.Main.Items.ScrollingFrame", -- [PROJECT_TREE_SPEC]
			DinamondsScroll = "ShopUI.Main.Dinamonds.ScrollingFrame", -- [PROJECT_TREE_SPEC]
		},
		DailyLogin = {
			ScreenGui = "DailyLoginUI", -- [PROJECT_TREE_SPEC] StarterGui.DailyLoginUI
			MainPanel = "DailyLoginUI.MainPanel", -- [PROJECT_TREE_SPEC] StarterGui.DailyLoginUI.MainPanel
			CloseButton = "DailyLoginUI.MainPanel.Header.CloseButton", -- [PROJECT_TREE_SPEC] StarterGui.DailyLoginUI.MainPanel.Header.CloseButton
			OverlayButton = "DailyLoginUI.Overlay", -- [PROJECT_TREE_SPEC] StarterGui.DailyLoginUI.Overlay
			LeftGrid = "DailyLoginUI.MainPanel.Content.LeftGrid", -- [PROJECT_TREE_SPEC] StarterGui.DailyLoginUI.MainPanel.Content.LeftGrid
			Day7Big = "DailyLoginUI.MainPanel.Content.Day7Big", -- [PROJECT_TREE_SPEC] StarterGui.DailyLoginUI.MainPanel.Content.Day7Big
		},
		Notification = {
			ScreenGui = "NotificationGui", -- [PROJECT_TREE_SPEC] StarterGui.NotificationGui
			Container = "NotificationGui.ToastContainer", -- [PROJECT_TREE_SPEC] StarterGui.NotificationGui.ToastContainer
		},
		MatchScoreboard = {
			ScreenGui = "MatchScoreboardUI", -- [PROJECT_TREE_SPEC] StarterGui.MatchScoreboardUI
			Root = "MatchScoreboardUI.MainPanel", -- [PROJECT_TREE_SPEC] StarterGui.MatchScoreboardUI.MainPanel
			CloseButton = "MatchScoreboardUI.MainPanel.CloseButton", -- [PROJECT_TREE_SPEC]
			PlayerList = "MatchScoreboardUI.MainPanel.PlayerList", -- [PROJECT_TREE_SPEC]
		},
		LauncherTouch = {
			ScreenGui = "LauncherControlUI", -- [PROJECT_TREE_SPEC] StarterGui.LauncherControlUI
			JoystickRoot = "LauncherControlUI.JoystickRoot", -- [PROJECT_TREE_SPEC] StarterGui.LauncherControlUI.JoystickRoot
			JoystickBase = "LauncherControlUI.JoystickRoot.Base", -- [PROJECT_TREE_SPEC] StarterGui.LauncherControlUI.JoystickRoot.Base
			JoystickThumb = "LauncherControlUI.JoystickRoot.Thumb", -- [PROJECT_TREE_SPEC] StarterGui.LauncherControlUI.JoystickRoot.Thumb
			ChargeBar = "LauncherControlUI.ChargeBar", -- [PROJECT_TREE_SPEC] StarterGui.LauncherControlUI.ChargeBar
			CancelZone = "LauncherControlUI.CancelZone", -- [PROJECT_TREE_SPEC] StarterGui.LauncherControlUI.CancelZone
			CancelIcon = "LauncherControlUI.CancelZone.IconX", -- [PROJECT_TREE_SPEC] StarterGui.LauncherControlUI.CancelZone.IconX
			ChargeFill = "LauncherControlUI.ChargeBar.Fill", -- [PROJECT_TREE_SPEC] StarterGui.LauncherControlUI.ChargeBar.Fill
			DirectionIndicator = "LauncherControlUI.JoystickRoot.DirectionIndicator", -- [PROJECT_TREE_SPEC] StarterGui.LauncherControlUI.JoystickRoot.DirectionIndicator
			CooldownOverlay = "LauncherControlUI.JoystickRoot.CooldownOverlay", -- [PROJECT_TREE_SPEC] StarterGui.LauncherControlUI.JoystickRoot.CooldownOverlay
			CooldownOverlayLeftFill = "LauncherControlUI.JoystickRoot.CooldownOverlay.LeftHalf.Clip.Fill", -- [PROJECT_TREE_SPEC] StarterGui.LauncherControlUI.JoystickRoot.CooldownOverlay.LeftHalf.Clip.Fill
			CooldownOverlayRightFill = "LauncherControlUI.JoystickRoot.CooldownOverlay.RightHalf.Clip.Fill", -- [PROJECT_TREE_SPEC] StarterGui.LauncherControlUI.JoystickRoot.CooldownOverlay.RightHalf.Clip.Fill
			CooldownText = "LauncherControlUI.JoystickRoot.CooldownText", -- [PROJECT_TREE_SPEC] StarterGui.LauncherControlUI.JoystickRoot.CooldownText
		},
	},
	OptionalUI = {
		Lobby = {
			ShowStatsButton = "UnitTestUI.RootFrame.ShowStats", -- Optional debug-only stats button; absence is valid.
			ResetTimeOnlineRewardButton = "UnitTestUI.Root.ResetTimeOnlineReward", -- Studio-only; UnitTestUI descendants may replicate after startup.
			Plus24hButton = "UnitTestUI.RootFrame.Plus24h", -- Studio-only Daily Login virtual-clock test control; create under UnitTestUI.RootFrame.
			CompleteQuestButton = "UnitTestUI.RootFrame.CompleteQuest", -- Studio-only Daily Quest progress test control.
		},
		Inventory = {
			ItemsDescription = "InventoryUI.Root.BodyItems.RightPanel.Description", -- Optional label; controller also resolves a unique Description descendant.
		},
		MainHub = {
			OnlineRewardNotificationIcon = "MainHUD.Root.LeftMenu.OnlineRewardButton.InfoIcon", -- Optional notification badge; absence is valid.
		},
	},
	Assets = {
		PoisonVfxPart = "Assets.EffectVfx.PoisionPart", -- [PROJECT_TREE_SPEC] ReplicatedStorage.Assets.EffectVfx.PoisionPart (Part); cloned onto Player/HP Food Hitboxes while Snake Poison is active.
		PoisonVfxAttachment = "Assets.EffectVfx.PoisionPart.Poision", -- [PROJECT_TREE_SPEC] ReplicatedStorage.Assets.EffectVfx.PoisionPart.Poision (Attachment).
	},
	SharedModules = {
		Utils = {
			DeepCopy = "Shared.Utils.DeepCopy", -- [PROJECT_TREE_SPEC] ReplicatedStorage.Shared.Utils.DeepCopy.lua
			PlayerModeState = "Shared.Utils.PlayerModeState", -- [PROJECT_TREE_SPEC] ReplicatedStorage.Shared.Utils.PlayerModeState.lua
			UiBindManager = "Shared.Utils.UiBindManager", -- [PROJECT_TREE_SPEC] ReplicatedStorage.Shared.Utils.UiBindManager.lua
		},
	},
	Remotes = {
		Folder = "LauncherArenaRemotes", -- [PROJECT_TREE_SPEC] ReplicatedStorage.LauncherArenaRemotes
		OnlineRewardRequest = "LauncherArenaRemotes.OnlineRewardRequest",
		OnlineRewardUpdate = "LauncherArenaRemotes.OnlineRewardUpdate",
		DailyLoginRequest = "LauncherArenaRemotes.DailyLoginRequest",
		DailyLoginUpdate = "LauncherArenaRemotes.DailyLoginUpdate",
		ResetTimeOnlineReward = "LauncherArenaRemotes.ResetTimeOnlineReward",
		ChangeTeam = "LauncherArenaRemotes.ChangeTeam", -- [PROJECT_TREE_SPEC]
		DebugLevelUp5 = "LauncherArenaRemotes.DebugLevelUp5", -- [PROJECT_TREE_SPEC]
		DebugCompleteQuest = "LauncherArenaRemotes.DebugCompleteQuest", -- Studio-only Daily Quest test hook.
		MoveRequest = "LauncherArenaRemotes.MoveRequest", -- [PROJECT_TREE_SPEC]
		StartCharge = "LauncherArenaRemotes.StartCharge", -- [PROJECT_TREE_SPEC]
		ReleaseCharge = "LauncherArenaRemotes.ReleaseCharge", -- [PROJECT_TREE_SPEC]
		CancelCharge = "LauncherArenaRemotes.CancelCharge", -- [PROJECT_TREE_SPEC]
		RequestLaunch = "LauncherArenaRemotes.RequestLaunch", -- [PROJECT_TREE_SPEC]
		AbilityTrigger = "LauncherArenaRemotes.AbilityTrigger", -- [PROJECT_TREE_SPEC]
		JoinArena = "LauncherArenaRemotes.JoinArena", -- [PROJECT_TREE_SPEC]
		LeaveArena = "LauncherArenaRemotes.LeaveArena", -- [PROJECT_TREE_SPEC]
		StartSafeZone = "LauncherArenaRemotes.StartSafeZone",
		Plus1Minute = "LauncherArenaRemotes.Plus1Minute", -- [PROJECT_TREE_SPEC]
		EndRound = "LauncherArenaRemotes.EndRound", -- [PROJECT_TREE_SPEC]
		TeleportRequest = "LauncherArenaRemotes.TeleportRequest", -- [PROJECT_TREE_SPEC]
		AttributeUpgrade = "LauncherArenaRemotes.AttributeUpgrade", -- [PROJECT_TREE_SPEC]
		RequestRespawn = "LauncherArenaRemotes.RequestRespawn", -- [PROJECT_TREE_SPEC]
		PurchaseRespawn = "LauncherArenaRemotes.PurchaseRespawn", -- [PROJECT_TREE_SPEC]
		PurchaseMatchBuff = "LauncherArenaRemotes.PurchaseMatchBuff", -- [PROJECT_TREE_SPEC]
		PrestigeReset = "LauncherArenaRemotes.PrestigeReset", -- [PROJECT_TREE_SPEC]
		DebugSpawnFood = "LauncherArenaRemotes.DebugSpawnFood", -- [PROJECT_TREE_SPEC]
		DebugResetLauncher = "LauncherArenaRemotes.DebugResetLauncher", -- [PROJECT_TREE_SPEC]
		ConsumeHpPotion = "LauncherArenaRemotes.ConsumeHpPotion", -- legacy compatibility
		ConsumeItem = "LauncherArenaRemotes.ConsumeItem", -- generic server-authoritative item consumption
		ReportFoodHit = "LauncherArenaRemotes.ReportFoodHit", -- [PROJECT_TREE_SPEC]
		ReportCollision = "LauncherArenaRemotes.ReportCollision", -- [PROJECT_TREE_SPEC]
		ApplySelfBounce = "LauncherArenaRemotes.ApplySelfBounce", -- [PROJECT_TREE_SPEC]
		ApplyKnockback = "LauncherArenaRemotes.ApplyKnockback", -- [PROJECT_TREE_SPEC]
		ClientDoLaunch = "LauncherArenaRemotes.ClientDoLaunch", -- [PROJECT_TREE_SPEC]
		StateUpdate = "LauncherArenaRemotes.StateUpdate", -- [PROJECT_TREE_SPEC]
		RequestStateSnapshot = "LauncherArenaRemotes.RequestStateSnapshot",
		UIStateUpdate = "LauncherArenaRemotes.UIStateUpdate", -- [PROJECT_TREE_SPEC]
		GameplayFeedback = "LauncherArenaRemotes.GameplayFeedback", -- [PROJECT_TREE_SPEC]
		MatchStateUpdate = "LauncherArenaRemotes.MatchStateUpdate", -- [PROJECT_TREE_SPEC]
		PopupMessage = "LauncherArenaRemotes.PopupMessage", -- [PROJECT_TREE_SPEC]
		ZoneUpdate = "LauncherArenaRemotes.ZoneUpdate", -- [PROJECT_TREE_SPEC]
		MatchScoreboardUpdate = "LauncherArenaRemotes.MatchScoreboardUpdate", -- [PROJECT_TREE_SPEC]
		GlobalTop100Update = "LauncherArenaRemotes.GlobalTop100Update", -- [PROJECT_TREE_SPEC]
		Notification = "LauncherArenaRemotes.Notification",
		DeletePet = "LauncherArenaRemotes.DeletePet",
		EquipPet = "LauncherArenaRemotes.EquipPet",
		UnequipPet = "LauncherArenaRemotes.UnequipPet",
		UpgradePet = "LauncherArenaRemotes.UpgradePet", -- [PROJECT_TREE_SPEC]
		EquipLauncher = "LauncherArenaRemotes.EquipLauncher",
		UnequipLauncher = "LauncherArenaRemotes.UnequipLauncher",
		PurchaseDinamondPack = "LauncherArenaRemotes.PurchaseDinamondPack",
		PurchaseItem = "LauncherArenaRemotes.PurchaseItem",
		PurchaseLauncher = "LauncherArenaRemotes.PurchaseLauncher",
		PurchasePet = "LauncherArenaRemotes.PurchasePet",
	},
	Services = {
		Client = {
			Players = "Players",
			ReplicatedStorage = "ReplicatedStorage",
			StarterGui = "StarterGui",
		},
		Server = {
			ServerScriptService = "ServerScriptService",
		},
	},
	GameplayInstances = {
		-- [PROJECT_TREE_SPEC]
		-- Workspace
		--   Maps (Folder)
		--     LobbyMap (Model)
		--       SpawnPoints (Folder)
		--         SpawnPoint (Part)
		--       Gate (Part)
		--     Arena_01 (Model)
		--       SpawnPoints (Folder)
		--         SpawnPoint_01..N (Part)
		--         RedSpawn (SpawnLocation | Part)
		--         BlueSpawn (SpawnLocation | Part)
		--       FoodContainer (Folder)
		--       Traps (Folder)
		--         LavaTrap (Model)
		--           Lava_Visual (Part)
		--             LavaTexture (Texture)
		--           Lava_Hitbox (Part)
		--       FoodSpawns (Folder)
		--         EdgeZones (Folder)
		--           FoodSpawn_01..N (Part)
		--         MidZones (Folder)
		--           FoodSpawn_01..N (Part)
		--         CenterZones (Folder)
		--           FoodSpawn_01..N (Part)
		--       WallContainer (Folder)
		--       SafeSpawnZone (BasePart)
		--       AntiGiantZone (BasePart)
		--       SizeRestrictedCorridor (BasePart)
		--     Arena_02 (Model)
		--       (same structure as Arena_01)

		-- ServerStorage
		--   FoodTemplates (Folder)
		--     AppleFood (Model)
		--     MeatFood (Model)
		--     BerryFood (Model)
		--   TrapTemplates (Folder)
		--     LavaTrap (Model)
		--
		-- ReplicatedStorage
		--   Assets (Folder)
		--     Launchers (Folder)
		--       Player (Model base pawn)
--         WeldConstraint_PhysicsRoot (Part0=PhysicsRoot, Part1=EquippedLauncherModel.RootPart)
--         EquippedLauncherModel (Launcher_Template Model)
--           RootPart
--           Mesh
--         Hitbox (collision geometry; preserve current collision/touch/query settings)
--           WeldConstraint_Hitbox (Part0=Hitbox, Part1=PhysicsRoot)
--         PhysicsRoot (PrimaryPart; physics controller and assembly mass root)
--           AlignOrientation, AttachmentOrientation, LinearVelocity
--           EffectHead, EffectOrigin, LauncherMovementAttachment, TailAttachment
--           TrailStart_A / TrailEnd_A / TrailStart_B / TrailEnd_B
--           LauncherWorldUI (BillboardGui)
--       Normalduck, Kingduck, Witchduck, Drakeduck, Shielduck (Launcher visual models)
--
-- Studio setup: add an unanchored, hidden BasePart named PhysicsRoot with consistent dimensions
-- under ReplicatedStorage.Assets.Launchers.Player, set it as the Model PrimaryPart, and
-- move the listed actuators/effect attachments under it. PlayerService derives its density
-- from the base Hitbox/PhysicsRoot volume ratio to preserve baseline mass (subject to Roblox's
-- density cap of 100) and configures both WeldConstraints at runtime. If PhysicsRoot is missing,
-- it warns and temporarily falls back to Hitbox for compatibility with the old Studio asset.
		--   Assets (Folder)
		--     UI (Folder)
		--       ItemSlotTemplate_InventoryUI (Frame)
		--       LauncherSlotTemplate_LauncherInventoryUI (Frame)
		--         Root (GuiObject)
		--           RarityBorder (Frame/UIStroke)
		--           CombineCheckButton (ImageButton; checked/unchecked image IDs are configured in LauncherInventoryUIController)
		--           SelectedOverlay (Frame; dims other eligible Launcher groups in Combine mode)
		--           Stars (Frame; Star1..Star5 ImageLabels)
		--           LauncherPreview (ViewportFrame; Studio-authored Launcher model preview)
		--     Launchers (Folder)
		--       Player, Normalduck, Kingduck, Witchduck, Drakeduck, Shielduck
		--     Food (Folder)
		--       BasicFood (Model) [fallback]
		--		 Food1, Food2, Food3, ...Food7 (Model)
		--     Trap (Folder)
		--       LavaTrap (Model)
		--
		-- Teams
		--   White (Team)
		--   Yellow (Team)
		--   Blue (Team)
		--   Red (Team)
		Workspace = {
			LauncherPawns = "LauncherPawns",
			PetInventory = {
				Folder = "Maps.LobbyMap.Pet",
				Master = "Maps.LobbyMap.Pet.PetMaster",
				TriggerPart = "Maps.LobbyMap.Pet.PetInventoryGUI_Part",
			},
			Maps = {
				Root = "Maps",
				LobbyMap = "Maps.LobbyMap",
				Arena01 = "Maps.Arena_01",
				Arena02 = "Maps.Arena_02",
				ArenaMapDirect = "ArenaMap",
				ArenaMapTraps = "Maps.ArenaMap.Traps",
			},
		},
		ServerStorage = {
			FoodTemplates = "FoodTemplates",
			TrapTemplates = "TrapTemplates",
		},
		ReplicatedStorage = {
			Assets = {
				ItemSlotTemplate_InventoryUI = "Assets.UI.ItemSlotTemplate_InventoryUI",
				LauncherSlotTemplate_LauncherInventoryUI = "Assets.UI.LauncherSlotTemplate_LauncherInventoryUI",
				PetSlotTemplate_PetInventoryUI = "Assets.UI.PetSlotTemplate_PetInventoryUI",
				PlayerRowTemplate_RankFrame = "Assets.UI.PlayerRowTemplate_RankFrame",
				PlayerRowTemplate_MatchScoreboardUI = "Assets.UI.PlayerRowTemplate_MatchScoreboardUI",
				ToastTemplate = "Assets.UI.ToastTemplate",
				SlotRewardTemplate_DailyLoginUI = "Assets.UI.SlotRewardTemplate_DailyLoginUI",
				SlotItemTemplate_shopUI = "Assets.UI.SlotItemTemplate_shopUI",
				SlotItemsTemplate_ShopUI = "Assets.UI.SlotItemTemplate_shopUI", -- Legacy asset alias
				SlotLauncherTemplate_shopUI = "Assets.UI.SlotLauncherTemplate_shopUI",
				SlotPetTemplate_shopUI = "Assets.UI.SlotPetTemplate_shopUI",
				SlotDiamondPackTemplate_ShopUI = "Assets.UI.SlotDiamondPackTemplate_ShopUI",
				PetModels = "Assets.Pets",
				SlotRewardTemplate_OnlineRewardUI = "Assets.UI.SlotRewardTemplate_OnlineRewardUI",
				LauncherWorldUI = "Assets.UI.LauncherWorldUI",
				PlayerPawn = "Assets.Launchers.Player",
				PlayerPhysicsRoot = "Assets.Launchers.Player.PhysicsRoot",
				PlayerPhysicsRootWeld = "Assets.Launchers.Player.WeldConstraint_PhysicsRoot",
				PlayerHitbox = "Assets.Launchers.Player.Hitbox",
				PlayerHitboxPhysicsWeld = "Assets.Launchers.Player.Hitbox.WeldConstraint_Hitbox",
				PlasmaBall = "Assets.Prefabs.PlasmaBall", -- [PROJECT_TREE_SPEC] Model/BasePart projectile prefab
				SlowBall = "Assets.Prefabs.SlowBall", -- [PROJECT_TREE_SPEC] Model/BasePart projectile prefab
				Bomb = "Assets.Prefabs.Bomb", -- [PROJECT_TREE_SPEC] Bomb Model; runtime resolves RootPart and its Hitbox
				BombRootPart = "Assets.Prefabs.Bomb.RootPart", -- [PROJECT_TREE_SPEC] Bomb physics root
				BombHitbox = "Assets.Prefabs.Bomb.RootPart.Hitbox", -- [PROJECT_TREE_SPEC] Bomb collision Hitbox
				ExplosionVfx = "Assets.EffectVfx.ExplosionPart", -- [PROJECT_TREE_SPEC] Studio-authored Part containing the Explosion Attachment; cloned upright at blast position
				ExplosionRingVfx = "Assets.Prefabs.VFX_ExplosionRing", -- [PROJECT_TREE_SPEC] expanding ring Model containing E1-E5 meshes
				LavaTrap = "Assets.Trap.LavaTrap",
				StunEffect = "Assets.Launchers.Player.PhysicsRoot.EffectHead.Stun",
				BurnEffect = "Assets.Launchers.Player.PhysicsRoot.EffectOrigin.Burn",
				FrostEffect = "Assets.Launchers.Player.PhysicsRoot.EffectOrigin.Frost",
				PoisonEffect = "Assets.Launchers.Player.PhysicsRoot.EffectOrigin.Poison",
			},
			Launchers = {
				SupportLauncher = "Assets.Launchers.SupportLauncher",
				StunLauncher = "Assets.Launchers.StunLauncher",
				NormalLauncher = "Assets.Launchers.NormalLauncher",
				VacuumLauncher = "Assets.Launchers.VacuumLauncher",
				StealthLauncher = "Assets.Launchers.StealthLauncher",
				HealLauncher = "Assets.Launchers.HealLauncher",
				SpeedLauncher = "Assets.Launchers.SpeedLauncher",
				BonusBuffLauncher = "Assets.Launchers.BonusBuffLauncher",
				PetrifyLauncher = "Assets.Launchers.PetrifyLauncher",
				FireLauncher = "Assets.Launchers.FireLauncher",
				PoisonLauncher = "Assets.Launchers.PoisonLauncher",
			}
		},
	},
}

return ProjectTreeSpec
