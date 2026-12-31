
DataModel
## 🟦 ReplicatedStorage
├─ ReplicatedStorage
│  │  └─ FoodModels
│  │     └─ CommonBlue, CommonGreen, CommonRed, EpicViolet, LegendaryGold, RareAmber, UncommonIce
│  │        ├─ Hitbox
│  │        └─ Visual
│  │
│  ├─ Shared  -> src/ReplicatedStorage/Shared
│  │  ├─ Config
│  │  │  ├─ BalanceConfig.lua
│  │  │  ├─ ConfirmationTextConfig.lua
│  │  │  ├─ DailyLoginConfig.lua
│  │  │  ├─ FloatingTextConfig.lua
│  │  │  ├─ GiftBoxConfig.lua
│  │  │  ├─ GameConfig.lua
│  │  │  ├─ ItemConfig.lua
│  │  │  ├─ LevelConfig.lua
│  │  │  ├─ LauncherAnimationIds.lua
│  │  │  ├─ LauncherConfig.lua
│  │  │  ├─ RarityConfig.lua
│  │  │  ├─ LauncherTextureConfig.lua
│  │  │  ├─ TeamConfig.lua
│  │  │  ├─ NotificationConfigData.lua
│  │  │  ├─ OnlineRewardConfig.lua
│  │  │  ├─ PetAbilityProgressionConfig.lua
│  │  │  ├─ PetPreviewConfig.lua
│  │  │  ├─ PetAnimationConfig.lua
│  │  │  ├─ PetRenderConfig.lua
│  │  │  ├─ PetRarityStatsConfig.lua
│  │  │  ├─ PetsConfig.lua
│  │  │  ├─ PurchasePetConfig.lua
│  │  │  ├─ PetsUpgradeConfig.lua
│  │  │  ├─ PhysicsConfig.lua
│  │  │  ├─ QuestConfig.lua
│  │  │  ├─ RankConfig.lua
│  │  │  ├─ RoundRewardConfig.lua
│  │  │  ├─ SafeZoneConfig.lua
│  │  │  ├─ SoundConfig.lua
│  │  │  └─ TrapConfig.lua
│  │  │
│  │  ├─ Constants
│  │  │  ├─ GameStates.lua
│  │  │  └─ LauncherUiConstants.lua
│  │  │
│  │  ├─ Types
│  │  │  ├─ CombatTypes.lua
│  │  │  └─ PlayerState.lua
│  │  │
│  │  ├─ Utils
│  │  │  ├─ DeepCopy.lua
│  │  │  ├─ CollisionClassifier.lua
│  │  │  ├─ PathResolver.lua
│  │  │  ├─ PetDisplayFormatter.lua
│  │  │  ├─ PetProgression.lua
│  │  │  ├─ PetFollowLayout.lua
│  │  │  ├─ ProjectileGeometry.lua
│  │  │  ├─ PlayerModeState.lua
│  │  │  ├─ RewardRoller.lua
│  │  │  ├─ SoundManager.lua
│  │  │  ├─ UiBindManager.lua
│  │  │  ├─ LauncherUiState.lua
│  │  │  └─ WaitForUI.lua
│  │  ├─ ProjectTreeSpec.lua
│  │  └─ RemoteContracts.lua
│  │
│  ├─ Assets
│  │  ├── EffectVfx
│  │  │   ├── Burn (Fire)
│  │  │   ├── ExplosionPart (Part)
│  │  │   │   └── Explosion (Attachment)
│  │  │   ├── PoisionPart (Part)
│  │  │   │   └── Poision (Attachment)
│  │  │   ├── Frost (ParticleEmitter)
│  │  │   ├── Poison (Smoke)
│  │  │   └── Stun (ParticleEmitter)
│  │  ├── Prefabs
│  │  │   ├── RaritySpheres (Folder)
│  │  │   │   ├── CommonSphere (BasePart)
│  │  │   │   ├── RareSphere (BasePart)
│  │  │   │   ├── EpicSphere (BasePart)
│  │  │   │   └── LegendarySphere (BasePart)
│  │  │   ├── ArrowModel (Model)
│  │  │   │   ├── EndAttachment (Attachment)
│  │  │   │   ├── StartAttachment (Attachment)
│  │  │   │   └── Arrow (MeshPart/Part)
│  │  │   ├── ShieldSphere (BasePart)
│  │  │   ├── PlasmaBall (Model)
│  │  │   ├── Bomb (Model)
│  │  │   ├── VFX_ExplosionRing (Model)
│  │  │   │   ├── E1 (Mesh)
│  │  │   │   ├── E2 (Mesh)
│  │  │   │   ├── E3 (Mesh)
│  │  │   │   ├── E4 (Mesh)
│  │  │   │   └── E5 (Mesh)
│  │  │   └── SlowBall (Model)
│  │  │
│  │  ├── Pets (Folder)
│  │  │   ├── Dragon (Model)
│  │  │   ├── Hydra (Model)
│  │  │   ├── Octopus (Model)
│  │  │   ├── Phoenix (Model)
│  │  │   ├── Snake (Model)
│  │  │   ├── Unicorn (Model)
│  │  │   ├── Yeti (Model)
│  │  │   ├── Bee (Model)
│  │  │   ├── Bunny (Model)
│  │  │   ├── Caterpillar (Model)
│  │  │   ├── Cat (Model)
│  │  │   ├── Elephant (Model)
│  │  │   ├── Fish (Model)
│  │  │   ├── Pufferfish (Model)
│  │  │   ├── Monkey (Model)
│  │  │   ├── Panda (Model)
│  │  │   ├── Penguin (Model)
│  │  │   └── Pig (Model)
│  │  │
│  │  ├── Equipment (Folder)
│  │  │  ├── BrainBoost (Model)
│  │  │  ├── ThornArmor (Model)
│  │  │  ├── ShadowCloak (Model)
│  │  │  ├── GhostFlame (Model)
│  │  │  ├── HealthCore (Model)
│  │  │  ├── SlowBlaster (Model)
│  │  │  ├── Shield (Model)
│  │  │  ├── TurboModule (Model)
│  │  │  ├── Medusa (Model)
│  │  │  ├── Poison (Model)
│  │  │  ├── PowerCore (Model)
│  │  │  ├── RegenBooster (Model)
│  │  │  ├── QuickReload (Model)
│  │  │  ├── PlasmaCannon (Model)
│  │  │  ├── ThunderHammer (Model)
│  │  │  ├── TitanCore (Model)
│  │  │  ├── LaunchBooster (Model)
│  │  │  └── IceCrystal (Model)
│  │  │
│  │  ├── Launchers
│  │  │  ├── Player (Character Default)
│  │  │  │  ├── MotionTrail1 (Trail; uses TrailStart_A / TrailEnd_A; default Enabled=false)
│  │  │  │  ├── MotionTrail2 (Trail; uses TrailStart_B / TrailEnd_B; default Enabled=false)
│  │  │  │  ├── WeldConstraint_PhysicsRoot
│  │  │  │  ├── EquippedLauncherModel (Launcher_Template)
│  │  │  │  │  ├── RootPart
│  │  │  │  │  └── Mesh
│  │  │  │  ├── Hitbox
│  │  │  │  │  └── WeldConstraint_Hitbox
│  │  │  │  ├── PhysicsRoot (PrimaryPart)
│  │  │  │  │  ├── AlignOrientation
│  │  │  │  │  ├── AttachmentOrientation (Attachment)
│  │  │  │  │  ├── LinearVelocity
│  │  │  │  │  ├── LauncherMovementAttachment (Attachment)
│  │  │  │  │  ├── TailAttachment (Attachment)
│  │  │  │  │  │  └── RocketLaunchParticle (ParticleEmitter)
│  │  │  │  │  ├── TrailEnd_A (Attachment)
│  │  │  │  │  ├── TrailStart_A (Attachment)
│  │  │  │  │  ├── TrailEnd_B (Attachment)
│  │  │  │  │  └── TrailStart_B (Attachment)
│  │  │  │  └── LauncherWorldUI
│  │  │  │     ├── UIListLayout
│  │  │  │     ├── HpBarBackground
│  │  │  │     │  ├── UICorner
│  │  │  │     │  └── HpBarFill
│  │  │  │     ├── LevelLabel
│  │  │  │     └── Name
│  │  │  ├── Normalduck (Launcher visual; default)
│  │  │  ├── Kingduck (Launcher visual)
│  │  │  ├── Witchduck (Launcher visual)
│  │  │  ├── Drakeduck (Launcher visual)
│  │  │  └── Shielduck (Launcher visual)
│  │  │
│  │  ├── Icons
│  │  │   ├── Items
│  │  │   │   ├── HP_Potion (Image)
│  │  │   │   └── EXP_Buff (Image)
│  │  │   │
│  │  │   └── Launchers
│  │  │       └── Launcher icons for the five Duck Launcher IDs (Image)
│  │  │
│  │  └── UI
│  │      ├── FloatingText (BillboardGui)
│  │      │   └── Value (TextLabel)
│  │      │
│  │      ├── PlayerRowTemplate_RankFrame (Frame)
│  │      │   ├── Name (TextLabel) 
│  │      │   └── Level (TextLabel)   
│  │      │
│  │      ├── ToastTemplate (Frame)
│  │      │   ├── Icon (ImageLabel) 
│  │      │   └── Message (TextLabel)
│  │      │
│  │      ├── FoodWorldUI (BillboardGui)
│  │      │   └── HpBarBackground (Frame)
│  │      │       ├── UICorner
│  │      │       └── HpBarFill (Frame)
│  │      │
│  │      ├── ItemSlotTemplate_InventoryUI (Frame)
│  │      │   └── Root (Frame)
│  │      │       ├── UICorner
│  │      │       ├── Icon (ImageLabel)
│  │      │       ├── Name (TextLabel)
│  │      │       └── Quantity (TextLabel)
│  │      │
│  │      ├── LauncherSlotTemplate_LauncherInventoryUI (Frame)
│  │      │   └── Root (Frame)
│  │      │       ├── RarityBorder (Frame)
│  │      │       ├── CombineCheckButton  (ImageButton)
│  │      │       ├── SelectedOverlay (Frame)
│  │      │       ├── Stars (Frame)
│  │      │       │   ├── Star1 (ImageLabel)
│  │      │       │   ├── Star2 (ImageLabel)
│  │      │       │   ├── Star3 (ImageLabel)
│  │      │       │   ├── Star4 (ImageLabel)
│  │      │       │   └── Star5 (ImageLabel)
│  │      │       ├── LauncherPreview (ViewportFrame; PreviewRenderer adds runtime WorldModel/PreviewModel)
│  │      │       │   └── PreviewCamera (runtime Camera)
│  │      │       ├── EquippedTag (TextLabel)
│  │      │       ├── Level (TextLabel)
│  │      │       └── Name (TextLabel)
│  │      │
│  │      ├── PetSlotTemplate_PetInventoryUI (Frame)
│  │      │   └── Root (Frame)
│  │      │       ├── PetPreview (ViewportFrame; PreviewRenderer adds runtime WorldModel/PreviewModel)
│  │      │       │   └── PreviewCamera (runtime Camera)
│  │      │       ├── EquippedTag (TextLabel)
│  │      │       ├── Level (TextLabel)
│  │      │       └── Name (TextLabel)
│  │      │
│  │      ├── SlotRewardTemplate_DailyLoginUI (Frame)
│  │      │   ├── UICorner
│  │      │   ├── UIStroke
│  │      │   ├── ClaimButton (TextButton)
│  │      │   ├── Icon (ImageLabel)
│  │      │   ├── Claimed (TextLabel)
│  │      │   ├── Quantity (TextLabel)
│  │      │   ├── Timer (TextLabel)
│  │      │   └── Title (TextLabel)
│  │      │
│  │      ├── PlayerRowTemplate_TopRank100 (Frame)
│  │      │   ├── UICorner
│  │      │   ├── UIListLayout
│  │      │   ├── NameValue (TextLabel)
│  │      │   ├── PointValue (TextLabel)
│  │      │   └── RankValue (TextLabel)
│  │      │
│  │      ├── PlayerRowTemplate_MatchScoreboardUI (Frame)
│  │      │   ├── Index (TextLabel)
│  │      │   ├── KillValue (TextLabel)
│  │      │   ├── LevelValue (TextLabel)
│  │      │   ├── NameValue (TextLabel)
│  │      │   ├── PointValue (TextLabel)
│  │      │   └── StateValue (TextLabel)
│  │      │
│  │      ├── SlotItemTemplate_shopUI (Frame)
│  │      │   ├── UICorner
│  │      │   ├── Info (Frame)
│  │      │   │   └── Script (TextLabel/UIStroke)
│  │      │   ├── InfoButton (ImageButton)
│  │      │   ├── BuyButton (TextButton/ImageButton)
│  │      │   ├── Icon (ImageLabel)
│  │      │   ├── Price (TextLabel, optional; price otherwise appears on BuyButton)
│  │      │   └── Title (TextLabel)
│  │      │
│  │      ├── SlotLauncherTemplate_shopUI (Frame)
│  │      │   ├── UIAspectRatioConstraint
│  │      │   ├── UICorner
│  │      │   ├── Info (Frame)
│  │      │   │   └── Script (TextLabel/UIStroke)
│  │      │   ├── InfoButton (ImageButton)
│  │      │   ├── BuyButton (TextButton/ImageButton)
│  │      │   ├── Preview (ViewportFrame)
│  │      │   │   └── Model (Model)
│  │      │   ├── Price (TextLabel, optional; price otherwise appears on BuyButton)
│  │      │   └── Title (TextLabel)
│  │      │
│  │      ├── SlotPetTemplate_shopUI (Frame)
│  │      │   ├── UICorner
│  │      │   ├── Info (Frame)
│  │      │   │   └── Script (TextLabel/UIStroke)
│  │      │   ├── InfoButton (ImageButton)
│  │      │   ├── BuyButton (TextButton/ImageButton)
│  │      │   ├── Preview (ViewportFrame)
│  │      │   │   └── Model (Model)
│  │      │   ├── Price (TextLabel, optional; price otherwise appears on BuyButton)
│  │      │   └── Title (TextLabel)
│  │      │
│  │      ├── SlotPetTemplate_shopUI (Frame)
│  │      │   ├── UIAspectRatioConstraint
│  │      │   ├── UICorner
│  │      │   ├── Info (Frame)
│  │      │   │   └── Script (TextLabel)
│  │      │   │       └── UIStroke
│  │      │   ├── InfoButton (ImageButton)
│  │      │   ├── BuyButton (TextButton)
│  │      │   ├── BuyButton (TextButton)
│  │      │   ├── Preview (ViewportFrame)
│  │      │   │   └── Model (Model)
│  │      │   └── Title (TextLabel)
│  │      │ 
│  │      ├── SlotDiamondPackTemplate_ShopUI (Frame)
│  │      │   ├── UICorner
│  │      │   ├── BuyButton (TextButton/ImageButton)
│  │      │   ├── Icon (ImageLabel)
│  │      │   ├── Description (TextLabel)
│  │      │   └── Title (TextLabel)
│  │      │
│  │      ├── LauncherWorldUI (BillboardGui)
│  │      │   ├── UIListLayout
│  │      │   ├── HpBarBackground (Frame)
│  │      │   │   ├── UICorner
│  │      │   │   ├── HPStats (TextLabel)
│  │      │   │   └── HpBarFill (Frame)
│  │      │   ├── NameLabel (TextLabel)
│  │      │   └── LevelLabel (TextLabel)
│  │      │
│  │      └─ SlotRewardTemplate_OnlineRewardUI (Frame)
│  │          ├─ UICorner
│  │          ├─ ClaimButton (TextButton)
│  │          ├─ Icon (ImageLabel)
│  │          ├─ Claimed (TextLabel)
│  │          ├─ Quantity (TextLabel)
│  │          └─ Timer (TextLabel)
│  │
│  ├─ LauncherArenaRemotes
│  │  └─ (RemoteEvents from *.model.json + freeze contracts)
│  │     ├─ ChangeTeam
│  │     ├─ MoveRequest
│  │     ├─ StartCharge
│  │     ├─ ReleaseCharge
│  │     ├─ ClientDoLaunch
│  │     ├─ RequestLaunch [aimTarget only; server derives charge/speed]
│  │     ├─ JoinArena
│  │     ├─ LeaveArena
│  │     ├─ TeleportRequest
│  │     ├─ AbilityTrigger [reserved; no active server handler]
│  │     ├─ AttributeUpgrade
│  │     ├─ ConsumeHpPotion
│  │     ├─ RequestRespawn
│  │     ├─ PurchaseRespawn
│  │     ├─ PurchaseMatchBuff
│  │     ├─ PrestigeReset
│  │     ├─ DebugSpawnFood
│  │     ├─ DebugResetLauncher
│  │     ├─ DebugLevelUp5
│  │     ├─ DebugCompleteQuest
│  │     ├─ OnlineRewardRequest
│  │     ├─ OnlineRewardUpdate
│  │     ├─ DailyLoginRequest
│  │     ├─ DailyLoginUpdate
│  │     ├─ ResetTimeOnlineReward
│  │     ├─ StateUpdate
│  │     ├─ RequestStateSnapshot
│  │     ├─ UIStateUpdate
│  │     ├─ GameplayFeedback
│  │     ├─ MatchStateUpdate
│  │     ├─ PopupMessage
│  │     ├─ SetPlayerMode
│  │     ├─ QuestUpdate
│  │     ├─ QuestClaim
│  │     ├─ QuestSkip
│  │     ├─ PurchasePet
│  │     └─ ZoneUpdate [freeze-required]
│  │
│  └─ Client  -> src/ReplicatedStorage/Client
│     ├─ Controllers
│     │  ├─ DailyLoginUIController.lua
│     │  ├─ DailyQuestUIController.lua
│     │  ├─ FloatingTextController.lua
│     │  ├─ TeamSelectionUIController.lua
│     │  └─ UIController.lua
│     └─ Services
│     │  ├─ DailyLoginLogicService.lua
│        ├─ DailyQuestLogicService.lua
│        └─ LobbyClientService.lua 
│ 
## 🟥 ServerScriptService
├─ ServerScriptService  -> src/ServerScriptService
│  ├─ Main.server.lua
│  ├─ Config
│  ├─ Tests
│  │  └─ CoreLoopTests.server.lua
│  └─ Services
│     ├─ BombService.lua
│     ├─ DailyLoginService.lua
│     ├─ OnlineRewardService.lua
│     └─ QuestService.lua
## 🟩 StarterPlayer
├─ StarterPlayer
│  └─ StarterPlayerScripts
│     ├─ CameraController.client.lua                 (Camera)
│     ├─ CollisionClientScanner.client.lua
│     ├─ LavaTextureAnimator.client.lua              (slow local LavaTexture drift)
│     ├─ FoodWorldUI.client.lua
│     ├─ InputController.client.lua                  (Active input / charge script)
│     ├─ KnockbackReplicationClient.client.lua
│     ├─ LaunchImpulseClient.client.lua
│     ├─ LauncherControlUIController.client.lua             (Resolves LauncherControlUI ScreenGui)
│     ├─ PlayerModeController.client.lua
│     ├─ SafeZoneVisualizer.client.lua
│     ├─ UIBinder.client.lua                         (UI bootstrap; event-driven rebinding)
│     └─ Components
│        ├─ AttributePanel.lua
│        ├─ BuffPanel.lua
│        ├─ ChargeBar.lua
│        ├─ CooldownDisplayComponent.lua
│        ├─ DiamondDisplay.lua
│        ├─ HealthBar.lua
│        ├─ HUD.lua
│        ├─ LeaderboardUI.lua
│        ├─ RespawnPanel.lua
│        └─ SkillButton.lua
│
## 🟨 StarterGui
├─ StarterGui  -> src/StarterGui
│  ├─ UnitTestUI (ScreenGui)
│  │  └─ RootFrame
│  │     ├─ DebugFood
│  │     ├─ DebugReset
│  │     ├─ JoinButton
│  │     ├─ LeaveButton
│  │     ├─ Plus1Minute
│  │     ├─ Plus24h (TextButton; Studio-only Daily Login virtual-clock test control)
│  │     ├─ LevelUp5
│  │     ├─ CompleteQuest
│  │     ├─ ShowStats (TextButton, optional debug control)
│  │     ├─ EndRoundButton
│  │     └─ StartSafeZoneButton
│  │
│  ├─ ConfirmationGui (ScreenGui)
│  │  └─ Root (Frame)
│  │     ├─ UICorner
│  │     ├─ Cancel (TextButton)
│  │     ├─ Confirm (TextButton)
│  │     └─ ConfirmText (TextLabel)
│  │
│  ├─ NotificationGui (ScreenGui)
│  │  └─ ToastContainer
│  │     ├─ UIListLayout
│  │     └─  Slot_1, Slot_2, Slot_3,... Slot_N (ToastTemplate Frames) -- Script Spawn in run time  (Frame)
│  │
│  ├─ TeamSelectionGui (ScreenGui; Enabled=false outside active Arena phases)
│  │  ├─ TeamPopupFrame (Frame; ScreenGui.Enabled controls open/close)
│  │  │  └─ Yellow, White, Red, Blue (TextButton)
│  │  │     ├─ UICorner
│  │  │     ├─ TeamIcon (Image)
│  │  │     ├─ PlayerCount (TextLabel)
│  │  │     └─ TeamName (TextLabel)
│  │  └─ CloseButton (TextButton)
│  │
│  │  MainHUD.Root.ToggleBtn is the external toggle for TeamSelectionGui.
│  │
│  ├─ MatchScoreboardUI (ScreenGui)
│  │  ├─ MainPanel (Frame)
│  │  │  ├─ ColumnHeader (Frame)
│  │  │  │  ├─ KillHeader (TextLabel)
│  │  │  │  ├─ LevelHeader (TextLabel)
│  │  │  │  ├─ NameHeader (TextLabel)
│  │  │  │  ├─ Index (TextLabel)
│  │  │  │  ├─ PointHeader (TextLabel)
│  │  │  │  └─ StateHeader (TextLabel)
│  │  │  ├─ PlayerList (ScrollingFrame)
│  │  │  │  └─ Slot_1, Slot_2, Slot_3,... Slot_N (PlayerRowTemplate_MatchScoreboardUI Frames) -- Script Spawn in run time  (Frame)
│  │  │  └─ CloseButton (TextButton)
│  │
│  ├─ OnlineRewardUI (ScreenGui)
│  │  └─ Root
│  │     ├─ Content (ScrollingFrame)
│  │     │  ├─ Grid (UIGridLayout)
│  │     │  └─ SlotRewardTemplate_OnlineRewardUI -- Script Spawn in run time
│  │     └─ CloseButton (TextButton)
│  │
│  ├─ DailyLoginUI (ScreenGui)
│  │  ├─ Overlay (TextButton; full-screen close surface)
│  │  └─ MainPanel (Frame)
│  │     ├─ UICorner
│  │     ├─ UIPadding
│  │     ├─ Header (Frame)
│  │     │  ├─ CloseButton (TextButton)
│  │     │  └─ Title (TextLabel)
│  │     └─ Content (Frame)
│  │        ├─ LeftGrid (Frame)
│  │        │  ├─ UIGridLayout
│  │        │  └─ Six slots cloned from SlotRewardTemplate_DailyLoginUI at runtime
│  │        └─ Day7Big (Frame; Random Pet reward)
│  │           ├─ UICorner
│  │           ├─ Day7Label (TextLabel)
│  │           ├─ Icon (ImageLabel)
│  │           ├─ Title (TextLabel)
│  │           ├─ Quantity (TextLabel)
│  │           ├─ ClaimButton (TextButton)
│  │           ├─ Claimed (TextLabel)
│  │           └─ Timer (TextLabel)
│  │
│  │
│  ├─ ShopUI (ScreenGui)
│  │  └─ Main (ImageLabel)
│  │     ├─ Buttons (Frame)
│  │     │  ├─ Launcher (ImageButton)
│  │     │  ├─ Dinamonds (ImageButton)
│  │     │  ├─ Pet (ImageButton)
│  │     │  └─ Items (ImageButton)
│  │     ├─ Dinamonds (Frame)
│  │     │  └─ ScrollingFrame (ScrollingFrame)
│  │     │     ├─ UIGridLayout
│  │     │     └─ Slot1, Slot2, Slot3, Slot4 (SlotDiamondPackTemplate_ShopUI Frames) -- Script Spawn in run time
│  │     ├─ Items (Frame)
│  │     │  └─ ScrollingFrame (ScrollingFrame)
│  │     │     ├─ UIGridLayout
│  │     │     └─ Slot1, Slot2, Slot3, Slot4 (SlotItemTemplate_shopUI Frames) -- Script Spawn in run time
│  │     ├─ Launcher (Frame)
│  │     │  └─ ScrollingFrame (ScrollingFrame)
│  │     │     ├─ UIGridLayout
│  │     │     └─ Slot1, Slot2, Slot3, Slot4 (SlotLauncherTemplate_shopUI Frames) -- Script Spawn in run time
│  │     ├─ Pet (Frame)
│  │     │  └─ ScrollingFrame (ScrollingFrame)
│  │     │     ├─ UIGridLayout
│  │     │     └─ Slot1, Slot2, Slot3, Slot4 (SlotPetTemplate_shopUI Frames) -- Script Spawn in run time
│  │     └─ Close (TextButton/ImageButton)
│  │
│  ├─ InventoryUI (ScreenGui)
│  │  ├── Root (Frame)
│  │  │   ├── Header (Frame)
│  │  │   │   └─ CloseButton (TextButton)
│  │  │   └── BodyItems (Frame)
│  │  │       ├── GridContainer (ScrollingFrame)
│  │  │       │   └─ Slot1, Slot2, Slot3, Slot4 (ItemSlotTemplate_InventoryUI Frames) -- Script Spawn in run time
│  │  │       └── RightPanel (Frame)
│  │  │           ├─ ActionButtons (Frame)
│  │  │           │   └─ UseButton (TextButton)
│  │  │           ├─ Stats (Frame)
│  │  │           │   └─ ItemStat1, ItemStat2, ItemStat3 (TextLabels)
│  │  │           ├─ Description (TextLabel, optional; resolved uniquely within RightPanel)
│  │  │           └─ SelectedName (TextLabel)
│  │  └── Overlay (Frame)
│  │
│  ├─ LauncherInventoryUI (ScreenGui)
│  │  ├─ Overlay
│  │  └─ Root (Frame)
│  │     ├─ BodyLauncher
│  │     │  ├─ CombineControls
│  │     │  │  ├─ CancelButton (TextButton)
│  │     │  │  └─ ConfirmCombineButton (TextButton)
│  │     │  ├─ Footer
│  │     │  │  └─ CapacityLabel (TextLabel)
│  │     │  ├─ GridContainer
│  │     │  │  └─ Slot1, Slot2, Slot3, Slot4 (LauncherSlotTemplate_LauncherInventoryUI Frames) -- Script Spawn in run time
│  │     │  └─ RightPanel
│  │     │     ├─ ActionButtons
│  │     │     │  ├─ CombineButton (TextButton)
│  │     │     │  ├─ EquiptButton (TextButton)
│  │     │     │  └─ SellButton (TextButton)
│  │     │     ├─ Stats
│  │     │     │  └─ Damage, HP, Range, Regeneration (TextLabels)
│  │     │     └─ SelectedName (TextLabel)
│  │     └─ CombineConfirmFrame
│  │        └─ Dialog
│  │           ├─ Actions
│  │           │  ├─ BackButton (TextButton)
│  │           │  └─ ConfirmButton (TextButton)
│  │           ├─ InputLaunchers
│  │           │  └─ InputSlot1, InputSlot2, InputSlot3 (Frames)
│  │           └─ ResultPreview
│  │              └─ OutputSlot (Frame)
│  │
│  ├─ PetInventoryUI (ScreenGui)
│  │  ├─ Overlay
│  │  └─ Root (Frame)
│  │     ├─ UICorner
│  │     └─ BodyPets
│  │        ├─ UIStroke
│  │        ├─ Footer
│  │        │  ├─ UIStroke
│  │        │  └─ CapacityLabel (TextLabel)
│  │        ├─ GridContainer
│  │        │  └─ Slot1, Slot2, Slot3, Slot4 (Frame) -- (PetSlotTemplate_PetInventoryUI Frames) -- Script Spawn in run time
│  │        └─ RightPanel
│  │           ├─ ActionButtons
│  │           │  ├─ DeleteButton (TextButton)
│  │           │  ├─ ToggleEquipButton (TextButton)
│  │           │  └─ UpgradeButton (TextButton)
│  │           ├─ Stats
│  │           │  ├─ UICorner
│  │           │  ├─ UIListLayout
│  │           │  ├─ UIPadding
│  │           │  ├─ Damage (TextLabel)
│  │           │  ├─ HP (TextLabel)
│  │           │  ├─ Level (TextLabel)
│  │           │  └─ Script (TextLabel)
│  │           └─ SelectedName (TextLabel)
│  │
│  ├─ StatsUI (ScreenGui)
│  │   └─ RootFrame
│  │     ├─ GoldLabel
│  │     ├─ ScoreLabel
│  │     ├─ TitleLabel
│  │     └─ WinsLabel
│  │
│  ├─ MainHUD (ScreenGui)
│  │  └─ Root
│  │     ├─ MatchInfo (Frame)
│  │     │  ├─ AlivePlayersLabel
│  │     │  └─ TimerLabel
│  │     ├─ ProgressPoint
│  │     │  └─ ValueText
│  │     ├─ BuffContainer
│  │     │  ├─ DamageBuff
│  │     │  │  ├─ DMGIcon
│  │     │  │  └─ ValueText
│  │     │  ├─ ExpBuff
│  │     │  │  ├─ ExpIcon
│  │     │  │  └─ ValueText
│  │     │  ├─ LuckyBuff
│  │     │  │  ├─ LuckyIcon
│  │     │  │  └─ Time
│  │     │  └─ HPRecovery
│  │     │     ├─ UISizeConstraint
│  │     │     ├─ HPIcon
│  │     │     └─ Time
│  │     ├─ HumanLauncherToggle
│  │     │  ├─ UIAspectRatioConstraint
│  │     │  ├─ UICorner
│  │     │  ├─ UIStroke
│  │     │  ├─ Background
│  │     │  │  ├─ Gradient
│  │     │  │  └─ UICorner
│  │     │  └─ Options
│  │     │     ├─ Off
│  │     │     │  ├─ Click
│  │     │     │  └─ Title
│  │     │     └─ On
│  │     │        ├─ Click
│  │     │        └─ Title
│  │     ├─ ExpProress
│  │     │  ├─ ExpValueLabel
│  │     │  ├─ LevelOnBarLabel
│  │     │  └─ ExpBar
│  │     │     ├─ ExpBarBackground (Frame)
│  │     │     └─ ExpBarFill (Frame)
│  │     ├─ MatchInfo
│  │     │  ├─ AlivePlayersLabel
│  │     │  └─ TimerLabel
│  │     ├─ QuestDaily (Frame)
│  │     │  ├─ UICorner (UICorner)
│  │     │  ├─ UIStroke (UIStroke)
│  │     │  └─ RootBody (Frame)
│  │     │     ├─ SkipTaskBtn (ImageButton)
│  │     │     ├─ ClaimRewardBtn (TextButton)
│  │     │     │  ├─ DiamondIcon (ImageLabel)
│  │     │     │  └─ DiamondCountText (TextLabel)
│  │     │     ├─ TaskDescriptionLabel (TextLabel)
│  │     │     └─ ToggleDropdown (TextButton)
│  │     │        ├─ OpenIcon (ImageLabel)
│  │     │        ├─ NotificationIcon (ImageLabel)
│  │     │        └─ ClosedIcon (ImageLabel)
│  │     ├─ LeftMenu
│  │     │  ├─ DailyButton (ImageButton)
│  │     │  ├─ InventoryButton (ImageButton)
│  │     │  ├─ OnlineRewardButton (ImageButton)
│  │     │  │  └─ InfoIcon (ImageLabel, optional ready-reward badge)
│  │     │  ├─ SoundToggleButton (TextButton)
│  │     │  │  ├─ SoundOnIcon (ImageLabel)
│  │     │  │  └─ SoundOffIcon (ImageLabel)
│  │     │  ├─ TabScore (ImageButton)
│  │     │  └─ ShopButton (ImageButton)
│  │     ├─ RankFrame
│  │     │  └─ List
│  │     │     └─ Slot1, Slot2, Slot3, Slot4, Slot5 (PlayerRowTemplate_RankFrame clones) -- Script Spawn in run time
│  │     ├─ Diamond
│  │     │  ├─ DiamondIcon (ImageLabel)
│  │     │  └─ Value (TextLabel)
│  │     ├─ ToggleBtn (ImageButton; opens TeamSelectionGui only during active Arena phases)
│  │     ├─ QuickHP (ImageButton)
│  │     │  ├─ Time (TextLabel)
│  │     │  ├─ Overlay (Frame)
│  │     │  └─ Quantity (TextLabel)
│  │     └─ Home (ImageButton)
│  │   
│  └─ LauncherControlUI (ScreenGui)
│     ├─ ChargeBar
│     │  └─ Fill
│     ├─ CancelZone
│     │  └─ IconX
│     └─ JoystickRoot
│        ├─ Base
│        │  └─ UICorner
│        ├─ CooldownOverlay
│        │  ├─ UICorner
│        │  ├─ LeftHalf
│        │  │  └─ Clip
│        │  │     └─ Fill
│        │  └─ RightHalf
│        │     └─ Clip
│        │        └─ Fill
│        ├─ Thumb
│        ├─ DirectionIndicator
│        └─ CooldownText
│
## 🟫 Workspace (Maps)
├─ Workspace -> src/Workspace
│  ├─ Camera
│  └─ Maps (Folder/Model)
│     ├─ LobbyMap (Model)
│     │  ├─ SpawnPoints
│     │  │  └─ SpawnPoint
│     │  ├─ Gate (Model)
│     │  │  └─ Gate (Part)
│     │  ├─ Launcher (Folder)
│     │  │  ├─ LauncherMaster (Model)
│     │  │  └─ LauncherInventoryGUI_Part (Part)
│     │  ├─ Pet (Folder)
│     │  │  ├─ PetMaster (Model)
│     │  │  └─ PetInventoryGUI_Part (Part)
│     │  ├─ Shop (Folder)
│     │  │  ├─ Shop (Model)
│     │  │  └─ ShopGUI_Part (Part)
│     │  └─ Rank (Folder)
│     │     └─ Table (Part)
│     │        └─ SurfaceGui (SurfaceGui)
│     │           └─ Root
│     │              └─ List
│     │                 ├─ UIGridLayout
│     │                 └─ PlayerRowTemplate_TopRank100 (Frame Clone)
│     │                    ├─ NameValue
│     │                    ├─ RankValue
│     │                    └─ PointValue
│     │
│     └─ ArenaMap (Model)
│        ├─ FoodContainer (Folder)
│        ├─ FoodSpawns (Folder)
│        │  ├─ CenterZones (Folder)
│        │  │  ├─ FoodSpawn_01
│        │  │  └─ FoodSpawn_..N
│        │  ├─ EdgeZones (Folder)
│        │  │  ├─ FoodSpawn_01
│        │  │  └─ FoodSpawn_..N
│        │  └─ MidZones (Folder)
│        │     ├─ FoodSpawn_01
│        │     └─ FoodSpawn_..N
│        │
│        ├─ SpawnPoints (Folder)
│        │  ├─ SpawnPoint_01
│        │  ├─ SpawnPoint_02
│        │  ├─ SpawnPoint_03
│        │  └─ SpawnPoint_04
│        │
│        ├─ Walls (Folder)
│        │  ├─ Wall (Part)
│        │  ├─ Wall (Part)
│        │  ├─ Wall (Part)
│        │  ├─ HighWall (Part)
│        │  └─ HighWall (Part)
│        │
│        ├─ Traps (Folder)
│        │  └─ LavaTrap (Model)
│        │     ├─ Lava_Visual
│        │     │  └─ LavaTexture (Texture)
│        │     └─ Lava_Hitbox
│        │
│        ├─ CenterCross (Model)
│        │  ├─ Cross_Horizontal (Part)
│        │  └─ Cross_Vertical (Part)
│        ├─ ContestZone_Green (Model)
│        │  ├─ Green_Top_Strip (Part)
│        │  ├─ Green_Right_Center (Part)
│        │  ├─ Green_Bottom_Strip (Part)
│        │  └─ Green_Left_Center (Part)
│        ├─ Ramp (Model)
│        └─ SimulatorCircle (Model)
│           ├── GradientCylinder (Mesh)
│           │    ├─ Decal
│           │    ├─ Decal
│           │    ├─ Decal
│           │    └─ Decal
│           └── Core (Part)
│
## 🟪 ServerStorage
├─ ServerStorage [INFERRED runtime dependency]
## ⚫ Runtime Workspace
└─ Workspace
   └─ Runtime
      └─ LauncherPawns
         └─ LauncherPawns  [INFERRED auto-created by PlayerService]


