--!strict
--[[
	TableUtil
	Small table helpers you end up rewriting in every game.

	-- Fill in missing keys when you add new fields to saved player data:
	local data = TableUtil.reconcile(loadedData, DEFAULT_DATA)
]]

local TableUtil = {}

-- Full copy of a table, including nested tables. Handles cycles.
function TableUtil.deepCopy<T>(value: T): T
	local seen = {}
	local function copy(v: any): any
		if type(v) ~= "table" then
			return v
		end
		if seen[v] then
			return seen[v]
		end
		local result = {}
		seen[v] = result
		for key, child in v do
			result[copy(key)] = copy(child)
		end
		local mt = getmetatable(v)
		if type(mt) == "table" then
			setmetatable(result, mt)
		end
		return result
	end
	return copy(value)
end

-- Returns a copy of `target` where any key missing from it is filled in from
-- `template` (recursively). Existing values are kept. Neither input is changed.
function TableUtil.reconcile(target: { [any]: any }, template: { [any]: any }): { [any]: any }
	local result = TableUtil.deepCopy(target)
	for key, templateValue in template do
		local current = result[key]
		if current == nil then
			result[key] = TableUtil.deepCopy(templateValue)
		elseif type(current) == "table" and type(templateValue) == "table" then
			result[key] = TableUtil.reconcile(current, templateValue)
		end
	end
	return result
end

-- Shuffles an array in place (Fisher-Yates). Pass a Random for repeatable results.
function TableUtil.shuffle<T>(array: { T }, rng: any?): { T }
	for i = #array, 2, -1 do
		local j = if rng then rng:NextInteger(1, i) else math.random(1, i)
		array[i], array[j] = array[j], array[i]
	end
	return array
end

function TableUtil.keys<K>(dict: { [K]: any }): { K }
	local result = {}
	for key in dict do
		table.insert(result, key)
	end
	return result
end

-- Counts entries in any table (# only works for arrays).
function TableUtil.count(dict: { [any]: any }): number
	local n = 0
	for _ in dict do
		n += 1
	end
	return n
end

-- Picks a random key from { [key] = weight }, e.g. loot tables.
function TableUtil.weightedPick<K>(weights: { [K]: number }, rng: any?): K?
	local total = 0
	for _, weight in weights do
		assert(weight >= 0, "TableUtil.weightedPick: weights can't be negative")
		total += weight
	end
	if total <= 0 then
		return nil
	end
	local roll = (if rng then rng:NextNumber() else math.random()) * total
	local last: K? = nil
	for key, weight in weights do
		if weight > 0 then
			last = key
			roll -= weight
			if roll < 0 then
				return key
			end
		end
	end
	return last -- float rounding fallback
end

return TableUtil
