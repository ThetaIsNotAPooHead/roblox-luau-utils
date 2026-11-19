--!strict
--[[
	Retry
	Calls a function that might fail (DataStores, HttpService, MarketplaceService)
	and retries with exponential backoff.

	local ok, data = Retry.call(function()
		return store:GetAsync(key)
	end, { attempts = 5, baseDelay = 1 })

	if not ok then warn("Load failed:", data) end
]]

local Retry = {}

export type Options = {
	attempts: number?, -- total tries, default 3
	baseDelay: number?, -- seconds before the 2nd try, default 1
	maxDelay: number?, -- cap on any single wait, default 30
	onRetry: ((attempt: number, err: any) -> ())?,
}

-- Returns (true, ...results) on success, or (false, lastError) after all attempts fail.
function Retry.call(fn: () -> ...any, options: Options?): (boolean, ...any)
	local opts = options or {}
	local attempts = opts.attempts or 3
	local baseDelay = opts.baseDelay or 1
	local maxDelay = opts.maxDelay or 30
	assert(attempts >= 1, "Retry.call: attempts must be at least 1")

	local lastError: any = nil
	for attempt = 1, attempts do
		local results = table.pack(pcall(fn))
		if results[1] then
			return table.unpack(results, 1, results.n)
		end
		lastError = results[2]

		if attempt < attempts then
			if opts.onRetry then
				opts.onRetry(attempt, lastError)
			end
			local delaySeconds = math.min(baseDelay * 2 ^ (attempt - 1), maxDelay)
			if delaySeconds > 0 then
				task.wait(delaySeconds)
			end
		end
	end
	return false, lastError
end

return Retry
