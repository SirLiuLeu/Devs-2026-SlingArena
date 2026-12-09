--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local BalanceConfig = require(ReplicatedStorage.Shared.Config.BalanceConfig)
local RemoteContracts = require(ReplicatedStorage.Shared.RemoteContracts)
local ServiceResolver = require(script.Parent.Infrastructure.ServiceResolver)

type Context = {
	EventBus: any,
	Services: any,
	Remotes: Folder?,
}

local GrowthService = {}
GrowthService.__index = GrowthService


function GrowthService.new(context: Context)
	local self = setmetatable({}, GrowthService)
	self._context = context
	return self
end

function GrowthService:GrantExperience(player: Player, amount: number, _reason: string?)
	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	if not stateService then
		warn("[GrowthService] PlayerStateService unavailable; EXP skipped.")
		return
	end

	local baseAmount = math.max(0, amount)
	if baseAmount <= 0 then
		return
	end

	-- The source player always receives the full EXP amount. Team sharing is an
	-- additional EXP grant and never changes LastHit reward ownership.
	stateService:GrantExp(player, baseAmount)
	if typeof(stateService.CanGainRoundExp) ~= "function" or not stateService:CanGainRoundExp(player) then
		return
	end

	local sourceState = stateService:GetState(player)
	if not sourceState or sourceState.TeamId == nil then
		return
	end

	local teamService = ServiceResolver.Get(self._context, "TeamService")
	local playerService = ServiceResolver.Get(self._context, "PlayerService")
	if not (teamService and typeof(teamService.IsFriendly) == "function"
		and playerService and typeof(playerService.GetRoot) == "function"
		and typeof(playerService.GetHitbox) == "function") then
		return
	end

	local sourceRoot = playerService:GetHitbox(player) or playerService:GetRoot(player)
	if not sourceRoot then
		return
	end

	local shareRadius = math.max(0, tonumber(BalanceConfig.TeamExpShareRadius) or 30)
	local shareAmount = baseAmount * math.max(0, tonumber(BalanceConfig.TeamExpShareMultiplier) or 0.5)
	if shareAmount <= 0 then
		return
	end

	for _, teammate in ipairs(Players:GetPlayers()) do
		if teammate ~= player
			and teammate.Parent == Players
			and teamService:IsFriendly(player, teammate)
			and stateService:CanGainRoundExp(teammate) then
			local teammateRoot = playerService:GetHitbox(teammate) or playerService:GetRoot(teammate)
			if teammateRoot and (teammateRoot.Position - sourceRoot.Position).Magnitude <= shareRadius then
				stateService:GrantExp(teammate, shareAmount)
			end
		end
	end
end

function GrowthService:Init()
	self._context.EventBus:On("PlayerKilled", function(killer: Player)
		local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
		if stateService then
			self:GrantExperience(killer, BalanceConfig.KillExp, "PlayerKill")
		else
			warn("[GrowthService] PlayerStateService unavailable; kill EXP skipped.")
		end
	end)

	self._context.EventBus:On("FoodConsumed", function(player: Player, expAmount: number)
		local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
		if stateService then
			self:GrantExperience(player, expAmount, "FoodConsumed")
		else
			warn("[GrowthService] PlayerStateService unavailable; food EXP skipped.")
		end
	end)

	local debugLevelUpRemote = self._context.Remotes and self._context.Remotes:FindFirstChild(RemoteContracts.Names.DebugLevelUp5)
	if debugLevelUpRemote and debugLevelUpRemote:IsA("RemoteEvent") then
		debugLevelUpRemote.OnServerEvent:Connect(function(player: Player)
			if not RunService:IsStudio() or not RemoteContracts.Validate(RemoteContracts.Names.DebugLevelUp5) then return end
			local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
			if not (stateService and typeof(stateService.GrantLevelsForDebug) == "function") then
				warn("[GrowthService] PlayerStateService cannot grant debug levels.")
				return
			end
			local granted = stateService:GrantLevelsForDebug(player, 5)
			local state = stateService:GetState(player)
			print(string.format("[DEBUG_LEVEL_UP5] player=%s levelsGranted=%d level=%s", player.Name, granted, tostring(state and state.Level)))
		end)
	end
end

return GrowthService