## 🔊 SoundService
├─ SoundService
│  └─ SlingArenaSoundGroup (SoundGroup, Volume=1; client-side toggle sets Volume to 0/1)

Notes:
- All production `ReplicatedStorage.LauncherArenaRemotes.*` instances are defined statically through `src/ReplicatedStorage/LauncherArenaRemotes/*.model.json`.
- Several runtime-critical map/template instances (e.g. `Workspace/Maps`, `ServerStorage/FoodTemplates`)
  are not present as files in the repo and must be created manually in Roblox Studio.

## Pet inventory progression notes

- Pet UI ownership: `PetInventoryUIController.lua` manages `StarterGui/PetInventoryUI`; `InventoryUIController.lua` manages only `StarterGui/InventoryUI` item rows. Both consume the shared `InventoryDataProvider` snapshot.
- World activation: `Workspace.Maps.LobbyMap.Pet.PetInventoryGUI_Part` opens the Pet inventory within the 10-stud proximity range.
- `LauncherArenaRemotes.DeletePet` remains the legacy Remote name and sells any owned, unequipped Pet instance (including the final copy) for 50% of its configured Shop Diamond price; equipped Pets must be Unequipped first and remain protected by server validation. Ownership removal plus Diamond credit are committed atomically.
- `PetAbilityDisplayConfig.lua` supplies localized text for the `PetInventoryUI.Root.BodyPets.RightPanel.Stats.Script` label; dynamic values are resolved from `PetProgression`.
- Pet Definitions and persisted ownership use `abilityId` as the sole identity; `modelName` selects the Pet Studio model. `Titan` uses `Octopus`, `IronBody` uses `Elephant`, and `AbsorbShield` uses `Unicorn`. `PlayerDataService` migration v3 converts version-2 Elephant `AbsorbShield` ownership to `IronBody` and version-2 Unicorn `IdleStealth` ownership to `AbsorbShield`, while preserving instance IDs, levels and equipped slots. Same-named models beneath `Assets.Equipment` remain Equipment assets, not Pet catalog identifiers.

