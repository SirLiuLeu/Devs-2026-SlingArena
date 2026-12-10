--!strict

-- Fill animation IDs per Pet rig in Studio.
-- Each Pet can have a different rig; animation assets are keyed by its AbilityID.
-- Values may be either "rbxassetid://123" or "123".
-- Empty strings intentionally disable an animation until its asset ID is provided.

export type PetAnimationSet = {
	Idle: string,
	Run: string,
	Cast: string?,
	Dance: string,
}

local PetAnimationConfig = {}

PetAnimationConfig.Animations = {
	Titan = { Idle = "76427555565885", Run = "93826071971732", Dance = "135821728292034" }, -- Octopus Pet
	LastStand = { Idle = "105944944850389", Run = "90740106082301", Dance = "137071124894101" }, -- Hydra
	LauncherBoost = { Idle = "86853400971727", Run = "73132297707924", Dance = "80931832991885" }, -- Yeti
	Poison = { Idle = "134875156180177", Run = "96409772885951", Cast = "103297927325544", Dance = "124771986405269" }, -- Snake
	PetBaseBoost = { Idle = "95090397407808", Run = "70654849990565", Dance = "114087130920750" }, -- Penguin
	PlasmaBall = { Idle = "135690498183243", Run = "122186977975629", Cast = "81942899335091", Dance = "131092713167615" }, -- Phoenix
	Lifesteal = { Idle = "79761118977634", Run = "131793614901610", Dance = "76215975855168" }, -- Caterpillar
	MaxHPBoost = { Idle = "71267273020156", Run = "127885756125728", Dance = "72877466735478" }, -- Pig
	DamageBoost = { Idle = "132080786710960", Run = "81491739793302", Dance = "86177773442474" }, -- Panda
	IronBody = { Idle = "79761118977634", Run = "131793614901610", Dance = "76215975855168" }, -- Elephant
	AbsorbShield = { Idle = "123884294380382", Run = "121019006825443", Cast = "90803498647975", Dance = "75842059154737" }, -- Unicorn
	ExpBonus = { Idle = "132080786710960", Run = "81491739793302", Dance = "86177773442474" }, -- Monkey
	MoveSpeedBoost = { Idle = "133591929877071", Run = "131268154069931", Dance = "76215975855168" }, -- Bunny
	LaunchBooster = { Idle = "116527000708684", Run = "116927071134069", Dance = "109293602352910" }, -- Bee
	FullForce = { Idle = "79346674462412", Run = "92618745634281",  Dance = "78054522577077" }, -- Dragon
	QuickReload = { Idle = "79761118977634", Run = "131793614901610", Dance = "76215975855168" }, -- Cat
	ThornArmor = { Idle = "139696345149673", Run = "86972264367158", Dance = "83826078498617" }, -- Pufferfish
	Regeneration = { Idle = "133996742170487", Run = "92449512649739", Dance = "127823569164030" }, -- Fish
} :: { [string]: PetAnimationSet }

local EMPTY_SET: PetAnimationSet = {
	Idle = "",
	Run = "",
	Dance = "",
}

function PetAnimationConfig.GetByAbilityId(abilityId: string): PetAnimationSet
	return PetAnimationConfig.Animations[abilityId] or EMPTY_SET
end

function PetAnimationConfig.GetAllAbilityIds(): { string }
	local ids = {}
	for abilityId in pairs(PetAnimationConfig.Animations) do
		table.insert(ids, abilityId)
	end
	table.sort(ids)
	return ids
end

return PetAnimationConfig
