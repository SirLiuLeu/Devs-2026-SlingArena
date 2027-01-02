## Implementation update — 2027-01-02

- **Natural Launcher collision physics:** Launch applies one initial client-owned impulse. A validated Launcher-vs-Launcher contact no longer sends or applies a scripted Attacker velocity correction; the Attacker assembly continues through native physics. Server validation, per-launch physical-contact dedupe, normal closing-speed damage, per-launch damage/knockback quotas, and client-owned Defender Knockback impulse remain active. Native Player contact depends on the Studio-authored Launcher `Hitbox.CanCollide` and its `Players` collision-group assignment; `Main.server.lua` keeps `Players`-vs-`Players` collisions enabled. The obsolete `ApplySelfBounce` remote was removed from the active contract and ProjectTreeSpec.
- **Launch-speed baseline:** `PhysicsConfig.Launch.SpeedMax = 60` is the single global initial launch cap. Launcher base `LaunchSpeed` values are Normal 60, King 39, Witch 60, Drake 54, Shield 48. `SpeedMin = 20`, charge interpolation, damage energy scaling, and server validation timing tolerances are unchanged.
- **Charge momentum:** The existing `PreservedMomentumScale = 0.25` is applied once when entering Charging, not on every Heartbeat. Subsequent Charging updates only keep locomotion disabled and update aim rotation.
- **Wall fallback:** The server-side arena-coordinate boundary guard now reflects only when the assembly is still moving outward beyond the virtual boundary. It does not reverse velocity again after native wall physics has already sent the Launcher inward. Physical wall geometry remains responsible for ordinary wall contacts; the boundary guard remains as containment fallback because Studio map geometry is not source-controlled.
- **HP Food:** Food hit validation and damage remain unchanged. Unused scripted Food bounce and depenetration helpers and their dormant restitution/damping settings were removed. Food remains anchored; native contact response depends on the Studio-authored Food/Launcher collider CanCollide and collision-group settings.
- **Runtime verification:** Static source updates and regression-test changes are committed; Roblox Studio runtime testing at 30/60/120 FPS and multi-client physical-contact verification are still required.

## Implementation update — 2027-01-01

- **Collision velocity diagnostics:** `CollisionService` now logs the validated Attacker/Defender input vectors, collision normal, closing/normal/tangential speeds, solver output vectors, final Defender transfer after caps/multipliers, and response-routing eligibility. `DamagePipelineService` logs the Defender vector-to-direction/speed conversion, assembly root/mass/network owner, and forwards the existing launch ID for correlated owner-client logs.
- `LaunchImpulseClient` and `KnockbackReplicationClient` distinguish immediate writes from velocity observed after `RunService.PostSimulation`; the Defender log compares actual planar velocity delta against the requested impulse delta. These are diagnostics only: collision formulas, Knockback impulse, ownership, state transitions, and physics writers are unchanged.
- Studio runtime verification is still required to compare the paired server/owner-client logs and identify any post-simulation overwrite or replication/ownership issue.

## Implementation update — 2026-12-31

- **Launcher physics ownership:** Assemblies remain owned by their Player through movement, charge, launch and Knockback. Server ownership is not forced during Knockback. The owning client applies Knockback impulse, decay/braking and rotation; the server owns collision validation, damage, movement state and stop/timeout cleanup.
- **Launch rotation and stop lifecycle:** The owning client rotates the Launcher using its latest simulated horizontal velocity. It samples four consecutive post-physics frames at/below `PhysicsConfig.Launch.StopSpeed` and reports `ReportLaunchStopped`; the server validates `launchId` and allows the wider `StopSpeed + SpeedCeilingPadding` tolerance. The 12-second server hard timeout remains a fallback. The server no longer infers natural stop from delayed replicated velocity.
- **Launcher launch authority:** `RequestLaunch` accepts only aim direction. The server derives charge ratio from stored `chargeStartTime` and launch speed from authoritative `PlayerState.LaunchSpeed`; client-supplied speed, charge ratio, secondary direction and timestamps are rejected.
- **Flag lifecycle:** `FlagService` owns its Heartbeat and ticks active flags/DoT. The legacy `LauncherAbilityService`, no-op `BaseAbility`/Stealth/Stun/Vacuum modules and unused `AbilityConfig` were retired. `AbilityTrigger` remains reserved with no active server handler.
- **Launcher inventory:** Launcher equip continues through `LauncherInventoryService` and PlayerDataService ownership checks. The unrestricted legacy `PlayerStateService:SetLauncherType` API was removed.
- Roblox Studio runtime verification remains required for client-owned physics, collision-driven rotation, Knockback responsiveness and stop reports.

## Implementation update — 2026-12-30

- **Phoenix PlasmaBall targeting:** Phoenix autonomously selects the nearest active HP-based Food within 40 studs; owner damage attribution is no longer required for Food. A Player becomes the preferred target only after this owner deals actual Player HP damage; the target lock lasts 5 seconds and refreshes on further actual damage. A newly locked Player can retarget an already travelling projectile. Invalid/dead/friendly/out-of-range Players are not selected; targeting falls back to active HP Food. Projectile lifetime is 10 seconds, speed remains 15, Player impact remains limited to 4 studs from the target Hitbox center, and Common Food remains pass-through. All six progression milestones carry the same targeting values.
- **Pet stacking:** Stacking is ability/parameter-specific, not one blanket rule. Active lifecycle effects are keyed by owned `instanceId`: duplicate Fish each tick their own fixed regeneration; duplicate Phoenix instances own separate projectiles/target locks; duplicate Poison instances own separate Player/HP-Food DoT sequences. Fish `healingReceivedMultiplier`, `PetStatResolver` same-AbilityID stat multipliers/flat additions, `Lifesteal`, `AbsorbShield` capacity, `IronBody`, `FullForce`, `LastStand`, and `Titan` use their explicit additive/aggregate paths and existing caps. Other `DamagePipelineService:_getPetAbilityParams` values retain the max/single-value behavior unless explicitly configured to sum. Two copies therefore provide 200% only for contributions defined as additive; independent lifecycles remain separate.
- **Pet sale:** Any owned unequipped Pet instance may be sold, including the final copy of its AbilityID. An equipped Pet cannot be sold: the player must Unequip it first, and PlayerDataService:SellPet independently enforces this server-side. Sale remains 50% of configured Shop price and removes ownership + credits Diamonds in one profile mutation.
- **Pet action feedback:** Pet Upgrade/Sell/Equip/Unequip result failures now produce Toast messages. Insufficient Diamonds uses the red Error notification style. The existing shared ConfirmationUIController remains the sale confirmation path.
- **Common Food:** `FoodConfig.CommonHealPercent = 3`; each Common Food heals 3% of authoritative MaxHP via `FoodService.GetCommonFoodHealAmount`. Legacy per-color fixed `HealHP` entries are zeroed and no longer determine Common healing. `PlayerStateService:Heal` continues to apply Fish's aggregated healing-received multiplier to Common Food healing.
- **FoodWorldUI:** The client no longer computes a 20-stud proximity toggle. It enables the HP BillboardGui while active HP data exists and updates its bar; Studio-authored BillboardGui.MaxDistance controls render distance.
- **Shop UI lifecycle:** Shop button/slot connections are preserved when the same ScreenGui and product containers survive respawn. A replaced ScreenGui/container forces slot reconnection and catalog rerender. PlayerGui and ShopUI structural child lifecycle watchers cover late GUI insertion/removal.
- Static source changes are committed to the feature branch. Roblox Studio runtime, visual, multi-client, and performance verification remains required.
## Implementation update — 2026-12-22

- `PlayerService:SwitchPlayerModeInLobby` treats a mode selection as a no-op only when `ActivePlayerMode` and the live Character/Pawn both match the requested mode. A per-player server transition lock prevents repeated SetPlayerMode requests from replacing a Character/Pawn while a spawn operation yields.
- `FoodService:GetActiveHPFoodFromInstance` checks Food classification before HP and validates that `CurrentHP` is numeric. Common Food records without an HP field are excluded without a nil comparison; Phoenix attribution and `FoodId` validation are retained.
- Legacy status-effect Attachment presentation (`EffectHead` / `EffectOrigin`) is retired from the current Launcher asset contract. `StatusEffectVfx` remains as a compatibility API with no active Attachment specs. Stun/Burn gameplay flags remain in `FlagService`; Petrify retains material-only presentation.
- `PreviewRenderer` scopes its cache signature to source folder + item ID, renders clones inside a runtime `WorldModel`, and manages one local looping Idle track per ViewportFrame. Pet and Launcher Inventory/Shop previews pass their configured Idle animation IDs.
- The shared confirmation modal rejects a second request while another request is active rather than cancelling the first callback. Team selection hides its popup behind confirmation, restores it on Cancel/rejection, and blocks a second team-change request while the previous request is awaiting server feedback.
- `RoundService` emits a targeted Lobby-return countdown during the existing 15-second RoundEnd result window; `NotificationService` routes it through the existing toast ReplaceKey pipeline.
- Static source review only for this branch. Roblox Studio visual, animation asset, multi-client, and runtime test verification is still required.

# SlingArena Runtime Context

## Runtime implementation update — 2026-12-29

> **Later branch update — 2026-12-28:** This section records the current implementation for the Lobby/Arena lifecycle, Pet stacking and balance changes below; it supersedes older dated notes where they conflict.


