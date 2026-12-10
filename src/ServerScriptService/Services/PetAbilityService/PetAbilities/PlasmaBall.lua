--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameStates = require(ReplicatedStorage.Shared.Constants.GameStates)
local PetVisualSignal = require(ReplicatedStorage.Shared.Utils.PetVisualSignal)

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
	local model = if typeof(playerService.GetPawn) == "function" then playerService:GetPawn(player) else nil
	local hitbox = if typeof(playerService.GetHitbox) == "function" then playerService:GetHitbox(player) else nil
	if not (model and model.Parent and hitbox and hitbox:IsA("BasePart")) then
		return nil, nil
	end
	return model, hitbox
end

local function isValidEnemyPlayer(context, owner: Player, targetPlayer: Player): boolean
	if targetPlayer == owner or not isLauncherParticipant(context, targetPlayer) then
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

local function chooseTarget(context, params: { [string]: any }): (Target?, Vector3?)
	local owner = context.player
	local playerService = context.PlayerService
	local ownerHitbox = playerService and playerService:GetHitbox(owner)
	if not ownerHitbox then return nil, nil end

	local targetRange = math.max(1, tonumber(params.targetRange) or 20)
	local nearestPlayerTarget: Target? = nil
	local nearestPlayerPosition: Vector3? = nil
	local nearestPlayerDistance = targetRange

	-- Enemy Players always take priority over Food. Among valid Players, choose
	-- the nearest target accepted by the central friendly-fire rules.
	for _, candidate in ipairs(Players:GetPlayers()) do
		if isValidEnemyPlayer(context, owner, candidate) then
			local model, hitbox = getLauncherTarget(context, candidate)
			if model and hitbox then
				local distance = (hitbox.Position - ownerHitbox.Position).Magnitude
				if distance <= nearestPlayerDistance then
					nearestPlayerDistance = distance
					nearestPlayerPosition = hitbox.Position
					nearestPlayerTarget = {
						kind = "Player",
						player = candidate,
						model = model,
					}
				end
			end
		end
	end

	if nearestPlayerTarget then
		return nearestPlayerTarget, nearestPlayerPosition
	end

	-- Food fallback is deliberately narrower: only live HP Food which this
	-- owner actually damaged within the recent-hit window can be selected.
	local foodService = context.FoodService
	if not foodService or typeof(foodService.GetRecentDamagedHPFood) ~= "function" then
		return nil, nil
	end
	local recentFoods = foodService:GetRecentDamagedHPFood(
		owner,
		math.max(0, tonumber(params.foodRecentHitWindow) or 5)
	)
	local selectedFood = nil
	local selectedDistance = targetRange
	for _, foodTarget in ipairs(recentFoods) do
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
			end
		end
	end
	if selectedFood then
		local foodModel = selectedFood.model
		local foodHitbox = foodModel and foodModel:FindFirstChild("Hitbox")
		if foodHitbox and foodHitbox:IsA("BasePart") then
			return selectedFood, foodHitbox.Position
		end
	end
	return nil, nil
end

local function resolveTarget(context, target: Target, params: { [string]: any }): (Model?, BasePart?)
	if target.kind == "Player" then
		local targetPlayer = target.player
		if not targetPlayer or not isValidEnemyPlayer(context, context.player, targetPlayer) then
			return nil, nil
		end
		return getLauncherTarget(context, targetPlayer)
	end

	if target.kind == "Food" and target.model and target.foodId then
		local foodService = context.FoodService
		if not foodService or typeof(foodService.IsRecentDamagedHPFood) ~= "function"
			or not foodService:IsRecentDamagedHPFood(
				context.player,
				target.model,
				target.foodId,
				math.max(0, tonumber(params.foodRecentHitWindow) or 5)
			) then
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

