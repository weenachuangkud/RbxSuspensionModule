local Simulation = require(script.Parent.Simulation)

local ParallelSimulation = {}

local Registered = {}
local Running = false

-- Prototype fallback: this currently uses the serial scheduler.
-- Actor-based parallel execution needs a separate worker/data-transfer design.

function ParallelSimulation.Register(WheelsID, Data)
	Registered[WheelsID] = Data
end

function ParallelSimulation.Unregister(WheelsID)
	Registered[WheelsID] = nil
end

function ParallelSimulation.Start()
	Running = true
	for WheelsID, Data in Registered do
		Simulation.Register(WheelsID, Data)
	end
	Simulation.Start()
end

function ParallelSimulation.Stop()
	Running = false
	for WheelsID in Registered do
		Simulation.Unregister(WheelsID)
	end
	if next(Registered) == nil then
		Simulation.Stop()
	end
end

function ParallelSimulation.IsRunning()
	return Running
end

return ParallelSimulation