- **Timed consumable buffs:** `EXPBoosted` and `LuckBoosted` are round-independent and survive flag resets. `DamageBoosted` and `HPBoosted` can be used only by an Arena participant during Await/EarlyGame/FinalPhase; they apply in both Human and Launcher modes, survive respawn and round-start resets, then `RoundService` removes them at RoundEnd or when an Await cycle is abandoned. HPBoosted changes preserve the player's current HP ratio.
- **3-Leaf Clover:** Each use adds 180 seconds to `LuckBoosted`; chance does not stack. While active, eligible HP Food Diamond rolls are guaranteed at 100%. Fixed Diamond rewards and non-HP-Food reward sources remain unchanged.
- **Human:** `BalanceConfig.HumanMaxHP = 5000`. Human `PlayerState.CurrentHP/MaxHP` is synchronized with the Character `Humanoid`. Enemy physical Launcher collisions now run through the normal collision-damage event and per-launch damage quota; Launcher collision effects and Pet combat effects can target Human. Poison/Pet DoT, Phoenix `PlasmaBall`, Lava, and Bomb damage can affect Human; Phoenix targeting resolves the Human Character model rather than looking only for a Launcher pawn. Safe Zone ring damage is multiplied by 0.1. Human deaths respawn after the existing 3-second delay without increasing match death count or granting kill credit.
- **HP Potion:** Inventory use is blocked client-side at full HP with the `HP full` toast. Inventory-consumed potions start the same 3-second QuickHP HUD cooldown as quick-slot use. `NextHpPotionUseTime` and item cooldown deadlines are projected from server-local `os.clock()` to shared `Workspace:GetServerTimeNow()` snapshots, so both use paths compare the same clock. The server-side inventory and cooldown authority remains in `ItemService`.
- **Duplicate Pets:** Two different owned Pet instances with the same AbilityID may occupy both equipped slots. Passive/stat contributions stack as 100% + 100%: flat additions sum, configured multipliers add their bonus over the 1.0x baseline, duplicate Lifesteal percentages add, Unicorn shield capacities sum into one 15-second owner shield, and IronBody/FullForce/LastStand/Titan contributions aggregate with existing system caps. Active effects are still keyed by Pet instanceId; duplicate Phoenix and Poison Pets run independent projectile/DoT lifecycles.
- **Pet sale:** The legacy DeletePet Remote/UI action sells any unequipped owned instance for 50% of configured Shop price, including the final owned copy of an AbilityID. Equipped instances remain protected and must be Unequipped before sale; ownership removal and Diamond credit are atomic.
- **Round transition UI:** JoinButton uses the same JoinArena path as the Lobby Gate; StartSafeZoneButton is the existing Start action and begins EarlyGame immediately during Await. Join is shown in Lobby; Home/Leave and Start are shown only to Arena participants during Await.
- **Two equipped Pets:** Both equipped slots share one owner-level follow-return state and the same start/settle thresholds, 20-stud/s travel cap, and rotation cap. The most displaced non-casting Pet starts recovery for both; the shared state ends only after both settle. Phoenix (`PlasmaBall`) participates outside Cast, but keeps the exact server-shared `PetFollowLayout` pivot during Cast so the projectile spawn origin remains aligned.


`LauncherConfig.lua` currently defines five Launcher models: `Normalduck`, `Kingduck`, `Witchduck`, `Drakeduck`, and `Shielduck`. Five is the current catalog size, not a fixed limit for future additions; runtime lookup should use `LauncherConfig.GetAllIds()`/`GetById()` rather than assume a permanent count.

# Client → Server (Actions)

| RemoteName | Direction | OwnerService | PayloadSchema | Description |
|---|---|---|---|---|
| MoveRequest | C->S | LauncherService | `{ direction: Vector3 }` | Continuous movement intent input from client. |
| StartCharge | C->S | LauncherService | `{ aimTarget: Vector3 }` | Begin charge sequence for launcher launch. |
| ReleaseCharge | C->S | LauncherService | `{ aimTarget: Vector3 }` | Release charged launcher launch. |
| RequestLaunch | C->S | LauncherService | `{ aimTarget: Vector3 }` | Release the active server-tracked charge; charge ratio and speed are server-derived. |
| JoinArena | C->S | RoundService | `{}` | Player requests arena participation. |
| LeaveArena | C->S | RoundService | `{}` | Player exits arena participation. |
| TeleportRequest | C->S | MapService | `{ mapName: string, spawnName: string }` | Legacy debug contract; current `MapService:RequestTeleport` is a stub and does not teleport players. Do not expose as a production feature. |
| AbilityTrigger | C->S | Reserved (no active server owner) | `{ abilityId: string }` | Reserved for a future server-authoritative ability owner; current requests do not trigger gameplay actions. |
| EquipPet | C->S | PetService | `{ instanceId: string, slot?: number|string }` | Equip an owned Pet instance; the server validates ownership and slot selection. |
| DeletePet | C->S | PetService | `{ instanceId: string }` | Legacy Remote name for selling an owned, unequipped Pet instance (including the final copy); equipped instances are rejected server-side. The server atomically removes ownership and credits 50% of configured Shop Diamond price. |
| UnequipPet | C->S | PetService | `{ slot: number|string }` | Unequip the Pet occupying the requested slot. |
| UpgradePet | C->S | PetService | `{ instanceId: string, expectedLevel: number }` | Server-authoritative Pet upgrade; the server verifies the expected level and commits the cost/result. |
| EquipLauncher | C->S | LauncherInventoryService | `{ instanceId: string }` | Equip an owned Launcher instance by instance ID. |
| UnequipLauncher | C->S | LauncherInventoryService | `{}` | Clear the selected Launcher equip state, subject to server validation. |
| ChangeTeam | C->S | TeamService | `{ teamId: string }` | Request a team change; server validates team ID, capacity, round state and cooldown. |
| AttributeUpgrade | C->S | PlayerStateService | `{ attributeName: string }` | Spend attribute point on selected stat. |
| ConsumeHpPotion | C->S | PlayerStateService | `{}` | Legacy-compatible HP potion consume request. |
| RequestRespawn | C->S | MonetizationService | `{ mode: "Free" }` | Request free respawn flow. |
| PurchaseRespawn | C->S | MonetizationService | `{}` | Purchase paid respawn with diamonds. |
| PurchaseMatchBuff | C->S | MonetizationService | `{}` | Purchase in-match buff with diamonds. |
| PrestigeReset | C->S | MonetizationService | `{}` | Prestige reset request. |
| DebugSpawnFood | C->S | MapService | `{ mapName: string }` | Studio/debug contract only; the current `MapService:DebugSpawnFood` method is a stub. |
| DebugResetLauncher | C->S | PlayerService | `{}` | Studio-only debug reset; server ignores requests outside Studio. |
| DebugLevelUp5 | C->S | GrowthService | `{}` | Studio-only test hook; server ignores requests outside Studio. |
| DebugCompleteQuest | C->S | QuestService | `{}` | Studio-only test hook; server completes the current active Daily Quest metric target without claiming its reward. |
| StartSafeZone | C->S | RoundService | `{}` | Legacy Start button contract; during Await, an Arena participant can request immediate EarlyGame start. |
| Plus1Minute | C->S | RoundService | `{}` | Studio-only round-time test hook; server ignores requests outside Studio. |
| EndRound | C->S | RoundService | `{}` | Studio-only round-end test hook; server ignores requests outside Studio. |
| SellLauncher | C->S | LauncherInventoryService | `{ instanceId: string }` | Sells an eligible owned Launcher instance; the server decides eligibility and payout. |
| CombineLaunchers | C->S | LauncherInventoryService | `{ instanceIds: [string, string, string], requestId: integer }` | Combines three compatible owned Launcher instances; server validates ownership/eligibility and echoes the request ID in GameplayFeedback. |
| QuestClaim | C->S | QuestService | assignmentId: string | Claims the current active Daily Quest task; server validates readiness and atomically grants that task's Step reward once. |
| QuestSkip | C->S | QuestService | assignmentId: string | Requests skipping the current task; server starts the 90-second cooldown and issues a different task for the same Step/subtask index. |
| DailyLoginRequest | C->S | DailyLoginService | Snapshot or Claim with Day/CycleId; Studio-only DebugAdvance24h | Requests an authoritative Daily Login snapshot/claim; Server validates day, cycle and UTC+7 day key. Plus24h changes only the Studio virtual clock. |

# Server → Client (Sync / Feedback)

| RemoteName | Direction | OwnerService | PayloadSchema | Description |
|---|---|---|---|---|
| RequestStateSnapshot | C->S | PlayerStateService | `{}` | Client startup handshake; asks the server to resend the current PlayerState after the client has connected its StateUpdate listener. Rate-limited per player. |
| StateUpdate | S->C | PlayerStateService | `{ userId: number, mapName: string, arenaStatus: string, roundParticipationState: string, level: number, exp: number, progressionRoundId: number?, maxHP: number, currentHP: number, movementState: string, cooldownEndTime: number, ... }` | Authoritative per-player state snapshot; Player Level/EXP belong to one RoundId and reset after results or when an empty Arena abandons the round. |
| MatchStateUpdate | S->C | RoundService | `{ state: string, roundId: number }` | Round phase synchronization. |
| UIStateUpdate | S->C | RoundService | `{ state: string, arenaStatus: string, alivePlayers: number, playerCount: number, mapName: string, timeLeft: number, countdownTimer: number }` | Aggregated round/UI status payload. |
| GameplayFeedback | S->C | DamagePipelineService | `{ eventType: string, payload: { [string]: any } }` | Combat/damage feedback (damage dealt, impact, level-up, etc.). |
| PopupMessage | S->C | TrapService | `{ type: string, text: string }` | Contextual popup notification (trap or gameplay warnings). |
| ZoneUpdate | S->C | SafeZoneService | `{ phase: string, radius: number, center: Vector3, dpsPercent: number, nextShrinkAt?: number }` | Safe-zone visual and damage sync (freeze-required). |
| QuestUpdate | S->C | QuestService | Snapshot containing DailyQuest, Weekly, ServerNow and optional action results | Authoritative Daily Quest chain snapshot and action results. |
| DailyLoginUpdate | S->C | DailyLoginService | `{ Snapshot: { CycleId, CurrentDay, ServerNow, NextResetAt, entries }, Result? }` | Authoritative Daily Login days, selected bundles, UTC+7 reset timestamp, and claim/debug result. |

# Controllers (Current)

| Controller | Responsibility | Category |
|---|---|---|
| `InputController.client.lua` | Captures keyboard/touch movement input, right-mouse hold state, computes camera-relative movement direction, and sends `MoveRequest` with aim target. | Input |
| `CameraController.client.lua` | Keeps the local camera in `Custom` mode and sets camera subject to the local pawn root when available. | Input |
| `LauncherUIController.client.lua` | Runs launcher joystick/charge/cooldown HUD behavior and sends `StartCharge` / `ReleaseCharge` remotes from UI input. | UI |
| `UIController.lua` | Composes and starts feature UI controllers, wires top-level hub toggles, and routes snapshot updates into UI. | UI |
| `InventoryUIController.lua` | Renders the Items-only `StarterGui.InventoryUI`, item selection, quantity/details, and Use action. | UI |
| `PetInventoryUIController.lua` | Owns `StarterGui.PetInventoryUI`, Pet slots/previews, Equip/Unequip, delete confirmation, upgrade preview, and Pet stat/ability descriptions. | UI |
| `ShopUIController.lua` | Renders Items, Launchers, Pets, and Diamond Packs; binds per-slot Info panels, Launcher/Pet ViewportFrame previews, and shop purchase actions from catalog snapshots. | UI |
| `OnlineRewardUIController.lua` | Renders online reward slots/timers and reward-claim UI states from logic snapshots. | UI |
| `DailyLoginUIController.lua` | Renders six server-selected single-reward bundles plus the Day 7 Random Pet reward; claim state and countdown come from DailyLoginUpdate snapshots. | UI |
| `DailyQuestUIController.lua` | Binds MainHUD.Root.QuestDaily, renders one active task/cooldown/claim state, confirms Skip, and toggles the left-extending RootBody. | UI |
| `MovementController.server.lua` | Receives `MoveRequest` from clients, applies pawn linear velocity, and updates facing rotation toward movement direction. | Network |

