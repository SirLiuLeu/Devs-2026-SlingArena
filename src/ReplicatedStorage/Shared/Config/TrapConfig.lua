--!strict

return {
	ScanInterval = 0.05,
	Types = {
		LavaTrap = {
			Behavior = "ContactRamp",
			DamageInterval = 0.3,
			DamagePerStack = 100,
			MaxDamagePerTick = 2000,
			ContactExitGraceDuration = 0.45,
			DetectionPadding = 1,
		},
	},
}
