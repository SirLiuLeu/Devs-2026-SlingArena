--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")

local PetsConfig = require(ReplicatedStorage.Shared.Config.PetsConfig)
local RemoteContracts = require(ReplicatedStorage.Shared.RemoteContracts)
local GameStates = require(ReplicatedStorage.Shared.Constants.GameStates)
local ServiceResolver = require(script.Parent.Parent.Infrastructure.ServiceResolver)

type Context = { Remotes: Folder?, EventBus: any?, Services: any?, ServiceRegistry: any? }

local PetService = {}
PetService.__index = PetService


function PetService.new(context: Context)
	local self = setmetatable({}, PetService)
	self._context = context
	self._equipRemote = context.Remotes and context.Remotes:FindFirstChild(RemoteContracts.Names.EquipPet) :: RemoteEvent?
	self._unequipRemote = context.Remotes and context.Remotes:FindFirstChild(RemoteContracts.Names.UnequipPet) :: RemoteEvent?
	self._deleteRemote = context.Remotes and context.Remotes:FindFirstChild(RemoteContracts.Names.DeletePet) :: RemoteEvent?
	self._upgradeRemote = context.Remotes and context.Remotes:FindFirstChild(RemoteContracts.Names.UpgradePet) :: RemoteEvent?
	return self
end

function PetService:Init()
	-- [DEBUG_TRACE] print(string.format("[DIAG][PetService] Init equipRemote=%s unequipRemote=%s upgradeRemote=%s t=%.3f", tostring(self._equipRemote ~= nil), tostring(self._unequipRemote ~= nil), tostring(self._upgradeRemote ~= nil), os.clock()))
	if self._equipRemote then
		self._equipRemote.OnServerEvent:Connect(function(player: Player, instanceId: string, slot: any)
			if RemoteContracts.Validate(RemoteContracts.Names.EquipPet, instanceId) then
				self:Equip(player, instanceId, slot)
			end
		end)
	end
	if self._unequipRemote then
		self._unequipRemote.OnServerEvent:Connect(function(player: Player, slot: any)
			if RemoteContracts.Validate(RemoteContracts.Names.UnequipPet, slot) then
				self:Unequip(player, slot)
			end
		end)
	end
	if self._deleteRemote then
		self._deleteRemote.OnServerEvent:Connect(function(player: Player, instanceId: string)
			if RemoteContracts.Validate(RemoteContracts.Names.DeletePet, instanceId) then
				self:Delete(player, instanceId)
			end
		end)
	end
	if self._upgradeRemote then
		self._upgradeRemote.OnServerEvent:Connect(function(player: Player, instanceId: string, expectedLevel: number)
			if RemoteContracts.Validate(RemoteContracts.Names.UpgradePet, instanceId, expectedLevel) then
				local success, reason, upgradedPet = self:Upgrade(player, instanceId, expectedLevel)
				self:_publishUpgradeResult(player, {
					Status = if success then "Upgraded" else "Rejected",
					Reason = reason,
					InstanceId = instanceId,
					Level = upgradedPet and upgradedPet.level,
				})
			end
		end)
	end
end

function PetService:_publishUpgradeResult(player: Player, result: { [string]: any })
	local feedbackRemote = self._context.Remotes and self._context.Remotes:FindFirstChild(RemoteContracts.Names.GameplayFeedback) :: RemoteEvent?
	if feedbackRemote then
		feedbackRemote:FireClient(player, { EventType = "PetUpgradeResult", Payload = result })
	end
end


function PetService:_publishEquipResult(player: Player, result: { [string]: any })
	local feedbackRemote = self._context.Remotes and self._context.Remotes:FindFirstChild(RemoteContracts.Names.GameplayFeedback) :: RemoteEvent?
	if feedbackRemote then
		feedbackRemote:FireClient(player, {
			EventType = "PetEquipResult",
			Payload = result,
		})
	end
	if self._context.EventBus then
		self._context.EventBus:Fire("PetEquipResult", player, result)
	end
end

function PetService:_dataService()
	return ServiceResolver.Get(self._context, "PlayerDataService")
end

