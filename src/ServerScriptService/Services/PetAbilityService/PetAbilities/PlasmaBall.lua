--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameStates = require(ReplicatedStorage.Shared.Constants.GameStates)
local PetVisualSignal = require(ReplicatedStorage.Shared.Utils.PetVisualSignal)
local PetFollowLayout = require(ReplicatedStorage.Shared.Utils.PetFollowLayout)
local PetRenderConfig = require(ReplicatedStorage.Shared.Config.PetRenderConfig)
local ProjectileGeometry = require(ReplicatedStorage.Shared.Utils.ProjectileGeometry)

local PlasmaBall = {}

local PROJECTILE_FOLDER_NAME = "PetAbilityProjectiles"
local warnedMissingPrefab = false
local warnedInvalidPrefab = false
local MAX_COMMON_FOOD_PASSTHROUGHS_PER_CAST = 32

type Target = {
	kind: string,
	player: Player?,
	model: Model,
	foodId: string?,
	lockExpiresAt: number?,
}

type ProjectileState = {
	model: Model,
	raycastParams: RaycastParams,
	position: Vector3,
	direction: Vector3,
	target: Target,
	age: number,
}

type RuntimeState = {
	nextAttackAt: number,
	projectiles: { ProjectileState },
	lockedPlayerTarget: Player?,
	playerTargetLockExpiresAt: number,
	damageDealtConnection: RBXScriptConnection?,
}

local function readParams(context): { [string]: any }
	local progression = context.progression
	return if type(progression) == "table" and type(progression.abilityParams) == "table"
		then progression.abilityParams
		else {}
end

local function isCombatPhase(context): boolean
	local roundService = context.RoundService
	if not roundService or typeof(roundService.GetState) ~= "function" then
		return false
	end
	local roundState = roundService:GetState()
	return roundState == GameStates.MapRoundState.EarlyGame
		or roundState == GameStates.MapRoundState.FinalPhase
end

local function getPlayerState(context, player: Player): any?
	local stateService = context.PlayerStateService
	if not stateService or typeof(stateService.GetState) ~= "function" then
		return nil
	end
	return stateService:GetState(player)
end

local function isLauncherParticipant(
	context,
	player: Player,
	requireVulnerable: boolean?
): boolean
	if player.Parent ~= Players then return false end
	local stateService = context.PlayerStateService
	local state = getPlayerState(context, player)
	if not state or state.IsAlive ~= true then return false end
	if state.ActivePlayerMode ~= GameStates.PlayerMode.Launcher then return false end
	if state.LocationState ~= GameStates.SessionState.InGame then return false end
	if stateService and typeof(stateService.IsHuman) == "function" and stateService:IsHuman(player) then
		return false
	end
	if requireVulnerable ~= false
		and stateService
		and typeof(stateService.IsInvulnerable) == "function"
		and stateService:IsInvulnerable(player) then
		return false
	end
	return true
end

local function getLauncherTarget(context, player: Player): (Model?, BasePart?)
	local playerService = context.PlayerService
	if not playerService then return nil, nil end
	local stateService = context.PlayerStateService
	local model = if typeof(playerService.GetPawn) == "function" then playerService:GetPawn(player) else nil
	if not model and stateService and typeof(stateService.IsHuman) == "function" and stateService:IsHuman(player) then
		model = player.Character
	end
	local hitbox = if typeof(playerService.GetHitbox) == "function" then playerService:GetHitbox(player) else nil
	if not (model and model.Parent and hitbox and hitbox:IsA("BasePart")) then
		return nil, nil
	end
	return model, hitbox
end

local function isDamageableParticipant(
	context,
	player: Player,
	requireVulnerable: boolean?
): boolean
	if player.Parent ~= Players then return false end
	local stateService = context.PlayerStateService
	local state = getPlayerState(context, player)
	if not state or state.IsAlive ~= true then return false end
	if state.ActivePlayerMode ~= GameStates.PlayerMode.Launcher
		and state.ActivePlayerMode ~= GameStates.PlayerMode.Human then
		return false
	end
	if state.LocationState ~= GameStates.SessionState.InGame then return false end
	if requireVulnerable ~= false
		and stateService
		and typeof(stateService.IsInvulnerable) == "function"
		and stateService:IsInvulnerable(player) then
		return false
	end
	return true
end

