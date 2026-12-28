--!strict

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local PhysicsConfig = require(ReplicatedStorage.Shared.Config.PhysicsConfig)
local FloatingTextConfig = require(ReplicatedStorage.Shared.Config.FloatingTextConfig)
local RemoteContracts = require(ReplicatedStorage.Shared.RemoteContracts)
local ProjectTreeSpec = require(ReplicatedStorage.Shared.ProjectTreeSpec)
local LauncherConfig = require(ReplicatedStorage.Shared.Config.LauncherConfig)
local BalanceConfig = require(ReplicatedStorage.Shared.Config.BalanceConfig)
local LauncherTextureConfig = require(ReplicatedStorage.Shared.Config.LauncherTextureConfig)
local TeamConfig = require(ReplicatedStorage.Shared.Config.TeamConfig)
local Teams = game:GetService("Teams")
local GameStates = require(ReplicatedStorage.Shared.Constants.GameStates)
local LauncherAnimationController = require(script.Parent.AnimationController)

local LEGACY_EQUIPMENT_SLOT_NAMES = { "EquipmentSlot1", "EquipmentSlot2", "EquipmentSlot3" }
local MOTION_TRAIL_SPECS = {
	{ Name = "MotionTrail1", Attachment0 = "TrailStart_A", Attachment1 = "TrailEnd_A" },
	{ Name = "MotionTrail2", Attachment0 = "TrailStart_B", Attachment1 = "TrailEnd_B" },
}
local TITAN_GEOMETRY_ATTACHMENT_NAMES = {
	"TailAttachment",
	"TrailStart_A",
	"TrailEnd_A",
	"TrailStart_B",
	"TrailEnd_B",
}
local MOVEMENT_EFFECT_STATES = {
	[GameStates.PlayerState.Moving] = true,
	[GameStates.PlayerState.Charging] = true,
	[GameStates.PlayerState.Launching] = true,
}
local ServiceResolver = require(script.Parent.Parent.Infrastructure.ServiceResolver)

local EQUIPPED_LAUNCHER_MODEL_NAME = "EquippedLauncherModel"
local TYPO_EQUIPPED_LAUNCHER_MODEL_NAME = "EquipedLauncherModel"
local PLAYER_CHARACTER_MODEL_NAME = "Player"
local LAUNCHER_ROOT_PART_NAME = "RootPart"
local PHYSICS_ROOT_NAME = "PhysicsRoot"
local PHYSICS_ROOT_VISUAL_WELD_NAME = "WeldConstraint_PhysicsRoot"
local HITBOX_PHYSICS_ROOT_WELD_NAME = "WeldConstraint_Hitbox"
local LEGACY_HITBOX_ROOT_WELD_NAME = "WeldConstraint_HitboxRootPart"
local LEGACY_HITBOX_MESH_WELD_NAME = "WeldConstraint_HitboxMesh"
local PHYSICS_ROOT_ATTACHMENT_NAMES = {
	"AttachmentOrientation",
	"LauncherMovementAttachment",
	"TailAttachment",
	"TrailStart_A",
	"TrailEnd_A",
	"TrailStart_B",
	"TrailEnd_B",
}
local PHYSICS_ROOT_CONSTRAINT_NAMES = { "LinearVelocity", "AlignOrientation" }

local function resolvePawnHitbox(pawn: Model): BasePart?
	local hitbox = pawn:FindFirstChild("Hitbox") or pawn:FindFirstChild("Hitbox", true)
	if hitbox and hitbox:IsA("BasePart") then
		return hitbox
	end
	local primaryPart = pawn.PrimaryPart
	return if primaryPart and primaryPart:IsA("BasePart") then primaryPart else nil
end

local function resolvePawnPhysicsRoot(pawn: Model): BasePart?
	local physicsRoot = pawn:FindFirstChild(PHYSICS_ROOT_NAME) or pawn:FindFirstChild(PHYSICS_ROOT_NAME, true)
	if physicsRoot and physicsRoot:IsA("BasePart") then
		return physicsRoot
	end
	return resolvePawnHitbox(pawn)
end

local function setMovementEffectsEnabled(pawn: Model, enabled: boolean)
	local root = resolvePawnPhysicsRoot(pawn)
	if root and root:IsA("BasePart") then
		local tailAttachment = root:FindFirstChild("TailAttachment")
		local rocketParticle = tailAttachment and tailAttachment:FindFirstChild("RocketLaunchParticle")
		if rocketParticle and rocketParticle:IsA("ParticleEmitter") then
			rocketParticle.Enabled = enabled
		end
	end

	for _, trailSpec in ipairs(MOTION_TRAIL_SPECS) do
		local trail = pawn:FindFirstChild(trailSpec.Name, true)
		if trail and trail:IsA("Trail") then
			trail.Enabled = enabled
		end
	end
end

local PlayerService = {}
PlayerService.__index = PlayerService

function PlayerService.new(context)
	local self = setmetatable({}, PlayerService)
	self._context = context
	self._deathConnections = {}
	self._modeTransitionInProgress = {} :: { [Player]: boolean }
	self._respawnGenerationByPlayer = {} :: { [Player]: number }
	self._pawnsFolder = Workspace:FindFirstChild("LauncherPawns")
	self._launcherTemplate = nil
	self._worldUiTemplate = nil
	self._warnedMissingFloatingTextTemplate = false
	self._warnedMissingFloatingTextValue = false
	self._warnedMissingFloatingTextRemote = false
	self._warnedMissingWorldUiHpStats = false
	self._warnedMissingPhysicsRoot = false
	self._playerToLauncher = {}
	self._launcherToPlayer = {}
	self._animationControllers = {}
	self._titanConnections = {}
	self._titanAttachmentBaseCFrames = {}
	if not self._pawnsFolder then
		self._pawnsFolder = Instance.new("Folder")
		self._pawnsFolder.Name = "LauncherPawns"
		self._pawnsFolder.Parent = Workspace
	end
	return self
end

function PlayerService:Init()
	Players.CharacterAutoLoads = false
	self:_loadLauncherTemplate()
	self:_loadWorldUiTemplate()

	self._context.EventBus:On("PlayerStateUpdated", function(player: Player, state)
		self:_updateWorldUi(player, state)
		self:_updateLauncherAnimations(player, state)
		local pawn = self:GetPawn(player)
		if pawn then self:_applyTeamTexture(pawn, state and state.TeamId or nil) end
	end)

	self._context.EventBus:On("RageModeChanged", function(_active: boolean)
		for player, pawn in pairs(self._playerToLauncher) do
			local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
			local state = stateService and stateService:GetState(player)
			if pawn and pawn.Parent then self:_applyTeamTexture(pawn, state and state.TeamId or nil) end
		end
	end)

	Players.PlayerAdded:Connect(function(player)
		self:_waitForPlayerReady(player)
		self:SpawnForActiveMode(player, 1, "LobbyMap", GameStates.PlayerMode.Human)
	end)
	Players.PlayerRemoving:Connect(function(player)
		self:_disconnectDeathSignal(player)
		self:_destroyPawn(player)
		self._modeTransitionInProgress[player] = nil
		self._respawnGenerationByPlayer[player] = nil
		local titanConnections = self._titanConnections[player]
		if titanConnections then for _, connection in ipairs(titanConnections) do connection:Disconnect() end end
		self._titanConnections[player] = nil
		self._playerToLauncher[player] = nil
	end)

	for _, player in Players:GetPlayers() do
		self:_waitForPlayerReady(player)
		self:SpawnForActiveMode(player, 1, "LobbyMap", GameStates.PlayerMode.Human)
	end

	local debugResetRemote = self._context.Remotes:FindFirstChild(RemoteContracts.Names.DebugResetLauncher)
	if debugResetRemote and debugResetRemote:IsA("RemoteEvent") then
		debugResetRemote.OnServerEvent:Connect(function(player)
			if not RunService:IsStudio() then return end
			self:RespawnCurrentMode(player, nil, ServiceResolver.Get(self._context, "MapService"):GetActiveMap() or "LobbyMap")
		end)
	end
end

-- Sends Player-owned floating combat/progression text only to its recipient.
-- Food FloatingText continues to use ShowFloatingText below, so world Food hits remain visible.
function PlayerService:ShowFloatingTextForPlayer(player: Player, adornee: BasePart?, textType: string, amount: number)
	if player.Parent ~= Players or not (adornee and adornee.Parent) or type(amount) ~= "number" or amount <= 0 then
		return
	end
	if not FloatingTextConfig.Types[textType] then
		warn(string.format("[FLOATING_TEXT] Unknown private Player text type: %s", tostring(textType)))
		return
	end
	local remotes = self._context.Remotes
	local feedbackRemote = remotes and remotes:FindFirstChild(RemoteContracts.Names.GameplayFeedback)
	if not (feedbackRemote and feedbackRemote:IsA("RemoteEvent")) then
		if not self._warnedMissingFloatingTextRemote then
			warn("[FLOATING_TEXT] GameplayFeedback RemoteEvent is missing; private Player text was skipped.")
			self._warnedMissingFloatingTextRemote = true
		end
		return
	end
	feedbackRemote:FireClient(player, {
		EventType = "FloatingText",
		Payload = {
			TextType = textType,
			Amount = amount,
			Position = adornee.Position,
		},
	})
