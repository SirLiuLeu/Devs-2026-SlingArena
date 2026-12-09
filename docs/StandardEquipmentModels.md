# Standard equipment model structure

Each equipment asset is one Rojo folder that becomes a `Model`; do **not** add a second wrapper folder or model. For example, Power Core, Poison, and Thunder Hammer use this exact layout:

```text
src/ReplicatedStorage/Assets/Equipment/
├── PowerCore/
│   ├── init.model.json       # { "className": "Model" }
│   └── Handle.model.json     # { "className": "Part", "properties": { ... } }
├── Poison/
│   ├── init.model.json
│   └── Handle.model.json
└── ThunderHammer/
    ├── init.model.json
    └── Handle.model.json
```

Rojo maps `PowerCore/` directly to `ReplicatedStorage.Assets.Equipment.PowerCore` (a `Model`) and maps `Handle.model.json` to its `Handle` `Part`. `Handle` should be unanchored, non-collidable, non-queryable, non-touchable, and massless when used by a system that mounts it.

**Legacy attachment note:** `EquipmentSlot1`, `EquipmentSlot2`, and `EquipmentSlot3` are no longer part of the active Launcher pawn. The current pawn template removes these legacy attachments from its runtime clone. Equipped Pet models are rendered client-side by `ClientPetController` using `PhysicsRoot.LauncherMovementAttachment` as the follow origin; do not use the retired EquipmentSlot attachments for Pet positioning.

Before play-testing, set `StarterGui.MainHUD.ResetOnSpawn` to `false` in Studio. The shop controller also rebinds safely after a respawn as a fallback for projects that keep it enabled.


## Launcher pawn PhysicsRoot ownership

- The Studio-authored pawn model at `ReplicatedStorage.Assets.Launchers.Player` should contain a direct child `PhysicsRoot` BasePart and a separate direct child `Hitbox` BasePart.
- Set `PhysicsRoot` as the Model PrimaryPart. It owns `LinearVelocity`, `AlignOrientation`, `AttachmentOrientation`, `LauncherMovementAttachment`, presentation/effect attachments, Trail endpoints and `LauncherWorldUI`.
- `Hitbox` remains the collision shape and retains its existing collision group, CanCollide, CanTouch and CanQuery settings. At runtime it is Welded to PhysicsRoot and made Massless. PhysicsRoot is unanchored, transparent and non-collidable/non-queryable/non-touchable.
- Runtime creates `WeldConstraint_Hitbox` (Hitbox → PhysicsRoot) and `WeldConstraint_PhysicsRoot` (PhysicsRoot → EquippedLauncherModel.RootPart). Do not add a second wrapper Model.
- Author PhysicsRoot with stable dimensions large enough that the mass-preserving density calculated from the Hitbox/PhysicsRoot volume ratio remains at or below Roblox's density cap of 100. PlayerService applies the existing weight multiplier through this density; Titan geometry does not increase assembly mass.
- Code uses PhysicsRoot for movement, velocity, Launch/Knockback impulse, network ownership and camera follow. Use Hitbox for collision casts, validation, arena/SafeZone/Bomb range and other spatial proximity checks.
