# 🔥 SLING ARENA – GAME DESIGN SPECIFICATION (Code-Verified)
_Last audited against source: `SirLiuLeu/Devs-2026-SlingArena` (main), 2026-08-29._

This document is the **single source of truth** for gameplay rules during feature development and bug fixing. Every rule below has been checked against the actual Luau source under `src/`. Anything the source does not support has been **removed** rather than carried forward from the previous draft. Anything the source contradicts is called out inline and collected in **Section 13 — Inconsistencies / Needs Alignment**.

Legend used throughout:
- ✅ **Verified** — confirmed directly in source.
- ⚠️ **Partially implemented** — some supporting code exists, but the full behavior described does not run end-to-end.
- ❌ **Not implemented** — referenced in docs/config but no runtime code executes it.

---

# 0. DESIGN GOAL

* Genre: Survival Physics Arena (round-based, up to solo/duo play)
* Core Experience: Farm Food to level up; use physics-based Launch collisions to push opponents into hazards or the shrinking Safe Zone
* Core Feeling: **Launch → Impact → Bounce → Slide** should feel strong and responsive
* Philosophy: Skill & positioning over raw stat checks

# 1. CORE GAME LOOP

* **Lobby:** select Launcher / Pets, open Shop, Spin
* **Join Arena:** player enters the map and is switched into `Launcher` mode
* **Mid Round:** farm Food, level up, fight, use traps
* **Late Round:** Safe Zone shrinks to minimum radius → `FinalPhase`
* **End:** last player alive wins; round resets, all players return to Lobby

---

# 2. ROUND LIFECYCLE

Round states (`GameStates.MapRoundState`), verified in `RoundService.lua`:

**Lobby → Awaits → EarlyGame → FinalPhase → RoundEnd → PostRound**

## 2.1 Lobby

* Players are not counted as "in the arena" (`LocationState = Lobby`).
* Round state returns to `Lobby` whenever the arena empties out (0 players in `Awaits`/`EarlyGame`), which also resets `_roundTimer` to 0.

## 2.2 Joining the Arena

* `RoundService:JoinArena(player)`:
  * Requires the player's authoritative `LocationState = Lobby`; there is no 30-second rejoin cooldown.
  * During `Lobby`/`Awaits`, immediately spawns the joining player into the selected Arena map while keeping the Lobby Gate discoverable. The player receives `LocationState = Arena` and `RoundParticipationState = Awaiting`.
  * During an active round, an eligible new joiner is spawned into the current Arena and marked `Playing`.
  * Lobby/Arena transitions share a per-player `ArenaTransition` token bucket to prevent spam without imposing a long rejoin lock.
  * If the round was in `Lobby`, the first successful Arena join transitions it to `Awaits`.

## 2.3 Awaits

* Purpose: preparation window before combat starts; the countdown begins when the first player successfully joins Arena.
* Players may freely choose Lobby or Arena during this phase. Leaving Arena is permitted only in `Awaits`; the Home/Leave controls are hidden after EarlyGame begins, and the server rejects every LeaveArena request during EarlyGame/FinalPhase/RoundEnd/PostRound.
* Players still in Lobby are not round participants. Arena players use `RoundParticipationState = Awaiting`; when the timer expires or the Start control is used, they become `Playing` and the round begins immediately.
* If the last Arena participant leaves or disconnects during Await, the pending round is abandoned and state returns to Lobby. Rejoining is allowed after the short ArenaTransition rate limit.

## 2.4 EarlyGame

* Trigger: **`MIN_PLAYERS_TO_START = 3`** players present in the arena (`RoundService.lua`). ✅
* On entry, the Safe Zone begins shrinking (`SafeZoneService`).
* ⚠️ No code path applies a distinct "100% EXP" multiplier for this phase specifically — EXP math is round-state agnostic (see §2.3).

## 2.5 FinalPhase

* Trigger: `SafeZoneService:IsAtMinimumRadius()` becomes true while in `EarlyGame` (or via the debug `+1 Minute` tool forcing the check). ✅
* On entry: `RoundService:_setState(FinalPhase)`.
* ❌ No respawn-disable or "new team creation disabled" logic is tied to entering `FinalPhase`. `DamagePipelineService:HandlePlayerDeath` still calls `RespawnAfterDelay(player, 3, ...)` during `FinalPhase`; see §13 for the current behavior.
* What **is** real: dying while in `Launcher` mode, or dying at all while the round state is `FinalPhase`, permanently forces the player into `Human` mode for the rest of the match (`PlayerStateService:RecordDeath`) — see §4.

## 2.6 RoundEnd

* `ROUND_END_RESULTS_SECONDS = 15` (`RoundService.lua`). ✅
* Flow: determine winner and grant placement rewards → keep arena players controllable throughout the 15-second results window → transition to `PostRound`.
* Launcher control remains available in `RoundEnd`, but Player-to-Player HP damage and Player-to-Player DoT are rejected. Food can still take damage and respawn; consuming Food in this phase does not grant EXP, Progress Points, Daily Quest progress, Diamonds, or Gift Boxes.
* Win condition: last player alive (checked while round state is `EarlyGame` or `FinalPhase`).

## 2.7 PostRound

* Players return to Lobby; round/map/food/temporary-flag state resets; next round prepared.

---

# 3. CHARACTER CONTROL MODES — HUMAN vs LAUNCHER

