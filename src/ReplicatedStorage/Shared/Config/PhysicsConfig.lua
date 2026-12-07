--!strict

-- Shared physics tuning. Server is authoritative for collision/damage, while clients may
-- read this module for prediction/UI so visible feel stays in sync with server physics.
local PhysicsConfig = {
PhysicalProperties = {
		Density = 0.7,
		Friction = 0.1,
		Elasticity = 0.5,
		FrictionWeight = 1,
		ElasticityWeight = 3,
	},

	Movement = {
		MoveSpeed = 15,
		-- Finite force cap per world-space movement axis (X/Z) for Plane LinearVelocity.
		MaxPlanarAxisForce = 10000,
		InputDeadzone = 0.001,
		AimDeadzone = 0.01,
		RotationResponsiveness = 20,
		MoveRequestCooldown = 0.03,
		MoveSendInterval = 0.05,
		MobileDeadzone = 0.15,
		SlowPerStack = 0.25,
		PreservedMomentumScale = 0.25,

		-- Wall-slide prediction uses the Launcher root's actual shape. Padding only
		-- extends the one-frame sweep slightly so contact is resolved before penetration.
		WallSlideProbePadding = 0.25,
		WallSlideNormalThreshold = 0.75,
		WallSlideMaxIterations = 2,
	},

	World = {
		MaxArenaRadius = 300,
		ArenaWallPadding = 6,
		-- Drag only applies to non-Launching players (normal movement).
		-- Launching players rely on native physics friction/bounce after the client impulse.
		LinearDragPerSecond = 0.08,
		StopSpeed = 0.5,
		WallRestitution = 0.78,
		WallTangentialDamping = 0.98,
		WallCollisionCooldown = 0.2,
	},

	Charge = {
		MaxSeconds = 1.4,
		MinWindowSeconds = 0.001,
		MaxChargeRatioThreshold = 0.999,
	},

	Knockback = {
		InitialStunSeconds = 0.18,
		PassiveDecayPerSecond = 0.65,
		ActiveBrakeDecayPerSecond = 3.5,
		OpposingDotThreshold = 0,
		MinBrakeInputMagnitude = 0.15,
		MaxDurationMin = 0.65,
		MaxDurationMax = 2.25,
		MaxDurationSpeedScale = 125,
	},

	Launch = {
		DirectionDeadzone = 0.01,
		SpeedMin = 20,
		SpeedMax = 110,
		InitialVelocityCap = 60,
		EnergyMin = 18,
		EnergyMax = 120,

		-- Launch enters recovery once the client observes native physics below this threshold.
		StopSpeed = 1,

		-- Fixed recovery duration after launch stops.
		RecoveryDuration = 2,
		ValidationGraceSeconds = 1,

		-- StopEvidenceFramesRequired: Number of consecutive client frames where native
		-- horizontal speed stays below StopSpeed before reporting a natural stop.
		StopEvidenceFramesRequired = 4,

		-- MaxLaunchDuration: Server hard timeout fail-safe if the stop report is lost.
		MaxLaunchDuration = 3,
		SpeedCeilingMultiplier = 1.15,
		SpeedCeilingPadding = 5,
		MaxDamageTargetsPerLaunch = 3,
		MaxKnockbackTargetsPerLaunch = 5,
	},

	LagCompensation = {
		HistoryWindowSeconds = 1.5,
		MaxAcceptedLatencySeconds = 1.25,
		FutureToleranceSeconds = 0.15,
		ClockSyncIntervalSeconds = 5,
		ClockSyncSamples = 8,
	},

	Collision = {
		Range = 0.5,
		ValidationTolerance = 10.75,
		YTolerance = 10,
		MaxAllowedSpeed = 200,
		MinReportSpeed = 1,
		FoodHitMinHorizontalSpeed = 1,
		SphereCastRadiusPadding = 0.75,
		SphereCastDistancePadding = 2.5,
		Cooldown = 1,
		ClientReportCooldown = 1,
		TrapCooldown = 0.25,
		RealHitMinClosingSpeed = 5.5,

		-- Launcher-vs-Launcher collision response is based on normal closing speed,
		-- not a fixed percentage of the attacker's full travel velocity.
		-- Direct hits use most of the normal component; glancing hits are reduced
		-- by the collision angle before any defender knockback is emitted.
		DefenderVelocityTransferScale = 0.7,
		AttackerNormalVelocityRetention = 0.35,
		AttackerTangentialVelocityRetention = 0.92,
		CollisionAngleReductionExponent = 1.35,
		CollisionEnergyLossRatio = 0.16,
		-- Knockback enter/exit thresholds intentionally use hysteresis: defenders must
		-- be hit above MinActivationSpeed, then slow below StopSpeed before exiting.
		KnockbackStopSpeed = 12,
		KnockbackMinActivationSpeed = 12,
		KnockbackGraceSeconds = 0.3,
		KnockbackStopEvidenceFramesRequired = 3,
		KnockbackMaxTwistRadians = math.rad(15),
		KnockbackTwistDecaySeconds = 0.6,
		-- The transferred defender speed determines whether rotation is soft or forceful.
		KnockbackRotationLowSpeed = 18,
		KnockbackRotationHighSpeed = 80,
		KnockbackRotationMinResponsiveness = 9,
		KnockbackRotationMaxResponsiveness = 34,
		KnockbackRotationMinTwistScale = 0.35,
		KnockbackRotationMaxPitchRadians = math.rad(8),
		KnockbackRotationMaxRollRadians = math.rad(6),
		KnockbackRotationOvershootScale = 0.12,

		-- Food collision response uses the same single-step model on client and server.
		FoodRestitution = 0.55,
		FoodTangentialDamping = 0.92,

		MinTransferEnergy = 2,
		MinPostCollisionSpeed = 1.25,
		MaxPostCollisionSpeed = 125,
		DepenetrationSlop = 0.05,
	},

	CameraShake = {
		-- Cosmetic feedback for the client that receives a validated player hit.
		MinImpactSpeed = 20,
		MaxImpactSpeed = 110,
		MinDuration = 0.08,
		MaxDuration = 0.24,
		MaxPositionOffset = 0.16,
		MaxRotationDegrees = 1.4,
		AngleExponent = 1.35,
		Frequency = 24,
	},

	Damage = {
		BaseMultiplier = 1.0,
		LaunchTimeBias = 0.45,
		CollisionIntensityMultiplier = 1.15,
		ChainDecayPerHit = 0.18,
	},
}

return PhysicsConfig
