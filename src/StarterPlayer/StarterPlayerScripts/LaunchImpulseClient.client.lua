--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RemoteContracts = require(ReplicatedStorage.Shared.RemoteContracts)
local PawnLocator = require(ReplicatedStorage.Shared.Utils.PawnLocator)

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("LauncherArenaRemotes")
local clientDoLaunchRemote = remotes:WaitForChild(RemoteContracts.Names.ClientDoLaunch) :: RemoteEvent

local function getCharacterRoot(): BasePart?
	return PawnLocator.GetRootPart(PawnLocator.GetLocalPawn())
end

local function resolvePlanarDirection(direction: any): Vector3?
	if typeof(direction) ~= "Vector3"
		or direction.X ~= direction.X
		or direction.Z ~= direction.Z
		or direction.X == math.huge
		or direction.X == -math.huge
		or direction.Z == math.huge
		or direction.Z == -math.huge
	then
		return nil
	end
	local planar = Vector3.new(direction.X, 0, direction.Z)
	local maxComponent = math.max(math.abs(planar.X), math.abs(planar.Z))
	if maxComponent <= 0 then
		return nil
	end
	return (planar / maxComponent).Unit
end

clientDoLaunchRemote.OnClientEvent:Connect(function(direction: any, launchSpeed: any, _serverMass: any, _launchId: any)
	local launchDirection = resolvePlanarDirection(direction)
	if not launchDirection
		or typeof(launchSpeed) ~= "number"
		or launchSpeed ~= launchSpeed
		or launchSpeed == math.huge
		or launchSpeed == -math.huge
		or launchSpeed <= 0
	then
		return
	end
	local root = getCharacterRoot()
	if not root or root.Anchored then
		return
	end
	local linearVelocity = root:FindFirstChild("LinearVelocity")
	if linearVelocity and linearVelocity:IsA("LinearVelocity") then
		linearVelocity.Enabled = false
	end
	local currentVelocity = root.AssemblyLinearVelocity
	root.AssemblyLinearVelocity = Vector3.new(0, currentVelocity.Y, 0)
	root:ApplyImpulse(launchDirection * launchSpeed * root.AssemblyMass)
end)