`StarterGui/PetInventoryUI/Root/BodyPets/RightPanel/Stats/Level` is the bound pet-level display. Pet max level is 50: Base HP/Damage gain +5% of base per level through level 50 (3.45x at level 50). Existing ability values at levels 1/5/10/15/20 are preserved; levels 25/30/35/40/45/50 each add one sixth of the remaining 20% of the configured range. Upgrade cost is `50 × currentLevel × rarityMultiplier`. Titan has one pet-level `geometryMultiplier` alongside weight and knockback modifiers. Its second growth factor is deterministically derived from the current Player Level: `1 + (PlayerLevel - 1) / 99`, clamped from 1.0x at Level 1 to 2.0x at Level 100; equipping Titan late reads the current Level immediately. The product is the single `PetTitanGeometryMultiplier` used for both Launcher visual scale and Hitbox size. Presentation Attachments (Tail and Trail endpoints) scale from cached original local transforms, while physics anchors (LauncherMovementAttachment and AttachmentOrientation) remain on PhysicsRoot. Hitbox remains the collision geometry and is Massless when a dedicated PhysicsRoot is present; PlayerService hides PhysicsRoot, disables its collision/touch/query, and derives its density from the base Hitbox/PhysicsRoot volume ratio to preserve baseline AssemblyMass independently of Titan geometry while retaining Hitbox contact/query settings. Server area/proximity checks use Hitbox geometry; physics velocity and impulse operations use PhysicsRoot. The effective factor can reach 2.95x at Titan level 50 with the Player-Level growth cap. `PetAbilityDisplayConfig.Descriptions[abilityId]` stores localized player-facing ability descriptions; `PetAbilityProgressionConfig.Abilities[abilityId]` owns numeric progression targets. `PetAnimationConfig.Animations[abilityId]` and `PetPreviewConfig.Get(abilityId)` use the same canonical key. `IronBody` reduces incoming damage by 20% at level 1 up to 45% at level 50; duplicate copies add their full reduction percentages. `AbsorbShield` absorbs up to 2,000 damage per 15-second cycle at level 1; two level-1 Unicorn copies contribute 4,000 shared capacity, scaling with Pet level. LavaTrap and SafeZone ring damage bypass the shield. `IdleStealth` is retired from the active 18-Pet roster.


