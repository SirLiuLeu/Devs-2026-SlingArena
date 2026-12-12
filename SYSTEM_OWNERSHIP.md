# Launcher Arena – SYSTEM FREEZE Architecture Ownership (Final)

This document is the frozen ownership reference for server-side architecture.
All services are categorized and constrained to prevent overlap, God Objects, and circular dependencies.
Cross-service communication must use `EventBus` for decoupled flow.

## Global architecture constraints (freeze)
- No circular dependencies between services.
- One service = one clear ownership boundary.
- Cross-service orchestration must use `EventBus` (direct calls allowed only for owned APIs that do not create cycles).
- `LauncherService` must stay movement/launch focused and internally modularized (e.g., movement/charge submodules).
- Friendly Fire validation must be centralized in `DamagePipelineService` and use `TeamService` relationship queries.
- `MapLoader` is **not** a service; it remains a helper/legacy entrypoint under `MapService` ownership.

---

## 1) Core Services

### PlayerStateService
- **Owns:** Canonical runtime player state (HP, EXP, Level, movement flags, visibility/stun flags, arena state, temporary buffs, final derived stats after Launcher + Pet stat modifiers).
- **Responsibilities:**
  - Read/write validated player state.
  - Publish `StateUpdate` snapshots.
  - Apply stat recalculation and derived values.
  - Own server-authoritative Launcher passive regeneration: active combat-phase gating, stationary/Idle tracking, damage reset, and percentage-of-MaxHP healing.
  - Provide state-query APIs to all gameplay systems.
- **Called by:** LauncherService, DamagePipelineService, GrowthService, TeamService, RoundService, PlayerService, LauncherAbilityService, LeaderboardService, Meta services.
- **Dependencies:** Shared config/constants, EventBus, `LauncherStatResolver`, `PetStatResolver`, and `PlayerDataService` for profile and Diamond reads.

### PlayerDataService
- **Owns:** Current profile data, including Diamonds, OwnedItems, instance-based `OwnedLaunchers`, `EquippedLauncherInstanceId`, `OwnedPets`, `EquippedPets`, `DailyLoginState`, quests, and progress points. The runtime currently uses `MockProvider`; durable production persistence is not implemented.
- **Responsibilities:** Normalize/default profile schema (including `OnlineRewardState` and `DailyLoginState`), enforce the two-slot Pet equip limit while preserving old third-slot Pets as owned-but-unequipped, act as the canonical Diamond ledger, route Diamond spending/grants, and expose Pet and Launcher ownership/equipped state to server services. `CommitDailyLoginClaim` updates the Daily Login reward and day/cycle state in the same profile mutation.
- **Called by:** PetService, DailyLoginService, OnlineRewardService, QuestService, FoodService, progression/meta reward services, PlayerStateService read-through synchronization.
- **Dependencies:** Data provider boundary and EventBus.

### OnlineRewardService
- **Owns:** Server-authoritative 30-minute Online Reward cycles, reward-set selection, elapsed online time, slot readiness, claim validation, cycle reset, and Studio-only countdown completion.
- **Responsibilities:** Store cycle state through PlayerDataService; reset the cycle after offline gaps greater than 30 minutes; commit Diamonds/items and slot claims together; publish snapshots and cycle-complete toast.
- **Called by:** PlayerAdded/Removing lifecycle, OnlineRewardRequest, and Studio-only ResetTimeOnlineReward.
- **Dependencies:** OnlineRewardConfig, ItemConfig, PlayerDataService, RemoteContracts, Notification Remote.

### DailyLoginService
- **Owns:** Server-authoritative seven-day Daily Login claims, daily reset timing, six selected reward bundles, Day 7 Pet selection, and Studio-only virtual-clock testing.
- **Responsibilities:** Build snapshots from `DailyLoginState`; use the configured UTC+7 midnight boundary; validate CycleId/current day/claim date; choose six distinct single-reward bundles per cycle and retain them across reconnects; roll Pet rarity at 65% Rare / 30% Epic / 5% Legendary on Day 7; advance the cycle only after successful Pet commit; advance the Studio virtual clock without changing real server time.
- **Called by:** PlayerAdded/Removing lifecycle and DailyLoginRequest.
- **Dependencies:** DailyLoginConfig, ItemConfig, PetsConfig, PlayerDataService, RemoteContracts, Notification Remote.
- **Constraint:** Reward choice and claim authority stay on the server. Plus24h is Studio-only. Current profile provider is in-memory MockProvider, so durable cross-server/restart persistence is not available yet.

