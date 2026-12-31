--!strict

local RemoteContracts = {}

local function isFiniteNumber(value: any): boolean
	return typeof(value) == "number"
		and value == value
		and value ~= math.huge
		and value ~= -math.huge
end

local function isFiniteVector3(value: any): boolean
	return typeof(value) == "Vector3"
		and isFiniteNumber(value.X)
		and isFiniteNumber(value.Y)
		and isFiniteNumber(value.Z)
end

RemoteContracts.Names = {
	MoveRequest = "MoveRequest",
	StartCharge = "StartCharge",
	ReleaseCharge = "ReleaseCharge",
	CancelCharge = "CancelCharge",
	RequestLaunch = "RequestLaunch",
	AbilityTrigger = "AbilityTrigger",
	ChangeTeam = "ChangeTeam",
	GameplayFeedback = "GameplayFeedback",
	StateUpdate = "StateUpdate",
	RequestStateSnapshot = "RequestStateSnapshot",
	UIStateUpdate = "UIStateUpdate",
	AttributeUpgrade = "AttributeUpgrade",
	RequestRespawn = "RequestRespawn",
	MatchStateUpdate = "MatchStateUpdate",
	PopupMessage = "PopupMessage",
	ZoneUpdate = "ZoneUpdate",
	PurchaseRespawn = "PurchaseRespawn",
	PurchaseMatchBuff = "PurchaseMatchBuff",
	PrestigeReset = "PrestigeReset",
	JoinArena = "JoinArena",
	LeaveArena = "LeaveArena",
	StartSafeZone = "StartSafeZone",
	Plus1Minute = "Plus1Minute",
	EndRound = "EndRound",
	TeleportRequest = "TeleportRequest",
	DebugSpawnFood = "DebugSpawnFood",
	DebugResetLauncher = "DebugResetLauncher",
	DebugLevelUp5 = "DebugLevelUp5",
	DebugCompleteQuest = "DebugCompleteQuest",
	ConsumeHpPotion = "ConsumeHpPotion",
	ConsumeItem = "ConsumeItem",
	ReportFoodHit = "ReportFoodHit",
	ReportCollision = "ReportCollision",
	ApplySelfBounce = "ApplySelfBounce",
	ApplyKnockback = "ApplyKnockback",
	ClientDoLaunch = "ClientDoLaunch",
	ReportLaunchStopped = "ReportLaunchStopped",
	KnockbackReplication = "KnockbackReplication",
	MatchScoreboardUpdate = "MatchScoreboardUpdate",
	GlobalTop100Update = "GlobalTop100Update",
	SetPlayerMode = "SetPlayerMode",
	ClockSyncRequest = "ClockSyncRequest",
	ClockSyncResponse = "ClockSyncResponse",
	QuestUpdate = "QuestUpdate",
	QuestClaim = "QuestClaim",
	QuestSkip = "QuestSkip",
	OnlineRewardRequest = "OnlineRewardRequest",
	OnlineRewardUpdate = "OnlineRewardUpdate",
	DailyLoginRequest = "DailyLoginRequest",
	DailyLoginUpdate = "DailyLoginUpdate",
	ResetTimeOnlineReward = "ResetTimeOnlineReward",
	Notification = "Notification",
	EquipPet = "EquipPet",
	UnequipPet = "UnequipPet",
	DeletePet = "DeletePet",
	UpgradePet = "UpgradePet",
	EquipLauncher = "EquipLauncher",
	UnequipLauncher = "UnequipLauncher",
	PurchaseDinamondPack = "PurchaseDinamondPack",
	PurchaseItem = "PurchaseItem",
	PurchaseLauncher = "PurchaseLauncher",
	PurchasePet = "PurchasePet",
	SellLauncher = "SellLauncher",
	CombineLaunchers = "CombineLaunchers",
}

