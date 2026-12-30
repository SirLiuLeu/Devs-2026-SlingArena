--!strict

-- Centralizes all cross-service access so callers only depend on ServiceRegistry.
local ServiceResolver = {}

export type Context = {
	ServiceRegistry: any?,
}

local warnedMissingRegistry = setmetatable({}, { __mode = "k" })

local function getRegistry(context: Context): any?
	local registry = context.ServiceRegistry
	if registry == nil and not warnedMissingRegistry[context] then
		warnedMissingRegistry[context] = true
		warn("[ServiceResolver] ServiceRegistry is unavailable.")
	end
	return registry
end

function ServiceResolver.GetOptional(context: Context, name: string): any
	local registry = getRegistry(context)
	return registry and registry:GetOptional(name)
end

-- Backward-compatible optional lookup. Prefer GetOptional at new call sites.
function ServiceResolver.Get(context: Context, name: string): any
	return ServiceResolver.GetOptional(context, name)
end

-- Required dependencies fail immediately with a useful bootstrap/call-site error.
function ServiceResolver.Require(context: Context, name: string, requiredMethods: { string }?): any
	local registry = getRegistry(context)
	if registry == nil then
		error("[ServiceResolver] Cannot require service '" .. name .. "': ServiceRegistry is unavailable.", 2)
	end

	local service = registry:GetOptional(name)
	if service == nil then
		error("[ServiceResolver] Required service '" .. name .. "' is not registered.", 2)
	end

	for _, methodName in ipairs(requiredMethods or {}) do
		if registry:RequireMethod(name, methodName) == nil then
			error(string.format(
				"[ServiceResolver] Required service '%s' is missing method '%s'.",
				name,
				methodName
			), 2)
		end
	end

	return service
end

function ServiceResolver.RequireMethod(context: Context, name: string, methodName: string): ((...any) -> any)?
	local registry = getRegistry(context)
	if registry == nil then
		return nil
	end
	return registry:RequireMethod(name, methodName)
end

return ServiceResolver