local function isValidEnemyPlayer(context, owner: Player, targetPlayer: Player): boolean
	if targetPlayer == owner or not isDamageableParticipant(context, targetPlayer) then
		return false
	end
	-- Keep the requested enemy-only target rule even during Rage/FFA, when
	-- the general DamagePipeline friendly-fire query intentionally opens teams.
	local ownerState = getPlayerState(context, owner)
	local targetState = getPlayerState(context, targetPlayer)
	local ownerTeamId = ownerState and ownerState.TeamId
	local targetTeamId = targetState and targetState.TeamId
	if type(ownerTeamId) == "string" and ownerTeamId ~= ""
		and type(targetTeamId) == "string" and targetTeamId ~= ""
		and ownerTeamId == targetTeamId then
		return false
	end
	local damagePipeline = context.DamagePipelineService
	if not damagePipeline or typeof(damagePipeline.CanDamagePlayer) ~= "function" then
		return false
	end
	return damagePipeline:CanDamagePlayer(owner, targetPlayer)
end

local function chooseTarget(context, params: { [string]: any }, runtime: RuntimeState): (Target?, Vector3?)
	local owner = context.player
	local playerService = context.PlayerService
	local ownerHitbox = playerService and playerService:GetHitbox(owner)
	if not ownerHitbox then return nil, nil end

	local targetRange = math.max(1, tonumber(params.targetRange) or 40)
	local lockedPlayer = runtime.lockedPlayerTarget
	if lockedPlayer and os.clock() <= runtime.playerTargetLockExpiresAt
		and isValidEnemyPlayer(context, owner, lockedPlayer) then
		local model, hitbox = getLauncherTarget(context, lockedPlayer)
		if model and hitbox and (hitbox.Position - ownerHitbox.Position).Magnitude <= targetRange then
			return {
				kind = "Player",
				player = lockedPlayer,
				model = model,
				lockExpiresAt = runtime.playerTargetLockExpiresAt,
			}, hitbox.Position
		end
	elseif lockedPlayer then
		runtime.lockedPlayerTarget = nil
		runtime.playerTargetLockExpiresAt = 0
	end

	-- Default targeting is autonomous HP Food acquisition. Food is selected
	-- solely by active state and distance; owner damage attribution is not required.
	local foodService = context.FoodService
	if not foodService or typeof(foodService.GetActiveHPFoodTargets) ~= "function" then
		return nil, nil
	end
	local activeFoods = foodService:GetActiveHPFoodTargets()
	local selectedFood: Target? = nil
	local selectedPosition: Vector3? = nil
	local selectedDistance = targetRange
	for _, foodTarget in ipairs(activeFoods) do
		local model = foodTarget.Model
		local hitbox = foodTarget.Hitbox
		if model and model.Parent and hitbox and hitbox:IsA("BasePart") then
			local distance = (hitbox.Position - ownerHitbox.Position).Magnitude
			if distance <= selectedDistance then
				selectedDistance = distance
				selectedFood = {
					kind = "Food",
					model = model,
					foodId = foodTarget.FoodId,
				}
				selectedPosition = hitbox.Position
			end
		end
	end
	return selectedFood, selectedPosition
end

local function resolveTarget(context, target: Target, _params: { [string]: any }): (Model?, BasePart?)
	if target.kind == "Player" then
		local targetPlayer = target.player
		if not targetPlayer
			or (target.lockExpiresAt ~= nil and os.clock() > target.lockExpiresAt)
			or not isValidEnemyPlayer(context, context.player, targetPlayer) then
			return nil, nil
		end
		return getLauncherTarget(context, targetPlayer)
	end

	if target.kind == "Food" and target.model and target.foodId then
		local foodService = context.FoodService
		if not foodService or typeof(foodService.IsActiveHPFood) ~= "function"
			or not foodService:IsActiveHPFood(target.model, target.foodId) then
			return nil, nil
		end
		local hitbox = target.model:FindFirstChild("Hitbox")
		if hitbox and hitbox:IsA("BasePart") then
			return target.model, hitbox
		end
	end
	return nil, nil
end

local function getProjectileFolder(): Folder
	local existing = Workspace:FindFirstChild(PROJECTILE_FOLDER_NAME)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = PROJECTILE_FOLDER_NAME
	folder.Parent = Workspace
	return folder
end