`ReplicatedStorage.Assets.Equipment` still contains model assets named after the former Pet/Equipment catalog (for example `PlasmaCannon`, `Medusa`, `HealthCore`, and `Shield`). These are legacy asset names, not current Pet identifiers; Pet rendering and inventory previews resolve the current `abilityId` through `PetsConfig` and load the resulting `modelName` from `ReplicatedStorage.Assets.Pets`.

## Team and retired Pet projectile notes

- Team config: `src/ReplicatedStorage/Shared/Config/TeamConfig.lua` and `LauncherTextureConfig.lua`.
- Team selection controller: `src/ReplicatedStorage/Client/Controllers/TeamSelectionUIController.lua`; it binds the Studio-authored `StarterGui.TeamSelectionGui` hierarchy documented in `ProjectTreeSpec.lua`.
- Retired Pet projectile modules `PlasmaCannon.lua` and `SlowBlaster.lua` remain removed, along with their remote, client renderer and render-budget config. Phoenix now registers `src/ServerScriptService/Services/PetAbilityService/PetAbilities/PlasmaBall.lua`; its server projectile requires `ReplicatedStorage.Assets.Prefabs.PlasmaBall` (Model with a BasePart/PrimaryPart). `SlowBall` remains unused.
- Nearby Pet visuals are client-local and range-gated by `src/ReplicatedStorage/Shared/Config/PetRenderConfig.lua`.
- `UnitTestUI.RootFrame.LevelUp5` uses the Studio-only `LauncherArenaRemotes.DebugLevelUp5` RemoteEvent.
- `UnitTestUI.RootFrame.CompleteQuest` uses the Studio-only `LauncherArenaRemotes.DebugCompleteQuest` RemoteEvent to fill the active Daily Quest progress to its target; it does not claim the reward.
- `ReplicatedStorage.Assets.Prefabs.PlasmaBall` is required again for Phoenix's current `PlasmaBall` Pet ability; the runtime clones it server-side and warns once if the Model or its BasePart is missing. `ReplicatedStorage.Assets.Prefabs.SlowBall` is still a legacy unused prefab.


