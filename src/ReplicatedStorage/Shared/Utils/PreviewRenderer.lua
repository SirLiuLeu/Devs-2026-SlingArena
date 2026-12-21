--!strict

-- Shared ViewportFrame renderer for Pet and Launcher previews.
local PreviewRenderer = {}

local WORLD_MODEL_NAME = "PreviewWorld"
local MODEL_NAME = "PreviewModel"
local CAMERA_NAME = "PreviewCamera"
local DEFAULT_FOV = 45
local FRAME_PADDING = 1.15

local idleTracks = setmetatable({}, { __mode = "k" }) :: { [ViewportFrame]: AnimationTrack }
local idleIds = setmetatable({}, { __mode = "k" }) :: { [ViewportFrame]: string }
local destroyConnections = setmetatable({}, { __mode = "k" }) :: { [ViewportFrame]: RBXScriptConnection }

local function stopIdle(viewport: ViewportFrame)
	local track = idleTracks[viewport]
	idleTracks[viewport] = nil
	idleIds[viewport] = nil
	if track then pcall(function() track:Stop(0); track:Destroy() end) end
end

local function bindCleanup(viewport: ViewportFrame)
	if destroyConnections[viewport] then return end
	destroyConnections[viewport] = viewport.Destroying:Connect(function()
		stopIdle(viewport)
		destroyConnections[viewport] = nil
	end)
end

local function clearViewport(viewport: ViewportFrame)
	stopIdle(viewport)
	viewport.CurrentCamera = nil
	for _, child in ipairs(viewport:GetChildren()) do
		if child:IsA("WorldModel") or child:IsA("Model") or child:IsA("Camera") then child:Destroy() end
	end
end

local SOURCE_NAME_ALIASES = {
	Shielduck = { "ShieldDuck", "Shieldduck" },
}

local function findSourceAsset(rootFolder: Instance?, itemId: string): Instance?
	if not rootFolder then return nil end
	local exact = rootFolder:FindFirstChild(itemId)
	if exact then return exact end
	for _, alias in ipairs(SOURCE_NAME_ALIASES[itemId] or {}) do
		local aliased = rootFolder:FindFirstChild(alias)
		if aliased then return aliased end
	end
	local name = string.lower(itemId)
	for _, child in ipairs(rootFolder:GetChildren()) do
		if string.lower(child.Name) == name then return child end
	end
	return nil
end

local function findSourceModel(asset: Instance): Model?
	if asset:IsA("Model") then return asset end
	return asset:FindFirstChildWhichIsA("Model", true)
end

local function findSourceCamera(asset: Instance): Camera?
	return asset:FindFirstChildWhichIsA("Camera", true)
end

local function createPlaceholder(itemId: string): Model
	local model = Instance.new("Model")
	model.Name = MODEL_NAME
	local part = Instance.new("Part")
	part.Name = "MissingAssetPlaceholder"
	part.Size = Vector3.new(2, 2, 2)
	part.Color = Color3.fromRGB(255, 70, 70)
	part.Material = Enum.Material.Neon
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part:SetAttribute("MissingItemId", itemId)
	part.Parent = model
	model.PrimaryPart = part
	return model
end

local function prepareModel(model: Model)
	local root = model.PrimaryPart
	if not root then
		for _, name in ipairs({ "HumanoidRootPart", "PhysicsRoot", "RootPart", "Hitbox" }) do
			local candidate = model:FindFirstChild(name, true)
			if candidate and candidate:IsA("BasePart") then root = candidate; break end
		end
	end
	if not root then root = model:FindFirstChildWhichIsA("BasePart", true) end
	if root then
		model.PrimaryPart = root
		root.Anchored = true
	end
	for _, item in ipairs(model:GetDescendants()) do
		if item:IsA("BasePart") then
			-- Anchor only the rig root. Motor6D-connected body parts remain free
			-- so the Animator can apply Idle poses inside the WorldModel.
			if item ~= root then item.Anchored = false end
			item.CanCollide = false
			item.CanTouch = false
			item.CanQuery = false
		end
	end
end

local function normalizeAnimationId(value: any): string?
	if type(value) ~= "string" then return nil end
	local text = string.gsub(value, "^%s*(.-)%s*$", "%1")
	if text == "" then return nil end
	return if string.match(text, "^%d+$") then "rbxassetid://" .. text else text
end