Backed by `GameStates.PlayerMode` (`Human` | `Launcher`) and `PlayerStateService`.

## 3.1 Mode Switching

* **On joining the Arena:** the player's active mode resolves to `Launcher`, **unless** they are currently forced into `Human` (`ShouldForceHuman`). (`RoundService:JoinArena` → `PlayerStateService:ResolveArenaSpawnMode`)
* **On death:** `PlayerStateService:RecordDeath(player, roundState)` sets `ActivePlayerMode = Human` and `ForcedHuman = true` immediately if either:
  * the player died while in `Launcher` mode (Human characters can now take damage and respawn repeatedly, see below), **or**
  * the current round state is `FinalPhase`.
  * The **visible pawn respawn** (the character model actually reappearing) happens on a **3-second delay** via `PlayerService:RespawnAfterDelay(player, 3, ...)`, spawned in whatever mode `ActivePlayerMode` now holds. ✅ This matches the intended "3-second delay before reverting to Human" behavior, though technically the *state flag* flips immediately at the moment of death and the delay only gates the *pawn respawn*. See §13.

## 3.2 Human Mode Capabilities

Confirmed via `IsHuman()` gates across services:

| Capability | Human Mode |
|---|---|
| Standard movement | ✅ Allowed |
| Charge / Launch | ❌ Blocked (`LauncherService.lua`) |
| Take damage from enemy Launchers and their Pets | ✅ Allowed during combat, subject to the existing team/friendly-fire rules |
| Take damage from Lava and Bombs | ✅ Allowed through the shared damage pipeline |
| Safe Zone ring damage | ✅ Allowed, but Human receives only 10% of normal ring damage (90% reduction) |
| Deal direct Launcher combat damage | ❌ Blocked; Human cannot charge or launch |
| Human HP | Fixed at 5,000; Launcher/Pet/HP buffs do not change this value |
| Respawn after Human death | ✅ Unlimited, using the existing 3-second respawn delay; does not add match deaths or award a PlayerKill |
| Consume Common Food | ✅ Allowed |
| Consume HP-based Food (Uncommon/Rare/Epic/Legendary) | ❌ Blocked — these require a valid attack (`RequiresLaunching`), which Human mode cannot perform (`FoodService.lua`, `CollisionValidation.lua`) |

## 3.3 Launcher Mode

* Full gameplay: movement, charge, launch, combat, all Food types, Pet effects.
* `PetAbilityService` orchestrates equipped Pet effects. Effects are active only while the player is in Launcher mode; switching to Human stops/deactivates those effects, which may be reactivated on the next Launcher spawn.

---

# 4. LAUNCHER SYSTEM

## 4.1 Current Launcher Roster (`LauncherConfig.lua`)

The current runtime catalog defines five Launchers: `Normalduck`, `Kingduck`, `Witchduck`, `Drakeduck`, and `Shielduck`. The future catalog size is not fixed; use `LauncherConfig` lookup helpers instead of assuming a permanent count.

| ID | Role | maxHP | baseDamage | armor | regen | speed | launchPower | control | launchSpeed | reflectDamage | weight |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `Normalduck` (default) | Balanced | 16,000 | 1,000 | 0 | 1.0 | 16 | 1.00 | 1.00 | 100 | 0.05 | 100 |
| `Kingduck` | Tank | 28,000 | 700 | 0.30 | 1.4 | 12.5 | 0.85 | 0.90 | 65 | 0.12 | 130 |
| `Witchduck` | Speed | 11,000 | 650 | 0 | 0.8 | 22 | 1.05 | 1.30 | 110 | 0.03 | 80 |
| `Drakeduck` | Burst | 13,500 | 1,650 | 0 | 0.9 | 15 | 1.20 | 0.95 | 90 | 0.08 | 115 |
| `Shielduck` | Defense | 23,000 | 850 | 0.22 | 1.2 | 14 | 0.90 | 0.95 | 80 | 0.10 | 120 |

* A Launcher owns base stats, size, movement profile, and launch profile.
* A Launcher does **not** own combat status effects (Stun, Slow, DoT, etc.); Pet effect modules and the damage/flag services handle those behaviors (§5–6).

## 4.2 Star & Level Scaling (`LauncherStatResolver.lua`)

* **Star multiplier:** `1 + (star - 1) × 0.08` — i.e., **+8% per star**.
* **Owned Launcher level multiplier:** `1 + (level - 1) × 0.03`; the resolver applies it to maxHP, baseDamage, regeneration, and launchPower.
* **Round-scoped Player Level multiplier:** `1 + (PlayerLevel - 1) × 0.01`; it applies only to Launcher base maxHP and baseDamage before Pet stats are added. There is only one Player Level. It starts at 1 when joining a new RoundId, can gain EXP during Awaits/EarlyGame/FinalPhase, survives respawn and same-server leave/rejoin within that RoundId, and resets to 1 with 0 EXP after round results or when an empty Arena abandons the round. Owned Launcher inventory level remains independent.
* ❌ **The "3 identical Launchers → +1★" fusion mechanic has no implementation anywhere in the codebase.** The `star` field exists on owned-launcher data and the multiplier math is real, but nothing sets or increments `star` at runtime except hardcoded seed/mock data. See §13.
* ⚠️ Mock/seed data (`MockData.lua`) contains a `star = 4` entry, exceeding the design intent of a 3★ cap, and references launcher IDs (`FireLauncher`, `PetrifyLauncher`, `VacuumLauncher`) that **do not exist** in `LauncherConfig.Types`. Treat these as stale fixtures, not canonical content.