function PetService:GetOwnedPets(player: Player): { [string]: any }
	local dataService = self:_dataService()
	if not dataService then return {} end
	return dataService:GetOwnedPets(player)
end

function PetService:GetEquippedPets(player: Player): { [string]: any }
	local dataService = self:_dataService()
	if not dataService then return {} end
	return dataService:GetEquippedPets(player)
end

function PetService:OwnsInstance(player: Player, instanceId: string): boolean
	return self:GetOwnedPets(player)[instanceId] ~= nil
end

local STARTER_PET_ABILITY_IDS = PetsConfig.GetAllAbilityIds()

function PetService:GrantStarterPet(player: Player): boolean
	local dataService = self:_dataService()
	if not dataService then return false end
	local owned = self:GetOwnedPets(player)
	if next(owned) ~= nil then return false end
	for _, abilityId in ipairs(STARTER_PET_ABILITY_IDS) do
		self:Grant(player, abilityId, { instanceId = "starter_pet_" .. abilityId })
	end
	return true
end

function PetService:Grant(player: Player, abilityId: string, fields: { [string]: any }?): (boolean, string?)
	local definition = PetsConfig.GetByAbilityId(abilityId)
	if not definition then return false, nil end
	local dataService = self:_dataService()
	if not dataService then return false, nil end
	local instanceId = (fields and fields.instanceId) or HttpService:GenerateGUID(false)
	dataService:UpdateData(player, function(data)
		dataService:_ensurePetData(data)
		data.OwnedPets[instanceId] = {
			abilityId = abilityId,
			level = math.clamp(math.floor(tonumber(fields and fields.level) or 1), 1, PetsConfig.MaxLevel),
			rarity = definition.rarity,
			acquiredAt = tonumber(fields and fields.acquiredAt) or os.time(),
		}
		return data
	end)
	return true, instanceId
end

function PetService:_normalizeSlot(slot: any): number?
	local legacySlotMap = { Core = 1, Module = 2 }
	local slotNumber = tonumber(slot) or legacySlotMap[slot]
	if slotNumber and slotNumber % 1 == 0 and slotNumber >= 1 and slotNumber <= PetsConfig.EquippedSlotCount then
		return slotNumber
	end
	return nil
end

function PetService:_findFirstOpenSlot(equipped: { [any]: string }): number?
	for slot = 1, PetsConfig.EquippedSlotCount do
		if equipped[slot] == nil then
			return slot
		end
	end
	return nil
end

function PetService:_canMutateLoadout(player: Player): (boolean, string?)
	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	local state = stateService and stateService:GetState(player)
	if not state or state.IsTeleporting == true or state.LocationState ~= GameStates.SessionState.Lobby then
		return false, "LobbyOnly"
	end
	local rateLimiter = ServiceResolver.Get(self._context, "RateLimiter")
	if rateLimiter and not rateLimiter:Allow("PetMutation", tostring(player.UserId), 1, os.clock()) then
		return false, "RateLimited"
	end
	return true, nil
end

