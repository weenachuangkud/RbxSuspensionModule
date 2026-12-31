--!strict

local Spring = {}

export type Parameters = {
	Stiffness: number,
	Damping: number,
	FreeLength: number,
	MaxForce: number,
}

function Spring.solve(currentLength: number, verticalSpeed: number, settings: Parameters): number
	local force = settings.Stiffness * (settings.FreeLength - currentLength) - settings.Damping * verticalSpeed
	return math.clamp(force, 0, settings.MaxForce)
end

return Spring
