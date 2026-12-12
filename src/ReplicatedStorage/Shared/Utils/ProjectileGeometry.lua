--!strict

-- Geometry helpers for swept projectile proximity checks.
local ProjectileGeometry = {}

-- Returns the first point where the segment enters a sphere, or nil when
-- the segment never reaches the sphere. If the segment starts inside, returns
-- the start point. The returned point is exact for the segment/sphere pair.
function ProjectileGeometry.GetFirstSegmentPointWithinRadius(
	segmentStart: Vector3,
	segmentEnd: Vector3,
	center: Vector3,
	radius: number
): Vector3?
	local safeRadius = math.max(0, tonumber(radius) or 0)
	local offset = segmentStart - center
	local radiusSquared = safeRadius * safeRadius
	if offset:Dot(offset) <= radiusSquared then
		return segmentStart
	end

	local displacement = segmentEnd - segmentStart
	local a = displacement:Dot(displacement)
	if a <= 1e-8 then
		return nil
	end

	local b = 2 * offset:Dot(displacement)
	local c = offset:Dot(offset) - radiusSquared
	local discriminant = b * b - (4 * a * c)
	if discriminant < 0 then
		return nil
	end

	local firstT = (-b - math.sqrt(discriminant)) / (2 * a)
	if firstT < 0 or firstT > 1 then
		return nil
	end

	return segmentStart + displacement * firstT
end

return ProjectileGeometry