### FlagService
- **Owns:** Server-authoritative player status flags, their duration/stack/tick lifecycle, and their status VFX attachment lifecycle.
- **Responsibilities:** Apply/refresh/expire source-scoped Poison stacks and attach/remove the shared `PoisionPart` VFX on affected Player Hitboxes. Missing visual assets warn without preventing damage/flag processing.
- **Called by:** PlayerStateService and authoritative combat/effect modules.
- **Dependencies:** GameConfig, StatusEffectVfx, PlayerService, PlayerStateService, DamagePipelineService.

### QuestService
- **Owns:** Ten-step Daily Quest orchestration and the authoritative task lifecycle.
- **Responsibilities:** Select one task at a time within the current Step; track 24 total possible assignments across configured per-Step task counts; track Food, kill, round and actual Player HP damage metrics; build client snapshots; validate Claim/Skip AssignmentIds; apply the configured 90-second skip cooldown; issue the next task after cooldown/reconnect; preserve the independent Weekly reward flow.
- **Called by:** PlayerAdded/Removing lifecycle, QuestClaim/QuestSkip remotes, and EventBus gameplay events (DailyQuestFoodCollected, PlayerKilled, RoundCompleted, DamageDealt, DoTDamageDealt).
- **Dependencies:** QuestConfig, PlayerDataService, RemoteContracts, EventBus.
- **Constraint:** Quest progress and cooldown are server-authoritative. Each task claim and its reward are committed together through PlayerDataService; QuestService does not mutate Diamond balances directly. Direct/Bomb and DoT damage tasks use actual victim HP deltas supplied by DamagePipelineService.

### PlayerService
- **Owns:** Launcher pawn lifecycle and player-to-pawn mapping.
- **Responsibilities:** Spawn/despawn/respawn pawns, expose separate PhysicsRoot and Hitbox accessors, configure pawn weld/PrimaryPart ownership, alive checks, teleport support, avatar enforcement.
- **Called by:** RoundService, DamagePipelineService, MapService, MonetizationService.
- **Dependencies:** MapService, PlayerStateService.

### RoundService
- **Owns:** Round lifecycle state machine and arena participant roster.
- **Responsibilities:** Lobby → match start → active round → round end transitions; join/leave arena flow; round result trigger.
- **Called by:** Join/Leave remotes, lobby gate events, death/end events.
- **Dependencies:** MapService, PlayerService, PlayerStateService, LeaderboardService.

### MapService
- **Owns:** Active map selection and map resource indexing (spawns, gates, traps, zones).
- **Responsibilities:** Activate/generate map resources, expose world query APIs, route map-level debug/admin teleport.
- **Called by:** RoundService, PlayerService, FoodService, TrapService.
- **Dependencies:** Helper module (`MapLoader` legacy ownership), FoodService, TrapService.

---

## 2) Simulation Services

### LauncherService
- **Owns:** Authoritative movement/charge/release input pipeline and launch state.
- **Responsibilities:**
  - Validate `MoveRequest`, `StartCharge`, `ReleaseCharge`.
  - Manage movement/charge/recovery state transitions.
  - Emit launch/collision-relevant signals on EventBus (e.g., `LauncherLaunched`).
  - Keep movement and charge logic internally modularized (submodules); absorb removed MovementService/ChargeService logic.
- **Called by:** Client movement/launch remotes.
- **Dependencies:** PlayerService, PlayerStateService, RoundService, internal movement helper modules.
- **Constraint:** MUST NOT become a God Object; no combat resolution ownership.

