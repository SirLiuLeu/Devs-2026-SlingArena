--!strict

-- Knockback physics is now server-authoritative. Keep this listener as a guard
-- against accidental use of the legacy client-impulse RemoteEvent.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RemoteContracts = require(ReplicatedStorage.Shared.RemoteContracts)
local remotes = ReplicatedStorage:WaitForChild("LauncherArenaRemotes")
local knockbackRemote = remotes:WaitForChild(RemoteContracts.Names.KnockbackReplication) :: RemoteEvent

knockbackRemote.OnClientEvent:Connect(function()
	warn("[KnockbackReplication] Ignored legacy client knockback event; the server owns Knockback physics.")
end)
