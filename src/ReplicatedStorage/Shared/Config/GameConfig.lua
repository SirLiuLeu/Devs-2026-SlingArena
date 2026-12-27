--!strict

local GameConfig = {
	FlagConfig = {
		Invulnerable = { Duration = 30, Priority = 100, BlocksDamage = true, BlocksDot = true },

		Petrify = { Duration = 5, Priority = 80, Stackable = false, InterruptCharge = true },
		Stun = { Duration = 5, Priority = 70, Stackable = false, InterruptCharge = true },

		Slow = { Duration = 3, Priority = 50, Stackable = false, MaxStack = 1, SlowAmount = 0.25 },

		Burn = { Duration = 4, Stackable = false, MaxStack = 1, TickInterval = 1, DamagePerTick = 250, KnockbackTailDuration = 1.5 },
		Poison = { Duration = 5, Stackable = false, MaxStack = 1, TickInterval = 1, DamagePerTick = 150, SlowAmount = 0.25, SlowDuration = 3, KnockbackTailDuration = 1 },

		PoisonTrap = { Duration = 5, Stackable = true, MaxStack = 5, TickInterval = 1, DamagePerTick = 150, SourceScoped = true },

		HPRecovering = { Duration = 3, Stackable = false, MaxStack = 1, TickInterval = 0.5, HealPerTick = 1000 },
		-- Round-independent consumable buffs survive the round-start and respawn flag resets.
		EXPBoosted = { Duration = 300, Stackable = false, MaxStack = 1, PreserveOnReset = true, ExpBonusPercent = 30 },
		DamageBoosted = { Duration = 86400, Stackable = false, MaxStack = 1, PreserveOnReset = true, DamageBonusPercent = 20 },
		HPBoosted = { Duration = 86400, Stackable = false, MaxStack = 1, PreserveOnReset = true, MaxHPBonusPercent = 30 },
		-- Clover guarantees HP Food Diamond drops while active. Reuse adds time only.
		LuckBoosted = { Duration = 180, Stackable = false, MaxStack = 1, PreserveOnReset = true, StackDuration = true, DiamondDropChanceBonusPercent = 100 },

	},

	FlagVisualConfig = {
		-- Petrify keeps its material-only presentation. Attachment-based visuals are retired.
		Petrify = { Material = Enum.Material.Pebble, MaterialTarget = "DefaultMesh" },
	},
}

return GameConfig