local function playIdle(viewport: ViewportFrame, model: Model, configuredId: string?)
	local id = normalizeAnimationId(configuredId)
	if not id then stopIdle(viewport); return end
	local current = idleTracks[viewport]
	if idleIds[viewport] == id and current then
		if not current.IsPlaying then pcall(function() current:Play(0.12) end) end
		return
	end
	stopIdle(viewport)
	local animatorParent: Instance? = model:FindFirstChildOfClass("Humanoid")
	if not animatorParent then animatorParent = model:FindFirstChildOfClass("AnimationController") end
	if not animatorParent then
		local controller = Instance.new("AnimationController")
		controller.Name = "PreviewAnimationController"
		controller.Parent = model
		animatorParent = controller
	end
	local animator = animatorParent:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = animatorParent
	end
	local animation = Instance.new("Animation")
	animation.Name = "PreviewIdleAnimation"
	animation.AnimationId = id
	local ok, result = pcall(function() return animator:LoadAnimation(animation) end)
	animation:Destroy()
	if not ok or not result then
		warn(string.format("[PREVIEW_RENDERER] Failed to load Idle for %s: %s", model.Name, tostring(result)))
		return
	end
	local track = result :: AnimationTrack
	track.Name = "PreviewIdle"
	track.Looped = true
	track.Priority = Enum.AnimationPriority.Idle
	idleTracks[viewport] = track
	idleIds[viewport] = id
	local played, err = pcall(function() track:Play(0.12) end)
	if not played then
		stopIdle(viewport)
		warn(string.format("[PREVIEW_RENDERER] Failed to play Idle for %s: %s", model.Name, tostring(err)))
	end
end

local function fitCamera(camera: Camera, model: Model, viewport: ViewportFrame, config: any?)
	local center, size = model:GetBoundingBox()
	local width, height, depth = math.max(size.X, 0.01), math.max(size.Y, 0.01), math.max(size.Z, 0.01)
	local viewportSize = viewport.AbsoluteSize
	local aspect = if viewportSize.Y > 0 then viewportSize.X / viewportSize.Y else 1
	local tangent = math.tan(math.rad(DEFAULT_FOV) / 2)
	local heightDistance = (height / 2) / tangent
	local widthDistance = (width / 2) / (tangent * math.max(aspect, 0.01))
	local distance = (math.max(heightDistance, widthDistance) + depth / 2) * FRAME_PADDING
	distance /= math.max(0.05, tonumber(config and config.Scale) or 1)
	camera.FieldOfView = DEFAULT_FOV
	local rotation = config and config.Rotation
	local rotationCFrame = if typeof(rotation) == "CFrame" then rotation
		elseif typeof(rotation) == "Vector3" then CFrame.fromOrientation(math.rad(rotation.X), math.rad(rotation.Y), math.rad(rotation.Z))
		else CFrame.identity
	local offset = if config and typeof(config.Offset) == "Vector3" then config.Offset else Vector3.zero
	local direction = rotationCFrame:VectorToWorldSpace(Vector3.new(1, 0.2, 1)).Unit
	local focus = center.Position + offset
	camera.CFrame = CFrame.lookAt(focus + direction * distance, focus)
end

function PreviewRenderer.Populate(
	viewport: ViewportFrame,
	rootFolder: Instance?,
	itemId: string,
	config: any?,
	idleAnimationId: string?
): Model
	bindCleanup(viewport)
	local source = findSourceAsset(rootFolder, itemId)
	local signature = (if rootFolder then rootFolder:GetFullName() else "<nil>") .. "::" .. itemId
	local world = viewport:FindFirstChild(WORLD_MODEL_NAME)
	local model = world and world:FindFirstChild(MODEL_NAME)
	local camera = viewport:FindFirstChild(CAMERA_NAME)
	if viewport:GetAttribute("PreviewSignature") == signature
		and world and world:IsA("WorldModel")
		and model and model:IsA("Model")
		and camera and camera:IsA("Camera") then
		fitCamera(camera, model, viewport, config)
		viewport.CurrentCamera = camera
		playIdle(viewport, model, idleAnimationId)
		return model
	end

	clearViewport(viewport)
	local previewWorld = Instance.new("WorldModel")
	previewWorld.Name = WORLD_MODEL_NAME
	previewWorld.Parent = viewport
	local sourceModel = source and findSourceModel(source) or nil
	local previewModel: Model
	if sourceModel then
		previewModel = sourceModel:Clone()
		previewModel.Name = MODEL_NAME
	else
		warn(string.format("[PREVIEW_RENDERER] Missing preview model %q in %s", itemId, if rootFolder then rootFolder:GetFullName() else "<nil>"))
		previewModel = createPlaceholder(itemId)
	end
	prepareModel(previewModel)
	previewModel.Parent = previewWorld
	local sourceCamera = source and findSourceCamera(source) or nil
	local previewCamera = if sourceCamera then sourceCamera:Clone() else Instance.new("Camera")
	previewCamera.Name = CAMERA_NAME
	previewCamera.Parent = viewport
	fitCamera(previewCamera, previewModel, viewport, config)
	viewport.CurrentCamera = previewCamera
	viewport:SetAttribute("PreviewSignature", signature)
	playIdle(viewport, previewModel, idleAnimationId)
	return previewModel
end

return PreviewRenderer
