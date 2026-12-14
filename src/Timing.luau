--!strict
--[[
	Timing
	debounce: run only after calls stop for `seconds` (e.g. search box, autosave).
	throttle: run at most once every `seconds` (e.g. ability cooldowns, remote spam).
	cooldown: per-key throttle, e.g. one cooldown per player.
	every: run repeatedly every `seconds`; returns a stop function for Cleanup:Add.

	local save = Timing.debounce(saveData, 2)
	local shoot = Timing.throttle(fireGun, 0.25)
	local canUse = Timing.cooldown(5)
	if canUse(player) then ... end
	local stop = Timing.every(1, tick)
	cleanup:Add(stop)
]]

local Timing = {}

-- Swappable clock so tests can control time.
Timing.clock = os.clock

function Timing.debounce(fn: (...any) -> (), seconds: number): (...any) -> ()
	local pending: thread? = nil
	return function(...)
		if pending then
			pcall(task.cancel, pending)
		end
		local args = table.pack(...)
		pending = task.delay(seconds, function()
			pending = nil
			fn(table.unpack(args, 1, args.n))
		end)
	end
end

function Timing.throttle(fn: (...any) -> (), seconds: number): (...any) -> boolean
	local lastRun = -math.huge
	return function(...)
		local now = Timing.clock()
		if now - lastRun < seconds then
			return false
		end
		lastRun = now
		fn(...)
		return true
	end
end

-- Runs `fn` every `seconds` and returns a stop function that Cleanup:Add accepts.
function Timing.every(seconds: number, fn: () -> ()): () -> ()
	local running = true
	local thread = task.spawn(function()
		while running do
			task.wait(seconds)
			if not running then
				break
			end
			fn()
		end
	end)
	return function()
		if not running then
			return
		end
		running = false
		pcall(task.cancel, thread)
	end
end

-- Returns a checker: canUse(key) -> true (and starts the cooldown) or false.
-- Keys are held weakly, so players leaving don't leak memory.
function Timing.cooldown(seconds: number): (key: any) -> boolean
	local lastUsed = setmetatable({}, { __mode = "k" }) :: { [any]: number }
	return function(key: any): boolean
		local now = Timing.clock()
		local last = lastUsed[key]
		if last and now - last < seconds then
			return false
		end
		lastUsed[key] = now
		return true
	end
end

return Timing