end

function PlayerService:ShowFloatingText(adornee: BasePart?, textType: string, amount: number)
	if not (adornee and adornee.Parent) or amount <= 0 then
		return
	end

	local textConfig = FloatingTextConfig.Types[textType]
	if not textConfig then
		warn(string.format("[FLOATING_TEXT] Unknown text type: %s", tostring(textType)))
		return
	end

	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local uiFolder = assets and assets:FindFirstChild("UI")
	local template = uiFolder and uiFolder:FindFirstChild("FloatingText")
	if not (template and template:IsA("BillboardGui")) then
		if not self._warnedMissingFloatingTextTemplate then
			warn("[FLOATING_TEXT] ReplicatedStorage.Assets.UI.FloatingText missing or not a BillboardGui.")
			self._warnedMissingFloatingTextTemplate = true
		end
		return
	end

	local ui = template:Clone()
	local value = ui:FindFirstChild("Value")
	if not (value and value:IsA("TextLabel")) then
		ui:Destroy()
		if not self._warnedMissingFloatingTextValue then
			warn("[FLOATING_TEXT] FloatingText.Value missing or not a TextLabel.")
			self._warnedMissingFloatingTextValue = true
		end
		return
	end

	local scale = math.max(0.1, tonumber(textConfig.Scale) or 1)
	local templateSize = ui.Size
	ui.Size = UDim2.new(
		templateSize.X.Scale * scale,
		templateSize.X.Offset * scale,
		templateSize.Y.Scale * scale,
		templateSize.Y.Offset * scale
	)

	local anchor = Instance.new("Part")
	anchor.Name = "FloatingTextAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.1, 0.1, 0.1)
	anchor.Position = adornee.Position + textConfig.SpawnOffset
	anchor.Parent = Workspace

	ui.Name = "FloatingText"
	ui.Adornee = anchor
	ui.Enabled = true
	ui.Parent = anchor

	value.Text = string.format("%s%d%s", textConfig.Prefix, math.floor(math.abs(amount) + 0.5), textConfig.Suffix)
	value.TextColor3 = textConfig.Color
	TweenService:Create(value, TweenInfo.new(0.8), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	TweenService:Create(anchor, TweenInfo.new(0.8), { Position = anchor.Position + Vector3.new(0, 3, 0) }):Play()
	Debris:AddItem(anchor, 0.85)
end


function PlayerService:_waitForPlayerReady(player: Player)
	while player.Parent == Players and not player:FindFirstChildOfClass("PlayerGui") do
		task.wait()
	end
end

function PlayerService:_loadWorldUiTemplate(): BillboardGui?
	if self._worldUiTemplate and self._worldUiTemplate.Parent ~= nil then
		return self._worldUiTemplate
	end

	-- [UI_CREATION_GUIDE]
	-- Create in Studio:
	-- ReplicatedStorage
	--   Assets (Folder)
	--     UI (Folder)
	--       LauncherWorldUI (BillboardGui)
	--         UIListLayout
	--         HpBarBackground (Frame)
	--           UICorner
	--           HPStats (TextLabel)
	--           HpBarFill (Frame)
	--         NameLabel (TextLabel)
	--         LevelLabel (TextLabel)

	local resolved = ReplicatedStorage
	for token in string.gmatch(ProjectTreeSpec.GameplayInstances.ReplicatedStorage.Assets.LauncherWorldUI, "[^%.]+") do
		resolved = resolved:FindFirstChild(token)
		if not resolved then
			break
		end
	end
	if resolved and resolved:IsA("BillboardGui") then
		self._worldUiTemplate = resolved
		return self._worldUiTemplate
	end

	warn("[WORLD_UI] ReplicatedStorage.Assets.UI.LauncherWorldUI missing. Create it manually in Studio.")
	self._worldUiTemplate = nil
	return nil
end

function PlayerService:_setWorldUiPlayerName(worldUi: BillboardGui, player: Player)
	local nameLabel = worldUi:FindFirstChild("NameLabel")
	if nameLabel and nameLabel:IsA("TextLabel") then
		nameLabel.Text = player.Name
		nameLabel.Visible = true
		nameLabel.Active = true
	end
end

function PlayerService:_attachWorldUi(pawn: Model, player: Player?)
	local worldUiTemplate = self:_loadWorldUiTemplate()
	if not worldUiTemplate then
		return
	end
	local existing = pawn:FindFirstChild("LauncherWorldUI", true)
	if existing then existing:Destroy() end

	local root = resolvePawnPhysicsRoot(pawn)
	local worldUi = worldUiTemplate:Clone()
	worldUi.Name = "LauncherWorldUI"
	worldUi.Adornee = root
	if player then self:_setWorldUiPlayerName(worldUi, player) end
	worldUi.Parent = root or pawn
end

function PlayerService:_updateWorldUi(player: Player, state)
	local pawn = self:GetPawn(player)
	if not pawn then return end

	local root = resolvePawnPhysicsRoot(pawn)
	local worldUiInstance = pawn:FindFirstChild("LauncherWorldUI", true)
	if not (worldUiInstance and worldUiInstance:IsA("BillboardGui")) then
		self:_attachWorldUi(pawn, player)
		worldUiInstance = pawn:FindFirstChild("LauncherWorldUI", true)
	end
	if not (worldUiInstance and worldUiInstance:IsA("BillboardGui")) then return end

	local worldUi = worldUiInstance :: BillboardGui
	if root then
		worldUi.Adornee = root
		if worldUi.Parent ~= root then worldUi.Parent = root end
	end
	self:_setWorldUiPlayerName(worldUi, player)

	local hpBarBackground = worldUi:FindFirstChild("HpBarBackground")
	local hpFill = hpBarBackground and hpBarBackground:FindFirstChild("HpBarFill")
	if hpFill and hpFill:IsA("Frame") then
		local maxHp = math.max(tonumber(state.MaxHP) or 1, 1)
		local currentHp = math.max(0, tonumber(state.CurrentHP) or 0)
		local hpRatio = math.clamp(currentHp / maxHp, 0, 1)
		hpFill.Size = UDim2.new(hpRatio, 0, 1, 0)
		local team = state.TeamId and Teams:FindFirstChild(state.TeamId)
		if state.TeamId and TeamConfig.TeamColors[state.TeamId] then
			hpFill.BackgroundColor3 = TeamConfig.TeamColors[state.TeamId]
		elseif team and team:IsA("Team") then
			hpFill.BackgroundColor3 = team.TeamColor.Color
		else
			hpFill.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		end
	end

	local hpStats = hpBarBackground and hpBarBackground:FindFirstChild("HPStats")
	if hpStats and hpStats:IsA("TextLabel") then
		local currentHp = math.max(0, math.floor((tonumber(state.CurrentHP) or 0) + 0.5))
		local maxHp = math.max(0, math.floor((tonumber(state.MaxHP) or 0) + 0.5))
		hpStats.Text = string.format("%d / %d", currentHp, maxHp)
		hpStats.Visible = true
	elseif not self._warnedMissingWorldUiHpStats then
		warn("[WORLD_UI] LauncherWorldUI.HpBarBackground.HPStats missing or not a TextLabel. Add it to the Studio-authored template.")
		self._warnedMissingWorldUiHpStats = true
	end

	local levelLabel = worldUi:FindFirstChild("LevelLabel")
	if levelLabel and levelLabel:IsA("TextLabel") then
		levelLabel.Text = string.format("Lv.%d", math.max(1, math.floor(state.Level or 1)))
	end
	local teamLabel = worldUi:FindFirstChild("TeamLabel")
	if teamLabel and teamLabel:IsA("TextLabel") then
		teamLabel.Text = tostring(state.TeamId or "NoTeam")
	end
end

function PlayerService:_applyTeamTexture(pawn: Model, teamId: string?)
	local teamService = ServiceResolver.Get(self._context, "TeamService")
	local rageActive = teamService and teamService:IsRageActive() == true or false
	local textureId = LauncherTextureConfig.GetTextureId(teamId, rageActive)
	local validTexture = type(textureId) == "string" and textureId ~= "" and textureId ~= "rbxassetid://0"
	local textureKey = if validTexture then textureId else "Default"
	local equipped = self:_findEquippedLauncherModel(pawn)
	if not equipped then return end
	if pawn:GetAttribute("AppliedLauncherTextureKey") == textureKey then return end
	pawn:SetAttribute("AppliedLauncherTextureKey", textureKey)
	for _, descendant in ipairs(equipped:GetChildren()) do
		if descendant:IsA("MeshPart") then
			if descendant:GetAttribute("OriginalTeamTextureId") == nil then descendant:SetAttribute("OriginalTeamTextureId", descendant.TextureID) end
			local original = descendant:GetAttribute("OriginalTeamTextureId")
			descendant.TextureID = if validTexture then textureId :: string else (if type(original) == "string" then original else "")
		elseif descendant:IsA("SpecialMesh") then
			if descendant:GetAttribute("OriginalTeamTextureId") == nil then descendant:SetAttribute("OriginalTeamTextureId", descendant.TextureId) end
			local original = descendant:GetAttribute("OriginalTeamTextureId")
			descendant.TextureId = if validTexture then textureId :: string else (if type(original) == "string" then original else "")
		elseif descendant:IsA("SurfaceAppearance") then
			if descendant:GetAttribute("OriginalTeamColorMap") == nil then descendant:SetAttribute("OriginalTeamColorMap", descendant.ColorMap) end
			local original = descendant:GetAttribute("OriginalTeamColorMap")
			descendant.ColorMap = if validTexture then textureId :: string else (if type(original) == "string" then original else "")
		end
	end
end

local function getVisualBottomOffset(visualModel: Model, hitbox: BasePart): number
	local boundsCFrame, boundsSize = visualModel:GetBoundingBox()
	local visualBottomY = boundsCFrame.Position.Y - (boundsSize.Y * 0.5)
	local hitboxBottomY = hitbox.Position.Y - (hitbox.Size.Y * 0.5)
	return visualBottomY - hitboxBottomY
end

local function applyTitanVisualBottomAlignment(
	pawn: Model,
	equipped: Model,
	hitbox: BasePart,
	baseScale: number,
	geometryMultiplier: number
)
	local baseBottomOffset = tonumber(equipped:GetAttribute("TitanBaseVisualBottomOffset"))
	if baseBottomOffset == nil then
		return
	end

	-- Visual and collider now use the same geometry factor, so their original
	-- pivot-to-bottom relationship scales uniformly.
	local targetOffset = baseBottomOffset * baseScale * geometryMultiplier
	local currentOffset = getVisualBottomOffset(equipped, hitbox)
	local correction = targetOffset - currentOffset
	if math.abs(correction) <= 0.001 then
		return
	end

	local weld = pawn:FindFirstChild(PHYSICS_ROOT_VISUAL_WELD_NAME)
	local visualWeld = if weld and weld:IsA("WeldConstraint") then weld else nil
	if visualWeld then
		visualWeld.Enabled = false
	end

	equipped:PivotTo(equipped:GetPivot() + Vector3.new(0, correction, 0))

	if visualWeld then
		visualWeld.Enabled = true
	end
	equipped:SetAttribute(
		"TitanVisualYOffset",
		(tonumber(equipped:GetAttribute("TitanVisualYOffset")) or 0) + correction
	)
end

function PlayerService:_applyTitanAttachmentGeometryScale(pawn: Model, physicsRoot: BasePart, baseScale: number, geometryMultiplier: number)
	local baseCFrames = self._titanAttachmentBaseCFrames[pawn]
	if not baseCFrames then
		baseCFrames = {}
		self._titanAttachmentBaseCFrames[pawn] = baseCFrames
	end
	for _, attachmentName in ipairs(TITAN_GEOMETRY_ATTACHMENT_NAMES) do
		local attachment = physicsRoot:FindFirstChild(attachmentName)
		if attachment and attachment:IsA("Attachment") then
			local baseCFrame = baseCFrames[attachment]
			if not baseCFrame then
				baseCFrame = CFrame.new(attachment.CFrame.Position / math.max(baseScale, 0.001)) * attachment.CFrame.Rotation
				baseCFrames[attachment] = baseCFrame
			end
			attachment.CFrame = CFrame.new(baseCFrame.Position * baseScale * geometryMultiplier) * baseCFrame.Rotation
		end
	end
end

function PlayerService:_applyTitanModifiers(player: Player, pawn: Model)
	local hitbox = resolvePawnHitbox(pawn)
	local physicsRoot = resolvePawnPhysicsRoot(pawn)
	if not (hitbox and physicsRoot) then return end

	local hasDedicatedPhysicsRoot = physicsRoot ~= hitbox
	if hasDedicatedPhysicsRoot then
		physicsRoot.Massless = false
		hitbox.Massless = true
	end

	local baseScale = tonumber(pawn:GetAttribute("ScaleValue")) or pawn:GetScale()
	local geometryMultiplier = math.clamp(tonumber(player:GetAttribute("PetTitanGeometryMultiplier")) or 1, 1, 3)
	local weightMultiplier = math.clamp(tonumber(player:GetAttribute("PetTitanWeightMultiplier")) or 1, 1, 1.5)
	local baseHitboxSize = pawn:GetAttribute("TitanBaseHitboxSize")
	if typeof(baseHitboxSize) ~= "Vector3" then
		baseHitboxSize = hitbox.Size / math.max(baseScale, 0.001)
		pawn:SetAttribute("TitanBaseHitboxSize", baseHitboxSize)
	end
	local basePhysicsRootSize = pawn:GetAttribute("TitanBasePhysicsRootSize")
	if typeof(basePhysicsRootSize) ~= "Vector3" then
		basePhysicsRootSize = physicsRoot.Size / math.max(baseScale, 0.001)
		pawn:SetAttribute("TitanBasePhysicsRootSize", basePhysicsRootSize)
	end

	-- Titan geometry changes the visible model and combat collider only.
	-- The root keeps a compact collision-independent shape; its density is
	-- recalculated below to preserve the old Hitbox-derived base mass.
	hitbox.Size = baseHitboxSize * baseScale * geometryMultiplier
	self:_applyTitanAttachmentGeometryScale(pawn, physicsRoot, baseScale, geometryMultiplier)

	local baseDensity = tonumber(pawn:GetAttribute("TitanBaseDensity"))
	local baseFriction = tonumber(pawn:GetAttribute("TitanBaseFriction"))
	local baseElasticity = tonumber(pawn:GetAttribute("TitanBaseElasticity"))
	local baseFrictionWeight = tonumber(pawn:GetAttribute("TitanBaseFrictionWeight"))
	local baseElasticityWeight = tonumber(pawn:GetAttribute("TitanBaseElasticityWeight"))
	if baseDensity == nil then
		local physical = hitbox.CustomPhysicalProperties or PhysicalProperties.new(0.7, 0.3, 0.5)
		baseDensity = physical.Density
		baseFriction = physical.Friction
		baseElasticity = physical.Elasticity
		baseFrictionWeight = physical.FrictionWeight
		baseElasticityWeight = physical.ElasticityWeight
		pawn:SetAttribute("TitanBaseDensity", baseDensity)
		pawn:SetAttribute("TitanBaseFriction", baseFriction)
		pawn:SetAttribute("TitanBaseElasticity", baseElasticity)
		pawn:SetAttribute("TitanBaseFrictionWeight", baseFrictionWeight)
		pawn:SetAttribute("TitanBaseElasticityWeight", baseElasticityWeight)
	end

	-- Keep the Hitbox surface response while it is excluded from assembly mass.
	hitbox.CustomPhysicalProperties = PhysicalProperties.new(
		math.max(0.01, (baseDensity or 1) * weightMultiplier / math.max(geometryMultiplier ^ 3, 0.001)),
		baseFriction or 0.3,
		baseElasticity or 0.5,
		baseFrictionWeight or 1,
		baseElasticityWeight or 1
	)

	if hasDedicatedPhysicsRoot then
		-- Preserve the previous Hitbox-derived mass at the same Pawn scale and
		-- gameplay weight, while removing Titan's geometry multiplier from mass.
		local hitboxBaseVolume = baseHitboxSize.X * baseHitboxSize.Y * baseHitboxSize.Z
		local physicsRootBaseVolume = math.max(
			basePhysicsRootSize.X * basePhysicsRootSize.Y * basePhysicsRootSize.Z,
			0.001
		)
		local desiredRootDensity = (baseDensity or 1) * (hitboxBaseVolume / physicsRootBaseVolume) * weightMultiplier
		local rootDensity = math.clamp(desiredRootDensity, 0.01, 100)
		if desiredRootDensity > 100 and pawn:GetAttribute("PhysicsRootDensityLimitWarned") ~= true then
			pawn:SetAttribute("PhysicsRootDensityLimitWarned", true)
			warn(string.format(
				"[PLAYER_SERVICE] PhysicsRoot density reached Roblox's 100 limit for %s; increase PhysicsRoot volume to preserve the previous assembly mass.",
				pawn.Name
			))
		end
		physicsRoot.CustomPhysicalProperties = PhysicalProperties.new(
			rootDensity,
			baseFriction or 0.3,
			baseElasticity or 0.5,
			baseFrictionWeight or 1,
			baseElasticityWeight or 1
		)
	end

	local equipped = self:_findEquippedLauncherModel(pawn)
	if equipped then
		local baseVisualScale = tonumber(equipped:GetAttribute("TitanBaseVisualScale"))
		if baseVisualScale == nil then
			baseVisualScale = equipped:GetScale()
			equipped:SetAttribute("TitanBaseVisualScale", baseVisualScale)
		end
		local targetScale = math.max(0.001, baseVisualScale * baseScale * geometryMultiplier)
		local currentScale = equipped:GetScale()
		if math.abs(currentScale - targetScale) > 0.001 then
			equipped:ScaleTo(targetScale)
			if player:GetAttribute("PetTitanGeometryMultiplier") ~= nil then
				print(string.format(
					"[TITAN_GEOMETRY_SCALE_CHANGED] player=%s previousScale=%.4f targetScale=%.4f geometryFactor=%.4fx weightFactor=%.4fx",
					player.Name, currentScale, targetScale, geometryMultiplier, weightMultiplier
				))
			end
		end
		applyTitanVisualBottomAlignment(pawn, equipped, hitbox, baseScale, geometryMultiplier)
	end
end

function PlayerService:_bindTitanAttributes(player: Player)
	if self._titanConnections[player] then return end
	local connections = {}
	for _, attributeName in ipairs({ "PetTitanWeightMultiplier", "PetTitanGeometryMultiplier" }) do
		table.insert(connections, player:GetAttributeChangedSignal(attributeName):Connect(function()
			local pawn = self:GetPawn(player)
			if pawn then self:_applyTitanModifiers(player, pawn) end
		end))
	end
	self._titanConnections[player] = connections
end

function PlayerService:_resolveLauncherModelSource(launcherId: string): Model?
	local assetsFolder = ReplicatedStorage:FindFirstChild("Assets")
	local launchersFolder = assetsFolder and assetsFolder:FindFirstChild("Launchers")
	if not launchersFolder then
		warn(string.format("[PLAYER_SERVICE] stage=launcher_asset_lookup_failed launcherId=%s reason=LaunchersFolderMissing", launcherId))
		return nil
	end

	local exact = launchersFolder:FindFirstChild(launcherId)
	if exact and exact:IsA("Model") then
		return exact
	end

	-- The data/config IDs predate the Studio model naming convention. Accept the
	-- known ShieldDuck asset spelling and case-only differences without changing saved IDs.
	local aliases = if launcherId == "Shielduck" then { "ShieldDuck", "Shieldduck" } else {}
	for _, alias in ipairs(aliases) do
		local candidate = launchersFolder:FindFirstChild(alias)
		if candidate and candidate:IsA("Model") then
			print(string.format("[PLAYER_SERVICE] stage=launcher_asset_alias_resolved launcherId=%s modelName=%s", launcherId, candidate.Name))
			return candidate
		end
	end

	local normalizedId = string.lower(launcherId)
	for _, candidate in ipairs(launchersFolder:GetChildren()) do
		if candidate:IsA("Model") and string.lower(candidate.Name) == normalizedId then
			print(string.format("[PLAYER_SERVICE] stage=launcher_asset_case_resolved launcherId=%s modelName=%s", launcherId, candidate.Name))
			return candidate
		end
	end

	local availableModels = {}
	for _, child in ipairs(launchersFolder:GetChildren()) do
		if child:IsA("Model") then table.insert(availableModels, child.Name) end
	end
	table.sort(availableModels)
	warn(string.format(
		"[PLAYER_SERVICE] stage=launcher_asset_lookup_failed launcherId=%s availableModels=%s",
		launcherId,
		table.concat(availableModels, ",")
	))
	return nil
end

function PlayerService:_resolvePlayerModelSource(): Model?
	local assetsFolder = ReplicatedStorage:FindFirstChild("Assets")
	local launchersFolder = assetsFolder and assetsFolder:FindFirstChild("Launchers")
	local playerModel = launchersFolder and launchersFolder:FindFirstChild(PLAYER_CHARACTER_MODEL_NAME)
	if playerModel and playerModel:IsA("Model") then
		return playerModel
	end
	return nil
end

function PlayerService:_findEquippedLauncherModel(pawn: Model): Model?
	local equipped = pawn:FindFirstChild(EQUIPPED_LAUNCHER_MODEL_NAME)
	if equipped and equipped:IsA("Model") then
		return equipped
	end
	local legacy = pawn:FindFirstChild(TYPO_EQUIPPED_LAUNCHER_MODEL_NAME)
	if legacy and legacy:IsA("Model") then
		legacy.Name = EQUIPPED_LAUNCHER_MODEL_NAME
		return legacy
	end
	return nil
end

function PlayerService:_resolveLauncherVisualRoot(model: Model): BasePart?
	local rootPart = model:FindFirstChild(LAUNCHER_ROOT_PART_NAME)
	if rootPart and rootPart:IsA("BasePart") then
		return rootPart
	end
	if model.PrimaryPart and model.PrimaryPart:IsA("BasePart") then
		return model.PrimaryPart
	end
	return nil
end

function PlayerService:_cloneEquippedLauncherModel(pawn: Model, launcherModel: Model): Model
	local existing = self:_findEquippedLauncherModel(pawn)
	if existing then
		existing:Destroy()
	end

	local equipped = launcherModel:Clone()
	equipped.Name = EQUIPPED_LAUNCHER_MODEL_NAME
	equipped.Parent = pawn
	return equipped
end

function PlayerService:_updateLauncherWelds(pawn: Model, hitbox: BasePart, physicsRoot: BasePart, visualRoot: BasePart)
	local legacyWeld = pawn:FindFirstChild(LEGACY_HITBOX_ROOT_WELD_NAME)
	if legacyWeld then legacyWeld:Destroy() end
	local legacyMeshWeld = pawn:FindFirstChild(LEGACY_HITBOX_MESH_WELD_NAME)
	if legacyMeshWeld then legacyMeshWeld:Destroy() end

	local visualWeld = pawn:FindFirstChild(PHYSICS_ROOT_VISUAL_WELD_NAME)
	if not (visualWeld and visualWeld:IsA("WeldConstraint")) then
		if visualWeld then visualWeld:Destroy() end
		visualWeld = Instance.new("WeldConstraint")
		visualWeld.Name = PHYSICS_ROOT_VISUAL_WELD_NAME
		visualWeld.Parent = pawn
	end
	local physicsVisualWeld = visualWeld :: WeldConstraint
	physicsVisualWeld.Part0 = physicsRoot
	physicsVisualWeld.Part1 = visualRoot
	physicsVisualWeld.Enabled = true

	if hitbox ~= physicsRoot then
		local hitboxWeldInstance = hitbox:FindFirstChild(HITBOX_PHYSICS_ROOT_WELD_NAME)
		if not (hitboxWeldInstance and hitboxWeldInstance:IsA("WeldConstraint")) then
			local existing = pawn:FindFirstChild(HITBOX_PHYSICS_ROOT_WELD_NAME, true)
			if existing and existing:IsA("WeldConstraint") then
				hitboxWeldInstance = existing
			else
				if hitboxWeldInstance then hitboxWeldInstance:Destroy() end
				hitboxWeldInstance = Instance.new("WeldConstraint")
				hitboxWeldInstance.Name = HITBOX_PHYSICS_ROOT_WELD_NAME
			end
		end
		local hitboxWeld = hitboxWeldInstance :: WeldConstraint
		hitboxWeld.Parent = hitbox
		hitboxWeld.Part0 = hitbox
		hitboxWeld.Part1 = physicsRoot
		hitboxWeld.Enabled = true
	else
		local hitboxWeld = hitbox:FindFirstChild(HITBOX_PHYSICS_ROOT_WELD_NAME)
		if hitboxWeld then hitboxWeld:Destroy() end
	end
end

function PlayerService:_configureVisualRig(rig: Model)
	for _, descendant in rig:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = false
			descendant.CanCollide = false
			descendant.CanTouch = false
			descendant.CanQuery = false
			descendant.Massless = true
		end
	end
end

function PlayerService:_validateLauncherMotor6Ds(rig: Model, launcherId: string): boolean
	local isValid = true
	for _, descendant in rig:GetDescendants() do
		if descendant:IsA("Motor6D") then
			local part0 = descendant.Part0
			local part1 = descendant.Part1
			if not (part0 and part0:IsDescendantOf(rig)) then
				isValid = false
				warn(string.format("[PLAYER_SERVICE] Launcher %s Motor6D %s has invalid Part0 after cloning", launcherId, descendant:GetFullName()))
			end
			if not (part1 and part1:IsDescendantOf(rig)) then
				isValid = false
				warn(string.format("[PLAYER_SERVICE] Launcher %s Motor6D %s has invalid Part1 after cloning", launcherId, descendant:GetFullName()))
			end
		end
	end
	return isValid
end

function PlayerService:_applyLauncherVisual(pawn: Model, launcherId: string): boolean
	local hitbox = resolvePawnHitbox(pawn)
	local physicsRoot = resolvePawnPhysicsRoot(pawn)
	if not (hitbox and physicsRoot) then
		warn(string.format("[PLAYER_SERVICE] Launcher pawn %s is missing Hitbox/PhysicsRoot.", pawn:GetFullName()))
		return false
	end
	pawn.PrimaryPart = physicsRoot

	local launcherModel = self:_resolveLauncherModelSource(launcherId)
	if not launcherModel then
		warn(string.format("[PLAYER_SERVICE] Launcher model missing for %s", launcherId))
		return false
	end
	local sourceRoot = self:_resolveLauncherVisualRoot(launcherModel)
	if not sourceRoot then
		local directChildren = {}
		for _, child in ipairs(launcherModel:GetChildren()) do
			table.insert(directChildren, child.Name .. ":" .. child.ClassName)
		end
		warn(string.format(
			"[PLAYER_SERVICE] stage=launcher_visual_failed launcherId=%s modelName=%s reason=MissingRootPartOrPrimaryPart children=%s",
			launcherId, launcherModel.Name, table.concat(directChildren, ",")
		))
		return false
	end

	local existingEquipped = self:_findEquippedLauncherModel(pawn)
	local oldRoot = existingEquipped and (existingEquipped.PrimaryPart or existingEquipped:FindFirstChild(LAUNCHER_ROOT_PART_NAME))
	local previousVisualYOffset = if existingEquipped then tonumber(existingEquipped:GetAttribute("TitanVisualYOffset")) or 0 else 0
	local targetCFrame = if oldRoot and oldRoot:IsA("BasePart")
		then oldRoot.CFrame + Vector3.new(0, -previousVisualYOffset, 0)
		else hitbox.CFrame
	local equipped = self:_cloneEquippedLauncherModel(pawn, launcherModel)
	local visualRoot = self:_resolveLauncherVisualRoot(equipped)
	if not visualRoot then
		warn(string.format("[PLAYER_SERVICE] stage=launcher_visual_failed launcherId=%s modelName=%s reason=ClonedModelMissingRootPartOrPrimaryPart", launcherId, launcherModel.Name))
		return false
	end
	visualRoot.Name = LAUNCHER_ROOT_PART_NAME
	equipped.PrimaryPart = visualRoot
	equipped:PivotTo(targetCFrame)
	self:_configureVisualRig(equipped)
	self:_validateLauncherMotor6Ds(equipped, launcherId)
	equipped:SetAttribute("LauncherId", launcherId)
	equipped:SetAttribute("TitanBaseVisualScale", equipped:GetScale())

	local basePawnScale = tonumber(pawn:GetAttribute("ScaleValue")) or pawn:GetScale()
	local storedBaseHitboxSize = pawn:GetAttribute("TitanBaseHitboxSize")
	local baseHitboxSize = if typeof(storedBaseHitboxSize) == "Vector3"
		then storedBaseHitboxSize
		else hitbox.Size / math.max(basePawnScale, 0.001)
	local visualBoundsCFrame, visualBoundsSize = equipped:GetBoundingBox()
	local visualBottomY = visualBoundsCFrame.Position.Y - (visualBoundsSize.Y * 0.5)
	local baseHitboxBottomY = hitbox.Position.Y - (baseHitboxSize.Y * 0.5)
	equipped:SetAttribute("TitanBaseVisualBottomOffset", visualBottomY - baseHitboxBottomY)
	equipped:SetAttribute("TitanVisualYOffset", 0)
	pawn:SetAttribute("LauncherId", launcherId)
	self:_updateLauncherWelds(pawn, hitbox, physicsRoot, visualRoot)
	return true
end

-- Pets are client-rendered. The server owns only their data and gameplay effects.

function PlayerService:_prepareLauncherModel(model: Model): BasePart?
	local hitbox = resolvePawnHitbox(model)
	if not hitbox then
		warn("[PLAYER_SERVICE] ReplicatedStorage.Assets.Launchers.Player.Hitbox is missing. Create the Hitbox BasePart manually in Studio.")
		return nil
	end

	local physicsRootInstance = model:FindFirstChild(PHYSICS_ROOT_NAME) or model:FindFirstChild(PHYSICS_ROOT_NAME, true)
	local physicsRoot = if physicsRootInstance and physicsRootInstance:IsA("BasePart") then physicsRootInstance else hitbox
	local hasDedicatedPhysicsRoot = physicsRoot ~= hitbox
	if not hasDedicatedPhysicsRoot and not self._warnedMissingPhysicsRoot then
		warn("[PLAYER_SERVICE] ReplicatedStorage.Assets.Launchers.Player.PhysicsRoot is missing. Add an unanchored BasePart with stable dimensions in Studio; it must not be so small that the mass-preserving density exceeds 100. Hitbox is being used as a legacy fallback.")
		self._warnedMissingPhysicsRoot = true
	end

	model.PrimaryPart = physicsRoot
	physicsRoot.Anchored = false
	physicsRoot.Massless = false
	physicsRoot.RootPriority = 127
	if hasDedicatedPhysicsRoot then
		physicsRoot.CanCollide = false
		physicsRoot.CanTouch = false
		physicsRoot.CanQuery = false
		physicsRoot.Transparency = 1
		physicsRoot.CastShadow = false
		hitbox.Anchored = false
		hitbox.Massless = true
		hitbox.RootPriority = 0

		local hitboxWeldInstance = hitbox:FindFirstChild(HITBOX_PHYSICS_ROOT_WELD_NAME)
		if not (hitboxWeldInstance and hitboxWeldInstance:IsA("WeldConstraint")) then
			if hitboxWeldInstance then hitboxWeldInstance:Destroy() end
			hitboxWeldInstance = Instance.new("WeldConstraint")
			hitboxWeldInstance.Name = HITBOX_PHYSICS_ROOT_WELD_NAME
			hitboxWeldInstance.Parent = hitbox
		end
		local hitboxWeld = hitboxWeldInstance :: WeldConstraint
		hitboxWeld.Part0 = hitbox
		hitboxWeld.Part1 = physicsRoot
		hitboxWeld.Enabled = true
	end

	-- Move old Hitbox attachments/controllers to PhysicsRoot without changing
	-- their world-space offsets. New Studio assets should author them under PhysicsRoot.
	if hasDedicatedPhysicsRoot then
		for _, attachmentName in ipairs(PHYSICS_ROOT_ATTACHMENT_NAMES) do
			local attachment = model:FindFirstChild(attachmentName, true)
			if attachment and attachment:IsA("Attachment") and attachment.Parent ~= physicsRoot then
				local oldParent = attachment.Parent
				if oldParent and oldParent:IsA("BasePart") then
					local worldCFrame = oldParent.CFrame * attachment.CFrame
					attachment.Parent = physicsRoot
					attachment.CFrame = physicsRoot.CFrame:ToObjectSpace(worldCFrame)
				else
					warn(string.format("[PLAYER_SERVICE] Cannot preserve world offset while moving attachment %s to PhysicsRoot.", attachment:GetFullName()))
				end
			end
		end
		local function moveConstraintAttachment(attachment: Attachment?)
			if not attachment or attachment.Parent == physicsRoot then
				return
			end
			local oldParent = attachment.Parent
			if oldParent and oldParent:IsA("BasePart") then
				local worldCFrame = oldParent.CFrame * attachment.CFrame
				attachment.Parent = physicsRoot
				attachment.CFrame = physicsRoot.CFrame:ToObjectSpace(worldCFrame)
			else
				warn(string.format("[PLAYER_SERVICE] Cannot preserve world offset for constraint attachment %s while moving it to PhysicsRoot.", attachment:GetFullName()))
			end
		end

		for _, constraintName in ipairs(PHYSICS_ROOT_CONSTRAINT_NAMES) do
			local constraint = model:FindFirstChild(constraintName, true)
			if constraint and constraint:IsA("LinearVelocity") then
				moveConstraintAttachment(constraint.Attachment0)
				constraint.Parent = physicsRoot
			elseif constraint and constraint:IsA("AlignOrientation") then
				moveConstraintAttachment(constraint.Attachment0)
				constraint.Parent = physicsRoot
			end
		end
	end

	for _, attachmentHost in ipairs({ physicsRoot, hitbox }) do
		for _, attachmentName in ipairs(LEGACY_EQUIPMENT_SLOT_NAMES) do
			local legacyAttachment = attachmentHost:FindFirstChild(attachmentName)
			if legacyAttachment and legacyAttachment:IsA("Attachment") then
				legacyAttachment:Destroy()
			end
		end
	end

	local tailAttachment = physicsRoot:FindFirstChild("TailAttachment")
	local rocketParticle = tailAttachment and tailAttachment:FindFirstChild("RocketLaunchParticle")
	if rocketParticle and rocketParticle:IsA("ParticleEmitter") then
		rocketParticle.Enabled = false
	end

	local attachment = physicsRoot:FindFirstChild("LauncherMovementAttachment")
		or physicsRoot:FindFirstChild("AttachmentOrientation")
		or physicsRoot:FindFirstChild("Attachment")
	local linearVelocity = physicsRoot:FindFirstChild("LinearVelocity")
	local alignOrientation = physicsRoot:FindFirstChild("AlignOrientation")
	local body = model:FindFirstChild("Body", true)
	local bodyWeld = model:FindFirstChild("BodyWeld", true)
	local legacyTrail = model:FindFirstChild("Trail")
	if legacyTrail and legacyTrail:IsA("Trail") then
		legacyTrail:Destroy()
	end

	if attachment and attachment:IsA("Attachment") then
		if linearVelocity and linearVelocity:IsA("LinearVelocity") then
			linearVelocity.Attachment0 = attachment
			linearVelocity.RelativeTo = Enum.ActuatorRelativeTo.World
			linearVelocity.Enabled = false
		end
		if alignOrientation and alignOrientation:IsA("AlignOrientation") then
			alignOrientation.Attachment0 = attachment
			alignOrientation.Mode = Enum.OrientationAlignmentMode.OneAttachment
			alignOrientation.RigidityEnabled = false
			alignOrientation.MaxTorque = math.huge
			alignOrientation.Responsiveness = 20
		end
	end

	for _, trailSpec in ipairs(MOTION_TRAIL_SPECS) do
		local trail = model:FindFirstChild(trailSpec.Name, true)
		if trail and trail:IsA("Trail") then
			local trailStart = physicsRoot:FindFirstChild(trailSpec.Attachment0)
			local trailEnd = physicsRoot:FindFirstChild(trailSpec.Attachment1)
			if trailStart and trailStart:IsA("Attachment") then
				trail.Attachment0 = trailStart
			end
			if trailEnd and trailEnd:IsA("Attachment") then
				trail.Attachment1 = trailEnd
			end
			trail.Enabled = false
		end
	end
	setMovementEffectsEnabled(model, false)

	local physical = PhysicsConfig.PhysicalProperties
	local physicalProperties = PhysicalProperties.new(
		physical.Density,
		physical.Friction,
		physical.Elasticity,
		physical.FrictionWeight,
		physical.ElasticityWeight
	)
	physicsRoot.CustomPhysicalProperties = physicalProperties
	hitbox.CustomPhysicalProperties = physicalProperties
	if hasDedicatedPhysicsRoot then
		-- The collider keeps its original geometry and query/contact settings, but
		-- no longer contributes volume-based mass to the PhysicsRoot assembly.
		hitbox.Massless = true
	end
	if body and body:IsA("BasePart") then
		body.CustomPhysicalProperties = physicalProperties
		if bodyWeld and bodyWeld:IsA("WeldConstraint") then body.Massless = true end
	end
	if bodyWeld and bodyWeld:IsA("WeldConstraint") and body and body:IsA("BasePart") then
		bodyWeld.Part0 = physicsRoot
		bodyWeld.Part1 = body
	end

	return physicsRoot
end

function PlayerService:_loadLauncherTemplate(): Model?
	if self._launcherTemplate then
		return self._launcherTemplate
	end

	local playerModel = self:_resolvePlayerModelSource()
	if not playerModel then
		warn("[PLAYER_SERVICE] ReplicatedStorage/Assets/Launchers/Player missing. Pawn spawn aborted.")
		return nil
	end

	local template = playerModel:Clone()
	template.Name = PLAYER_CHARACTER_MODEL_NAME
	template.Parent = nil

	if LauncherConfig.ModelScale ~= 1 then
		template:ScaleTo(LauncherConfig.ModelScale)
	end

	if not self:_prepareLauncherModel(template) then
		warn("[PLAYER_SERVICE] Player model has no usable PhysicsRoot/Hitbox. Pawn spawn aborted.")
		return nil
	end
	self:_applyLauncherVisual(template, LauncherConfig.DefaultLauncherId)

	self._launcherTemplate = template
	return template
end

function PlayerService:GetPawn(player)
	local mapped = self._playerToLauncher[player]
	if mapped and mapped.Parent then
		return mapped
	end
	local byName = self._pawnsFolder:FindFirstChild(player.Name .. "_Pawn")
	if byName and byName:IsA("Model") then
		self._playerToLauncher[player] = byName
		self._launcherToPlayer[byName] = player
		return byName
	end
	return nil
end

function PlayerService:GetPlayerFromPawn(pawn: Model): Player?
	local mapped = self._launcherToPlayer[pawn]
	if mapped and mapped.Parent == Players then
		return mapped
	end
	for player, playerPawn in pairs(self._playerToLauncher) do
		if playerPawn == pawn and player.Parent == Players then
			self._launcherToPlayer[pawn] = player
			return player
		end
	end
	return nil
end

function PlayerService:IsAlive(player)
	local state = ServiceResolver.Get(self._context, "PlayerStateService"):GetState(player)
	return state ~= nil and state.IsAlive
end

function PlayerService:_disconnectDeathSignal(player)
	local connection = self._deathConnections[player]
	if connection then
		connection:Disconnect()
		self._deathConnections[player] = nil
	end
end


function PlayerService:InvalidatePendingRespawn(player: Player)
	self._respawnGenerationByPlayer[player] = (self._respawnGenerationByPlayer[player] or 0) + 1
end

function PlayerService:SwitchPlayerModeInLobby(player: Player, modeName: string): boolean
	if modeName ~= GameStates.PlayerMode.Launcher and modeName ~= GameStates.PlayerMode.Human then
		return false
	end

	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	local state = stateService and stateService:GetState(player) or nil
	if not state or state.IsTeleporting == true or state.LocationState ~= GameStates.SessionState.Lobby then
		if stateService then stateService:PublishState(player) end
		return false
	end
	if self._modeTransitionInProgress[player] then return false end

	local currentModeReady = false
	if state.ActivePlayerMode == modeName then
		if modeName == GameStates.PlayerMode.Human then
			local character = player.Character
			local humanoidInstance = character and character:FindFirstChildOfClass("Humanoid")
			local humanoid = if humanoidInstance and humanoidInstance:IsA("Humanoid") then humanoidInstance else nil
			local root = character and (character:FindFirstChild("HumanoidRootPart") or character.PrimaryPart)
			currentModeReady = character ~= nil and humanoid ~= nil and humanoid.Health > 0 and root ~= nil and root:IsA("BasePart")
		else
			local pawn = self:GetPawn(player)
			currentModeReady = pawn ~= nil and pawn == player.Character and pawn.Parent == self._pawnsFolder and pawn.PrimaryPart ~= nil
		end
	end
	if currentModeReady then
		if state.SelectedPlayerMode ~= modeName then stateService:SetSelectedPlayerMode(player, modeName) end
		return true
	end

	local previousMode = state.ActivePlayerMode or GameStates.PlayerMode.Human
	local previousCharacter = player.Character
	local currentModel = if previousMode == GameStates.PlayerMode.Launcher then self:GetPawn(player) else previousCharacter
	if not (currentModel and currentModel.Parent) then return false end
	local currentPivot = currentModel:GetPivot()

	self._modeTransitionInProgress[player] = true
	self:InvalidatePendingRespawn(player)
	stateService:SetTeleporting(player, true)
	local ok, spawned = pcall(function()
		local launcherService = ServiceResolver.Get(self._context, "LauncherService")
		if modeName == GameStates.PlayerMode.Human and launcherService and typeof(launcherService.ResetPlayerRuntime) == "function" then
			launcherService:ResetPlayerRuntime(player)
		end

		self:_disconnectDeathSignal(player)
		local preserveOldCharacter = previousMode ~= modeName
		if modeName == GameStates.PlayerMode.Human then
			return self:SpawnHumanCharacter(player, nil, "LobbyMap", currentPivot, preserveOldCharacter) ~= nil
		end
		-- Prepare the Launcher before replacing the live Human Character.
		return self:SpawnPawn(player, nil, "LobbyMap", currentPivot, preserveOldCharacter) ~= nil
	end)
	self._modeTransitionInProgress[player] = nil

	if not ok or spawned ~= true then
		if previousCharacter and previousCharacter.Parent then
			local replacement = player.Character
			if replacement and replacement ~= previousCharacter then replacement:Destroy() end
			local stagedPawn = self:GetPawn(player)
			if stagedPawn and stagedPawn ~= previousCharacter then self:_destroyPawn(player) end
			player.Character = previousCharacter
		end
		stateService:SetActivePlayerMode(player, previousMode)
		stateService:SetTeleporting(player, false)
		warn(string.format("[PLAYER_SERVICE] Mode transition failed for %s -> %s: %s", player.Name, modeName, tostring(spawned)))
		return false
	end

	if not stateService:SetSelectedPlayerMode(player, modeName) then
		warn(string.format("[PLAYER_SERVICE] Mode swap completed but SelectedPlayerMode was rejected for %s.", player.Name))
	end
	stateService:SetTeleporting(player, false)
	return true
end

function PlayerService:SpawnForActiveMode(
	player: Player,
	spawnIndex: number?,
	mapName: string?,
	modeName: string?,
	isDelayedRespawn: boolean?
)
	if not isDelayedRespawn then self:InvalidatePendingRespawn(player) end
	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	local resolvedMode = modeName or (stateService and stateService:GetActivePlayerMode(player)) or GameStates.PlayerMode.Launcher
	if resolvedMode == GameStates.PlayerMode.Human then
		return self:SpawnHumanCharacter(player, spawnIndex, mapName)
	end
	return self:SpawnPawn(player, spawnIndex, mapName)
end

function PlayerService:RespawnCurrentMode(player: Player, spawnIndex: number?, mapName: string?)
	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	local state = stateService and stateService:GetState(player) or nil
	local modeName = (state and state.ActivePlayerMode) or GameStates.PlayerMode.Human
	return self:SpawnForActiveMode(player, spawnIndex, mapName or (state and state.CurrentMap) or "LobbyMap", modeName)
end

function PlayerService:RespawnAfterDelay(player: Player, delaySeconds: number?, spawnIndex: number?, _staleMapName: string?)
	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	self:InvalidatePendingRespawn(player)
	local generation = self._respawnGenerationByPlayer[player]
	task.delay(delaySeconds or 3, function()
		if player.Parent ~= Players or self._respawnGenerationByPlayer[player] ~= generation then
			return
		end

		local state = stateService and stateService:GetState(player) or nil
		if not state then return end
		local roundService = ServiceResolver.Get(self._context, "RoundService")
		local roundState = roundService and roundService:GetState() or GameStates.MapRoundState.Lobby
		-- Results/post-round owns the next spawn. A death callback scheduled before
		-- EndRound must never create an Arena pawn after the server returns players.
		if roundState == GameStates.MapRoundState.RoundEnd or roundState == GameStates.MapRoundState.PostRound then
			return
		end

		local mapService = ServiceResolver.Get(self._context, "MapService")
		local respawnMap = if state.LocationState == GameStates.SessionState.Lobby
			then "LobbyMap"
			else (state.CurrentMap or (mapService and mapService:GetActiveMap()) or "LobbyMap")
		local modeName = state.ActivePlayerMode or GameStates.PlayerMode.Human
		self:SpawnForActiveMode(player, spawnIndex, respawnMap, modeName, true)
	end)
end

function PlayerService:_waitForLoadedCharacter(player: Player): Model?
	local previousCharacter = player.Character
	local characterAdded = player.CharacterAdded
	player:LoadCharacter()

	local character = player.Character
	if character and character ~= previousCharacter and character:IsA("Model") then
		return character
	end

	character = characterAdded:Wait()
	if character and character:IsA("Model") then
		return character
	end
	return nil
end

function PlayerService:_waitForHumanoidCharacterParts(character: Model): (Humanoid?, BasePart?)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		local foundHumanoid = character:WaitForChild("Humanoid")
		humanoid = if foundHumanoid and foundHumanoid:IsA("Humanoid") then foundHumanoid else nil
	end

	local root = character:FindFirstChild("HumanoidRootPart") or character.PrimaryPart
	if not root then
		local foundRoot = character:WaitForChild("HumanoidRootPart")
		root = if foundRoot and foundRoot:IsA("BasePart") then foundRoot else character.PrimaryPart
	end

	return humanoid, if root and root:IsA("BasePart") then root else nil
end

function PlayerService:SpawnHumanCharacter(
	player: Player,
	spawnIndex: number?,
	mapName: string?,
	spawnCFrameOverride: CFrame?,
	preserveExistingCharacter: boolean?
)
	self:_disconnectDeathSignal(player)
	local previousPawn = if preserveExistingCharacter then self:GetPawn(player) else nil
	local previousCharacter = player.Character
	if preserveExistingCharacter then
		-- Keep the old Launcher physically alive while Roblox prepares the native
		-- Humanoid Character. Only detach Player.Character for LoadCharacter.
		if previousPawn and player.Character == previousPawn then player.Character = nil end
	else
		self:_destroyPawn(player)
		if player.Character then
			local oldCharacter = player.Character
			player.Character = nil
			oldCharacter:Destroy()
		end
	end
	local launcherService = ServiceResolver.Get(self._context, "LauncherService")
	if launcherService and typeof(launcherService.ResetPlayerRuntime) == "function" then
		launcherService:ResetPlayerRuntime(player)
	end
	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	if stateService then
		stateService:SetActivePlayerMode(player, GameStates.PlayerMode.Human, nil, false)
	end

	local character = self:_waitForLoadedCharacter(player)
	if not character then
		if preserveExistingCharacter and previousCharacter and previousCharacter.Parent then
			player.Character = previousCharacter
		end
		return nil
	end

	local humanoid, root = self:_waitForHumanoidCharacterParts(character)
	if humanoid then
		local humanMaxHP = math.max(1, tonumber(BalanceConfig.HumanMaxHP) or 5000)
		humanoid.MaxHealth = humanMaxHP
		humanoid.Health = humanMaxHP
		self._deathConnections[player] = humanoid.Died:Connect(function()
			local damageService = ServiceResolver.Get(self._context, "DamagePipelineService")
			if damageService then
				damageService:HandlePlayerDeath(player)
			end
		end)
	end

	local mapService = ServiceResolver.Get(self._context, "MapService")
	if root and mapService then
		local spawnCFrame = spawnCFrameOverride
		if not spawnCFrame then
			local playerState = stateService and stateService:GetState(player) or nil
			local teamId = playerState and playerState.TeamId or nil
			local index = spawnIndex or (player.UserId % 8) + 1
			spawnCFrame = CFrame.new(mapService:GetSpawnPoint(index, mapName))
			if type(mapService.GetSpawnCFrame) == "function" then
				spawnCFrame = mapService:GetSpawnCFrame(index, mapName, teamId)
			end
		end
		character:PivotTo(spawnCFrame)
	end
	if stateService then
		stateService:ResetForRespawn(player)
	end
	if preserveExistingCharacter and previousPawn then
		self:_destroyPawn(player)
	end
	return character
end

function PlayerService:_destroyLauncherAnimationController(pawn: Model?)
	if not pawn then
		return
	end
	local controller = self._animationControllers[pawn]
	if controller then
		controller:Destroy()
		self._animationControllers[pawn] = nil
	end
end

function PlayerService:_initializeLauncherAnimations(player: Player, pawn: Model)
	self:_destroyLauncherAnimationController(pawn)
	local equipped = self:_findEquippedLauncherModel(pawn)
	if not equipped then
		return
	end
	self._animationControllers[pawn] = LauncherAnimationController.new(pawn, equipped)
	local state = ServiceResolver.Get(self._context, "PlayerStateService"):GetState(player)
	if state then
		self._animationControllers[pawn]:ApplyState(state)
	end
end

function PlayerService:_updateLauncherAnimations(player: Player, state)
	local pawn = self:GetPawn(player)
	if not pawn then
		return
	end

	local effectsEnabled = state ~= nil
		and state.IsAlive ~= false
		and MOVEMENT_EFFECT_STATES[state.MovementState] == true
	setMovementEffectsEnabled(pawn, effectsEnabled)

	local controller = self._animationControllers[pawn]
	if not controller then
		self:_initializeLauncherAnimations(player, pawn)
		controller = self._animationControllers[pawn]
	end
	if controller then
		controller:ApplyState(state)
	end
end

function PlayerService:SpawnPawn(
	player: Player,
	spawnIndex: number?,
	mapName: string?,
	spawnCFrameOverride: CFrame?,
	preserveExistingCharacter: boolean?
)
	self:_disconnectDeathSignal(player)
	self:_destroyPawn(player)
	local existingCharacter = player.Character
	if existingCharacter and not preserveExistingCharacter then
		player.Character = nil
		existingCharacter:Destroy()
	end
	local stateServiceForMode = ServiceResolver.Get(self._context, "PlayerStateService")
	if stateServiceForMode then
		stateServiceForMode:SetActivePlayerMode(player, GameStates.PlayerMode.Launcher)
	end

	local template = self:_loadLauncherTemplate()
	if not template then
		return nil
	end
	local pawn = template:Clone()
	pawn.Name = player.Name .. "_Pawn"
	local playerState = ServiceResolver.Get(self._context, "PlayerStateService"):GetState(player)
	local currentLauncherId = LauncherConfig.DefaultLauncherId
	if playerState and LauncherConfig.GetById(playerState.LaunchershotType or "") then
		currentLauncherId = playerState.LaunchershotType
	end
	pawn:SetAttribute("LauncherId", currentLauncherId)
	local physicsRoot = resolvePawnPhysicsRoot(pawn)
	if not physicsRoot then
		warn("[PLAYER_SERVICE] Player clone is missing PhysicsRoot/Hitbox. Pawn spawn aborted.")
		return nil
	end
	pawn.PrimaryPart = physicsRoot
	physicsRoot.Massless = false
	physicsRoot.RootPriority = 127
	setMovementEffectsEnabled(pawn, false)
	local index = spawnIndex or (player.UserId % 8) + 1
	self:_applyLauncherVisual(pawn, currentLauncherId)
	local mapService = ServiceResolver.Get(self._context, "MapService")
	local teamId = playerState and playerState.TeamId or nil
	local spawnCFrame = spawnCFrameOverride
	if not spawnCFrame then
		spawnCFrame = CFrame.new(mapService:GetSpawnPoint(index, mapName))
		if type(mapService.GetSpawnCFrame) == "function" then
			spawnCFrame = mapService:GetSpawnCFrame(index, mapName, teamId)
		end
	end
	pawn:PivotTo(spawnCFrame)
	pawn.Parent = self._pawnsFolder
	player.Character = pawn
	pawn.PrimaryPart.Massless = false
	pawn.PrimaryPart:SetNetworkOwner(player)
	self._playerToLauncher[player] = pawn
	self._launcherToPlayer[pawn] = player
	self:_bindTitanAttributes(player)
	self:_applyTeamTexture(pawn, playerState and playerState.TeamId or nil)
	self:_applyTitanModifiers(player, pawn)
	self:_attachWorldUi(pawn, player)
	self:_initializeLauncherAnimations(player, pawn)
	pawn:SetAttribute("ScaleValue", LauncherConfig.ModelScale)
	for _, descendant in pawn:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = false
			descendant.AssemblyLinearVelocity = Vector3.zero
			descendant.AssemblyAngularVelocity = Vector3.zero
		elseif descendant:IsA("BodyMover") then
			descendant:Destroy()
		end
	end

	ServiceResolver.Get(self._context, "PlayerStateService"):ResetForRespawn(player)
	local state = ServiceResolver.Get(self._context, "PlayerStateService"):GetState(player)
	if state then
		self:_updateWorldUi(player, state)
	end
	-- Keep the previous Human until the replacement Pawn is fully initialized.
	if preserveExistingCharacter and existingCharacter and existingCharacter ~= pawn and existingCharacter.Parent then
		existingCharacter:Destroy()
	end

	return pawn
end

function PlayerService:EquipLauncherModel(player: Player, launcherId: string): boolean
	if not LauncherConfig.GetById(launcherId) then
		return false
	end

	local pawn = self:GetPawn(player)
	if not pawn then
		return false
	end

	local root = resolvePawnPhysicsRoot(pawn)
	if not root then
		warn(string.format("[PLAYER_SERVICE] Player pawn missing PhysicsRoot/Hitbox for %s", player.Name))
		return false
	end
	pawn.PrimaryPart = root

	if not self:_applyLauncherVisual(pawn, launcherId) then
		return false
	end
	local stateForTexture = ServiceResolver.Get(self._context, "PlayerStateService")
	local textureState = stateForTexture and stateForTexture:GetState(player)
	pawn:SetAttribute("AppliedLauncherTextureKey", nil)
	self:_applyTeamTexture(pawn, textureState and textureState.TeamId or nil)
	self:_applyTitanModifiers(player, pawn)
	self:_initializeLauncherAnimations(player, pawn)

	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	if not (stateService and stateService:IsHuman(player)) then
		player.Character = pawn
	end
	root:SetNetworkOwner(player)

	local state = stateService and stateService:GetState(player) or nil
	if state then
		self:_updateWorldUi(player, state)
	end
	print(string.format(
		"[PLAYER_SERVICE] stage=launcher_visual_applied player=%s launcherId=%s modelName=%s pawn=%s",
		player.Name,
		launcherId,
		tostring(self:_findEquippedLauncherModel(pawn) and self:_findEquippedLauncherModel(pawn).Name or "None"),
		pawn.Name
	))
	return true
end

function PlayerService:DespawnPawn(player)
	self:_disconnectDeathSignal(player)
	self:_destroyPawn(player)
	ServiceResolver.Get(self._context, "PlayerStateService"):SetAlive(player, false)
end

function PlayerService:_destroyPawn(player)
	local pawn = self:GetPawn(player)
	if pawn then
		self:_destroyLauncherAnimationController(pawn)
		self._launcherToPlayer[pawn] = nil
		self._titanAttachmentBaseCFrames[pawn] = nil
		pawn:Destroy()
	end
	self._playerToLauncher[player] = nil
end

function PlayerService:IsGrounded(player): boolean
	local hitbox = self:GetHitbox(player)
	if not hitbox then return false end
	return Workspace:Raycast(hitbox.Position, Vector3.new(0, -4, 0)) ~= nil
end

function PlayerService:GetRoot(player): BasePart?
	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	if stateService and stateService:IsHuman(player) then
		local character = player.Character
		local root = character and (character:FindFirstChild("HumanoidRootPart") or character.PrimaryPart)
		return if root and root:IsA("BasePart") then root else nil
	end

	local pawn = self:GetPawn(player)
	if not pawn then return nil end
	local root = resolvePawnPhysicsRoot(pawn)
	if root then
		if pawn.PrimaryPart ~= root then pawn.PrimaryPart = root end
		if root.Name == "Hitbox" and not self._warnedMissingPhysicsRoot then
			warn("[PlayerService] PhysicsRoot is absent on a live Launcher pawn; using Hitbox as a legacy physics root.")
			self._warnedMissingPhysicsRoot = true
		end
		return root
	end

	warn(string.format("[PlayerService] Missing PhysicsRoot/Hitbox for %s", player.Name))
	return nil
end

function PlayerService:GetHitbox(player): BasePart?
	local stateService = ServiceResolver.Get(self._context, "PlayerStateService")
	if stateService and stateService:IsHuman(player) then
		local character = player.Character
		local root = character and (character:FindFirstChild("HumanoidRootPart") or character.PrimaryPart)
		return if root and root:IsA("BasePart") then root else nil
	end

	local pawn = self:GetPawn(player)
	if not pawn then return nil end
	return resolvePawnHitbox(pawn) or resolvePawnPhysicsRoot(pawn)
end

function PlayerService:GrowPawn(player: Player, growthDelta: number)
	local pawn = self:GetPawn(player)
	if not pawn then
		return
	end
	local currentScale = pawn:GetAttribute("ScaleValue")
	if typeof(currentScale) ~= "number" then
		currentScale = pawn:GetScale()
	end
	local newScale = math.max(0.5, currentScale + math.max(0, growthDelta))
	pawn:SetAttribute("ScaleValue", newScale)
	pawn:ScaleTo(newScale)
	self:_applyTitanModifiers(player, pawn)
end

function PlayerService:TeleportCharacterToSpawn(player: Player, spawn: BasePart?): boolean
	if not spawn then
		return false
	end
	local model = self:GetPawn(player) or player.Character
	if not (model and model:IsA("Model")) then
		return false
	end
	model:PivotTo(spawn.CFrame)
	return true
end

return PlayerService