local function getProjectileTemplate(): Model?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local prefabs = assets and assets:FindFirstChild("Prefabs")
	local template = prefabs and prefabs:FindFirstChild("PlasmaBall")
	if not (template and template:IsA("Model")) then
		if not warnedMissingPrefab then
			warn("[PlasmaBall] Missing ReplicatedStorage.Assets.Prefabs.PlasmaBall (Model); Phoenix projectile attacks are disabled until the prefab is added.")
			warnedMissingPrefab = true
		end
		return nil
	end
	return template
end

local function getSpawnFrame(context): (CFrame?, Model?)
	local playerService = context.PlayerService
	if not playerService or typeof(playerService.GetRoot) ~= "function" then
		return nil, nil
	end
	local root = playerService:GetRoot(context.player)
	local pawn = if typeof(playerService.GetPawn) == "function" then playerService:GetPawn(context.player) else nil
	if not (root and root:IsA("BasePart") and pawn and pawn.Parent) then
		return nil, nil
	end

	local movementAttachment = root:FindFirstChild("LauncherMovementAttachment")
	local followOrigin = if movementAttachment and movementAttachment:IsA("Attachment")
		then movementAttachment.WorldCFrame
		else root.CFrame

	-- ClientPetController snaps Phoenix to this shared slot plus CastLiftHeight
	-- as the Cast begins. Spawn PlasmaBall at that same apex position so the shot
	-- visibly leaves from above; target-facing rotation does not alter this position.
	local spawnFrame = PetFollowLayout.GetFollowCFrame(
		followOrigin,
		context.slot,
		PetRenderConfig.CastLiftHeight
	)
	return spawnFrame, pawn
end

local function destroyProjectile(projectileState: ProjectileState)
	if projectileState.model and projectileState.model.Parent then
		projectileState.model:Destroy()
	end
end

local function clearProjectiles(runtime: RuntimeState)
	for _, projectileState in ipairs(runtime.projectiles) do
		destroyProjectile(projectileState)
	end
	table.clear(runtime.projectiles)
end

local function createProjectile(
	context,
	target: Target,
	origin: Vector3,
	targetPosition: Vector3,
	ownerPawn: Model
): ProjectileState?
	local template = getProjectileTemplate()
	if not template then return nil end

	local projectile = template:Clone()
	local primaryPart = projectile.PrimaryPart or projectile:FindFirstChildWhichIsA("BasePart", true)
	if not primaryPart then
		if not warnedInvalidPrefab then
			warn("[PlasmaBall] Assets.Prefabs.PlasmaBall has no BasePart/PrimaryPart; Phoenix projectile attacks are disabled.")
			warnedInvalidPrefab = true
		end
		projectile:Destroy()
		return nil
	end
	projectile.PrimaryPart = primaryPart
	for _, descendant in ipairs(projectile:GetDescendants()) do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.Massless = true
			descendant.CanCollide = false
			descendant.CanTouch = false
			descendant.CanQuery = false
			descendant.CastShadow = false
		elseif descendant:IsA("Script") or descendant:IsA("LocalScript") then
			descendant:Destroy()
		elseif descendant:IsA("ParticleEmitter") or descendant:IsA("Trail") or descendant:IsA("Beam") then
			descendant.Enabled = true
		end
	end

	local direction = targetPosition - origin
	if direction.Magnitude < 0.001 then
		direction = Vector3.zAxis
	else
		direction = direction.Unit
	end
	projectile:PivotTo(CFrame.lookAt(origin, origin + direction))
	projectile.Parent = getProjectileFolder()

	local filterInstances: { Instance } = { ownerPawn, projectile }
	local ownerCharacter = context.player.Character
	if ownerCharacter and ownerCharacter ~= ownerPawn then
		table.insert(filterInstances, ownerCharacter)
	end
	local raycastParams = RaycastParams.new()
	raycastParams.FilterType = Enum.RaycastFilterType.Exclude
	raycastParams.FilterDescendantsInstances = filterInstances
	raycastParams.IgnoreWater = true
	raycastParams.RespectCanCollide = false

	return {
		model = projectile,
		raycastParams = raycastParams,
		position = origin,
		direction = direction,
		target = target,
		age = 0,
	}
end

local function isTargetHit(resultInstance: Instance, targetModel: Model): boolean
	return resultInstance == targetModel or resultInstance:IsDescendantOf(targetModel)
end