## 4.3 In-Match Level-Up

* No direct stat-adjustment UI during a match; leveling is driven purely by EXP from Food/kills (§6).

---

# 5. PET SYSTEM (`PetsConfig.lua`, `PetService.lua`, `PetAbilityService.lua`)

## 5.1 Ownership and equipped slots

- `PetsConfig.lua` is the Pet catalog keyed by `abilityId`. This same AbilityID is used for owned Pet data, progression, descriptions, animations, Shop and runtime dispatch; `modelName` is only the visual asset name.
- `PlayerDataService` owns server-side `OwnedPets` and `EquippedPets` data. Pet ownership and equip requests are instance-based: the client supplies an `instanceId`, and `PetService` validates that the instance belongs to the player.
- The runtime profile has two equipped Pet slots. `PetService` owns equip, unequip and upgrade mutations; Pet model presentation is handled separately on the client. On profile normalization, old slots 1–2 are preserved; the old third-slot Pet is unequipped but remains in `OwnedPets`. An explicit request for slot 3 is rejected.

## 5.2 Upgrade progression

- Pet max level is 50. Base HP/Damage increase by a linear +5% of base per level through level 50 (3.45x at level 50). Existing ability values at levels 1/5/10/15/20 are preserved; levels 25/30/35/40/45/50 each add one sixth of the remaining 20% of each configured range. Ability stats remain unchanged between milestones. Ability parameters use per-Ability Level1/Level50 targets; cooldowns and discrete projectile-speed unlocks retain explicit settings.
- Upgrade cost is `50 × currentLevel × rarityMultiplier`; Common/Rare/Epic/Legendary retain multipliers 1.0/1.25/1.6/2.0.
- `PetsUpgradeConfig.lua` owns Pet-level normalization and upgrade-cost/stat-growth rules. `PetService` delegates the authoritative upgrade commit to `PlayerDataService`.
- Upgrade requests include the expected current level (1–50) so the server can reject stale requests. The client preview is informational; it does not determine the upgrade result or cost.

## 5.3 Ability/effect ownership

- `PetAbilityService` orchestrates equipped Pet effect modules and dispatches their lifecycle hooks, including `OnInit`, `OnLaunch`, `OnCollision`, `OnTick`, `OnAttack` and `OnDestroy`.
- The Pet Definition has one canonical `abilityId`; there are no separate `PetId`, `type`, `effectId` or `activeAbilityId` identity fields. `PetsConfig.LegacyPetDefinitionIdAliases` is migration-only and must never be used for current catalog lookups. `PetAbilityService` registers lifecycle modules by AbilityID only when an ability needs tick/collision/launch hooks. Pure stat and conditional abilities are handled by `PetStatResolver` and `DamagePipelineService`. Current Pets do not use a click-triggered SkillButton. Same-named Equipment assets/config entries are a separate system and are not Pet identifiers.
- Server services remain authoritative for damage, flags, cooldowns, target validation and projectile hit resolution.
- `IronBody` is the Elephant Pet and applies its level-scaled `damageMultiplier` to incoming direct and DoT damage in `DamagePipelineService` (0.80 remaining at level 1, 0.55 at level 50). Duplicate copies add their full reduction percentages; two level-1 copies reduce damage by 40%.
- `AbsorbShield` is the Unicorn Pet and absorbs up to 2,500 damage per 15-second cycle. Duplicate Unicorns contribute their full capacity to the same owner-level shield cycle (5,000 total for two). The shield is bypassed for LavaTrap and SafeZone ring damage; IronBody mitigation remains separate.
- Duplicate Pet instances with the same AbilityID are allowed across the two equip slots. Passive/stat bonuses aggregate 100% + 100%: multiplicative bonuses add relative to the baseline (two +10% bonuses resolve to +20%), Lifesteal percentages add, and Titan's weight/geometry/knockback attributes are recomputed across all equipped Titan instances. Existing physical caps remain in PlayerService.
- Active Pet runtime is keyed by Pet instanceId, so each duplicate Phoenix has its own projectile loop/cooldown and each duplicate Poison Pet owns an independent five-tick sequence.
- `IdleStealth` and its stationary-invisibility lifecycle module are retired. Version-3 migration maps old Elephant `AbsorbShield` ownership to `IronBody` and old Unicorn `IdleStealth`/`ShadowCloak` ownership to `AbsorbShield`.

## 5.4 Pet visuals and projectiles

