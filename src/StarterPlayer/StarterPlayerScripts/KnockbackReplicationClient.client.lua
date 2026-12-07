--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RemoteContracts = require(ReplicatedStorage.Shared.RemoteContracts)
local PawnLocator = require(ReplicatedStorage.Shared.Utils.PawnLocator)

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("LauncherArenaRemotes")
local knockbackRemote = remotes:WaitForChild(RemoteContracts.Names.KnockbackReplication) :: RemoteEvent

local MIN_ASSEMBLY_MASS = 0.001

local function logKnockbackRootSample(root: BasePart, traceId: string, stage: string)
	local velocity = root.AssemblyLinearVelocity
	local angularVelocity = root.AssemblyAngularVelocity
	local linearVelocity = root:FindFirstChild("LinearVelocity")
	local alignOrientation = root:FindFirstChild("AlignOrientation")
	print(string.format(
		"[KB_TRACE][Client] trace=%s stage=%s root=%s velocity=(%.3f, %.3f, %.3f) planarSpeed=%.3f position=(%.3f, %.3f, %.3f) angular=(%.3f, %.3f, %.3f) mass=%.3f anchored=%s linearVelocityEnabled=%s alignOrientationEnabled=%s",
		traceId,
		stage,
		root:GetFullName(),
		velocity.X, velocity.Y, velocity.Z,
		Vector3.new(velocity.X, 0, velocity.Z).Magnitude,
		root.Position.X, root.Position.Y, root.Position.Z,
		angularVelocity.X, angularVelocity.Y, angularVelocity.Z,
		root.AssemblyMass,
		tostring(root.Anchored),
		tostring(linearVelocity and linearVelocity:IsA("LinearVelocity") and linearVelocity.Enabled or false),
		tostring(alignOrientation and alignOrientation:IsA("AlignOrientation") and alignOrientation.Enabled or false)
	))
end

local function getCharacterRoot(): BasePart?
	return PawnLocator.GetRootPart(PawnLocator.GetLocalPawn())
end

knockbackRemote.OnClientEvent:Connect(function(knockbackDirection: any, knockbackSpeed: any)
	if typeof(knockbackDirection) ~= "Vector3" then
		warn("[KnockbackReplication] Invalid knockbackDirection type:", typeof(knockbackDirection))
		return
	end
	if type(knockbackSpeed) ~= "number" then
		warn("[KnockbackReplication] Invalid knockbackSpeed type:", type(knockbackSpeed))
		return
	end

	local root = getCharacterRoot()
	if not root then
		warn("[KnockbackReplication] No character root found")
		return
	end

	if root.Anchored then
		warn("[KnockbackReplication] Root is anchored, skipping knockback")
		return
	end

	local planarDirection = Vector3.new(knockbackDirection.X, 0, knockbackDirection.Z)
	if planarDirection.Magnitude <= 0 then
		warn("[KnockbackReplication] Zero planar direction, skipping")
		return
	end

	local speed = math.max(0, knockbackSpeed)
		if speed <= 0 then
		warn("[KnockbackReplication] Non-positive knockback speed, skipping")
		return
	end

	local direction = planarDirection.Unit
	local mass = math.max(root.AssemblyMass, MIN_ASSEMBLY_MASS)
	local impulse = direction * speed * mass
	local traceId = string.format("%d-%d", player.UserId, math.floor(os.clock() * 1000))
	print("[KnockbackReplication] Applying knockback with direction:", direction, "speed:", speed, "mass:", mass)
	print(string.format(
		"[KB_TRACE][Client] trace=%s stage=before_apply direction=%s speed=%.3f mass=%.3f impulseMagnitude=%.3f",
		traceId, tostring(direction), speed, mass, impulse.Magnitude
	))
	logKnockbackRootSample(root, traceId, "before_apply")
	root:ApplyImpulse(impulse)
	logKnockbackRootSample(root, traceId, "immediate_after_apply")

	for _, sample in ipairs({
		{ Delay = 0.03, Stage = "after_030s" },
		{ Delay = 0.10, Stage = "after_100s" },
		{ Delay = 0.25, Stage = "after_250s" },
		{ Delay = 0.50, Stage = "after_500s" },
	}) do
		task.delay(sample.Delay, function()
			if root.Parent then
				logKnockbackRootSample(root, traceId, sample.Stage)
			else
				print(string.format("[KB_TRACE][Client] trace=%s stage=%s root_destroyed=true", traceId, sample.Stage))
			end
		end)
	end
end)