# Config Data (`ReplicatedStorage/Shared/Config`)


| Config file | Data it contains | Known users |
|---|---|---|
| `BalanceConfig.lua` | Core balance constants for combat, collisions, growth, launch, respawn, food, economy, and nearby teammate EXP sharing. | `LauncherService`, `GrowthService`, `PlayerStateService`, `CollisionService`, `DamagePipelineService`, `FoodService`, `LevelConfig` |
| `ConfirmationTextConfig.lua` | Shared confirmation and team-feedback messages, with `vi`/`en` lookup and placeholder substitution. | `TeamSelectionUIController`, `UIController`, `LauncherInventoryUIController` |
| `DailyLoginConfig.lua` | Twenty tiered single-reward bundles (each Diamonds OR one Item type), six bundle selections per cycle, and Day 7 Pet rarity weights (Rare 65%, Epic 30%, Legendary 5%). | `DailyLoginService` |
| `DebugConfig.lua` | Debug and diagnostic feature flags. | client and server diagnostics |
| `FloatingTextConfig.lua` | Shared styles for floating Damage, Heal, Absorbed and EXP text. | `PlayerService`, `FloatingTextController` |
| `GiftBoxConfig.lua` | Weighted Gift Box reward pool; all item entries are validated against `ItemConfig` and weights total 100. | `ItemService` |
| `GameConfig.lua` | Runtime flag durations, stacking/tick behavior and status-effect visual configuration. | `FlagService`, `PlayerStateService` |
| `ItemConfig.lua` | Item catalog and shared item metadata, Shop script text, and Diamond prices for x1/x10 purchases. Bomb tuning includes blast radius, max damage falloff, knockback, and beep interval; `gift_box` is a consumable. | `InventoryUIController`, `InventoryDataProvider`, `RewardRoller`, `MockData`, `ItemService`, `BombService` |
| `LevelConfig.lua` | Level progression settings and `RequiredExp` formula (via `BalanceConfig`). | `PlayerStateService`, `UIController` |
| `PetAbilityProgressionConfig.lua` | Numeric ability parameters keyed by AbilityID at levels 1/5/10/15/20 and interpolated extension milestones 25/30/35/40/45/50. Player-facing text is owned by `PetAbilityDisplayConfig.lua`. | `PetProgression`, `PetDisplayFormatter` |
| `PetAbilityDisplayConfig.lua` | Localized descriptions keyed by canonical Pet `abilityId`; does not own gameplay tuning. | `PetDisplayFormatter`, `PetInventoryUIController` |
| `PetPreviewConfig.lua` | Per-AbilityID viewport camera `Rotation` and `Offset`, accessed through `Get(abilityId)`. | `PetInventoryUIController`, `ShopUIController`, `PreviewRenderer` |
| `PetAnimationConfig.lua` | Per-AbilityID Idle, Run, Cast, and Dance animation asset IDs; blank IDs disable tracks until configured. Cast is used by Unicorn (AbsorbShield), Phoenix (PlasmaBall), and Snake (Poison). | `ClientPetController` |
| `PurchasePetConfig.lua` | Server-owned development Diamond prices for all Pet definitions available in Shop. | `ShopService`, `MockData` |
| `PetRenderConfig.lua` | Client-side nearby Pet render distance, range-check interval, exit hysteresis, shared follow distance/height/slot spacing, and the 5-stud Cast lift height. | `ClientPetController`, `PetFollowLayout.lua` |
| `LauncherPreviewConfig.lua` | Per-Launcher viewport camera `Rotation`, `Offset`, and preview `Scale`, accessed through `Get(launcherId)`. | `LauncherInventoryUIController`, `PreviewRenderer` |
| `PetRarityStatsConfig.lua` | Base HP and damage values by pet rarity. | `PetProgression`, pet UI |
| `PetsConfig.lua` | Pet catalog keyed only by `abilityId`; `modelName` selects the visual model. `abilityId` is the single canonical Pet identity used by ownership, progression, UI, Shop and runtime dispatch. | `PetService`, `PetProgression`, `PetInventoryUIController`, `ClientPetController` |
| `PetsUpgradeConfig.lua` | Pet levels 1–50, linear `50 × currentLevel × rarityMultiplier` upgrade cost, +5% base HP/Damage per level through 20 and +3% per level from 21–50, plus ability milestone predicates. | `PetService`, `PetProgression`, `PetDisplayFormatter` |
| `LauncherAnimationIds.lua` | Per-Launcher idle, move, launch, and knockback animation asset IDs. Blank values intentionally leave the track disabled until configured. | `PlayerService/AnimationController` |
| `LauncherConfig.lua` | Current five Duck Launcher definitions (`Normalduck`, `Kingduck`, `Witchduck`, `Drakeduck`, `Shielduck`), default ID, combat stats, weight, reflect damage, and lookup helpers. Future catalog size is not fixed. | `PlayerStateService`, `LauncherStatResolver`, launcher inventory/shop and mock data |
| `RarityConfig.lua` | Launcher rarity/star tiers (Common → Normal → Rare → Epic → Legendary), star lookup, next-tier lookup, display colors, and per-tier stat multipliers. | `PlayerDataService`, `InventoryDataProvider`, `LauncherStatResolver`, `LauncherInventoryUIController` |
| `TrapConfig.lua` | Lava exact oriented-box overlap and swept-path contact scan (0.05s), 0.15-stud detection tolerance, 0.12s contact-exit grace, and 0.3s damage ramp (100 per stack, capped at 2,000 per tick). Lava is damage-only: no Burn, Slow, popup, or contact VFX. | `TrapService` |
| `PhysicsConfig.lua` | Centralized movement, launch, collision and physics thresholds. | `LauncherService`, `CollisionService`, `DamagePipelineService` |
| `SafeZoneConfig.lua` | Safe Zone radius, shrink, relocation and replicated attribute names. | `SafeZoneService`, `SafeZoneVisualizer.client.lua` |
| `TeamConfig.lua` | Team IDs, colors, capacity, change cooldown and Rage timing. | `TeamService`, team selection UI, `RoundService` |
| `LauncherTextureConfig.lua` | Team/Rage texture IDs for equipped Launcher visuals. | `PlayerService` |
| `SoundConfig.lua` | SFX keys and playback settings. HP potion consumption uses `SFX_Item_HealthPotion`; `CollisionClientScanner` plays spatial `SFX_Wall_Hit` locally once per continuous contact with `Collision_Wall`-tagged geometry, without server validation; Ground, Food, Lava, Trap, and unclassified parts are excluded. | `SoundManager`, `SFXController`, `CollisionClientScanner` |
| `QuestConfig.lua` | Ten Daily Quest steps (24 sequentially claimed tasks), per-step task counts/rewards, 80/20 Food/gameplay selection, player actual-HP-damage targets, 90-second skip cooldown, and UTC+7 reset. | `QuestService`, `DailyQuestUIController` |
| `RoundRewardConfig.lua` | Awaits countdown duration, solo FinalPhase threshold, and server-side GiftBox placement formula. | `RoundService`, `ProgressPointService` |
| `RankConfig.lua` | Rank/leaderboard progression settings. | leaderboard/progression services |

## Daily Login system update (2026-11-13)

- `DailyLoginService` owns the server-authoritative 7-day claim cycle and resets the claim calendar at 00:00 UTC+7 (the same reset offset as Daily Quest). Missing a calendar day does not erase the player's current reward day; the player still needs one successful claim for each of the seven days.
- Days 1–6 use six BundleIds selected from `DailyLoginConfig` and stored in `DailyLoginState`. Each bundle is exactly one reward kind: either Diamonds or one ItemId with a quantity. Day 1–2 use Basic, Day 3–4 Medium, and Day 5–6 Premium pools. The six selections are not rerolled on reconnect.
- Day 7 rolls one Pet on the server: Rare 65%, Epic 30%, Legendary 5%; a Pet within the chosen rarity is selected uniformly. Duplicate Pets are currently allowed.
- `PlayerDataService:CommitDailyLoginClaim` verifies CycleId, CurrentDay, and LastClaimDayKey while applying the reward and next-day/cycle state in the same profile mutation. Item/Diamond/Pet snapshots are refreshed after the commit.
- `UnitTestUI.RootFrame.Plus24h` sends `DebugAdvance24h`; only Studio servers accept it. The server advances a session-local virtual clock by 86,400 seconds and does not modify the machine/server clock. It is intended to test the seven claims and Day 7 → next-cycle Day 1 transition.
- Persistence caveat: `PlayerDataService` still uses the in-memory `MockProvider`. DailyLoginState and claim handling are wired into the profile schema, but durable cross-server/restart persistence is not available until a durable provider is introduced.

## Pet Inventory progression UI

- Pet UI is now owned by `PetInventoryUIController` and binds `StarterGui/PetInventoryUI/Root/BodyPets`; `ProjectTreeSpec.UI.PetInventory` is the canonical path group. `InventoryUIController` is Items-only and must not resolve or mutate Pet UI.
- `PetInventoryUIController` opens from `Workspace/Maps/LobbyMap/Pet/PetInventoryGUI_Part` through `WorldProximityUIController`; the range is 10 studs and leaving the range closes the Pet screen.
- Pet slots are cloned from `ReplicatedStorage/Assets/UI/PetSlotTemplate_PetInventoryUI`. Pet ownership/equip snapshots still come from the shared `InventoryDataProvider` and server `StateUpdate`; the Pet UI does not keep a second local inventory.
- `PetDisplayFormatter.Format(definition, level, previewNextLevel, languageCode)` returns `LevelText`, `HPText`, `DamageText`, and `ScriptText`. `PetAbilityDisplayConfig.Descriptions` is the single source for localized Pet ability text, while numeric values are resolved from `PetProgression` and `PetAbilityProgressionConfig`.
- Persisted `OwnedPets[*].abilityId` is the only canonical Pet identity. Migration v3 maps legacy Pet `definitionId` values through `PetsConfig.LegacyPetDefinitionIdAliases`, clears obsolete `definitionId`/`effectId` fields, and preserves instance IDs, levels, rarity and equipped slots. It maps version-2 `AbsorbShield` ownership to `IronBody` (Elephant) and version-2 `IdleStealth` ownership to `AbsorbShield` (Unicorn); legacy `Shield` and `ShadowCloak` definition IDs follow the same model mapping. Aliases apply only during versioned migration; current `Poison` remains Snake and legacy `definitionId = "Poison"` maps to `Lifesteal`. `Titan` uses the `Octopus` model.
- Pet level caps at 50. Base HP and Damage gain +5% per upgrade level through level 20, then +3% per level from 21 to 50. Most ability parameters retain their configured milestones; Titan weight, geometry, and knockback parameters include the extended milestones through level 50. Upgrade price is `50 × currentLevel × rarityMultiplier`, with the existing rarity multipliers retained.
- The first Upgrade click previews base-stat changes; the second click sends `UpgradePet(instanceId, expectedLevel)`. The button stays pending until `PetUpgradeResult` or the authoritative level update arrives. Selling any owned Pet requires confirmation and sends the legacy `DeletePet(instanceId)` Remote; the final AbilityID copy may be sold, but the Pet must be Unequipped first. The server rejects equipped instances and credits 50% of configured Shop price.

