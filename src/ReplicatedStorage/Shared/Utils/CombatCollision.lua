--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PhysicsConfig = require(ReplicatedStorage.Shared.Config.PhysicsConfig)
local VelocityDecay = require(ReplicatedStorage.Shared.Utils.VelocityDecay)

export type BounceResult = VelocityDecay.CollisionResult

local CombatCollision = {}

local EPSILON = 1e-5

function CombatCollision.FlattenXZ(vector: Vector3): Vector3
	return Vector3.new(vector.X, 0, vector.Z)
end

function CombatCollision.SafeUnit(vector: Vector3, fallback: Vector3): Vector3
	local flat = CombatCollision.FlattenXZ(vector)
	if flat.Magnitude > EPSILON then
		return flat.Unit
	end
	local fallbackFlat = CombatCollision.FlattenXZ(fallback)
	if fallbackFlat.Magnitude > EPSILON then
		return fallbackFlat.Unit
	end
	return Vector3.new(0, 0, -1)
end

function CombatCollision.ResolveClosingSpeed(attackerVelocity: Vector3, targetVelocity: Vector3, impactNormal: Vector3): number
	local relativeVelocity = CombatCollision.FlattenXZ(attackerVelocity - targetVelocity)
	local normal = CombatCollision.SafeUnit(impactNormal, relativeVelocity)
	return math.max(0, relativeVelocity:Dot(normal))
end

local function getBoxAxes(boxCFrame: CFrame): { Vector3 }
	return { boxCFrame.RightVector, boxCFrame.UpVector, boxCFrame.LookVector }
end

local function projectBoxRadius(boxCFrame: CFrame, boxSize: Vector3, axis: Vector3): number
	local halfSize = boxSize * 0.5
	local axes = getBoxAxes(boxCFrame)
	return halfSize.X * math.abs(axes[1]:Dot(axis))
		+ halfSize.Y * math.abs(axes[2]:Dot(axis))
		+ halfSize.Z * math.abs(axes[3]:Dot(axis))
end

function CombatCollision.IntersectsOrientedBoxes(
	firstCFrame: CFrame,
	firstSize: Vector3,
	secondCFrame: CFrame,
	secondSize: Vector3,
	padding: number?
): boolean
	local firstAxes = getBoxAxes(firstCFrame)
	local secondAxes = getBoxAxes(secondCFrame)
	local offset = secondCFrame.Position - firstCFrame.Position
	local extraPadding = math.max(0, padding or 0)

	local function overlapsOnAxis(axis: Vector3): boolean
		local magnitude = axis.Magnitude
		if magnitude <= EPSILON then
			return true
		end
		local unitAxis = axis / magnitude
		local firstRadius = projectBoxRadius(firstCFrame, firstSize, unitAxis)
		local secondRadius = projectBoxRadius(secondCFrame, secondSize, unitAxis)
		return math.abs(offset:Dot(unitAxis)) <= firstRadius + secondRadius + extraPadding
	end

	for _, axis in ipairs(firstAxes) do
		if not overlapsOnAxis(axis) then
			return false
		end
	end
	for _, axis in ipairs(secondAxes) do
		if not overlapsOnAxis(axis) then
			return false
		end
	end
	for _, firstAxis in ipairs(firstAxes) do
		for _, secondAxis in ipairs(secondAxes) do
			if not overlapsOnAxis(firstAxis:Cross(secondAxis)) then
				return false
			end
		end
	end
	return true
end

local function segmentIntersectsAabb(startPoint: Vector3, endPoint: Vector3, halfSize: Vector3): boolean
	local minimumT = 0
	local maximumT = 1

	local function clipAxis(origin: number, delta: number, extent: number): boolean
		if math.abs(delta) <= EPSILON then
			return origin >= -extent and origin <= extent
		end
		local inverseDelta = 1 / delta
		local firstT = (-extent - origin) * inverseDelta
		local secondT = (extent - origin) * inverseDelta
		if firstT > secondT then
			firstT, secondT = secondT, firstT
		end
		minimumT = math.max(minimumT, firstT)
		maximumT = math.min(maximumT, secondT)
		return minimumT <= maximumT
	end

	return clipAxis(startPoint.X, endPoint.X - startPoint.X, halfSize.X)
		and clipAxis(startPoint.Y, endPoint.Y - startPoint.Y, halfSize.Y)
		and clipAxis(startPoint.Z, endPoint.Z - startPoint.Z, halfSize.Z)