local function getSpawnFrame(context, targetPosition: Vector3, params: { [string]: any }): (CFrame?, Model?)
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
	local frame = if movementAttachment and movementAttachment:IsA("Attachment")
		then movementAttachment.WorldCFrame
		else root.CFrame
	local targetDirection = Vector3.new(
		targetPosition.X - frame.Position.X,
		0,
		targetPosition.Z - frame.Position.Z
	)
	if targetDirection.Magnitude < 0.001 then
		targetDirection = Vector3.new(frame.LookVector.X, 0, frame.LookVector.Z)
	end
	if targetDirection.Magnitude < 0.001 then
		targetDirection = Vector3.zAxis
	end
	local heading = CFrame.lookAt(frame.Position, frame.Position + targetDirection.Unit)
	-- Match ClientPetController's lateral slot spacing / follow distance. The
	-- muzzle offset moves the origin slightly forward from the local Pet center.
	local slot = math.clamp(math.floor(tonumber(context.slot) or 1), 1, 2)
	local slotSpacing = math.max(0, tonumber(params.spawnSlotSpacing) or 3)
	local sideOffset = (slot - 1.5) * slotSpacing
	local followDistance = math.max(0, tonumber(params.spawnFollowDistance) or 6)
	local muzzleForwardOffset = math.max(0, tonumber(params.spawnMuzzleForwardOffset) or 1)
	local height = tonumber(params.spawnHeight) or 1
	local origin = heading.Position
		+ heading.RightVector * sideOffset
		+ heading.UpVector * height
		- heading.LookVector * math.max(0, followDistance - muzzleForwardOffset)
	return CFrame.new(origin), pawn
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
	foodService: any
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
		if not commonFoodModel then
			raycastParams.FilterDescendantsInstances = originalFilter
			return result
		end

		-- Common Food is transparent to this projectile. Excluding the whole Model
		-- lets the same swept cast find HP Food, Players, or map obstructions behind it.
		table.insert(filteredInstances, commonFoodModel)
	end

	-- Bound pass-through work for one Heartbeat. Any further hit is still a
	-- stopping collision instead of allowing unbounded model filtering.
	raycastParams.FilterDescendantsInstances = filteredInstances
	result = Workspace:Spherecast(origin, radius, displacement, raycastParams)
	raycastParams.FilterDescendantsInstances = originalFilter
	return result
end

local function applyProjectileImpactToInstance(context, hitInstance: Instance, params: { [string]: any }): boolean
	local damage = math.max(0, tonumber(params.projectileDamage) or 3000)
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
	-- enemy Launcher pawn. An ineligible Player still stops the projectile.
	local damagePipeline = context.DamagePipelineService
	if not damagePipeline or typeof(damagePipeline.ApplyDamage) ~= "function" then
		return false
	end
	local playerService = context.PlayerService
	if not playerService or typeof(playerService.GetPawn) ~= "function" then
		return false
	end
	for _, candidate in ipairs(Players:GetPlayers()) do
		local pawn = playerService:GetPawn(candidate)
		if pawn and pawn.Parent and isTargetHit(hitInstance, pawn) then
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
	local lifetime = math.max(0.1, tonumber(params.projectileLifetime) or 2)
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

	local speed = math.max(1, tonumber(params.projectileSpeed) or 100)
	local travelDistance = math.min(speed * deltaTime, distance)
	if travelDistance <= 0 then return true end
	local displacement = direction * travelDistance
	local radius = math.max(0.1, tonumber(params.projectileRadius) or 1.5)
	local result = spherecastSkippingCommonFood(
		projectileState.position,
		radius,
		displacement,
		projectileState.raycastParams,
		context.FoodService
	)
	if result then
		applyProjectileImpactToInstance(context, result.Instance, params)
		-- The projectile stops on its first non-Common collision. Only a valid
		-- HP Food or enemy Launcher pawn receives damage.
		return false
	end

	local nextPosition = projectileState.position + displacement
	projectileState.position = nextPosition
	model:PivotTo(CFrame.lookAt(nextPosition, nextPosition + direction))

	-- Covers a tiny final-step gap when intended target bounds overlap the
	-- projectile even though the swept cast did not report its Hitbox.
	local targetRadius = targetHitbox.Size.Magnitude * 0.5
	if (targetHitbox.Position - nextPosition).Magnitude <= targetRadius + radius then
		applyProjectileImpactToInstance(context, targetHitbox, params)
		return false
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
	context.runtime = {
		nextAttackAt = os.clock() + 0.25,
		projectiles = {},
	} :: RuntimeState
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
		runtime.nextAttackAt = now + math.max(0.1, tonumber(params.attackInterval) or 2)
		return
	end

	for index = #runtime.projectiles, 1, -1 do
		local projectileState = runtime.projectiles[index]
		if not updateProjectile(context, projectileState, dt, params) then
			destroyProjectile(projectileState)
			table.remove(runtime.projectiles, index)
		end
	end

	local interval = math.max(0.1, tonumber(params.attackInterval) or 2)
	local maxActive = math.max(1, math.floor(tonumber(params.maxActiveProjectiles) or 1))
	if now < runtime.nextAttackAt or #runtime.projectiles >= maxActive then return end

	local target, targetPosition = chooseTarget(context, params)
	if not (target and targetPosition) then
		runtime.nextAttackAt = now + 0.25
		return
	end

	local spawnFrame, ownerPawn = getSpawnFrame(context, targetPosition, params)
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
		clearProjectiles(runtime)
	end
	context.runtime = nil
end

return PlasmaBall