### CollisionService
- **Owns:** Collision detection pass and collision candidate generation.
- **Responsibilities:** Resolve server-side player collisions and apply arena-boundary bounce/drag for uncontrolled launcher movement; emit standardized collision events. Generic tagged-wall SFX is handled locally by `CollisionClientScanner` and is not server-authoritative.
- **Called by:** Heartbeat loop and the `ReportCollision` remote.
- **Dependencies:** PlayerService, PlayerStateService, MapService, EventBus, LauncherService, CollisionValidation, RemoteContracts, RateLimiter, SoundManager.
- **Constraint:** Keep server collision/damage resolution separate from client-local cosmetic wall audio. Exclude player/launcher parts, food, traps, and other non-Wall categories from generic wall classification in the scanner.

### DamagePipelineService
- **Owns:** Final damage authority and damage rule enforcement.
- **Responsibilities:**
  - Single entry for applying player/environment damage.
  - Enforce Friendly Fire OFF via TeamService checks; only trusted Bomb damage calls may explicitly opt into friendly fire.
  - Handle kill attribution, assist context emission, and downstream EXP context events.
  - Apply knockback/effects and publish combat feedback.
- **Called by:** CollisionService, TrapService, SafeZoneService, LauncherAbilityService, BombService.
- **Dependencies:** PlayerStateService, PlayerService, TeamService, EventBus, shared balance/physics config, and flag APIs.

### SafeZoneService
- **Owns:** Shrinking safe-zone simulation and environment pressure.
- **Responsibilities:**
  - Visual + logical safe-zone shrink timeline.
  - Compute the outside-zone damage ramp from 0.5%/s to 5%/s, including the configured fixed-base damage component.
  - Forward environment damage events to `DamagePipelineService`.
- **Called by:** RoundService tick/phase orchestration.
- **Dependencies:** MapService, DamagePipelineService, EventBus.

---

## 3) Gameplay Services

### LauncherAbilityService
- **Owns:** Launcher passive/trigger ability orchestration.
- **Responsibilities (orchestrator only):**
  - Listen to LauncherService/EventBus signals (e.g., launch/hit events).
  - Delegate invisibility/clone and EXP buff state effects to `PlayerStateService`.
  - Delegate stun/heal/damage-side effects to `DamagePipelineService` or state APIs.
  - Never execute direct combat/state mutation outside delegated service APIs.
- **Called by:** EventBus signals from LauncherService and collision/damage flow.
- **Dependencies:** LauncherService signals, PlayerStateService, DamagePipelineService, EventBus.
- **Constraint:** MUST NOT directly modify combat or player state bypassing owner services.

### PetService
- **Owns:** Server-authoritative Pet ownership, equip/unequip, deletion, and upgrade mutations.
- **Responsibilities:** Validate owned Pet instance IDs, enforce equipped-slot rules, delete owned instances and any matching equipped-slot references, commit upgrades through PlayerDataService, and publish Pet lifecycle/result events.
- **Called by:** Pet inventory remotes and reward/grant flows.
- **Dependencies:** PlayerDataService, PetsConfig, PetsUpgradeConfig, EventBus.

### PetAbilityService
- **Owns:** Runtime orchestration of equipped Pet effects and active abilities, plus the centralized Heartbeat for Food DoT state.
- **Responsibilities:** Register Pet effect modules, maintain active effects per player, dispatch lifecycle hooks, and tick Food DoTs exactly once per Heartbeat even after the source Pet is unequipped. Own the equipped Phoenix `PlasmaBall` server loop: cooldown/target selection, spawn origin from shared `PetFollowLayout.GetFollowCFrame` (also used by ClientPetController), swept projectile movement, target revalidation, impact delegation, active projectile cap and lifecycle cleanup. Per-Pet `OnTick` remains available for active Pet behaviors.
- **Called by:** Pet lifecycle events and gameplay EventBus signals.
- **Dependencies:** PetsConfig, PetProgression, EffectUtil, FoodService, DamagePipelineService, PlayerService, PlayerStateService, PlayerDataService, RoundService, FlagService, EventBus and Workspace queries.