> **History note:** Entries below are dated implementation history, not a current-state inventory. Later notes and the current source supersede older Equipment-era descriptions; current gameplay ownership is Pets + Launcher Inventory.

## Recent implementation update (2026-08-21)

- The legacy `EquipmentSlot1..3` attachment contract is retired from the active Launcher pawn. Do not add these attachments back; equipped Pet visuals are client-rendered by `ClientPetController` relative to `PhysicsRoot.LauncherMovementAttachment`.
- The legacy Equipment/Launcher ability-trigger execution path is retired; `AbilityTrigger` remains reserved with no active server handler until a dedicated owner is implemented.
- `RoundService` sends an immediate targeted `UIStateUpdate` snapshot to each joining client; Shop UI re-resolves and safely rebinds after `CharacterAdded`.
- Debug lifecycle traces in the Equipment services are reduced/commented with `-- [DEBUG_TRACE]`.

## Equipment foundation reliability update (2026-08-26)

- `EquipmentEffectService` resolves its sibling `EquipmentEffects` folder through `script.Parent`, matching the Rojo hierarchy used by `Main.server.lua`.
- `MockData.MOCK_SCHEMA_DEFAULTS` is the shared fresh-player schema used by `MockProvider`; seeded `PlayerProfiles` remain opt-in fixtures, while new players start with empty equipment slots.
- `EquipmentFoundationTests` records individual failures, completes the suite, and then raises one aggregate failure so CI remains unambiguous.
- `PlayerDataService:_ensureEquipmentData` rebuilds equipped slots in deterministic numeric/legacy-key precedence order instead of mutating the table during `pairs()` iteration.

## Combat equipment investigation update (2026-08-24)

- Server-side `[EQUIPMENT_ATTACK_TRACE]` prints are intentionally enabled across collision validation, `CollisionPlayerHit`, equipment dispatch, Medusa/ThunderHammer/GhostFlame effect handlers, flag application, and the damage pipeline. These traces identify equipment activation/validation, hook dispatch, effect calculations, and early exits while diagnosing collision equipment effects.

## Launcher inventory viewport migration update (2026-09-10)

- `LauncherInventoryUIController` renders the Studio-authored `LauncherSlotTemplate_LauncherInventoryUI.Root.EquipmentPreview` `ViewportFrame` through `PreviewRenderer`, using models from `ReplicatedStorage.Assets.Launchers`.
- Generated launcher slots store `CurrentRenderedId`; the renderer only recreates a viewport preview when that launcher id changes. Snapshot refreshes while the panel is disabled are cached and rendered when it becomes visible.
- Controller destruction disconnects slot events and destroys every slot retained in `_slotMap`, releasing each cloned preview model and camera.


## Team/Rage, knockback, preview, and reflect update (2026-10-16)

- `TeamService` assigns active round participants to four balanced teams (`White`, `Yellow`, `Blue`, `Red`), syncs canonical `PlayerState.TeamId` with Roblox `Player.Team`, enforces 10 players per team, and accepts team changes with a 30-second successful-change cooldown.
- `RoundService` activates Rage/FFA at 480 elapsed round seconds independently of the Safe Zone's transition to `FinalPhase`; the `UIStateUpdate` payload exposes `RageActive`. Team identity remains in player state while friendly-fire checks are disabled during Rage.
- `DamagePipelineService` owns the friendly-damage query and rejects same-team direct and player-sourced DoT damage. `CollisionService` uses that query before emitting knockback, so a teammate collision is blocked before physical knockback/effect dispatch.
- `LauncherConfig` already resolves each Launcher `weight` to `PlayerState.Weight`; collision knockback now applies the attacker/defender weight ratio, capped at 1.4, and a global velocity cap.
- `LauncherPreviewConfig` and `PetPreviewConfig` expose per-model `Scale` (default 1). `PreviewRenderer` adjusts preview camera distance from this value instead of changing runtime model size.
- `PetStatResolver` now includes equipped pet `statModifiers.Add.reflectDamage` in the derived reflect stat, clamped to 50%. The damage pipeline also processes attacker death if reflected damage is lethal.
- `TeamConfig` and `LauncherTextureConfig` define four teams, a 10-player cap, and shared texture slots for White/Yellow/Blue/Red/Rage. `TeamSelectionUIController` binds the Studio-authored `StarterGui.TeamSelectionGui` and sends validated `ChangeTeam` requests; texture IDs are configured and still need visual verification in Studio.
- `PlayerService` applies configured team/Rage textures to each equipped Launcher model and applies team colors to world HP bars. Rage switches Roblox team membership to neutral while preserving `PlayerState.TeamId` for scoreboard/history.
- `LauncherConfig.control`, `maxShootRange`, `PlayerState.LaunchRange`, and the unused Range stat were removed. The Launcher inventory reuses its existing Range label to display Weight.
- Titan (AbilityID `Titan`, model `Octopus`) scales weight and one shared visual/Hitbox geometry multiplier with Pet level, and modifies outgoing/incoming knockback separately. Player-Level growth is deterministic from the current round Level: 1.0x at Player Level 1, increasing linearly to 2.0x at Player Level 100. Equipping Titan late immediately uses the current Level; round progression reset returns this factor to 1.0x. The pet-level geometry factor is multiplied by this Player-Level factor; the result drives both visual and Hitbox scale.
- The retired PlasmaCannon/SlowBlaster projectile pipeline remains removed (no legacy remote, client renderer, or render-budget config). Phoenix now uses a separate server-authoritative `PlasmaBall` Pet ability. `Assets.Prefabs.PlasmaBall` is required at runtime; `SlowBall` remains unused.
- Current Pets do not define click-triggered active skills. The SkillButton no longer selects a Pet through `activeAbilityId`; Pet behavior is driven by its canonical AbilityID through stat resolution or lifecycle modules.


## Implementation update (2026-10-17)

- Team selection uses the shared ConfirmationUIController and ConfirmationTextConfig; the confirmation copy supports Vietnamese/English. Team counts use the replicated Player.TeamId attribute, full teams flash red twice, and ToggleBtn shows the current team name/color when it is a TextButton.
- PlayerService:_applyTeamTexture intentionally inspects only direct children of the equipped Launcher model (GetChildren()), per the agreed asset requirement. Texture changes on nested descendants are not applied.
- The canonical AbilityID `Titan` uses `Titan.lua` and the `Octopus` visual model. All Pet catalog, inventory and runtime lookup code uses AbilityID; old Pet IDs are retained only in the versioned migration alias table.
- PlayerStateService:SyncPetFromData replicates equipped Pet IDs as Player attributes. ClientPetController creates local Pet visuals only for players within PetRenderConfig.NearbyRenderDistance and destroys remote visuals when they move out of range.
- UnitTestUI.RootFrame.LevelUp5 is wired through ProjectTreeSpec, LobbyClientService, and a Studio-only DebugLevelUp5 RemoteEvent; the server grants up to five levels and fires the normal LevelUp events.
- UnitTestUI.RootFrame.CompleteQuest is wired through UIController and DailyQuestLogicService to the Studio-only DebugCompleteQuest RemoteEvent; QuestService completes only the server-selected active task metric, then sends a normal QuestUpdate snapshot. Reward claiming remains a separate player action.
- Runtime status: these source changes have not yet been executed in Roblox Studio. Verify the Team GUI/Teams instances, Launcher textures, the required `Assets.Prefabs.PlasmaBall` Model hierarchy/PrimaryPart/VFX, level-up growth, Phoenix Player/HP Food targeting and impacts, and two/multi-client nearby-Pet behavior. `SlowBall` is no longer required.


## Implementation update (2026-10-18)

- Launcher inventory uses the Studio-authored `LauncherInventoryUI.Root.BodyLauncher.RightPanel.ActionButtons.EquiptButton` and `SellButton`. Any owned, unexpired Launcher can be sold regardless of duplicate status; the default and currently equipped instances remain protected. Permanent sale prices in `LauncherConfig`: Normalduck 1, Kingduck 2, Witchduck 2, Drakeduck 3, Shielduck 3 Diamonds. Time-limited Launcher sale price is fixed at 5 Diamonds. The server remains authoritative for eligibility/pricing and removes the instance + grants Diamonds in one PlayerData mutation.
- Launcher Equip writes the selected owned instance to `EquippedLauncherInstanceId`, synchronizes runtime state/stats, and refreshes the live Launcher model in the same server request when a Launcher pawn exists. A Human-mode player retains the equipped selection; the visual is applied when a Launcher pawn is spawned. The client consumes `LauncherEquipResult` and `LauncherSellResult` feedback and displays localized success/failure toasts.
- Team-change rejection logs are detailed for `InvalidRequest`, `InvalidTeam`, `Cooldown`, and `RageActive`; remaining rejection reasons use compact logs. `ChangeTeam` validates payload shape separately from known team IDs so unknown string IDs are classified as `InvalidTeam`.
- The former Pet projectile visual pipeline is retired; it is not part of the current Pet runtime. Nearby Pet model rendering remains client-local and is governed separately by `PetRenderConfig`.
- Runtime validation is still required in Roblox Studio, including SellButton UI presence, timed Launcher lifecycle, multi-client projectile visibility/hit accuracy, team rejection logs, and Titan scaling/log frequency.

## Launcher inventory, team diagnostics, and food placement update (2026-10-19)
- `Main.server.lua:runServicePhase` runs each service phase once and warns instead of throwing a second invocation or crashing bootstrap on a phase error. This avoids duplicate RemoteEvent listeners and conflicting action feedback.
- Launcher sale no longer requires permanent duplicates. Client checks protect the default/equipped/expired items and positive sale price; server independently verifies ownership, protects the default/equipped instances and expired timed items, and computes the authoritative payout.
- Launcher Inventory logs every button request, client-side eligibility block, confirmation result, remote request, server result, and missing-feedback timeout. Sell is allowed for eligible owned permanent or temporary Launchers regardless of duplicate status; the default, currently equipped, and expired instances remain protected. The server remains authoritative for ownership, expiry, and payout.
- Team switching prints the exact source and target team used to build the confirmation message, logs Confirm/Cancel, and keeps the request target captured in the callback. ConfirmationUIController binds Confirm/Cancel once, hides both the root and ScreenGui after either action, and warns with authored paths when the GUI, text, Confirm, or Cancel controls are missing.
- Food placement rejects candidate positions inside `FoodConfig.MinPlayerSpawnClearance` plus the food/player hitbox radii for alive non-Lobby players. Food models are positioned before being parented into `FoodContainer`; blocked batches retry after 2 seconds up to 3 times, with pending retries invalidated when map food is cleared.
- Validation note: changes were reviewed statically against the source. Live Roblox Studio/multi-client runtime tests have not been run in this implementation pass.


