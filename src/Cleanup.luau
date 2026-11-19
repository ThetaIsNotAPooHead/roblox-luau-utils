--!strict
--[[
	Cleanup
	Collects things that need tearing down (connections, instances, threads,
	functions, objects with :Destroy()) and cleans them all up in one call.
	Stops memory leaks from forgotten connections.

	local cleanup = Cleanup.new()
	cleanup:Add(part.Touched:Connect(onTouched))
	cleanup:Add(Instance.new("Part"))
	cleanup:Add(function() print("bye") end)
	cleanup:Clean() -- disconnects, destroys, calls, in reverse order
]]

local Cleanup = {}
Cleanup.__index = Cleanup

export type Cleanup = {
	Add: <T>(self: Cleanup, item: T, methodName: string?) -> T,
	Remove: (self: Cleanup, item: any) -> boolean,
	Clean: (self: Cleanup) -> (),
	Destroy: (self: Cleanup) -> (),
}

local function cleanItem(item: any, methodName: string?)
	local kind = typeof(item)

	if kind == "function" then
		item()
	elseif kind == "thread" then
		if coroutine.status(item) ~= "dead" then
			pcall(task.cancel, item)
		end
	elseif kind == "RBXScriptConnection" then
		item:Disconnect()
	elseif kind == "Instance" then
		item:Destroy()
	elseif kind == "table" then
		if methodName then
			item[methodName](item)
		elseif type(item.Destroy) == "function" then
			item:Destroy()
		elseif type(item.Disconnect) == "function" then
			item:Disconnect()
		else
			error("Cleanup: table has no Destroy or Disconnect method")
		end
	else
		error("Cleanup: can't clean up a value of type " .. kind)
	end
end

function Cleanup.new(): Cleanup
	local self = setmetatable({
		_items = {},
		_methods = {},
		_cleaning = false,
	}, Cleanup)
	return (self :: any) :: Cleanup
end

function Cleanup:Add<T>(item: T, methodName: string?): T
	assert(item ~= nil, "Cleanup:Add got nil")
	if self._cleaning then
		-- Something was added while cleaning; clean it straight away.
		cleanItem(item, methodName)
		return item
	end
	table.insert(self._items, item)
	if methodName then
		self._methods[item] = methodName
	end
	return item
end

-- Stop tracking an item without cleaning it up.
function Cleanup:Remove(item: any): boolean
	local index = table.find(self._items, item)
	if index then
		table.remove(self._items, index)
		self._methods[item] = nil
		return true
	end
	return false
end

-- Cleans everything in reverse order (last added, first cleaned), which is
-- usually what you want when later items depend on earlier ones.
-- Errors in one item don't stop the rest; the first error is re-thrown at the end.
function Cleanup:Clean()
	if self._cleaning then
		return
	end
	self._cleaning = true

	local items = self._items
	local methods = self._methods
	self._items = {}
	self._methods = {}

	local firstError = nil
	for i = #items, 1, -1 do
		local item = items[i]
		local ok, err = pcall(cleanItem, item, methods[item])
		if not ok and firstError == nil then
			firstError = err
		end
	end

	self._cleaning = false
	if firstError ~= nil then
		error(firstError, 0)
	end
end

function Cleanup:Destroy()
	self:Clean()
end

return Cleanup