### FoodService
- **Owns:** Food entity lifecycle and food-type classification.
- **Responsibilities:**
  - Spawn/despawn/respawn food.
  - Classify food:
    - Mini Food = touch-based.
    - HP Food = combat-based resolution.
  - Expose recent-owner-damaged HP Food target queries for fallback acquisition, plus active HP Food lookup from a collision instance so a projectile is attributed to the actual Food it hits. Validate FoodId, active state, pending-destroy state and HP without exposing mutable `_foodEntries`.
  - Expose area-damage entry points that reuse the normal food damage/LastHit/reward path.
  - Publish reward intents/events only; no direct EXP grants.
- **Called by:** MapService load/resource activation, collision/touch hooks, PetAbilityService projectile impacts, BombService area blasts.
- **Dependencies:** MapService, PlayerService, EventBus, GrowthService (event route).
- **Constraint:** MUST NOT grant EXP directly; all EXP reward flow goes through `GrowthService`.

### GrowthService
- **Owns:** EXP and level progression event routing.
- **Responsibilities:**
  - Receive EXP intents from FoodService and Combat/DamagePipeline events.
  - Process assist EXP (50%) from combat context emitted by DamagePipelineService.
  - Apply progression through `PlayerStateService` only.
- **Called by:** EventBus (`FoodConsumed`, `DamageDealt`, `PlayerKilled`, assist events).
- **Dependencies:** PlayerStateService, EventBus.
- **Constraint:** MUST NOT directly depend on `TeamService`.

### TrapService
- **Owns:** Trap trigger handling and trap context generation.
- **Responsibilities:** Map trap interpretation, trap cooldowning, trap damage event emit to damage pipeline.
- **Called by:** CollisionService/MapService events.
- **Dependencies:** MapService, DamagePipelineService, EventBus.

### BombService
- **Owns:** Server-authoritative lifecycle of placed Bomb world models and their explosion visuals.
- **Responsibilities:**
  - Validate the existing consumable use request, place the Bomb from the server-resolved player root, and retain the owner for attribution.
  - Detonate after the configured fuse and use the Bomb's live RootPart position as the blast center.
  - Delegate player damage to DamagePipelineService and Food damage to FoodService; it does not own HP, kill, or reward mutation.
  - Spawn and clean up the Explosion Attachment and expanding VFX_ExplosionRing.
- **Called by:** ItemService after the existing ConsumeItem inventory transaction.
- **Dependencies:** ItemConfig, PlayerService, PlayerStateService, RoundService, DamagePipelineService, FoodService, and ReplicatedStorage asset prefabs.
- **Constraint:** No client-supplied position, damage, or radius is trusted.

### TeamService
- **Owns:** Team relationship model (party semantics), not combat resolution.
- **Responsibilities:**
  - Team creation/management with **max team size = 2**.
  - Relationship queries: `IsTeammate(playerA, playerB)`.
  - Provide relationship data for DamagePipelineService and indirect growth context.
- **Called by:** DamagePipelineService, RoundService/team UX flows.
- **Dependencies:** PlayerStateService.
- **Constraints:** Friendly Fire is OFF and enforced only by DamagePipelineService.

---

## 4) World Services

### World interaction ownership boundary
- World collision sensing remains in `CollisionService`.
- World hazards/zones are interpreted by `TrapService` and `SafeZoneService`.
- Map topology remains owned by `MapService`.

(Freeze note: no standalone WorldService module exists yet; ownership is intentionally distributed across the above world-facing services.)

---

## 5) Meta Services

### LeaderboardService
- **Owns:** End-of-round ranking pipeline and reward presentation sequencing.
- **Responsibilities:**
  - Winner/rank calculation from round completion context.
  - Rank display and reward distribution trigger (EXP/Gems).
  - Enforce **15-second delay** after round end before reward sequence execution.
- **Called by:** RoundService and EventBus round-end/death signals.
- **Dependencies:** RoundService, PlayerStateService, GrowthService/Meta reward adapters.

### MonetizationService
- **Owns:** Match monetization actions (respawn purchase, match buff purchase, prestige reset flow).
- **Responsibilities:** Validate and execute paid/free monetization requests through player-state APIs.
- **Called by:** monetization remotes.
- **Dependencies:** PlayerStateService, PlayerService.