## Movement VFX and Pet attachment update (2026-10-24)

- `PhysicsRoot.TailAttachment.RocketLaunchParticle`, `MotionTrail1`, and `MotionTrail2` default to disabled. They are enabled only while the Launcher is `Moving`, `Charging`, or `Launching`, and disabled in `Idle`, `Knockback`, and other states.
- Equipped Pet visuals remain client-rendered and now follow from `PhysicsRoot.LauncherMovementAttachment` when present. Legacy `EquipmentSlot1..3` attachments are stripped from the server's Launcher template clone and must not be restored to the current asset tree.


## Audio SFX system (updated 2026-10-27)

- Sound keys and default settings are declared in `src/ReplicatedStorage/Shared/Config/SoundConfig.lua`; `SoundId` intentionally starts empty so IDs can be filled after implementation. Configuration includes Volume, Pitch (mapped to PlaybackSpeed), 3D roll-off distances, emitter size, loop flags, pool limits, and per-key concurrency limits.
- `src/ReplicatedStorage/Shared/Utils/SoundManager.lua` lazily creates Sound instances, reuses pooled instances, supports Play/PlayAt/PlayOn/PlayLoop/StopLoop and per-call overrides, and returns completed sounds and temporary 3D emitters to bounded pools.
- `src/ReplicatedStorage/Client/Controllers/SFXController.lua` plays client-local click/success/hurt/death/kill/level-up/round-start/victory cues and binds existing or future GuiButtons for click SFX.
- Server-side spatial cues are triggered from authoritative gameplay resolution points. Do not play success audio when a request is merely sent; wait for server success feedback.
- The planned sound set is the 21 keys in SoundConfig. Unlisted statuses (including Slow and Petrify) remain silent. Populate SoundId values before runtime audio QA.


## Collision camera shake and sound toggle (2026-10-27)

- A validated player collision sends `GameplayFeedback.EventType = "CollisionCameraShake"` only to the defender. `CameraController.client.lua` applies a short local camera offset after the default camera update; `PhysicsConfig.CameraShake` tunes impact-speed scaling, normal-angle scaling, duration, and amplitude. The attacker does not receive this feedback.
- `MainHUD.Root.LeftMenu.SoundToggleButton` toggles client-side sound. `SoundOnIcon` is visible when enabled; `SoundOffIcon` is visible when muted. The TextButton background and text are transparent so the icon images provide the visual state.
- Managed audio routes through `SoundService.SlingArenaSoundGroup`; the toggle changes that group locally, so it does not mute audio for other players. The group is declared in `default.project.json` for consistent server/client identity.
- Legacy `SettingButton` / `SettingsUI` path resolution and panel-opening logic are retired; no Settings panel is required by the current HUD.


## Audio and item SFX update (2026-11-09)

- Bomb placement plays two spatial `SFX_Beep` cues; detonation plays spatial `SFX_ExplosionBomb`. The client preloads Explosion/Hurt/Reward one-shots through `SoundManager.Preload` to avoid first-play asset loading delay; the explosion SFX remains aligned to the actual fuse/detonation time.
- `SFX_Hurt` is driven by authoritative `GameplayFeedback.DamageTaken`, not HP snapshot differences, so initial profile/spawn reconciliation cannot emit a false hurt sound. Successful item use no longer triggers generic `SFX_Success`; HP Potion retains its dedicated sound. Server `RewardReceived` feedback plays `SFX_Success`, excluding Shop purchases and Quest claims that already have their own success feedback; Daily Login and Online Reward mock claims retain their existing single UI success cue.
- Bomb-hit Players (including Human mode) enter the shared `Knockback` state and receive the client-owned impulse only when Bomb damage actually reduces HP and the victim survives the hit. Bomb disables active braking and locks controls for the entire Knockback state (not only the 1.0-second initial stun); state exit is server-controlled by stop evidence or timeout. Food receives Bomb area damage only and is not knocked back.
- Gift Box reward feedback reports the rolled Diamonds or Item in the inventory panel. Legendary Food last-hits grant one Gift Box.

## Audio collision SFX update (2026-10-29)

- Launcher wall-hit audio is played locally by `CollisionClientScanner` as soon as a launch sweep detects `Collision_Wall`. A contact episode plays once, and the scanner rearms after no tagged Wall has been detected for 0.12 seconds. `Collision_Ground` is skipped during sweep casts so it cannot hide a Wall ahead; `Collision_Food`, `Collision_Lava`, `Collision_Trap`, and unclassified geometry do not use wall audio. This cosmetic cue does not use a server report or server validation. Existing server arena-boundary bounce audio remains a separate path.


## Launcher inventory combine implementation (2026-11-01)

- Launcher combine uses `LauncherInventoryUI.Root.BodyLauncher.RightPanel.ActionButtons.CombineButton`, `BodyLauncher.CombineControls`, and `Root.CombineConfirmFrame.Dialog`. The confirmation Dialog contains three input Frame holders and one output Frame holder; the controller clones `LauncherSlotTemplate_LauncherInventoryUI` into each holder at full holder size.
- The UI requests exactly three distinct instance IDs plus a request correlation ID through `LauncherArenaRemotes.CombineLaunchers`. The server echoes that ID in `GameplayFeedback.LauncherCombineResult`; clients ignore stale results after a timeout or a newer request.
- The server currently permits only owned, permanent, unexpired, unequipped, non-default instances with the same Launcher definition and rarity/star. The three source instances are removed and one new instance is created in the same data mutation. The result advances one `RarityConfig` tier and inherits the highest source level. Only after the successful server result is received do the three InputSlot previews fly simultaneously into OutputSlot; the result preview is revealed when all three flight tweens complete, and this arrival is the animation endpoint (no extra grow/spin/shrink phase). All tween completion listeners are connected before playback to avoid missing already-fired completion signals. The success response immediately shows a reward toast with the result Launcher name and new rarity and changes the modal Confirm button from `Combining...` to `Tiếp tục`. Continue remains enabled and immediately cancels any remaining flight effects, closes the modal, clears the consumed selection, and returns to Combine Mode without waiting for animation completion. The original BackButton is only used before a successful combine. A watchdog is retained only as a fallback.
- Server MockProvider new-player defaults and the client-only MockPlayerData fallback each generate four Common copies of every current Launcher definition (20 owned instances for the current five-Launcher catalog). The first Normalduck copy is the protected equipped default. Existing named MockData profiles keep their own OwnedLaunchers rather than receiving the entire new-player inventory.
- Confirmed rarity tiers are Common/Normal/Rare/Epic/Legendary (stars 1–5) with 1.0x/1.2x/1.4x/1.6x/1.8x multipliers. Rarity scales only Launcher-derived HP, Damage, Regeneration, Armor, and ReflectDamage. Pet-sourced additive HP/Damage/ReflectDamage bonuses are applied afterwards and are not multiplied by Launcher rarity. Speed, LaunchPower, LaunchSpeed, Weight, and EXP bonus are not rarity-scaled; existing level-based LaunchPower progression remains independent.
- Combine is free and requires three owned instances of the same Launcher definition and rarity/star. Default, equipped, temporary, and expired instances are excluded; the result inherits the highest source level.
- Combine mode lists only groups with at least three eligible instances. After selecting the first item, `SelectedOverlay` dims different eligible groups and prevents mixed-group selection.
- `LauncherSlotTemplate_LauncherInventoryUI.Root.CombineCheckButton` is an `ImageButton`. It uses `rbxassetid://91796348808787` while unchecked and `rbxassetid://128924789177125` while selected. Back before a successful combine preserves the current selection. After a successful result animation, the original BackButton is hidden; the modal Confirm button is relabeled `Tiếp tục` and performs the same return-to-Combine-Mode action. The Continue button is not disabled/dimmed after success. Returning clears the consumed selection, and the selection-screen Confirm button stays disabled until exactly three compatible Launchers are selected.
- Runtime QA still requires Roblox Studio: confirm authored modal sizes/ZIndex/anchors, all three slot holders, result ViewportFrame visibility, animation layout, repeated combine operations, late/duplicate feedback, and server rejection reasons.


## Recent Runtime UI / Debug / Food Updates (2026-11-03)
- `LauncherWorldUI` writes `HPStats` as current/max HP on every authoritative `PlayerStateUpdated` update. The bar fill still uses the same authoritative HP ratio and team color.
- Historical FoodSpawn area/subgrid spawning, footprint checks and ground-raycast placement were superseded by the pivot-centered 3x3 circular model documented in the current FoodSpawn section below.
- `UnitTestUI.RootFrame.ShowStats` is an optional debug TextButton. When present, it prints the local player's latest authoritative derived stats, including Launcher/Pet HP and Damage contributions, Speed, LaunchSpeed, Armor, Regeneration, ReflectDamage, Weight, and EXP Bonus; absence is valid and must not emit a startup UI warning.
- Player Level is the only Player progression Level and exists only in PlayerStateService runtime state scoped to the server's current RoundId. PlayerDataService clears legacy profile `Level/Exp` fields instead of persisting them. It starts at 1 on a new Arena join, gains EXP during Awaits/EarlyGame/FinalPhase, survives respawn and same-server leave/rejoin within that RoundId, and resets after results or when an empty Arena abandons the round. Lobby EXP is rejected; direct EXP consumables and EXP-boost consumables are not deducted outside a valid round.
- Online Reward is server-authoritative through OnlineRewardService and grants only Diamonds and ItemConfig items; it does not grant direct Round EXP. Persistent profile data no longer includes Player `Level/Exp`; Global Top 100 ranks persistent ProgressPoints, while match boards show round-scoped runtime Level.
- Pet Base HP/Damage grow by +5% of base per level through level 50 (3.45x at level 50). Ability values at levels 1/5/10/15/20 are retained; levels 25/30/35/40/45/50 each add one sixth of the remaining 20% of each configured parameter range. Ability stats do not change between milestones.
- `PetStatResolver` applies each equipped Pet's rarity-based base HP/Damage plus its configured `statModifiers.Add/Multiply` values. BrainBoost's level-scaled `abilityParams.expBonus` supersedes its legacy static `Add.expBonus` value so the bonus is not counted twice. Cooldowns and discrete projectile-speed unlocks retain dedicated settings.


## Implementation update (2026-11-04)

