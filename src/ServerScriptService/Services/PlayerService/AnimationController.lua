--!strict

-- The server creates the Animator so it replicates with the player's Character.
-- Animation tracks are loaded and played only by the owning client.
local LauncherAnimationController = {}

function LauncherAnimationController.EnsureAnimator(rig: Model): Animator
	local animationController = rig:FindFirstChildOfClass("AnimationController")
	if not animationController then
		animationController = Instance.new("AnimationController")
		animationController.Name = "LauncherAnimationController"
		animationController.Parent = rig
	end

	local animator = animationController:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = animationController
	end
	return animator
end

return LauncherAnimationController