- Nearby Pet models are rendered locally by `ClientPetController` and range-gated through `PetRenderConfig`; the server replicates equipped Pet identity rather than welding Pet models to every pawn.
- The former PlasmaCannon/SlowBlaster remote and client-renderer pipeline remain retired. Phoenix has a separate server-authoritative Pet ability with canonical AbilityID `PlasmaBall`; the model identity remains `Phoenix`. Version-4 profile migration converts old Phoenix `Burn` / `Fire` / `GhostFlame` records without changing instance IDs, Pet level or equipped slot.
- `PlasmaBall` fires every 3 seconds at a homing speed of 15 studs/second with a configured 12-per-second turn response for 1,500 raw impact damage and a 10-second maximum projectile lifetime. Each equipped Phoenix instance owns its own projectile loop and cooldown. Phoenix autonomously selects the nearest active HP-based Food within 40 studs. A Player becomes the preferred target only after the owner deals actual Player HP damage; that target lock lasts 5 seconds and refreshes on further actual damage. A newly locked Player can retarget an already travelling projectile. Invalid, dead, friendly or out-of-range Players are not selected; targeting falls back to active HP Food. The target range and projectile lifetime are config-owned, with the same values at every progression milestone.
- Projectile spawn, movement, target revalidation and impact are server-authoritative. The server and ClientPetController use the same `PetFollowLayout.GetFollowCFrame` calculation (PhysicsRoot/`LauncherMovementAttachment`, slot spacing, follow height and distance). At Cast, both add `PetRenderConfig.CastLiftHeight` (5 studs), so PlasmaBall spawns at the visible Phoenix apex rather than at its idle follow pivot; target-facing rotation does not alter the spawn position, and there is no server-only muzzle offset. Phoenix follow position has no client-only bob/sway. Swept Spherecast prevents high-speed tunneling and skips active Common Food Models. The server steers toward the target's latest position each Heartbeat. For an enemy Player, damage is allowed only when the projectile center enters a 4-stud radius around `Hitbox.Position`; a swept segment/sphere intersection finds the exact first entry point, and the Player model is excluded from the broad body-boundary cast to prevent early hits. The sweep is limited to that entry point, so an active HP Food or world obstruction encountered first still wins. HP Food targets and HP Food intercepting a Player-directed shot retain physical collision damage. Player impacts use `DamagePipelineService` with reflect retaliation suppressed for Pet-originated damage, and HP Food impacts use `FoodService` so normal attribution, rewards and respawn apply. The active projectile cap is one per Phoenix.
- `PetVisualSignal` replicates a temporary target position for the Phoenix Cast animation/facing only; the client keeps Phoenix in its current follow slot, lifts it 5 studs total and rotates it in place toward the target without orbiting around the owner. It does not grant the client authority over projectile targets or damage.
- Generic `GameConfig.FlagConfig.Burn`, FlagService Burn status lifecycle, and Launcher Fire/Burn DoT remain separate and unchanged. The old Phoenix `Burn.lua` DoT Pet module is removed.

## 5.5 Legacy Equipment documentation

The old Equipment catalog, `EquipmentService`, `EquipmentEffectService`, and Equipment model-attachment instructions no longer describe the current runtime. Use the Pet services/configuration above and verify any proposed ability against current source before treating it as implemented.

# 6. FLAG SYSTEM (`FlagService.lua` + `GameConfig.FlagConfig`)

Flags are modifiers layered on top of a player's core `MovementState`. Real, code-backed flag set:

| Flag | Duration | Notes |
|---|---|---|
| `Invulnerable` | 30s default | Blocks damage and DoT |
| `Petrify` | 5s | Interrupts charge; removes any active `Stun` on application; blocks new `Stun` while active |
| `Stun` | 5s | Interrupts charge; cannot be applied over an active `Petrify` |
| `Slow` | 3s | −25% move speed (`SlowAmount = 0.25`), not stackable |
| `Burn` | 4s | 250 dmg/tick every 1s, 1.5s post-knockback tail |
| `Poison` | Shared generic flag defaults remain 150 dmg/tick every 1s; Snake Pet uses five sequential 250-damage ticks at 0.5s intervals, starting after 0.5s. Each Pet instance owns its own sequence. |
| `PoisonTrap` | 5s, stacks to 5 | Source-scoped (per source) |

| `HPRecovering` | 3s | 1,000 heal/tick every 0.5s (used by HP Potion, see §7.2) |
| `EXPBoosted` | 300s | +30% EXP; can be consumed in any round state; preserved through round-start and respawn resets |
| `DamageBoosted` | Until RoundEnd (server-owned round scope) | +20% damage in Human and Launcher modes; Arena participant only during Await/EarlyGame/FinalPhase; survives respawn and round-start reset |
| `HPBoosted` | Until RoundEnd (server-owned round scope) | +30% MaxHP in Human and Launcher modes; Arena participant only during Await/EarlyGame/FinalPhase; survives respawn and round-start reset; HP ratio is preserved when applied/removed |
| `LuckBoosted` | +180s per use | Guarantees 100% Diamond drop from eligible HP Food; chance does not stack, re-use adds three minutes; survives round/respawn flag resets |
| `Invisible` | Explicit duration only (no default in `FlagConfig`) | Available through explicit server flag APIs; the legacy LauncherAbilityService stealth path is retired |

* Freeze/Petrify precedence: applying `Petrify` clears an active `Stun`; applying `Stun` while `Petrify` is active is rejected.
* Any flag with a configured `DamagePerTick` is gated by `dotAllowed`, which only permits DoT ticking while round state is `EarlyGame` or `FinalPhase` (not `Lobby`/`Awaits`/`RoundEnd`).

---

# 7. FOOD SYSTEM (`ServerScriptService/Config/FoodConfig.lua`)

`FoodConfig.lua` is source-controlled at `src/ServerScriptService/Config/FoodConfig.lua` and is consumed by `FoodService`. There is no `src/ReplicatedStorage/Shared/Config/FoodConfig.lua` in the current repository tree.

## 7.1 Spawn Points