local function spherecastSkippingCommonFood(
	origin: Vector3,
	radius: number,
	displacement: Vector3,
	raycastParams: RaycastParams,
	foodService: any,
	ignoredModel: Model?
): RaycastResult?
	local originalFilter = raycastParams.FilterDescendantsInstances
	local filteredInstances = table.clone(originalFilter)
	local result: RaycastResult? = nil

	for _ = 1, MAX_COMMON_FOOD_PASSTHROUGHS_PER_CAST do
		raycastParams.FilterDescendantsInstances = filteredInstances
		result = Workspace:Spherecast(origin, radius, displacement, raycastParams)
		if not result then
			raycastParams.FilterDescendantsInstances = originalFilter
			return nil
		end

		local commonFoodModel: Model? = nil
		if foodService and typeof(foodService.GetCommonFoodModelFromInstance) == "function" then
			commonFoodModel = foodService:GetCommonFoodModelFromInstance(result.Instance)
		end
		local isIgnoredModelHit = ignoredModel ~= nil and isTargetHit(result.Instance, ignoredModel)
		if not commonFoodModel and not isIgnoredModelHit then
			raycastParams.FilterDescendantsInstances = originalFilter
			return result
		end

		-- Common Food is transparent to this projectile. For a Player target,
		-- its body is also excluded from this sweep: damage is resolved separately
		-- at the configured distance from the target Hitbox center.
		if commonFoodModel then
			table.insert(filteredInstances, commonFoodModel)
		elseif ignoredModel then
			table.insert(filteredInstances, ignoredModel)
		end
	end

	-- Bound pass-through work for one Heartbeat. Any further hit is still a
	-- stopping collision instead of allowing unbounded model filtering.
	raycastParams.FilterDescendantsInstances = filteredInstances
	result = Workspace:Spherecast(origin, radius, displacement, raycastParams)
	-- The bounded fallback may reach the targeted Player after many Common Food
	-- pass-throughs. Never let that broad-body result bypass the center-radius rule.
	if result and ignoredModel and isTargetHit(result.Instance, ignoredModel) then
		table.insert(filteredInstances, ignoredModel)
		raycastParams.FilterDescendantsInstances = filteredInstances
		result = Workspace:Spherecast(origin, radius, displacement, raycastParams)
	end
	raycastParams.FilterDescendantsInstances = originalFilter
	return result
end

local function applyProjectileImpactToInstance(context, hitInstance: Instance, params: { [string]: any }): boolean
	local damage = math.max(0, tonumber(params.projectileDamage) or 1500)
	if damage <= 0 then return false end

	-- Resolve the actual HP Food touched, not just the originally selected target.
	-- An HP Food in front of a Player must receive the projectile hit.
	local foodService = context.FoodService
	if foodService and typeof(foodService.GetActiveHPFoodFromInstance) == "function" then
		local foodModel, _foodId = foodService:GetActiveHPFoodFromInstance(hitInstance)
		if foodModel then
			if typeof(foodService.ApplyDamageToFood) == "function" then
				foodService:ApplyDamageToFood(foodModel, damage, context.player, false)
			end
			return true
		end
	end

	-- Player damage is applied only when the physical hit belongs to a valid
	-- enemy Launcher pawn or Human character. An ineligible Player still stops the projectile.
	local damagePipeline = context.DamagePipelineService
	if not damagePipeline or typeof(damagePipeline.ApplyDamage) ~= "function" then
		return false
	end
	local playerService = context.PlayerService
	if not playerService or typeof(playerService.GetHitbox) ~= "function" then
		return false
	end
	for _, candidate in ipairs(Players:GetPlayers()) do
		local targetModel = getLauncherTarget(context, candidate)
		if targetModel and targetModel.Parent and isTargetHit(hitInstance, targetModel) then
			if isValidEnemyPlayer(context, context.player, candidate) then
				damagePipeline:ApplyDamage(candidate, damage, context.player, nil, {
					SourceType = "PetProjectile",
					SuppressReflect = true,
				})
				return true
			end
			return false
		end
	end

	return false
end

