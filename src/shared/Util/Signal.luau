--!strict
-- Minimal signal (no BindableEvent, so tables pass by reference).
export type Connection = { Disconnect: (self: Connection) -> () }

local Signal = {}
Signal.__index = Signal

function Signal.new()
	local self = setmetatable({ _handlers = {} :: { [number]: (...any) -> () }, _nextId = 0 }, Signal)
	return self
end

function Signal:Connect(fn: (...any) -> ()): Connection
	self._nextId += 1
	local id = self._nextId
	self._handlers[id] = fn
	local handlers = self._handlers
	return {
		Disconnect = function(_)
			handlers[id] = nil
		end,
	} :: any
end

function Signal:Fire(...: any)
	for _, fn in self._handlers do
		task.spawn(fn, ...)
	end
end

return Signal