- `InventoryUIController` now resolves `InventoryUI.Root.BodyItems` through `ProjectTreeSpec.UI.Inventory.BodyItems` and explicitly enables the frame on startup/open. `SetVisible(false)` hides both `BodyItems` and the ScreenGui; opening from `MainHUD.Root.LeftMenu.InventoryButton` makes the sole remaining content frame visible. No tab UI was reintroduced.
- Historical area-density tuning for rectangular FoodSpawn regions was superseded on 2026-11-15 by the fixed 3x3 grid around each FoodSpawn pivot; see the current FoodSpawn section below.
- Pet progression is keyed only by the 18 current AbilityIDs. `IronBody` mitigation and `AbsorbShield` absorption are applied by `DamagePipelineService`; lifecycle modules are registered for `Titan`, `Poison`, `PlasmaBall` and `Regeneration`. `Burn` remains a generic status flag/Launcher DoT, not a current Pet AbilityID. `IdleStealth` is retired and appears only as a v3 migration source alias to `AbsorbShield`.
- Runtime validation in Roblox Studio has not yet been performed for these changes.


## Pet Ability Progression implementation (2026-11-04)
- Historical record: the original progression pass added Level 1/5/10/15/20 values and Level 50 targets for eleven previously unscaled Pet definitions. The later AbilityID-only cleanup retired Pet-owned Stun/Petrify/Slow and removed their progression rows; the current 18 AbilityIDs and their configs are authoritative.
- Historical note superseded by the AbilityID-only cleanup: Pet-owned Stun/Petrify/Slow progression and their Pet lifecycle modules have been retired because no current Pet owns those abilities. Generic status flags and collision-state handling remain available to other gameplay systems.
- Snake `Poison` remains a Pet AbilityID and supplies level-scaled DoT damage for Player flags and HP Food DoT ticking. Phoenix is now `PlasmaBall` and no longer applies Burn DoT. The generic `Burn` status flag and Launcher Fire/Burn DoT remain available, with their shared FlagService lifecycle unchanged.
- The current stat Pets use AbilityID-keyed progression: `MaxHPBoost`, `DamageBoost`, `MoveSpeedBoost`, `LaunchBooster`, `QuickReload`, `ThornArmor`, `LauncherBoost`, and `PetBaseBoost`. `PetStatResolver` remains the source for the resolved Launcher/Pet stat layers; QuickReload continues to feed `PlayerState.LaunchCooldownReduction` and the existing Launcher recovery calculation.
- `IronBody` uses a level-scaled remaining-damage multiplier (0.80 at level 1 to 0.55 at level 50); duplicate copies add their reduction percentages. `AbsorbShield` belongs to the Unicorn, absorbs up to 2,000 damage per 15-second cycle at level 1, and two level-1 copies contribute 4,000 shared capacity; capacity scales with Pet level. LavaTrap and SafeZone ring damage bypass the shield. `IdleStealth` has no active gameplay module, config row or catalog entry.
- `PetProgression.Resolve` resolves by the definition's required `abilityId`; no Pet-ID fallback or generic NoOp effect module remains.
- Progression, catalog parity, animation coverage and migration regression tests have been updated for the 18 current AbilityIDs. The tests are committed but have not yet been executed in Roblox Studio/runtime.


## Bomb item runtime (2026-11-08)
- Bomb is registered in `Shared/Config/ItemConfig.lua` as a normal stackable consumable and uses the existing `ConsumeItem` RemoteContract through `ItemService`; no new client remote or Inventory UI is required.
- Initial Bomb tuning: Damage 1500, BlastRadius 22 studs, FuseTime 3s, spawn 5 studs forward and 6 studs above the top of the player root, maximum 2 active Bombs per player, and 1.5s use cooldown. Values are starting balance, not final.
- `BombService.lua` owns only world placement, fuse, detonation and visuals. Placement is server-derived from the player's root. Detonation uses the Bomb RootPart's live position, not its original spawn position, because the unanchored Bomb can fall and roll.
- Explosion VFX assets are Studio-authored at `ReplicatedStorage.Assets.EffectVfx.ExplosionPart` (Part containing the `Explosion` Attachment) and `ReplicatedStorage.Assets.Prefabs.VFX_ExplosionRing` (Model with E1–E5 mesh descendants). `BombService` clones the authored `ExplosionPart`, anchors it upright at the live blast position, hides/disables its physical interactions, and activates the nested Attachment effects; VFX orientation and ground-crack particles do not inherit Bomb roll/rotation. The ring is expanded/rotated at the actual blast center.
- Bomb player damage delegates to `DamagePipelineService` with an explicit Bomb source and a Bomb-only friendly-fire opt-in; this includes the owner's self-damage and teammates. Bomb damage may hit Human-mode victims, but only an eligible Launcher-mode player may place a Bomb. A placed Bomb retains its owner attribution through its fuse if that owner changes mode.
- Food area damage delegates to `FoodService:ApplyAreaDamageToFood`, which reuses `ApplyDamageToFood` so Food LastHit, EXP/diamond rewards and respawn remain in the existing Food ownership path.
- `MockData` seeds 3 Bombs and 1 Gift Box in default and named mock inventories. `gift_box` currently has no opening effect and cannot be used; no reward odds, Pet temporary grant or Gift Box acquisition source has been implemented.
- Current asset paths are Studio-authored and are not validated by source control. Confirm the Bomb Model's RootPart/Hitbox structure, ring mesh classes, and all visual timings in Roblox Studio before release. A dedicated explosion SoundId is not configured yet.

## Daily Quest Chain (updated 2026-12-05)

- Daily Quest has 10 Steps and 24 individually claimable tasks. Steps 1–6 require 2 claimed tasks each; Steps 7–10 require 3 each. Tasks within a Step are assigned and completed sequentially, one active assignment at a time, matching the existing `QuestDaily` single description/Claim/Skip UI. A Step is complete only after all its configured tasks are claimed.
- `QuestService` owns weighted selection, Step/subtask progress, server-authoritative Claim/Skip, 90-second Skip cooldown and reconnect recovery. Every task claim grants the Diamond reward configured for that Step. Rewards per task are 50/80/120/180/250 Diamonds for Steps 1–5 (unchanged); Steps 6–10 each grant 250.
- Food rarity classification remains unchanged. Food rarity/type tasks keep 80% of selection probability and gameplay tasks keep 20%. Gameplay tasks are player kills, completed rounds and `DealPlayerDamage`.
- `DealPlayerDamage` measures actual HP lost by another Player, not raw incoming damage. QuestService consumes `DamageDealt` for direct player damage (including Bomb) and `DoTDamageDealt` for player-attributed DoT. Both events carry the actual victim HP delta after mitigation; absorbed shield damage and damage that never reduces HP are not counted. Self-damage and non-Player victims/sources are excluded. The profile metric is written only while the player's active assignment is a damage task, and stops updating once that assignment reaches its target.
- The former HP Potion-use task and Bomb-hit-count task are retired. The previous `DailyQuestBombPlayerDamaged` event is removed; Bomb damage is already included in `DamageDealt`.
- `PlayerDataService.QuestState.DailyChain` stores current Step, completed Steps, total completed tasks, completed tasks within the current Step, active assignment, next assignment timestamp, and assigned task IDs. `DailySchemaVersion = 2` migrates the former one-task-per-Step state by resetting Daily Quest metrics/progress once; Weekly ProgressPoints are preserved.
- `DailyQuestUIController` reuses the existing MainHUD hierarchy. `TaskDescriptionLabel` includes Step and subtask position (for example, `B3/10 · 2/2: Thu thập Rare Food (4/10)`); the existing Claim/Skip buttons act on the current assignment only. Completion text reports the configured total of 24 tasks.
- `QuestUpdate` synchronizes snapshots/results; QuestClaim and QuestSkip carry the current AssignmentId. The server validates each request and rate-limits repeated requests. Weekly Points and weekly reward processing remain independent.
- `DebugCompleteQuest` is accepted only by Studio servers and does not accept client-supplied quest IDs, metrics, or amounts. `TaskDescriptionLabel` renders the task description and progress without Step/subtask prefixes.
- Validation note: repository regression assertions cover the 10-step configuration and schema migration. Roblox Studio runtime and multi-client tests are still required. Runtime profile persistence remains limited by the in-memory MockProvider.

## Food spawn pivot refactor (2026-11-15)

- Current Food spawn behavior uses a pivot-centered 3x3 circular layout; the earlier rectangular area/grid/ground-raycast history above is superseded.
- Each manually placed `FoodSpawn` BasePart under `Workspace.Maps.<Arena>.FoodSpawns.<CenterZones|MidZones|EdgeZones>` is one logical pivot marker. Marker dimensions are ignored.
- `FoodConfig.SpawnRadius = 20` defines the circular X/Z boundary around Mid/Edge pivots. Their 40-stud bounding square is divided into nine equal square cells through `SpawnGridDivisions = 3`. CenterZones overrides this with a 1-row × 2-column layout and a 10-stud spawn radius, so each Center marker owns two Food slots.
- Every cell owns exactly one Food slot. Each cell independently chooses a rarity using the zone's `ZoneWeights`, then chooses a model from that rarity's `TypePools`. Common and HP-based Food can coexist around the same pivot; Mid/Edge/Center weights now apply per cell.
- Food is positioned randomly within its assigned cell and constrained to the 5-stud circular boundary. When its Hitbox fits inside the cell, the random range is reduced by half the Hitbox X/Z extents to avoid overlap across adjacent cells. Oversized Hitboxes produce a warning because neighboring cells may overlap.
- A slot retains its selected Food type and cell across respawns, but its position is rerolled inside that same cell on every spawn. Common Food keeps the marker Y; HP-based Food receives an additional 1 stud of world-space Y.
- Each slot respawns independently using its Food definition's `RespawnTime`; ready HP-based slots continue to be processed before Common slots. Food damage, HP UI, LastHit, rewards, touch consumption, Daily Quest events, and area damage remain in FoodService.
- Regression assertions now cover the 5-stud radius, 3x3/9-cell configuration, retained zone weights and removal of obsolete spawn settings. Roblox Studio runtime validation remains required.

## Food corner positions and QuestButton removal (2026-11-15)

- The former four-corner Common layout and single-HP-per-marker behavior are superseded by the 3x3 cell layout above.
- The obsolete MainHUD.Root.LeftMenu.QuestButton path was removed from ProjectTreeSpec and PROJECT_TREE. UIController no longer resolves it, watches its removal, or wires its click to expand Daily Quest. The unused DailyQuestUIController:SetExpanded API was also removed; QuestDaily remains controlled by its own ToggleDropdown.
- Food position, nine-slot respawn, and overlap behavior must be validated in Roblox Studio.

## RoundEnd control, MatchInfo and feedback update (2026-12-05)