local function updateProjectile(context, projectileState: ProjectileState, dt: number, params: { [string]: any }): boolean
	local model = projectileState.model
	if not model or not model.Parent then
		return false
	end
	local deltaTime = math.max(0, dt)
	local lifetime = math.max(0.1, tonumber(params.projectileLifetime) or 5)
	projectileState.age += deltaTime
	if projectileState.age >= lifetime then
		return false
	end

	local targetModel, targetHitbox = resolveTarget(context, projectileState.target, params)
	if not (targetModel and targetHitbox) then
		return false
	end

	local offset = targetHitbox.Position - projectileState.position
	local distance = offset.Magnitude
	local playerImpactCenterRadius = if projectileState.target.kind == "Player"
		then math.max(0, tonumber(params.playerImpactCenterRadius) or 4)
		else nil
	if playerImpactCenterRadius and distance <= playerImpactCenterRadius then
		applyProjectileImpactToInstance(context, targetHitbox, params)
		return false
	end
	if distance < 0.001 then
		applyProjectileImpactToInstance(context, targetHitbox, params)
		return false
	end

	-- Home toward the target's latest position on every Heartbeat. The
	-- configured turn response makes the projectile curve instead of snapping.
	local desiredDirection = offset.Unit
	local currentDirection = projectileState.direction
	if currentDirection.Magnitude < 0.001 then
		currentDirection = desiredDirection
	end
	local turnRate = math.max(0, tonumber(params.homingTurnRate) or 12)
	local turnAlpha = 1 - math.exp(-turnRate * deltaTime)
	local steeredDirection = currentDirection:Lerp(desiredDirection, turnAlpha)
	local direction = if steeredDirection.Magnitude > 0.001
		then steeredDirection.Unit
		else desiredDirection
	projectileState.direction = direction

	local speed = math.max(1, tonumber(params.projectileSpeed) or 15)
	local travelDistance = math.min(speed * deltaTime, distance)
	if travelDistance <= 0 then return true end
	local displacement = direction * travelDistance
	local radius = math.max(0.1, tonumber(params.projectileRadius) or 1.5)
	local nextPosition = projectileState.position + displacement

	-- For Player targets, compute the exact first point where the projectile
	-- center enters the configured radius around the target Hitbox center.
	-- Stop the world sweep at that point so earlier HP Food/map obstructions
	-- still take precedence, while the Player's broad body bounds cannot hit early.
	local playerImpactPosition = if playerImpactCenterRadius
		then ProjectileGeometry.GetFirstSegmentPointWithinRadius(
			projectileState.position,
			nextPosition,
			targetHitbox.Position,
			playerImpactCenterRadius
		)
		else nil
	local castDisplacement = if playerImpactPosition
		then playerImpactPosition - projectileState.position
		else displacement
	local result = spherecastSkippingCommonFood(
		projectileState.position,
		radius,
		castDisplacement,
		projectileState.raycastParams,
		context.FoodService,
		if playerImpactCenterRadius then targetModel else nil
	)
	if result then
		applyProjectileImpactToInstance(context, result.Instance, params)
		-- The projectile stops on its first non-Common collision. HP Food or
		-- world obstructions before the Player impact radius retain precedence.
		return false
	end

	if playerImpactPosition then
		projectileState.position = playerImpactPosition
		model:PivotTo(CFrame.lookAt(playerImpactPosition, playerImpactPosition + direction))
		applyProjectileImpactToInstance(context, targetHitbox, params)
		return false
	end

	projectileState.position = nextPosition
	model:PivotTo(CFrame.lookAt(nextPosition, nextPosition + direction))

	-- Food targets retain their physical Hitbox collision behavior. Player
	-- targets never use their broad Hitbox bounds as an early-impact shortcut.
	if projectileState.target.kind == "Food" then
		local targetRadius = targetHitbox.Size.Magnitude * 0.5
		if (targetHitbox.Position - nextPosition).Magnitude <= targetRadius + radius then
			applyProjectileImpactToInstance(context, targetHitbox, params)
			return false
		end
	end
	return true
end

local function isOwnerCombatActive(context): boolean
	-- Spawn protection should not disable the owner's outgoing Phoenix attack.
	if not isCombatPhase(context) or not isLauncherParticipant(context, context.player, false) then
		return false
	end
	return true
end

function PlasmaBall.OnInit(context)
	local params = readParams(context)
	local runtime = {
		nextAttackAt = os.clock() + 0.25,
		projectiles = {},
		lockedPlayerTarget = nil,
		playerTargetLockExpiresAt = 0,
		damageDealtConnection = nil,
	} :: RuntimeState
	context.runtime = runtime

	-- A Player becomes the Phoenix target only after this owner has actually
	-- dealt HP damage to that Player. Each Phoenix instance owns its own lock.
	local eventBus = context.EventBus
	if eventBus and typeof(eventBus.On) == "function" then
		runtime.damageDealtConnection = eventBus:On("DamageDealt", function(attacker: Player, victim: Player, actualDamage: number)
			if attacker ~= context.player or victim == context.player or (tonumber(actualDamage) or 0) <= 0 then
				return
			end
			runtime.lockedPlayerTarget = victim
			runtime.playerTargetLockExpiresAt = os.clock()
				+ math.max(0.1, tonumber(params.playerTargetLockDuration) or 5)
		end)
	end

	-- Access the template once during activation so missing Studio assets are
	-- reported before the first target enters range.
	getProjectileTemplate()
	if type(params.attackInterval) ~= "number" then
		warn("[PlasmaBall] Missing projectile progression settings; using safe defaults.")
	end