RemoteContracts.Validators = {
	[RemoteContracts.Names.MoveRequest] = function(directionInput: any): boolean
		return isFiniteVector3(directionInput)
	end,
	[RemoteContracts.Names.StartCharge] = function(aimTarget: any): boolean
		return isFiniteVector3(aimTarget)
	end,
	[RemoteContracts.Names.ReleaseCharge] = function(aimTarget: any): boolean
		return isFiniteVector3(aimTarget)
	end,
	[RemoteContracts.Names.CancelCharge] = function(): boolean
		return true
	end,
	[RemoteContracts.Names.RequestLaunch] = function(payload: any): boolean
		if type(payload) ~= "table" or not isFiniteVector3(payload.aimTarget) then
			return false
		end
		-- The server owns charge timing, launch direction normalization and speed.
		for key in pairs(payload) do
			if key ~= "aimTarget" then
				return false
			end
		end
		return true
	end,
	[RemoteContracts.Names.AbilityTrigger] = function(payload: any): boolean
		return type(payload) == "table"
	end,
	[RemoteContracts.Names.AttributeUpgrade] = function(attributeName: any): boolean
		return typeof(attributeName) == "string"
	end,
	[RemoteContracts.Names.RequestRespawn] = function(respawnType: any): boolean
		return typeof(respawnType) == "string"
	end,
	[RemoteContracts.Names.TeleportRequest] = function(mapName: any, spawnName: any): boolean
		return typeof(mapName) == "string" and typeof(spawnName) == "string"
	end,
	[RemoteContracts.Names.ConsumeHpPotion] = function(): boolean
		return true
	end,
	[RemoteContracts.Names.ConsumeItem] = function(payload: any): boolean
		return type(payload) == "table" and typeof(payload.itemId) == "string" and #payload.itemId > 0 and #payload.itemId <= 80
	end,
	[RemoteContracts.Names.Plus1Minute] = function(): boolean
		return true
	end,
	[RemoteContracts.Names.DebugLevelUp5] = function(): boolean
		return true
	end,
	[RemoteContracts.Names.DebugCompleteQuest] = function(): boolean
		return true
	end,
	[RemoteContracts.Names.OnlineRewardRequest] = function(payload: any): boolean
		if type(payload) ~= "table" then return false end
		if payload.Action == "Snapshot" or payload.Action == "DebugCompleteCountdown" then
			return true
		end
		return payload.Action == "Claim"
			and typeof(payload.RewardId) == "string" and #payload.RewardId > 0 and #payload.RewardId <= 40
			and typeof(payload.CycleId) == "number" and payload.CycleId >= 1
	end,
	[RemoteContracts.Names.ResetTimeOnlineReward] = function(): boolean
		return true
	end,
	[RemoteContracts.Names.DailyLoginRequest] = function(payload: any): boolean
		if type(payload) ~= "table" then return false end
		if payload.Action == "Snapshot" or payload.Action == "DebugAdvance24h" then
			return true
		end
		return payload.Action == "Claim"
			and typeof(payload.Day) == "number" and payload.Day % 1 == 0 and payload.Day >= 1 and payload.Day <= 7
			and typeof(payload.CycleId) == "number" and payload.CycleId % 1 == 0 and payload.CycleId >= 1
	end,
	[RemoteContracts.Names.EndRound] = function(): boolean
		return true
	end,
	[RemoteContracts.Names.ReportFoodHit] = function(payload: any): boolean
		if type(payload) ~= "table" then
			return false
		end
		if typeof(payload.foodId) ~= "string" or #payload.foodId == 0 then
			return false
		end
		if payload.launchId ~= nil and typeof(payload.launchId) ~= "string" then
			return false
		end
		if payload.hitType ~= nil and typeof(payload.hitType) ~= "string" then
			return false
		end
		if payload.currPos ~= nil and typeof(payload.currPos) ~= "Vector3" then
			return false
		end
		if payload.velocity ~= nil and typeof(payload.velocity) ~= "Vector3" then
			return false
		end
		if payload.observedSpeed ~= nil and typeof(payload.observedSpeed) ~= "number" then
			return false
		end
		return true
	end,
	[RemoteContracts.Names.ReportCollision] = function(payload: any): boolean
		if type(payload) ~= "table" then
			return false
		end
		if typeof(payload.targetUserId) ~= "number" then
			return false
		end
		if typeof(payload.timestamp) ~= "number" then
			return false
		end
		if typeof(payload.launchId) ~= "string" or #payload.launchId == 0 then
			return false
		end
		if typeof(payload.sweepStart) ~= "Vector3" or typeof(payload.sweepEnd) ~= "Vector3" then
			return false
		end
		if typeof(payload.hitPosition) ~= "Vector3" then
			return false
		end
		if payload.surfaceNormal ~= nil and typeof(payload.surfaceNormal) ~= "Vector3" then
			return false
		end
		if payload.velocity ~= nil and typeof(payload.velocity) ~= "Vector3" then
			return false
		end
		if payload.observedSpeed ~= nil and typeof(payload.observedSpeed) ~= "number" then
			return false
		end
		return true
	end,
	[RemoteContracts.Names.ReportLaunchStopped] = function(payload: any): boolean
		return type(payload) == "table"
			and typeof(payload.launchId) == "string"
			and #payload.launchId > 0
			and #payload.launchId <= 64
			and isFiniteNumber(payload.observedSpeed)
			and payload.observedSpeed >= 0
	end,
	[RemoteContracts.Names.ChangeTeam] = function(teamId: any): boolean
		-- Shape validation is separate from team-ID validation so unknown strings are logged as InvalidTeam.
		return typeof(teamId) == "string" and #teamId > 0 and #teamId <= 32
	end,
	[RemoteContracts.Names.SetPlayerMode] = function(modeName: any): boolean
		return modeName == "Launcher" or modeName == "Human"
	end,
	[RemoteContracts.Names.RequestStateSnapshot] = function(): boolean
		return true
	end,
	[RemoteContracts.Names.ClockSyncRequest] = function(clientSendTime: any): boolean
		return typeof(clientSendTime) == "number"
	end,
	[RemoteContracts.Names.QuestClaim] = function(assignmentId: any): boolean
		return typeof(assignmentId) == "string" and #assignmentId > 0 and #assignmentId <= 80
	end,
	[RemoteContracts.Names.QuestSkip] = function(assignmentId: any): boolean
		return typeof(assignmentId) == "string" and #assignmentId > 0 and #assignmentId <= 80
	end,
	[RemoteContracts.Names.EquipPet] = function(instanceId: any): boolean
		return typeof(instanceId) == "string" and #instanceId > 0 and #instanceId <= 128
	end,
	[RemoteContracts.Names.DeletePet] = function(instanceId: any): boolean
		return typeof(instanceId) == "string" and #instanceId > 0 and #instanceId <= 128
	end,
	[RemoteContracts.Names.UnequipPet] = function(slotType: any): boolean
		return (typeof(slotType) == "number" and slotType >= 1 and slotType <= 3) or (typeof(slotType) == "string" and #slotType > 0 and #slotType <= 64)
	end,
	[RemoteContracts.Names.UpgradePet] = function(instanceId: any, expectedLevel: any): boolean
		return typeof(instanceId) == "string" and #instanceId > 0 and #instanceId <= 128
			and typeof(expectedLevel) == "number" and expectedLevel % 1 == 0 and expectedLevel >= 1 and expectedLevel <= 50
	end,
	[RemoteContracts.Names.EquipLauncher] = function(instanceId: any): boolean
		return typeof(instanceId) == "string" and #instanceId > 0 and #instanceId <= 128
	end,
	[RemoteContracts.Names.UnequipLauncher] = function(): boolean
		return true
	end,
	[RemoteContracts.Names.PurchaseDinamondPack] = function(packId: any): boolean
		return typeof(packId) == "string" and #packId > 0 and #packId <= 80
	end,
	[RemoteContracts.Names.PurchaseItem] = function(itemId: any, quantity: any): boolean
		return typeof(itemId) == "string" and #itemId > 0 and #itemId <= 80
			and typeof(quantity) == "number" and (quantity == 1 or quantity == 10)
	end,
	[RemoteContracts.Names.PurchaseLauncher] = function(launcherId: any): boolean
		return typeof(launcherId) == "string" and #launcherId > 0 and #launcherId <= 80
	end,
	[RemoteContracts.Names.PurchasePet] = function(abilityId: any): boolean
		return typeof(abilityId) == "string" and #abilityId > 0 and #abilityId <= 128
	end,
	[RemoteContracts.Names.SellLauncher] = function(instanceId: any): boolean
		return typeof(instanceId) == "string" and #instanceId > 0 and #instanceId <= 128
	end,
	[RemoteContracts.Names.CombineLaunchers] = function(payload: any): boolean
		if type(payload) ~= "table" or type(payload.instanceIds) ~= "table" then
			return false
		end
		if #payload.instanceIds ~= 3 then
			return false
		end
		if typeof(payload.requestId) ~= "number" or payload.requestId < 1 or payload.requestId % 1 ~= 0 then
			return false
		end
		local seen = {}
		for index = 1, 3 do
			local instanceId = payload.instanceIds[index]
			if typeof(instanceId) ~= "string" or #instanceId == 0 or #instanceId > 128 or seen[instanceId] then
				return false
			end
			seen[instanceId] = true
		end
		return true
	end,
}

function RemoteContracts.Validate(remoteName: string, ...: any): boolean
	local validator = RemoteContracts.Validators[remoteName]
	if not validator then
		return true
	end
	return validator(...)
end

return RemoteContracts