## Current feature additions (2026-10-18)

- Launcher inventory sell control: `StarterGui/LauncherInventoryUI/Root/BodyLauncher/RightPanel/ActionButtons/SellButton` (Studio-authored, not generated by code; create/rename this button in Studio if missing). The UI path is recorded in `ProjectTreeSpec.UI.LauncherInventory.SellButton`.
- Added static RemoteEvent instance definition: `src/ReplicatedStorage/LauncherArenaRemotes/SellLauncher.model.json`.
- The retired PlasmaCannon/SlowBlaster remote, client visual controller and render-budget config remain removed. Phoenix now uses the separate server-authoritative `PlasmaBall` Pet ability and the restored `Assets.Prefabs.PlasmaBall` Model requirement.
- Launcher sale prices and time-limited sale value are defined in `src/ReplicatedStorage/Shared/Config/LauncherConfig.lua`; time-limited instances carry `isTemporary` and/or `expiresAt` metadata in owned Launcher data.

## Audio SFX implementation (updated 2026-10-27)

- Audio metadata lives in `src/ReplicatedStorage/Shared/Config/SoundConfig.lua`; fill `SoundId` values there after the audio choices are finalized. `Pitch` maps to Roblox `Sound.PlaybackSpeed`.
- `src/ReplicatedStorage/Shared/Utils/SoundManager.lua` creates Sound instances lazily, pools them by sound key, supports per-play overrides, and releases completed sounds and temporary 3D emitters to bounded pools.
- `src/ReplicatedStorage/Client/Controllers/SFXController.lua` owns client-local UI and gameplay feedback cues and binds current and dynamically-created GuiButtons for `SFX_UI_Click`.
- No pre-instanced `ReplicatedStorage.Assets.Sounds` hierarchy is required. The configuration table is the source of truth for the planned 21 SFX keys.


