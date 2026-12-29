--!strict

local Regeneration = {}

-- Regeneration state is intentionally per owned Pet instance. PetAbilityService
-- dispatches each instanceId separately, so two Fish keep independent 1-second
-- timers and each contributes its full fixed heal amount. The fixed tick bypasses
-- HealingReceivedMultiplier; that percentage bonus is aggregated separately by
-- PetStatResolver and applies to external healing sources such as Common Food.

function Regeneration.OnInit(context)
	local params = context.progression and context.progression.abilityParams or {}
	context._regenAmount = math.max(0, tonumber(params.healAmount) or 0)
	context._regenInterval = math.max(0.1, tonumber(params.tickInterval) or 5)
	context._regenElapsed = 0
end

function Regeneration.OnTick(context, dt: number)
	context._regenElapsed = (context._regenElapsed or 0) + dt
	if context._regenElapsed < (context._regenInterval or 5) then return end
	context._regenElapsed = 0
	local stateService = context.PlayerStateService
	local playerState = stateService and stateService:GetState(context.player)
	if stateService and typeof(stateService.Heal) == "function" and playerState and playerState.IsAlive then
		stateService:Heal(context.player, context._regenAmount or 0, true)
	end
end

return Regeneration