* Each manually placed `FoodSpawn` BasePart is one pivot marker. FoodService uses its pivot and ignores the marker's dimensions.
* `FoodConfig.SpawnRadius = 20` defines the default circular X/Z spawn boundary around Mid/Edge marker pivots. These zones use the configurable `SpawnGridDivisions = 3` by 3 layout, producing nine equal cells (about 13.33 × 13.33 studs each) inside a 40-stud-diameter bounding circle.
* `FoodConfig.ZoneSpawnOverrides.CenterZones` configures Center markers as a 1-row × 2-column layout with a 10-stud circular radius. Each Center marker therefore owns exactly two Food slots; Mid/Edge markers continue to own nine each.
* Every configured cell owns exactly one Food slot. FoodService randomly samples an X/Z position inside its rectangular cell and rejects samples outside that zone's circular radius. When a Food Hitbox fits inside its cell, the random range is reduced by half its X/Z size to keep adjacent cells separated. A Hitbox larger than the cell triggers a warning because neighboring cells may overlap.
* Each slot independently rolls a rarity using the parent zone's `FoodConfig.ZoneWeights`. If that rarity has multiple available models in `TypePools`, one model is selected uniformly at random. Mid/Edge weights therefore apply per slot, not per marker; Center slots use the existing Center weights. Missing model pools are excluded and the remaining positive weights are normalized.
* Common Food and HP-based Food (Uncommon/Rare/Epic/Legendary) can coexist around the same pivot. Common Food keeps the marker's Y coordinate; HP-based Food receives an additional 1 stud of world-space Y height.
* Each slot respawns independently using its selected Food definition's `RespawnTime` (Common is 10s; current HP-based Food is 30s). Its selected Food type and cell assignment remain fixed across respawns; only its random position within that cell changes. The scheduler continues to process ready HP-based slots before Common slots.
* FoodService does not raycast for ground support or perform general obstacle avoidance. Map authors must position FoodSpawn pivots clear of walls, traps, and other obstructions.
* HP-based Food collision damage uses validated `ClosingSpeed = max(0, (V_attacker - V_food) · Normal)`; tangential travel speed does not inflate damage.

## 7.2 Food Types

| Food | Type | HP | EXP | Heal | Diamond Chance | Diamonds | Touch-only? |
|---|---|---|---|---|---|---|---|
| CommonRed/Green/Blue | Common | — | 50 | 20/15/10 | 0% | 0 | ✅ Yes |
| UncommonIce | Uncommon | 3,000 | 25 | — | 20% | 1 | ❌ Requires attack |
| RareAmber | Rare | 5,000 | 45 | — | 32% | 1 | ❌ Requires attack |
| EpicViolet | Epic | 8,000 | 70 | — | 48% | 2 | ❌ Requires attack |
| LegendaryGold | Legendary | 12,000 | 120 | — | 72% | 3 | ❌ Requires attack |

* Common Food disappears on touch; HP Food requires a valid Launch/attack hit and is destroyed only when its HP reaches 0.
* HP Food Diamond drop chances are multiplied by four. Kill rewards use the existing per-victim 60-second diminishing-return window (40 Diamonds for the first kill, 20 for the second, 0 for subsequent repeated kills in the window). Round-end rewards are granted only to Arena participants and combine a 300-Diamond participation amount, up to 400 Diamonds from round score, and a placement bonus (1st: 300; 2nd: 200; 3rd: 100; other placements: 50). These are tuning values intended for runtime balance testing.

## 7.3 Zone Spawn Weights (`ZoneWeights`)

| Rarity | Mid Zones | Edge Zones | Center Zones |
|---|---|---|---|
| Common | 70% | 65% | 0% |
| Uncommon | 15% | 15% | 0% |
| Rare | 10% | 10% | 0% |
| Epic | 5% | 5% | 70% |
| Legendary | 0% | 5% | 30% |

# 8. ECONOMY & PROGRESSION

## 8.1 EXP

* `LevelConfig.RequiredExp(level) = 24 + 0.8 × level + 50`, where the +50 flat requirement bonus is `BalanceConfig.LevelRequiredExpFlatBonus`.
* `LevelConfig.MaxLevel = 100` for the current round-scoped Player Level. With the flat bonus, the curve requires 8,374 cumulative EXP to reach Level 80 and 11,286 to reach Level 100; excess EXP is cleared at the cap.
* Player Level/EXP are not persistent profile progression. Lobby players cannot gain Round EXP; valid progression is scoped to the current RoundId and resets after results or an abandoned empty Arena. Direct Experience consumables remain restricted to a valid round; timed EXP, Damage, and Luck buffs can be consumed in any round state, and the timed flags survive round-start/respawn resets. An EXP boost consumed in Lobby/Awaits does not create Round EXP until progression is valid. Online Reward is a server-authoritative Diamonds/item reward path; it does not grant Round EXP.
* Kill EXP: a flat **`BalanceConfig.KillExp = 120`** is granted to the killer (`GrowthService`), **not** "50% of the target's lost EXP" as previously documented. ⚠️ See §13.
* ❌ **No EXP-loss-on-death penalty is applied anywhere.** `PlayerStateService:TryApplyExpPenalty` and `DamagePipelineService:ApplyExpPenalty` exist as functions, but `HandlePlayerDeath` never calls them. The "lose 30% EXP on death" rule from the previous doc does not run in the current codebase.

## 8.2 Diamonds

