-- Shared client state. Every client module reads and writes this table
-- instead of talking to each other directly.

local State = {
	-- "Walk" | "Slide" | "Fall" | "Jumar" | "Rappel" | "Face" | "Hang" | "Ladder" | "Busy"
	Mode = "Walk",
	Breath = 100, -- short-term oxygen debt: 0 = you must stop and pant
	Exertion = 0, -- 0..1, reported to the server
	Careful = false, -- Shift held: small careful steps

	-- ground under your feet
	Surface = "Snow",
	Slope = 0,
	OnLadder = false,

	-- ropes
	Clipped = nil :: Model?, -- the fixed line your carabiner is on
	ClipSegment = 1, -- between anchor i and i + 1
	Changeover = 0, -- seconds left clipping past an anchor
	OwnPieces = 0,

	Height = 0, -- studs above Base Camp
	LocalZ = 0, -- how far along the route
	Meters = 5150,
	Place = "Base Camp",
	Busy = nil :: string?,
	BusyUntil = 0,
	BusyTotal = 1,

	-- tutorial flags set by the gameplay code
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
