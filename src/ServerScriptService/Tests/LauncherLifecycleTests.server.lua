--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PhysicsConfig = require(ReplicatedStorage.Shared.Config.PhysicsConfig)
local RemoteContracts = require(ReplicatedStorage.Shared.RemoteContracts)
local LaunchMotionModel = require(script.Parent.Parent.Services.LauncherService.LaunchMotionModel)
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
	assertNear(LaunchMotionModel.ResolveLaunchSpeed(1, 65), 65, "defensive Launcher speed cap")
	assertNear(LaunchMotionModel.ResolveLaunchSpeed(1, 110), 110, "maximum configured Launcher speed")
	assertNear(LaunchMotionModel.ResolveLaunchSpeed(1, 1000), PhysicsConfig.Launch.SpeedMax, "global speed ceiling")
	assertNear(LaunchMotionModel.ResolveLaunchSpeed(0, 65), PhysicsConfig.Launch.SpeedMin, "minimum charge speed")
end)

runTest("ServerStopEvidence_RequiresGraceAndConsecutiveLowSpeedSamples", function()
	local grace = PhysicsConfig.Launch.ServerStopDetectionGraceSeconds
	local required = PhysicsConfig.Launch.StopEvidenceFramesRequired
	local frames = 0
	local shouldFinish = false

	frames, shouldFinish = LaunchMotionModel.AdvanceStopEvidenceFrames(100, 100 + grace - 0.01, 0, frames)
	assertEqual(frames, 0, "low speed during grace does not count")
	assertEqual(shouldFinish, false, "launch cannot end during grace")

	for index = 1, required - 1 do
		frames, shouldFinish = LaunchMotionModel.AdvanceStopEvidenceFrames(
			100,
			100 + grace + index * 0.016,
			0,
			frames
		)
		assertEqual(frames, index, string.format("low-speed evidence frame %d", index))
		assertEqual(shouldFinish, false, string.format("launch remains active before frame %d", required))
	end

	frames, shouldFinish = LaunchMotionModel.AdvanceStopEvidenceFrames(
		100,
		100 + grace + required * 0.016,
		0,
		frames
	)
	assertEqual(frames, required, "required consecutive evidence reached")
	assertEqual(shouldFinish, true, "server may finish after required evidence")
end)

runTest("ServerStopEvidence_ResetsOnSpeedRiseAndInvalidSamples", function()
	local frames, shouldFinish = LaunchMotionModel.AdvanceStopEvidenceFrames(20, 22, 0, 2)
	assertEqual(frames, 3, "low speed advances evidence")
	assertEqual(shouldFinish, false, "not enough evidence yet")

	frames, shouldFinish = LaunchMotionModel.AdvanceStopEvidenceFrames(20, 22.1, PhysicsConfig.Launch.StopSpeed + 1, frames)
	assertEqual(frames, 0, "speed rise resets evidence")
	assertEqual(shouldFinish, false, "speed rise cannot finish launch")

	frames, shouldFinish = LaunchMotionModel.AdvanceStopEvidenceFrames(20, 22.2, math.huge, 3)
	assertEqual(frames, 0, "non-finite sample resets evidence")
	assertEqual(shouldFinish, false, "non-finite sample cannot finish launch")
end)

runTest("LaunchHardTimeout_IsTwelveSeconds", function()
	assertNear(PhysicsConfig.Launch.MaxLaunchDuration, 12, "hard timeout")
end)

print("[LauncherLifecycleTests] all checks passed")