end

function PlasmaBall.OnTick(context, dt: number)
	local runtime = context.runtime :: RuntimeState?
	if not runtime then return end
	local params = readParams(context)
	local now = os.clock()

	if not isOwnerCombatActive(context) then
		clearProjectiles(runtime)
		runtime.lockedPlayerTarget = nil
		runtime.playerTargetLockExpiresAt = 0
		runtime.nextAttackAt = now + math.max(0.1, tonumber(params.attackInterval) or 3)
		return
	end

	-- A newly damaged Player immediately takes priority, even when a projectile
	-- was already travelling toward Food or a different Player.
	local lockedPlayer = runtime.lockedPlayerTarget
	local hasValidLockedPlayerInRange = false
	if lockedPlayer and now <= runtime.playerTargetLockExpiresAt
		and isValidEnemyPlayer(context, context.player, lockedPlayer) then
		local targetRange = math.max(1, tonumber(params.targetRange) or 40)
		local ownerHitbox = context.PlayerService and context.PlayerService:GetHitbox(context.player)
		local targetModel, targetHitbox = getLauncherTarget(context, lockedPlayer)
		if ownerHitbox and targetModel and targetHitbox
			and (targetHitbox.Position - ownerHitbox.Position).Magnitude <= targetRange then
			hasValidLockedPlayerInRange = true
			for _, projectileState in ipairs(runtime.projectiles) do
				if projectileState.target.kind ~= "Player" or projectileState.target.player ~= lockedPlayer then
					projectileState.target = {
						kind = "Player",
						player = lockedPlayer,
						model = targetModel,
						lockExpiresAt = runtime.playerTargetLockExpiresAt,
					}
				end
			end
		end
	end

	if lockedPlayer and not hasValidLockedPlayerInRange then
		runtime.lockedPlayerTarget = nil
		runtime.playerTargetLockExpiresAt = 0
		-- Drop old Player-directed shots at the same time the lock becomes
		-- invalid, so they cannot keep chasing a target beyond the 40-stud range.
		for index = #runtime.projectiles, 1, -1 do
			if runtime.projectiles[index].target.kind == "Player" then
				destroyProjectile(runtime.projectiles[index])
				table.remove(runtime.projectiles, index)
			end
		end
	end

	for index = #runtime.projectiles, 1, -1 do
		local projectileState = runtime.projectiles[index]
		if not updateProjectile(context, projectileState, dt, params) then
			destroyProjectile(projectileState)
			table.remove(runtime.projectiles, index)
		end
	end

	local interval = math.max(0.1, tonumber(params.attackInterval) or 3)
	local maxActive = math.max(1, math.floor(tonumber(params.maxActiveProjectiles) or 1))
	if now < runtime.nextAttackAt or #runtime.projectiles >= maxActive then return end

	local target, targetPosition = chooseTarget(context, params, runtime)
	if not (target and targetPosition) then
		runtime.nextAttackAt = now + 0.25
		return
	end

	local spawnFrame, ownerPawn = getSpawnFrame(context)
	if not (spawnFrame and ownerPawn) then
		runtime.nextAttackAt = now + 0.5
		return
	end

	local projectileState = createProjectile(context, target, spawnFrame.Position, targetPosition, ownerPawn)
	runtime.nextAttackAt = now + interval
	if not projectileState then return end
	table.insert(runtime.projectiles, projectileState)
	PetVisualSignal.TriggerCast(
		context.player,
		"PlasmaBall",
		targetPosition,
		math.max(0.1, tonumber(params.castFacingDuration) or 1.25)
	)
end

function PlasmaBall.OnDestroy(context)
	local runtime = context.runtime :: RuntimeState?
	if runtime then
		if runtime.damageDealtConnection then
			runtime.damageDealtConnection:Disconnect()
			runtime.damageDealtConnection = nil
		end
		clearProjectiles(runtime)
	end
	context.runtime = nil
end

return PlasmaBall