---

## 6) Infrastructure Services

### EventBus
- **Owns:** Pub/sub backbone for decoupled cross-service communication.
- **Responsibilities:** Service event registration and event fan-out.
- **Called by:** All server services.
- **Dependencies:** None.

### RemoteContracts (shared infrastructure contract)
- **Owns:** Remote name registry and payload validators.
- **Responsibilities:** Centralized remote key consistency and input schema validation hooks.
- **Called by:** Services handling remotes.
- **Dependencies:** Shared constants/types.


## 8) Deprecated / Pending Review

### Deprecated
- Fixed `TeamRed/TeamBlue` auto-balance as primary team model (conflicts with team-size-2 design).
- Any direct EXP mutation from non-Growth services.
- Any Friendly Fire checks outside DamagePipelineService.

### Pending review (not core freeze blockers)

- Keep DamagePipelineService as the single damage authority; collision geometry is handled by CollisionService and shared collision utilities.
- Keep round-phase respawn behavior documented against the current RoundService and DamagePipelineService implementation.

### TeamService
- **Owns:** Team relationship domain.
- **Responsibilities:** Assign active round participants across White/Yellow/Blue/Red, validate team changes/capacity/cooldown, expose `IsFriendly(playerA, playerB)`, and neutralize Roblox team membership during Rage while retaining PlayerState.TeamId.
- **Called by:** DamagePipelineService, RoundService.
- **Dependencies:** PlayerStateService.

---

## World

### World ownership boundary
- Collision sensing: CollisionService.
- Hazard/zone logic: TrapService + SafeZoneService.
- Map topology/resources: MapService.

---

## Meta

### LeaderboardService
- **Owns:** End-of-round ranking and reward sequencing.
- **Responsibilities:** Maintain in-round ranks and scoreboard snapshots; obtain global top-progress profiles through PlayerDataService's active data provider.
- **Called by:** Round end flow.
- **Dependencies:** RoundService, PlayerStateService, GrowthService.

### MonetizationService
- **Owns:** Monetization actions (respawn purchase, match buff purchase, prestige reset).
- **Responsibilities:** Validate and execute monetization remotes against player state APIs.
- **Called by:** Monetization remotes.
- **Dependencies:** PlayerStateService, PlayerService.

---

## Infrastructure

### EventBus
- **Owns:** Pub/sub messaging for service decoupling.
- **Responsibilities:** register/listen/dispatch events.
- **Called by:** All services.
- **Dependencies:** none.

### RemoteContracts
- **Owns:** Remote name registry and validators.
- **Responsibilities:** single source for remote contract keys + payload validation hooks.
- **Called by:** Remote-owning services.
- **Dependencies:** Shared constants/types.

---

## Frozen Consolidation Decisions
- LaunchershotService ownership merged into LauncherService.
- MovementService removed (absorbed by LauncherService internal module).
- ChargeService removed (absorbed by LauncherService internal module).
- SkillService removed:
  - Attribute upgrade ownership → PlayerStateService/GrowthService boundary.
  - Ability toggle ownership → LauncherAbilityService.


---

## Deprecated / Pending Review

### Deprecated
- Fixed TeamRed/TeamBlue auto-balance as primary team model.
- EXP mutation from non-Growth services.
- Friendly-fire checks outside DamagePipelineService.

### Pending Review




## Pet Ability Ownership (updated 2026-10-20)

Pet effects and active abilities are orchestrated by `PetAbilityService`. `LauncherConfig` defines Launcher base stats; Pet definitions in `PetsConfig` identify active abilities, effects, and passive stat modifiers. Pet model presentation is handled client-side by `ClientPetController`; damage, effects, and target validation remain server-authoritative.


### Online Reward persistence caveat
- `OnlineRewardState` belongs to the PlayerDataService profile schema. The current runtime provider remains `MockProvider` (in-memory), so durable cross-server reconnect persistence is not available until a production/durable provider is wired. Do not describe profile-schema support as proof of DataStore persistence.
