--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PhysicsConfig = require(ReplicatedStorage.Shared.Config.PhysicsConfig)
local RemoteContracts = require(ReplicatedStorage.Shared.RemoteContracts)
local LaunchMotionModel = require(script.Parent.Parent.Services.LauncherService.LaunchMotionModel)
local LauncherStatResolver = require(ReplicatedStorage.Shared.Utils.LauncherStatResolver)
local LauncherService = require(script.Parent.Parent.Services.LauncherService.LauncherService)

local function assertEqual(actual: any, expected: any, message: string)
	if actual ~= expected then
		error(string.format("%s | expected=%s actual=%s", message, tostring(expected), tostring(actual)))
	end
end

local function assertNear(actual: number, expected: number, message: string, tolerance: number?)
	if math.abs(actual - expected) > (tolerance or 0.001) then
		error(string.format("%s | expected=%.4f actual=%.4f", message, expected, actual))
	end
end

local function runTest(name: string, testFn: () -> ())
	local ok, err = pcall(testFn)
	if ok then
		print(string.format("[LauncherLifecycleTests] PASS %s", name))
	else
		warn(string.format("[LauncherLifecycleTests] FAIL %s :: %s", name, tostring(err)))
		error(err)
	end
end

runTest("RequestLaunch_AcceptsAimOnlyPayload", function()
	assertEqual(
		RemoteContracts.Validate(RemoteContracts.Names.RequestLaunch, { aimTarget = Vector3.new(0, 0, -1) }),
		true,
		"aim-only launch intent is accepted"
	)
end)

runTest("RequestLaunch_RejectsClientOwnedChargeAndSpeed", function()
	assertEqual(RemoteContracts.Validate(RemoteContracts.Names.RequestLaunch, {
		aimTarget = Vector3.new(0, 0, -1),
		chargeRatio = 1,
	}), false, "client charge ratio is rejected")
	assertEqual(RemoteContracts.Validate(RemoteContracts.Names.RequestLaunch, {
		aimTarget = Vector3.new(0, 0, -1),
		launchSpeed = PhysicsConfig.Launch.SpeedMax,
	}), false, "client launch speed is rejected")
	assertEqual(RemoteContracts.Validate(RemoteContracts.Names.RequestLaunch, {
		aimTarget = Vector3.new(0, 0, -1),
		launchDirection = Vector3.xAxis,
	}), false, "secondary client direction is rejected")
end)

runTest("AimAndMovementContracts_RejectNonFiniteVectors", function()
	local finiteDirection = LauncherService.ResolveAimDirection(Vector3.new(3, 0, 4))
	assertNear(finiteDirection.X, 0.6, "finite aim X is normalized")
	assertNear(finiteDirection.Z, 0.8, "finite aim Z is normalized")
	assertNear(finiteDirection.Magnitude, 1, "finite aim direction is unit length")

	assertEqual(RemoteContracts.Validate(RemoteContracts.Names.StartCharge, Vector3.new(math.huge, 0, 0)), false, "infinite charge aim is rejected")
	assertEqual(RemoteContracts.Validate(RemoteContracts.Names.ReleaseCharge, Vector3.new(0, 0, math.huge)), false, "infinite release aim is rejected")
	assertEqual(RemoteContracts.Validate(RemoteContracts.Names.MoveRequest, Vector3.new(0, -math.huge, 0)), false, "infinite movement input is rejected")
	assertEqual(
		LauncherService.ResolveAimDirection(Vector3.new(math.huge, 0, 1)),
		Vector3.new(0, 0, -1),
		"invalid direct aim resolves to safe default"
	)
end)

runTest("ChargeRatio_IsDerivedFromElapsedServerTime", function()
	local startTime = 10
	assertNear(LaunchMotionModel.ComputeChargeRatio(startTime, startTime), 0, "zero elapsed charge")
	assertNear(
		LaunchMotionModel.ComputeChargeRatio(startTime, startTime + PhysicsConfig.Charge.MaxSeconds / 2),
		0.5,
		"half charge window"
	)
	assertNear(
		LaunchMotionModel.ComputeChargeRatio(startTime, startTime + PhysicsConfig.Charge.MaxSeconds * 2),
		1,
		"charge ratio is capped"
	)
end)