* The 3-Leaf Clover applies `LuckBoosted` for 180 seconds per use. Reuse adds another 180 seconds but does not increase the chance tier. While active, eligible HP Food Diamond rolls are guaranteed at 100%; fixed Diamond amounts and Player Kill/Quest/GiftBox rewards are unchanged.
* `PlayerDataService` is the sole authoritative Diamonds ledger (via `PlayerStateService:SpendDiamonds`/reads).
* Diamond income has three active round sources: the fourfold HP Food drop chance (§7.2), per-kill Diamonds with the existing anti-repeat multiplier, and round-end participation + score + placement rewards.
* Current round reward tuning is 300 participation Diamonds, up to 400 from round score (1 Diamond per round point), placement bonuses of 300/200/100/50, and 40 Diamonds per eligible kill (the second kill of the same victim in 60 seconds receives 20; later repeats receive 0). Runtime tests should verify whether this reaches the intended average of about 1,000 Diamonds per round before increasing these values.
* `LevelConfig.StartingDiamonds = 1000`.

## 8.3 Size Growth — ⚠️ Two Conflicting, Unused-vs-Used Formulas

* `PlayerStateService:ComputeSize(level)` implements `BaseSize + level × 0.08` — **this function is never called anywhere in the codebase.** Dead code.
* The formula actually applied to runtime state (`state.Size`, in `PlayerStateService`) is: `BaseSize × (1 + (Level - 1) × 0.03) × ScaleMultiplier` — i.e., **+3% size per level**, matching the Launcher stat growth rate (§4.2), not a square-root curve.
* Neither formula matches a `sqrt(Level) × 0.08` shape from earlier drafts of this document. Use the **+3%/level, multiplicative with ScaleMultiplier** formula as the authoritative one.

## 8.4 HP Potion — ⚠️ Two Conflicting Definitions

* `BalanceConfig.HpPotionHealAmount` / `HpPotionCooldown` are fallback values; they now match the live `ItemConfig` values (1,000 HP per tick / 3 seconds). `ItemConfig.GetById("hp_potion")` remains the active source in normal play.
* The real, live HP Potion (via `ItemConfig.Items` → `HPRecovering` flag): **1,000 HP every 0.5s for 3s (up to 6 ticks = 6,000 total HP)**, on a **3-second** cooldown (`useCooldown = 3`). Healing is clamped at MaxHP.
* `LevelConfig`/`PlayerStateService` starting inventory: `DefaultHpPotions = 25`.

## 8.5 Launcher passive regeneration

* `LauncherStatResolver.Resolve().regen` is a percentage of MaxHP restored per regeneration tick, not HP/s. The current base Launcher rates are Normal 1.0%, King 1.4%, Witch 0.8%, Drake 0.9%, and Shield 1.2%.
* Passive Launcher regeneration runs only for living Launcher-mode players in EarlyGame/FinalPhase. The player must be in Idle and have total AssemblyLinearVelocity at or below 1 stud/s continuously for 3 seconds; the first heal then occurs, with subsequent ticks every 5 seconds.
* Each tick heals `MaxHP × regen / 100`, clamped by MaxHP. Movement, non-Idle states, damage, death, mode change and leaving combat phases reset/stop regeneration. The UI displays `% MaxHP / 5s`, not HP/s.

## 8.6 Snake Poison

* Snake AbilityID `Poison` applies exactly five sequential 250-damage ticks every 0.5 seconds, beginning after 0.5 seconds (1,250 total damage per collision sequence). Player and HP Food DoT are capped at five executed ticks and catch up overdue ticks after a delayed Heartbeat. Re-hitting with the same Pet restarts that Pet's sequence; different equipped Poison Pet instances own independent sequences.
* Player and HP Food Poison use the `ReplicatedStorage.Assets.EffectVfx.PoisionPart` Part and its `Poision` Attachment. Player VFX attaches to either the Launcher Hitbox or Human Character Hitbox; Food VFX attaches to the HP Food Hitbox. FoodId validation prevents a DoT from persisting when FoodService reuses a pooled model.

---

# 9. SAFE ZONE (`SafeZoneConfig.lua` + `SafeZoneService.lua`)

## 9.1 Shape & Shrink Timeline

* `StartRadius = 300`, `MinRadius = 0`, full shrink duration `ShrinkDurationSeconds = 600` (10 minutes).
* Relocation: when shrink progress crosses `RelocationScaleThreshold = 0.7`, the zone's center may relocate over `RelocationDurationSeconds = 10`; tracked via the `IsRelocating` attribute. This is independent of normal radius shrinking.

## 9.2 Outside-Zone Damage — ⚠️ Numbers Corrected

Real ramp (`SafeZoneService.lua` constants), not the "1%/s → 10%/s" figure from the earlier draft:

* Starts at **0.5%/s**, increases by **+0.5%** every **30 seconds**, capped at **5%/s** (`DAMAGE_START_PERCENT=0.5`, `DAMAGE_PERCENT_STEP=0.5`, `DAMAGE_STEP_INTERVAL=30`, `DAMAGE_MAX_PERCENT=5`).
* Damage per tick = `(CurrentHP × percent/100) + (15,000 × percent/100)` — i.e., there is a large **fixed base component** (`DAMAGE_FIXED_BASE = 15000`) added on top of the HP-percentage component. This makes zone damage considerably more punishing than a pure percent-of-HP tick.
* Ticks once per second (`DAMAGE_TICK_INTERVAL = 1`).

## 9.3 Traps (`TrapConfig.lua`)

Only **LavaTrap** is supported by the current runtime. `TrapService` detects contact exclusively through `Workspace.Maps.ArenaMap.Traps.LavaTrap.Lava_Hitbox`; the visual part is not a damage surface.