function PetService:Equip(player: Player, instanceId: string, preferredSlot: any?): (boolean, string?)
	-- [DEBUG_TRACE] print(string.format("[DIAG][PetService] Equip requested player=%s instanceId=%s preferredSlot=%s t=%.3f", player.Name, tostring(instanceId), tostring(preferredSlot), os.clock()))
	local canMutate, mutationReason = self:_canMutateLoadout(player)
	if not canMutate then self:_publishEquipResult(player, { Status = "Rejected", Reason = mutationReason, InstanceId = instanceId }); return false, mutationReason end
	if type(instanceId) ~= "string" or instanceId == "" then return false, "InvalidInstanceId" end
	local dataService = self:_dataService()
	if not dataService then return false, "MissingPlayerDataService" end
	local equippedInstance = nil
	local slotNumber = nil
	local replacedInstanceId = nil
	local ok = false
	local failure = "NotOwned"
	dataService:UpdateData(player, function(data)
		dataService:_ensurePetData(data)
		local ownedInstance = data.OwnedPets[instanceId]
		if type(ownedInstance) ~= "table" then return data end
		local definition = PetsConfig.GetByAbilityId(tostring(ownedInstance.abilityId or ""))
		if not definition then failure = "InvalidPet"; return data end
		for _, equippedInstanceId in pairs(data.EquippedPets) do
			if equippedInstanceId == instanceId then failure = "AlreadyEquipped"; return data end
		end
		local requestedSlot = self:_normalizeSlot(preferredSlot)
		if preferredSlot ~= nil and not requestedSlot then
			failure = "InvalidSlot"
			return data
		end
		slotNumber = requestedSlot or self:_findFirstOpenSlot(data.EquippedPets)
		if not slotNumber then failure = "NoOpenSlot"; return data end
		replacedInstanceId = data.EquippedPets[slotNumber]
		data.EquippedPets[slotNumber] = instanceId
		equippedInstance = ownedInstance
		ok = true
		return data
	end)
	if not ok then
		-- [DEBUG_TRACE] print(string.format("[DIAG][PetService] Equip failed player=%s instanceId=%s failure=%s t=%.3f", player.Name, tostring(instanceId), tostring(failure), os.clock()))
		self:_publishEquipResult(player, { Status = "Rejected", Reason = failure, InstanceId = instanceId })
		return false, failure
	end
	-- [DEBUG_TRACE] print(string.format("[DIAG][PetService] Equip committed player=%s instanceId=%s slot=%s abilityId=%s t=%.3f", player.Name, tostring(instanceId), tostring(slotNumber), tostring(equippedInstance and equippedInstance.abilityId), os.clock()))
	print(string.format("[Pet] Equipping item: %s", tostring(equippedInstance and equippedInstance.abilityId or instanceId)))
	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	if stateService and typeof(stateService.SyncPetFromData) == "function" then stateService:SyncPetFromData(player) end
	local isLauncherMode = stateService and typeof(stateService.IsLauncher) == "function" and stateService:IsLauncher(player)
	local equipResult = {
		Status = if isLauncherMode then "EquippedActive" else "EquippedVisualPending",
		Reason = if isLauncherMode then nil else "HumanModeNoHitbox",
		Message = if isLauncherMode then "Pet equipped." else "Pet saved. It will visually attach and activate when you switch to Launcher.",
		InstanceId = instanceId,
		AbilityId = equippedInstance and equippedInstance.abilityId,
		ActivePlayerMode = if isLauncherMode then GameStates.PlayerMode.Launcher else GameStates.PlayerMode.Human,
	}
	self:_publishEquipResult(player, equipResult)
	if self._context.EventBus then
		if replacedInstanceId and replacedInstanceId ~= instanceId then
			self._context.EventBus:Fire("PetUnequipped", player, slotNumber, replacedInstanceId)
		end
		self._context.EventBus:Fire("PetEquipped", player, slotNumber, instanceId, equippedInstance)
	end
	if stateService and typeof(stateService.RecalculateDerivedStats) == "function" then
		stateService:RecalculateDerivedStats(player, false)
	end
	return true, nil
end

function PetService:_publishUnequipResult(player: Player, payload: { [string]: any })
	local feedbackRemote = self._context.Remotes and self._context.Remotes:FindFirstChild(RemoteContracts.Names.GameplayFeedback) :: RemoteEvent?
	if feedbackRemote then
		feedbackRemote:FireClient(player, { EventType = "PetUnequipResult", Payload = payload })
	end
end

