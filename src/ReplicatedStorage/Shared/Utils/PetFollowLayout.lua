--!strict

-- Shared deterministic follow transform for the Phoenix visual and its server
-- projectile origin. Keep this free of render-time bob/sway so both sides agree.
-- The caller may rotate the returned CFrame toward a target, but must not change its position.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PetRenderConfig = require(ReplicatedStorage.Shared.Config.PetRenderConfig)

local PetFollowLayout = {}

function PetFollowLayout.GetFollowCFrame(
	followOrigin: CFrame,
	slot: number,
	verticalOffset: number?
): CFrame
	local look = followOrigin.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	if flatLook.Magnitude < 0.001 then
		flatLook = Vector3.zAxis
	end

	local heading = CFrame.lookAt(
		followOrigin.Position,
		followOrigin.Position + flatLook.Unit
	)
	local normalizedSlot = math.clamp(math.floor(tonumber(slot) or 1), 1, 2)
	local lateralOffset = (normalizedSlot - 1.5) * PetRenderConfig.SlotSpacing
	local height = PetRenderConfig.FollowHeight + (tonumber(verticalOffset) or 0)

	return heading * CFrame.new(
		lateralOffset,
		height,
		PetRenderConfig.FollowDistance
	)
end

return PetFollowLayout
