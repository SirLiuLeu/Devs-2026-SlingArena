--!strict

-- Renders Player-owned FloatingText locally. The server sends this message only
-- to the affected Player; HP/Shield state continues to replicate independently.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local Workspace = game:GetService("Workspace")

local FloatingTextConfig = require(ReplicatedStorage.Shared.Config.FloatingTextConfig)
local RemoteContracts = require(ReplicatedStorage.Shared.RemoteContracts)

local FloatingTextController = {}
FloatingTextController.__index = FloatingTextController

function FloatingTextController.new()
	return setmetatable({
		_connections = {},
		_started = false,
		_warnedMissingTemplate = false,
		_warnedMissingValue = false,
	}, FloatingTextController)
end

function FloatingTextController:_render(textType: string, amount: number, position: Vector3)
	local textConfig = FloatingTextConfig.Types[textType]
	if not textConfig or amount <= 0 then return end

	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local uiFolder = assets and assets:FindFirstChild("UI")
	local template = uiFolder and uiFolder:FindFirstChild("FloatingText")
	if not (template and template:IsA("BillboardGui")) then
		if not self._warnedMissingTemplate then
			warn("[FLOATING_TEXT] ReplicatedStorage.Assets.UI.FloatingText missing or not a BillboardGui.")
			self._warnedMissingTemplate = true
		end
		return
	end

	local ui = template:Clone()
	local value = ui:FindFirstChild("Value")
	if not (value and value:IsA("TextLabel")) then
		ui:Destroy()
		if not self._warnedMissingValue then
			warn("[FLOATING_TEXT] FloatingText.Value missing or not a TextLabel.")
			self._warnedMissingValue = true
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
	anchor.Name = "LocalFloatingTextAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.1, 0.1, 0.1)
	anchor.Position = position + textConfig.SpawnOffset
	anchor.Parent = Workspace

	ui.Name = "LocalFloatingText"
	ui.Adornee = anchor
	ui.Enabled = true
	ui.Parent = anchor

	value.Text = string.format("%s%d%s", textConfig.Prefix, math.floor(math.abs(amount) + 0.5), textConfig.Suffix)
	value.TextColor3 = textConfig.Color
	TweenService:Create(value, TweenInfo.new(0.8), {
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	}):Play()
	TweenService:Create(anchor, TweenInfo.new(0.8), {
		Position = anchor.Position + Vector3.new(0, 3, 0),
	}):Play()
	Debris:AddItem(anchor, 0.85)
end

function FloatingTextController:Start()
	if self._started then return end
	self._started = true

	local remotes = ReplicatedStorage:FindFirstChild("LauncherArenaRemotes")
	local feedbackRemote = remotes and remotes:FindFirstChild(RemoteContracts.Names.GameplayFeedback)
	if not (feedbackRemote and feedbackRemote:IsA("RemoteEvent")) then
		warn("[FLOATING_TEXT] LauncherArenaRemotes.GameplayFeedback is missing; local Player FloatingText is disabled.")
		return
	end

	table.insert(self._connections, feedbackRemote.OnClientEvent:Connect(function(message)
		if type(message) ~= "table" or message.EventType ~= "FloatingText" or type(message.Payload) ~= "table" then
			return
		end
		local payload = message.Payload
		local textType = payload.TextType
		local amount = payload.Amount
		local position = payload.Position
		if type(textType) ~= "string"
			or FloatingTextConfig.Types[textType] == nil
			or type(amount) ~= "number"
			or amount <= 0
			or typeof(position) ~= "Vector3" then
			return
		end
		self:_render(textType, amount, position)
	end))
end

function FloatingTextController:Destroy()
	for _, connection in ipairs(self._connections) do
		connection:Disconnect()
	end
	table.clear(self._connections)
	self._started = false
end

return FloatingTextController