function PetService:Unequip(player: Player, slot: any): (boolean, string?)
	-- [DEBUG_TRACE] print(string.format("[DIAG][PetService] Unequip requested player=%s slot=%s t=%.3f", player.Name, tostring(slot), os.clock()))
	local canMutate, mutationReason = self:_canMutateLoadout(player)
	if not canMutate then
		self:_publishUnequipResult(player, { Success = false, Reason = mutationReason, Slot = slot })
		return false, mutationReason
	end
	local slotNumber = self:_normalizeSlot(slot)
	if not slotNumber then
		self:_publishUnequipResult(player, { Success = false, Reason = "InvalidSlot", Slot = slot })
		return false, "InvalidSlot"
	end
	local dataService = self:_dataService()
	if not dataService then
		self:_publishUnequipResult(player, { Success = false, Reason = "MissingPlayerDataService", Slot = slotNumber })
		return false, "MissingPlayerDataService"
	end
	local removedInstanceId = nil
	dataService:UpdateData(player, function(data)
		dataService:_ensurePetData(data)
		removedInstanceId = data.EquippedPets[slotNumber]
		data.EquippedPets[slotNumber] = nil
		return data
	end)
	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	if stateService and typeof(stateService.SyncPetFromData) == "function" then stateService:SyncPetFromData(player) end
	if removedInstanceId and self._context.EventBus then
		self._context.EventBus:Fire("PetUnequipped", player, slotNumber, removedInstanceId)
	end
	if stateService and typeof(stateService.RecalculateDerivedStats) == "function" then
		stateService:RecalculateDerivedStats(player, false)
	end
	local success = removedInstanceId ~= nil
	local reason = if success then nil else "NothingEquipped"
	self:_publishUnequipResult(player, {
		Success = success,
		Reason = reason,
		InstanceId = removedInstanceId,
		Slot = slotNumber,
	})
	return success, reason
end


function PetService:_publishSellResult(player: Player, result: { [string]: any })
	local feedbackRemote = self._context.Remotes and self._context.Remotes:FindFirstChild(RemoteContracts.Names.GameplayFeedback) :: RemoteEvent?
	if feedbackRemote then
		feedbackRemote:FireClient(player, { EventType = "PetSellResult", Payload = result })
	end
end

function PetService:Delete(player: Player, instanceId: string): (boolean, string?)
	local canMutate, mutationReason = self:_canMutateLoadout(player)
	if not canMutate then
		self:_publishSellResult(player, { Status = "Rejected", Reason = mutationReason, InstanceId = instanceId })
		return false, mutationReason
	end
	if type(instanceId) ~= "string" or instanceId == "" then
		self:_publishSellResult(player, { Status = "Rejected", Reason = "InvalidInstanceId", InstanceId = instanceId })
		return false, "InvalidInstanceId"
	end

	local dataService = self:_dataService()
	if not dataService or typeof(dataService.SellPet) ~= "function" then
		self:_publishSellResult(player, { Status = "Rejected", Reason = "MissingPlayerDataService", InstanceId = instanceId })
		return false, "MissingPlayerDataService"
	end

	local success, reason, salePrice, abilityId = dataService:SellPet(player, instanceId)
	if not success then
		self:_publishSellResult(player, { Status = "Rejected", Reason = reason, InstanceId = instanceId })
		return false, reason
	end

	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	if stateService then
		stateService:_syncInventoryFromData(player)
		local state = stateService:GetState(player)
		if state then state.Diamonds = dataService:GetDiamonds(player) end
		-- The legacy inventory sync does not copy OwnedPets/EquippedPets.
		-- Refresh both before publishing so the sold duplicate disappears at once.
		if typeof(stateService.SyncPetFromData) == "function" then
			stateService:SyncPetFromData(player)
		else
			stateService:PublishState(player)
		end
	end
	self:_publishSellResult(player, {
		Status = "Sold",
		InstanceId = instanceId,
		AbilityId = abilityId,
		SalePrice = salePrice,
	})
	return true, nil
end

function PetService:Upgrade(player: Player, instanceId: string, expectedLevel: number): (boolean, string?, any?)
	local canMutate, mutationReason = self:_canMutateLoadout(player)
	if not canMutate then self:_publishUpgradeResult(player, { Status = "Rejected", Reason = mutationReason, InstanceId = instanceId }); return false, mutationReason, nil end
	local dataService = self:_dataService()
	if not dataService or typeof(dataService.CommitPetUpgrade) ~= "function" then
		return false, "MissingPlayerDataService", nil
	end
	local success, reason, upgradedPet = dataService:CommitPetUpgrade(player, instanceId, expectedLevel)
	if not success then return false, reason, nil end
	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	if stateService and typeof(stateService.RecalculateDerivedStats) == "function" then
		stateService:RecalculateDerivedStats(player, false)
	end
	if self._context.EventBus then
		self._context.EventBus:Fire("PetUpdated", player, instanceId, upgradedPet)
	end
	return true, nil, upgradedPet
end

return PetService
