--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RemoteContracts = require(ReplicatedStorage.Shared.RemoteContracts)
local GameStates = require(ReplicatedStorage.Shared.Constants.GameStates)
local ServiceResolver = require(script.Parent.Infrastructure.ServiceResolver)

local MonetizationService = {}
MonetizationService.__index = MonetizationService

type Context = {
	Services: any,
	Remotes: Folder,
	EventBus: any,
}

function MonetizationService.new(context: Context)
	local self = setmetatable({}, MonetizationService)
	self._context = context
	return self
end

function MonetizationService:Init()
	local purchaseRespawn = self._context.Remotes:FindFirstChild(RemoteContracts.Names.PurchaseRespawn) :: RemoteEvent?
	local requestRespawn = self._context.Remotes:FindFirstChild(RemoteContracts.Names.RequestRespawn) :: RemoteEvent?

	if purchaseRespawn then
		purchaseRespawn.OnServerEvent:Connect(function(player)
			self:HandleRespawnRequest(player)
		end)
	end
	if requestRespawn then
		requestRespawn.OnServerEvent:Connect(function(player)
			self:HandleRespawnRequest(player)
		end)
	end
end

function MonetizationService:HandleRespawnRequest(player: Player)
	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	local state = stateService and stateService:GetState(player)
	if not state
		or state.LocationState ~= GameStates.SessionState.Arena
		or state.IsAlive == true
		or state.IsTeleporting == true then
		return
	end

	local roundService = ServiceResolver.Get(self._context, "RoundService")
	local roundState = roundService and roundService:GetState()
	if roundState == GameStates.MapRoundState.RoundEnd
		or roundState == GameStates.MapRoundState.PostRound
		or roundState == GameStates.MapRoundState.Lobby then
		return
	end

	local rateLimiter = ServiceResolver.Get(self._context, "RateLimiter")
	if rateLimiter and not rateLimiter:Allow("RespawnRequest", tostring(player.UserId), 1, os.clock()) then
		return
	end

	-- Respawn in the existing logical location and active mode only. This legacy
	-- Remote is not a Lobby escape, and cannot revive a living player mid-round.
	local playerService = ServiceResolver.Get(self._context, "PlayerService")
	if playerService and typeof(playerService.RespawnCurrentMode) == "function" then
		playerService:RespawnCurrentMode(player, nil, state.CurrentMap or "ArenaMap")
	end
end

return MonetizationService