runTest("LaunchSpeed_UsesLauncherAndGlobalCaps", function()
	assertNear(PhysicsConfig.Launch.SpeedMax, 60, "global initial launch speed cap")
	assertNear(LaunchMotionModel.ResolveLaunchSpeed(1, 65), 60, "King Duck is capped by the new global cap")
	assertNear(LaunchMotionModel.ResolveLaunchSpeed(1, 110), 60, "Witch Duck cannot exceed the global cap")
	assertNear(LaunchMotionModel.ResolveLaunchSpeed(1, 39), 39, "lower configured Launcher speed is preserved")
	assertNear(LaunchMotionModel.ResolveLaunchSpeed(1, 1000), 60, "oversized stat is globally capped")
	assertNear(LaunchMotionModel.ResolveLaunchSpeed(0, 65), PhysicsConfig.Launch.SpeedMin, "minimum charge speed")
	assertNear(LaunchMotionModel.ResolveLaunchSpeed(0.5, 60), 40, "half charge interpolates toward the new global cap")

	local expectedLauncherSpeeds = {
		Normalduck = 60,
		Kingduck = 39,
		Witchduck = 60,
		Drakeduck = 54,
		Shielduck = 48,
	}
	for launcherId, expectedSpeed in pairs(expectedLauncherSpeeds) do
		local resolvedStats = LauncherStatResolver.Resolve(launcherId, 1, 1, nil, 1)
		assertNear(resolvedStats.launchSpeed, expectedSpeed, launcherId .. " resolved launch speed")
		assertEqual(resolvedStats.launchSpeed <= PhysicsConfig.Launch.SpeedMax, true, launcherId .. " respects global launch cap")
	end
end)

runTest("LauncherCollision_RetiresScriptedAttackerBounce", function()
	assertEqual(RemoteContracts.Names.ApplySelfBounce, nil, "ApplySelfBounce is no longer an active remote contract")
	assertEqual(typeof(RemoteContracts.Names.ApplyKnockback), "string", "Defender knockback remote remains active")
end)

runTest("ReportLaunchStopped_ValidatesLaunchIdAndFiniteSpeed", function()
	assertEqual(RemoteContracts.Validate(RemoteContracts.Names.ReportLaunchStopped, { launchId = "valid-launch-id", observedSpeed = PhysicsConfig.Launch.StopSpeed }), true, "valid stop report accepted")
	assertEqual(RemoteContracts.Validate(RemoteContracts.Names.ReportLaunchStopped, { launchId = "", observedSpeed = 0 }), false, "empty launch ID rejected")
	assertEqual(RemoteContracts.Validate(RemoteContracts.Names.ReportLaunchStopped, { launchId = "valid-launch-id", observedSpeed = math.huge }), false, "infinite speed rejected")
	assertEqual(RemoteContracts.Validate(RemoteContracts.Names.ReportLaunchStopped, { launchId = "valid-launch-id", observedSpeed = -1 }), false, "negative speed rejected")
end)

runTest("ReportLaunchStopped_UsesWiderServerTolerance", function()
	local maxAccepted = PhysicsConfig.Launch.StopSpeed + PhysicsConfig.Launch.SpeedCeilingPadding
	assertEqual(LaunchMotionModel.IsStopReportSpeedAllowed(PhysicsConfig.Launch.StopSpeed), true, "physical stop speed accepted")
	assertEqual(LaunchMotionModel.IsStopReportSpeedAllowed(maxAccepted), true, "latency tolerance accepted")
	assertEqual(LaunchMotionModel.IsStopReportSpeedAllowed(maxAccepted + 0.001), false, "speed above tolerance rejected")
	assertEqual(LaunchMotionModel.IsStopReportSpeedAllowed(math.huge), false, "non-finite stop speed rejected")
end)

runTest("LaunchHardTimeout_IsTwelveSeconds", function()
	assertNear(PhysicsConfig.Launch.MaxLaunchDuration, 12, "hard timeout")
end)

print("[LauncherLifecycleTests] all checks passed")
