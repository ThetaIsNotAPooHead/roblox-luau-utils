--!strict
--[[
	Signal
	A lightweight, pure-Luau event object (like BindableEvent, but faster and
	without serialization, so tables/functions are passed by reference).

	local Signal = require(path.to.Signal)
	local died = Signal.new()
	local conn = died:Connect(function(player) print(player, "died") end)
	died:Fire(somePlayer)
	conn:Disconnect()
]]

local Signal = {}
Signal.__index = Signal

local Connection = {}
Connection.__index = Connection

export type Connection = {
	Connected: boolean,
	Disconnect: (self: Connection) -> (),
}

export type Signal = {
	Connect: (self: Signal, handler: (...any) -> ()) -> Connection,
	Once: (self: Signal, handler: (...any) -> ()) -> Connection,
	Fire: (self: Signal, ...any) -> (),
	Wait: (self: Signal) -> ...any,
	DisconnectAll: (self: Signal) -> (),
	Destroy: (self: Signal) -> (),
}

function Connection:Disconnect()
	if not self.Connected then
		return
	end
	self.Connected = false
	local handlers = self._signal._handlers
	local index = table.find(handlers, self)
	if index then
		table.remove(handlers, index)
	end
end

function Signal.new(): Signal
	local self = setmetatable({
		_handlers = {},
	}, Signal)
	return (self :: any) :: Signal
end

function Signal:Connect(handler: (...any) -> ()): Connection
	assert(type(handler) == "function", "Signal:Connect expects a function")
	local connection = setmetatable({
		Connected = true,
		_signal = self,
		_handler = handler,
	}, Connection)
	table.insert(self._handlers, connection)
	return (connection :: any) :: Connection
end

function Signal:Once(handler: (...any) -> ()): Connection
	local connection
	connection = self:Connect(function(...)
		connection:Disconnect()
		handler(...)
	end)
	return connection
end

-- Each handler runs in its own thread, so one erroring or yielding handler
-- never stops the others. We iterate over a snapshot so handlers can safely
-- connect/disconnect while the signal is firing.
function Signal:Fire(...: any)
	local snapshot = table.clone(self._handlers)
	for _, connection in snapshot do
		if connection.Connected then
			task.spawn(connection._handler, ...)
		end
	end
end

function Signal:Wait(): ...any
	local thread = coroutine.running()
	self:Once(function(...)
		task.spawn(thread, ...)
	end)
	return coroutine.yield()
end

function Signal:DisconnectAll()
	for _, connection in table.clone(self._handlers) do
		connection.Connected = false
	end
	table.clear(self._handlers)
end

function Signal:Destroy()
	self:DisconnectAll()
end

return Signal
