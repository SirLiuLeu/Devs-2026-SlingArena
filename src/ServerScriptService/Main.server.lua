--!strict

local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ServicesFolder = script.Parent:WaitForChild("Services")

local function requireSafe(moduleScript: Instance, moduleName: string)
	local ok, loaded = pcall(require, moduleScript)
	if not ok then
		error(string.format("[Bootstrap CRITICAL] Failed to require %s: %s", moduleName, tostring(loaded)), 0)
	end
	return loaded
end

local EventBus = requireSafe(ServicesFolder:WaitForChild("Infrastructure"):WaitForChild("EventBus"), "EventBus")
local ServiceRegistry = requireSafe(ServicesFolder:WaitForChild("Infrastructure"):WaitForChild("ServiceRegistry"), "ServiceRegistry")
local ServiceResolver = requireSafe(ServicesFolder:WaitForChild("Infrastructure"):WaitForChild("ServiceResolver"), "ServiceResolver")
local RateLimiter = requireSafe(ServicesFolder:WaitForChild("Infrastructure"):WaitForChild("RateLimiter"), "RateLimiter")
local PlayerStateService = requireSafe(ServicesFolder:WaitForChild("PlayerStateService"), "PlayerStateService")
local FlagService = requireSafe(ServicesFolder:WaitForChild("FlagService"), "FlagService")
local PlayerService = requireSafe(ServicesFolder:WaitForChild("PlayerService"):WaitForChild("PlayerService"), "PlayerService")
local TeamService = requireSafe(ServicesFolder:WaitForChild("TeamService"), "TeamService")
local LauncherService = requireSafe(ServicesFolder:WaitForChild("LauncherService"):WaitForChild("LauncherService"), "LauncherService")
local MapService = requireSafe(ServicesFolder:WaitForChild("MapService"), "MapService")
local FoodService = requireSafe(ServicesFolder:WaitForChild("FoodService"), "FoodService")
local CollisionService = requireSafe(ServicesFolder:WaitForChild("CollisionService"), "CollisionService")
local HitCooldownDedupe = requireSafe(ServicesFolder:WaitForChild("Helpers"):WaitForChild("HitCooldownDedupe"), "HitCooldownDedupe")
local DamagePipelineService = requireSafe(ServicesFolder:WaitForChild("DamagePipelineService"), "DamagePipelineService")
local GrowthService = requireSafe(ServicesFolder:WaitForChild("GrowthService"), "GrowthService")
local TrapService = requireSafe(ServicesFolder:WaitForChild("TrapService"), "TrapService")
local RoundService = requireSafe(ServicesFolder:WaitForChild("RoundService"), "RoundService")
local SafeZoneService = requireSafe(ServicesFolder:WaitForChild("SafeZoneService"), "SafeZoneService")
local MonetizationService = requireSafe(ServicesFolder:WaitForChild("MonetizationService"), "MonetizationService")
local LeaderboardService = requireSafe(ServicesFolder:WaitForChild("LeaderboardService"), "LeaderboardService")
local PlayerDataService = requireSafe(ServicesFolder:WaitForChild("PlayerDataService"), "PlayerDataService")
local OnlineRewardService = requireSafe(ServicesFolder:WaitForChild("OnlineRewardService"), "OnlineRewardService")
local DailyLoginService = requireSafe(ServicesFolder:WaitForChild("DailyLoginService"), "DailyLoginService")
local BombService = requireSafe(ServicesFolder:WaitForChild("BombService"), "BombService")
local ItemService = requireSafe(ServicesFolder:WaitForChild("ItemService"), "ItemService")
local ShopService = requireSafe(ServicesFolder:WaitForChild("ShopService"), "ShopService")
local PetService = requireSafe(ServicesFolder:WaitForChild("PetService"):WaitForChild("PetService"), "PetService")
local LauncherInventoryService = requireSafe(ServicesFolder:WaitForChild("LauncherInventoryService"), "LauncherInventoryService")
local PetAbilityService = requireSafe(ServicesFolder:WaitForChild("PetAbilityService"):WaitForChild("PetAbilityService"), "PetAbilityService")
local ProgressPointService = requireSafe(ServicesFolder:WaitForChild("ProgressPointService"), "ProgressPointService")
local QuestService = requireSafe(ServicesFolder:WaitForChild("QuestService"), "QuestService")
local NotificationService = requireSafe(ServicesFolder:WaitForChild("NotificationService"), "NotificationService")
local LauncherAbilityFolder = ServicesFolder:FindFirstChild("LauncherAbilityService")
if not LauncherAbilityFolder or not LauncherAbilityFolder:IsA("Folder") then
	error("[Bootstrap CRITICAL] Services.LauncherAbilityService must exist and be a Folder.", 0)
end

local LauncherAbilityModule = LauncherAbilityFolder:FindFirstChild("LauncherAbilityService")
if not LauncherAbilityModule or not LauncherAbilityModule:IsA("ModuleScript") then
	error("[Bootstrap CRITICAL] Services.LauncherAbilityService.LauncherAbilityService must exist and be a ModuleScript.", 0)
end

local LauncherAbilityService = requireSafe(LauncherAbilityModule, "LauncherAbilityService")

local RemoteContracts = require(ReplicatedStorage.Shared.RemoteContracts)

local function ensureCollisionGroup(name)
	pcall(function()
		PhysicsService:RegisterCollisionGroup(name)
	end)