- `RoundService` no longer anchors arena players during `RoundEnd`; the 15-second result window remains. `LauncherService:_canControl` allows queued, alive Launcher-mode players to Move/Charge/Launch during `RoundEnd`, while the active-combat predicate remains limited to `EarlyGame`/`FinalPhase`.
- `DamagePipelineService` rejects Player-to-Player DoT outside active combat phases as well as direct Player-sourced hit damage. Food damage remains in `FoodService`; during `RoundEnd`, Food can still be damaged, consumed and respawned, and HP Food can still heal, but Food consumption does not emit EXP/ProgressPoint or Daily Quest events and Food-kill rewards are suppressed.
- Unicorn `AbsorbShield` reports the exact amount absorbed through the existing `PlayerService:ShowFloatingText` pipeline using the `Absorbed` style in `FloatingTextConfig`. Direct hits, DoT, and reflected damage all report absorption.
- `MainHUD.Root.MatchInfo` is now the canonical code path for `AlivePlayersLabel` and `TimerLabel`. `MatchStatusLabel` handling and the old `MatchUI` ScreenGui binding were removed. The `MainHUD`/`MatchUI` authored instances are not present under `src/StarterGui` in this repository; Studio must reparent the existing MatchInfo Frame under `MainHUD.Root` and remove the old MatchUI ScreenGui to complete the visual migration.
- `RankFrameUIController` prefixes the top-five names with `#1`–`#5` and applies gold/silver/bronze TextColor3 to the first three rows. Sorting remains Level descending, then UserId ascending.
- Static repository changes are committed on a feature branch; Roblox Studio runtime/multi-client verification remains required.


## Runtime bug follow-up (2026-12-05)

- Fixed the stale `ProjectTreeSpec.UI.Match.ScreenGui` watcher in `UIController:_connectScopedUiRoots`. MatchInfo is nested under `MainHUD`, so the MainHUD scoped-root watcher now covers its descendants; there is no separate MatchUI ScreenGui reference in this controller.
- Updated `ProgressionEconomyTests` to assert the current AbilityID-based stat multipliers: `MaxHPBoost` (1.10 / 1.25), `DamageBoost` (1.10 / 1.20), and `MoveSpeedBoost` (1.05 / 1.15) at Levels 1 / 50. The previous HealthCore/PowerCore/TurboModule flat-stat expectations were stale and did not match `PetAbilityProgressionConfig` / `PetStatResolver`.
- Repository-level regression assertions were updated, but Roblox Studio runtime and the full TestService suite still need to be rerun to verify the fixes in the actual place file.


## Knockback, collision impact, and Titan geometry (2026-12-09)

- Launcher-vs-Launcher, Launcher-vs-Human, and stateful Bomb knockback use client-owned physics: the server owns validation/state and sends the resolved planar direction/speed through `KnockbackReplication`; the victim client applies `ApplyImpulse`. Network ownership is not switched to the server for the knockback impulse.
- `PhysicsConfig.Knockback.InitialStunSeconds = 1.0`. The shared initial lock disables Launcher movement input and Human native PlayerModule controls for one second. The Knockback movement state may continue until the server validates stop-speed evidence or reaches its timeout.
- Bomb can knock back Human players. A stateful Bomb knockback is entered only after positive actual HP damage and only if the victim survives; absorbed-only and lethal hits do not leave a stale Knockback state.
- Launcher collision damage/transfer use server-derived normal closing speed. The server reconstructs the planar collision normal from validated root positions; the client surface normal is not trusted for authoritative damage. `VelocityDecay.ResolvePlayerCollision` applies the normal projection once for Defender transfer; `AngleFactor` remains metadata for diagnostics/cosmetic feedback rather than a second damage/transfer penalty.
- Human defenders take the knockback-only collision branch: no PvP damage event, DoT, reflect, or damage quota is consumed. Existing friendly-team collision blocking remains in place.
- `CollisionClientScanner` reuses cached RaycastParams/OverlapParams and refreshes their exclusion lists only when the active Pawn/Character changes. `CollisionService` resolves PlayerStateService once per Heartbeat before iterating players.
- Titan uses a single effective `PetTitanGeometryMultiplier` for visual Launcher scale, Hitbox size, and presentation Attachment offsets. Pet-level `geometryMultiplier` is multiplied by deterministic Player-Level growth `1 + (PlayerLevel - 1) / 99`, clamped to 1.0x–2.0x for Player Levels 1–100. This is derived from the current Level, not from the number of LevelUp events received while equipped, so late equipment and Pet upgrades remain consistent. The combined factor is shared by visual and collider. WeightMultiplier scales the preserved assembly mass through PhysicsRoot density; incoming/outgoing knockback modifiers remain independently applied by gameplay logic. Tail, effect-origin/head and Trail attachments scale from cached original local transforms; physics anchors such as `LauncherMovementAttachment` and `AttachmentOrientation` remain attached to PhysicsRoot without visual scaling. Hitbox remains the collision geometry and is Massless when a dedicated PhysicsRoot is present.

## Collision and geometry implementation notes

- `CollisionService` resolves authoritative Player collision events, separates Human knockback-only collisions from PvP damage events, and emits the shared `CollisionPlayerKnockback` event only when transferred speed reaches the activation threshold.
- Damage calculations now receive normal closing speed as their speed input; attacker absolute speed remains separate metadata for diagnostics and transfer caps.
- `PlayerStateService` remains the single owner of movement state and Knockback lifecycle timing. `InputController` consumes `StateUpdate` to apply the initial local control lock, hold Bomb controls until state exit, and place Human Humanoids in `Physics` state throughout Knockback. Ordinary Launcher Knockback can active-brake only after a server-observed release followed by a new input press.
- Food collision damage uses `CombatCollision.ResolveClosingSpeed` against the validated collision normal; tangential movement no longer contributes full damage speed.


## Launcher pawn PhysicsRoot separation (2026-12-10)

- Launcher pawn PrimaryPart and physics controller are `PhysicsRoot`. `PlayerService:GetRoot()` and `PawnLocator.GetRootPart()` resolve PhysicsRoot for velocity, movement, rotation, Launch impulse, Knockback impulse, camera subject, and other physics-driven behavior. Human characters continue to use HumanoidRootPart.
- `PlayerService:GetHitbox()` and `PawnLocator.GetHitboxPart()` resolve Launcher `Hitbox` for collision geometry, SphereCast dimensions, combat validation, Food overlap, and Trap/Lava bounds. Area/proximity checks (arena wall bounds, SafeZone, Bomb blast radius, team EXP share, food proximity, Trap/Lava contact, WorldProximityUI and Pet nearby-render culling) use Hitbox position/size; floating damage/Heal/EXP text remains anchored to Hitbox. ClientPetController still follows the visual Pet from PhysicsRoot.LauncherMovementAttachment. Do not substitute PhysicsRoot for spatial geometry.
- `WeldConstraint_PhysicsRoot` joins PhysicsRoot to `EquippedLauncherModel.RootPart`; `WeldConstraint_Hitbox` joins Hitbox to PhysicsRoot. PlayerService configures both welds and sets the pawn Model PrimaryPart to PhysicsRoot.
- `LinearVelocity` and `AlignOrientation` are parented to PhysicsRoot. LauncherMovement applies force/velocity through PhysicsRoot while wall Shapecast uses Hitbox. Runtime migration preserves world-space offsets when moving legacy Hitbox attachments to PhysicsRoot.
- Status-effect, rocket, movement, Trail attachments and LauncherWorldUI are parented/adorned to PhysicsRoot. FlagService effect toggles therefore resolve PhysicsRoot.  Titan geometry continues scaling Hitbox and the visual model; PhysicsRoot size is authored independently of Titan geometry. PlayerService derives PhysicsRoot density from the base Hitbox-to-PhysicsRoot volume ratio and the gameplay weight multiplier to preserve the prior baseline AssemblyMass. Titan geometry does not add mass. Hitbox is Massless in a dedicated PhysicsRoot assembly, preserving its collision/query shape without adding its volume to AssemblyMass. Roblox caps density at 100, so PhysicsRoot must not be so small that the calculated density exceeds this limit.
- Studio asset requirement: add an unanchored, hidden BasePart named `PhysicsRoot` directly under `ReplicatedStorage.Assets.Launchers.Player`, author it with a consistent size large enough to keep the calculated mass-preserving density at or below 100, and move the listed actuators/attachments under it. PlayerService enforces Transparency=1 and disables PhysicsRoot collision/touch/query at runtime, derives its density automatically, and leaves Hitbox contact/query settings intact. Runtime warns and falls back to Hitbox if this asset is not yet updated.

## Progression, Pet slots, Launcher regeneration and Snake Poison (2026-12-10)

- Round Player Level uses `LevelConfig.RequiredExp(level) = 24 + 0.8 × level + 50`, where the +50 flat requirement bonus is `BalanceConfig.LevelRequiredExpFlatBonus`. It caps at Level 100 and now requires 8,374 cumulative EXP to reach Level 80 and 11,286 to reach Level 100. Remaining EXP is discarded at the cap. Player Level/EXP remain round-scoped and are not persisted.
- Titan's Player-Level geometry factor is `1 + (PlayerLevel - 1) / 99`, from 1.0x at Level 1 to 2.0x at Level 100. It is computed on equip/upgrade and refreshed on LevelUp/round reset; the same combined Pet-level × Player-level factor still drives the visual Launcher and Hitbox through the existing `PetTitanGeometryMultiplier` attribute.
- The Pet equip cap is two slots. All server validation, passive resolution, Player attributes, client rendering, UI capacity, and mock profiles use slots 1–2. Profile normalization retains Pets in `OwnedPets`, preserves equipped slots 1–2 and unequips the old third slot without deleting its Pet. Requests that explicitly ask for slot 3 are rejected.
- HP Potion applies 1,000 HP every 0.5 seconds for 3 seconds (up to six ticks / 6,000 HP total), with the existing 3-second use cooldown. Healing remains clamped to MaxHP.
- Launcher `RegenerationRate` is a percentage of MaxHP per tick, not HP/s. A living Launcher-mode player in EarlyGame/FinalPhase must remain in Idle with total assembly speed at or below 1 stud/s for 3 seconds before the first heal; subsequent heals occur every 5 seconds. The tick heals `MaxHP × RegenerationRate / 100`. Movement, non-Idle states, leaving combat phase, death, or damage reset the stationary timer. Human mode and lobby/Awaits/RoundEnd do not receive this passive. UI stat text reports `% MaxHP / 5s`.
- Snake AbilityID `Poison` applies exactly five sequential 250-damage ticks at 0.5-second intervals, with the first tick after 0.5 seconds (1,250 total damage per collision sequence). Player and HP Food DoT store a five-tick cap and catch up ticks that became due during a delayed Heartbeat; the sequence ends at five hits or when the target dies/food is destroyed. A re-hit by the same Pet restarts that Pet's sequence; different equipped Poison Pet instances own independent sequences. The shared `GameConfig.FlagConfig.Poison` remains the generic 150 damage / one-stack behavior for non-Pet sources. `FlagService` attaches Player Poison VFX to either Launcher pawns or Human Characters; `EffectUtil` owns HP Food Poison VFX. Food DoT records validate FoodId so pooled models cannot carry stale effects.
## Phoenix PlasmaBall implementation (2026-12-10)