end

function CombatCollision.SweptBoxIntersectsOrientedBox(
	previousCenter: Vector3,
	currentCenter: Vector3,
	movingBoxCFrame: CFrame,
	movingBoxSize: Vector3,
	targetBoxCFrame: CFrame,
	targetBoxSize: Vector3,
	padding: number?
): boolean
	local movingHalfSize = movingBoxSize * 0.5
	local targetAxes = getBoxAxes(targetBoxCFrame)
	local movingAxes = getBoxAxes(movingBoxCFrame)
	local targetHalfSize = targetBoxSize * 0.5
	local extraPadding = math.max(0, padding or 0)

	-- Expand the target independently along its own local axes by the moving
	-- box's projected support radius. Do not use the moving box's diagonal as
	-- one large radius, which caused distant false-positive Lava contacts.
	local expandedHalfSize = Vector3.new(
		targetHalfSize.X
			+ movingHalfSize.X * math.abs(movingAxes[1]:Dot(targetAxes[1]))
			+ movingHalfSize.Y * math.abs(movingAxes[2]:Dot(targetAxes[1]))
			+ movingHalfSize.Z * math.abs(movingAxes[3]:Dot(targetAxes[1]))
			+ extraPadding,
		targetHalfSize.Y
			+ movingHalfSize.X * math.abs(movingAxes[1]:Dot(targetAxes[2]))
			+ movingHalfSize.Y * math.abs(movingAxes[2]:Dot(targetAxes[2]))
			+ movingHalfSize.Z * math.abs(movingAxes[3]:Dot(targetAxes[2]))
			+ extraPadding,
		targetHalfSize.Z
			+ movingHalfSize.X * math.abs(movingAxes[1]:Dot(targetAxes[3]))
			+ movingHalfSize.Y * math.abs(movingAxes[2]:Dot(targetAxes[3]))
			+ movingHalfSize.Z * math.abs(movingAxes[3]:Dot(targetAxes[3]))
			+ extraPadding
	)

	local localStart = targetBoxCFrame:PointToObjectSpace(previousCenter)
	local localEnd = targetBoxCFrame:PointToObjectSpace(currentCenter)
	return segmentIntersectsAabb(localStart, localEnd, expandedHalfSize)
end

function CombatCollision.ResolvePlayerCollision(attackerVelocity: Vector3, targetVelocity: Vector3, impactNormal: Vector3): BounceResult
	return VelocityDecay.ResolvePlayerCollision(attackerVelocity, targetVelocity, impactNormal, {
		MinSpeed = PhysicsConfig.Collision.MinPostCollisionSpeed,
		MaxSpeed = PhysicsConfig.Collision.MaxPostCollisionSpeed,
	})
end

-- Backward-compatible name retained for FoodService and existing call sites.
function CombatCollision.ResolveAttackerBounce(attackerVelocity: Vector3, targetVelocity: Vector3, impactNormal: Vector3): BounceResult
	return CombatCollision.ResolvePlayerCollision(attackerVelocity, targetVelocity, impactNormal)
end

function CombatCollision.ResolvePlanarNormal(attackerPosition: Vector3, targetPosition: Vector3, attackerVelocity: Vector3): Vector3
	local towardAttacker = attackerPosition - targetPosition
	local fallback = -CombatCollision.FlattenXZ(attackerVelocity)
	return CombatCollision.SafeUnit(towardAttacker, fallback)
end

function CombatCollision.ComputeDepenetratedPosition(attackerRoot: BasePart, targetPart: BasePart, normal: Vector3, padding: number?): Vector3?
	local attackerRadius = math.max(attackerRoot.Size.X, attackerRoot.Size.Z) * 0.5
	local targetRadius = math.max(targetPart.Size.X, targetPart.Size.Z) * 0.5
	local requiredDistance = attackerRadius + targetRadius + (padding or PhysicsConfig.Collision.Range)
	local offset = attackerRoot.Position - targetPart.Position
	local planarOffset = CombatCollision.FlattenXZ(offset)
	local distance = planarOffset.Magnitude
	local penetration = requiredDistance - distance
	if penetration <= 0 then
		return nil
	end
	local pushNormal = CombatCollision.SafeUnit(normal, planarOffset)
	local pushOut = pushNormal * (penetration + PhysicsConfig.Collision.DepenetrationSlop)
	return attackerRoot.Position + Vector3.new(pushOut.X, 0, pushOut.Z)
end

return CombatCollision