end

ensureCollisionGroup("Players")
ensureCollisionGroup("Environment")
PhysicsService:CollisionGroupSetCollidable("Players", "Players", true)
PhysicsService:CollisionGroupSetCollidable("Players", "Environment", true)

local remotesInstance = ReplicatedStorage:FindFirstChild("LauncherArenaRemotes")
if not remotesInstance then
	error("[RemoteSetup CRITICAL] ReplicatedStorage.LauncherArenaRemotes is missing.", 0)
end
if not remotesInstance:IsA("Folder") then
	error(string.format(
		"[RemoteSetup CRITICAL] ReplicatedStorage.LauncherArenaRemotes must be a Folder; found %s.",
		remotesInstance.ClassName
	), 0)
end

local remotesFolder = remotesInstance :: Folder
for _, remoteName in pairs(RemoteContracts.Names) do
	local remote = remotesFolder:FindFirstChild(remoteName)
	if not remote then
		error(string.format(
			"[RemoteSetup CRITICAL] Required RemoteEvent ReplicatedStorage.LauncherArenaRemotes.%s is missing.",
			remoteName
		), 0)
	elseif not remote:IsA("RemoteEvent") then
		error(string.format(
			"[RemoteSetup CRITICAL] ReplicatedStorage.LauncherArenaRemotes.%s must be a RemoteEvent; found %s.",
			remoteName,
			remote.ClassName
		), 0)
	end
end

local context = {
	Remotes = remotesFolder,
	Services = {},
	EventBus = EventBus and EventBus.new() or nil,
	ServiceRegistry = ServiceRegistry and ServiceRegistry.new() or nil,
}

local phaseRuns: { [string]: boolean } = {}

local function runServicePhase(serviceName: string, phase: "Init" | "Start")
	local phaseKey = serviceName .. ":" .. phase
	if phaseRuns[phaseKey] then
		error(string.format("[Bootstrap CRITICAL] Duplicate %s phase call for %s.", phase, serviceName), 0)
	end

	local service = ServiceResolver.Require(context, serviceName)

	local phaseMethod = service[phase]
	if typeof(phaseMethod) ~= "function" then
		phaseRuns[phaseKey] = true
		return
	end

	local ok, err = xpcall(function()
		phaseMethod(service)
	end, debug.traceback)
	if not ok then
		error(string.format("[Bootstrap CRITICAL] %s:%s failed; startup aborted: %s", serviceName, phase, tostring(err)), 0)
	end
	phaseRuns[phaseKey] = true
end

local serviceConstructors = {
	RateLimiter = RateLimiter,
	PlayerStateService = PlayerStateService,
	FlagService = FlagService,
	TeamService = TeamService,
	PlayerService = PlayerService,
	LauncherService = LauncherService,
	MapService = MapService,
	FoodService = FoodService,
	CollisionService = CollisionService,
	HitCooldownDedupe = HitCooldownDedupe,
	DamagePipelineService = DamagePipelineService,
	GrowthService = GrowthService,
	TrapService = TrapService,
	RoundService = RoundService,
	LauncherAbilityService = LauncherAbilityService,
	SafeZoneService = SafeZoneService,
	MonetizationService = MonetizationService,
	LeaderboardService = LeaderboardService,
	PlayerDataService = PlayerDataService,
	OnlineRewardService = OnlineRewardService,
	DailyLoginService = DailyLoginService,
	BombService = BombService,
	ItemService = ItemService,
	ShopService = ShopService,
	PetService = PetService,
	LauncherInventoryService = LauncherInventoryService,
	PetAbilityService = PetAbilityService,
	ProgressPointService = ProgressPointService,
	QuestService = QuestService,
	NotificationService = NotificationService,
}

for serviceName, constructor in pairs(serviceConstructors) do
	if not constructor or typeof(constructor.new) ~= "function" then
		error(string.format("[Bootstrap CRITICAL] Missing constructor for service %s.", serviceName), 0)
	end

	local ok, service = xpcall(function()
		return constructor.new(context)
	end, debug.traceback)
	if not ok or not service then
		error(string.format("[Bootstrap CRITICAL] Failed to construct service %s; startup aborted: %s", serviceName, tostring(service)), 0)
	end

	context.Services[serviceName] = service
	if context.ServiceRegistry then
		context.ServiceRegistry:Register(serviceName, service)
	end
end

local initializationOrder = {
	"RateLimiter",
	"PlayerDataService",
	"OnlineRewardService",
	"DailyLoginService",
	"PlayerStateService",
	"BombService",
	"ItemService",
	"ShopService",
	"PetService",
	"PetAbilityService",
	"FlagService",
	"TeamService",
	"MapService",
	"PlayerService",
	"FoodService",
	"LauncherService",
	"LauncherInventoryService",
	"HitCooldownDedupe",
	"CollisionService",
	"DamagePipelineService",
	"GrowthService",
	"TrapService",
	"LauncherAbilityService",
	"SafeZoneService",
	"MonetizationService",
	"LeaderboardService",
	"ProgressPointService",
	"QuestService",
	"NotificationService",
	"RoundService",
}

for _, serviceName in ipairs(initializationOrder) do
	runServicePhase(serviceName, "Init")
end

for _, serviceName in ipairs(initializationOrder) do
	runServicePhase(serviceName, "Start")
end