| Trap | Behavior | Details |
|---|---|---|
| LavaTrap | Contact-ramp damage | First tick deals 100 damage; each 0.3s contact interval adds 100 damage, capped at 2,000 per tick and held at that cap for every later tick. The server checks exact oriented-box intersection and sweeps the previous-to-current Root path every 0.05s using projected Root extents. Detection tolerance is 0.15 studs; contact must remain absent for 0.12s before the ramp stops and resets. Lava applies damage only: no Burn flag/VFX, Slow, or popup. |

`LavaTextureAnimator.client.lua` moves the `LavaTexture` offsets locally and slowly, without server-side texture replication.
---

# 10. TEAM SYSTEM — four-team selection and Rage textures

- `TeamService` assigns active-round participants across `White`, `Yellow`, `Blue`, and `Red`; each team is capped at 10 players. `PlayerState.TeamId` is canonical and is synchronized to Roblox `Player.Team` while team play is active.
- The Studio-authored `StarterGui.TeamSelectionGui` toggles `TeamPopupFrame`, displays current counts, and sends team changes through `ChangeTeam`. Server validation enforces active-round timing, a 30-second successful-change cooldown, and team capacity.
- Rage/FFA activates at 480 elapsed round seconds. Roblox team membership becomes neutral, but `PlayerState.TeamId` remains for presentation/history and `IsFriendly` returns false for distinct players.
- `LauncherTextureConfig` provides shared texture slots for White, Yellow, Blue, Red, and Rage. Replace the five `rbxassetid://0` placeholders with uploaded texture IDs. The same config is applied to all equipped Launcher visuals.
- `DamagePipelineService` remains the authority for direct damage and friendly-fire checks; `CollisionService` incorporates Titan's effective weight multiplier into collision knockback.
- `Assets.Prefabs.PlasmaBall` is required by the current Phoenix `PlasmaBall` Pet ability and must be present as a Model with at least one BasePart. `Assets.Prefabs.SlowBall` remains a legacy unused Studio asset.

---

# 11. PHYSICS & COLLISION AUTHORITY

These architectural rules are verified in source and remain accurate:

* Movement uses `LinearVelocity` + Attachment-based constraints; the server owns `PlaneVelocity`, constraint `Enabled` state, and movement-state transitions. Clients must not run their own authoritative movement constraint.
* Rotation uses `AlignOrientation`; only `LauncherService` may write the authoritative `AlignOrientation.CFrame` on the server.
* All physical constants live in `PhysicsConfig.lua` — do not hardcode physics numbers in service logic.
* Collision is event-driven (`Client Detects → Client Reports → Server Validates → Server Resolves → Replicate`), not fixed-interval polling.
* Server validation is centralized in `CollisionValidation.lua` — do not duplicate manual distance/sweep checks in individual services.
* Rate limiting (`RateLimiter`) and hit deduplication (`HitCooldownDedupe`) are mandatory parts of combat validation.
* Bounce/depenetration geometry is in `CombatCollision.lua`; damage calculations and damage authority are in `DamagePipelineService`. No `CombatService.lua` exists in the current runtime tree.

---

# 12. PLAYER STATE MACHINE

`GameStates.PlayerState`: `Idle`, `Moving`, `Charging`, `Launching`, `Knockback`, `Dead`, `Human`.

Verified legal transitions (`MovementStateTransitions`):

* `Idle → {Moving, Charging, Knockback, Dead, Human}`
* `Moving → {Idle, Charging, Knockback, Dead, Human}`
* `Charging → {Launching, Idle, Knockback, Dead, Human}`
* `Launching → {Idle, Knockback, Dead, Human}`
* `Human → {Idle, Dead}` for normal player-initiated transitions — a Human-mode player cannot Charge/Launch directly from Human. The server may force `Human → Knockback` for eligible Bomb or Launcher impacts; the only normal exit from that forced Knockback is server-side `ForceSetMovementState(..., Human)` after stop evidence or timeout.
* `Dead → {Idle, Human}`
* `Knockback → {}` — a player cannot self-exit Knockback; only a server-side `ForceSetMovementState` (verified stop/timeout) can end it. For Human victims, the server restores `Human`; for Launcher victims, it restores `Idle`. Human native controls and Humanoid locomotion stay disabled until this transition. Bomb disables active braking and keeps Launcher controls locked for the full Knockback state; ordinary Launcher collision Knockback permits active braking only after the server observes a release followed by a new press.

`Human` sits alongside the combat states as a distinct `MovementState` value (not merely a `PlayerMode` label) — when `ActivePlayerMode = Human`, `MovementState` is also forced to `Human`.

---

# 13. INCONSISTENCIES / NEEDS ALIGNMENT

This section exists so nobody has to guess. Each item below is a **real, verified gap** between prior design assumptions and the current codebase — not an invented rule.