- Phoenix's canonical Pet AbilityID is now `PlasmaBall`; the rendered Pet model remains `Phoenix`. The old Phoenix Pet DoT module `Burn.lua` was removed and `PetAbilityService` registers `PlasmaBall.lua`. Generic `GameConfig.FlagConfig.Burn`, FlagService Burn status handling, and Launcher Fire/Burn DoT were not changed.
- `PlayerDataService.PET_IDENTITY_MIGRATION_VERSION` is now 4. Version-3 Phoenix Pet records with `abilityId = "Burn"`, legacy `abilityId = "Fire"`, or `definitionId = "GhostFlame"` migrate to `PlasmaBall`. The migration preserves instance IDs, Pet levels, rarity/acquiredAt, and equipped slot references. Tests also cover the earlier Fire alias path and idempotent repeated normalization.
- `PetAbilityProgressionConfig.PlasmaBall` owns the attack settings: one shot every 3 seconds, homing speed 15 studs/second with a 12-per-second turn response, raw impact damage 1,500, target range 40 studs, Player impact-center radius 4 studs, Spherecast radius 1.5, projectile lifetime 10 seconds, and a 5-second owner-damage Player lock. Each equipped Phoenix instance has an independent projectile lifecycle, target lock and cooldown. Values are fixed at every Pet level.
- With no owner-hit Player lock, the server selects the nearest active HP-based Food within 40 studs, without requiring the owner to damage it first. When the owner deals actual HP damage to a valid enemy Player, Phoenix locks onto that exact Player for 5 seconds and gives the Player priority over Food; a new hit refreshes the lock. The lock and any Player-directed projectile are dropped when the target becomes invalid, leaves the 40-stud owner range, or the lock expires. Phoenix then resumes autonomous HP Food targeting. Player validation excludes self, dead/Human/non-Launcher participants, invulnerable targets, teammates and targets rejected by `DamagePipelineService:CanDamagePlayer`. Common touch Food is never a target.
- `FoodService:GetActiveHPFoodTargets` returns public summaries of all active HP-based Food within the map; Phoenix measures range from the owner Hitbox and selects the nearest. `IsActiveHPFood` revalidates the target FoodId, active state and HP during projectile flight. `GetActiveHPFoodFromInstance` resolves an HP Food collision regardless of which Player last damaged it, so an HP Food intercepting a Player-directed shot still receives normal FoodService damage. `GetRecentDamagedHPFood` / `IsRecentDamagedHPFood` remain compatibility queries but are no longer required for Phoenix target selection.
- The server clones `ReplicatedStorage.Assets.Prefabs.PlasmaBall` at Phoenix's Cast apex: shared `PetFollowLayout.GetFollowCFrame` uses Launcher PhysicsRoot/`LauncherMovementAttachment`, equipped slot, 3-stud slot spacing, 1-stud follow height, 6-stud follow distance and `PetRenderConfig.CastLiftHeight` (5 studs). ClientPetController uses the same helper and lift for the visible Phoenix, so the projectile starts at the same elevated position rather than the idle follow pivot. Target-facing rotation changes orientation only; there is no server-only muzzle offset. The exact animated Pet muzzle remains client-local and is not trusted. Travel uses server Heartbeat with swept `Workspace:Spherecast`. Common Food is excluded from each swept cast so the projectile passes through it. The server updates the projectile heading toward the target each Heartbeat. For Player targets, it computes the first point where the projectile center enters a 4-stud radius around `Hitbox.Position`; the target pawn is excluded from the broad Spherecast so body-boundary contact cannot trigger damage early. The swept cast is limited to that entry point, preserving HP Food/map-obstruction precedence before the Player. HP Food targets and HP Food intercepting a Player-directed shot retain physical collision damage. Other world obstructions still stop the projectile without damage. A valid Player hit uses `DamagePipelineService:ApplyDamage` with `SuppressReflect = true` so victim Reflect does not retaliate against the Pet owner, and a valid Food hit uses `FoodService:ApplyDamageToFood`. The server never accepts a client-supplied target, origin or damage amount.
- Projectile state is bounded per active Phoenix and cleared on hit, obstruction/miss/lifetime expiry, invalid target, inactive round/phase, owner death/mode change, Pet unequip/deactivation, and PlayerRemoving. Owner spawn protection does not block outgoing Phoenix fire; invulnerable enemy targets are excluded and revalidated at impact.
- `PetVisualSignal` can include a temporary replicated cast target position/expiry. Nearby clients play Phoenix's existing Cast animation under AbilityID `PlasmaBall`, lift the Pet 5 studs total in its current follow slot, and rotate it in place toward the target without orbiting around the owner; projectile authority remains entirely server-side.
- **Studio asset verification remains required.** The source repository does not contain the place-file Model bytes, so the real `Assets.Prefabs.PlasmaBall` PrimaryPart, scale, particle emitters/trails and orientation need inspection in Roblox Studio. The runtime warns once and disables Phoenix projectile spawning when the prefab is missing or has no BasePart. Historical target range/lifetime values were 20 studs/5 seconds; the 2026-12-30 implementation supersedes these with 40 studs/10 seconds and adds autonomous HP Food targeting + owner-hit Player lock. Projectile speed 15, Spherecast radius 1.5, homing turn response 12, Common Food pass-through, and Player impact only within 4 studs of Hitbox center remain the current rules to verify in Studio.
- The Phoenix tuning is now 1,500 raw damage per impact every 3 seconds, not the previous 3,000 value. Player armor/mitigation and the central 5,000 per-hit cap remain in force; HP Food receives the configured amount through its existing damage/reward path.

## Runtime implementation update (2026-12-19)

- PlayerStateService converts CooldownEndTime once when the server sets it, storing a stable Workspace:GetServerTimeNow() deadline for replication; LauncherService's authoritative cooldown validation remains on os.clock(). Client-facing StateUpdate snapshots convert ActiveFlags[*].ExpiresAt from server-local os.clock() into the shared Workspace clock. Client countdowns that consume these replicated deadlines must use Workspace:GetServerTimeNow().
- Launcher cooldown text consistently displays one decimal place (3.0, 2.5, 0.5). The client no longer compares a server-local cooldown timestamp against the client's unrelated os.clock() origin.
- MainHUD.Root.BuffContainer.LuckyBuff is resolved through ProjectTreeSpec.UI.MainHub.BuffContainer with LuckyIcon and Time children. LuckyBuff reads the replicated LuckBoosted flag and displays its remaining duration as mm:ss; time is updated locally from the synchronized expiry timestamp.
- Damage/EXP buff indicators show only positive bonus percentages as +N%; the default 100% baseline is hidden. Pet-derived DamageMultiplier/ExpBonus and active consumable Flag bonuses are both included.
- luck_buff_clover uses the server-owned LuckBoosted flag. Each use adds 180 seconds; while active, eligible HP Food Diamond rolls are guaranteed at 100%. Reuse does not increase the chance tier. Diamond amounts and fixed Player Kill/Quest/GiftBox rewards are unchanged.
- Round Player Level requirement now equals BaseExp + level * ExpPerLevel + LevelRequiredExpFlatBonus; the new BalanceConfig.LevelRequiredExpFlatBonus is 50. This changes thresholds only; Food/Kill EXP rewards and EXP bonus multipliers remain unchanged. Current cumulative requirements are 8,374 EXP to Level 80 and 11,286 EXP to Level 100.
- Generic client-rendered Pets now use a follow comfort zone: they can lag by up to the configured position/rotation thresholds before returning. Return translation is capped at 20 studs/second and yaw/rotation correction is separately bounded. At more than 50 studs from the owner, a Pet teleports beside the owner and flies back to its slot; above 100 studs it teleports directly to the slot. PetRenderConfig owns these thresholds.
- Phoenix (PlasmaBall) deliberately retains the exact PetFollowLayout.GetFollowCFrame slot/cast pivot shared with server projectile spawning. Its visual must remain aligned with the server's PlasmaBall origin; only its post-Cast return motion is speed-capped. Generic comfort-zone movement must not be applied to Phoenix.


## Player FloatingText replication update (2026-12-24)

- Player actual-HP Damage and Absorbed/Shield floating numbers use `PlayerService:ShowFloatingText`, creating a server-world BillboardGui so every client can observe the same combat event.
- Player combat numbers and Food damage numbers are anchored to the relevant Hitbox; Food damage already used the server-world path.
- Heal and EXP remain recipient-only through `ShowFloatingTextForPlayer` and the client `FloatingTextController`.
- Roblox Studio two-client verification remains required.


## Lobby navigation, TeamSelection, Gate joining, and EXP Card limit (2026-12-24)

- `TeamSelectionUIController` resolves its toggle at `MainHUD.Root.ToggleBtn`; the ScreenGui starts disabled, the popup content stays visible, and `TeamSelectionGui.Enabled` controls open/close. `CloseButton` closes the ScreenGui. The toggle is visible only for Arena participants during EarlyGame/FinalPhase.
- `LocationState` is strictly `Lobby` or `Arena`; the legacy `SessionState.InGame` constant aliases `Arena`. A separate `RoundParticipationState` tracks `None`, `Awaiting`, `Playing`, and `Results`.
- During `Awaits`, Gate/JoinMap immediately moves a player from Lobby to the selected Arena map. Home/Leave controls are visible only to Arena players during Await; they may return to Lobby and rejoin subject to the short per-player ArenaTransition token bucket (no 30-second rejoin cooldown). During EarlyGame/FinalPhase, Home/Leave controls are hidden and the server rejects every LeaveArena request. RoundEnd/PostRound transitions are server-owned.
- `MapService` scans the Lobby Gate independently of the currently active map and emits `LobbyGateTouched`; `RoundService` consumes that event and reuses `JoinArena`. Gate must remain spatially separated from the Lobby SpawnPoint to avoid auto-joining a player who spawns beside it.
- The EXP Card retains internal item ID `exp_card_500` for existing profile, Daily Login, and Gift Box compatibility, but is presented as `100 EXP Card` and grants 100 EXP. `ItemService` enforces 10 uses per player per `ProgressionRoundId`, retains the count across reconnects within the same server, rejects the 11th use before consuming inventory, and sends at most one limit toast per player/round. Existing shop prices remain unchanged.
- Static source review completed; Roblox Studio multi-client, proximity, and UI hierarchy verification remains required.