## Audio and item SFX update (2026-11-09)

- Bomb placement plays two spatial `SFX_Beep` cues; detonation plays spatial `SFX_ExplosionBomb`. The client preloads Explosion/Hurt/Reward one-shots through `SoundManager.Preload` to avoid first-play asset loading delay. Bomb is allowed to damage teammates and ignores walls; damage scales down by at most 20% across the blast radius.
- Bomb-hit Players (including Human mode) enter the shared `Knockback` movement state and receive the client-owned impulse only when Bomb damage reduces HP and the victim survives. Bomb disables active braking and locks Launcher/Human controls for the entire Knockback state. Human returns to `Human` after Knockback settles or times out. Food receives area damage only, not knockback.
- `SFX_Hurt` is driven by authoritative `DamageTaken` feedback rather than HP snapshot differences. Server-granted rewards emit `RewardReceived` feedback and play `SFX_Success`, excluding Shop purchases and Quest claims that already have their own success feedback; Daily Login and Online Reward mock claims retain their existing single UI success cue. Successful `hp_potion` consumption retains `SFX_Item_HealthPotion`, while other item use remains quiet.
- Gift Box rewards are server-rolled from `GiftBoxConfig.lua` and grant either Diamonds or an item defined in `ItemConfig.lua`. Last-hitting Legendary Food grants one Gift Box.