1. **The legacy Ghost player flag and its related collision/damage/visibility filters have been removed.** The current runtime does not provide a Ghost/spectator role; do not reintroduce this flag as part of FinalPhase behavior.
2. **FinalPhase death/respawn rules remain limited.** `DamagePipelineService:HandlePlayerDeath` still calls `RespawnAfterDelay` after three seconds, and `PlayerStateService:RecordDeath` converts the player to Human when death occurs during `FinalPhase`. There is no Ghost/spectator branch in the current runtime.
3. **"3 identical Launchers → +1★" fusion has no implementation.** The star-multiplier math exists and is applied, but nothing increments `star` at runtime. Seed/mock data even contains `star = 4`, exceeding a supposed 3★ cap, and references non-existent launcher IDs.
4. **Old Equipment rarity-level caps and `EquipmentUpgradeConfig` references are legacy documentation.** Pet upgrades are configured through `PetsConfig` and `PetsUpgradeConfig`; do not carry over the old Equipment caps without checking the current Pet definitions.
5. **Pet effect ownership follows the single AbilityID contract.** Check `PetsConfig` and the current `PetAbilityService` registry before documenting a lifecycle module as active.
6. **Team core behavior is implemented, but reward rules should be verified separately.** `TeamService` assigns balanced teams and validates team changes/capacity/cooldown; friendly-fire checks are integrated with `DamagePipelineService`. Do not assume assist rewards or shared-win rewards exist without a matching runtime path.
7. **No EXP-loss-on-death penalty runs**, despite the relevant functions (`TryApplyExpPenalty`, `ApplyExpPenalty`) existing in code — they are simply never called from the death path.
8. **Kill EXP is a flat 120, not 50% of the victim's lost EXP.** Per-kill Diamonds now use a 60-second per-victim diminishing-return window; HP Food drop chances and round-end score/placement rewards are also configured in §7.2 and §8.2.
9. **No EXP-rate difference between `Awaits` and `EarlyGame`.** `GrantExp` is round-state agnostic; the previously documented "50% EXP in Awaits, 100% in EarlyGame" scaling does not exist in code.
10. **Safe Zone outside-damage numbers were wrong.** Real ramp is 0.5%/s → 5%/s (+0.5% every 30s), plus a large fixed 15,000-point base component added to every tick — not a pure 1%→10% percent-of-HP ramp.
11. **Only LavaTrap is supported by the runtime.** No other trap types are implemented.
12. **`FoodConfig.lua` has one source-controlled runtime path:** `src/ServerScriptService/Config/FoodConfig.lua`. Older documentation referenced a Shared/Config placeholder that does not exist in the current source tree.
13. **Two conflicting HP Potion definitions exist** (`BalanceConfig.HpPotionHealAmount/Cooldown` vs. `ItemConfig`'s `hp_potion` entry). The `ItemConfig` definition is what actually runs; the `BalanceConfig` fields are dead fallback values.
14. **Size-growth formula in earlier drafts (`sqrt(Level) × 0.08`) matches neither implementation found in code.** One implementation (`ComputeSize`, +8%/level linear) is dead code, never called. The live formula, applied to runtime state, is +3%/level multiplicative — matching the Launcher stat growth rate, not a square-root curve.
15. **Combat ownership follows current runtime modules.** Bounce/depenetration geometry lives in `CombatCollision.lua`; damage calculations and final damage authority live in `DamagePipelineService`. No separate `CombatService.lua` is present.
16. **The current Launcher catalog has five entries:** `Normalduck`, `Kingduck`, `Witchduck`, `Drakeduck`, and `Shielduck`. The future catalog size is not fixed; `LauncherConfig` lookup helpers should be used instead of assuming a permanent count.
17. **Arena size and max-player-count (20) could not be verified from source.** No `MaxPlayers`, `ArenaSize`, or similar constant exists in any `.lua` config file — these are presumably Studio/place-level settings not represented in this Rojo tree. Additionally, `SafeZoneConfig.StartRadius = 300` implies a play space with a ~600-stud diameter, which is larger than a "400×400 stud arena" claim if both are meant to describe the same space. Needs confirmation from whoever owns the Studio place file.
18. **Thorn Armor reflect integration** was previously missing; the implementation now adds equipped pet `statModifiers.Add.reflectDamage` to the resolved Launcher reflect stat (maximum 50%). Runtime validation of lethal reflection remains part of the gameplay test plan.
19. **No current Pet owns a click-triggered active skill.** The generic `AbilityTrigger` infrastructure is retained for other/future uses, but the Pet SkillButton no longer selects or dispatches abilities from Pet definitions.

---

# 14. ARCHITECTURE PRINCIPLES (Still Accurate)

1. Server is authoritative for all gameplay truth (HP, damage, kills, Diamonds, Pet/Launcher ownership, Food state, Safe Zone, Round state).
2. Client predicts for responsiveness only; prediction never becomes authority.
3. State defines intent; Flags modify or override behavior; the server resolves the final result.
4. Launcher defines base stats/movement role; Pet abilities/effects provide combat effects — do not blur this boundary.
5. Pet/Launcher ownership is instance-based (`instanceId`); definition IDs are never accepted as proof of ownership. Current `PlayerDataService` uses `MockProvider`, so production persistence is not implemented yet.
6. Collision is event-driven and centrally validated in `CollisionValidation`.
7. Rate limiting, hit deduplication, and clock sync are mandatory parts of combat validation.
8. Physics constants come from `PhysicsConfig.lua`; do not hardcode.
9. Runtime services resolve dependencies through `ServiceResolver`/`ServiceRegistry` — avoid direct `require()` cycles between services.
10. Configuration holds data; gameplay logic belongs in services.
11. When adding a new mechanic, check whether it's referenced only in a design doc versus actually wired into a service — this document's §13 exists precisely because that gap has historically been large in this project. Verify against source before assuming a rule is live.