--!strict

local Players = game:GetService("Players")

local RateLimiter = {}
RateLimiter.__index = RateLimiter

export type BucketConfig = { Capacity: number, RefillPerSecond: number }

type Bucket = { tokens: number, updatedAt: number }

local DEFAULTS: { [string]: BucketConfig } = {
	RemoteDefault = { Capacity = 30, RefillPerSecond = 15 },
	ReportCollision = { Capacity = 8, RefillPerSecond = 6 },
	ReportFoodHit = { Capacity = 12, RefillPerSecond = 8 },
	MoveRequest = { Capacity = 20, RefillPerSecond = 20 },
	-- Shared join/leave bucket prevents rapid Lobby/Arena oscillation during Awaits.
	ArenaTransition = { Capacity = 2, RefillPerSecond = 1 },
	PetMutation = { Capacity = 3, RefillPerSecond = 1 },
	InventoryMutation = { Capacity = 3, RefillPerSecond = 1 },
	ShopPurchase = { Capacity = 3, RefillPerSecond = 1 },
	ItemConsume = { Capacity = 4, RefillPerSecond = 2 },
	RespawnRequest = { Capacity = 1, RefillPerSecond = 0.5 },
}

function RateLimiter.new(_context: any)
	local self = setmetatable({}, RateLimiter)
	self._buckets = {} :: { [string]: Bucket }
	self._warnedUnknownScopes = {} :: { [string]: boolean }
	self._playerRemovingConnection = nil :: RBXScriptConnection?
	return self
end

function RateLimiter:Init() end

function RateLimiter:Start()
	if self._playerRemovingConnection then
		return
	end

	self._playerRemovingConnection = Players.PlayerRemoving:Connect(function(player: Player)
		self:ClearPlayer(player.UserId)
	end)
end

function RateLimiter:_configFor(scope: string): BucketConfig
	local config = DEFAULTS[scope]
	if config then
		return config
	end

	if not self._warnedUnknownScopes[scope] then
		self._warnedUnknownScopes[scope] = true
		warn(string.format("[RateLimiter] Unknown scope '%s'; using RemoteDefault limits.", scope))
	end

	return DEFAULTS.RemoteDefault
end

function RateLimiter:Allow(scope: string, key: string, cost: number?, now: number?): boolean
	if type(scope) ~= "string" or scope == "" or type(key) ~= "string" or key == "" then
		return false
	end
	local cfg = self:_configFor(scope)
	local tokenCost = math.max(cost or 1, 0)
	local t = now or os.clock()
	local bucketKey = `{scope}:{key}`
	local bucket = self._buckets[bucketKey]
	if not bucket then
		bucket = { tokens = cfg.Capacity, updatedAt = t }
		self._buckets[bucketKey] = bucket
	end
	local elapsed = math.max(0, t - bucket.updatedAt)
	bucket.tokens = math.min(cfg.Capacity, bucket.tokens + elapsed * cfg.RefillPerSecond)
	bucket.updatedAt = t
	if bucket.tokens < tokenCost then
		return false
	end
	bucket.tokens -= tokenCost
	return true
end

function RateLimiter:Clear(scopePrefix: string)
	local prefix = `{scopePrefix}:`
	for key in pairs(self._buckets) do
		if string.sub(key, 1, #prefix) == prefix then
			self._buckets[key] = nil
		end
	end
end

function RateLimiter:ClearPlayer(userId: number | string)
	local suffix = ":" .. tostring(userId)
	for bucketKey in pairs(self._buckets) do
		if string.sub(bucketKey, -#suffix) == suffix then
			self._buckets[bucketKey] = nil
		end
	end
end

function RateLimiter:Destroy()
	if self._playerRemovingConnection then
		self._playerRemovingConnection:Disconnect()
		self._playerRemovingConnection = nil
	end

	table.clear(self._buckets)
	table.clear(self._warnedUnknownScopes)
end

return RateLimiter