## Audio collision SFX update (2026-10-29)

- `CollisionClientScanner.client.lua` plays `SFX_Wall_Hit` locally when a launch spherecast detects explicitly tagged wall geometry. A contact episode plays once; the scanner rearms after 0.12 seconds without detecting a tagged Wall. No server report or validation is involved in this cosmetic cue. `CollisionClassifier.lua` resolves the closest collision tag on the hit Instance or its ancestors, with a child tag overriding a Model-level tag. Ground is skipped during spherecast scanning so it cannot hide a Wall ahead; Food, Lava, Trap, and unclassified parts remain silent. Existing server arena-boundary bounce is a separate audio path.
- `TrapService` uses exact OBB/SAT intersection between the Root and the full 3D Lava hitbox, plus a sweep expanded by the Root's projected extents (not its diagonal radius). Detection tolerance is 0.15 studs, contact-exit grace is 0.12 seconds, and scans run every 0.05 seconds. Lava only applies contact-ramp damage and no longer adds Burn/Slow flags or status VFX.
- HP-based Food collision damage uses validated `ClosingSpeed` along the collision normal, not full horizontal travel speed.


## Launcher inventory combine and rarity (2026-11-01)

- `src/ReplicatedStorage/Shared/Config/RarityConfig.lua` is the canonical mapping between Launcher star and rarity, including rarity colors and stat multipliers.
- `src/ReplicatedStorage/LauncherArenaRemotes/CombineLaunchers.model.json` declares the combine RemoteEvent. Its client payload contains three distinct owned instance IDs and an integer request ID used to correlate server feedback.
- `LauncherInventoryUI.Root.BodyLauncher.CombineControls` toggles combine selection mode. The confirmation UI uses `Root.CombineConfirmFrame.Dialog.InputLaunchers.InputSlot1..3` and `ResultPreview.OutputSlot`; each holder must be a Frame authored in Studio. Runtime code clones the existing Launcher slot template into the holders and sizes it to `UDim2.fromScale(1, 1)`; it does not create the authored holder hierarchy.
- The confirmed rarity ladder is Common → Normal → Rare → Epic → Legendary (stars 1–5) with multipliers 1.0x, 1.2x, 1.4x, 1.6x, and 1.8x. Combining costs no Diamonds or materials.
- Combine requires exactly three owned Launchers with the same definition and rarity/star. Default, equipped, temporary, and expired instances are excluded. The result advances one rarity/star and inherits the highest source level.
- Rarity scaling applies to Launcher HP, Damage, Regeneration, Armor, and ReflectDamage. It does not scale Speed, LaunchPower, LaunchSpeed, Weight, or EXP bonus; the pre-existing level-based LaunchPower progression remains independent.
- During Combine mode only groups with at least three compatible eligible instances are shown. After the first selection, `SelectedOverlay` dims other eligible groups; a selection cannot mix groups.
- `CombineCheckButton` on `LauncherSlotTemplate_LauncherInventoryUI.Root` must be an `ImageButton`. It displays `rbxassetid://91796348808787` when unchecked and `rbxassetid://128924789177125` when selected. Back before a successful combine preserves the current selection. Only after the successful server result arrives do the three InputSlot previews fly simultaneously into OutputSlot. The result preview is revealed when all flight tweens complete, and that arrival ends the animation; there is no additional grow/spin/shrink phase. Completion listeners are connected before tween playback. The success response immediately shows a toast with the new Launcher and rarity and changes modal Confirm to `Tiếp tục`. Continue remains enabled and immediately cancels remaining flight effects, closes the modal, clears the consumed selection, and returns to Combine Mode without waiting for the animation. The original BackButton is only used before successful Combine; the selection-screen Confirm button remains disabled until exactly three compatible Launchers are selected.
- Source changes have not yet been executed in Roblox Studio. Verify modal layout and the full animation before treating the feature as runtime-validated.

## FoodSpawn marker placement

- `Workspace.Maps.<Arena>.FoodSpawns` keeps the existing `CenterZones`, `MidZones`, and `EdgeZones` folders.
- Each `FoodSpawn_..N` is a manually positioned BasePart pivot marker; marker size is ignored.
- `FoodConfig.SpawnRadius = 5` defines the circular X/Z boundary around the pivot. The 10-stud bounding square is divided into nine equal 3x3 cells.
- Each cell spawns one Food selected by an independent roll against the parent zone's `ZoneWeights`; Common and HP-based Food can coexist at one marker.
- Position is randomized inside the cell and constrained to the 5-stud circular radius. When a Food Hitbox fits inside the 3.33-stud cell, the sampling range is reduced by its half X/Z extents. The same Food type and cell are retained for respawn, but position is rerolled within that cell.
- HP-based Food receives an additional 1 stud of world-space Y height. Increase or decrease `SpawnRadius` in `FoodConfig.lua` to adjust local Food density. Map authors must keep pivots clear of walls, traps and other obstructions.
