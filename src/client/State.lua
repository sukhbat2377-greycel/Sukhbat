-- Shared client state. Every client module reads and writes this table
-- instead of talking to each other directly.

local State = {
	-- "Ground" | "Climbing" | "Falling" | "Hanging" | "Mantling"
	Mode = "Ground",
	Stamina = 100,
	MaxStamina = 100,
	Grip = 1, -- 0..1, chalk freshness
	Slipping = false,
	Resting = false,
	Busy = nil :: string?, -- "Chalk" | "Place" | "Treat"
	BusyUntil = 0,

	-- rope
	TiedIn = false,
	RopeUsed = 0,
	RopeLength = 0,

	-- current surface info (for the HUD)
	HoldName = "",
	OnIce = false,
	Height = 0,

	-- tutorial flags set by the climbing code
	Flags = {} :: { [string]: boolean | number },

	Hint = "",
}

-- simple signal so modules can react to events without requiring each other
local listeners: { [string]: { (...any) -> () } } = {}

function State.on(event: string, fn: (...any) -> ())
	listeners[event] = listeners[event] or {}
	table.insert(listeners[event], fn)
end

function State.fire(event: string, ...: any)
	for _, fn in listeners[event] or {} do
		task.spawn(fn, ...)
	end
end

function State.flag(name: string, value: (boolean | number)?)
	State.Flags[name] = if value == nil then true else value
	State.fire("Flag", name)
end

return State
